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
fm.supply.Plan = function(how) -- what is on, else what the test wants; the real one: tests/plan_test.lua
    askedPlace, askedExtra = how.place, how.extra; assert(how.all, "also what is switched off")
    local lure, food = not skip and not how.noPole and autoLure or nil, autoFood
    if not how.place and fm.supply.lureSeconds then lure = fm.supply.lureID or false end
    if not how.place and foodOn then food = fm.supply.foodID end
    return { lure = lure or nil, lureBonus = fm.data.LURES[lure] or 0, food = food, foodBonus = foodOn and not how.place and foodPoints or food and fm.data.FOODS[food][1] or 0,
        noLure = lure == nil and (skip and "none needed here" or "nothing usable in the bag") or nil, noFood = not food and "nothing usable in the bag" or nil }
end
local gain, pole, items = 0, { id = 6256 }, {}
fm.rod = { Plan = function() return gain, pole end, FishingItems = function() return items end }
UnitFactionGroup = function() return "Alliance" end
local MINUTE = { [6532] = 205, [6530] = 2.5, [13930] = 0.67, [8957] = 560, [291005] = 0 }
fm.supply.Rank = function(id) return id == 8957 and 1e7 or id end
fm.supply.PerMinute = function(id) return MINUTE[id] or 0, MINUTE[id] and 0 or 1 end
fm.ShortMoney = function(c) return c >= 100 and math.floor(c / 100) .. "|cffc7c7cfs|r " .. c % 100 .. "|cffeda55fc|r" or c .. "|cffeda55fc|r" end
assert(loadfile(dir .. "/SkillCheck.lua"))("PylosFishing", fm)
local check = fm.check

-- the states: rank 300, the pole in the hand
local function State() local i = check.Look(); return i.state .. " " .. tostring(i.percent) end
local function Hint() local _, _, hint = check.Words(check.Look()); return hint and hint:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
items = { { id = 6256, slot = fm.MAIN_HAND, total = 0, bonus = 0, worn = true, kind = "pole" } }
total = nil; eq(State(), "unlearned nil", "no fishing"); total = 300
base = nil; eq(State(), "unknown nil", "water not in the table"); base = 205
eq(State(), "plain 100", "300 of 300: enough without anything"); eq(Hint(), "No lure and no food needed.", "nothing to add")
skip, autoLure, autoFood = false, 6532, 8957; local _, words = check.Words(check.Look()); eq(words:find("Skill 300, needed 300", 1, true) ~= nil, true, "the skill without the lure and food it would still take"); skip, autoLure, autoFood = true, nil, nil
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
info = check.Look(); eq(info.gear .. " " .. info.lure .. " " .. info.food, "35 75 0", "gear and lure"); eq(info.percent, 85, "80 over the base"); assert(select(2, check.Words(info)):find("Skill 300 + 110 = 410, needed 425", 1, true), "the sum in the text"); eq(info.missing, 15, "of 425")
eq(Hint(), "With Item8957 (+18, bag): 100%", "the meal is not in the choice, but there")
fm.db.autoLure, fm.db.autoGear, fm.db.keyPrepares = false, false, false; info = check.Look(); eq(info.gear .. " " .. info.lure, "35 75", "switched off: counted all the same")
fm.db.autoLure, fm.db.autoGear, fm.db.keyPrepares = nil, nil, nil
fm.supply.lureID, fm.supply.lureSeconds, total = 6529, 500, 325; 
eq(check.Look().lure, 25, "here what is on counts"); eq(check.Look({ map = 2 }).lure, 75, "elsewhere it is over by then")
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
eq(Show(), "Gear+0: 19970? 6367? 6365? 12225? 6256? 19971? 7996? 19969? 19972? 273495?|Lure+0: 6533? 6532? 7307? 291005? 6530? 6811? 6529?"
    .. "|Food+0: 13930? 8957? 4594? 4593? 5476? 6316?", "nothing there: all there is, no pole of the Horde")
items = { { id = 6367, bonus = 20, total = 20, slot = 16, worn = true, kind = "pole", line = true }, { id = 6256, bonus = 0, total = 0, slot = 16, worn = false, kind = "pole" },
    { id = 7996, bonus = 5, total = 5, slot = 1, worn = true, kind = "gear" }, { id = 19979, bonus = 0, total = 0, worn = false, kind = "gear" } }
