--------------------------------------------------------------------------------
-- Map locations: blips, shopkeeper peds and interaction zones for
--   data/shops.lua     shops (locations / targets / vending machine models)
--   data/stashes.lua   fixed stashes
--   data/evidence.lua  police evidence lockers
--
-- Uses ox_target when it is running, otherwise an [E] prompt (lib.points + TextUI).
-- Group checks here only hide things; the server checks access again on every open.
--------------------------------------------------------------------------------

local hasTarget = GetResourceState('ox_target') == 'started'

local function loadData(name)
    local ok, data = pcall(lib.load, 'data.' .. name)
    if not ok or type(data) ~= 'table' then
        print(('[bt-inventory] data/%s.lua could not be loaded: %s'):format(name, tostring(data)))
        return {}
    end
    return data
end

local Shops = loadData('shops')
local Stashes = loadData('stashes')
local Evidence = loadData('evidence')

--------------------------------------------------------------------------------
-- Player groups (job / gang), refreshed on load and job changes
--------------------------------------------------------------------------------
local Groups = {}

---Same rules as Bridge.HasGroup: a string, a list of names, or { name = minGrade }.
local function hasGroup(required)
    if not required then return true end
    if type(required) == 'string' then return Groups[required] ~= nil end
    for k, v in pairs(required) do
        if type(k) == 'number' then
            if Groups[v] ~= nil then return true end
        elseif Groups[k] ~= nil and Groups[k] >= v then
            return true
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- Interaction zones
--------------------------------------------------------------------------------
local Points = {}   -- lib.points used for peds and the no-ox_target fallback
local shownText

local function addZone(name, t, label, icon, canUse, onSelect)
    local loc = t.loc
    local minZ = t.minZ or (loc.z - 1.0)
    local maxZ = t.maxZ or (loc.z + 1.0)
    local distance = t.distance or 2.0

    if hasTarget then
        exports.ox_target:addBoxZone({
            name = name,
            coords = vec3(loc.x, loc.y, (minZ + maxZ) / 2),
            size = vec3(t.width or 1.0, t.length or 1.0, math.max(maxZ - minZ, 0.2)),
            rotation = t.heading or 0.0,
            debug = Config.DebugZones,
            options = {
                {
                    name = name,
                    icon = icon,
                    label = label,
                    distance = distance,
                    canInteract = function() return canUse() end,
                    onSelect = onSelect,
                },
            },
        })
        return
    end

    Points[#Points + 1] = lib.points.new({
        coords = vec3(loc.x, loc.y, loc.z),
        distance = distance + 1.0,
        nearby = function(self)
            local close = self.currentDistance <= distance and canUse()
            if close then
                if shownText ~= name then
                    lib.showTextUI(('[E] %s'):format(label))
                    shownText = name
                end
                if IsControlJustReleased(0, 38) then onSelect() end
            elseif shownText == name then
                lib.hideTextUI()
                shownText = nil
            end
        end,
        onExit = function()
            if shownText == name then
                lib.hideTextUI()
                shownText = nil
            end
        end,
    })
end

--------------------------------------------------------------------------------
-- Shopkeeper peds (spawned only while the player is nearby)
--------------------------------------------------------------------------------
local function addPed(t)
    local model = type(t.ped) == 'string' and joaat(t.ped) or t.ped

    Points[#Points + 1] = lib.points.new({
        coords = vec3(t.loc.x, t.loc.y, t.loc.z),
        distance = Config.ShopPedDistance or 40.0,
        onEnter = function(self)
            if self.entity or not IsModelValid(model) then return end
            if not pcall(lib.requestModel, model, 5000) then return end
            -- `loc` is a standing position (like /coords); CreatePed wants the feet.
            local ped = CreatePed(4, model, t.loc.x, t.loc.y, t.loc.z - 1.0, t.heading or 0.0, false, true)
            SetModelAsNoLongerNeeded(model)
            FreezeEntityPosition(ped, true)
            SetEntityInvincible(ped, true)
            SetBlockingOfNonTemporaryEvents(ped, true)
            if t.scenario then TaskStartScenarioInPlace(ped, t.scenario, 0, true) end
            self.entity = ped
        end,
        onExit = function(self)
            if self.entity and DoesEntityExist(self.entity) then DeleteEntity(self.entity) end
            self.entity = nil
        end,
    })
end

