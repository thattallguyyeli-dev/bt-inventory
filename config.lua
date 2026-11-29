Config = {}

--------------------------------------------------------------------------------
-- CORE
--------------------------------------------------------------------------------
-- 'auto' | 'qbox' | 'qbcore' | 'esx' | 'standalone'
-- Auto-detection runs when bt-inventory starts, so ensure it AFTER your framework.
Config.Framework = 'auto'
Config.Debug = false

-- Police jobs (job = minimum grade). Used by the police armoury shop and police lockers in data/.
Config.PoliceGroups = { police = 0, sheriff = 0 }

Config.Slots = 30                 -- player pocket slots (1-5 are the hotbar)
Config.MaxWeight = 75000          -- grams
Config.Hotbar = 5                 -- number of pinned hotbar slots (keys 1..5)
Config.OpenKey = 'TAB'           -- opens the full inventory (Tab also closes it)
Config.HotbarKey = 'Z'            -- flashes the hotbar (keys 1-5 select hotbar slots)
Config.ScreenBlur = false         -- GTA screen blur behind the inventory
Config.DisableWeaponWheel = true
Config.SaveInterval = 5           -- minutes between database flushes of dirty inventories

-- Standalone only: name of an item that represents cash (nil = no cash badge / no payments).
Config.StandaloneCashItem = nil

--------------------------------------------------------------------------------
-- UTILITY (EQUIPMENT) SLOTS
-- Slot numbers are Config.UtilitySlotBase + position in this list
-- (phone = 101, radio = 102, armor = 103, backpack = 104).
-- An item fits a utility slot when its definition has utility = '<key>'.
-- `event` is fired client-side as TriggerEvent(event, isEquipped, item).
--------------------------------------------------------------------------------
Config.UtilitySlotsEnabled = true
Config.UtilitySlotBase = 100
Config.UtilitySlots = {
    { key = 'phone',    label = 'Phone',    icon = 'Smartphone',  event = 'bt-inventory:utility:phone' },
    { key = 'radio',    label = 'Radio',    icon = 'Radio',       event = 'bt-inventory:utility:radio' },
    { key = 'armor',    label = 'Armor',    icon = 'ShieldCheck', event = 'bt-inventory:utility:armor' },
    { key = 'backpack', label = 'Backpack', icon = 'Backpack',    event = 'bt-inventory:utility:backpack' },
}

--------------------------------------------------------------------------------
-- GROUND DROPS
--------------------------------------------------------------------------------
Config.DefaultDropProp = 'prop_paper_bag_small'
Config.DropRadius = 2.0           -- how close you must be to open / drop into an existing pile
Config.MoneyItemIsCash = true       -- ox treats the `money` item as cash; map it onto the framework cash account
Config.ShopMaxBuy = 100             -- most units one drag can buy from an unlimited-stock shop
Config.DropSlots = 50
Config.DropMaxWeight = 150000
Config.DropLifetime = 30          -- minutes before an untouched drop is removed
Config.DropRenderDistance = 40.0  -- props only spawn inside this range
Config.GroundSlots = 30           -- empty "ground" slots drawn in the UI when nothing is nearby

--------------------------------------------------------------------------------
-- PLAYER INTERACTION
--------------------------------------------------------------------------------
Config.Give = { distance = 3.0 }

-- Searching another player (exports.ox_inventory:openInventory('player', serverId)).
-- Allowed when the target has ANY listed statebag set to true, or the searcher holds a listed job/gang.
-- Items with stealable = false, items in pinned (locked) slots and equipped utility slots are never lootable.
Config.PlayerSearch = {
    enabled = true,
    distance = 3.0,
    states = { 'isDead', 'dead', 'handsUp', 'cuffed', 'isCuffed', 'isLastStand' },
    jobs = { police = 0, sheriff = 0 },
}

--------------------------------------------------------------------------------
-- MAP LOCATIONS (data/shops.lua, data/stashes.lua, data/evidence.lua)
--------------------------------------------------------------------------------
-- Police evidence lockers: any point in data/evidence.lua opens stash `evidence-<number>`.
Config.Evidence = {
    groups = { police = 0, sheriff = 0 },
    slots = 100,
    weight = 100000,
    maxLocker = 9999,       -- highest locker number an officer can type
    distance = 5.0,         -- how close to an evidence point the server requires
}
-- Vehicle trunks / gloveboxes (sizes per class and model: data/vehicles.lua)
Config.Vehicles = {
    ownedTable = nil,           -- nil = player_vehicles (Qbox/QBCore) or owned_vehicles (ESX)
    persistUnowned = false,     -- also save trunks of vehicles nobody owns (NPC / spawned cars)
    checkLocks = true,          -- locked vehicles cannot have their trunk opened
    trunkDistance = 6.0,        -- server: max distance from the vehicle's centre
    bootDistance = 1.5,         -- client: how close to the boot (or bonnet) you must stand
    openKey = true,             -- the open key opens the glovebox in a vehicle / the trunk at the boot
    -- Entity state bag keys plate scripts set on a vehicle wearing a fake plate. Those vehicles get a
    -- temporary trunk/glovebox, so a copied plate never opens the real owner's saved storage.
    fakePlateStates = { 'fakeplate', 'fakePlate', 'bt_fakeplate' },
}
Config.ShopPedDistance = 40.0   -- shopkeeper peds spawn inside this range
Config.DebugZones = false       -- draw ox_target zones (for tuning coordinates)

