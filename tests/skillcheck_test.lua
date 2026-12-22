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
local more
fm.supply = { UsableLure = usable, UsableFood = usable, FoodOn = function() return foodOn end, FoodTimer = function() return 900, foodPoints end }
local skip, autoLure, autoFood, askedPlace, askedExtra = true, nil, nil, nil, nil
fm.supply.SkipLure = function(place, extra) askedPlace, askedExtra = place, extra; return skip end
fm.supply.Lure = function() return autoLure end; fm.supply.Food = function() return autoFood end
local gain, pole, items = 0, { id = 6256 }, {}
fm.rod = { Plan = function(m) more = m; return gain, pole end, FishingItems = function() return items end }
UnitFactionGroup = function() return "Alliance" end
assert(loadfile(dir .. "/SkillCheck.lua"))("PylosFishing", fm)
local check = fm.check

-- the states
total = nil; eq(check.Look().state, "unlearned", "no fishing"); total = 300
base = nil; eq(check.Look().state, "unknown", "water not in the table"); base = 205
eq(check.Look().state, "free", "300 of 300: enough without anything")
fm.supply.lureID, fm.supply.lureSeconds, total = 6532, 500, 375
eq(check.Look().state, "free", "a lure is on that is not needed")
base = 280; eq(check.Look().state, "held", "375 of 375: only with the lure")
total, base = 393, 280; foodOn, foodPoints = true, 18; eq(check.Look().state, "held", "lure and food")
total, base = 393, 205; eq(check.Look().state, "free", "neither is needed")
fm.supply.lureID = nil; eq(check.Look().state, "held", "an unknown lure is on: no promise")
fm.supply.lureSeconds, foodOn, foodPoints = nil, false, nil

-- with the best of the bags
total, base = 300, 330
local info = check.Look(); eq(info.state, "short", "125 missing"); eq(info.bags, 300, "nothing carried"); eq(info.loss, 100, "nothing is caught")
gain, counts = 35, { [6532] = 3, [6529] = 9, [13930] = 5 }
info = check.Look(); eq(info.bags, 428, "35 gear, 75 lure, 18 food: the strongest of each"); eq(info.state, "bags", "enough with that")
counts[13930] = nil; info = check.Look(); eq(info.bags, 410, "without the meal"); eq(info.loss, 15, "80 over the base: 85 % are caught")
counts[19971] = 1; eq(check.Look().bags, 415, "the line goes on the pole"); rank = 149; eq(check.Look().bags, 410, "not below 150"); rank = 300
pole.line = true; eq(check.Look().bags, 410, "it is on it already"); pole.line = nil
pole = nil; eq(check.Look().bags, 335, "no pole: no lure, no line"); pole = { id = 6256 }
fm.supply.lureID, fm.supply.lureSeconds, total = 6529, 500, 325
eq(check.Look().bags, 415, "the lure that is on counts once"); fm.supply.lureID = nil; eq(check.Look().bags, 365, "an unknown one: nothing added")
fm.supply.lureSeconds, total, gain = nil, 300, 0
-- with the bank
counts, bank = { [6532] = 3, [273495] = 1 }, { [6533] = 7, [8957] = 2, [19971] = 1, [6365] = 1 }
info = check.Look(); eq(info.bags, 375, "lure 75 from the bags"); eq(info.all, 423, "bank: lure 100, food 18, line 5")
eq(info.state, "short", "2 missing"); eq(info.loss, 2, "2 % get away"); eq(#more, 2, "the pole of the bank and the enchant of the bags may be worn"); eq(more[1].slot .. "+" .. more[1].total, "16+5", "the pole")
base = 320; info = check.Look(); eq(info.state, "bank", "enough only with the bank"); eq(check.Words(info):find("bank") ~= nil, true, "said so"); eq(info.need, 415, "of 415")
base = 280; eq(check.Look().state, "bags", "the bags are enough"); base = 330
rank = 100; eq(check.Look().all, 418, "line not below 150"); rank = 300
counts, bank = {}, {}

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
items = { { id = 6367, bonus = 20, slot = 16, worn = true, kind = "pole", line = true }, { id = 6256, bonus = 0, slot = 16, worn = false, kind = "pole" },
    { id = 7996, bonus = 5, slot = 1, worn = true, kind = "gear" }, { id = 19979, bonus = 0, worn = false, kind = "gear" } }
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
skip, autoLure, autoFood = false, 6529, 8957; bank = { [6529] = 3 }; eq(Marked(there), "6529bag|8957bag", "the ones in the bags are marked, not those in the bank"); bank = {}
fm.db.autoGear = false; Marked(there); eq(askedExtra, 0, "without the automatic gear"); fm.db.autoGear = nil
fm.db.autoLure = false; eq(Marked(), "off|6529bag|8957bag", "lures off: still what it would take"); fm.db.autoLure = nil
fm.db.autoFood = false; eq(Marked(), "6529bag|off|8957bag", "food off"); fm.db.autoFood = nil
fm.db.keyPrepares = false; eq(Marked(), "off|6529bag|off|8957bag", "all off")
fm.db.keyPrepares = nil
gain = 0

-- the page: rows, more than fit scroll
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

-- the bar: from 0 to what the zone asks for (272 px wide here), a stroke at both numbers
local bar; for _, f in ipairs(ALL_FRAMES) do if rawget(f, "nowStroke") then bar = f end end
local at = {}
for _, k in ipairs({ "nowStroke", "allStroke" }) do bar[k].SetPoint = function(_, _, x) at[k] = x end end
local function near(a, b, m) assert(math.abs(a - b) < 0.1, m .. ": got " .. a) end
local keepGain, keepCounts, keepLure = gain, counts, fm.supply.lureSeconds
base, total, gain, counts, fm.supply.lureSeconds = 305, 200, 100, {}, nil; check.Draw() -- 400 needed
near(at.nowStroke, 272 * 0.5 - 1.5, "now 200 of 400"); near(at.allStroke, 272 * 0.75 - 1.5, "300 of 400"); eq(bar.allStroke.shown, true, "two strokes")
total = 500; check.Draw(); near(at.allStroke, 269, "over the end: at the end"); near(at.nowStroke, 265, "side by side")
gain = 0; check.Draw(); eq(bar.allStroke.shown, false, "nothing to add: one stroke"); near(at.nowStroke, 269, "at the end")
total, gain, counts, fm.supply.lureSeconds = 300, keepGain, keepCounts, keepLure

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
eq(check.Look().need, 425, "where you stand"); eq(check.Look({ map = 2 }).state, "free", "300 is enough in Azshara")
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
