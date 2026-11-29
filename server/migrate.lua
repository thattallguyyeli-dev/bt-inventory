--------------------------------------------------------------------------------
-- ox_inventory -> bt-inventory data migration
--
--   /btmigrate scan                 dry run of everything, writes nothing
--   /btmigrate players [overwrite]  players.inventory      -> bt_inventory_players
--   /btmigrate stashes [overwrite]  ox_inventory table     -> bt_inventory_stashes
--   /btmigrate vehicles [overwrite] vehicle trunk/glovebox -> bt_inventory_stashes
--                                   (ids `trunk:<plate>` / `glovebox:<plate>`)
--   /btmigrate all [overwrite]      all three
--
-- Run it from the server console with NO players online, and back up your database first.
-- Existing bt-inventory rows are kept unless you pass `overwrite`.
-- Items bt-inventory does not define are still copied (kept as unusable "orphans" until you
-- add the item), and are listed in the report.
--------------------------------------------------------------------------------

local function say(src, msg)
    print('[bt-inventory:migrate] ' .. msg)
    if src and src > 0 then lib.notify(src, { description = msg, type = 'inform' }) end
end

local function newStats()
    return { rows = 0, written = 0, existing = 0, bad = 0, empty = 0, unknown = {}, skipped = {} }
end

---Converts an ox inventory JSON string into bt's JSON format. Returns json | nil.
local function normalise(raw, stats, keepMoney)
    local ok, list = pcall(json.decode, raw)
    if not ok or type(list) ~= 'table' then stats.bad = stats.bad + 1 return nil end
    local out = {}
    for _, e in pairs(list) do
        if type(e) == 'table' and type(e.name) == 'string' then
            local lname = e.name:lower()
            if not (keepMoney and lname == 'money') and Config.Migration.skipItems[lname] then
                stats.skipped[lname] = (stats.skipped[lname] or 0) + (tonumber(e.count) or 1)
            else
                if not BT.ItemDef(e.name) then stats.unknown[e.name] = (stats.unknown[e.name] or 0) + 1 end
                out[#out + 1] = {
                    slot = tonumber(e.slot),
                    name = e.name,
                    count = math.max(1, math.floor(tonumber(e.count) or 1)),
                    metadata = type(e.metadata) == 'table' and e.metadata or {},
                }
            end
        end
    end
    if #out == 0 then stats.empty = stats.empty + 1 return nil end
    return json.encode(out)
end

local function existingSet(query)
    local set = {}
    for _, r in ipairs(MySQL.query.await(query) or {}) do set[r.k] = true end
    return set
end