counts = { [6532] = 3, [6529] = 9, [8957] = 2, [13930] = 5 }
fm.supply.lureID, fm.supply.lureSeconds = 6532, 500
eq(Show(), "Gear+30: 19970? 6367! 6256x1 19971! 7996! 19969? 273495?|Lure+75: 6533? 6532! 7307? 291005? 6530? 6811? 6529x9"
    .. "|Food+0: 13930x5 8957x2 4594? 4593? 5476? 6316?", "gear: what is there and what beats it; lures and food: all")
bank = { [6365] = 1, [19969] = 1, [19971] = 2, [6532] = 20, [6530] = 4, [4594] = 6 }
eq(Show(), "Gear+30: 19970? 6367! 6365b1 6256x1 19971!b2 7996! 19969b1 273495?|Lure+75: 6533? 6532!b20 7307? 291005? 6530b4 6811? 6529x9"
    .. "|Food+0: 13930x5 8957x2 4594b6 4593? 5476? 6316?", "the bank: in the same line, also the weaker ones, and not missing")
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
eq(Marked(there), "none needed here|nothing usable in the bag", "no lure needed, no food"); eq(askedPlace, there, "asked for the chosen zone"); eq(askedExtra, 12, "with the gear from the bags on")
skip, autoLure, autoFood = false, 6529, 8957; bank = { [6529] = 3 }; eq(Marked(there), "6529bag|13930bag|8957bag", "the ones it takes, and what is as strong"); bank = {}
fm.db.autoGear = false; Marked(there); eq(askedExtra, 12, "also while the automatic gear is off"); fm.db.autoGear = nil
fm.db.autoLure = false; eq(Marked(), "off|6529bag|13930bag|8957bag", "lures off: still what it would take"); fm.db.autoLure = nil
fm.db.autoFood = false; eq(Marked(), "6529bag|off|13930bag|8957bag", "food off"); fm.db.autoFood = nil
fm.db.keyPrepares = false; eq(Marked(), "off|6529bag|off|13930bag|8957bag", "all off")
fm.db.keyPrepares = nil
gain = 0

