BT = BT or {}

if IsDuplicityVersion() then
    math.randomseed(os.time())
else
    math.randomseed(GetGameTimer())
end

--------------------------------------------------------------------------------
-- Item definition normalisation
--------------------------------------------------------------------------------
Items = Items or {}

for name, def in pairs(Items) do
    def.name = name
    def.label = def.label or name
    def.weight = def.weight or 0
    def.rarity = def.rarity or 'common'
    def.category = def.category or 'misc'
    if def.stealable == nil then def.stealable = true end
    if def.close == nil then def.close = true end

    if name:find('^WEAPON_') then
        def.weapon = true
        def.stack = false
        if def.category == 'misc' then def.category = 'weapons' end
    end
    if def.container or def.utility then def.stack = false end
    if def.stack == nil then def.stack = true end
end

---Looks an item up by name, tolerating case differences (weapons are upper-case).
---@param name string
---@return table|nil
function BT.ItemDef(name)
    if type(name) ~= 'string' then return nil end
    return Items[name] or Items[name:lower()] or Items[name:upper()]
end

--------------------------------------------------------------------------------
-- Utility slot lookup tables
--------------------------------------------------------------------------------
BT.UtilityBySlot, BT.UtilityByKey, BT.UtilityList = {}, {}, {}

if Config.UtilitySlotsEnabled then
    for index, u in ipairs(Config.UtilitySlots) do
        local entry = {
            key = u.key,
            label = u.label,
            icon = u.icon,
            event = u.event,
            slot = Config.UtilitySlotBase + index,
        }
        BT.UtilityBySlot[entry.slot] = entry
        BT.UtilityByKey[entry.key] = entry
        BT.UtilityList[#BT.UtilityList + 1] = entry
    end
end

--------------------------------------------------------------------------------
-- Text + table helpers
--------------------------------------------------------------------------------
function BT.T(code)
    return Config.Text[code] or tostring(code)
end

function BT.DeepCopy(t)
    if type(t) ~= 'table' then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = BT.DeepCopy(v) end
    return out
end

---Exact metadata equality (nil is treated as an empty table).
function BT.MetaEqual(a, b)
    a, b = a or {}, b or {}
    for k, v in pairs(a) do
        if type(v) == 'table' then
            if type(b[k]) ~= 'table' or not BT.MetaEqual(v, b[k]) then return false end
        elseif b[k] ~= v then
            return false
        end
    end
    for k in pairs(b) do
        if a[k] == nil then return false end
    end
    return true
end

---True when every key in `filter` matches the same key in `md`.
function BT.MetaMatches(md, filter)
    if not filter then return true end
    md = md or {}
    for k, v in pairs(filter) do
        if type(v) == 'table' then
            if type(md[k]) ~= 'table' or not BT.MetaMatches(md[k], v) then return false end
        elseif md[k] ~= v then
            return false
        end
    end
    return true
end

--------------------------------------------------------------------------------
-- UI-safe item definitions (sent to the NUI)
--------------------------------------------------------------------------------
function BT.UIItems()
    local out = {}
    for name, def in pairs(Items) do
        out[name] = {
            name = name,
            label = def.label,
            weight = def.weight,
            stack = def.stack,
            description = def.description,
            image = def.image,
            rarity = def.rarity,
            category = def.category,
            stealable = def.stealable,
            durability = (def.durability ~= nil and def.durability ~= false) or nil,
            utility = def.utility,
            container = def.container ~= nil or nil,
            close = def.close,
        }
    end
    return out
end
