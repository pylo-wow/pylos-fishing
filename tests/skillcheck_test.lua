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
local without = check.Look().bags
bank = { [6365] = 1, [19969] = 1, [19971] = 2, [6532] = 20, [6530] = 4, [4594] = 6 }
eq(Show(), "Pole and line+25: 19970? 6367! 6365b1 6256x1 19971!b2|Gear+5: 7996! 19969b1 273495?|Lure+75: 6533? 6532!b20 7307? 291005? 6530b4 6811? 6529x9"
    .. "|Food+0: 8957x2 13930x5 4594b6 4593? 5476? 6316?", "the bank: in the same line, also the weaker ones, and not missing")
eq(check.Look().bags, without, "the number with the bags leaves the bank out")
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
fm.db.checkFolded = {}
local content = Frame(); content.GetWidth = function() return 300 end
local tall = 340; content.GetHeight = function() return tall end
check.Build(content); check.Draw()
local rows = {}
for _, f in ipairs(ALL_FRAMES) do if rawget(f, "bonus") and rawget(f, "head") then rows[#rows + 1] = f end end
assert(#rows > 5 and #rows <= 16, "as many rows as fit: " .. #rows); eq(rows[1].head.text, "Pole and line", "a group first"); eq(rows[2].name.text, "Item19970", "its strongest"); eq(rows[2].state.text, "", "missing: no text")
eq(rows[4].state.text, "in use", "worn");
do -- the texts: bags and bank in one line
    local texts = {}
    counts[6532] = 3; bank = { [6532] = 20, [6530] = 7, [6365] = 1 }; tall = 900; check.Draw()
    for _, f in ipairs(ALL_FRAMES) do if rawget(f, "bonus") and rawget(f, "head") and f.shown and f.name.text then texts[f.name.text] = f.state.text end end
    eq(texts.Item6532, "bags x3, bank x20", "both"); eq(texts.Item6530, "bank x7", "bank only"); eq(texts.Item6365, "bank", "one: no number"); eq(texts.Item6533, "", "none: empty")
    bank = {}; tall = 340; check.Draw()
end
 eq(rows[4].bonus.text, "+20", "its skill")
local wheel; for _, f in ipairs(ALL_FRAMES) do wheel = f.scripts.OnMouseWheel and f or wheel end
wheel.scripts.OnMouseWheel(wheel, -1); eq(rows[1].state.text, "in use", "scrolled by three")
wheel.scripts.OnMouseWheel(wheel, 9); eq(rows[1].head.text, "Pole and line", "back to the top, not over it")
tall = 200; check.Draw(); eq(rows[#rows].shown, false, "a lower page: fewer rows"); eq(rows[1].shown, true, "the first stay"); tall = 340
total = nil; check.Draw(); eq(rows[1].shown, false, "no rows"); total = 300

-- pole and gear: what is worn, and in brackets the best of bags and bank
do
    local keep, keepCounts = items, counts
    items = { { id = 6256, slot = 16, bonus = 0, total = 0, worn = true, kind = "pole" }, { id = 19972, slot = 1, bonus = 5, total = 5, kind = "gear" }, { id = 1, bonus = 3, total = 3, worn = true, kind = "gear" } }
    counts, bank = { [19972] = 1 }, { [6367] = 1, [19969] = 1 }
    fm.db.checkFolded = { ["Pole and line"] = true }; check.Draw()
    eq(rows[1].bonus.text, "+0 (20)", "the pole in the bank"); eq(rows[2].bonus.text, "+3 (13)", "hat of the bags, boots of the bank, the ring that is worn")
    bank[19971] = 1; check.Draw(); eq(rows[1].bonus.text, "+0 (25)", "with the line")
    items, counts, bank, fm.db.checkFolded = {}, {}, {}, { ["Pole and line"] = true }; check.Draw(); eq(rows[1].bonus.text, "+0 (0)", "nothing there")
    items, counts, fm.db.checkFolded = keep, keepCounts, {}; check.Draw()
end

-- two of the same bonus: both rows marked, one "Auto" between them
do
    local keep = { counts, skip, autoLure }
    counts, skip, autoLure = { [6532] = 3 }, false, 6532; fm.db.checkFolded = { ["Pole and line"] = true, Gear = true, Food = true }; tall = 900; check.Draw()
    local at, tags = {}, {}
    for i, row in ipairs(rows) do if row.shown and row.mark.shown then at[#at + 1] = i .. row.name.text end end
    eq(table.concat(at, "|"), "5Item6532|6Item7307", "both rows")
    for _, f in ipairs(ALL_FRAMES) do if rawget(f, "text") == "Auto" and f.shown then tags[#tags + 1] = f end end
    eq(#tags, 1, "written once")
    local y; tags[1].SetPoint = function(_, _, _, _, _, v) y = v end; check.Draw(); eq(y, -5 * 18, "on the line between row 5 and 6")
    counts, skip, autoLure = keep[1], keep[2], keep[3]; fm.db.checkFolded, tall = {}, 340; check.Draw()
end

-- a click on a head folds its group
rows[1].scripts.OnClick(); eq(fm.db.checkFolded["Pole and line"], true, "kept"); eq(rows[1].head.text, "Pole and line", "the head stays"); eq(rows[2].head.text, "Gear", "the next group follows")
rows[2].scripts.OnClick(); eq(rows[3].head.text:find("^Lure") ~= nil, true, "each by itself")
rows[1].scripts.OnClick(); eq(fm.db.checkFolded["Pole and line"], nil, "open again"); eq(rows[2].name.text, "Item19970", "its items are back"); fm.db.checkFolded = {}; check.Draw()

-- the sum: boxes in lines (50 px a text, 272 px wide), gone when nothing is needed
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
check.Draw(); eq(at["300 Skill"] .. " " .. at["75 Lure"] .. " " .. at["18 Food"], "14,-54 177,-54 27,-76", "what does not fit goes into the next line")
base = 205; check.Draw(); eq(Chips(), "", "enough without: no sum")
base, total, skip, autoLure, autoFood = 330, 300, false, nil, nil; items = keepItems

-- the heading: switched off, and why it takes none
skip = true; fm.db.autoLure = false; tall = 900; check.Draw(); local head; for _, f in ipairs(ALL_FRAMES) do local t = rawget(f, "head") and rawget(f, "bonus") and f.shown and f.head.shown and f.head.text; if t and t:find("^Lure") then head = t end end
eq(head, "Lure  |cff999999Auto: off, none needed here|r", "both in the heading"); skip, tall, fm.db.autoLure = false, 340, nil; check.Draw()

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
