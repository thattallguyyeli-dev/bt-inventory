--------------------------------------------------------------------------------
-- ox_inventory-compatible client exports
--------------------------------------------------------------------------------

---openInventory(invType, data)
---  openInventory()                       your own inventory (+ nearest ground drop)
---  openInventory('player', serverId)     search another player
---  openInventory('stash', 'stash_id')    registered stash (or { id = ... })
---  openInventory('container', slot)      a container item in your pockets
---  openInventory('drop', 'drop:3')       a ground drop
---  openInventory('trunk', { netid = n })  a vehicle trunk (or 'glovebox'); no netid = nearest vehicle
exports('openInventory', function(invType, data)
    if invType == 'trunk' or invType == 'glovebox' then
        return BTC.OpenVehicleFromExport(invType, data)
    end
    local id = data
    if type(data) == 'table' then id = data.id or data.slot end
    return BTC.OpenInventory(invType, id, type(data) == 'table' and data or nil)
end)

exports('closeInventory', function()
    BTC.CloseInventory()
end)

exports('useSlot', function(slot)
    return BTC.UseSlot(slot)
end)

local function getCurrentWeapon()
    local w = BTC.GetWeapon()
    if not w then return nil end
    local item = BTC.Slots[w.slot]
    return {
        name = w.name,
        slot = w.slot,
        hash = w.hash,
        metadata = item and item.metadata or w.metadata,
        label = Items[w.name] and Items[w.name].label or w.name,
    }
end
exports('GetCurrentWeapon', getCurrentWeapon)
exports('getCurrentWeapon', getCurrentWeapon)

exports('Items', function(name)
    if name then return BT.ItemDef(name) end
    return Items
end)

---ox_inventory-shaped copy of a slot: other scripts (pawnshops, crafting, jobs) read .label from it.
function BTC.SlotData(it, slot)
    local def = BT.ItemDef(it.name) or {}
    return {
        name = it.name,
        label = (it.metadata and it.metadata.label) or def.label or it.name,
        count = it.count,
        slot = slot or it.slot,
        metadata = it.metadata,
        weight = it.weight,
        stack = def.stack,
        close = def.close,
        description = (it.metadata and it.metadata.description) or def.description,
    }
end

exports('GetPlayerItems', function()
    local out = {}
    for slot, item in pairs(BTC.Slots) do out[slot] = BTC.SlotData(item, slot) end
    return out
end)

exports('GetItemCount', function(name, metadata, strict)
    local def = BT.ItemDef(name)
    if not def then return 0 end
    local total = 0
    for _, item in pairs(BTC.Slots) do
        if item.name == def.name then
            local match
            if strict then match = BT.MetaEqual(item.metadata, metadata or {})
            else match = BT.MetaMatches(item.metadata, metadata) end
            if match then total = total + item.count end
        end
    end
    return total
end)

---Search(searchType, item, metadata) — 'slots' returns slot data, 'count' returns totals.
exports('Search', function(searchType, item, metadata)
    local single = type(item) == 'string'
    local names = single and { item } or item
    local out = {}
    for _, name in ipairs(names) do
        local def = BT.ItemDef(name)
        local list, count = {}, 0
        if def then
            local slots = {}
            for slot, it in pairs(BTC.Slots) do
                if it.name == def.name and BT.MetaMatches(it.metadata, metadata) then slots[#slots + 1] = slot end
            end
            table.sort(slots)
            for _, slot in ipairs(slots) do
                local it = BTC.Slots[slot]
                count = count + it.count
                list[#list + 1] = {
                    name = it.name,
                    label = (it.metadata and it.metadata.label) or def.label,
                    count = it.count,
                    slot = slot,
                    metadata = it.metadata,
                    weight = it.weight,
                }
            end
        end
        out[name] = searchType == 'slots' and list or count
    end
    if single then return out[item] end
    return out
end)

---displayMetadata('key', 'Label')
---displayMetadata({ key = 'Label', other = 'Other label' })
---displayMetadata({ { metadata = 'key', value = 'Label' } })
exports('displayMetadata', function(metadata, value)
    if type(metadata) == 'string' then
        if value then BTC.Labels[metadata] = value end
    elseif type(metadata) == 'table' then
        for k, v in pairs(metadata) do
            if type(k) == 'number' and type(v) == 'table' then
                if v.metadata and v.value then BTC.Labels[v.metadata] = v.value end
            elseif type(k) == 'string' then
                BTC.Labels[k] = v
            end
        end
    end
    SendNUIMessage({ action = 'labels', data = BTC.Labels })
end)

exports('GetUtility', function(key)
    return BTC.GetUtility(key)
end)
