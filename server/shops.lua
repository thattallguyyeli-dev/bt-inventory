--------------------------------------------------------------------------------
-- Shops: exports.ox_inventory:RegisterShop(shopType, { name, inventory, groups, locations })
-- opened with openInventory('shop', { type = shopType, id = locationIndex }).
--
-- Every entry in data/shops.lua is registered at start (see the bottom of this file);
-- client/locations.lua draws their blips, peds and target zones.
--
-- Buying = dragging an item from the shop onto your own inventory. Prices show in the
-- item tooltip. Not built: licenses, restocking.
--------------------------------------------------------------------------------

local Shops = {}      -- [shopType] = definition
local ShopInv = {}    -- ['type:location'] = live shop inventory (stock is shared)

local function floorNum(v, default)
    v = tonumber(v)
    if not v then return default end
    return math.floor(v)
end

local function currencyOf(entry)
    local c = entry.currency
    if not c or c == 'money' or c == 'cash' then return 'cash' end
    return c
end

local function priceText(price, currency)
    if currency == 'cash' then return ('$%s'):format(price) end
    if currency == 'bank' then return ('$%s (bank)'):format(price) end
    local def = BT.ItemDef(currency)
    return ('%s x %s'):format(price, def and def.label or currency)
end

local function balance(src, currency)
    if currency == 'cash' or currency == 'bank' then
        return Bridge.GetMoney(src, currency) or 0
    end
    local inv = BT.Players[src]
    return inv and BT.GetCount(inv, currency) or 0
end

local function charge(src, currency, amount)
    if currency == 'cash' or currency == 'bank' then
        return Bridge.RemoveMoney(src, currency, amount, 'shop-purchase') and true or false
    end
    local inv = BT.Players[src]
    return inv and BT.RemoveItem(inv, currency, amount) and true or false
end

local function refund(src, currency, amount)
    if currency == 'cash' or currency == 'bank' then
        Bridge.AddMoney(src, currency, amount, 'shop-refund')
    else
        local inv = BT.Players[src]
        if inv then BT.AddItem(inv, currency, amount) end
    end
end

---ox semantics: `grade` is a minimum grade (number) or a list of allowed grades, checked
---against the groups the shop is restricted to. Shops without groups check every group held.
local function gradeOk(src, grade, shopGroups)
    if not grade then return true end
    local held = Bridge.GetGroups(src) or {}

    local function fits(level)
        if type(grade) == 'number' then return level >= grade end
        if type(grade) == 'table' then
            for _, g in ipairs(grade) do if level == g then return true end end
        end
        return false
    end

    if type(shopGroups) == 'string' then shopGroups = { shopGroups } end
    if type(shopGroups) == 'table' then
        for k, v in pairs(shopGroups) do
            local name = type(k) == 'number' and v or k
            if held[name] and fits(held[name]) then return true end
        end
        return false
    end

    for _, level in pairs(held) do
        if fits(level) then return true end
    end
    return false
end

