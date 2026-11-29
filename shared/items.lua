--------------------------------------------------------------------------------
-- bt-inventory item definitions
--
--   label        display name (metadata.label overrides per item)
--   weight       grams per unit
--   stack        false for unique items (weapons, containers and utility items are never stackable)
--   close        close the inventory after use (default true)
--   description  tooltip text (metadata.description overrides per item)
--   image        optional icon filename inside web/images/ (with or without extension)
--   dropProp     world model spawned when the item is dropped (falls back to Config.DefaultDropProp)
--   rarity       common | uncommon | rare | epic | contraband
--   category     weapons | food | tools | illegal | misc
--   stealable    false = shows as locked/unlootable in player searches
--   durability   true or a starting value (0-100); stored in metadata.durability and shown as a bar
--   utility      key of a Config.UtilitySlots entry this item can be equipped into
--   container    { slots, maxWeight, weightMultiplier, blacklist } opens as a secondary inventory on use
--   clothing     { component, drawable, texture } applied to the ped while equipped in a utility slot
--   armor        starting armor value when equipped in the armor utility slot
--   consume      amount removed after a successful client use (default 1, 0 = never; a fraction such as
--                0.3 wears down 30% durability instead, as in ox_inventory)
--   client       { event, export, usetime, label, anim, prop, disable, cancel, notification, status }
--                executed on the client when used. anim/prop accept presets from data/animations.lua.
--                status = { hunger = 200000, thirst = 200000, stress = -50000 } (1,000,000 = 100%)
--   server       { export = 'resource.function' } called as fn(event, item, inventory, slot) when used
--                (ox_inventory calling convention)
--------------------------------------------------------------------------------

--------------------------------------------------------------------------------
-- BASE ITEMS — shipped with bt-inventory. Updates replace this file.
-- Put your own items (and items from other scripts) in items.lua at the resource root:
-- it loads after this file, so an entry there with the same name overrides one here.
--
-- Derived from ox_inventory data/items.lua and data/weapons.lua
-- (GPL-3.0-or-later, Overextended — see NOTICE.md).
--------------------------------------------------------------------------------

