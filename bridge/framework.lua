--------------------------------------------------------------------------------
-- bt-inventory framework bridge (server)
-- Qbox (qbx_core) | QBCore (qb-core) | ESX (es_extended) | Standalone
--
-- Every function below exists for every framework so the rest of the resource
-- never touches framework APIs directly:
--   Bridge.IsLoaded(src)                      -> boolean
--   Bridge.GetIdentifier(src)                 -> string|nil   (persistent character id)
--   Bridge.GetName(src)                       -> string
--   Bridge.GetGroups(src)                     -> { [jobOrGang] = grade }
--   Bridge.GetCash(src)                       -> number
--   Bridge.GetMoney(src, 'cash'|'bank')       -> number
--   Bridge.AddMoney(src, account, amount, reason)    -> boolean
--   Bridge.RemoveMoney(src, account, amount, reason) -> boolean
--   Bridge.UseItem(src, item)                 -> boolean  (runs a framework-registered usable item)
--   Bridge.RegisterUsable(name, cb)           -> registers cb(src, item) with the framework
--   Bridge.AddStatus(src, { hunger = n, thirst = n, stress = n })
--                                             -> applies an item's client.status (ox units: 1,000,000 = 100%)
--------------------------------------------------------------------------------

Bridge = {}

local function started(resource)
    return GetResourceState(resource) == 'started'
end

local function detect()
    if Config.Framework ~= 'auto' then return Config.Framework end
    if started('qbx_core') then return 'qbox' end
    if started('qb-core') then return 'qbcore' end
    if started('es_extended') then return 'esx' end
    return 'standalone'
end

Bridge.name = detect()

local function safe(fn, ...)
    local ok, a = pcall(fn, ...)
    if ok then return a end
end

---Builds the item table QBCore/Qbox usable-item callbacks expect.
local function qbItem(item)
    local def = BT.ItemDef(item.name) or {}
    return {
        name = item.name,
        label = def.label,
        amount = item.count,
        count = item.count,
        slot = item.slot,
        weight = def.weight,
        info = item.metadata or {},
        metadata = item.metadata or {},
        type = def.weapon and 'weapon' or 'item',
        unique = not def.stack,
        useable = true,
        shouldClose = def.close,
    }
end

--------------------------------------------------------------------------------
-- QBOX
--------------------------------------------------------------------------------
if Bridge.name == 'qbox' then
    local function player(src) return exports.qbx_core:GetPlayer(src) end

    function Bridge.IsLoaded(src)
        return player(src) ~= nil
    end

    function Bridge.GetIdentifier(src)
        local p = player(src)
        return p and p.PlayerData.citizenid
    end

    function Bridge.GetName(src)
        local p = player(src)
        if not p then return GetPlayerName(src) end
        local ci = p.PlayerData.charinfo
        return ('%s %s'):format(ci.firstname, ci.lastname)
    end

    function Bridge.GetGroups(src)
        local out = {}
        local p = player(src)
        if not p then return out end
        local data = p.PlayerData
        if data.job then out[data.job.name] = data.job.grade and data.job.grade.level or 0 end
        if data.gang and data.gang.name and data.gang.name ~= 'none' then
            out[data.gang.name] = data.gang.grade and data.gang.grade.level or 0
        end
        return out
    end

    function Bridge.GetMoney(src, account)
        local p = player(src)
        return p and p.PlayerData.money[account or 'cash'] or 0
    end

    function Bridge.AddMoney(src, account, amount, reason)
        local p = player(src)
        return p and p.Functions.AddMoney(account or 'cash', amount, reason or 'bt-inventory') or false
    end

    function Bridge.RemoveMoney(src, account, amount, reason)
        local p = player(src)
        return p and p.Functions.RemoveMoney(account or 'cash', amount, reason or 'bt-inventory') or false
    end

    local function canUse(name)
        local cb = safe(function() return exports.qbx_core:CanUseItem(name) end)
        if cb then return cb end
        return safe(function() return exports['qb-core']:GetCoreObject().Functions.CanUseItem(name) end)
    end

    function Bridge.UseItem(src, item)
        local cb = canUse(item.name)
        if not cb then return false end
        cb(src, qbItem(item))
        return true
    end

    function Bridge.RegisterUsable(name, cb)
        exports.qbx_core:CreateUseableItem(name, function(src, item)
            cb(src, item)
        end)
    end

    AddEventHandler('QBCore:Server:PlayerLoaded', function(p)
        local src = p and p.PlayerData and p.PlayerData.source
        if src then BT.OnLoaded(src) end
    end)
    AddEventHandler('QBCore:Server:OnPlayerUnload', function(src)
        BT.OnUnloaded(src)
    end)

