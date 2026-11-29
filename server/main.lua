--------------------------------------------------------------------------------
-- bt-inventory — authoritative server state
--
-- Every inventory lives here. The client only ever receives snapshots and sends
-- intents (move / quick / sort / lock / use / give / drop). Each intent runs inside
-- a per-player lock, is validated against the inventories the player actually has
-- open, and mutates state in a single synchronous step so items can never be duped.
--------------------------------------------------------------------------------

BT.Players = {}          -- [src] = player inventory
BT.Inventories = {}      -- [id]  = stash / container / drop / custom inventories
BT.Open = {}             -- [src] = secondary inventory the player has open
BT.OpenContainers = {}   -- [uid] = src currently holding that container open
BT.Stashes = {}          -- registered stash configs
BT.Types = {}            -- secondary inventory openers: BT.Types[type](src, id, data) -> inv | nil, err
BT.Usable = {}           -- [itemName] = function(src, item)

local UBASE = Config.UtilitySlotBase
local Busy, Loading = {}, {}
local PendingUse = {}     -- [src] = client-side use the server started (validated by the consume event)
local dropCounter, uidCounter = 0, 0
local pendingLoads = {}

local function debug(...)
    if Config.Debug then print('[bt-inventory]', ...) end
end

local function int(v, default)
    v = tonumber(v)
    if not v then return default end
    return math.floor(v)
end

--------------------------------------------------------------------------------
-- Construction + weight
--------------------------------------------------------------------------------
local function newInv(id, invType, label, slots, maxWeight)
    return {
        id = id,
        type = invType,
        label = label,
        slots = slots,
        maxWeight = maxWeight,
        items = {},
        weight = 0,
        viewers = {},
        locks = {},
        dirty = false,
    }
end
BT.NewInventory = newInv

local function unitWeight(item)
    local def = BT.ItemDef(item.name)
    if not def then return 0 end
    local md = item.metadata or {}
    return (def.weight or 0) + (tonumber(md.weight) or 0)
end

---Weight of `count` of an item. Container contents (metadata.cweight) only travel with the whole item.
local function weightOf(item, count)
    local w = unitWeight(item) * count
    if count == item.count then
        w = w + (tonumber(item.metadata and item.metadata.cweight) or 0)
    end
    return w
end

function BT.Recalc(inv)
    local total = 0
    for _, item in pairs(inv.items) do
        total = total + weightOf(item, item.count)
    end
    inv.weight = total
    return total
end

local function emptySlot(inv)
    for i = 1, inv.slots do
        if not inv.items[i] then return i end
    end
end
BT.EmptySlot = emptySlot

function BT.NewUid()
    uidCounter = uidCounter + 1
    return ('%x%x%x'):format(os.time(), math.random(0x1000, 0xffff), uidCounter)
end

function BT.Serial()
    return ('%s%s-%06d'):format(string.char(math.random(65, 90)), string.char(math.random(65, 90)), math.random(0, 999999))
end

