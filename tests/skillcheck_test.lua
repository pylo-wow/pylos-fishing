-- Offline check of SkillCheck.lua: is the skill enough for the water, now and with the bags; the list of what is there.
local dir = arg[1]
local Frame = dofile(dir .. "/tests/frame_stub.lua")()
local H = dofile(dir .. "/tests/harness.lua")
local eq = H.eq
local fm = H.newFm()
fm.ApplyWindowStyle = function() end
assert(loadfile(dir .. "/Data.lua"))("PylosFishing", fm) -- the real lists of items
local counts, total, rank, base = {}, 300, 300, 330
fm.ItemCount = function(id) return counts[id] or 0 end
local bank = {}; fm.BankCount = function(id) return bank[id] or 0 end
fm.ItemName = function(id) return "Item" .. id end
fm.ItemIcon = function(id) return "icon" .. id end
fm.Whereabouts = function() return 1430, "Deadwind Pass" end
fm.skill = { Reach = function() return 300 end, NextRank = function() end, Percent = function(need, total)
        return math.max(0, math.min(100, 5 + total - need + 95))
    end, Total = function() if total then return total, rank end end,
    NeedsOf = function(map, sub) local b = sub == "Bay of Storms" and 330 or fm.data.ZONE_BASE[map]; if b then return b, b + 95 end end,
    ZoneNeeds = function() if base then return base, base + 95 end end }
local function has(id) return (counts[id] or 0) > 0 end
local foodOn, foodPoints = false, nil
local function usable(id, anywhere) return anywhere or has(id) end
local luremaster = false
local lureIn, foodIn = 0, 0
fm.supply = { Working = function() return lureIn, foodIn end, Luremaster = function() return luremaster end, UsableLure = usable, UsableFood = usable, FoodOn = function() return foodOn end, FoodTimer = function() return 900, foodPoints end }
local skip, autoLure, autoFood, askedPlace, askedExtra = true, nil, nil, nil, nil
fm.supply.Plan = function(how) -- what is on, else what the test wants; the real one: tests/plan_test.lua
    askedPlace, askedExtra = how.place, how.extra; assert(how.all and how.fresh, "also what is switched off, and not what is on")
    local lure, food = not skip and not how.noPole and autoLure or nil, autoFood
    return { lure = lure or nil, lureBonus = fm.data.LURES[lure] or 0, food = food, foodBonus = food and fm.data.FOODS[food][1] or 0,
        noLure = lure == nil and (skip and "none needed here" or "nothing usable in the bag") or nil, noFood = not food and "nothing usable in the bag" or nil }
end
local gain, pole, items = 0, { id = 6256 }, {}
fm.rod = { Usable = function() return true end, Plan = function() return gain, pole end, FishingItems = function() return items end }
UnitFactionGroup = function() return "Alliance" end
local MINUTE = { [6532] = 205, [6530] = 2.5, [13930] = 0.67, [8957] = 560, [291005] = 0 }
fm.supply.Rank = function(id) return id == 8957 and 1e7 or id end
fm.supply.PerMinute = function(id) return MINUTE[id] or 0, MINUTE[id] and 0 or 1 end
fm.ShortMoney = function(c) return c >= 100 and math.floor(c / 100) .. "|cffc7c7cfs|r " .. c % 100 .. "|cffeda55fc|r" or c .. "|cffeda55fc|r" end
assert(loadfile(dir .. "/SkillCheck.lua"))("PylosFishing", fm)
local check = fm.check

