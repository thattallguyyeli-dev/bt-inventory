--------------------------------------------------------------------------------
-- bt-inventory — client
-- Keybinds, NUI bridge, hotbar, weapons, utility-slot hooks and 3D ground drops.
--------------------------------------------------------------------------------

BTC = {
    Slots = {},        -- [slot] = item (mirror of the server snapshot for the player's own inventory)
    Utility = {},      -- [key] = equipped utility item
    Labels = {
        serial = 'Serial Number',
        ammo = 'Loaded Ammo',
        plate = 'Plate',
        owner = 'Owner',
        price = 'Price',
    },
}

local invOpen = false
local PlayerInv
local Drops = {}
local currentWeapon
local armorThreadRunning = false
local AppliedClothing = {}

--------------------------------------------------------------------------------
-- Helpers
--------------------------------------------------------------------------------
local function ui(action, data)
    SendNUIMessage({ action = action, data = data })
end

local function notify(message, kind)
    if invOpen then
        ui('toast', { message = message, kind = kind or 'error' })
    else
        lib.notify({ description = message, type = kind or 'error' })
    end
end

local function canInteract()
    if invOpen then return false end
    if IsPauseMenuActive() or IsNuiFocused() then return false end
    local state = LocalPlayer.state
    if state.isDead or state.dead or state.invBusy then return false end
    return true
end

local itemTotals = {}

-- ox_inventory:itemCount(name, total) fires whenever the total of an item changes
-- (ox_target, jg-hud and other scripts listen for it).
local function fireItemCounts(items)
    local totals = {}
    for _, item in ipairs(items) do totals[item.name] = (totals[item.name] or 0) + item.count end
    for name, total in pairs(totals) do
        if itemTotals[name] ~= total then TriggerEvent('ox_inventory:itemCount', name, total) end
    end
    for name in pairs(itemTotals) do
        if not totals[name] then TriggerEvent('ox_inventory:itemCount', name, 0) end
    end
    itemTotals = totals
end

local function applyInventory(snapshot)
    PlayerInv = snapshot
    local slots = {}
    for _, item in ipairs(snapshot.items or {}) do slots[item.slot] = item end
    BTC.Slots = slots
    fireItemCounts(snapshot.items or {})

    -- If the equipped weapon left its slot (dropped, given, swapped) holster it.
    if currentWeapon then
        local it = slots[currentWeapon.slot]
        if not it or it.name ~= currentWeapon.name then BTC.Unequip(true) end
    end
end

--------------------------------------------------------------------------------
-- Open / close
--------------------------------------------------------------------------------
local function disableControls()
    CreateThread(function()
        while invOpen do
            DisablePlayerFiring(cache.playerId, true)
            DisableControlAction(0, 24, true)
            DisableControlAction(0, 25, true)
            DisableControlAction(0, 140, true)
            DisableControlAction(0, 141, true)
            DisableControlAction(0, 142, true)
            DisableControlAction(0, 257, true)
            DisableControlAction(0, 263, true)
            Wait(0)
        end
    end)
end

local function showInventory(payload)
    if not invOpen then
        invOpen = true
        LocalPlayer.state:set('invOpen', true, false)
        TriggerEvent('ox_inventory:openedInventory', 'player')
        SetNuiFocus(true, true)
        SetNuiFocusKeepInput(false)
        if Config.ScreenBlur then TriggerScreenblurFadeIn(200) end
        disableControls()
    end
    ui('open', payload)
end

local function closeInventory()
    if not invOpen then return end
    invOpen = false
    LocalPlayer.state:set('invOpen', false, false)
    TriggerEvent('ox_inventory:closedInventory')
    SetNuiFocus(false, false)
    if Config.ScreenBlur then TriggerScreenblurFadeOut(200) end
    ui('close')
    TriggerServerEvent('bt-inventory:server:close')
end

function BTC.OpenInventory(invType, id, data)
    if invOpen or not canInteract() then return false end
    local payload, err = lib.callback.await('bt-inventory:server:open', false, invType, id, data)
    if not payload then
        if err then lib.notify({ description = err, type = 'error' }) end
        return false
    end
    showInventory(payload)
    return true
end

function BTC.CloseInventory()
    closeInventory()
end

function BTC.IsOpen()
    return invOpen
end

RegisterNetEvent('bt-inventory:client:open', function(payload)
    showInventory(payload)
end)

RegisterNetEvent('bt-inventory:client:close', function()
    closeInventory()
end)

lib.addKeybind({
    name = 'bt_inventory',
    description = 'Open inventory',
    defaultKey = Config.OpenKey,
    onPressed = function()
        if invOpen then return end
        -- In a vehicle -> glovebox, at an unlocked boot -> trunk (client/vehicles.lua)
        if BTC.OpenNearbyVehicle and BTC.OpenNearbyVehicle() then return end
        BTC.OpenInventory()
    end,
})

lib.addKeybind({
    name = 'bt_hotbar_show',
    description = 'Show hotbar',
    defaultKey = Config.HotbarKey,
    onPressed = function()
        if canInteract() then
            ui('hotbar', { equipped = currentWeapon and currentWeapon.slot or nil })
        end
    end,
})

--------------------------------------------------------------------------------
-- Weapon wheel
--------------------------------------------------------------------------------
if Config.DisableWeaponWheel then
    CreateThread(function()
        while true do
            HideHudComponentThisFrame(19)
            HideHudComponentThisFrame(20)
            HudWeaponWheelIgnoreSelection()
            DisableControlAction(0, 37, true)
            Wait(0)
        end
    end)
end

--------------------------------------------------------------------------------
-- Weapons
--------------------------------------------------------------------------------
function BTC.Unequip(silent)
    if not currentWeapon then return end
    local w = currentWeapon
    currentWeapon = nil
    local ped = cache.ped
    local ammo = GetAmmoInPedWeapon(ped, w.hash)
    RemoveWeaponFromPed(ped, w.hash)
    TriggerServerEvent('bt-inventory:server:weaponState', w.slot, w.name, ammo)
    LocalPlayer.state:set('currentWeapon', nil, true)
    TriggerEvent('bt-inventory:weaponChanged', nil)
    TriggerEvent('ox_inventory:currentWeapon', nil)
    if not silent then ui('hotbar', { equipped = nil }) end
end

local function startWeaponThread()
    CreateThread(function()
        local lastShot, shooting = 0, false
        while currentWeapon do
            local ped = cache.ped
            if GetSelectedPedWeapon(ped) ~= currentWeapon.hash then
                BTC.Unequip()
                break
            end
            -- GTA's own reload has no spare rounds (they live in the inventory); the reload keybind handles it
            DisableControlAction(0, 45, true)
            if IsPedShooting(ped) then
                lastShot, shooting = GetGameTimer(), true
            elseif shooting and GetGameTimer() - lastShot > 3000 then
                shooting = false
                TriggerServerEvent('bt-inventory:server:weaponState', currentWeapon.slot, currentWeapon.name,
                    GetAmmoInPedWeapon(ped, currentWeapon.hash))
            end
            Wait(0)
        end
    end)
end

local function equip(item)
    if currentWeapon then
        local same = currentWeapon.slot == item.slot
        BTC.Unequip()
        if same then return end
    end
    local ped = cache.ped
    local hash = GetHashKey(item.name)
    GiveWeaponToPed(ped, hash, 0, false, true)
    SetPedAmmo(ped, hash, math.floor(tonumber(item.metadata and item.metadata.ammo) or 0))
    SetCurrentPedWeapon(ped, hash, true)
    currentWeapon = { name = item.name, slot = item.slot, hash = hash, metadata = item.metadata }
    LocalPlayer.state:set('currentWeapon', item.name, true)
    TriggerEvent('bt-inventory:weaponChanged', currentWeapon)
    TriggerEvent('ox_inventory:currentWeapon', { name = item.name, slot = item.slot, hash = hash, metadata = item.metadata, label = (Items[item.name] and Items[item.name].label) or item.name })
    startWeaponThread()
end

function BTC.GetWeapon()
    return currentWeapon
end

local reloading = false

---Loads rounds from the inventory's ammo item into the equipped weapon.
---@param ammoName string ammo item name
---@param want? integer rounds wanted (R key: what the clip is missing); nil = Config.ReloadAmount
local function reloadFrom(ammoName, want)
    if reloading or not currentWeapon then return end
    reloading = true
    local w = currentWeapon
    local res = lib.callback.await('bt-inventory:server:reload', false, w.slot, w.name, ammoName, want)
    if currentWeapon == w and res and res.ok and res.amount > 0 then
        AddAmmoToPed(cache.ped, w.hash, res.amount)
        MakePedReload(cache.ped)
        if want then rlog('loaded %d rounds', res.amount) end
    elseif res and res.err then
        notify(res.err)
    elseif want then
        rlog('server refused the reload (%s)', res and json.encode(res) or 'no response')
    end
    reloading = false
end

RegisterNetEvent('bt-inventory:client:reload', function(item)
    if not currentWeapon then return notify('Equip a weapon first.') end
    if Config.WeaponAmmo[currentWeapon.name] ~= item.name then return notify('That ammo does not fit this weapon.') end
    reloadFrom(item.name)
end)

-- Reload diagnostics: every R press prints one line to the F8 console saying what happened.
-- Set Config.ReloadDebug = false in config.lua to silence it once reloading is confirmed working.
local function rlog(msg, ...)
    if Config.ReloadDebug == false then return end
    print(('[bt-inventory] reload: ' .. msg):format(...))
end

---R key: top the clip up from spare rounds already on the gun, otherwise from the inventory.
function BTC.ReloadKey()
    local w = currentWeapon
    if not w then return rlog('no weapon equipped through bt-inventory (selected weapon %s)', tostring(GetSelectedPedWeapon(cache.ped))) end
    if invOpen then return rlog('inventory is open') end
    if reloading then return rlog('already reloading') end
    local ammoName = Config.WeaponAmmo[w.name]
    if not ammoName then return rlog('%s has no ammo item in Config.WeaponAmmo', w.name) end
    local ped = cache.ped
    if IsPedReloading(ped) then return rlog('ped is already reloading') end
    local maxClip = tonumber(GetMaxAmmoInClip(ped, w.hash, true)) or 0
    local _, clip = GetAmmoInClip(ped, w.hash)
    clip = tonumber(clip) or 0
    local total = tonumber(GetAmmoInPedWeapon(ped, w.hash)) or 0
    local have = itemTotals[ammoName] or 0
    rlog('%s clip %d/%d, on gun %d, %s in inventory %d', w.name, clip, maxClip, total, ammoName, have)
    if maxClip > 0 and clip >= maxClip then return rlog('magazine already full') end
    if total > clip then
        rlog('using spare rounds already on the gun')
        return MakePedReload(ped)
    end
    if have < 1 then return notify(('No %s left.'):format(Items[ammoName] and Items[ammoName].label or ammoName)) end
    local want = maxClip > 0 and (maxClip - clip) or nil
    rlog('requesting %s rounds from the inventory', want and tostring(want) or 'default')
    CreateThread(function() reloadFrom(ammoName, want) end)
end

-- Reload key: a key mapping, so it works on foot and in vehicles (where R is the cinematic camera)
-- and players can rebind it under Settings > Key Bindings > FiveM.
lib.addKeybind({
    name = 'bt_inventory_reload',
    description = 'Reload weapon (bt-inventory)',
    defaultKey = 'R',
    onPressed = function() BTC.ReloadKey() end,
})
print('[bt-inventory] reload key ready (R by default; rebind under Settings > Key Bindings > FiveM)')

--------------------------------------------------------------------------------
-- Using items
--------------------------------------------------------------------------------
local Presets = lib.load('data.animations') or { anim = {}, prop = {} }

local function resolvePreset(value, list)
    if type(value) == 'string' then return list and list[value] end
    return value
end

local function propOptions(prop)
    prop = resolvePreset(prop, Presets.prop)
    if type(prop) ~= 'table' then return nil end
    if prop.model or prop[1] == nil then
        return { model = prop.model, bone = prop.bone, pos = prop.pos, rot = prop.rot }
    end
    local list = {}
    for i, p in ipairs(prop) do list[i] = propOptions(p) end
    return list
end

local function runClientUse(res)
    local c = res.client
    if c.usetime and c.usetime > 0 then
        local anim = resolvePreset(c.anim, Presets.anim)
        local disable = { combat = true }
        if type(c.disable) == 'table' then
            for k, v in pairs(c.disable) do disable[k] = v end
        end
        local done = lib.progressBar({
            duration = c.usetime,
            label = c.label or ('Using ' .. (res.label or res.item.name)),
            useWhileDead = false,
            canCancel = c.cancel ~= false,
            disable = disable,
            anim = anim and { dict = anim.dict, clip = anim.clip, flag = anim.flag or 49 } or nil,
            prop = propOptions(c.prop),
        })
        if not done then return end
    end
    -- ox_inventory calling convention: handler(itemData, { name, slot, metadata })
    local def = BT.ItemDef(res.item.name) or {}
    local data = {}
    for k, v in pairs(def) do data[k] = v end
    data.name, data.count, data.slot, data.metadata = res.item.name, res.item.count, res.item.slot, res.item.metadata
    local slotInfo = { name = res.item.name, slot = res.item.slot, metadata = res.item.metadata }
    if c.event then TriggerEvent(c.event, data, slotInfo) end
    if c.export then
        local resource, fn = c.export:match('^(.-)%.(.+)$')
        if resource and fn then exports[resource][fn](nil, data, slotInfo) end
    end
    -- The server decides what this does (consume, durability, status) from its own item list.
    TriggerServerEvent('bt-inventory:server:consume', res.item.slot, res.item.name)
    if c.notification then notify(c.notification) end
end

function BTC.UseSlot(slot, fromHotbar)
    slot = tonumber(slot)
    if not slot then return nil end
    local res = lib.callback.await('bt-inventory:server:use', false, slot)
    if not res then return nil end
    if not res.ok then
        if res.err then notify(res.err) end
        return res
    end

    if res.payload then
        showInventory(res.payload)
        return res
    end

    if res.close and invOpen then closeInventory() end

    if res.kind == 'weapon' then
        equip(res.item)
    elseif res.kind == 'client' then
        runClientUse(res)
    end

    TriggerEvent('ox_inventory:usedItem', res.item.name, res.item.slot, res.item.metadata)
    if fromHotbar and not invOpen then
        ui('hotbar', { equipped = currentWeapon and currentWeapon.slot or nil })
    end
    return res
end

for i = 1, Config.Hotbar do
    lib.addKeybind({
        name = ('bt_hotbar_%d'):format(i),
        description = ('Use hotbar slot %d'):format(i),
        defaultKey = tostring(i),
        onPressed = function()
            if not canInteract() or LocalPlayer.state.invHotkeys == false then return end
            if BTC.Slots[i] then BTC.UseSlot(i, true) end
        end,
    })
end

--------------------------------------------------------------------------------
-- Utility (equipment) slots
--------------------------------------------------------------------------------
local function startArmorThread()
    if armorThreadRunning then return end
    armorThreadRunning = true
    CreateThread(function()
        local last = -1
        while BTC.Utility.armor do
            local value = GetPedArmour(cache.ped)
            if value ~= last then
                last = value
                TriggerServerEvent('bt-inventory:server:utilityState', 'armor', value)
            end
            Wait(5000)
        end
        armorThreadRunning = false
    end)
end

local function applyUtility(key, item)
    local previous = BTC.Utility[key]
    BTC.Utility[key] = item
    LocalPlayer.state:set('bt_' .. key .. '_equipped', item ~= nil, false)

    local cfg
    for _, u in ipairs(Config.UtilitySlots) do
        if u.key == key then cfg = u break end
    end
    if cfg and cfg.event then TriggerEvent(cfg.event, item ~= nil, item or previous) end

    local def = item and Items[item.name]
    if key == 'armor' then
        if item then
            local value = tonumber(item.metadata and item.metadata.durability) or (def and def.armor) or 100
            SetPedArmour(cache.ped, math.floor(value))
            startArmorThread()
        else
            SetPedArmour(cache.ped, 0)
        end
    end

    if def and def.clothing then
        local c = BTC.ClothingFor(def.clothing)
        local ped = cache.ped
        if c and c.drawable then
            -- remember what was worn there before so unequipping puts it back
            if not AppliedClothing[key] then
                AppliedClothing[key] = {
                    component = c.component,
                    drawable = GetPedDrawableVariation(ped, c.component),
                    texture = GetPedTextureVariation(ped, c.component),
                }
            end
            SetPedComponentVariation(ped, c.component, c.drawable, c.texture or 0, 2)
        end
    elseif not item and AppliedClothing[key] then
        local prev = AppliedClothing[key]
        SetPedComponentVariation(cache.ped, prev.component, prev.drawable or 0, prev.texture or 0, 2)
        AppliedClothing[key] = nil
    end
end

---Picks the male or female clothing entry for the current ped.
---clothing = { component = 5, male = { drawable, texture }, female = { drawable, texture } }
---(a flat { component, drawable, texture } still works for both)
function BTC.ClothingFor(clothing)
    local female = GetEntityModel(cache.ped) == `mp_f_freemode_01`
    local pick = (female and clothing.female) or (not female and clothing.male)
    if pick then
        return { component = clothing.component, drawable = pick.drawable, texture = pick.texture or 0 }
    end
    return clothing.drawable and clothing or nil
end

-- /bagpreview [drawable] [texture]  try bag looks on yourself to find the backpack number for items.lua
RegisterCommand('bagpreview', function(_, args)
    local ped = cache.ped
    local female = GetEntityModel(ped) == `mp_f_freemode_01`
    local count = GetNumberOfPedDrawableVariations(ped, 5)
    local drawable = tonumber(args[1])
    if not drawable then
        drawable = (GetPedDrawableVariation(ped, 5) + 1) % math.max(count, 1)
    end
    local textures = GetNumberOfPedTextureVariations(ped, 5, drawable)
    local texture = math.min(tonumber(args[2]) or 0, math.max(textures - 1, 0))
    SetPedComponentVariation(ped, 5, drawable, texture, 2)
    local msg = ('Bag %d (texture %d of %d) on %s ped, %d bags available. /bagpreview again for the next one.')
        :format(drawable, texture, textures, female and 'female' or 'male', count)
    print('[bt-inventory] ' .. msg)
    notify(msg)
end, false)

RegisterNetEvent('bt-inventory:client:utility', function(key, item)
    applyUtility(key, item)
end)

function BTC.GetUtility(key)
    return BTC.Utility[key]
end

--------------------------------------------------------------------------------
-- Server events
--------------------------------------------------------------------------------
local function requestDrops()
    local list = lib.callback.await('bt-inventory:server:getDrops', false) or {}
    for id in pairs(Drops) do BTC.RemoveDrop(id) end
    for _, drop in ipairs(list) do BTC.AddDrop(drop) end
end

RegisterNetEvent('bt-inventory:client:init', function(snapshot)
    applyInventory(snapshot)
    ui('update', { inventory = snapshot })
    for _, item in ipairs(snapshot.items or {}) do
        local util = BT.UtilityBySlot[item.slot]
        if util then applyUtility(util.key, { name = item.name, slot = item.slot, metadata = item.metadata }) end
    end
    requestDrops()
end)

RegisterNetEvent('bt-inventory:client:update', function(payload)
    local inv = payload and payload.inventory
    if not inv then return end
    if inv.id == 'player' then applyInventory(inv) end
    ui('update', payload)
end)

RegisterNetEvent('bt-inventory:client:rightClosed', function(id)
    ui('rightClosed', { id = id })
end)

RegisterNetEvent('bt-inventory:client:reset', function()
    BTC.Unequip(true)
    for key in pairs(BTC.Utility) do applyUtility(key, nil) end
    PlayerInv, BTC.Slots = nil, {}
    closeInventory()
end)

--------------------------------------------------------------------------------
-- NUI callbacks
--------------------------------------------------------------------------------
RegisterNUICallback('ready', function(_, cb)
    cb({
        items = BT.UIItems(),
        config = {
            slotBase = Config.UtilitySlotBase,
            utility = BT.UtilityList,
            hotbarSlots = Config.Hotbar,
            categories = Config.Categories,
            presets = Config.UIPresets,
            groundSlots = Config.GroundSlots,
        },
        labels = BTC.Labels,
        player = PlayerInv,
    })
end)

RegisterNUICallback('close', function(_, cb)
    cb(1)
    closeInventory()
end)

for _, name in ipairs({ 'move', 'quick', 'sort', 'lock', 'drop' }) do
    RegisterNUICallback(name, function(data, cb)
        cb(lib.callback.await('bt-inventory:server:' .. name, false, data) or { ok = false })
    end)
end

RegisterNUICallback('use', function(data, cb)
    local res = BTC.UseSlot(data.slot)
    cb(res and { ok = res.ok, err = res.err } or { ok = false })
end)

RegisterNUICallback('give', function(data, cb)
    local coords = GetEntityCoords(cache.ped)
    local nearest, nearestDist
    for _, p in ipairs(lib.getNearbyPlayers(coords, Config.Give.distance, false)) do
        local d = #(coords - p.coords)
        if not nearestDist or d < nearestDist then nearest, nearestDist = p, d end
    end
    if not nearest then
        return cb({ ok = false, err = BT.T('no_target') })
    end
    data.target = GetPlayerServerId(nearest.id)
    cb(lib.callback.await('bt-inventory:server:give', false, data) or { ok = false })
end)

--------------------------------------------------------------------------------
-- 3D ground drops
--------------------------------------------------------------------------------
local shownText

local function spawnDrop(drop)
    CreateThread(function()
        local modelName = drop.prop or Config.DefaultDropProp
        local model = GetHashKey(modelName)
        if not IsModelValid(model) then model = GetHashKey(Config.DefaultDropProp) end
        if not lib.requestModel(model, 5000) then return end
        if not Drops[drop.id] or not drop.point or not drop.point.inside then
            SetModelAsNoLongerNeeded(model)
            return
        end

        local c = drop.coords
        local entity = CreateObject(model, c.x, c.y, c.z, false, false, false)
        SetEntityAsMissionEntity(entity, true, true)
        PlaceObjectOnGroundProperly(entity)
        FreezeEntityPosition(entity, true)
        SetEntityCollision(entity, false, false)
        SetModelAsNoLongerNeeded(model)
        drop.entity = entity

        if GetResourceState('ox_target') == 'started' then
            exports.ox_target:addLocalEntity(entity, {
                {
                    name = 'bt_drop_' .. drop.id,
                    icon = 'fa-solid fa-box-open',
                    label = 'Open drop',
                    distance = Config.DropRadius,
                    onSelect = function() BTC.OpenInventory('drop', drop.id) end,
                },
            })
        end
    end)
end

local function despawnDrop(drop)
    if drop.entity then
        if GetResourceState('ox_target') == 'started' then
            pcall(function() exports.ox_target:removeLocalEntity(drop.entity) end)
        end
        if DoesEntityExist(drop.entity) then DeleteEntity(drop.entity) end
        drop.entity = nil
    end
    if shownText == drop.id then
        lib.hideTextUI()
        shownText = nil
    end
end

function BTC.AddDrop(drop)
    if Drops[drop.id] then BTC.RemoveDrop(drop.id) end
    drop.coords = vec3(drop.coords.x, drop.coords.y, drop.coords.z)
    Drops[drop.id] = drop

    local hasTarget = GetResourceState('ox_target') == 'started'
    drop.point = lib.points.new({
        coords = drop.coords,
        distance = Config.DropRenderDistance,
        onEnter = function() spawnDrop(drop) end,
        onExit = function() despawnDrop(drop) end,
        nearby = (not hasTarget) and function(self)
            if self.currentDistance < Config.DropRadius then
                if shownText ~= drop.id then
                    lib.showTextUI('[E] Open drop')
                    shownText = drop.id
                end
                if IsControlJustReleased(0, 38) then BTC.OpenInventory('drop', drop.id) end
            elseif shownText == drop.id then
                lib.hideTextUI()
                shownText = nil
            end
        end or nil,
    })
end

function BTC.RemoveDrop(id)
    local drop = Drops[id]
    if not drop then return end
    Drops[id] = nil
    despawnDrop(drop)
    if drop.point then drop.point:remove() end
end

RegisterNetEvent('bt-inventory:client:dropAdd', function(drop)
    BTC.AddDrop(drop)
end)

RegisterNetEvent('bt-inventory:client:dropRemove', function(id)
    BTC.RemoveDrop(id)
end)

--------------------------------------------------------------------------------
-- Lifecycle
--------------------------------------------------------------------------------
AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if invOpen then SetNuiFocus(false, false) end
    for id in pairs(Drops) do BTC.RemoveDrop(id) end
end)

CreateThread(function()
    while not NetworkIsPlayerActive(cache.playerId) do Wait(250) end
    Wait(1000)
    TriggerServerEvent('bt-inventory:server:playerReady')
end)

-- Exposed for client/compat.lua (file-local state)
BTC.Notify = notify
function BTC.GetWeights()
    return PlayerInv and PlayerInv.weight or 0, PlayerInv and PlayerInv.maxWeight or Config.MaxWeight
end