Items = {
    ----------------------------------------------------------------------------
    -- Food & drink
    ----------------------------------------------------------------------------
    ['water'] = {
        label = 'Water', weight = 500, category = 'food', rarity = 'common',
        description = 'Cold, filtered and sealed.', dropProp = 'prop_ld_flow_bottle',
        client = {
            status = { thirst = 200000 }, anim = 'drinking', prop = 'bottle',
            usetime = 2500, label = 'Drinking', notification = 'You drank some refreshing water',
        },
    },
    ['sprunk'] = {
        label = 'Sprunk', weight = 350, category = 'food', rarity = 'common',
        client = {
            status = { thirst = 200000 }, anim = 'drinking',
            prop = { model = 'prop_ld_can_01', pos = vec3(0.01, 0.01, 0.06), rot = vec3(5.0, 5.0, -180.5) },
            usetime = 2500, label = 'Drinking', notification = 'You quenched your thirst with a sprunk',
        },
    },
    ['burger'] = {
        label = 'Burger', weight = 220, category = 'food', rarity = 'common',
        client = {
            status = { hunger = 200000 }, anim = 'eating', prop = 'burger',
            usetime = 2500, label = 'Eating', notification = 'You ate a delicious burger',
        },
    },
    ['mustard'] = {
        label = 'Mustard', weight = 500, category = 'food', rarity = 'common',
        client = {
            status = { hunger = 25000, thirst = 25000 }, anim = 'drinking',
            prop = { model = 'prop_food_mustard', pos = vec3(0.01, 0.0, -0.07), rot = vec3(1.0, 1.0, -1.5) },
            usetime = 2500, notification = 'You.. drank mustard',
        },
    },

    ----------------------------------------------------------------------------
    -- Medical & tools
    ----------------------------------------------------------------------------
    ['bandage'] = {
        label = 'Bandage', weight = 115, category = 'tools', rarity = 'uncommon',
        description = 'Sterile gauze for stopping minor bleeding.', dropProp = 'prop_ld_health_pack',
        client = {
            event = 'bt-inventory:item:bandage',
            anim = { dict = 'missheistdockssetup1clipboard@idle_a', clip = 'idle_a', flag = 49 },
            prop = { model = 'prop_rolled_sock_02', pos = vec3(-0.14, -0.14, -0.08), rot = vec3(-50.0, -50.0, 0.0) },
            disable = { move = true, car = true, combat = true },
            usetime = 2500, label = 'Applying bandage',
        },
    },
    ['medikit'] = {
        label = 'Medikit', weight = 400, category = 'tools', rarity = 'rare',
        description = 'Field kit for treating serious injuries.',
        client = {
            event = 'bt-inventory:item:medikit',
            anim = { dict = 'missheistdockssetup1clipboard@idle_a', clip = 'idle_a', flag = 49 },
            disable = { move = true, car = true, combat = true },
            usetime = 5000, label = 'Treating wounds',
        },
    },
    ['lockpick'] = { label = 'Lockpick', weight = 160, category = 'tools', rarity = 'uncommon' },
    ['parachute'] = {
        label = 'Parachute', weight = 8000, stack = false, category = 'tools', rarity = 'uncommon',
        client = {
            event = 'bt-inventory:item:parachute',
            anim = { dict = 'clothingshirt', clip = 'try_shirt_positive_d' },
            usetime = 1500,
        },
    },
    ['scrapmetal'] = { label = 'Scrap Metal', weight = 80, category = 'misc' },
    ['garbage'] = { label = 'Garbage', category = 'misc' },

    ----------------------------------------------------------------------------
    -- Utility slots (Config.UtilitySlots)
    ----------------------------------------------------------------------------
    ['phone'] = {
        label = 'Phone', weight = 190, stack = false, consume = 0, category = 'tools', rarity = 'uncommon',
        utility = 'phone',
    },
    ['radio'] = {
        label = 'Radio', weight = 1000, stack = false, category = 'tools', rarity = 'uncommon',
        description = 'Short-range two-way radio.', dropProp = 'prop_cs_hand_radio',
        utility = 'radio',
    },
    ['armour'] = {
        label = 'Bulletproof Vest', weight = 3000, stack = false, category = 'tools', rarity = 'rare',
        description = 'Condition drops as it absorbs damage.', dropProp = 'prop_bodyarmour_03',
        durability = 100, utility = 'armor', armor = 100,
    },
    ['backpack'] = {
        label = 'Backpack', weight = 900, stack = false, category = 'tools', rarity = 'rare',
        description = 'Has its own storage. Cannot hold other backpacks.', dropProp = 'p_michael_backpack_s',
        utility = 'backpack', stealable = false,
        -- Bag drawn on the ped while equipped. Find your bag's number in-game with /bagpreview.
        clothing = {
            component = 5,
            male   = { drawable = 45, texture = 0 },
            female = { drawable = 45, texture = 0 },
        },
        container = { slots = 30, maxWeight = 40000, weightMultiplier = 0.8, blacklist = { 'backpack' } },
    },

    ----------------------------------------------------------------------------
    -- Containers, documents & money
    ----------------------------------------------------------------------------
    ['paperbag'] = {
        label = 'Paper Bag', weight = 1, stack = false, close = false, consume = 0, category = 'misc',
        container = { slots = 5, maxWeight = 1000, blacklist = { 'paperbag', 'backpack' } },
    },
    ['identification'] = { label = 'Identification', image = 'card_id.png', stack = false, category = 'misc' },
    ['mastercard'] = { label = 'Fleeca Card', image = 'card_bank.png', stack = false, category = 'misc' },
    ['panties'] = {
        label = 'Knickers', weight = 10, consume = 0, category = 'misc',
        client = {
            status = { thirst = -100000, stress = -25000 }, anim = 'drinking',
            prop = { model = 'prop_cs_panties_02', pos = vec3(0.03, 0.0, 0.02), rot = vec3(0.0, -13.5, -1.5) },
            usetime = 2500,
        },
    },
    ['money'] = { label = 'Money', category = 'misc' },
    ['black_money'] = { label = 'Dirty Money', category = 'illegal' },

    ----------------------------------------------------------------------------
    -- Ammo (ox_inventory weapons.lua) — loaded into the equipped weapon (R / use)
    ----------------------------------------------------------------------------
    ['ammo-9'] = {
        label = '9mm', weight = 7, category = 'weapons', close = false, consume = 0,
        client = { event = 'bt-inventory:client:reload', usetime = 900, label = 'Loading magazine' },
    },
    ['ammo-sniper'] = {
        label = '7.62x51',
        weight = 9,
        category = 'weapons',
        close = false,
        client = { event = 'bt-inventory:client:reload', usetime = 900, label = 'Loading magazine' },
        consume = 0,
    },
    ['ammo-44'] = {
        label = '.44 Magnum',
        weight = 16,
        category = 'weapons',
        close = false,
        client = { event = 'bt-inventory:client:reload', usetime = 900, label = 'Loading magazine' },
        consume = 0,
    },
    ['ammo-laser'] = {
        label = 'Laser charge',
        weight = 1,
        category = 'weapons',
        close = false,
        client = { event = 'bt-inventory:client:reload', usetime = 900, label = 'Loading magazine' },
        consume = 0,
    },
    ['ammo-shotgun'] = {
        label = '12 Gauge',
        weight = 38,
        category = 'weapons',
        close = false,
        client = { event = 'bt-inventory:client:reload', usetime = 900, label = 'Loading magazine' },
        consume = 0,
    },
    ['ammo-45'] = {
        label = '.45 ACP',
        weight = 15,
        category = 'weapons',
        close = false,
        client = { event = 'bt-inventory:client:reload', usetime = 900, label = 'Loading magazine' },
        consume = 0,
    },
    ['ammo-musket'] = {
        label = '.50 Ball',
        weight = 38,
        category = 'weapons',
        close = false,
        client = { event = 'bt-inventory:client:reload', usetime = 900, label = 'Loading magazine' },
        consume = 0,
    },
    ['ammo-heavysniper'] = {
        label = '.50 BMG',
        weight = 51,
        category = 'weapons',
        close = false,
        client = { event = 'bt-inventory:client:reload', usetime = 900, label = 'Loading magazine' },
        consume = 0,
    },
    ['ammo-emp'] = {
        label = 'EMP round',
        weight = 400,
        category = 'weapons',
        close = false,
        client = { event = 'bt-inventory:client:reload', usetime = 900, label = 'Loading magazine' },
        consume = 0,
    },
    ['ammo-railgun'] = {
        label = 'Railgun charge',
        weight = 150,
        category = 'weapons',
        close = false,
        client = { event = 'bt-inventory:client:reload', usetime = 900, label = 'Loading magazine' },
        consume = 0,
    },
    ['ammo-grenade'] = {
        label = '40mm Explosive',
        weight = 400,
        category = 'weapons',
        close = false,
        client = { event = 'bt-inventory:client:reload', usetime = 900, label = 'Loading magazine' },
        consume = 0,
    },
    ['ammo-38'] = {
        label = '.38 LC',
        weight = 15,
        category = 'weapons',
        close = false,
        client = { event = 'bt-inventory:client:reload', usetime = 900, label = 'Loading magazine' },
        consume = 0,
    },
    ['ammo-flare'] = {
        label = 'Flare round',
        weight = 38,
        category = 'weapons',
        close = false,
        client = { event = 'bt-inventory:client:reload', usetime = 900, label = 'Loading magazine' },
        consume = 0,
    },
    ['ammo-rocket'] = {
        label = 'Rocket',
        weight = 500,
        category = 'weapons',
        close = false,
        client = { event = 'bt-inventory:client:reload', usetime = 900, label = 'Loading magazine' },
        consume = 0,
    },
    ['ammo-rifle2'] = {
        label = '7.62x39',
        weight = 8,
        category = 'weapons',
        close = false,
        client = { event = 'bt-inventory:client:reload', usetime = 900, label = 'Loading magazine' },
        consume = 0,
    },
    ['ammo-22'] = {
        label = '.22 Long Rifle',
        weight = 3,
        category = 'weapons',
        close = false,
        client = { event = 'bt-inventory:client:reload', usetime = 900, label = 'Loading magazine' },
        consume = 0,
    },
    ['ammo-rifle'] = {
        label = '5.56x45',
        weight = 4,
        category = 'weapons',
        close = false,
        client = { event = 'bt-inventory:client:reload', usetime = 900, label = 'Loading magazine' },
        consume = 0,
    },
    ['ammo-firework'] = {
        label = 'Firework',
        weight = 200,
        category = 'weapons',
        close = false,
        client = { event = 'bt-inventory:client:reload', usetime = 900, label = 'Loading magazine' },
        consume = 0,
    },
    ['ammo-50'] = {
        label = '.50 AE',
        weight = 45,
        category = 'weapons',
        close = false,
        client = { event = 'bt-inventory:client:reload', usetime = 900, label = 'Loading magazine' },
        consume = 0,
    },

    ----------------------------------------------------------------------------
    -- Weapons (ox_inventory weapons.lua)
    ----------------------------------------------------------------------------
    ['WEAPON_PISTOL'] = { label = 'Pistol', weight = 1130, category = 'weapons', durability = 100 },
    ['WEAPON_MARKSMANPISTOL'] = {
        label = 'Marksman Pistol',
        weight = 1588,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_MACHETE'] = {
        label = 'Machete',
        weight = 1000,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_REVOLVER'] = {
        label = 'Revolver',
        weight = 2260,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_COMBATPDW'] = {
        label = 'Combat PDW',
        weight = 2300,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_MARKSMANRIFLE'] = {
        label = 'Marksman Rifle',
        weight = 7500,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_STONE_HATCHET'] = {
        label = 'Stone Hatchet',
        weight = 800,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_PISTOL50'] = {
        label = 'Pistol .50',
        weight = 2000,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_BATTLERIFLE'] = {
        label = 'Battle Rifle',
        weight = 3300,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_RAILGUNXM3'] = {
        label = 'Railgun XM3',
        weight = 3570,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_BAT'] = {
        label = 'Bat',
        weight = 1134,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_BALL'] = {
        label = 'Ball',
        weight = 149,
        category = 'weapons',
    },
    ['WEAPON_PUMPSHOTGUN'] = {
        label = 'Pump Shotgun',
        weight = 3400,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_GUSENBERG'] = {
        label = 'Gusenberg',
        weight = 4900,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_BULLPUPSHOTGUN'] = {
        label = 'Bullpup Shotgun',
        weight = 3100,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_SNOWLAUNCHER'] = {
        label = 'Snowball Launcher',
        weight = 1000,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_BZGAS'] = {
        label = 'BZ Gas',
        weight = 600,
        category = 'weapons',
    },
    ['WEAPON_CROWBAR'] = {
        label = 'Crowbar',
        weight = 2500,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_HEAVYSHOTGUN'] = {
        label = 'Heavy Shotgun',
        weight = 3600,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_HEAVYPISTOL'] = {
        label = 'Heavy Pistol',
        weight = 1100,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_COMPACTRIFLE'] = {
        label = 'Compact Rifle',
        weight = 3600,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_MINIGUN'] = {
        label = 'Minigun',
        weight = 38500,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_WRENCH'] = {
        label = 'Wrench',
        weight = 2500,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_RAYMINIGUN'] = {
        label = 'Widowmaker',
        weight = 7000,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_BULLPUPRIFLE_MK2'] = {
        label = 'Bullpup Rifle MK2',
        weight = 2900,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_SNSPISTOL_MK2'] = {
        label = 'SNS Pistol MK2',
        weight = 465,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_MUSKET'] = {
        label = 'Musket',
        weight = 4500,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_FIREWORK'] = {
        label = 'Firework Launcher',
        weight = 1000,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_MINISMG'] = {
        label = 'Mini SMG',
        weight = 1270,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_HAMMER'] = {
        label = 'Hammer',
        weight = 1200,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_MICROSMG'] = {
        label = 'Micro SMG',
        weight = 3000,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_ASSAULTRIFLE'] = {
        label = 'Assault Rifle',
        weight = 4500,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_TEARGAS'] = {
        label = 'Tear Gas',
        weight = 600,
        category = 'weapons',
    },
    ['WEAPON_VINTAGEPISTOL'] = {
        label = 'Vintage Pistol',
        weight = 700,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_PRECISIONRIFLE'] = {
        label = 'Precision Rifle',
        weight = 4800,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_ASSAULTSMG'] = {
        label = 'Assault SMG',
        weight = 2900,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_COMBATMG_MK2'] = {
        label = 'Combat MG MK2',
        weight = 8000,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_TACTICALRIFLE'] = {
        label = 'Tactical Rifle',
        weight = 3400,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_KNUCKLE'] = {
        label = 'Knuckle Dusters',
        weight = 300,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_NIGHTSTICK'] = {
        label = 'Nightstick',
        weight = 1000,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_GADGETPISTOL'] = {
        label = 'Perico Pistol',
        weight = 1750,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_SNSPISTOL'] = {
        label = 'SNS Pistol',
        weight = 465,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_COMBATMG'] = {
        label = 'Combat MG',
        weight = 7500,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_SNIPERRIFLE'] = {
        label = 'Sniper Rifle',
        weight = 5000,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_HOMINGLAUNCHER'] = {
        label = 'Homing Launcher',
        weight = 10000,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_STUNGUN'] = {
        label = 'Tazer',
        weight = 227,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_APPISTOL'] = {
        label = 'AP Pistol',
        weight = 1400,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_DOUBLEACTION'] = {
        label = 'Double Action Revolver',
        weight = 940,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_ASSAULTSHOTGUN'] = {
        label = 'Assault Shotgun',
        weight = 5200,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_STICKYBOMB'] = {
        label = 'Sticky Bomb',
        weight = 1000,
        category = 'weapons',
    },
    ['WEAPON_DAGGER'] = {
        label = 'Dagger',
        weight = 800,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_FIREEXTINGUISHER'] = {
        label = 'Fire Extinguisher',
        weight = 8616,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_NAVYREVOLVER'] = {
        label = 'Navy Revolver',
        weight = 4000,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_ADVANCEDRIFLE'] = {
        label = 'Advanced Rifle',
        weight = 3100,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_AUTOSHOTGUN'] = {
        label = 'Sweeper Shotgun',
        weight = 4400,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_SMOKEGRENADE'] = {
        label = 'Smoke Grenade',
        weight = 600,
        category = 'weapons',
    },
    ['WEAPON_MACHINEPISTOL'] = {
        label = 'Machine Pistol',
        weight = 1400,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_FLARE'] = {
        label = 'Flare',
        weight = 250,
        category = 'weapons',
    },
    ['WEAPON_SMG_MK2'] = {
        label = 'SMG Mk2',
        weight = 2700,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_CANDYCANE'] = {
        label = 'Candy Cane',
        weight = 85,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_SMG'] = {
        label = 'SMG',
        weight = 3084,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_SAWNOFFSHOTGUN'] = {
        label = 'Sawn Off Shotgun',
        weight = 2380,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_RPG'] = {
        label = 'RPG',
        weight = 5000,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_REVOLVER_MK2'] = {
        label = 'Revolver MK2',
        weight = 2600,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_RAYPISTOL'] = {
        label = 'Up-n-Atomizer',
        weight = 1540,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_SWITCHBLADE'] = {
        label = 'Switchblade',
        weight = 300,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_HATCHET'] = {
        label = 'Hatchet',
        weight = 1000,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_BOTTLE'] = {
        label = 'Bottle',
        weight = 350,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_RAILGUN'] = {
        label = 'Railgun',
        weight = 3570,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_PUMPSHOTGUN_MK2'] = {
        label = 'Pump Shotgun MK2',
        weight = 3200,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_PROXMINE'] = {
        label = 'Proximity Mine',
        weight = 2500,
        category = 'weapons',
    },
    ['WEAPON_BULLPUPRIFLE'] = {
        label = 'Bullpup Rifle',
        weight = 2900,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_CARBINERIFLE'] = {
        label = 'Carbine Rifle',
        weight = 3100,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_FERTILIZERCAN'] = {
        label = 'Fertilizer Can',
        weight = 12000,
        category = 'weapons',
    },
    ['WEAPON_POOLCUE'] = {
        label = 'Pool Cue',
        weight = 146,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_HEAVYRIFLE'] = {
        label = 'Heavy Rifle',
        weight = 3300,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_SNOWBALL'] = {
        label = 'Snow Ball',
        weight = 5,
        category = 'weapons',
    },
    ['WEAPON_FLASHLIGHT'] = {
        label = 'Flashlight',
        weight = 125,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_GRENADE'] = {
        label = 'Grenade',
        weight = 400,
        category = 'weapons',
    },
    ['WEAPON_PISTOLXM3'] = {
        label = 'WM 29 Pistol',
        weight = 969,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_PISTOL_MK2'] = {
        label = 'Pistol MK2',
        weight = 1000,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_PIPEBOMB'] = {
        label = 'Pipe Bomb',
        weight = 1800,
        category = 'weapons',
    },
    ['WEAPON_ASSAULTRIFLE_MK2'] = {
        label = 'Assault Rifle MK2',
        weight = 2950,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_PETROLCAN'] = {
        label = 'Jerry Can',
        weight = 4000,
        category = 'weapons',
    },
    ['WEAPON_RAYCARBINE'] = {
        label = 'Unholy Hellbringer',
        weight = 3620,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_MOLOTOV'] = {
        label = 'Molotov',
        weight = 1800,
        category = 'weapons',
    },
    ['WEAPON_CERAMICPISTOL'] = {
        label = 'Ceramic Pistol',
        weight = 800,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_COMBATSHOTGUN'] = {
        label = 'Combat Shotgun',
        weight = 4400,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_MILITARYRIFLE'] = {
        label = 'Military Rifle',
        weight = 3600,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_HEAVYSNIPER_MK2'] = {
        label = 'Heavy Sniper MK2',
        weight = 14000,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_MARKSMANRIFLE_MK2'] = {
        label = 'Marksman Rifle MK2',
        weight = 4000,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_KNIFE'] = {
        label = 'Knife',
        weight = 20,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_COMPACTLAUNCHER'] = {
        label = 'Compact Grenade Launcher',
        weight = 2500,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_MG'] = {
        label = 'Machine Gun',
        weight = 9000,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_BATTLEAXE'] = {
        label = 'Battle Axe',
        weight = 6500,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_METALDETECTOR'] = {
        label = 'Metal Detector',
        weight = 1200,
        category = 'weapons',
    },
    ['WEAPON_DBSHOTGUN'] = {
        label = 'Double Barrel Shotgun',
        weight = 3175,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_GRENADELAUNCHER'] = {
        label = 'Grenade Launcher',
        weight = 6500,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_GOLFCLUB'] = {
        label = 'Golf Club',
        weight = 330,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_FLAREGUN'] = {
        label = 'Flare Gun',
        weight = 1000,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_EMPLAUNCHER'] = {
        label = 'Compact EMP Launcher',
        weight = 2750,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_HAZARDCAN'] = {
        label = 'Hazard Can',
        weight = 12000,
        category = 'weapons',
    },
    ['WEAPON_CARBINERIFLE_MK2'] = {
        label = 'Carbine Rifle MK2',
        weight = 3000,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_TECPISTOL'] = {
        label = 'Tactical SMG',
        weight = 1500,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_COMBATPISTOL'] = {
        label = 'Combat Pistol',
        weight = 785,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_SPECIALCARBINE_MK2'] = {
        label = 'Special Carbine MK2',
        weight = 3370,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_HEAVYSNIPER'] = {
        label = 'Heavy Sniper',
        weight = 12700,
        category = 'weapons',
        durability = 100,
    },
    ['WEAPON_SPECIALCARBINE'] = {
        label = 'Special Carbine',
        weight = 3000,
        category = 'weapons',
        durability = 100,
    },
    ['empty_can'] = {
        label = 'Empty Jerrycan',
        weight = 1500,
        description = 'An empty fuel can.',
        image = 'jerry_can.png',
        rarity = 'common',
        category = 'tools',
    },
    ['gopostal_package'] = {
        label = 'GoPostal Package',
        weight = 2000,
        description = 'A parcel waiting to be delivered.',
        image = 'gopostal_package.png',
        dropProp = 'prop_cs_cardbox_01',
        rarity = 'common',
        category = 'misc',
        stealable = false,
        stack = false,
        close = true,
    },
}
