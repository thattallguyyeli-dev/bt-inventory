--------------------------------------------------------------------------------
-- ox_inventory-compatible event hooks (registerHook / removeHooks)
--
-- Supported events: swapItems, openInventory, openShop, buyItem.
-- Payloads follow ox_inventory's shapes so existing hook code keeps working.
-- Not implemented (hooks registered for them are stored but never fire):
--   createItem, craftItem, usingItem.
--------------------------------------------------------------------------------

local eventHooks = {}
local microtime = os.microtime

local function itemFilter(filter, item, secondItem)
    local itemName = type(item) == 'table' and item.name or item

    if not itemName or not filter[itemName] then
        if type(secondItem) ~= 'table' or not filter[secondItem.name] then
            return false
        end
    end

    return true
end

local function inventoryFilter(filter, inventory, secondInventory)
    for i = 1, #filter do
        local pattern = filter[i]

        if (inventory and inventory:match(pattern)) or (secondInventory and secondInventory:match(pattern)) then
            return true
        end
    end

    return false
end

local function typeFilter(filter, invType)
    return filter[invType] or false
end

---Runs every matching hook. Returns { success = bool, finish = function(ok) }.
---Call `result.finish(true)` once the action has actually been applied: that fires the
---post-event (`TriggerEvent(hookId, success, payload)`) ox scripts can listen for.
function BT.TriggerHooks(event, payload)
    local hooks = eventHooks[event]
    local ids = {}
    local result = { success = false }

    function result.finish(ok)
        if #ids == 0 then return end
        local list = ids
        ids = {}
        SetTimeout(50, function()
            payload.hookId = nil
            for i = 1, #list do
                TriggerEvent(list[i], ok and true or false, payload)
            end
        end)
    end

    if hooks then
        local fromInventory = payload.fromInventory and tostring(payload.fromInventory)
            or payload.inventoryId and tostring(payload.inventoryId)
            or payload.shopType and tostring(payload.shopType)
        local toInventory = payload.toInventory and tostring(payload.toInventory)

        for i = 1, #hooks do
            local hook = hooks[i]
            payload.hookId = hook.hookId

            if hook.itemFilter and not itemFilter(hook.itemFilter, payload.fromSlot or payload.item or payload.itemName or payload.recipe, payload.toSlot) then
                goto continue
            end

            if hook.inventoryFilter and not inventoryFilter(hook.inventoryFilter, fromInventory, toInventory) then
                goto continue
            end

            if hook.typeFilter and not typeFilter(hook.typeFilter, payload.inventoryType or payload.shopType or payload.fromType) then
                goto continue
            end

            ids[#ids + 1] = hook.hookId

            if hook.__call then
                local start = microtime()
                local ok, response = pcall(hook, payload)
                local elapsed = microtime() - start

                if not ok then
                    print(('[bt-inventory] hook "%s" errored: %s'):format(hook.hookId, tostring(response)))
                elseif elapsed >= 10000 then
                    print(('[bt-inventory] hook "%s" took %.2fms'):format(hook.hookId, elapsed / 1e3))
                end

                if ok and response == false then
                    if hook.print then
                        print(('[bt-inventory] hook "%s" rejected the action'):format(hook.hookId))
                    end
                    ids = {}
                    return result
                end
            end

            ::continue::
        end
    end

    result.success = true
    return result
end

exports('registerHook', function(event, ref, options)
    if not eventHooks[event] then
        eventHooks[event] = {}
    end

    local mt = ref and getmetatable(ref)
    local idx = #eventHooks[event] + 1
    local resource = GetInvokingResource() or GetCurrentResourceName()

    if mt then
        mt.__index = mt
        mt.__newindex = nil
    end

    if not ref then
        ref = options or {}
        options = nil
    end

    ref.resource = resource
    ref.hookId = ('%s:%s:%s'):format(resource, event, idx)

    if options then
        for k, v in pairs(options) do
            ref[k] = v
        end
    end

    eventHooks[event][idx] = ref

    return ref.hookId
end)

local function removeResourceHooks(resource, id)
    for _, hooks in pairs(eventHooks) do
        for i = #hooks, 1, -1 do
            local hook = hooks[i]

            if hook.resource == resource and (not id or hook.hookId == id) then
                table.remove(hooks, i)
            end
        end
    end
end

AddEventHandler('onResourceStop', function(resource)
    removeResourceHooks(resource)
end)

exports('removeHooks', function(id)
    removeResourceHooks(GetInvokingResource() or GetCurrentResourceName(), id)
end)
