--------------------------------------------------------------------------------
-- YOUR ITEMS
-- Add your own items here, and paste the item blocks that come with other scripts.
-- This file loads after the base list (shared/items.lua), so:
--   * a new name adds an item
--   * a name that already exists in the base list replaces that item
-- bt-inventory updates never overwrite this file. Field reference: top of shared/items.lua.
-- Icons: drop <itemname>.png (or .webp) into web/images/.
--------------------------------------------------------------------------------
local items = {

    -- Example (remove the -- to enable):
    -- ['coffee'] = {
    --     label = 'Coffee',
    --     weight = 300,
    --     description = 'Hot, black, and strong.',
    --     client = {
    --         status = { thirst = 150000, stress = -20000 },
    --         anim = 'drinking',
    --         usetime = 3000,
    --         label = 'Drinking',
    --     },
    -- },

}

for name, data in pairs(items) do Items[name] = data end
