--------------------------------------------------------------------------------
-- Admin commands (ox_inventory-compatible names). Restricted to ACE group.admin.
--   /additem (/giveitem) <playerId> <item> [count]
--   /removeitem <playerId> <item> [count]
--   /clearinv [playerId]
--------------------------------------------------------------------------------

local function target(args, src)
    local id = tonumber(args.target) or src
    return id, BT.Players[id]
end

lib.addCommand({ 'additem', 'giveitem' }, {
    help = 'Give an item to a player',
    params = {
        { name = 'target', type = 'playerId', help = 'Target player server id' },
        { name = 'item', type = 'string', help = 'Item name' },
        { name = 'count', type = 'number', help = 'Amount (default 1)', optional = true },
    },
    restricted = 'group.admin',
}, function(source, args)
    local id, inv = target(args, source)
    local def = BT.ItemDef(args.item)
    if not inv then return lib.notify(source, { type = 'error', description = 'Player inventory not loaded.' }) end
    if not def then return lib.notify(source, { type = 'error', description = ('Unknown item "%s".'):format(args.item) }) end
    local ok, err = BT.AddItem(inv, def.name, args.count or 1)
    if ok then BT.Sync(inv) end
    lib.notify(source, { type = ok and 'success' or 'error', description = ok and ('Gave %sx %s to %s.'):format(args.count or 1, def.name, id) or tostring(err) })
end)

lib.addCommand('removeitem', {
    help = 'Remove an item from a player',
    params = {
        { name = 'target', type = 'playerId', help = 'Target player server id' },
        { name = 'item', type = 'string', help = 'Item name' },
        { name = 'count', type = 'number', help = 'Amount (default 1)', optional = true },
    },
    restricted = 'group.admin',
}, function(source, args)
    local id, inv = target(args, source)
    local def = BT.ItemDef(args.item)
    if not inv or not def then return lib.notify(source, { type = 'error', description = 'Invalid player or item.' }) end
    local ok, err = BT.RemoveItem(inv, def.name, args.count or 1)
    if ok then BT.Sync(inv) end
    lib.notify(source, { type = ok and 'success' or 'error', description = ok and 'Item removed.' or tostring(err) })
end)

lib.addCommand('clearinv', {
    help = 'Clear a player inventory',
    params = { { name = 'target', type = 'playerId', help = 'Target player server id', optional = true } },
    restricted = 'group.admin',
}, function(source, args)
    local id = args.target or source
    if not BT.Players[id] then return lib.notify(source, { type = 'error', description = 'Player inventory not loaded.' }) end
	exports.ox_inventory:ClearInventory(id)
    lib.notify(source, { type = 'success', description = ('Cleared inventory of %s.'):format(id) })
end)
