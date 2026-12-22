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
fm.skill = { Total = function() if total then return total, rank end end,
    NeedsOf = function(map, sub) local b = sub and fm.data.SUBZONE_BASE[map][sub] or fm.data.ZONE_BASE[map]; if b then return b, b + 95 end end,
    ZoneNeeds = function() if base then return base, base + 95 end end }
local function has(id) return (counts[id] or 0) > 0 end
local foodOn, foodPoints = false, nil
local function usable(id, anywhere) return anywhere or has(id) end
local luremaster = false
fm.supply = { Luremaster = function() return luremaster end, UsableLure = usable, UsableFood = usable, FoodOn = function() return foodOn end, FoodTimer = function() return 900, foodPoints end }
local skip, autoLure, autoFood, askedPlace, askedExtra = true, nil, nil, nil, nil
fm.supply.SkipLure = function(place, extra) askedPlace, askedExtra = place, extra; return skip end
fm.supply.Lure = function() return autoLure end; fm.supply.Food = function() return autoFood end
local gain, pole, items = 0, { id = 6256 }, {}
fm.rod = { Plan = function() return gain, pole end, FishingItems = function() return items end }
UnitFactionGroup = function() return "Alliance" end
assert(loadfile(dir .. "/SkillCheck.lua"))("PylosFishing", fm)
local check = fm.check

-- the states: rank 300, the pole in the hand
local function State() local i = check.Look(); return i.state .. " " .. tostring(i.percent) end
local function Hint() local _, _, hint = check.Words(check.Look()); return hint and hint:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
items = { { id = 6256, slot = fm.MAIN_HAND, total = 0, bonus = 0, worn = true, kind = "pole" } }
total = nil; eq(State(), "unlearned nil", "no fishing"); total = 300
base = nil; eq(State(), "unknown nil", "water not in the table"); base = 205
eq(State(), "plain 100", "300 of 300: enough without anything"); eq(Hint(), "No lure and no food needed.", "so it says")
skip, autoLure, autoFood = false, 6532, 8957; local _, words = check.Words(check.Look()); eq(words:find("Skill 300, needed 300", 1, true) ~= nil, true, "the skill without the lure and food it would still take"); skip, autoLure, autoFood = true, nil, nil
luremaster = true; eq(Hint(), "No lure and no food needed. Use the cheapest lure anyway for Luremaster.", "with the talent a lure is still worth it"); luremaster = false
fm.supply.lureID, fm.supply.lureSeconds, total = 6532, 500, 375
eq(State(), "plain 100", "a lure is on that is not needed")
base = 280; eq(State(), "full 100", "375 of 375: only with the lure"); eq(Hint(), nil, "nothing to add")
total = 393; foodOn, foodPoints = true, 18; local info = check.Look()
eq(info.rank .. "+" .. info.gear .. "+" .. info.lure .. "+" .. info.food .. "=" .. info.skill, "300+0+75+18=393", "the parts")
total = 375; fm.supply.lureID, foodOn, foodPoints = nil, false, nil; base = 205; eq(State(), "full 100", "an unknown lure is on: no promise without it")
fm.supply.lureSeconds = nil

