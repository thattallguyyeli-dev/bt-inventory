-- Lets qbx_core's qb-bridge (require '@ox_inventory.data.weapons') read bt-inventory's weapons.
-- bt-inventory keeps weapons, ammo and attachments inside shared/items.lua, so this splits
-- them back out into the { Weapons, Components, Ammo } shape ox_inventory uses.
local self = (debug.getinfo(1, 'S').source or ''):match('^@@?([^/]+)/')
local src

for _, res in ipairs({ self, 'bt-inventory', 'ox_inventory' }) do
    if res then
        src = LoadResourceFile(res, 'shared/items.lua')
        if src then self = res break end
    end
end

local out = { Weapons = {}, Components = {}, Ammo = {} }
if not src then return out end

local env = setmetatable({}, { __index = _G })
local fn = load(src, ('@@%s/shared/items.lua'):format(self), 't', env)
if not fn or not pcall(fn) or type(env.Items) ~= 'table' then return out end

for name, data in pairs(env.Items) do
    local lower = tostring(name):lower()
    if lower:find('^weapon_') then
        out.Weapons[name] = data
    elseif lower:find('^ammo') then
        out.Ammo[name] = data
    elseif lower:find('^at_') then
        out.Components[name] = data
    end
end

return out
