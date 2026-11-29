--------------------------------------------------------------------------------
-- Map locations: data/stashes.lua, data/evidence.lua and the group list the client
-- needs to decide which blips/targets to show (client/locations.lua).
--------------------------------------------------------------------------------

local function loadData(name)
    local ok, data = pcall(lib.load, 'data.' .. name)
    if not ok or type(data) ~= 'table' then
        print(('[bt-inventory] data/%s.lua could not be loaded: %s'):format(name, tostring(data)))
        return {}
    end
    return data
end

--------------------------------------------------------------------------------
-- Stashes
--------------------------------------------------------------------------------
do
    local count = 0
    for _, s in ipairs(loadData('stashes')) do
        if type(s.name) == 'string' then
            BT.RegisterStash(s.name, s.label, s.slots, s.weight or s.maxWeight, s.owner, s.groups, s.coords)
            count = count + 1
        end
    end
    print(('[bt-inventory] registered %d stashes from data/stashes.lua'):format(count))
end

--------------------------------------------------------------------------------
-- Police evidence: openInventory('policeevidence', lockerNumber) -> stash `evidence-<n>`
-- (same ids ox_inventory used, so /btmigrate stashes carries them over).
--------------------------------------------------------------------------------
local EvidencePoints = {}
for _, e in ipairs(loadData('evidence')) do
    if e.coords then EvidencePoints[#EvidencePoints + 1] = e.coords end
end

BT.RegisterType('policeevidence', function(src, id)
    local cfg = Config.Evidence
    if not Bridge.HasGroup(src, cfg.groups) then return nil, 'no_access' end

    local n = tonumber(id)
    if not n or n < 1 or n ~= math.floor(n) or n > cfg.maxLocker then return nil, 'invalid_stash' end

    local near = false
    for i = 1, #EvidencePoints do
        if BT.NearCoords(src, EvidencePoints[i], cfg.distance) then near = true break end
    end
    if not near then return nil, 'too_far' end

    local stashId = ('evidence-%d'):format(n)
    if not BT.Stashes[stashId] then
        -- No coords (it is reachable from every evidence point); groups still gate a
        -- direct openInventory('stash', 'evidence-N').
        BT.RegisterStash(stashId, ('Evidence Locker %d'):format(n), cfg.slots, cfg.weight, nil, cfg.groups)
    end
    return BT.LoadStash(stashId, BT.Stashes[stashId])
end)

--------------------------------------------------------------------------------
-- The player's own groups, so the client can hide blips/targets they cannot use.
-- The server still checks access on every open; this is cosmetic.
--------------------------------------------------------------------------------
lib.callback.register('bt-inventory:server:getGroups', function(src)
    return Bridge.GetGroups(src) or {}
end)