-- what the cast key would take, and the hint
total, base, skip = 300, 330, false; eq(State(), "part 0", "125 missing"); bank = { [6532] = 1 }; eq(Hint(), "With Item6532 (+75, bank): 50%", "25 below the 5 % at the base: that counts too"); bank = {}; eq(Hint(), "Your items give no more than that. 125 missing.", "nothing there")
counts = { [6532] = 3, [6529] = 9, [8957] = 2 }; autoLure = 6532; gain = 35
info = check.Look(); eq(info.gear .. " " .. info.lure .. " " .. info.food, "35 75 0", "gear and lure"); eq(info.percent, 85, "80 over the base"); eq(info.missing, 15, "of 425")
eq(Hint(), "With Item8957 (+18, bags): 100%", "the meal is not in the choice, but there")
fm.db.autoLure, fm.db.autoGear, fm.db.keyPrepares = false, false, false; info = check.Look(); eq(info.gear .. " " .. info.lure, "35 75", "switched off: counted all the same")
fm.db.autoLure, fm.db.autoGear, fm.db.keyPrepares = nil, nil, nil
fm.supply.lureID, fm.supply.lureSeconds, total = 6529, 500, 325; 
eq(check.Look().lure, 25, "here the key does not replace it"); eq(check.Look({ map = 2 }).lure, 75, "elsewhere it is over by then")
fm.supply.lureID, fm.supply.lureSeconds, total = nil, nil, 300
-- the bank, and which thing it names
counts[8957] = nil; bank = { [8957] = 2 }; eq(Hint(), "With Item8957 (+18, bank): 100%", "from the bank")
bank = { [6533] = 7, [8957] = 2 }; eq(check.Look().tip.id, 8957, "both are enough: the smaller")
base = 380; eq(check.Look().tip.id, 6533, "neither is enough: the bigger"); base = 330
bank = { [19971] = 1 }; eq(Hint(), "With Item19971 (+5, bank): 90%", "the line"); rank = 149; eq(check.Look().tip, nil, "not below 150"); rank = 300
bank = { [6365] = 1 }; eq(check.Look().tip.gain, 5, "a better pole"); items[1].total = 20; eq(check.Look().tip, nil, "not better than this one")
items[1].total = 0; bank = {}; counts[19972] = 1; items[2] = { id = 19972, slot = 1, total = 5, bonus = 5, kind = "gear" }; eq(check.Look().tip, nil, "gear in the bags is planned with")
items = { { id = 19972, slot = 1, total = 5, bonus = 5, kind = "gear" } }; bank = { [6533] = 7 }; eq(check.Look().tip, nil, "no pole: no lure")
counts, bank, items, gain, autoLure, skip = {}, {}, {}, 0, nil, true

