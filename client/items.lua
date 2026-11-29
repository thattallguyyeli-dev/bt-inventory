--------------------------------------------------------------------------------
-- Built-in client effects for base items (ox_inventory behaviour).
-- Items point at these through client.event in shared/items.lua.
-- Hunger / thirst / stress (client.status) are applied by the server, not here.
--------------------------------------------------------------------------------

-- Bandage: heals a sixteenth of max health, as in ox_inventory
AddEventHandler('bt-inventory:item:bandage', function()
    local ped = cache.ped
    local max = GetEntityMaxHealth(ped)
    SetEntityHealth(ped, math.min(max, math.floor(GetEntityHealth(ped) + max / 16)))
end)

-- Medikit: heals to full and stops bleeding
AddEventHandler('bt-inventory:item:medikit', function()
    local ped = cache.ped
    SetEntityHealth(ped, GetEntityMaxHealth(ped))
    ClearPedBloodDamage(ped)
end)

-- Parachute: equips a parachute
AddEventHandler('bt-inventory:item:parachute', function()
    local ped = cache.ped
    local hash = `GADGET_PARACHUTE`
    GiveWeaponToPed(ped, hash, 0, true, false)
    SetPedGadget(ped, hash, true)
end)