-- the states: rank 300, the pole in the hand (the texts: tests/checktext_test.lua)
local function State() local i = check.Look(); return i.state .. " " .. tostring(i.percent) end
items = { { id = 6256, slot = fm.MAIN_HAND, total = 0, bonus = 0, worn = true, kind = "pole" } }
total = nil; eq(State(), "unlearned nil", "no fishing"); total = 300
base = nil; eq(State(), "unknown nil", "water not in the table"); base = 205
eq(State(), "plain 100", "300 of 300: enough without anything")
skip, autoLure, autoFood = false, 6532, 8957; local _, words = check.Words(check.Look()); eq(words:find("Skill 300, needed 300", 1, true) ~= nil, true, "the skill without the lure and food it would still take")
base, gain = 330, 35; local info = check.Look(); eq(info.gear .. " " .. info.lure .. " " .. info.food .. " " .. info.percent, "35 75 18 100", "gear from the bags, lure, food")
total, lureIn, foodIn = 393, 75, 18; info = check.Look(); eq(info.gear .. " " .. info.skill, "35 428", "what is on is not counted twice"); total, lureIn, foodIn = 300, 0, 0
autoFood = nil; info = check.Look(); eq(info.percent, 85, "80 over the base"); assert(select(2, check.Words(info)):find("Skill 300 + 110 = 410, needed 425", 1, true), "the sum in the text")
fm.db.autoSupplies, fm.db.autoGear = false, false; info = check.Look(); eq(info.gear .. " " .. info.lure, "35 75", "switched off: counted all the same")
fm.db.autoSupplies, fm.db.autoGear = nil, nil
counts, bank, items, gain, autoLure, skip = {}, {}, {}, 0, nil, true