local function build(shopType, locId, shop)
    local key = ('%s:%s'):format(shopType, locId)
    local inv = BT.NewInventory(key, 'shop', shop.label, #shop.items, 0)
    inv.noPut = true
    inv.noSort = true
    inv.shopType = shopType
    inv.locId = locId
    for slot, entry in ipairs(shop.items) do
        inv.items[slot] = {
            name = entry.name,
            slot = slot,
            count = entry.count and math.max(entry.count, 1) or 1,
            metadata = entry.metadata,
            shop = {
                price = entry.price,
                currency = currencyOf(entry),
                stock = entry.count,           -- nil = unlimited
                grade = entry.grade,
                label = priceText(entry.price, currencyOf(entry)),
            },
        }
    end
    BT.Recalc(inv)
    ShopInv[key] = inv
    return inv
end

local function registerShop(shopType, details)
    if type(shopType) ~= 'string' or type(details) ~= 'table' then return end

    local items, missing, licensed = {}, {}, {}
    for _, entry in ipairs(details.inventory or {}) do
        local def = entry.name and BT.ItemDef(entry.name)
        if not def then
            missing[#missing + 1] = tostring(entry.name)
        elseif entry.license then
            licensed[#licensed + 1] = def.name
        elseif entry.price then
            items[#items + 1] = {
                name = def.name,
                price = entry.price,
                count = entry.count,
                metadata = entry.metadata,
                currency = entry.currency,
                grade = entry.grade,
            }
        end
    end

    if #missing > 0 then
        print(('[bt-inventory] shop "%s": %d item(s) not in shared/items.lua, skipped: %s'):format(
            shopType, #missing, table.concat(missing, ', ')))
    end
    if #licensed > 0 then
        print(('[bt-inventory] shop "%s": licenses are not supported yet, skipped: %s'):format(
            shopType, table.concat(licensed, ', ')))
    end

    Shops[shopType] = {
        type = shopType,
        label = details.name or shopType,
        groups = details.groups or details.jobs,
        locations = details.locations,
        items = items,
    }

    -- Re-registering replaces stock, except for shops somebody is looking at right now.
    for key, inv in pairs(ShopInv) do
        if inv.shopType == shopType and not next(inv.viewers) then ShopInv[key] = nil end
    end
end

exports('RegisterShop', registerShop)
BT.RegisterShop = registerShop

BT.RegisterType('shop', function(src, id, data)
    local shopType = type(data) == 'table' and data.type or (type(id) == 'string' and id) or nil
    local shop = shopType and Shops[shopType]
    if not shop then return nil, 'invalid_type' end

    if shop.groups and not Bridge.HasGroup(src, shop.groups) then return nil, 'no_access' end

    local locId = (type(data) == 'table' and data.id) or (type(id) == 'number' and id) or 1
    if shop.locations and next(shop.locations) then
        -- A shop with locations is only opened at one of them (an unknown id used to skip the check).
        local coords = shop.locations[tonumber(locId) or 0]
        if not coords then return nil, 'invalid_inventory' end
        if not BT.NearCoords(src, coords, 6.0) then return nil, 'too_far' end
    end

    local hk = BT.TriggerHooks('openShop', { source = src, shopType = shopType, shopId = locId })
    if not hk.success then return nil, 'not_allowed' end
    hk.finish(true)

    -- Vending machines are map props the server can't see, so a session is pinned to where the
    -- player stood when opening it. Located shops are pinned to their location.
    local coords, key
    if shop.locations and next(shop.locations) then
        coords = shop.locations[tonumber(locId) or 0]
        key = ('%s:%s'):format(shopType, locId)
    else
        local ped = GetPlayerPed(src)
        if not ped or ped == 0 then return nil, 'invalid_inventory' end
        coords = GetEntityCoords(ped)
        key = ('%s:p%d'):format(shopType, src)
        ShopInv[key] = nil
    end

    local inv = ShopInv[key] or build(shopType, locId, shop)
    inv.coords = vec3(coords.x, coords.y, coords.z)
    inv.radius = shop.locations and next(shop.locations) and 7.0 or 3.0
    return inv
end)

---Called from the move handler when an item is dragged out of a shop.
---Returns true on success, or false + an error code like moveItem does.
function BT.ShopBuy(src, shop, fromSlot, toInv, toSlot, count)
    if toInv.type ~= 'player' or toInv.src ~= src then return false, 'not_allowed' end

    local entry = shop.items[fromSlot]
    local meta = entry and entry.shop
    if not meta then return false, 'invalid_slot' end

    local def = BT.ItemDef(entry.name)
    if not def then return false, 'invalid_item' end

    local shopDef = Shops[shop.shopType]
    if not gradeOk(src, meta.grade, shopDef and shopDef.groups) then return false, 'no_access' end

    count = math.max(1, floorNum(count, 1))
    if not def.stack then count = 1 end
    count = math.min(count, Config.ShopMaxBuy or 100)

    if meta.stock then
        if meta.stock < 1 then return false, 'out_of_stock' end
        count = math.min(count, meta.stock)
    end

    local total = meta.price * count
    if balance(src, meta.currency) < total then return false, 'no_money' end

    local canCarry, err = BT.CanCarry(toInv, entry.name, count, entry.metadata)
    if not canCarry then return false, err end

    local hk = BT.TriggerHooks('buyItem', {
        source = src,
        shopType = shop.shopType,
        shopId = shop.locId,
        toInventory = src,
        toSlot = toSlot,
        fromSlot = BT.SlotData(entry, fromSlot),
        itemName = entry.name,
        metadata = entry.metadata,
        count = count,
        price = meta.price,
        totalPrice = total,
        currency = meta.currency == 'cash' and 'money' or meta.currency,
    })
    if not hk.success then return false, 'not_allowed' end

    -- Free items (armories) skip the money call: some frameworks return nil for a 0 charge.
    if total > 0 and not charge(src, meta.currency, total) then return false, 'no_money' end

    local slot = (toSlot and toSlot >= 1 and toSlot <= toInv.slots) and toSlot or nil
    local added, addErr = BT.AddItem(toInv, entry.name, count, entry.metadata, slot)
    if not added then
        if total > 0 then refund(src, meta.currency, total) end
        return false, addErr
    end

    if meta.stock then
        meta.stock = meta.stock - count
        entry.count = math.max(meta.stock, 1)
    end

    hk.finish(true)
    return true
end

--------------------------------------------------------------------------------
-- data/shops.lua
--------------------------------------------------------------------------------
do
    local ok, data = pcall(lib.load, 'data.shops')
    if not ok or type(data) ~= 'table' then
        print(('[bt-inventory] data/shops.lua could not be loaded: %s'):format(tostring(data)))
    else
        local count = 0
        for shopType, details in pairs(data) do
            local placed = (type(details.locations) == 'table' and next(details.locations)) or details.model
            if placed then
                registerShop(shopType, details)
                count = count + 1
            else
                -- A data shop with no locations and no props could be opened from anywhere.
                print(('[bt-inventory] shop "%s" has no locations yet, not registered'):format(shopType))
            end
        end
        print(('[bt-inventory] registered %d shops from data/shops.lua'):format(count))
    end
end