-- the page: rows, more than fit scroll
fm.db.checkSlot = "Lure"
local content = Frame(); content.GetWidth = function() return 300 end
PanelTemplates_SelectTab, PanelTemplates_DeselectTab = function() end, function() end -- the game's
local tall = 340; content.GetHeight = function() return tall end
check.Build(content); check.Draw()
local function Plain(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
-- all frames of the page that carry this field and are shown
local function With(key) local s = {} for _, f in ipairs(ALL_FRAMES) do if rawget(f, key) and (f.shown or key == "group") then s[#s + 1] = f end end return s end
-- the tabs "name +worth" (the open one in < >), the lines "id/bags/bank" (* = taken), notes in brackets
local function Tabs() local s = {} for i, f in ipairs(With("group")) do s[i] = Plain(f.text.text); if f.open then s[i] = "<" .. s[i] .. ">" end end return table.concat(s, "|") end
local function Rows() local s = {} for i, f in ipairs(With("bags")) do s[i] = f.icon.shown and f.name.text:gsub("Item(%d)", "%1") .. "/" .. f.bags.text .. "/" .. f.bank.text .. (f.mark.shown and "*" or "") or "(" .. f.name.text .. ")" end return table.concat(s, " ") end
local function Click(name) for _, f in ipairs(ALL_FRAMES) do if rawget(f, "group") == name then f.scripts.OnClick() end end end
do
    local keep = { items, counts, skip, autoLure, content.GetWidth }
    content.GetWidth = function() return 440 end; tall = 900
    items = { { id = 6256, slot = 16, bonus = 0, total = 0, worn = true, kind = "pole" }, { id = 19970, slot = 16, bonus = 35, total = 40, line = true, kind = "pole" },
        { id = 19972, slot = 1, bonus = 5, total = 5, kind = "gear" }, { id = 1, bonus = 3, total = 3, worn = true, kind = "gear" } }
    counts, bank, skip, autoLure = { [6532] = 3, [6530] = 20, [19970] = 1, [19972] = 1 }, { [6533] = 7, [6530] = 8, [19969] = 1 }, false, 6532
    check.Draw()
    eq(Tabs(), "Gear +48|<Lure +75>|Food +18", "the lure open")
    eq(Rows(), "(Item) 6533/-/7 6532/3/-* 7307// 291005// 6530/20/8 6811// 6529//", "all by their bonus; one mark over the choice and what is as strong")
    local function Prices() local s = {} for i, f in ipairs(With("bags")) do s[i] = f.price.text end return table.concat(s, " ") end
    local function Bonuses() local s = {} for i, f in ipairs(With("bags")) do s[i] = f.bonus.text .. (f.line.shown and "_" or "") end return table.concat(s, " ") end
    eq(Bonuses(), " +100_ +75  +60_ +50 _ +25_", "each bonus once, a line under its last item unless it is marked")
    local marked; for _, f in ipairs(With("bags")) do if f.mark.shown then marked = f end end
    local depth, middle; marked.mark.SetPoint = function(_, p, _, _, y) if p == "BOTTOMRIGHT" then depth = y end end; marked.bonus.SetPoint = function(_, _, _, _, _, y) middle = y end
    local at = {}; for _, key in ipairs({ "bags", "price" }) do marked[key].SetPoint = function(_, p, a, _, x) at[key] = p .. (x or a) end end
    local head = With("bags")[1]; head.price.SetPoint = function(_, p, a, _, x) at.title = p .. (x or a) end
    check.Draw(); eq(at.bags, "CENTER-163", "how many: in the middle of its column"); eq(at.price, "RIGHT-8", "prices at the right"); eq(at.title, "CENTER-33", "their title over the middle of them")
    eq(depth, -29, "the mark covers both rows"); eq(middle, -15, "the bonus in their middle")
    eq(Prices(), "price/min  2s 05c  0c 2.5c  ", "what a minute costs: two digits after the first coin, 0c for the free one, a tenth of a copper")
    Click("Gear"); assert(not Prices():find("%S"), "no price for gear"); eq(fm.db.checkSlot, "Gear", "kept"); eq(Tabs():match("<(%a+)"), "Gear", "open"); eq(Rows(), "(Owned) 19970/bag/ 6256 (in use)// 19971/bag/ 19969/bank/ 19972/bag/ 1 (in use)// (Not owned) 273495//", "pole, line, gear; no marks: the best is always worn")
    eq(table.concat({ Bonuses():match((("(+%d+)[ _]+"):rep(6))) }, " "), "+35 +0 +5 +5 +5 +3", "gear: each its own bonus")
    fm.db.checkSlot = "Pole and line"; check.Draw(); eq(Tabs():match("<(%a+)"), "Lure", "a tab that is no more: the lure")
    -- a low page scrolls
    local all = Rows(); tall = 230; check.Draw(); local first = Rows(); assert(#first < #all and all:sub(1, #first) == first, "not all fit")
    local wheel; for _, f in ipairs(ALL_FRAMES) do wheel = f.scripts.OnMouseWheel and f or wheel end
    for _ = 1, 9 do wheel.scripts.OnMouseWheel(wheel, -1) end; eq(all:sub(-#Rows()), Rows(), "to the end")
    for _ = 1, 9 do wheel.scripts.OnMouseWheel(wheel, 1) end; eq(Rows(), first, "and back"); tall = 900
    counts, bank, items, autoLure = {}, {}, {}, nil; check.Draw()
    eq(Rows():sub(1, 47), "(Auto: nothing usable in the bag) (Item) 6533//", "nothing there, and why the key takes none")
    fm.supply.lureID, fm.supply.lureSeconds = nil, 500; check.Draw(); eq(Tabs(), "Gear +0|<Lure ?>|Food +18", "an unknown lure is on"); fm.supply.lureSeconds = nil
    base = 205; eq(Hint(), "No lure and no food needed.", "enough without them"); luremaster = true; eq(Hint(), "No lure and no food needed. Use the weakest lure anyway for Luremaster.", "with the talent a lure is still worth it")
    base = 330; assert(not (Hint() or ""):find("Luremaster", 1, true), "only where none is needed"); luremaster = false
    total = nil; check.Draw(); eq(Rows(), "", "not learned: no list"); total = 300
    items, counts, skip, autoLure, content.GetWidth = unpack(keep, 1, 5); tall = 340; check.Draw()
end

-- the heading: switched off, and why it takes none
skip = true; fm.db.autoLure = false; tall = 900; check.Draw()
eq(Rows():match("^%b()"), "(Auto: off, none needed here)", "both in the heading"); skip, tall, fm.db.autoLure = false, 340, nil; check.Draw()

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