-- the list: worn or working, in the bags, missing only when better
local function Show()
    local s = {}
    for _, g in ipairs(check.Groups()) do
        local t = {}
        for i, e in ipairs(g.items) do t[i] = e.id .. (e.state == "on" and "!" or e.state == "bag" and "x" .. e.count or e.state == "bank" and "" or "?") .. (e.bank > 0 and "b" .. e.bank or "") end
        s[#s + 1] = g.name .. ": " .. table.concat(t, " ")
    end
    return table.concat(s, "|")
end
counts, items = {}, {}
eq(Show(), "Gear: 19970? 6367? 6365? 12225? 6256? 19971? 7996? 19969? 19972? 273495?|Lure: 6533? 6532? 7307? 291005? 6530? 6811? 6529?"
    .. "|Food: 13930? 8957? 4594? 4593? 5476? 6316?", "nothing there: all there is, no pole of the Horde")
items = { { id = 6367, bonus = 20, total = 20, slot = 16, worn = true, kind = "pole", line = true }, { id = 6256, bonus = 0, total = 0, slot = 16, worn = false, kind = "pole" },
    { id = 7996, bonus = 5, total = 5, slot = 1, worn = true, kind = "gear" }, { id = 19979, bonus = 0, total = 0, worn = false, kind = "gear" } }
counts = { [6532] = 3, [6529] = 9, [8957] = 2, [13930] = 5 }
eq(Show(), "Gear: 19970? 6367! 6256x1 19971! 7996! 19969? 273495?|Lure: 6533? 6532x3 7307? 291005? 6530? 6811? 6529x9"
    .. "|Food: 13930x5 8957x2 4594? 4593? 5476? 6316?", "gear: what is there and what beats it; lures and food: all")
bank = { [6365] = 1, [19969] = 1, [19971] = 2, [6532] = 20, [6530] = 4, [4594] = 6 }
eq(Show(), "Gear: 19970? 6367! 6365b1 6256x1 19971!b2 7996! 19969b1 273495?|Lure: 6533? 6532x3b20 7307? 291005? 6530b4 6811? 6529x9"
    .. "|Food: 13930x5 8957x2 4594b6 4593? 5476? 6316?", "the bank: in the same line, also the weaker ones, and not missing")
bank = {}
UnitFactionGroup = function() return "Horde" end; assert(Show():find("19970? 19022? 6367!", 1, true), "the pole of the Horde")

counts[268880] = 2; assert(Show():find("268880x2", 1, true), "the Secret Bait only when it is there"); counts[268880] = nil

-- what the cast key would take there
local function Marked(place)
    local s = {}
    for _, g in ipairs(check.Groups(place)) do
        if g.auto and g.auto.off then s[#s + 1] = "off" end
        if g.auto and g.auto.none then s[#s + 1] = g.auto.none end
        for _, e in ipairs(g.items) do if e.auto then s[#s + 1] = e.id .. e.state end end
    end
    return table.concat(s, "|")
end
local there = { map = 2 }; gain = 12
eq(Marked(there), "none needed here|nothing usable in the bag", "no lure needed, no food"); eq(askedPlace, there, "asked for the chosen zone"); eq(askedExtra, 12, "with the gear from the bags on")
skip, autoLure, autoFood = false, 6529, 8957; bank = { [6529] = 3 }; eq(Marked(there), "6529bag|13930bag|8957bag", "the ones it takes, and what is as strong"); bank = {}
fm.db.autoGear = false; Marked(there); eq(askedExtra, 12, "also while the automatic gear is off"); fm.db.autoGear = nil
fm.db.autoSupplies = false; eq(Marked(), "off|6529bag|off|13930bag|8957bag", "switched off: still what it would take"); fm.db.autoSupplies = nil
gain = 0

-- the page: the chance, the hint, a block for each group; lures and food the best four, the rest on demand
fm.list = { GOLD = {}, GREY = {} }
local all, toggled = {}, nil
local function Plain(s) return (tostring(s):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function Page(place)
    local s = {}
    for _, line in ipairs(check.Lines(place, all, function(name) toggled = name end)) do
        local t = { line.check and "=" .. Plain(line.check) or line.advice and "!" or line.note or line.head and "#" .. Plain(line.head) or line.name }
        for _, cell in ipairs(line.cells or {}) do t[#t + 1] = cell.text end
        if not line.gap then s[#s + 1] = (table.concat(t, "/"):gsub("Item(%d)", "%1")) .. (line.on and "*" or "") .. (line.dim and "?" or "") end
    end
    return table.concat(s, "\n")
end
items = { { id = 6256, slot = 16, bonus = 0, total = 0, worn = true, kind = "pole" }, { id = 19970, slot = 16, bonus = 35, total = 40, line = true, kind = "pole" },
    { id = 19972, slot = 1, bonus = 5, total = 5, kind = "gear" }, { id = 1, bonus = 3, total = 3, worn = true, kind = "gear" } }
counts, bank, skip, autoLure, autoFood = { [6532] = 3, [6530] = 20, [19970] = 1, [19972] = 1 }, { [6533] = 7, [6530] = 8, [19969] = 1 }, false, 6532, nil
base = 330
eq(Page(), [[=50%
!
#Gear  +48
19970/+35/bag
6256 (in use)/+0/
19971/+5/bag
19969/+5/bank
19972/+5/bag
1 (in use)/+3/
Show all 7
#Lure  +75/bag/bank/price/min
6533/+100/-/7/
6532/+75/3/-/2s 05c*
7307/+75///?
291005/+60///0c?
Show all 7
#Food  +0/bag/bank/price/min
Auto: nothing usable in the bag
13930/+18///0.7c?
8957/+18///5s 60c?
4594/+12///?
4593/+8///?
Show all 6]], "the page")
autoLure, counts[6529] = 6529, 1; assert(Page():find("291005[^\n]*\n6529/%+25/1/%-/[^\n]*%*"), "what the plan takes is there, however weak: " .. Page()); counts[6529] = nil; autoLure = 6532
all.Gear = true; assert(Page():find("273495/+2/Not owned?\nShow less", 1, true), "all of the gear: also what is missing"); all.Gear = nil
for _, line in ipairs(check.Lines(nil, all, function(name) toggled = name end)) do if line.name == "Show all 6" then line.click() end end
eq(toggled, "Food", "the line asks for its group")
skip = true; fm.db.autoSupplies = false; assert(Page():find("Auto: off, none needed here", 1, true), "switched off, and why it takes none"); skip, fm.db.autoSupplies = false, nil
total = nil; eq(#check.Lines(nil, all), 2, "not learned: no lists"); total = 300

-- another zone, and a sub-zone that asks for more
fm.data.ZONE_BASE = { [2] = 205 }
eq(check.Look().need, 425, "where you stand"); eq(check.Look({ map = 2 }).state, "plain", "300 is enough in Azshara")
eq(check.Look({ map = 2, sub = "Bay of Storms" }).need, 425, "its sub-zone asks for more")
for _, set in ipairs({ fm.data.LURES, fm.data.FOODS }) do for id in pairs(set) do assert(#fm.data.ICON_COLORS[id] == 3, "a color for the arc of " .. id) end end
print("skill check tests ok")