--------------------------------------------------------------------------------
-- Blips (rebuilt when groups change, so restricted shops only show for their groups)
--------------------------------------------------------------------------------
local Blips = {}

local function refreshBlips()
    for i = 1, #Blips do RemoveBlip(Blips[i]) end
    Blips = {}

    for _, shop in pairs(Shops) do
        if shop.blip and shop.locations and hasGroup(shop.groups) then
            for _, c in ipairs(shop.locations) do
                local blip = AddBlipForCoord(c.x, c.y, c.z)
                SetBlipSprite(blip, shop.blip.id)
                SetBlipColour(blip, shop.blip.colour or 0)
                SetBlipScale(blip, shop.blip.scale or 0.8)
                SetBlipDisplay(blip, 4)
                SetBlipAsShortRange(blip, true)
                BeginTextCommandSetBlipName('STRING')
                AddTextComponentSubstringPlayerName(shop.name or 'Shop')
                EndTextCommandSetBlipName(blip)
                Blips[#Blips + 1] = blip
            end
        end
    end
end

local refreshQueued = false
local function refreshGroups()
    if refreshQueued then return end
    refreshQueued = true
    SetTimeout(500, function()
        refreshQueued = false
        Groups = lib.callback.await('bt-inventory:server:getGroups', false) or {}
        refreshBlips()
    end)
end

for _, event in ipairs({
    'bt-inventory:client:init',
    'QBCore:Client:OnPlayerLoaded', 'QBCore:Client:OnJobUpdate', 'QBCore:Client:OnGangUpdate',
    'esx:playerLoaded', 'esx:setJob',
}) do
    RegisterNetEvent(event, refreshGroups)
end

--------------------------------------------------------------------------------
-- Build everything once
--------------------------------------------------------------------------------
local function defaultTarget(coords)
    return { loc = coords, length = 1.0, width = 1.0, minZ = coords.z - 1.0, maxZ = coords.z + 1.0, distance = 2.0 }
end

CreateThread(function()
    -- Shops
    for shopType, shop in pairs(Shops) do
        local label = shop.name or shopType
        local canUse = function() return hasGroup(shop.groups) end

        for i, coords in ipairs(shop.locations or {}) do
            local t = (shop.targets and shop.targets[i]) or defaultTarget(coords)
            addZone(('bt_shop_%s_%d'):format(shopType, i), t, label, 'fa-solid fa-basket-shopping', canUse, function()
                BTC.OpenInventory('shop', i, { type = shopType, id = i })
            end)
            if t.ped then addPed(t) end
        end

        if shop.model then
            if hasTarget then
                exports.ox_target:addModel(shop.model, {
                    {
                        name = 'bt_shop_' .. shopType,
                        icon = 'fa-solid fa-basket-shopping',
                        label = label,
                        distance = 1.5,
                        canInteract = canUse,
                        onSelect = function() BTC.OpenInventory('shop', nil, { type = shopType }) end,
                    },
                })
            elseif Config.Debug then
                print(('[bt-inventory] shop "%s" uses prop models and needs ox_target'):format(shopType))
            end
        end
    end

    -- Stashes
    for _, s in ipairs(Stashes) do
        if s.name and (s.target or s.coords) then
            local t = s.target or defaultTarget(s.coords)
            addZone('bt_stash_' .. s.name, t, t.label or s.label or 'Open stash', 'fa-solid fa-box-archive',
                function() return hasGroup(s.groups) end,
                function() BTC.OpenInventory('stash', s.name) end)
        end
    end

    -- Evidence lockers
    for i, e in ipairs(Evidence) do
        if e.coords then
            local t = e.target or {}
            t.loc = e.coords
            addZone(e.name or ('bt_evidence_' .. i), t, 'Open evidence locker', 'fa-solid fa-box-archive',
                function() return hasGroup(Config.Evidence.groups) end,
                function()
                    local input = lib.inputDialog('Evidence Locker', {
                        { type = 'number', label = 'Locker number', min = 1, max = Config.Evidence.maxLocker, required = true },
                    })
                    local n = input and tonumber(input[1])
                    if n then BTC.OpenInventory('policeevidence', math.floor(n)) end
                end)
        end
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for i = 1, #Blips do RemoveBlip(Blips[i]) end
    for i = 1, #Points do
        local p = Points[i]
        if p.entity and DoesEntityExist(p.entity) then DeleteEntity(p.entity) end
        p:remove()
    end
    if shownText then lib.hideTextUI() end
end)
