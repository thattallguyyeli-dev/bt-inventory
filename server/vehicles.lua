--------------------------------------------------------------------------------
-- Vehicle trunks and gloveboxes
--
--   openInventory('trunk',    { netid = vehicleNetId })   (ox calling convention)
--   openInventory('glovebox', { netid = vehicleNetId })
--
-- Inventory ids are `trunk:<plate>` / `glovebox:<plate>` (plate trimmed), the same ids
-- /btmigrate writes. Owned vehicles (plate found in the vehicles table) are saved to
-- bt_inventory_stashes; anything else lives in memory until the vehicle is deleted.
-- Sizes come from data/vehicles.lua.
--------------------------------------------------------------------------------

local Vehicles = lib.load('data.vehicles') or {}
Vehicles.Storage = Vehicles.Storage or {}
Vehicles.trunk = Vehicles.trunk or {}
Vehicles.glovebox = Vehicles.glovebox or {}

local cfg = Config.Vehicles
local ownedTable = cfg.ownedTable or (Bridge.name == 'esx' and 'owned_vehicles' or 'player_vehicles')

local LABEL = { trunk = 'Trunk', glovebox = 'Glovebox' }
local ModelClass = {}   -- [model] = class, first value a client reported for that model

local function trim(s)
    return (tostring(s or ''):gsub('^%s+', ''):gsub('%s+$', ''))
end
BT.TrimPlate = trim

---The client reports the vehicle class (servers cannot read it). It is checked against the
---vehicle type the server can see and pinned per model, so it cannot be swapped later.
local CLASS_FOR_TYPE = { bike = { [8] = true, [13] = true }, boat = { [14] = true }, heli = { [15] = true }, plane = { [16] = true } }
local function classOf(entity, model, claimed)
    if ModelClass[model] then return ModelClass[model] end
    local class = math.floor(tonumber(claimed) or -1)
    if class < 0 or class > 22 then return nil end
    local vtype = GetVehicleType(entity)
    local allowed = CLASS_FOR_TYPE[vtype]
    if allowed and not allowed[class] then return nil end
    if vtype == 'automobile' and (class == 8 or class == 13 or class == 14 or class == 15 or class == 16) then return nil end
    ModelClass[model] = class
    return class
end

local function sizeFor(kind, entity, claimedClass)
    local model = GetEntityModel(entity)
    local storage = Vehicles.Storage[model]
    if storage == 0 then return nil end
    if kind == 'trunk' and storage == 1 then return nil end
    if kind == 'glovebox' and storage == 2 then return nil end

    local list = Vehicles[kind]
    local size = list.models and list.models[model]
    if not size then
        local class = classOf(entity, model, claimedClass)
        size = class and list[class]
    end
    return size
end

local function u32(h)
    h = math.tointeger(tonumber(h))
    return h and (h % 0x100000000) or nil
end

---Model hash stored for an owned vehicle, if the vehicles table keeps one
---(QBCore/Qbox `hash` column, ESX `vehicle` JSON `model`).
local function storedModel(row)
    if type(row) ~= 'table' then return nil end
    if row.hash then return u32(row.hash) end
    if type(row.vehicle) == 'string' then
        local ok, props = pcall(json.decode, row.vehicle)
        if ok and type(props) == 'table' then return u32(props.model) end
    end
    return nil
end

---True when the plate belongs to an owned vehicle AND (when the table stores a model) the entity
---is that model. A different car wearing an owned plate is treated as unowned, so it never loads
---the real owner's saved trunk.
local function isOwned(plate, rawPlate, entity)
    local ok, row = pcall(MySQL.single.await,
        ('SELECT * FROM `%s` WHERE plate = ? OR plate = ? LIMIT 1'):format(ownedTable), { plate, rawPlate })
    if not ok or not row then return false end
    local model = storedModel(Bridge.name == 'esx' and { vehicle = row.vehicle } or { hash = row.hash })
    if model and entity and u32(GetEntityModel(entity)) ~= model then
        print(('[bt-inventory] plate %s is owned by a different model; trunk not loaded'):format(plate))
        return false
    end
    return true
end

---Vehicles flagged as wearing a fake plate (state bag set by plate scripts) get a throwaway inventory.
local function hasFakePlate(entity)
    local state = Entity(entity).state
    for _, key in ipairs(cfg.fakePlateStates or {}) do
        if state[key] then return true end
    end
    return false
end

