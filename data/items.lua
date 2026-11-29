-- Lets qbx_core's qb-bridge (require '@ox_inventory.data.items') read bt-inventory's items:
-- the base list (shared/items.lua) followed by your own items (items.lua).
-- Runs inside the requiring resource, so it must not touch that resource's globals.
-- Works whether this resource's folder is named bt-inventory or ox_inventory.
local self = (debug.getinfo(1, 'S').source or ''):match('^@@?([^/]+)/')
local base

for _, res in ipairs({ self, 'bt-inventory', 'ox_inventory' }) do
    if res then
        base = LoadResourceFile(res, 'shared/items.lua')
        if base then self = res break end
    end
end

assert(base, 'bt-inventory: shared/items.lua not readable (is it listed in files {} of fxmanifest.lua?)')
local env = setmetatable({}, { __index = _G })

local function run(code, file)
    local fn, err = load(code, ('@@%s/%s'):format(self, file), 't', env)
    assert(fn, err)
    fn()
end

run(base, 'shared/items.lua')
local custom = LoadResourceFile(self, 'items.lua')
if custom then run(custom, 'items.lua') end
return env.Items
