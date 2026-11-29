--------------------------------------------------------------------------------
-- Registers every export of this resource under the name `ox_inventory` as well,
-- so scripts calling exports.ox_inventory:Something() reach bt-inventory even when
-- `provide` alone is not applied to export lookups. Runs on both server and client.
-- This file must stay first in shared_scripts, before any exports(...) call.
--------------------------------------------------------------------------------
local realExports = exports
local ALIAS = 'ox_inventory'

if GetCurrentResourceName() ~= ALIAS then
    exports = setmetatable({}, {
        __call = function(_, name, fn)
            realExports(name, fn)
            AddEventHandler(('__cfx_export_%s_%s'):format(ALIAS, name), function(setCB)
                setCB(fn)
            end)
        end,
        __index = function(_, key) return realExports[key] end,
    })
end