-- Allow clients to create stashes on the fly (ox_inventory behaviour). Leave false for security.
Config.AllowClientStashCreation = false

--------------------------------------------------------------------------------
-- WEAPONS
--------------------------------------------------------------------------------
Config.WeaponAmmo = {
    WEAPON_ADVANCEDRIFLE = 'ammo-rifle',
    WEAPON_APPISTOL = 'ammo-9',
    WEAPON_ASSAULTRIFLE = 'ammo-rifle2',
    WEAPON_ASSAULTRIFLE_MK2 = 'ammo-rifle2',
    WEAPON_ASSAULTSHOTGUN = 'ammo-shotgun',
    WEAPON_ASSAULTSMG = 'ammo-rifle',
    WEAPON_AUTOSHOTGUN = 'ammo-shotgun',
    WEAPON_BATTLERIFLE = 'ammo-rifle2',
    WEAPON_BULLPUPRIFLE = 'ammo-rifle',
    WEAPON_BULLPUPRIFLE_MK2 = 'ammo-rifle',
    WEAPON_BULLPUPSHOTGUN = 'ammo-shotgun',
    WEAPON_CARBINERIFLE = 'ammo-rifle',
    WEAPON_CARBINERIFLE_MK2 = 'ammo-rifle',
    WEAPON_CERAMICPISTOL = 'ammo-9',
    WEAPON_CHROMEG17GMSHOP = 'ammo-45',
    WEAPON_COMBATMG = 'ammo-rifle',
    WEAPON_COMBATMG_MK2 = 'ammo-rifle2',
    WEAPON_COMBATPDW = 'ammo-9',
    WEAPON_COMBATPISTOL = 'ammo-9',
    WEAPON_COMBATSHOTGUN = 'ammo-shotgun',
    WEAPON_COMPACTLAUNCHER = 'ammo-grenade',
    WEAPON_COMPACTRIFLE = 'ammo-rifle2',
    WEAPON_DBSHOTGUN = 'ammo-shotgun',
    WEAPON_DOUBLEACTION = 'ammo-38',
    WEAPON_EMPLAUNCHER = 'ammo-emp',
    WEAPON_FIREWORK = 'ammo-firework',
    WEAPON_FLAREGUN = 'ammo-flare',
    WEAPON_GADGETPISTOL = 'ammo-9',
    WEAPON_GRENADELAUNCHER = 'ammo-grenade',
    WEAPON_GUSENBERG = 'ammo-45',
    WEAPON_HEAVYPISTOL = 'ammo-45',
    WEAPON_HEAVYRIFLE = 'ammo-rifle',
    WEAPON_HEAVYSHOTGUN = 'ammo-shotgun',
    WEAPON_HEAVYSNIPER = 'ammo-heavysniper',
    WEAPON_HEAVYSNIPER_MK2 = 'ammo-heavysniper',
    WEAPON_HOMINGLAUNCHER = 'ammo-rocket',
    WEAPON_MACHINEPISTOL = 'ammo-9',
    WEAPON_MARKSMANPISTOL = 'ammo-22',
    WEAPON_MARKSMANRIFLE = 'ammo-sniper',
    WEAPON_MARKSMANRIFLE_MK2 = 'ammo-sniper',
    WEAPON_MG = 'ammo-rifle2',
    WEAPON_MICROSMG = 'ammo-45',
    WEAPON_MILITARYRIFLE = 'ammo-rifle',
    WEAPON_MINIGUN = 'ammo-rifle2',
    WEAPON_MINISMG = 'ammo-9',
    WEAPON_MUSKET = 'ammo-musket',
    WEAPON_NAVYREVOLVER = 'ammo-44',
    WEAPON_PISTOL = 'ammo-9',
    WEAPON_PISTOL50 = 'ammo-50',
    WEAPON_PISTOLXM3 = 'ammo-9',
    WEAPON_PISTOL_MK2 = 'ammo-9',
    WEAPON_PRECISIONRIFLE = 'ammo-sniper',
    WEAPON_PUMPSHOTGUN = 'ammo-shotgun',
    WEAPON_PUMPSHOTGUN_MK2 = 'ammo-shotgun',
    WEAPON_RAILGUN = 'ammo-railgun',
    WEAPON_RAILGUNXM3 = 'ammo-railgun',
    WEAPON_RAYCARBINE = 'ammo-laser',
    WEAPON_RAYMINIGUN = 'ammo-laser',
    WEAPON_REVOLVER = 'ammo-44',
    WEAPON_REVOLVER_MK2 = 'ammo-44',
    WEAPON_RPG = 'ammo-rocket',
    WEAPON_SAWNOFFSHOTGUN = 'ammo-shotgun',
    WEAPON_SMG = 'ammo-9',
    WEAPON_SMG_MK2 = 'ammo-9',
    WEAPON_SNIPERRIFLE = 'ammo-sniper',
    WEAPON_SNSPISTOL = 'ammo-45',
    WEAPON_SNSPISTOL_MK2 = 'ammo-45',
    WEAPON_SPECIALCARBINE = 'ammo-rifle',
    WEAPON_SPECIALCARBINE_MK2 = 'ammo-rifle',
    WEAPON_TACTICALRIFLE = 'ammo-rifle',
    WEAPON_TECPISTOL = 'ammo-9',
    WEAPON_VINTAGEPISTOL = 'ammo-9',
}
Config.ReloadAmount = 30          -- rounds loaded per use of an ammo item
Config.ReloadDebug = true         -- print what each reload key press does to the F8 console