local function report(src, title, stats, dry)
    say(src, ('%s: %d rows, %s %d, kept existing %d, empty %d, unreadable %d'):format(
        title, stats.rows, dry and 'would write' or 'wrote', stats.written, stats.existing, stats.empty, stats.bad))
    local unknown = {}
    for name, n in pairs(stats.unknown) do unknown[#unknown + 1] = { name = name, n = n } end
    table.sort(unknown, function(a, b) return a.n > b.n end)
    if #unknown > 0 then
        local parts = {}
        for i = 1, math.min(15, #unknown) do parts[#parts + 1] = ('%s x%d'):format(unknown[i].name, unknown[i].n) end
        say(src, ('  %d item names are not defined in bt-inventory (kept as unusable): %s%s'):format(
            #unknown, table.concat(parts, ', '), #unknown > 15 and ', ...' or ''))
    end
    for name, n in pairs(stats.skipped) do say(src, ('  skipped %d x %s (framework-held account)'):format(n, name)) end
end

local function migratePlayers(src, dry, overwrite)
    local cfg = Config.Migration
    local stats = newStats()
    local ok, rows = pcall(MySQL.query.await, ('SELECT `%s` AS id, inventory FROM `%s` WHERE inventory IS NOT NULL AND inventory <> \'\' AND inventory <> \'[]\''):format(cfg.playerColumn, cfg.playerTable))
    if not ok then return say(src, 'players: could not read ' .. cfg.playerTable .. ' (' .. tostring(rows) .. ')') end
    local have = existingSet('SELECT identifier AS k FROM bt_inventory_players')
    for _, row in ipairs(rows or {}) do
        stats.rows = stats.rows + 1
        local data = normalise(row.inventory, stats)
        if data then
            if have[row.id] and not overwrite then
                stats.existing = stats.existing + 1
            else
                stats.written = stats.written + 1
                if not dry then
                    MySQL.update.await('INSERT INTO bt_inventory_players (identifier, inventory, locks) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE inventory = VALUES(inventory), locks = VALUES(locks)', { tostring(row.id), data, '[]' })
                end
            end
        end
    end
    report(src, 'players', stats, dry)
end

local function writeStash(dry, overwrite, have, stats, id, label, owner, raw)
    stats.rows = stats.rows + 1
    local data = normalise(raw, stats, true) -- stashes are not framework accounts, so money stays a real item
    if not data then return end
    if have[id] and not overwrite then stats.existing = stats.existing + 1 return end
    stats.written = stats.written + 1
    if not dry then
        MySQL.update.await('INSERT INTO bt_inventory_stashes (id, label, owner, inventory) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE inventory = VALUES(inventory)', { id, label, owner or '', data })
    end
end

local function migrateStashes(src, dry, overwrite, only)
    local stats = newStats()
    local ok, rows = pcall(MySQL.query.await, 'SELECT owner, name, data FROM ox_inventory WHERE data IS NOT NULL AND data <> \'\' AND data <> \'[]\'')
    if not ok then return say(src, 'stashes: ox_inventory table not found, nothing to do') end
    local have = existingSet('SELECT id AS k FROM bt_inventory_stashes')
    for _, row in ipairs(rows or {}) do
        local owner = row.owner or ''
        local id, label = row.name, row.name
        if only and row.name ~= only then goto continue end
        local plate = owner == '' and (row.name:match('^trunk(.+)$') or nil)
        local glovePlate = owner == '' and not plate and (row.name:match('^glove(.+)$') or nil)
        if plate then id, label = 'trunk:' .. BT.TrimPlate(plate), BT.TrimPlate(plate)
        elseif glovePlate then id, label = 'glovebox:' .. BT.TrimPlate(glovePlate), BT.TrimPlate(glovePlate)
        elseif owner ~= '' then id = row.name .. ':' .. owner end
        writeStash(dry, overwrite, have, stats, id, label, owner, row.data)
        ::continue::
    end
    report(src, 'stashes', stats, dry)
end

local function migrateVehicles(src, dry, overwrite)
    local stats = newStats()
    local tbl = Config.Migration.vehicleTable
    local ok, rows = pcall(MySQL.query.await, ('SELECT plate, trunk, glovebox FROM `%s` WHERE (trunk IS NOT NULL AND trunk <> \'\' AND trunk <> \'[]\') OR (glovebox IS NOT NULL AND glovebox <> \'\' AND glovebox <> \'[]\')'):format(tbl))
    if not ok then return say(src, 'vehicles: could not read ' .. tbl .. ' trunk/glovebox columns, nothing to do') end
    local have = existingSet('SELECT id AS k FROM bt_inventory_stashes')
    for _, row in ipairs(rows or {}) do
        local plate = BT.TrimPlate(row.plate)
        if row.trunk and row.trunk ~= '' then writeStash(dry, overwrite, have, stats, 'trunk:' .. plate, plate, '', row.trunk) end
        if row.glovebox and row.glovebox ~= '' then writeStash(dry, overwrite, have, stats, 'glovebox:' .. plate, plate, '', row.glovebox) end
    end
    report(src, 'vehicles', stats, dry)
end

lib.addCommand('btmigrate', {
    help = 'Migrate ox_inventory data into bt-inventory (scan | players | stashes | vehicles | all) [overwrite]',
    params = {
        { name = 'step', type = 'string', help = 'scan | players | stashes | vehicles | all' },
        { name = 'overwrite', type = 'string', help = 'overwrite existing bt-inventory rows', optional = true },
        { name = 'only', type = 'string', help = 'stashes step only: migrate just this ox_inventory stash name (e.g. safe_1)', optional = true },
    },
    restricted = 'group.admin',
}, function(source, args)
    local step = args.step:lower()
    local dry = step == 'scan'
    local overwrite = args.overwrite == 'overwrite'
    if step ~= 'scan' and step ~= 'players' and step ~= 'stashes' and step ~= 'vehicles' and step ~= 'all' then
        return say(source, 'Unknown step. Use: scan | players | stashes | vehicles | all')
    end
    if not dry and next(BT.Players) then
        return say(source, 'Players are online. Run this with an empty server (loaded inventories would overwrite the migrated data).')
    end
    if dry or step == 'players' or step == 'all' then migratePlayers(source, dry, overwrite) end
    if dry or step == 'stashes' or step == 'all' then migrateStashes(source, dry, overwrite, args.only) end
    if dry or step == 'vehicles' or step == 'all' then migrateVehicles(source, dry, overwrite) end
    say(source, dry and 'Scan finished, nothing was written.' or 'Migration finished.')
end)
