# bt-inventory

**by Breakthrough Development** · a GPL-3.0 fork of [ox_inventory](https://github.com/overextended/ox_inventory)

A modern inventory that runs on **Qbox, QBCore, ESX and standalone** from one resource and answers to every `exports.ox_inventory:*` call, so scripts written for ox_inventory work without changes. It's the inventory every Breakthrough Development script is built on.

> Free and open source under the GPL-3.0. You may use, modify and redistribute it, including commercially, as long as you keep it open under the same license. See [NOTICE.md](NOTICE.md).

---

## Features
- **One resource, any framework:** Qbox, QBCore, ESX or standalone, auto-detected.
- **ox_inventory compatible:** `provide 'ox_inventory'` plus aliased exports. `AddItem`, `RemoveItem`, `Search`, `GetSlot`, `CanCarryItem`, `RegisterStash`, `RegisterShop`, hooks, `server.export` / `client.export` items and more all behave like ox.
- **Metadata everywhere:** per-item durability, serials, custom labels, descriptions and icons.
- **Utility slots:** phone, radio, armor and backpack, with the backpack drawn on the ped.
- **Containers:** backpacks and bags open as their own inventories.
- **Hotbar, pinned slots, quick transfer, sorting, give to player, ground drops.**
- **Shops** with job grades, stock and any currency; blips and shopkeeper peds.
- **Vehicle trunks and gloveboxes** with protection against copied plates.
- **Stashes, police evidence lockers and player searching.**
- **Server-authoritative:** every move, purchase and use is validated on the server.

---

## Installation

1. **Requirements:** [ox_lib](https://github.com/overextended/ox_lib), [oxmysql](https://github.com/overextended/oxmysql), OneSync, and optionally [ox_target](https://github.com/overextended/ox_target) (shop and stash zones, vending machines, trunks).
2. **Remove ox_inventory.** bt-inventory takes its place; don't run both.
3. **Database:** import `sql/install.sql`.
4. **server.cfg:** start it after your framework:
   ```cfg
   ensure oxmysql
   ensure ox_lib
   ensure qbx_core        # or qb-core / es_extended (skip for standalone)
   ensure ox_target       # optional
   ensure bt-inventory
   ```
5. **Framework notes**
   - **Qbox:** works out of the box. qbx_core reads the item list through `@ox_inventory/data/items.lua`, which bt-inventory provides.
   - **QBCore:** items come from bt-inventory, not `qb-core/shared/items.lua`. Copy any custom items over (see below).
   - **ESX:** items come from bt-inventory, not the `items` table. Money stays in ESX accounts.
   - **Standalone:** hunger, thirst and stress are kept in player state bags. Set `Config.StandaloneCashItem` if you want a cash item.

### Coming from ox_inventory
1. Back up your database.
2. Copy your custom items from `ox_inventory/data/items.lua` into `bt-inventory/items.lua` (same format).
3. Copy your icons from `ox_inventory/web/images/` into `bt-inventory/web/images/`.
4. On an empty server, run `/btmigrate scan` to preview, then `/btmigrate all` to copy players, stashes and vehicles. Table names are under `Config.Migration`.

---

## Adding items

Put your items in **`items.lua`** at the resource root. Don't edit `shared/items.lua`: it's the base list and updates replace it. `items.lua` loads after it, so a new name adds an item and an existing name replaces it.

```lua
local items = {
    ['coffee'] = {
        label = 'Coffee',
        weight = 300,                         -- grams
        description = 'Hot, black, and strong.',
        client = {
            status = { thirst = 150000, stress = -20000 },   -- 1,000,000 = 100%
            anim = 'drinking',                -- preset from data/animations.lua, or { dict, clip }
            usetime = 3000,
            label = 'Drinking',
        },
    },
}
```

Scripts that need their own items (including Breakthrough Development scripts) ship a block you paste into this file.

The full field list is at the top of `shared/items.lua`. The most used fields are `label`, `weight`, `stack`, `close`, `description`, `image`, `consume`, `durability`, `client` and `server`, plus bt extras: `rarity`, `category`, `utility`, `container`, `clothing`, `stealable` and `dropProp`.

## Adding icons

Drop `<itemname>.png` (or `.webp`) into **`web/images/`**. The base icons for the stock items are already there. An icon is picked in this order:

1. `metadata.image` on the item itself
2. `image` in the item definition
3. `web/images/<itemname>.png` / `.webp`
4. `web/images/default.png`, if you add one
5. A built-in package glyph

---

## Configuration
Everything is in `config.lua`. The settings people change most:

| Setting | What it does |
|---|---|
| `Config.Framework` | `'auto'`, `'qbox'`, `'qbcore'`, `'esx'` or `'standalone'` |
| `Config.Slots`, `Config.MaxWeight` | Pocket size (weight in grams) |
| `Config.OpenKey`, `Config.Hotbar` | Keybinds and hotbar size |
| `Config.UtilitySlots` | Equipment slots and the events they fire |
| `Config.PlayerSearch` | Who can be searched (state bags) and which jobs can always search |
| `Config.Vehicles` | Trunk distance, lock checks, unowned persistence, fake-plate state keys |
| `Config.Evidence` | Evidence locker access |
| `Config.AllowClientStashCreation` | Leave `false`: when on, clients can create stashes of any size |

Map data lives in `data/`: `shops.lua`, `stashes.lua`, `evidence.lua`, `vehicles.lua` (trunk sizes) and `animations.lua` (item-use presets).

---

## For developers

Call bt-inventory as `exports['bt-inventory']` or `exports.ox_inventory`; both reach the same functions.

**Server:** `AddItem`, `RemoveItem`, `GetItem`, `GetItemCount`, `Search`, `GetSlot`, `GetSlotWithItem`, `GetSlotsWithItem`, `GetEmptySlot`, `SetMetadata`, `SetDurability`, `SetItem`, `CanCarryItem`, `CanCarryWeight`, `CanCarryAmount`, `GetInventory`, `GetInventoryItems`, `ClearInventory`, `RegisterStash`, `RegisterShop`, `CreateTemporaryStash`, `CustomDrop`, `forceOpenInventory`, `ConfiscateInventory` / `ReturnInventory`, `RegisterUsableItem`, `registerHook`, `Items`.

**Client:** `openInventory`, `closeInventory`, `useSlot`, `Search`, `GetItemCount`, `GetPlayerItems`, `GetCurrentWeapon`, `Items`, `displayMetadata`, `GetUtility`, `openNearbyInventory`.

**Usable items** can be wired three ways, checked in this order:

1. `exports['bt-inventory']:RegisterUsableItem(name, function(source, item) end)`. The simplest, and no item-file change is needed.
2. `server = { export = 'resource.fn' }` in the item, called as `fn(event, item, inventory, slot)` like ox. Return `false` from `usingItem` to cancel.
3. The framework's own usable items (`CreateUseableItem` / `RegisterUsableItem`).

**Events:** `ox_inventory:openedInventory`, `ox_inventory:closedInventory`, `ox_inventory:currentWeapon`, `ox_inventory:usedItem`, plus utility-slot events from `Config.UtilitySlots`.

**Fake plates:** set `Entity(vehicle).state.fakeplate = true` from your plate script, and that vehicle gets a temporary trunk instead of the real owner's.

---

## Credits & license
- [Overextended](https://github.com/overextended) for ox_inventory, which this is a fork of.
- [yaroph](https://forum.cfx.re/u/yaroph/) for the base item icons (see `web/images/readme.md`).
- Breakthrough Development for bt-inventory.

Licensed under the **GPL-3.0-or-later**: see [LICENSE](LICENSE), [NOTICE.md](NOTICE.md) and [CHANGES.md](CHANGES.md).
