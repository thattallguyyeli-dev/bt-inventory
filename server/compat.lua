--------------------------------------------------------------------------------
-- Additional ox_inventory-compatible server exports (see also server/exports.lua).
--------------------------------------------------------------------------------

local UBASE = Config.UtilitySlotBase
local tempCounter, dropIdCounter = 0, 100000

local function getInv(inv) return BT.GetInventory(inv) end

local function pos(c)
    if not c then return nil end
    return vec3(c.x, c.y, c.z)
end

---Accepts { name, count, metadata } or { 'name', count, metadata } entries.
local function eachItem(items, fn)
    if type(items) ~= 'table' then return end
    for _, it in ipairs(items) do
        fn(it.name or it[1], it.count or it[2] or 1, it.metadata or it[3])
    end
end

exports('ItemList', function(name)
    if name then return BT.ItemDef(name) end
    return Items
end)

--------------------------------------------------------------------------------
-- Queries
--------------------------------------------------------------------------------
exports('CanCarryAmount', function(inv, item)
    local i, def = getInv(inv), BT.ItemDef(item)
    if not i or not def then return 0 end
    if not (BT.CanCarry(i, def.name, 1)) then return 0 end
    local limit = 1000000
    local w = def.weight or 0
    if w > 0 and i.maxWeight and i.maxWeight > 0 then
        limit = math.floor((i.maxWeight - i.weight) / w)
    end
    if not def.stack then
        local free = 0
        for s = 1, i.slots do if not i.items[s] then free = free + 1 end end
        limit = math.min(limit, free)
    end
    return math.max(limit, 0)
end)

exports('GetSlotIdWithItem', function(inv, item, metadata)
    local i = getInv(inv)
    local list = i and BT.Search(i, 'slots', item, metadata)
    return list and list[1] and list[1].slot or nil
end)

