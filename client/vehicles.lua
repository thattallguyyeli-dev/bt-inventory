--------------------------------------------------------------------------------
-- Vehicle trunks and gloveboxes (client)
--   * open key in a vehicle -> glovebox; standing at an unlocked boot -> trunk
--   * ox_target "Open trunk" option on every vehicle
--   * opens/shuts the boot (or bonnet for front-trunk cars) and closes the inventory
--     when you walk away or leave the vehicle
-- The server checks distance, locks, seat and size again on every open.
--------------------------------------------------------------------------------

local Vehicles = lib.load('data.vehicles') or {}
Vehicles.Storage = Vehicles.Storage or {}
local cfg = Config.Vehicles

local function hasStorage(kind, veh)
    local model = GetEntityModel(veh)
    local storage = Vehicles.Storage[model]
    if storage == 0 then return false end
    if kind == 'trunk' and storage == 1 then return false end
    if kind == 'glovebox' and storage == 2 then return false end
    local list = Vehicles[kind] or {}
    return (list.models and list.models[model]) ~= nil or list[GetVehicleClass(veh)] ~= nil
end

---World position of the boot (or the bonnet for Storage = 3) and the door index to open.
local function bootPoint(veh)
    local min, max = GetModelDimensions(GetEntityModel(veh))
    if Vehicles.Storage[GetEntityModel(veh)] == 3 then
        return GetOffsetFromEntityInWorldCoords(veh, 0.0, max.y + 0.3, 0.0), 4
    end
    return GetOffsetFromEntityInWorldCoords(veh, 0.0, min.y - 0.3, 0.0), 5
end

local function atBoot(veh)
    local point = bootPoint(veh)
    return #(GetEntityCoords(cache.ped) - point) <= cfg.bootDistance
end

local function canOpenTrunk(veh)
    return veh and veh ~= 0 and DoesEntityExist(veh) and not cache.vehicle
        and hasStorage('trunk', veh)
        and (not cfg.checkLocks or GetVehicleDoorLockStatus(veh) < 2)
        and atBoot(veh)
end

---Opens a vehicle's trunk or glovebox. Returns true if the inventory opened.
function BTC.OpenVehicle(kind, veh)
    if not veh or veh == 0 or not DoesEntityExist(veh) or not NetworkGetEntityIsNetworked(veh) then return false end
    if not hasStorage(kind, veh) then
        lib.notify({ description = Config.Text.no_storage, type = 'error' })
        return false
    end

    local netId = VehToNet(veh)
    if not BTC.OpenInventory(kind, netId, { netid = netId, class = GetVehicleClass(veh) }) then return false end

    local door
    if kind == 'trunk' then
        local _, d = bootPoint(veh)
        if GetIsDoorValid(veh, d) then
            door = d
            SetVehicleDoorOpen(veh, door, false, false)
        end
        TaskTurnPedToFaceEntity(cache.ped, veh, 800)
    end

    CreateThread(function()
        while BTC.IsOpen() do
            if not DoesEntityExist(veh) then break end
            local stillThere
            if kind == 'glovebox' then
                stillThere = cache.vehicle == veh
            else
                stillThere = not cache.vehicle
                    and #(GetEntityCoords(cache.ped) - bootPoint(veh)) <= cfg.bootDistance + 1.5
            end
            if not stillThere then
                BTC.CloseInventory()
                break
            end
            Wait(300)
        end
        if door and DoesEntityExist(veh) then SetVehicleDoorShut(veh, door, false) end
    end)
    return true
end

---Glovebox if seated in a vehicle with one, trunk if standing at an openable boot.
---Returns true if a vehicle inventory opened (used by the open key).
function BTC.OpenNearbyVehicle()
    if not cfg.openKey then return false end
    if cache.vehicle then
        if hasStorage('glovebox', cache.vehicle) then return BTC.OpenVehicle('glovebox', cache.vehicle) end
        return false
    end
    local veh = lib.getClosestVehicle(GetEntityCoords(cache.ped), 6.0, false)
    if canOpenTrunk(veh) then return BTC.OpenVehicle('trunk', veh) end
    return false
end

---openInventory('trunk' | 'glovebox', { netid = ... }) from other resources (ox convention).
---Without a netid it uses the current vehicle (glovebox) or the closest one (trunk).
function BTC.OpenVehicleFromExport(kind, data)
    local netId = type(data) == 'table' and (data.netid or data.netId) or (type(data) == 'number' and data) or nil
    local veh = netId and NetToVeh(netId)
    if not veh or veh == 0 then
        veh = kind == 'glovebox' and cache.vehicle or lib.getClosestVehicle(GetEntityCoords(cache.ped), 6.0, false)
    end
    return BTC.OpenVehicle(kind, veh)
end

if GetResourceState('ox_target') == 'started' then
    exports.ox_target:addGlobalVehicle({
        {
            name = 'bt_trunk',
            icon = 'fa-solid fa-car-rear',
            label = 'Open trunk',
            distance = 3.0,
            canInteract = function(entity) return canOpenTrunk(entity) end,
            onSelect = function(data) BTC.OpenVehicle('trunk', data.entity) end,
        },
    })
end