local function prepareMetadata(def, md, fresh)
    if def.durability and md.durability == nil then
        md.durability = type(def.durability) == 'number' and def.durability or 100
    end
    if def.weapon then
        if md.ammo == nil then md.ammo = 0 end
        -- ox convention: a serial of 3 characters or fewer (e.g. 'POL' in an armory shop) is a
        -- tag embedded in a generated serial; longer strings are kept as the full serial.
        -- `registered = false` (black market) means no serial at all, as in ox.
        if md.registered == false then md.serial = nil return end
        local tag = type(md.serial) == 'string' and md.serial:match('^%d%d%d%d%d%d(%u%u?%u?)%d%d%d%d%d%d$')
        if not tag and type(md.serial) == 'string' and #md.serial <= 3 and #md.serial > 0 then tag = md.serial end
        if tag and (fresh or #md.serial <= 3) then
            md.serial = ('%06d%s%06d'):format(math.random(0, 999999), tag:upper(), math.random(0, 999999))
        elseif fresh or not md.serial then
            md.serial = BT.Serial()
        end
    end
end

--------------------------------------------------------------------------------
-- Persistence
--------------------------------------------------------------------------------
local function lockList(inv)
    local list = {}
    for slot in pairs(inv.locks) do list[#list + 1] = slot end
    return list
end

local function serialize(inv)
    local out = {}
    for slot, item in pairs(inv.items) do
        out[#out + 1] = { slot = slot, name = item.name, count = item.count, metadata = item.metadata }
    end
    if inv.orphans then
        for _, o in ipairs(inv.orphans) do out[#out + 1] = o end
    end
    return json.encode(out)
end

local function deserialize(inv, raw)
    local ok, list = pcall(json.decode, raw or '[]')
    if not ok or type(list) ~= 'table' then list = {} end
    for _, e in ipairs(list) do
        local def = BT.ItemDef(e.name)
        if not def then
            inv.orphans = inv.orphans or {}
            inv.orphans[#inv.orphans + 1] = e
            print(('[bt-inventory] unknown item "%s" in %s was kept but is not usable'):format(tostring(e.name), inv.id))
        else
            local slot = int(e.slot)
            local valid = slot and ((slot >= 1 and slot <= inv.slots) or (inv.type == 'player' and BT.UtilityBySlot[slot]))
            if not valid or inv.items[slot] then slot = emptySlot(inv) end
            if slot then
                inv.items[slot] = {
                    name = def.name,
                    count = math.max(1, int(e.count, 1)),
                    metadata = type(e.metadata) == 'table' and e.metadata or {},
                    slot = slot,
                }
            else
                inv.orphans = inv.orphans or {}
                inv.orphans[#inv.orphans + 1] = e
            end
        end
    end
    BT.Recalc(inv)
end

BT.Deserialize = deserialize

function BT.Save(inv, sync)
    if not inv.dirty or inv.temporary then return end
    local query, params
    if inv.type == 'player' then
        query = 'INSERT INTO bt_inventory_players (identifier, inventory, locks) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE inventory = VALUES(inventory), locks = VALUES(locks)'
        params = { inv.identifier, serialize(inv), json.encode(lockList(inv)) }
    elseif inv.type == 'stash' or inv.vehicle then
        query = 'INSERT INTO bt_inventory_stashes (id, label, owner, inventory) VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE label = VALUES(label), inventory = VALUES(inventory)'
        params = { inv.id, inv.label or '', inv.owner or '', serialize(inv) }
    elseif inv.type == 'container' then
        query = 'INSERT INTO bt_inventory_containers (id, item, inventory) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE inventory = VALUES(inventory)'
        params = { inv.uid, inv.itemName, serialize(inv) }
    else
        return
    end
    inv.dirty = false
    if sync then
        local ok, affected = pcall(MySQL.update.await, query, params)
        if not ok or affected == nil then
            inv.dirty = true
            print(('[bt-inventory] failed to save %s: %s'):format(inv.id, tostring(affected)))
            return false
        end
        return true
    end
    MySQL.update(query, params, function(affected)
        if affected == nil then
            inv.dirty = true
            print(('[bt-inventory] failed to save %s, will retry on the next save'):format(inv.id))
        end
    end)
    return true
end

--------------------------------------------------------------------------------
-- Snapshots + syncing
--------------------------------------------------------------------------------
---The reference string the NUI uses to talk about an inventory.
function BT.RefOf(inv, forSrc)
    if inv.type == 'player' then
        return inv.src == forSrc and 'player' or inv.id
    end
    return inv.id
end

function BT.Snapshot(inv, forSrc)
    local own = inv.type ~= 'player' or inv.src == forSrc
    local list = {}
    for slot, item in pairs(inv.items) do
        local def = BT.ItemDef(item.name)
        local entry = {
            slot = slot,
            name = item.name,
            count = item.count,
            weight = weightOf(item, item.count),
            metadata = item.metadata,
        }
        if inv.type == 'shop' and item.shop then
            local md = BT.DeepCopy(item.metadata) or {}
            md.price = item.shop.label
            entry.metadata = md
        end
        local include = true
        if not own then
            -- Someone else's pockets: hide equipment, protect pinned and non-stealable items.
            if slot > UBASE then
                include = false
            elseif (def and def.stealable == false) or inv.locks[slot] then
                entry.locked = true
                entry.metadata = nil
            end
        end
        if include then list[#list + 1] = entry end
    end

    local snap = {
        id = BT.RefOf(inv, forSrc),
        type = inv.type,
        label = inv.label,
        slots = inv.slots,
        maxWeight = inv.maxWeight or 0,
        weight = inv.weight,
        items = list,
        sortable = own and not inv.noSort or nil,
    }
    if own and inv.type == 'player' then snap.locks = lockList(inv) end
    return snap
end

---Pushes the inventory to everyone looking at it (except `except`).
function BT.Sync(inv, except)
    if inv.type == 'player' and inv.src ~= except then
        TriggerClientEvent('bt-inventory:client:update', inv.src, { inventory = BT.Snapshot(inv, inv.src) })
    end
    for viewer in pairs(inv.viewers) do
        if viewer ~= except then
            TriggerClientEvent('bt-inventory:client:update', viewer, { inventory = BT.Snapshot(inv, viewer) })
        end
    end
end

local function refreshContainerWeight(inv)
    local pinv = inv.opener and BT.Players[inv.opener]
    if not pinv then return end
    for _, item in pairs(pinv.items) do
        if item.metadata and item.metadata.container == inv.uid then
            local w = math.floor(inv.weight * (inv.weightMultiplier or 1))
            if item.metadata.cweight ~= w then
                item.metadata.cweight = w
                pinv.dirty = true
                BT.Recalc(pinv)
            end
            return
        end
    end
end

function BT.Touch(inv)
    inv.dirty = true
    BT.Recalc(inv)
    if inv.type == 'container' then refreshContainerWeight(inv) end
end

--------------------------------------------------------------------------------
-- Slot primitives
--------------------------------------------------------------------------------
local function setSlot(inv, slot, item)
    if item then item.slot = slot end
    inv.items[slot] = item
    if inv.type == 'player' then
        if not item and inv.locks[slot] then inv.locks[slot] = nil end
        local util = slot > UBASE and BT.UtilityBySlot[slot]
        if util then
            TriggerClientEvent('bt-inventory:client:utility', inv.src, util.key,
                item and { name = item.name, slot = slot, metadata = item.metadata } or nil)
        end
    end
end

local function canStack(def, a, b)
    return def.stack and a.name == b.name and BT.MetaEqual(a.metadata, b.metadata)
end

local function slotData(item, slot)
    local def = BT.ItemDef(item.name) or {}
    return {
        name = item.name,
        label = (item.metadata and item.metadata.label) or def.label,
        weight = weightOf(item, item.count),
        count = item.count,
        metadata = item.metadata,
        slot = slot or item.slot,
        stack = def.stack,
        close = def.close,
        description = def.description,
    }
end
BT.SlotData = slotData

--------------------------------------------------------------------------------
-- Add / remove / query (used by exports and internally)
--------------------------------------------------------------------------------
-- In ox_inventory the `money` item IS the player's cash. bt keeps cash in the framework,
-- so for player inventories the `money` item is mapped straight onto the cash account.
local function isCash(inv, name)
    return Config.MoneyItemIsCash and inv.type == 'player' and inv.src and name == 'money'
end
BT.IsCashItem = isCash

function BT.CanCarry(inv, name, count, metadata)
    if isCash(inv, name) then return true end
    local def = BT.ItemDef(name)
    if not def then return false, 'invalid_item' end
    count = int(count, 1)
    if count < 1 then return false, 'invalid_count' end

    local md = BT.DeepCopy(metadata or {})
    prepareMetadata(def, md)

    local unit = (def.weight or 0) + (tonumber(md.weight) or 0)
    if inv.maxWeight and inv.maxWeight > 0 and inv.weight + unit * count > inv.maxWeight then
        return false, 'too_heavy'
    end
    if inv.type == 'container' and inv.blacklist and inv.blacklist[def.name] then
        return false, 'blacklisted'
    end

    local free = 0
    for i = 1, inv.slots do
        if not inv.items[i] then free = free + 1 end
    end
    if def.stack then
        for i = 1, inv.slots do
            local it = inv.items[i]
            if it and it.name == def.name and BT.MetaEqual(it.metadata, md) then return true end
        end
        if free < 1 then return false, 'no_space' end
    elseif free < count then
        return false, 'no_space'
    end
    return true
end

function BT.AddItem(inv, name, count, metadata, slot)
    if isCash(inv, name) then
        count = int(count, 1)
        if count < 1 then return false, 'invalid_count' end
        if not Bridge.AddMoney(inv.src, 'cash', count, 'bt-inventory') then return false, 'not_allowed' end
        return true, { name = 'money', count = count, metadata = {} }
    end
    local def = BT.ItemDef(name)
    if not def then return false, 'invalid_item' end
    count = int(count, 1)
    local ok, err = BT.CanCarry(inv, def.name, count, metadata)
    if not ok then return false, err end

    local base = type(metadata) == 'table' and BT.DeepCopy(metadata) or {}
    prepareMetadata(def, base)
    slot = int(slot)
    local lastSlot

    if def.stack then
        local target
        for i = 1, inv.slots do
            local it = inv.items[i]
            if it and it.name == def.name and BT.MetaEqual(it.metadata, base) then target = it break end
        end
        if target then
            target.count = target.count + count
            lastSlot = target.slot
        else
            local s = (slot and slot >= 1 and slot <= inv.slots and not inv.items[slot]) and slot or emptySlot(inv)
            setSlot(inv, s, { name = def.name, count = count, metadata = base })
            lastSlot = s
        end
    else
        for i = 1, count do
            local s
            if i == 1 and slot and not inv.items[slot] and (slot <= inv.slots or (inv.type == 'player' and BT.UtilityBySlot[slot])) then
                s = slot
            else
                s = emptySlot(inv)
            end
            local md = i == 1 and base or BT.DeepCopy(base)
            if i > 1 then prepareMetadata(def, md, true) end
            setSlot(inv, s, { name = def.name, count = 1, metadata = md })
            lastSlot = s
        end
    end

    BT.Touch(inv)
    return true, slotData(inv.items[lastSlot], lastSlot)
end

function BT.GetCount(inv, name, metadata, strict)
    if isCash(inv, name) then return Bridge.GetMoney(inv.src, 'cash') or 0 end
    local def = BT.ItemDef(name)
    if not def then return 0 end
    local total = 0
    for _, item in pairs(inv.items) do
        if item.name == def.name then
            local match
            if strict then match = BT.MetaEqual(item.metadata, metadata or {})
            else match = BT.MetaMatches(item.metadata, metadata) end
            if match then total = total + item.count end
        end
    end
    return total
end

function BT.RemoveItem(inv, name, count, metadata, slot, ignoreTotal)
    if isCash(inv, name) then
        count = int(count, 1)
        if count < 1 then return false, 'invalid_count' end
        if (Bridge.GetMoney(inv.src, 'cash') or 0) < count then return false, 'not_enough' end
        return Bridge.RemoveMoney(inv.src, 'cash', count, 'bt-inventory') and true or false
    end
    local def = BT.ItemDef(name)
    if not def then return false, 'invalid_item' end
    count = int(count, 1)
    if count < 1 then return false, 'invalid_count' end

    local function take(s, amount)
        local it = inv.items[s]
        it.count = it.count - amount
        if it.count <= 0 then setSlot(inv, s, nil) end
    end

    slot = int(slot)
    if slot then
        local it = inv.items[slot]
        if not it or it.name ~= def.name or not BT.MetaMatches(it.metadata, metadata) then
            return false, 'invalid_slot'
        end
        if it.count < count then
            if not ignoreTotal then return false, 'not_enough' end
            count = it.count
        end
        take(slot, count)
    else
        local total = BT.GetCount(inv, def.name, metadata)
        if total < count then
            if not ignoreTotal or total < 1 then return false, 'not_enough' end
            count = total
        end
        local slots = {}
        for s, it in pairs(inv.items) do
            if it.name == def.name and BT.MetaMatches(it.metadata, metadata) then slots[#slots + 1] = s end
        end
        table.sort(slots)
        local remaining = count
        for _, s in ipairs(slots) do
            if remaining <= 0 then break end
            local amount = math.min(remaining, inv.items[s].count)
            take(s, amount)
            remaining = remaining - amount
        end
    end

    BT.Touch(inv)
    return true
end

---ox_inventory-style search. Returns slot arrays ('slots') or counts ('count').
function BT.Search(inv, searchType, names, metadata)
    local single = type(names) == 'string'
    if single then names = { names } end
    local out = {}
    for _, name in ipairs(names) do
        local def = BT.ItemDef(name)
        if searchType == 'slots' then
            local list = {}
            if def then
                local slots = {}
                for s, it in pairs(inv.items) do
                    if it.name == def.name and BT.MetaMatches(it.metadata, metadata) then slots[#slots + 1] = s end
                end
                table.sort(slots)
                for _, s in ipairs(slots) do list[#list + 1] = slotData(inv.items[s], s) end
            end
            out[name] = list
        else
            out[name] = BT.GetCount(inv, name, metadata)
        end
    end
    if single then return out[names[1]] end
    return out
end

---Resolves a source id / inventory id / table into an inventory object.
function BT.GetInventory(id)
    if type(id) == 'table' then id = id.id or id.source end
    if type(id) == 'number' then return BT.Players[id] end
    if type(id) ~= 'string' then return nil end

    local asNumber = tonumber(id)
    if asNumber and BT.Players[asNumber] then return BT.Players[asNumber] end
    if BT.Inventories[id] then return BT.Inventories[id] end

    local pid = id:match('^player:(%d+)$')
    if pid then return BT.Players[tonumber(pid)] end

    local vinv = BT.FindVehicleInventory and BT.FindVehicleInventory(id)
    if vinv then return vinv end

    local cfg = BT.Stashes[id]
    if cfg and not cfg.owner then return BT.LoadStash(id, cfg) end
    for sid, scfg in pairs(BT.Stashes) do
        if scfg.owner and id:sub(1, #sid + 1) == sid .. ':' then
            return BT.LoadStash(id, scfg)
        end
    end
end

--------------------------------------------------------------------------------
-- Loading helpers
--------------------------------------------------------------------------------
local function loadOnce(id, fn)
    while Loading[id] do Wait(10) end
    if BT.Inventories[id] then return BT.Inventories[id] end
    Loading[id] = true
    local ok, inv = pcall(fn)
    Loading[id] = nil
    if not ok then
        print(('[bt-inventory] failed to load %s: %s'):format(id, inv))
        return nil
    end
    return inv
end

function BT.LoadStash(id, cfg)
    return loadOnce(id, function()
        local row = MySQL.single.await('SELECT inventory FROM bt_inventory_stashes WHERE id = ?', { id })
        local inv = newInv(id, 'stash', cfg.label, cfg.slots, cfg.maxWeight)
        inv.cfg = cfg
        inv.coords = cfg.coords
        inv.radius = cfg.radius
        if cfg.owner then inv.owner = id:sub(#cfg.id + 2) end
        deserialize(inv, row and row.inventory)
        BT.Inventories[id] = inv
        return inv
    end)
end

function BT.RegisterStash(id, label, slots, maxWeight, owner, groups, coords)
    BT.Stashes[id] = {
        id = id,
        label = label or id,
        slots = int(slots, 50),
        maxWeight = int(maxWeight, 100000),
        owner = owner,
        groups = groups,
        coords = coords and vec3(coords.x, coords.y, coords.z) or nil,
        radius = 4.0,
    }
end

---Registers (or replaces) a secondary inventory type, e.g. 'trunk', 'glovebox', 'shop'.
---`opener(src, id, data)` must return an inventory object, or nil + an error code.
function BT.RegisterType(invType, opener)
    BT.Types[invType] = opener
end

--------------------------------------------------------------------------------
-- Player lifecycle
--------------------------------------------------------------------------------
function BT.LoadPlayer(src)
    if pendingLoads[src] then return end
    pendingLoads[src] = true

    local identifier = Bridge.GetIdentifier(src)
    if not identifier then
        pendingLoads[src] = nil
        return
    end

    local row = MySQL.single.await('SELECT inventory, locks FROM bt_inventory_players WHERE identifier = ?', { identifier })
    if not GetPlayerName(src) then
        pendingLoads[src] = nil
        return
    end

    local inv = newInv('player:' .. src, 'player', Bridge.GetName(src), Config.Slots, Config.MaxWeight)
    inv.src = src
    inv.identifier = identifier
    deserialize(inv, row and row.inventory)

    if row and row.locks then
        local ok, locks = pcall(json.decode, row.locks)
        if ok and type(locks) == 'table' then
            for _, slot in ipairs(locks) do
                if inv.items[slot] then inv.locks[slot] = true end
            end
        end
    end

    BT.Players[src] = inv
    pendingLoads[src] = nil
    TriggerClientEvent('bt-inventory:client:init', src, BT.Snapshot(inv, src))
    debug(('loaded inventory for %s (%s)'):format(src, identifier))
end

function BT.OnLoaded(src)
    if BT.Players[src] then BT.OnUnloaded(src) end
    BT.LoadPlayer(src)
end

function BT.OnUnloaded(src)
    BT.CloseSecondary(src)
    local inv = BT.Players[src]
    if inv then
        -- Wait for the write: a quick re-login of the same character reads this row straight away,
        -- and a stale read would roll back (or duplicate) anything moved since the last save.
        BT.Players[src] = nil
        BT.Save(inv, true)
        TriggerClientEvent('bt-inventory:client:reset', src)
    end
    -- Anyone who was searching this player loses the window.
    for viewer, open in pairs(BT.Open) do
        if open == inv then
            BT.Open[viewer] = nil
            TriggerClientEvent('bt-inventory:client:rightClosed', viewer, inv.id)
        end
    end
    Busy[src] = nil
    PendingUse[src] = nil
end

--------------------------------------------------------------------------------
-- Access control
--------------------------------------------------------------------------------
function BT.NearCoords(src, coords, radius)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    return #(GetEntityCoords(ped) - vec3(coords.x, coords.y, coords.z)) <= radius
end

function BT.CanAccess(src, inv)
    if inv.type == 'player' then
        if inv.src == src then return true end
        local a, b = GetPlayerPed(src), GetPlayerPed(inv.src)
        if not a or a == 0 or not b or b == 0 then return false end
        return #(GetEntityCoords(a) - GetEntityCoords(b)) <= Config.PlayerSearch.distance + 1.0
    end
    if inv.vehicle then return BT.CanAccessVehicle(src, inv) end
    if inv.coords then
        return BT.NearCoords(src, inv.coords, inv.radius or (Config.DropRadius + 1.5))
    end
    return true
end

---Resolves a NUI reference ('player', 'ground', 'drop:3', ...) to an inventory the player may touch.
local function resolve(src, ref)
    if ref == 'player' then return BT.Players[src] end
    local open = BT.Open[src]
    if ref == 'ground' then
        if open then return nil end
        return BT.GroundFor(src)
    end
    if open and BT.RefOf(open, src) == ref then return open end
end

--------------------------------------------------------------------------------
-- Attach / detach secondary inventories
--------------------------------------------------------------------------------
function BT.Attach(src, inv)
    BT.CloseSecondary(src)
    BT.Open[src] = inv
    inv.viewers[src] = true
    TriggerEvent('ox_inventory:openedInventory', src, inv.id)
    if inv.type == 'container' then
        inv.opener = src
        BT.OpenContainers[inv.uid] = src
    end
end

function BT.CloseSecondary(src)
    local inv = BT.Open[src]
    if not inv then return end
    BT.Open[src] = nil
    inv.viewers[src] = nil
    TriggerEvent('ox_inventory:closedInventory', src, inv.id)

    if inv.type == 'container' then
        if inv.opener == src then inv.opener = nil end
        BT.OpenContainers[inv.uid] = nil
        BT.Save(inv)
        if not next(inv.viewers) then BT.Inventories[inv.id] = nil end
    elseif inv.type == 'stash' or inv.vehicle then
        BT.Save(inv)
    elseif inv.type == 'drop' and not next(inv.items) then
        BT.RemoveDrop(inv)
    end
end

--------------------------------------------------------------------------------
-- Ground drops
--------------------------------------------------------------------------------
function BT.FindDrop(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    local coords = GetEntityCoords(ped)
    local best, bestDist
    for _, inv in pairs(BT.Inventories) do
        if inv.type == 'drop' and inv.registered then
            local d = #(coords - inv.coords)
            if d <= Config.DropRadius and (not bestDist or d < bestDist) then
                best, bestDist = inv, d
            end
        end
    end
    return best
end

---Returns the nearby drop or a fresh, not-yet-registered one (registered only if an item lands in it).
function BT.GroundFor(src)
    local existing = BT.FindDrop(src)
    if existing then return existing end
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    local c = GetEntityCoords(ped)
    dropCounter = dropCounter + 1
    local inv = newInv('drop:' .. dropCounter, 'drop', 'Ground', Config.DropSlots, Config.DropMaxWeight)
    inv.coords = vec3(c.x, c.y, c.z)
    inv.radius = Config.DropRadius + 1.5
    inv.isGround = true
    inv.registered = false
    inv.created = os.time()
    return inv
end

function BT.RegisterDrop(inv)
    inv.isGround = nil
    inv.registered = true
    inv.created = os.time()
    local first
    for slot, item in pairs(inv.items) do
        if not first or slot < first.slot then first = { slot = slot, item = item } end
    end
    local def = first and BT.ItemDef(first.item.name)
    inv.prop = inv.prop or (def and def.dropProp) or Config.DefaultDropProp
    BT.Inventories[inv.id] = inv
    TriggerClientEvent('bt-inventory:client:dropAdd', -1, {
        id = inv.id,
        coords = { x = inv.coords.x, y = inv.coords.y, z = inv.coords.z },
        prop = inv.prop,
    })
end

function BT.RemoveDrop(inv)
    if not inv.registered then return end
    inv.registered = false
    BT.Inventories[inv.id] = nil
    TriggerClientEvent('bt-inventory:client:dropRemove', -1, inv.id)
    for viewer in pairs(inv.viewers) do
        inv.viewers[viewer] = nil
        if BT.Open[viewer] == inv then
            BT.Open[viewer] = nil
            TriggerClientEvent('bt-inventory:client:rightClosed', viewer, inv.id)
        end
    end
end

CreateThread(function()
    while true do
        Wait(60000)
        local now = os.time()
        local limit = Config.DropLifetime * 60
        for _, inv in pairs(BT.Inventories) do
            if inv.type == 'drop' and inv.registered and not next(inv.viewers) and now - inv.created > limit then
                BT.RemoveDrop(inv)
            end
        end
    end
end)

--------------------------------------------------------------------------------
-- Containers (backpacks, wallets)
--------------------------------------------------------------------------------
function BT.OpenContainerFromSlot(src, slot)
    local pinv = BT.Players[src]
    local item = pinv and pinv.items[slot]
    if not item then return nil, 'invalid_slot' end
    local def = BT.ItemDef(item.name)
    if not def or not def.container then return nil, 'not_container' end

    item.metadata = item.metadata or {}
    if not item.metadata.container then
        item.metadata.container = BT.NewUid()
        BT.Touch(pinv)
    end
    local uid = item.metadata.container
    local holder = BT.OpenContainers[uid]
    if holder and holder ~= src then return nil, 'container_open' end

    local cfg = def.container
    local id = 'container:' .. uid
    local inv = loadOnce(id, function()
        local row = MySQL.single.await('SELECT inventory FROM bt_inventory_containers WHERE id = ?', { uid })
        local c = newInv(id, 'container', item.metadata.label or def.label, cfg.slots or 20, cfg.maxWeight or 20000)
        c.uid = uid
        c.itemName = def.name
        c.weightMultiplier = cfg.weightMultiplier or 1.0
        c.blacklist = { [def.name] = true }
        for _, blocked in ipairs(cfg.blacklist or {}) do c.blacklist[blocked] = true end
        deserialize(c, row and row.inventory)
        BT.Inventories[id] = c
        return c
    end)
    if not inv then return nil, 'invalid_inventory' end
    inv.opener = src
    return inv
end

BT.RegisterType('container', function(src, slot)
    return BT.OpenContainerFromSlot(src, int(slot, 0))
end)

--------------------------------------------------------------------------------
-- Secondary inventory types
--------------------------------------------------------------------------------
BT.RegisterType('drop', function(src, id)
    local inv = type(id) == 'string' and BT.Inventories[id]
    if not inv or inv.type ~= 'drop' or not inv.registered then return nil, 'invalid_inventory' end
    if not BT.CanAccess(src, inv) then return nil, 'too_far' end
    return inv
end)

BT.RegisterType('stash', function(src, id, data)
    if type(id) == 'table' then data, id = id, id.id end
    if type(id) ~= 'string' then return nil, 'invalid_stash' end

    local cfg = BT.Stashes[id]
    if not cfg and Config.AllowClientStashCreation and type(data) == 'table' then
        BT.RegisterStash(id, data.label, data.slots, data.weight or data.maxWeight, data.owner, data.groups, data.coords)
        cfg = BT.Stashes[id]
    end
    if not cfg then return nil, 'invalid_stash' end
    if cfg.groups and not Bridge.HasGroup(src, cfg.groups) then return nil, 'no_access' end
    if cfg.coords and not BT.NearCoords(src, cfg.coords, cfg.radius + 1.0) then return nil, 'too_far' end

    local invId = id
    if cfg.owner == true then
        invId = id .. ':' .. (BT.Players[src] and BT.Players[src].identifier or src)
    elseif type(cfg.owner) == 'string' then
        invId = id .. ':' .. cfg.owner
    end
    local inv = BT.LoadStash(invId, cfg)
    if not inv then return nil, 'invalid_stash' end
    return inv
end)

BT.RegisterType('player', function(src, target)
    local cfg = Config.PlayerSearch
    target = int(target)
    local tinv = target and BT.Players[target]
    if not cfg.enabled or not tinv or target == src then return nil, 'no_target' end
    if not BT.CanAccess(src, tinv) then return nil, 'too_far' end

    local allowed = false
    local state = Player(target).state
    for _, key in ipairs(cfg.states) do
        if state[key] then allowed = true break end
    end
    if not allowed and cfg.jobs and Bridge.HasGroup(src, cfg.jobs) then allowed = true end
    if not allowed then return nil, 'not_allowed' end
    return tinv
end)

--------------------------------------------------------------------------------
-- Opening
--------------------------------------------------------------------------------
function BT.Payload(src)
    local inv = BT.Players[src]
    local right = BT.Open[src]
    return {
        left = BT.Snapshot(inv, src),
        right = right and BT.Snapshot(right, src) or nil,
        cash = Bridge.GetCash(src),
        playerId = src,
        name = inv.label,
    }
end

lib.callback.register('bt-inventory:server:open', function(src, invType, id, data)
    local pinv = BT.Players[src]
    if not pinv then return nil, BT.T('not_loaded') end
    BT.CloseSecondary(src)

    if invType then
        local opener = BT.Types[invType]
        if not opener then return nil, BT.T('invalid_type') end
        local inv, err = opener(src, id, data)
        if not inv then return nil, BT.T(err or 'not_allowed') end
        local hk = BT.TriggerHooks('openInventory', { source = src, inventoryId = inv.id, inventoryType = inv.type })
        if not hk.success then return nil, BT.T('not_allowed') end
        hk.finish(true)
        BT.Attach(src, inv)
    else
        local drop = BT.FindDrop(src)
        if drop then BT.Attach(src, drop) end
    end
    return BT.Payload(src)
end)

RegisterNetEvent('bt-inventory:server:close', function()
    BT.CloseSecondary(source)
end)

lib.callback.register('bt-inventory:server:getDrops', function()
    local list = {}
    for _, inv in pairs(BT.Inventories) do
        if inv.type == 'drop' and inv.registered then
            list[#list + 1] = {
                id = inv.id,
                coords = { x = inv.coords.x, y = inv.coords.y, z = inv.coords.z },
                prop = inv.prop,
            }
        end
    end
    return list
end)

--------------------------------------------------------------------------------
-- Intent plumbing
--------------------------------------------------------------------------------
local function result(src, ok, err)
    local inv = BT.Players[src]
    local right = BT.Open[src]
    return {
        ok = ok and true or false,
        err = err and BT.T(err) or nil,
        left = inv and BT.Snapshot(inv, src) or nil,
        right = right and BT.Snapshot(right, src) or nil,
        cash = inv and Bridge.GetCash(src) or nil,
    }
end

local function fail(src, err)
    return result(src, false, err)
end

local function guard(src, fn)
    if Busy[src] then return { ok = false, err = BT.T('busy') } end
    if not BT.Players[src] then return { ok = false, err = BT.T('not_loaded') } end
    Busy[src] = true
    local ok, res = pcall(fn)
    Busy[src] = nil
    if not ok then
        print(('[bt-inventory] error in intent from %s: %s'):format(src, tostring(res)))
        return { ok = false, err = 'Something went wrong.' }
    end
    return res
end

---Finalises an intent: registers new drops, removes empty ones and syncs other viewers.
local function finish(src, invs)
    for _, inv in ipairs(invs) do
        if inv.type == 'drop' then
            if inv.isGround and next(inv.items) then
                BT.RegisterDrop(inv)
                BT.Attach(src, inv)
            elseif inv.registered and next(inv.items) and not BT.Open[src] then
                BT.Attach(src, inv)
            end
        end
    end
    for _, inv in ipairs(invs) do
        if inv.type == 'drop' and inv.registered and not next(inv.items) then
            BT.RemoveDrop(inv)
        end
    end
    for _, inv in ipairs(invs) do
        if inv.type ~= 'drop' or inv.registered then BT.Sync(inv, src) end
    end
    return result(src, true)
end

--------------------------------------------------------------------------------
-- Move rules
--------------------------------------------------------------------------------
local function checkTake(src, inv, slot, item)
    local def = BT.ItemDef(item.name)
    if inv.type == 'player' then
        if inv.src == src then
            if inv.locks[slot] then return false, 'locked' end
        elseif slot > UBASE or inv.locks[slot] or (def and def.stealable == false) then
            return false, 'unstealable'
        end
    end
    if inv.noTake then return false, 'not_allowed' end
    return true
end

local function checkPut(src, inv, slot, item)
    local def = BT.ItemDef(item.name)
    if inv.noPut then return false, 'not_allowed' end
    if inv.type == 'player' then
        if inv.src ~= src then return false, 'not_allowed' end
        if inv.locks[slot] then return false, 'locked' end
        if slot > UBASE then
            local util = BT.UtilityBySlot[slot]
            if not util or not def or def.utility ~= util.key then return false, 'utility_mismatch' end
        end
    end
    if inv.type == 'container' then
        if inv.blacklist and inv.blacklist[item.name] then return false, 'blacklisted' end
        if item.metadata and item.metadata.container == inv.uid then return false, 'blacklisted' end
    end
    return true
end

local function validSlot(inv, slot)
    if not slot or slot < 1 then return false end
    if slot <= inv.slots then return true end
    return inv.type == 'player' and BT.UtilityBySlot[slot] ~= nil
end

local function hookInventoryId(inv)
    if inv.type == 'player' then return inv.src end
    if inv.isGround and not inv.registered then return 'newdrop' end
    return inv.id
end

local function moveHook(src, action, fromInv, fromSlot, item, toInv, toSlot, target, count)
    return BT.TriggerHooks('swapItems', {
        source = src,
        action = action,
        fromInventory = hookInventoryId(fromInv),
        fromType = fromInv.type,
        fromSlot = slotData(item, fromSlot),
        toInventory = hookInventoryId(toInv),
        toType = toInv.type,
        toSlot = target and slotData(target, toSlot) or toSlot,
        count = count,
    })
end

local function moveItem(src, fromInv, fromSlot, toInv, toSlot, count)
    local item = fromInv.items[fromSlot]
    if not item then return false, 'invalid_slot' end
    if not validSlot(toInv, toSlot) then return false, 'invalid_slot' end
    if fromInv == toInv and fromSlot == toSlot then return false end

    local def = BT.ItemDef(item.name)
    if not def then return false, 'invalid_item' end

    -- A `money` item dragged into your own pockets is paid out as cash (see isCash).
    if item.name == 'money' and fromInv ~= toInv and isCash(toInv, 'money') and toInv.src == src then
        local amount = math.max(1, math.min(count or item.count, item.count))
        local ok, err = checkTake(src, fromInv, fromSlot, item)
        if not ok then return false, err end
        local hk = moveHook(src, 'move', fromInv, fromSlot, item, toInv, toSlot, nil, amount)
        if not hk.success then return false, 'not_allowed' end
        if not Bridge.AddMoney(src, 'cash', amount, 'bt-inventory') then return false, 'not_allowed' end
        item.count = item.count - amount
        if item.count <= 0 then setSlot(fromInv, fromSlot, nil) end
        BT.Touch(fromInv)
        hk.finish(true)
        return true
    end

    -- Dragging out of a shop is a purchase, not a move.
    if fromInv.type == 'shop' then
        return BT.ShopBuy(src, fromInv, fromSlot, toInv, toSlot, count)
    end

    count = math.max(1, math.min(count or item.count, item.count))
    if not def.stack then count = 1 end
    if toInv.type == 'player' and toSlot > UBASE then count = 1 end

    local ok, err = checkTake(src, fromInv, fromSlot, item)
    if not ok then return false, err end

    -- A container can't leave the player while its contents are open.
    local uid = item.metadata and item.metadata.container
    if def.container and uid and BT.OpenContainers[uid] and fromInv ~= toInv then
        return false, 'container_open'
    end

    local target = toInv.items[toSlot]
    local moved = weightOf(item, count)
    local hk

    if target and canStack(def, item, target) then
        -- Merge into an existing stack.
        ok, err = checkPut(src, toInv, toSlot, item)
        if not ok then return false, err end
        if fromInv ~= toInv and toInv.maxWeight and toInv.maxWeight > 0 and toInv.weight + moved > toInv.maxWeight then
            return false, 'too_heavy'
        end
        hk = moveHook(src, 'stack', fromInv, fromSlot, item, toInv, toSlot, target, count)
        if not hk.success then return false, 'not_allowed' end
        target.count = target.count + count
        item.count = item.count - count
        if item.count <= 0 then setSlot(fromInv, fromSlot, nil) end

    elseif target then
        -- Swap two different items (whole stack only).
        if count ~= item.count then return false, 'invalid_slot' end
        local tdef = BT.ItemDef(target.name)
        local tuid = target.metadata and target.metadata.container
        if tdef and tdef.container and tuid and BT.OpenContainers[tuid] and fromInv ~= toInv then
            return false, 'container_open'
        end
        for _, check in ipairs({
            { checkPut, toInv, toSlot, item },
            { checkTake, toInv, toSlot, target },
            { checkPut, fromInv, fromSlot, target },
        }) do
            ok, err = check[1](src, check[2], check[3], check[4])
            if not ok then return false, err end
        end
        if fromInv ~= toInv then
            local incoming = weightOf(target, target.count)
            if toInv.maxWeight and toInv.maxWeight > 0 and toInv.weight - incoming + moved > toInv.maxWeight then
                return false, 'too_heavy'
            end
            if fromInv.maxWeight and fromInv.maxWeight > 0 and fromInv.weight - moved + incoming > fromInv.maxWeight then
                return false, 'too_heavy'
            end
        end
        hk = moveHook(src, 'swap', fromInv, fromSlot, item, toInv, toSlot, target, count)
        if not hk.success then return false, 'not_allowed' end
        setSlot(fromInv, fromSlot, nil)
        setSlot(toInv, toSlot, nil)
        setSlot(toInv, toSlot, item)
        setSlot(fromInv, fromSlot, target)

    else
        -- Empty destination: move or split.
        ok, err = checkPut(src, toInv, toSlot, item)
        if not ok then return false, err end
        if fromInv ~= toInv and toInv.maxWeight and toInv.maxWeight > 0 and toInv.weight + moved > toInv.maxWeight then
            return false, 'too_heavy'
        end
        hk = moveHook(src, 'move', fromInv, fromSlot, item, toInv, toSlot, nil, count)
        if not hk.success then return false, 'not_allowed' end
        if count < item.count then
            item.count = item.count - count
            setSlot(toInv, toSlot, { name = item.name, count = count, metadata = BT.DeepCopy(item.metadata) })
        else
            setSlot(fromInv, fromSlot, nil)
            setSlot(toInv, toSlot, item)
        end
    end

    BT.Touch(fromInv)
    if toInv ~= fromInv then BT.Touch(toInv) end
    if hk then hk.finish(true) end
    return true
end

--------------------------------------------------------------------------------
-- Intents
--------------------------------------------------------------------------------
lib.callback.register('bt-inventory:server:move', function(src, data)
    return guard(src, function()
        if type(data) ~= 'table' then return fail(src, 'invalid_slot') end
        local from, to = resolve(src, data.fromInv), resolve(src, data.toInv)
        if not from or not to then return fail(src, 'not_allowed') end
        if not BT.CanAccess(src, from) or not BT.CanAccess(src, to) then return fail(src, 'too_far') end

        local fromSlot, toSlot = int(data.fromSlot), int(data.toSlot)
        if not fromSlot then return fail(src, 'invalid_slot') end
        if to.isGround then
            toSlot = (toSlot and toSlot >= 1 and toSlot <= to.slots and not to.items[toSlot]) and toSlot or emptySlot(to)
        end
        if not toSlot then return fail(src, 'no_space') end

        local ok, err = moveItem(src, from, fromSlot, to, toSlot, int(data.count))
        if not ok then return fail(src, err) end
        return finish(src, { from, to })
    end)
end)

lib.callback.register('bt-inventory:server:drop', function(src, data)
    return guard(src, function()
        if type(data) ~= 'table' then return fail(src, 'invalid_slot') end
        local from = BT.Players[src]
        local ground = BT.Open[src]
        if ground then
            if ground.type ~= 'drop' then return fail(src, 'not_allowed') end
        else
            ground = BT.GroundFor(src)
        end
        if not ground then return fail(src, 'not_allowed') end
        if not BT.CanAccess(src, ground) then return fail(src, 'too_far') end
        local toSlot = emptySlot(ground)
        local fromSlot = int(data.slot)
        if not toSlot or not fromSlot then return fail(src, 'no_space') end

        local ok, err = moveItem(src, from, fromSlot, ground, toSlot, int(data.count))
        if not ok then return fail(src, err) end
        return finish(src, { from, ground })
    end)
end)

lib.callback.register('bt-inventory:server:quick', function(src, data)
    return guard(src, function()
        if type(data) ~= 'table' then return fail(src, 'invalid_slot') end
        local from = resolve(src, data.fromInv)
        if not from or not BT.CanAccess(src, from) then return fail(src, 'not_allowed') end

        local to
        if from.type == 'player' and from.src == src then
            to = BT.Open[src] or BT.GroundFor(src)
        else
            to = BT.Players[src]
        end
        if not to then return fail(src, 'not_allowed') end
        if not BT.CanAccess(src, to) then return fail(src, 'too_far') end

        local fromSlot = int(data.fromSlot)
        local item = fromSlot and from.items[fromSlot]
        if not item then return fail(src, 'invalid_slot') end
        local def = BT.ItemDef(item.name)

        -- Quick transfer never touches pinned slots.
        if from.type == 'player' and from.locks[fromSlot] then return fail(src, 'locked') end

        local count = item.count
        local unit = unitWeight(item)
        if to.maxWeight and to.maxWeight > 0 and unit > 0 then
            local fit = math.floor((to.maxWeight - to.weight) / unit)
            if def.stack then count = math.min(count, fit) elseif fit < 1 then count = 0 end
        end
        if count < 1 then return fail(src, 'too_heavy') end

        local dest
        if def.stack then
            for s = 1, to.slots do
                local t = to.items[s]
                if t and canStack(def, item, t) and not (to.type == 'player' and to.locks[s]) then dest = s break end
            end
        end
        dest = dest or emptySlot(to)
        if not dest then return fail(src, 'no_space') end

        local ok, err = moveItem(src, from, fromSlot, to, dest, count)
        if not ok then return fail(src, err) end
        return finish(src, { from, to })
    end)
end)

lib.callback.register('bt-inventory:server:sort', function(src, data)
    return guard(src, function()
        local inv = type(data) == 'table' and resolve(src, data.invId)
        if not inv or inv.noSort or (inv.type == 'player' and inv.src ~= src) or inv.isGround then
            return fail(src, 'not_allowed')
        end
        if not BT.CanAccess(src, inv) then return fail(src, 'too_far') end

        local order = {}
        for i, c in ipairs(Config.Categories) do order[c.key] = i end

        local list = {}
        for slot, item in pairs(inv.items) do
            local pinned = inv.type == 'player' and inv.locks[slot]
            if slot <= inv.slots and not pinned then
                list[#list + 1] = item
                inv.items[slot] = nil
            end
        end

        local merged = {}
        for _, item in ipairs(list) do
            local def = BT.ItemDef(item.name)
            local done = false
            if def.stack then
                for _, m in ipairs(merged) do
                    if m.name == item.name and BT.MetaEqual(m.metadata, item.metadata) then
                        m.count = m.count + item.count
                        done = true
                        break
                    end
                end
            end
            if not done then merged[#merged + 1] = item end
        end

        table.sort(merged, function(a, b)
            local da, db = BT.ItemDef(a.name), BT.ItemDef(b.name)
            local ca, cb = order[da.category] or 99, order[db.category] or 99
            if ca ~= cb then return ca < cb end
            if da.label ~= db.label then return da.label < db.label end
            if a.count ~= b.count then return a.count > b.count end
            return tostring(a.metadata and a.metadata.serial or '') < tostring(b.metadata and b.metadata.serial or '')
        end)

        local slot = 1
        for _, item in ipairs(merged) do
            while inv.items[slot] do slot = slot + 1 end
            item.slot = slot
            inv.items[slot] = item
        end

        BT.Touch(inv)
        return finish(src, { inv })
    end)
end)

lib.callback.register('bt-inventory:server:lock', function(src, data)
    return guard(src, function()
        local inv = BT.Players[src]
        local slot = type(data) == 'table' and int(data.slot)
        if not slot or slot < 1 or slot > inv.slots or not inv.items[slot] then return fail(src, 'invalid_slot') end
        if inv.locks[slot] then inv.locks[slot] = nil else inv.locks[slot] = true end
        inv.dirty = true
        return result(src, true)
    end)
end)

lib.callback.register('bt-inventory:server:give', function(src, data)
    return guard(src, function()
        if type(data) ~= 'table' then return fail(src, 'no_target') end
        local target = int(data.target)
        local from, to = BT.Players[src], target and BT.Players[target]
        if not to or target == src then return fail(src, 'no_target') end

        local a, b = GetPlayerPed(src), GetPlayerPed(target)
        if not a or a == 0 or not b or b == 0 or #(GetEntityCoords(a) - GetEntityCoords(b)) > Config.Give.distance + 1.0 then
            return fail(src, 'no_target')
        end

        local slot = int(data.slot)
        local item = slot and slot <= from.slots and from.items[slot]
        if not item then return fail(src, 'invalid_slot') end
        local ok, err = checkTake(src, from, slot, item)
        if not ok then return fail(src, err) end

        local def = BT.ItemDef(item.name)
        local uid = item.metadata and item.metadata.container
        if def.container and uid and BT.OpenContainers[uid] then return fail(src, 'container_open') end

        local count = math.max(1, math.min(int(data.count, item.count), item.count))
        if not def.stack then count = 1 end

        local fits, why = BT.CanCarry(to, item.name, count, item.metadata)
        if not fits then return fail(src, why == 'too_heavy' and 'too_heavy' or 'no_space') end

        local md = BT.DeepCopy(item.metadata)
        ok, err = BT.RemoveItem(from, item.name, count, nil, slot)
        if not ok then return fail(src, err) end
        ok, err = BT.AddItem(to, item.name, count, md)
        if not ok then
            BT.AddItem(from, item.name, count, md, slot) -- safety net, should be unreachable after CanCarry
            return fail(src, err)
        end

        BT.Sync(to)
        lib.notify(target, { type = 'inform', description = ('You received %dx %s.'):format(count, def.label) })
        return finish(src, { from })
    end)
end)

--------------------------------------------------------------------------------
-- Using items
--------------------------------------------------------------------------------
lib.callback.register('bt-inventory:server:use', function(src, slot)
    return guard(src, function()
        local inv = BT.Players[src]
        slot = int(slot)
        local item = slot and inv.items[slot]
        if not item then return fail(src, 'invalid_slot') end
        local def = BT.ItemDef(item.name)
        if not def then return fail(src, 'invalid_item') end

        local summary = { name = item.name, slot = slot, count = item.count, metadata = item.metadata }
        local res = { ok = true, close = def.close ~= false, item = summary, label = (item.metadata and item.metadata.label) or def.label }

        if def.container then
            local container, err = BT.OpenContainerFromSlot(src, slot)
            if not container then return fail(src, err) end
            BT.Attach(src, container)
            res.kind = 'container'
            res.close = false
            res.payload = BT.Payload(src)
            return res
        end

        if def.weapon then
            res.kind = 'weapon'
            return res
        end

        local cb = BT.Usable[def.name]
        if cb then
            local ok, err = pcall(cb, src, summary)
            if not ok then print(('[bt-inventory] usable callback for %s failed: %s'):format(def.name, err)) end
            res.kind = 'server'
            return res
        end

        if def.server and def.server.export then
            local resource, fn = def.server.export:match('^(.-)%.(.+)$')
            if resource and fn then
                -- ox_inventory calling convention: handler(event, itemData, inventory, slot)
                local data = {}
                for k, v in pairs(def) do data[k] = v end
                data.count, data.slot, data.metadata = item.count, slot, item.metadata
                local invInfo = { id = src, type = 'player', owner = inv.owner or inv.identifier, label = inv.label,
                    slots = inv.slots, weight = inv.weight, maxWeight = inv.maxWeight, items = inv.items }
                local ok, result = pcall(function() return exports[resource][fn](nil, 'usingItem', data, invInfo, slot) end)
                if not ok then
                    print(('[bt-inventory] server export for %s failed: %s'):format(def.name, result))
                    return fail(src, 'not_usable')
                end
                if result == false then res.close = false return res end
                local consume = def.consume
                if consume == nil then consume = 1 end -- ox default for server.export items
                if consume and consume >= 1 then
                    BT.RemoveItem(inv, item.name, consume, nil, slot, true)
                    BT.Sync(inv)
                end
                pcall(function() exports[resource][fn](nil, 'usedItem', data, invInfo, slot) end)
                res.kind = 'server'
                return res
            end
        end

        if Bridge.UseItem(src, summary) then
            res.kind = 'framework'
            return res
        end

        if def.client then
            local c = def.client
            res.kind = 'client'
            -- Only plain data goes to the client (ox item definitions may hold functions).
            res.client = {
                usetime = c.usetime, label = c.label, anim = c.anim, prop = c.prop,
                disable = c.disable, cancel = c.cancel, notification = c.notification,
                event = c.event, export = c.export,
            }
            res.consume = def.consume
            PendingUse[src] = { slot = slot, name = item.name, started = GetGameTimer(), usetime = tonumber(c.usetime) or 0 }
            return res
        end

        return fail(src, 'not_usable')
    end)
end)

---Sent by the client when a client-side use (progress bar, animation) finished.
---Only accepted for the use the server just started, after its use time has passed,
---so status effects and consumption can't be triggered on their own.
RegisterNetEvent('bt-inventory:server:consume', function(slot, name)
    local src = source
    local pending = PendingUse[src]
    PendingUse[src] = nil
    if Busy[src] or not pending then return end
    slot = int(slot)
    if pending.slot ~= slot or pending.name ~= name then return end
    local elapsed = GetGameTimer() - pending.started
    if elapsed < pending.usetime * 0.75 or elapsed > pending.usetime + 60000 then return end

    local inv = BT.Players[src]
    local item = inv and inv.items[slot]
    local def = item and BT.ItemDef(item.name)
    if not def or item.name ~= name then return end

    Busy[src] = true
    local consume = tonumber(def.consume)
    if consume == nil then consume = 1 end
    if consume >= 1 then
        BT.RemoveItem(inv, item.name, math.floor(consume), nil, slot, true)
    elseif consume > 0 then
        -- ox convention: a fraction wears the item down by that share of its durability
        item.metadata = item.metadata or {}
        local durability = (tonumber(item.metadata.durability) or 100) - consume * 100
        if durability <= 0 then
            BT.RemoveItem(inv, item.name, 1, nil, slot, true)
        else
            item.metadata.durability = durability
            BT.Touch(inv)
        end
    end
    if def.client and def.client.status then Bridge.AddStatus(src, def.client.status) end
    BT.Sync(inv)
    Busy[src] = nil
end)

lib.callback.register('bt-inventory:server:reload', function(src, slot, weapon, ammoName, want)
    return guard(src, function()
        local inv = BT.Players[src]
        slot = int(slot)
        local item = slot and inv.items[slot]
        if not item or item.name ~= weapon or Config.WeaponAmmo[weapon] ~= ammoName then
            return { ok = false, amount = 0 }
        end
        local have = BT.GetCount(inv, ammoName)
        want = int(want)
        want = want and math.max(1, math.min(want, 250)) or Config.ReloadAmount
        local amount = math.min(have, want)
        if amount < 1 then return { ok = false, amount = 0, err = BT.T('not_enough') } end
        local ok = BT.RemoveItem(inv, ammoName, amount)
        if not ok then return { ok = false, amount = 0 } end
        -- The server owns the loaded count; weaponState can only lower it.
        item.metadata = item.metadata or {}
        item.metadata.ammo = (tonumber(item.metadata.ammo) or 0) + amount
        inv.dirty = true
        BT.Sync(inv)
        return { ok = true, amount = amount }
    end)
end)

RegisterNetEvent('bt-inventory:server:weaponState', function(slot, name, ammo)
    local src = source
    local inv = BT.Players[src]
    slot = int(slot)
    local item = inv and slot and inv.items[slot]
    local def = item and BT.ItemDef(item.name)
    if not def or not def.weapon or item.name ~= name then return end
    item.metadata = item.metadata or {}
    -- Clients may only report rounds being used up; loading goes through the reload callback.
    local stored = tonumber(item.metadata.ammo) or 0
    item.metadata.ammo = math.max(0, math.min(int(ammo, 0), stored))
    inv.dirty = true
end)

RegisterNetEvent('bt-inventory:server:utilityState', function(key, value)
    local src = source
    local inv = BT.Players[src]
    local util = BT.UtilityByKey[key]
    if not inv or not util or key ~= 'armor' then return end
    local item = inv.items[util.slot]
    if not item then return end
    item.metadata = item.metadata or {}
    -- Armor only wears down from the client's side; repairs must come from the server.
    local stored = tonumber(item.metadata.durability) or 100
    item.metadata.durability = math.max(0, math.min(int(value, 0), stored))
    inv.dirty = true
end)

RegisterNetEvent('bt-inventory:server:playerReady', function()
    local src = source
    local inv = BT.Players[src]
    if inv then
        TriggerClientEvent('bt-inventory:client:init', src, BT.Snapshot(inv, src))
    end
end)

--------------------------------------------------------------------------------
-- Framework usable items
-- Any item in shared/items.lua that has no client/server handler of its own is
-- still routed to the framework (qb/esx CreateUseableItem) through Bridge.UseItem.
--------------------------------------------------------------------------------
function BT.RegisterUsable(name, cb)
    BT.Usable[name] = cb
end

--------------------------------------------------------------------------------
-- Maintenance: periodic saves, shutdown, bootstrap
--------------------------------------------------------------------------------
CreateThread(function()
    while true do
        Wait(Config.SaveInterval * 60000)
        for _, inv in pairs(BT.Players) do BT.Save(inv) end
        for _, inv in pairs(BT.Inventories) do BT.Save(inv) end
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for _, inv in pairs(BT.Players) do BT.Save(inv, true) end
    for _, inv in pairs(BT.Inventories) do BT.Save(inv, true) end
end)

CreateThread(function()
    Wait(1500)
    for _, id in ipairs(GetPlayers()) do
        local src = tonumber(id)
        if src and Bridge.IsLoaded(src) and not BT.Players[src] then
            BT.LoadPlayer(src)
        end
    end
end)
