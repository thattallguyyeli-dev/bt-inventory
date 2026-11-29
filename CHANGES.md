# Changes from ox_inventory

bt-inventory is a fork of [ox_inventory](https://github.com/overextended/ox_inventory) (GPL-3.0-or-later).
This file documents how it differs, as the GPL and ox_inventory's NOTICE require.

## Architecture
- Server, client and UI were restructured around a framework bridge (`bridge/framework.lua`) supporting Qbox, QBCore, ESX and standalone from one codebase.
- `provide 'ox_inventory'` plus `shared/export_alias.lua` register every export under the `ox_inventory` name as well, so scripts written for ox_inventory keep working.
- The web UI is a new React + Tailwind interface (`web/src`), not ox_inventory's UI.
- Data is stored in bt-inventory's own tables (`sql/install.sql`). `/btmigrate` copies ox_inventory player, stash and vehicle data.

## Items
- Base items live in `shared/items.lua`, derived from ox_inventory `data/items.lua` and `data/weapons.lua`. Server owners add their own items in `items.lua` (loaded after the base list; same name overrides).
- Extra item fields: `rarity`, `category`, `stealable`, `utility`, `clothing`, `armor`, `dropProp`, `container`.
- Item use follows the ox calling convention for `client.event`, `client.export` and `server.export`, and supports `client.status`, `anim`, `prop` (with presets from `data/animations.lua`), `disable`, `cancel`, `notification` and fractional `consume`.
- Hunger, thirst and stress from `client.status` are applied on the server through the framework bridge, and only after the server-started use finishes.
- Weapon attachments and tints (ox `weapons.lua` components), weapon licenses (shop items with `license` are skipped) and crafting are not implemented.
- ox's `shared.police` in the data files is replaced by `Config.PoliceGroups`.

## Features added
- Utility (equipment) slots for phone, radio, armor and backpack, with backpack clothing on the ped.
- Pinned (locked) slots, quick transfer, sorting and a hotbar.
- Container items opened as secondary inventories.
- Shop purchases with grade checks, stock and per-shop currencies; shopkeeper peds and blips.
- Vehicle trunks and gloveboxes keyed by plate, with protection against copied plates (fake-plate state bags, model checks against the vehicles table, one vehicle per plate at a time).

## Security hardening (1.1.0)
- Characters are saved before they can be loaded again, so a fast re-login can't roll back or duplicate items.
- Weapon ammo and armor durability reported by clients can only go down; loading ammo goes through the server.
- Shop and drop access is checked against distance for the whole session.
- Failed database writes keep the inventory marked for the next save.