--------------------------------------------------------------------------------
-- QBCORE
--------------------------------------------------------------------------------
elseif Bridge.name == 'qbcore' then
    local QBCore = exports['qb-core']:GetCoreObject()
    local function player(src) return QBCore.Functions.GetPlayer(src) end

    function Bridge.IsLoaded(src)
        return player(src) ~= nil
    end

    function Bridge.GetIdentifier(src)
        local p = player(src)
        return p and p.PlayerData.citizenid
    end

    function Bridge.GetName(src)
        local p = player(src)
        if not p then return GetPlayerName(src) end
        local ci = p.PlayerData.charinfo
        return ('%s %s'):format(ci.firstname, ci.lastname)
    end

    function Bridge.GetGroups(src)
        local out = {}
        local p = player(src)
        if not p then return out end
        local data = p.PlayerData
        if data.job then out[data.job.name] = data.job.grade and data.job.grade.level or 0 end
        if data.gang and data.gang.name and data.gang.name ~= 'none' then
            out[data.gang.name] = data.gang.grade and data.gang.grade.level or 0
        end
        return out
    end

    function Bridge.GetMoney(src, account)
        local p = player(src)
        return p and p.PlayerData.money[account or 'cash'] or 0
    end

    function Bridge.AddMoney(src, account, amount, reason)
        local p = player(src)
        return p and p.Functions.AddMoney(account or 'cash', amount, reason or 'bt-inventory') or false
    end

    function Bridge.RemoveMoney(src, account, amount, reason)
        local p = player(src)
        return p and p.Functions.RemoveMoney(account or 'cash', amount, reason or 'bt-inventory') or false
    end

    function Bridge.UseItem(src, item)
        local cb = QBCore.Functions.CanUseItem(item.name)
        if not cb then return false end
        cb(src, qbItem(item))
        return true
    end

    function Bridge.RegisterUsable(name, cb)
        QBCore.Functions.CreateUseableItem(name, function(src, item)
            cb(src, item)
        end)
    end

    AddEventHandler('QBCore:Server:PlayerLoaded', function(p)
        local src = p and p.PlayerData and p.PlayerData.source
        if src then BT.OnLoaded(src) end
    end)
    AddEventHandler('QBCore:Server:OnPlayerUnload', function(src)
        BT.OnUnloaded(src)
    end)

--------------------------------------------------------------------------------
-- ESX
--------------------------------------------------------------------------------
elseif Bridge.name == 'esx' then
    local ESX = exports['es_extended']:getSharedObject()
    local function player(src) return ESX.GetPlayerFromId(src) end

    function Bridge.IsLoaded(src)
        return player(src) ~= nil
    end

    function Bridge.GetIdentifier(src)
        local p = player(src)
        return p and p.identifier
    end

    function Bridge.GetName(src)
        local p = player(src)
        return p and (p.getName and p.getName() or p.name) or GetPlayerName(src)
    end

    function Bridge.GetGroups(src)
        local out = {}
        local p = player(src)
        if not p then return out end
        local job = p.getJob and p.getJob() or p.job
        if job and job.name then out[job.name] = tonumber(job.grade) or 0 end
        return out
    end

    local function accountName(account)
        if account == 'cash' or account == nil then return 'money' end
        return account
    end

    function Bridge.GetMoney(src, account)
        local p = player(src)
        if not p then return 0 end
        local acc = p.getAccount(accountName(account))
        return acc and acc.money or 0
    end

    function Bridge.AddMoney(src, account, amount)
        local p = player(src)
        if not p then return false end
        p.addAccountMoney(accountName(account), amount)
        return true
    end

    function Bridge.RemoveMoney(src, account, amount)
        local p = player(src)
        if not p then return false end
        if Bridge.GetMoney(src, account) < amount then return false end
        p.removeAccountMoney(accountName(account), amount)
        return true
    end

    function Bridge.UseItem(src, item)
        local ran = false
        local ok = pcall(function()
            if ESX.UsableItemsCallbacks and ESX.UsableItemsCallbacks[item.name] then
                ESX.UseItem(src, item.name, item.metadata)
                ran = true
            end
        end)
        return ok and ran
    end

    function Bridge.RegisterUsable(name, cb)
        ESX.RegisterUsableItem(name, function(src)
            cb(src, { name = name })
        end)
    end

    AddEventHandler('esx:playerLoaded', function(src)
        BT.OnLoaded(src)
    end)
    AddEventHandler('esx:playerDropped', function(src)
        BT.OnUnloaded(src)
    end)