local function load(kind, id, plate, rawPlate, size, entity)
    local inv = BT.Inventories[id]
    if inv then
        inv.slots, inv.maxWeight = size[1], size[2]
        BT.Recalc(inv)
        return inv
    end

    inv = BT.NewInventory(id, kind, plate, size[1], size[2])
    inv.vehicle = kind
    inv.plate = plate
    if cfg.persistUnowned or isOwned(plate, rawPlate, entity) then
        local row = MySQL.single.await('SELECT inventory FROM bt_inventory_stashes WHERE id = ?', { id })
        BT.Deserialize(inv, row and row.inventory)
    else
        inv.temporary = true
    end
    -- Another open may have finished loading while we waited on the database.
    if BT.Inventories[id] then return BT.Inventories[id] end
    BT.Inventories[id] = inv
    return inv
end

local function opener(kind)
    return function(src, id, data)
        data = type(data) == 'table' and data or (type(id) == 'table' and id) or {}
        local netId = tonumber(data.netid or data.netId or (type(id) == 'number' and id))
        local entity = netId and NetworkGetEntityFromNetworkId(netId)
        if not entity or entity == 0 or not DoesEntityExist(entity) or GetEntityType(entity) ~= 2 then
            return nil, 'invalid_inventory'
        end

        local ped = GetPlayerPed(src)
        local inside = GetVehiclePedIsIn(ped, false)
        if kind == 'glovebox' then
            if inside ~= entity then return nil, 'too_far' end
        else
            if inside ~= 0 then return nil, 'not_allowed' end
            if #(GetEntityCoords(ped) - GetEntityCoords(entity)) > cfg.trunkDistance then return nil, 'too_far' end
            if cfg.checkLocks and GetVehicleDoorLockStatus(entity) > 1 then return nil, 'vehicle_locked' end
        end

        local rawPlate = GetVehicleNumberPlateText(entity)
        local plate = trim(rawPlate)
        if plate == '' then return nil, 'invalid_inventory' end

        local size = sizeFor(kind, entity, data.class)
        if not size then return nil, 'no_storage' end

        local id = ('%s:%s'):format(kind, plate)
        if hasFakePlate(entity) then
            -- Never shares storage with the real plate's vehicle.
            id = ('%s:fake:%s'):format(kind, NetworkGetNetworkIdFromEntity(entity))
            local inv = BT.Inventories[id]
            if not inv then
                inv = BT.NewInventory(id, kind, plate, size[1], size[2])
                inv.vehicle, inv.plate, inv.temporary = kind, plate, true
                BT.Inventories[id] = inv
            end
            inv.entity = entity
            return inv
        end

        -- Two vehicles out with the same plate: the storage stays with the first one.
        local existing = BT.Inventories[id]
        if existing and existing.entity and existing.entity ~= entity and DoesEntityExist(existing.entity) then
            return nil, 'not_allowed'
        end

        local inv = load(kind, id, plate, rawPlate, size, entity)
        inv.entity = entity
        return inv
    end
end

BT.RegisterType('trunk', opener('trunk'))
BT.RegisterType('glovebox', opener('glovebox'))

---Live access check while the inventory is open (used by BT.CanAccess).
function BT.CanAccessVehicle(src, inv)
    local entity = inv.entity
    if not entity or not DoesEntityExist(entity) then return false end
    local ped = GetPlayerPed(src)
    if inv.vehicle == 'glovebox' then return GetVehiclePedIsIn(ped, false) == entity end
    return #(GetEntityCoords(ped) - GetEntityCoords(entity)) <= cfg.trunkDistance + 1.0
end

---ox ids (`trunkABC123`, `gloveABC123`) and bt ids (`trunk:ABC123`) of loaded vehicle inventories.
function BT.FindVehicleInventory(id)
    local kind, plate = 'glovebox', id:match('^glovebox:(.+)$') or id:match('^glove(.+)$')
    if not plate then kind, plate = 'trunk', id:match('^trunk:(.+)$') or id:match('^trunk(.+)$') end
    if not plate then return nil end
    return BT.Inventories[('%s:%s'):format(kind, trim(plate))]
end

-- Vehicle deleted (despawned, impounded, stored in a garage): close it for anyone looking,
-- save it if owned, and drop it from memory.
AddEventHandler('entityRemoved', function(entity)
    for id, inv in pairs(BT.Inventories) do
        if inv.vehicle and inv.entity == entity then
            for viewer in pairs(inv.viewers) do
                BT.CloseSecondary(viewer)
                TriggerClientEvent('bt-inventory:client:rightClosed', viewer, id)
            end
            BT.Save(inv)
            BT.Inventories[id] = nil
        end
    end
end)
