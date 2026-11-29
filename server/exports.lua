--------------------------------------------------------------------------------
-- ox_inventory-compatible server exports
-- Because fxmanifest declares `provide 'ox_inventory'`, other resources can keep
-- calling exports.ox_inventory:AddItem(...) and reach these functions.
--
-- `inv` may be: a player's server id, a stash id (string), 'player:<id>', or { id = ... }.
--------------------------------------------------------------------------------

local function getInv(inv)
    return BT.GetInventory(inv)
end

exports('Items', function(name)
    if name then return BT.ItemDef(name) end
    return Items
end)

exports('GetItem', function(inv, name, metadata, returnsCount)
    local i = getInv(inv)
    if not i then return returnsCount and 0 or nil end
    local count = BT.GetCount(i, name, metadata)
    if returnsCount then return count end
    local def = BT.ItemDef(name)
    if not def then return nil end
    local out = {}
    for k, v in pairs(def) do out[k] = v end
    out.count = count
    return out
end)

exports('GetInventory', function(inv)
    local i = getInv(inv)
    if not i then return nil end
    local items = {}
    for slot, item in pairs(i.items) do items[slot] = BT.SlotData(item, slot) end
    return {
        id = i.id,
        type = i.type,
        label = i.label,
        slots = i.slots,
        weight = i.weight,
        maxWeight = i.maxWeight,
        owner = i.owner or i.identifier,
        items = items,
    }
end)

exports('GetInventoryItems', function(inv)
    local i = getInv(inv)
    if not i then return nil end
    local items = {}
    for slot, item in pairs(i.items) do items[slot] = BT.SlotData(item, slot) end
    return items
end)

exports('AddItem', function(inv, item, count, metadata, slot, cb)
    local i = getInv(inv)
    if not i then
        if cb then cb(false, 'invalid_inventory') end
        return false, 'invalid_inventory'
    end
    local ok, res = BT.AddItem(i, item, count, metadata, slot)
    if ok then BT.Sync(i) end
    if cb then cb(ok, res) end
    return ok, res
end)

exports('RemoveItem', function(inv, item, count, metadata, slot, ignoreTotal)
    local i = getInv(inv)
    if not i then return false, 'invalid_inventory' end
    local ok, res = BT.RemoveItem(i, item, count, metadata, slot, ignoreTotal)
    if ok then BT.Sync(i) end
    return ok, res
end)

exports('CanCarryItem', function(inv, item, count, metadata)
    local i = getInv(inv)
    if not i then return false end
    return (BT.CanCarry(i, item, count, metadata))
end)

exports('CanCarryWeight', function(inv, weight)
    local i = getInv(inv)
    if not i then return false end
    return not i.maxWeight or i.maxWeight <= 0 or i.weight + (tonumber(weight) or 0) <= i.maxWeight
end)

exports('GetItemCount', function(inv, item, metadata, strict)
    local i = getInv(inv)
    if not i then return 0 end
    return BT.GetCount(i, item, metadata, strict)
end)

exports('Search', function(inv, searchType, item, metadata)
    local i = getInv(inv)
    if not i then return nil end
    return BT.Search(i, searchType, item, metadata)
end)

exports('GetSlot', function(inv, slot)
    local i = getInv(inv)
    local item = i and i.items[tonumber(slot)]
    if not item then return nil end
    return BT.SlotData(item, tonumber(slot))
end)

exports('GetSlotWithItem', function(inv, item, metadata, strict)
    local i = getInv(inv)
    if not i then return nil end
    local list = BT.Search(i, 'slots', item, metadata)
    return list and list[1]
end)

exports('GetSlotsWithItem', function(inv, item, metadata, strict)
    local i = getInv(inv)
    if not i then return nil end
    return BT.Search(i, 'slots', item, metadata)
end)

exports('GetEmptySlot', function(inv)
    local i = getInv(inv)
    return i and BT.EmptySlot(i) or nil
end)

---Replaces an item's metadata. Internal container keys are preserved.
exports('SetMetadata', function(inv, slot, metadata)
    local i = getInv(inv)
    slot = tonumber(slot)
    local item = i and slot and i.items[slot]
    if not item or type(metadata) ~= 'table' then return false end

    local old = item.metadata or {}
    local new = BT.DeepCopy(metadata)
    new.container = old.container
    new.cweight = old.cweight
    item.metadata = new
    BT.Touch(i)
    BT.Sync(i)
    return true
end)

---ClearInventory(inv, keep) — keep is an item name or an array of item names to retain.
exports('ClearInventory', function(inv, keep)
    local i = getInv(inv)
    if not i then return false end
    local keepSet = {}
    if type(keep) == 'string' then keepSet[keep] = true
    elseif type(keep) == 'table' then
        for _, name in ipairs(keep) do keepSet[name] = true end
    end

    for slot, item in pairs(i.items) do
        if not keepSet[item.name] then
            i.items[slot] = nil
            if i.type == 'player' then
                i.locks[slot] = nil
                local util = slot > Config.UtilitySlotBase and BT.UtilityBySlot[slot]
                if util then TriggerClientEvent('bt-inventory:client:utility', i.src, util.key, nil) end
            end
        end
    end
    BT.Touch(i)
    BT.Sync(i)
    return true
end)

exports('RegisterStash', function(id, label, slots, maxWeight, owner, groups, coords)
    BT.RegisterStash(id, label, slots, maxWeight, owner, groups, coords)
end)

---OpenContainer(source, slot) — opens the container item in `slot`, or the first container the player carries.
exports('OpenContainer', function(src, slot)
    local pinv = BT.Players[src]
    if not pinv then return false end
    slot = tonumber(slot)
    if not slot then
        local lowest
        for s, item in pairs(pinv.items) do
            local def = BT.ItemDef(item.name)
            if def and def.container and (not lowest or s < lowest) then lowest = s end
        end
        slot = lowest
    end
    if not slot then return false end

    local inv, err = BT.OpenContainerFromSlot(src, slot)
    if not inv then return false, err end
    BT.Attach(src, inv)
    TriggerClientEvent('bt-inventory:client:open', src, BT.Payload(src))
    return true
end)

---Forces a player's inventory window closed.
exports('CloseInventory', function(src)
    BT.CloseSecondary(src)
    TriggerClientEvent('bt-inventory:client:close', src)
end)

---RegisterUsableItem(name, cb) — cb(source, item) runs when the item is used from the inventory.
exports('RegisterUsableItem', function(name, cb)
    BT.Usable[name] = cb
end)

---RegisterInventoryType(type, opener) — lets other modules (trunks, shops) plug in secondary inventories.
exports('RegisterInventoryType', function(invType, opener)
    BT.RegisterType(invType, opener)
end)

exports('GetPlayerInventory', function(src)
    return BT.Players[src] ~= nil
end)