--------------------------------------------------------------------------------
-- STANDALONE
--------------------------------------------------------------------------------
else
    function Bridge.IsLoaded(src)
        return GetPlayerName(src) ~= nil
    end

    function Bridge.GetIdentifier(src)
        return GetPlayerIdentifierByType(src, 'license') or GetPlayerIdentifierByType(src, 'fivem')
    end

    function Bridge.GetName(src)
        return GetPlayerName(src) or ('Player ' .. tostring(src))
    end

    function Bridge.GetGroups()
        return {}
    end

    function Bridge.GetMoney(src, account)
        if account == 'bank' or not Config.StandaloneCashItem then return 0 end
        local inv = BT.Players[src]
        return inv and BT.GetCount(inv, Config.StandaloneCashItem) or 0
    end

    function Bridge.AddMoney(src, account, amount)
        if account == 'bank' or not Config.StandaloneCashItem then return false end
        local inv = BT.Players[src]
        if not inv then return false end
        local ok = BT.AddItem(inv, Config.StandaloneCashItem, amount)
        if ok then BT.Sync(inv) end
        return ok
    end

    function Bridge.RemoveMoney(src, account, amount)
        if account == 'bank' or not Config.StandaloneCashItem then return false end
        local inv = BT.Players[src]
        if not inv then return false end
        local ok = BT.RemoveItem(inv, Config.StandaloneCashItem, amount)
        if ok then BT.Sync(inv) end
        return ok
    end

    function Bridge.UseItem()
        return false
    end

    function Bridge.RegisterUsable(name, cb)
        BT.Usable[name] = cb
    end

    -- Standalone has no "character loaded" event: the client tells us when it is ready.
    RegisterNetEvent('bt-inventory:server:playerReady', function()
        local src = source
        if BT.Players[src] then
            TriggerClientEvent('bt-inventory:client:init', src, BT.Snapshot(BT.Players[src], src))
        else
            BT.OnLoaded(src)
        end
    end)

    AddEventHandler('playerDropped', function()
        BT.OnUnloaded(source)
    end)
end

--------------------------------------------------------------------------------
-- Needs (item client.status). Values use ox_inventory / esx_status units, where
-- 1,000,000 is 100%. Values between -100 and 100 are read as percentages already.
--------------------------------------------------------------------------------
local function percent(value)
    value = tonumber(value) or 0
    if value > 100 or value < -100 then value = value / 10000 end
    return value
end

local function clamp(v) return math.max(0, math.min(100, v)) end

function Bridge.AddStatus(src, status)
    if type(status) ~= 'table' then return end

    if Bridge.name == 'esx' then
        for name, value in pairs(status) do
            value = tonumber(value) or 0
            if value > 0 then
                TriggerClientEvent('esx_status:add', src, name, value)
            elseif value < 0 then
                TriggerClientEvent('esx_status:remove', src, name, -value)
            end
        end
        return
    end

    if Bridge.name == 'qbox' or Bridge.name == 'qbcore' then
        local p = Bridge.name == 'qbox' and exports.qbx_core:GetPlayer(src)
            or exports['qb-core']:GetCoreObject().Functions.GetPlayer(src)
        if not p then return end
        local md = p.PlayerData.metadata or {}
        local changed = false
        for name, value in pairs(status) do
            if name == 'hunger' or name == 'thirst' or name == 'stress' then
                local current = tonumber(md[name]) or (name == 'stress' and 0 or 100)
                local new = clamp(current + percent(value))
                p.Functions.SetMetaData(name, new)
                Player(src).state:set(name, new, true)
                md[name] = new
                changed = true
            end
        end
        if changed then
            TriggerClientEvent('hud:client:UpdateNeeds', src, md.hunger or 100, md.thirst or 100)
            if status.stress then TriggerClientEvent('hud:client:UpdateStress', src, md.stress or 0) end
        end
        return
    end

    -- Standalone: state bags are the source of truth (read by bt-hud and most standalone HUDs)
    local state = Player(src).state
    for name, value in pairs(status) do
        local current = tonumber(state[name]) or (name == 'stress' and 0 or 100)
        state:set(name, clamp(current + percent(value)), true)
    end
end

function Bridge.GetCash(src)
    return Bridge.GetMoney(src, 'cash')
end

---True if the player holds one of the groups in `required`.
---`required` can be a string, an array of names, or { name = minGrade }.
function Bridge.HasGroup(src, required)
    if not required then return true end
    local groups = Bridge.GetGroups(src)
    if type(required) == 'string' then
        return groups[required] ~= nil
    end
    for k, v in pairs(required) do
        if type(k) == 'number' then
            if groups[v] ~= nil then return true end
        elseif groups[k] ~= nil and groups[k] >= v then
            return true
        end
    end
    return false
end

-- Framework events other resources rely on for non-qb/esx setups.
if Bridge.name == 'qbox' or Bridge.name == 'qbcore' then
    -- QB-style playerDropped is handled by the framework through OnPlayerUnload,
    -- but we always save on a raw disconnect as well.
    AddEventHandler('playerDropped', function()
        BT.OnUnloaded(source)
    end)
end

print(('[bt-inventory] framework bridge: %s'):format(Bridge.name))