-- the list: worn or working, in the bags, missing only when better
local function Show()
    local s = {}
    for _, g in ipairs(check.Groups()) do
        local t = {}
        for i, e in ipairs(g.items) do t[i] = e.id .. (e.state == "on" and "!" or e.state == "bag" and "x" .. e.count or e.state == "bank" and "" or "?") .. (e.bank > 0 and "b" .. e.bank or "") end
        s[#s + 1] = g.name .. "+" .. tostring(g.active) .. ": " .. table.concat(t, " ")
    end
    return table.concat(s, "|")
end
counts, items = {}, {}
eq(Show(), "Pole and line+0: 19970? 6367? 6365? 12225? 6256? 19971?|Gear+0: 7996? 19969? 19972? 273495?|Lure+0: 6533? 6532? 7307? 291005? 6530? 6811? 6529?"
    .. "|Food+0: 8957? 13930? 4594? 4593? 5476? 6316?", "nothing there: all there is, no pole of the Horde")
items = { { id = 6367, bonus = 20, total = 20, slot = 16, worn = true, kind = "pole", line = true }, { id = 6256, bonus = 0, total = 0, slot = 16, worn = false, kind = "pole" },
    { id = 7996, bonus = 5, total = 5, slot = 1, worn = true, kind = "gear" }, { id = 19979, bonus = 0, total = 0, worn = false, kind = "gear" } }
counts = { [6532] = 3, [6529] = 9, [8957] = 2, [13930] = 5 }
fm.supply.lureID, fm.supply.lureSeconds = 6532, 500
eq(Show(), "Pole and line+25: 19970? 6367! 6256x1 19971!|Gear+5: 7996! 19969? 273495?|Lure+75: 6533? 6532! 7307? 291005? 6530? 6811? 6529x9"
    .. "|Food+0: 8957x2 13930x5 4594? 4593? 5476? 6316?", "gear: what is there and what beats it; lures and food: all")
bank = { [6365] = 1, [19969] = 1, [19971] = 2, [6532] = 20, [6530] = 4, [4594] = 6 }
eq(Show(), "Pole and line+25: 19970? 6367! 6365b1 6256x1 19971!b2|Gear+5: 7996! 19969b1 273495?|Lure+75: 6533? 6532!b20 7307? 291005? 6530b4 6811? 6529x9"
    .. "|Food+0: 8957x2 13930x5 4594b6 4593? 5476? 6316?", "the bank: in the same line, also the weaker ones, and not missing")
bank = {}
fm.supply.lureID = nil; assert(Show():find("Lure+nil: 6533? 6532x3", 1, true), "an unknown lure is on: " .. Show()); fm.supply.lureSeconds = nil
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
eq(Marked(there), "none needed here|nothing usable in the bags", "no lure needed, no food"); eq(askedPlace, there, "asked for the chosen zone"); eq(askedExtra, 12, "with the gear from the bags on")
skip, autoLure, autoFood = false, 6529, 8957; bank = { [6529] = 3 }; eq(Marked(there), "6529bag|8957bag|13930bag", "the ones it takes, and what is as strong"); bank = {}
fm.db.autoGear = false; Marked(there); eq(askedExtra, 12, "also while the automatic gear is off"); fm.db.autoGear = nil
fm.db.autoLure = false; eq(Marked(), "off|6529bag|8957bag|13930bag", "lures off: still what it would take"); fm.db.autoLure = nil
fm.db.autoFood = false; eq(Marked(), "6529bag|off|8957bag|13930bag", "food off"); fm.db.autoFood = nil
fm.db.keyPrepares = false; eq(Marked(), "off|6529bag|off|8957bag|13930bag", "all off")
fm.db.keyPrepares = nil
gain = 0

-- the page: rows, more than fit scroll
fm.db.checkFolded, fm.db.checkMissing = {}, {}
local content = Frame(); content.GetWidth = function() return 300 end
local tall = 340; content.GetHeight = function() return tall end
check.Build(content); check.Draw()
local rows = {}
-- what is on the page: a head "[name: value]", "cols", an item "id/bags/bank" with ! in use, * marked, the missing "{+75* +60}"
local function Page()
    rows = {}
    local s = {}
    for _, f in ipairs(ALL_FRAMES) do if rawget(f, "cells") then rows[#rows + 1] = f end end
    for _, row in ipairs(rows) do
        if row.shown then
            local t
            if row.kind == "head" then t = "[" .. row.head.text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. ": " .. row.value.text .. "]"
            elseif row.kind == "miss" then
                t = {}
                for _, cell in ipairs(row.cells) do if cell.shown then t[#t + 1] = cell.text.text .. (cell.gold.shown and "*" or "") end end
                t = "{" .. table.concat(t, " ") .. row.value.text .. "}"
            elseif row.kind == "item" then t = row.name.text:gsub("Item", "") .. "/" .. row.bags.text .. "/" .. row.bank.text .. (row.mark.shown and "*" or "")
            elseif row.kind == "cols" then t = "cols" end
            s[#s + 1] = t
        end
    end
    return table.concat(s, " ")
end
local function Only(name) fm.db.checkFolded = {}; for _, k in ipairs({ "Pole and line", "Gear", "Lure", "Food" }) do if k ~= name then fm.db.checkFolded[k] = true end end; check.Draw() end
local function Group(name) Only(name); local p = Page(); local i = p:find("[" .. name, 1, true); local j = p:find(" [", i, true); return p:sub(i, j and j - 1) end
do
    local keep = { items, counts, skip, autoLure, content.GetWidth }
    content.GetWidth = function() return 420 end; tall = 900
    items = { { id = 6256, slot = 16, bonus = 0, total = 0, worn = true, kind = "pole" }, { id = 19970, slot = 16, bonus = 35, total = 40, line = true, kind = "pole" },
        { id = 19972, slot = 1, bonus = 5, total = 5, kind = "gear" }, { id = 1, bonus = 3, total = 3, worn = true, kind = "gear" } }
    counts, bank, skip, autoLure = { [6532] = 3, [6530] = 20, [19970] = 1, [19972] = 1 }, { [6533] = 7, [6530] = 8, [19969] = 1 }, false, 6532
    eq(Group("Pole and line"), "[Pole and line: 0 of 40] cols 19970/1/- 6256 (in use)/-/- 19971/1/-", "the best pole with its line, as in the sum")
    eq(Group("Gear"), "[Gear: 3 of 8] cols 19969/-/1 19972/1/- 1 (in use)/-/- {+2}", "the bank is listed, but not counted")
    eq(Group("Lure"), "[Lure: 0 of 75] cols 6533/-/7 6532/3/-* 6530/20/8 {+75* +60 +50 +25}", "those there are in rows, the missing in one line, as strong as the choice: gold")
    eq(Page():match("^%[(.-)%]"), "Pole and line  Item19970: 0 of 40", "folded: the best by name"); eq(Page():match("%[(Gear.-)%]"), "Gear  Item19972: 3 of 8", "the gear too")
    Only("Pole and line"); eq(Page():match("%[(Lure.-)%]"), "Lure  Item6532: 0 of 75", "the lure it takes")
    -- a click on the line of the missing lists them, another one closes it
    Only("Lure"); Page(); local miss; for _, row in ipairs(rows) do if row.shown and row.kind == "miss" then miss = row end end
    miss.scripts.OnClick(); eq(Group("Lure"), "[Lure: 0 of 75] cols 6533/-/7 6532/3/-* 6530/20/8 {} 7307//* 291005// 6811// 6529//", "with names"); eq(fm.db.checkMissing.Lure, true, "kept")
    miss.scripts.OnClick(); eq(fm.db.checkMissing.Lure, nil, "closed")
    counts = {}; bank = {}; autoLure = nil; eq(Group("Lure"), "[Lure  Auto: nothing usable in the bags: 0] {+100 +75 +75 +60 +50 +50...}", "more than fit")
    items = {}; Only("Food"); eq(Page():match("^%[(.-)%]"), "Pole and line  none in the bags: 0", "nothing there")
    fm.supply.lureID, fm.supply.lureSeconds = nil, 500; eq(Group("Lure"):match(": (%?)%]"), "?", "an unknown lure is on"); fm.supply.lureSeconds = nil
    items, counts, skip, autoLure, content.GetWidth = unpack(keep, 1, 5)
end

-- a click on a head folds its group; what does not fit scrolls
fm.db.checkFolded, tall = {}, 900; check.Draw(); Page(); local all = Page()
rows[1].scripts.OnClick(); eq(fm.db.checkFolded["Pole and line"], true, "kept"); eq(rows[1].kind .. rows[2].kind .. rows[3].kind, "headgaphead", "the next group follows")
rows[1].scripts.OnClick(); eq(fm.db.checkFolded["Pole and line"], nil, "open again"); eq(Page(), all, "its items are back")
tall = 200; check.Draw(); local first = Page(); assert(#first < #all and all:sub(1, #first) == first, "a lower page: fewer lines, the first stay")
local wheel; for _, f in ipairs(ALL_FRAMES) do wheel = f.scripts.OnMouseWheel and f or wheel end
wheel.scripts.OnMouseWheel(wheel, -1); assert(Page() ~= first, "scrolled")
for _ = 1, 20 do wheel.scripts.OnMouseWheel(wheel, -1) end; eq(all:sub(-#Page()), Page(), "to the end, not over it")
for _ = 1, 20 do wheel.scripts.OnMouseWheel(wheel, 1) end; eq(Page(), first, "back to the top")
total = nil; check.Draw(); eq(Page(), "", "not learned: no lines"); total, tall = 300, 340

-- the sum: boxes in lines (50 px a text, 280 px wide), gone when nothing is needed
local chips = {}
local function Chips()
    chips = {}
    for _, f in ipairs(ALL_FRAMES) do if rawget(f, "sign") and f.shown then chips[#chips + 1] = f.sign.text .. f.text.text end end
    return table.concat(chips, " ")
end
local keepItems = items
base, total, skip, autoLure, autoFood = 330, 312, false, 6532, 8957; counts[6532], counts[8957] = 1, 1; check.Draw()
eq(Chips(), "300 Skill +12 Gear +75 Lure +18 Food =405", "all parts")
local at = {}; for _, f in ipairs(ALL_FRAMES) do if rawget(f, "sign") then f.SetPoint = function(_, _, x, y) at[f.text.text] = x .. "," .. y end end end
check.Draw(); eq(at["300 Skill"] .. " " .. at["75 Lure"] .. " " .. at["18 Food"], "10,-54 175,-54 23,-78", "what does not fit goes into the next line")
base = 205; check.Draw(); eq(Chips(), "", "enough without: no sum")
base, total, skip, autoLure, autoFood = 330, 300, false, nil, nil; items = keepItems

-- the heading: switched off, and why it takes none
skip = true; fm.db.autoLure = false; tall = 900
eq(Group("Lure"):match("%[Lure.-%]"), "[Lure  Auto: off, none needed here: 0]", "both in the heading"); skip, tall, fm.db.autoLure, fm.db.checkFolded = false, 340, nil, {}; check.Draw()

-- another zone: the list with its search, a pick, back to where you stand
fm.supply.lureSeconds = nil
fm.data.ZONE_BASE = { [1] = -20, [2] = 205, [3] = -70, [4] = -70, [5] = 55 }
fm.data.SUBZONE_BASE = { [2] = { ["Bay of Storms"] = 330 } }
local names = { "Westfall", "Azshara", "Zephras Isle", "Zephras Isle" } -- 5: a map the game does not know
C_Map = { GetMapInfo = function(id) return names[id] and { name = names[id] } end }
local function Names(q) local s = {} for i, p in ipairs(check.Places(q)) do s[i] = p.name end return table.concat(s, "|") end
eq(Names(), "Azshara|Azshara: Bay of Storms|Westfall|Zephras Isle", "all by name, each once")
eq(Names(" STORM "), "Azshara: Bay of Storms", "any part, upper or lower case"); eq(Names("xyz"), "", "nothing found")
eq(Names("a.s"), "", "no patterns"); names[1] = "\195\150stliche Pestl\195\164nder"; eq(Names("\195\182st"), names[1], "umlauts")
names[1] = "Westfall"
total, base = 300, 330
eq(check.Look().need, 425, "where you stand"); eq(check.Look({ map = 2 }).state, "plain", "300 is enough in Azshara")
eq(check.Look({ map = 2, sub = "Bay of Storms" }).need, 425, "its sub-zone asks for more")

local field
for _, f in ipairs(ALL_FRAMES) do if rawget(f, "SetMenuOpen") then field = f end end
field.GetEffectiveScale = function() return 1 end; fm.Root = function() return field end
field.GetWidth = function() return 270 end; field.GetBottom = function() return 500 end
local shownText; field.OverrideText = function(_, t) shownText = t end
check.Draw(); eq(shownText, "Here: Deadwind Pass", "the dropdown names the place")
local plain = CreateFrame -- the list needs real texts and sizes
CreateFrame = function(...) local f = plain(...); f.GetText = function(self) return self.text end; f.GetHeight = function() return 250 end; return f end
field:SetMenuOpen(true)
local list = _G.frame_PylosFishingPlaceList
eq(list.shown, true, "open"); eq(#list.places, 5, "where I am and four places"); eq(list.places[1], false, "where I am first")
list.search:SetText("west"); list.search.scripts.OnTextChanged(list.search)
eq(list.rows[1].text.text, "Westfall", "found"); eq(list.rows[2].shown, false, "nothing else")
list.search.scripts.OnEnterPressed(list.search)
eq(list.shown, false, "picked: closed"); eq(check.place.map, 1, "Enter takes the first"); eq(shownText, "Westfall", "drawn at once: its name on the dropdown")
field:SetMenuOpen(true); eq(#list.places, 5, "the search starts empty")
list.rows[1].scripts.OnClick(list.rows[1]); eq(check.place, nil, "back to where you stand")
field:SetMenuOpen(true); field:SetMenuOpen(true); eq(list.shown, false, "a second click closes")
print("skill check tests ok")
