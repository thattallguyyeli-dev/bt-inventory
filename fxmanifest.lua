fx_version 'cerulean'
game 'gta5'
lua54 'yes'

-- bt-inventory — a fork of ox_inventory (https://github.com/overextended/ox_inventory)
-- Copyright (C) 2021-2026 Linden, Luke, Dunak and contributors (ox_inventory)
-- Copyright (C) 2026 Breakthrough Development (bt-inventory changes)
-- Licensed under GPL-3.0-or-later. See LICENSE, NOTICE.md and CHANGES.md.

name 'bt-inventory'
author 'Breakthrough Development'
description 'Multi-framework inventory (Qbox / QBCore / ESX / standalone), a GPL fork of ox_inventory'
version '1.1.0'
license 'GPL-3.0-or-later'

-- Lets every third-party script that calls exports.ox_inventory:* resolve to this resource.
-- Do NOT run the real ox_inventory alongside bt-inventory.
provide 'ox_inventory'

ui_page 'web/build/index.html'

shared_scripts {
    '@ox_lib/init.lua',
    'shared/export_alias.lua',
    'config.lua',
    'shared/items.lua',
    'items.lua',
    'shared/utils.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'bridge/framework.lua',
    'server/main.lua',
    'server/exports.lua',
    'server/commands.lua',
    'server/compat.lua',
    'server/hooks.lua',
    'server/shops.lua',
    'server/locations.lua',
    'server/vehicles.lua',
    'server/migrate.lua',
}

client_scripts {
    'client/main.lua',
    'client/items.lua',
    'client/exports.lua',
    'client/compat.lua',
    'client/locations.lua',
    'client/vehicles.lua',
}

-- Built NUI + item icons (web/images/*.png / *.webp: the base icons plus any you add)
files {
    'web/build/index.html',
    'web/build/**/*',
    'web/images/*.png',
    'web/images/*.webp',
    'data/items.lua',
    'data/animations.lua',
    'data/weapons.lua',
    'data/shops.lua',
    'data/stashes.lua',
    'data/evidence.lua',
    'data/vehicles.lua',
    'shared/items.lua',
    'items.lua',
}

dependencies {
    'ox_lib',
    'oxmysql',
}