exports('GetSlotIdsWithItem', function(inv, item, metadata)
    local i = getInv(inv)
    if not i then return nil end
    local out = {}
    for _, s in ipairs(BT.Search(i, 'slots', item, metadata) or {}) do out[#out + 1] = s.slot end
    return out
end)

---Returns { [slot] = count }, totalCount, emptySlotCount.
exports('GetItemSlots', function(inv, item, metadata)
    local i, def = getInv(inv), BT.ItemDef(item)
    if not i or not def then return nil end
    local slots, total, used = {}, 0, 0
    for slot, it in pairs(i.items) do
        if slot <= i.slots then used = used + 1 end
        if it.name == def.name and BT.MetaMatches(it.metadata, metadata) then
            slots[slot] = it.count
            total = total + it.count
        end
    end
    return slots, total, i.slots - used
end)

exports('GetInventories', function()
    local out = {}
    for id, i in pairs(BT.Inventories) do
        out[id] = { id = id, type = i.type, label = i.label, slots = i.slots, weight = i.weight, maxWeight = i.maxWeight }
    end
    for src, i in pairs(BT.Players) do
        out[src] = { id = src, type = 'player', label = i.label, slots = i.slots, weight = i.weight, maxWeight = i.maxWeight, owner = i.identifier }
    end
    return out
end)

---Server-side current weapon of a player (slot data) or nil.
exports('GetCurrentWeapon', function(src)
    local i = BT.Players[src]
    local name = i and Player(src).state.currentWeapon
    if not name then return nil end
    local list = BT.Search(i, 'slots', name)
    return list and list[1] or nil
end)

--------------------------------------------------------------------------------
-- Mutations
--------------------------------------------------------------------------------
---SetItem(inv, item, count, metadata) — makes the total count of the item equal `count`.
exports('SetItem', function(inv, item, count, metadata)
    local i = getInv(inv)
    if not i then return false, 'invalid_inventory' end
    count = math.max(0, math.floor(tonumber(count) or 0))
    local current = BT.GetCount(i, item, metadata)
    local ok, res = true, nil
    if count > current then
        ok, res = BT.AddItem(i, item, count - current, metadata)
    elseif count < current then
        ok, res = BT.RemoveItem(i, item, current - count, metadata)
    end
    if ok then BT.Sync(i) end
    return ok, res
end)

exports('SetMaxWeight', function(inv, maxWeight)
    local i = getInv(inv)
    if not i then return false end
    i.maxWeight = tonumber(maxWeight) or i.maxWeight
    BT.Touch(i)
    BT.Sync(i)
    return true
end)

exports('SetSlotCount', function(inv, slots)
    local i = getInv(inv)
    slots = math.floor(tonumber(slots) or 0)
    if not i or slots < 1 then return false end
    i.slots = slots
    BT.Touch(i)
    BT.Sync(i)
    return true
end)

exports('SetDurability', function(inv, slot, durability)
    local i = getInv(inv)
    local item = i and i.items[tonumber(slot)]
    if not item then return false end
    item.metadata = item.metadata or {}
    item.metadata.durability = tonumber(durability) or 0
    BT.Touch(i)
    BT.Sync(i)
    return true
end)

---Adjusts a container item's properties (slots, maxWeight, weightMultiplier, blacklist). whitelist is not supported.
exports('setContainerProperties', function(name, properties)
    local def = BT.ItemDef(name)
    if not def or type(properties) ~= 'table' then return false end
    def.container = def.container or { slots = 20, maxWeight = 20000 }
    def.stack = false
    for _, k in ipairs({ 'slots', 'maxWeight', 'weightMultiplier', 'blacklist' }) do
        if properties[k] ~= nil then def.container[k] = properties[k] end
    end
    return true
end)

---Loads a player's inventory (ox bridges call this on login; bt already does it itself).
exports('setPlayerInventory', function(playerData)
    local src = type(playerData) == 'table' and (playerData.source or playerData.id)
    if src and not BT.Players[src] then BT.LoadPlayer(src) end
end)

--------------------------------------------------------------------------------
-- Stashes / drops
--------------------------------------------------------------------------------
---CreateTemporaryStash({ label, slots, maxWeight|weight, items, groups, coords }) -> id
---In-memory only: never written to the database. Open it with openInventory('stash', id).
exports('CreateTemporaryStash', function(props)
    props = props or {}
    tempCounter = tempCounter + 1
    local id = props.id or ('temp_%d_%d'):format(os.time(), tempCounter)
    local cfg = {
        id = id,
        label = props.label or 'Stash',
        slots = math.floor(tonumber(props.slots) or 50),
        maxWeight = math.floor(tonumber(props.maxWeight or props.weight) or 100000),
        groups = props.groups,
        coords = pos(props.coords),
        radius = 4.0,
        temporary = true,
    }
    BT.Stashes[id] = cfg
    local inv = BT.NewInventory(id, 'stash', cfg.label, cfg.slots, cfg.maxWeight)
    inv.cfg, inv.coords, inv.radius, inv.temporary = cfg, cfg.coords, cfg.radius, true
    BT.Inventories[id] = inv
    eachItem(props.items, function(name, count, metadata) BT.AddItem(inv, name, count, metadata) end)
    return id
end)

---Removes an in-memory inventory (temporary stash, drop, ...) and closes it for any viewers.
exports('RemoveInventory', function(id)
    local inv = BT.Inventories[id]
    if not inv then return false end
    if inv.type == 'drop' then
        BT.RemoveDrop(inv)
    else
        for viewer in pairs(inv.viewers) do
            BT.CloseSecondary(viewer)
            TriggerClientEvent('bt-inventory:client:rightClosed', viewer, inv.id)
        end
    end
    BT.Inventories[id] = nil
    BT.Stashes[id] = nil
    return true
end)

local function newDrop(coords, slots, maxWeight, model)
    dropIdCounter = dropIdCounter + 1
    local inv = BT.NewInventory('drop:' .. dropIdCounter, 'drop', 'Drop', slots or Config.DropSlots, maxWeight or Config.DropMaxWeight)
    inv.coords = pos(coords)
    inv.radius = Config.DropRadius + 1.5
    inv.prop = model
    return inv
end

---CustomDrop(prefix, items, coords, slots, maxWeight, instance, model) -> drop id (nil if nothing could be added)
exports('CustomDrop', function(prefix, items, coords, slots, maxWeight, instance, model)
    if not coords then return nil end
    local inv = newDrop(coords, slots, maxWeight, model)
    eachItem(items, function(name, count, metadata) BT.AddItem(inv, name, count, metadata) end)
    if not next(inv.items) then return nil end
    BT.RegisterDrop(inv)
    return inv.id
end)

---Drops everything a player carries (pockets and equipment) at their feet.
exports('CreateDropFromPlayer', function(src)
    local pinv = BT.Players[src]
    local ped = GetPlayerPed(src)
    if not pinv or not ped or ped == 0 then return nil end
    local inv = newDrop(GetEntityCoords(ped))
    local moved = {}
    for slot, item in pairs(pinv.items) do moved[#moved + 1] = { slot = slot, item = item } end
    for _, m in ipairs(moved) do
        local ok = BT.AddItem(inv, m.item.name, m.item.count, m.item.metadata)
        if ok then
            pinv.items[m.slot] = nil
            pinv.locks[m.slot] = nil
            if m.slot > UBASE and BT.UtilityBySlot[m.slot] then
                TriggerClientEvent('bt-inventory:client:utility', src, BT.UtilityBySlot[m.slot].key, nil)
            end
        end
    end
    BT.Touch(pinv)
    BT.Sync(pinv)
    if not next(inv.items) then return nil end
    BT.RegisterDrop(inv)
    return inv.id
end)

--------------------------------------------------------------------------------
-- Confiscate / return (persisted as the stash `confiscated:<identifier>`)
--------------------------------------------------------------------------------
local function confiscationStash(pinv)
    local id = 'confiscated:' .. pinv.identifier
    if not BT.Stashes[id] then BT.RegisterStash(id, 'Confiscated', 200, 10000000) end
    return BT.GetInventory(id)
end

exports('ConfiscateInventory', function(src)
    local pinv = BT.Players[src]
    if not pinv then return false end
    local stash = confiscationStash(pinv)
    if not stash then return false end
    local moved = {}
    for slot, item in pairs(pinv.items) do moved[#moved + 1] = { slot = slot, item = item } end
    for _, m in ipairs(moved) do
        if BT.AddItem(stash, m.item.name, m.item.count, m.item.metadata) then
            pinv.items[m.slot] = nil
            pinv.locks[m.slot] = nil
            if m.slot > UBASE and BT.UtilityBySlot[m.slot] then
                TriggerClientEvent('bt-inventory:client:utility', src, BT.UtilityBySlot[m.slot].key, nil)
            end
        end
    end
    BT.Touch(pinv)
    BT.Sync(pinv)
    BT.Touch(stash)
    BT.Save(stash)
    return true
end)

exports('ReturnInventory', function(src)
    local pinv = BT.Players[src]
    if not pinv then return false end
    local stash = confiscationStash(pinv)
    if not stash then return false end
    local moved = {}
    for slot, item in pairs(stash.items) do moved[#moved + 1] = { slot = slot, item = item } end
    for _, m in ipairs(moved) do
        if BT.AddItem(pinv, m.item.name, m.item.count, m.item.metadata) then
            stash.items[m.slot] = nil
        end
    end
    BT.Touch(pinv)
    BT.Sync(pinv)
    BT.Touch(stash)
    BT.Save(stash)
    return true
end)

--------------------------------------------------------------------------------
-- Forcing an inventory open for a player (skips group / distance checks)
--------------------------------------------------------------------------------
local function forceOpen(src, invType, id, data)
    if not BT.Players[src] then return false, 'not_loaded' end
    local inv, err
    if invType == 'player' then
        inv = BT.Players[tonumber(id)]
        if not inv then err = 'no_target' end
    elseif invType == 'stash' and type(id) == 'string' then
        inv = BT.GetInventory(id)
        if not inv then err = 'invalid_stash' end
    else
        local opener = BT.Types[invType]
        if not opener then return false, 'invalid_type' end
        inv, err = opener(src, id, data)
    end
    if not inv then return false, err end
    BT.CloseSecondary(src)
    BT.Attach(src, inv)
    TriggerClientEvent('bt-inventory:client:open', src, BT.Payload(src))
    return true
end

exports('forceOpenInventory', function(src, invType, data)
    local id = data
    if type(data) == 'table' then id = data.id or data.slot end
    return forceOpen(src, invType, id, type(data) == 'table' and data or nil)
end)

---InspectInventory(src, target) — admin view of another player's pockets.
exports('InspectInventory', function(src, target)
    return forceOpen(src, 'player', target)
end)