--------------------------------------------------------------------------------
-- UI DEFAULTS (players can change these in the in-game settings modal)
--------------------------------------------------------------------------------
Config.Categories = {
    { key = 'weapons', label = 'Weapons' },
    { key = 'food',    label = 'Food' },
    { key = 'tools',   label = 'Tools' },
    { key = 'illegal', label = 'Illegal' },
}

Config.UIPresets = {
    defaultAccent = '#7dd3fc',
    defaultOpacity = 0.88,
    defaultBlur = 14,
    defaultDensity = 'normal',    -- 'compact' | 'normal' | 'large'
    sounds = true,
    densities = { compact = 56, normal = 66, large = 78 },
    accents = {
        { name = 'Ice',      hex = '#7dd3fc' },
        { name = 'Signal',   hex = '#fbbf24' },
        { name = 'Fern',     hex = '#86efac' },
        { name = 'Coral',    hex = '#fb7185' },
        { name = 'Orchid',   hex = '#d8b4fe' },
        { name = 'Steel',    hex = '#cbd5e1' },
    },
}

--------------------------------------------------------------------------------
-- MESSAGES (shown to players)
--------------------------------------------------------------------------------
Config.Text = {
    not_loaded = 'Your inventory is not loaded yet.',
    invalid_slot = 'That slot is not valid.',
    invalid_item = 'That item does not exist.',
    invalid_count = 'Invalid amount.',
    invalid_inventory = 'That inventory does not exist.',
    invalid_stash = 'That stash does not exist.',
    invalid_type = 'That inventory type is not available.',
    no_space = 'Not enough free slots.',
    too_heavy = 'That is too heavy to carry.',
    not_enough = 'Not enough of that item.',
    locked = 'That slot is locked. Unlock it first.',
    blacklisted = 'That item cannot be stored in here.',
    not_allowed = 'You cannot do that.',
    no_access = 'You do not have access to this.',
    too_far = 'You are too far away.',
    busy = 'Slow down, your last action is still processing.',
    no_target = 'There is nobody close enough.',
    unstealable = 'You cannot take that item.',
    container_open = 'Close the container first.',
    utility_mismatch = 'That item does not fit this equipment slot.',
    not_usable = 'That item cannot be used.',
    not_container = 'That item is not a container.',
    no_money = 'You cannot afford that.',
    out_of_stock = 'That item is out of stock.',
    vehicle_locked = 'The vehicle is locked.',
    no_storage = 'This vehicle has no storage there.',
}

--------------------------------------------------------------------------------
-- MIGRATION (/btmigrate, see server/migrate.lua)
-- Reads ox_inventory data and writes it into bt-inventory's tables.
--------------------------------------------------------------------------------
Config.Migration = {
    playerTable = 'players',          -- Qbox / QBCore: players (citizenid) | ESX: users (identifier)
    playerColumn = 'citizenid',
    vehicleTable = 'player_vehicles', -- needs `plate`, `trunk`, `glovebox` columns (ox adds trunk/glovebox)
    -- Items that are never copied (cash/accounts are held by the framework, not the inventory).
    skipItems = { money = true, black_money = true },
}
