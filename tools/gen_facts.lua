-- Derives the fishing facts of Data.lua from the game's own tables and prints them.
--   zones and sub-zones: vmangos world database (skill_fishing_base_level: area id -> base) joined with the client
--   tables UiMapAssignment, UiMap, AreaTable (wago.tools CSV)
--   casting spells: spells whose effect puts out the Fishing Bobber object (SpellEffect 50)
--   lures: items whose spell puts a temporary enchantment (SpellEffect 54) with a fishing bonus on the pole
-- Usage: luajit tools/gen_facts.lua <folder with the CSV files> <file with the INSERT line of skill_fishing_base_level>
local folder, dump = arg[1], arg[2]
local BOBBER = 35591

local function parse(line)
    local fields, pos = {}, 1
    while pos <= #line + 1 do
        if line:sub(pos, pos) == '"' then
            local text, at = "", pos + 1
            while true do
                local quote = line:find('"', at, true)
                if not quote then error("open quote: " .. line:sub(1, 80)) end
                text = text .. line:sub(at, quote - 1)
                if line:sub(quote + 1, quote + 1) ~= '"' then pos = quote + 2 break end
                text, at = text .. '"', quote + 2
            end
            fields[#fields + 1] = text
        else
            local comma = line:find(",", pos, true) or #line + 1
            fields[#fields + 1] = line:sub(pos, comma - 1)
            pos = comma + 1
        end
    end
    return fields
end

-- calls fn(row) with the wanted columns by name; `test` is a cheap look at the raw line first
local function each(name, columns, fn, test)
    local file = assert(io.open(folder .. "/" .. name .. ".csv", "rb"))
    local index, pending = {}, nil
    for line in file:lines() do
        line = line:gsub("\r$", "")
        if pending then line, pending = pending .. "\n" .. line, nil end
        local _, quotes = line:gsub('"', "")
        if quotes % 2 == 1 then
            pending = line
        elseif not next(index) then
            for i, header in ipairs(parse(line)) do index[header:gsub("^\239\187\191", "")] = i end
            for _, column in ipairs(columns) do assert(index[column], name .. " has no column " .. column) end
        elseif not test or test(line) then
            local fields, row = parse(line), {}
            for _, column in ipairs(columns) do row[column] = tonumber(fields[index[column]]) or fields[index[column]] end
            fn(row)
        end
    end
    file:close()
end

local function sorted(set)
    local list = {}
    for key in pairs(set) do list[#list + 1] = key end
    table.sort(list)
    return list
end

-- zones
local base = {}
local sql = assert(io.open(dump, "rb")):read("*a")
for area, value in sql:gmatch("%((%d+),(%-?%d+)%)") do base[tonumber(area)] = tonumber(value) end
local isZone, names, areas, mapOf = {}, {}, {}, {}
each("UiMap", { "ID", "Name_lang", "Type" }, function(r) if r.Type == 3 then isZone[r.ID] = true; names[r.ID] = r.Name_lang end end)
each("AreaTable", { "ID", "AreaName_lang", "ParentAreaID" }, function(r) areas[r.ID] = r end)
each("UiMapAssignment", { "UiMapID", "AreaID", "OrderIndex" }, function(r)
    if isZone[r.UiMapID] and r.AreaID ~= 0 and r.OrderIndex == 0 then mapOf[r.AreaID] = r.UiMapID end
end)
local byBase = {}
for area, map in pairs(mapOf) do
    if base[area] then byBase[base[area]] = byBase[base[area]] or {}; byBase[base[area]][map] = true
    else print("-- no base: " .. map .. " " .. names[map]) end
end
for _, value in ipairs(sorted(byBase)) do print(("    [%d] = { %s },"):format(value, table.concat(sorted(byBase[value]), ", "))) end
for _, area in ipairs(sorted(base)) do
    local a = areas[area]
    if a and not mapOf[area] then
        local zone = a.ParentAreaID
        while zone ~= 0 and not mapOf[zone] and areas[zone] do zone = areas[zone].ParentAreaID end
        local map = mapOf[zone]
        if map and base[zone] ~= base[area] then print(("sub [%d] %s: %q = %d"):format(map, names[map], a.AreaName_lang, base[area]))
        else print("-- left out: " .. area .. " " .. a.AreaName_lang .. " " .. base[area]) end
    end
end

-- spells
local spellName, casts, enchants, enchantment = {}, {}, {}, {}
each("SpellName", { "ID", "Name_lang" }, function(r) spellName[r.ID] = r.Name_lang end)
each("SpellItemEnchantment", { "ID", "Name_lang", "EffectPointsMin_0" }, function(r) enchantment[r.ID] = r end)
each("SpellEffect", { "SpellID", "Effect", "EffectMiscValue_0" }, function(r)
    if r.Effect == 50 and r.EffectMiscValue_0 == BOBBER then casts[r.SpellID] = true end
    if r.Effect == 54 then enchants[r.SpellID] = r.EffectMiscValue_0 end
end)
for _, id in ipairs(sorted(casts)) do print("cast " .. id .. " " .. tostring(spellName[id])) end

-- lures
local spellOf, effects = {}, {}
each("ItemEffect", { "ID", "SpellID" }, function(r) if enchants[r.SpellID] then effects[r.ID] = r.SpellID end end)
each("ItemXItemEffect", { "ItemEffectID", "ItemID" }, function(r) if effects[r.ItemEffectID] then spellOf[r.ItemID] = effects[r.ItemEffectID] end end)
each("ItemSparse", { "ID", "Display_lang", "RequiredSkill", "RequiredSkillRank" }, function(r)
    local spell = spellOf[r.ID]
    local e = spell and enchantment[enchants[spell]]
    if e and e.Name_lang:lower():find("fishing") or e and e.Name_lang:lower():find("lure") then
        print(("lure %d %s: %s, points %s, needs %s of skill %s, spell %d"):format(r.ID, r.Display_lang, e.Name_lang, e.EffectPointsMin_0, r.RequiredSkillRank, r.RequiredSkill, spell))
    end
end)
