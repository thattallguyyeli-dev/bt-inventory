--------------------------------------------------------------------------------
-- Additional ox_inventory-compatible client exports (see also client/exports.lua).
--------------------------------------------------------------------------------

exports('ItemList', function(name)
    if name then return BT.ItemDef(name) end
    return Items
end)

local function matching(item, metadata, strict)
    local def = BT.ItemDef(item)
    local out = {}
    if not def then return out end
    for slot, it in pairs(BTC.Slots) do
        if it.name == def.name then
            local ok
            if strict then ok = BT.MetaEqual(it.metadata, metadata or {}) else ok = BT.MetaMatches(it.metadata, metadata) end
            if ok then out[#out + 1] = slot end
        end
    end
    table.sort(out)
    return out
end

exports('GetSlotWithItem', function(item, metadata, strict)
    local slot = matching(item, metadata, strict)[1]
    if not slot then return nil end
    local it = BTC.Slots[slot]
    return BTC.SlotData(it, slot)
end)

exports('GetSlotIdWithItem', function(item, metadata, strict)
    return matching(item, metadata, strict)[1]
end)

exports('GetSlotsWithItem', function(item, metadata, strict)
    local out = {}
    for _, slot in ipairs(matching(item, metadata, strict)) do
        local it = BTC.Slots[slot]
        out[#out + 1] = BTC.SlotData(it, slot)
    end
    return out
end)

exports('GetPlayerWeight', function()
    return (BTC.GetWeights())
end)

exports('GetPlayerMaxWeight', function()
    return select(2, BTC.GetWeights())
end)

exports('openNearbyInventory', function()
    local player = lib.getClosestPlayer(GetEntityCoords(cache.ped), Config.PlayerSearch.distance, false)
    if not player then return BTC.Notify and BTC.Notify(BT.T('no_target')) end
    return BTC.OpenInventory('player', GetPlayerServerId(player))
end)

exports('giveItemToTarget', function(serverId, slotId, count)
    return lib.callback.await('bt-inventory:server:give', false, { target = serverId, slot = slotId, count = count })
end)

-- ox_lib wrappers (ox_inventory's own versions are thin wrappers too)
exports('Keyboard', lib.inputDialog)
exports('Progress', function(options, completed)
    local success = lib.progressBar(options)
    if completed then completed(not success) end
end)
exports('CancelProgress', lib.cancelProgress)
exports('ProgressActive', lib.progressActive)
exports('notify', function(data) lib.notify(data) end)

-- Accepted so scripts that configure ox_inventory do not error; bt-inventory has no equivalent behaviour.
exports('setGetPlayerNameMethod', function() end)
exports('suppressItemNotifications', function() end)

--------------------------------------------------------------------------------
-- ox_inventory:disarm -- other scripts (laststand, robberies) trigger this to holster.
--------------------------------------------------------------------------------
RegisterNetEvent('ox_inventory:disarm', function()
    if BTC.GetWeapon() then BTC.Unequip() end
    SetCurrentPedWeapon(cache.ped, `WEAPON_UNARMED`, true)
end)
