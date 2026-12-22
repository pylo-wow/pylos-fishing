-- Offline check of SkillCheck.lua: is the skill enough for the water, and which things from the bags close the gap.
local dir = arg[1]
local Frame = dofile(dir .. "/tests/frame_stub.lua")()
local H = dofile(dir .. "/tests/harness.lua")
local eq = H.eq
local fm = H.newFm()
local module
local redraws = 0
fm.extras = { Add = function(m) module = m end, Dress = function() end, Refresh = function() redraws = redraws + 1 end }
fm.ApplyWindowStyle = function() end
local counts, total, rank, base, held = {}, 300, 300, 330, true
fm.data = { LURES = { [6529] = 25, [6530] = 50, [6532] = 75, [6533] = 100, [291005] = 60 },
    LURE_MIN_SKILL = { [6530] = 50, [6532] = 100, [6533] = 100, [291005] = 50 }, FOODS = { [4594] = { 12 }, [13930] = { 18 } } }
fm.ItemCount = function(id) return counts[id] or 0 end
fm.ItemName = function(id) return "Item" .. id end
fm.ItemIcon = function(id) return "icon" .. id end
fm.Whereabouts = function() return 1430, "Deadwind Pass" end
fm.mode = { on = true }
fm.skill = { Total = function() if total then return total, rank end end,
    NeedsOf = function(map, sub) local b = sub and fm.data.SUBZONE_BASE[map][sub] or fm.data.ZONE_BASE[map]; if b then return b, b + 95 end end,
    ZoneNeeds = function() if base then return base, base + 95 end end }
local function has(id) return (counts[id] or 0) > 0 end
local foodOn, foodPoints = false, nil
fm.supply = { UsableLure = has, UsableFood = has, FoodOn = function() return foodOn end, FoodTimer = function() return 900, foodPoints end }
local gain, pieces, worn, used = 0, {}, 0, {}
fm.rod = { Better = function() return gain, pieces end, Held = function() return held end, WearBest = function() worn = worn + 1 end }
fm.steps = { Used = function(kind, id) used[#used + 1] = kind .. id end }
assert(loadfile(dir .. "/SkillCheck.lua"))("PylosFishing", fm)
local check = fm.check
local function Steps(info) local s = {} for i, step in ipairs(info.steps) do s[i] = step.kind .. step.id .. "+" .. step.more end return table.concat(s, " ") end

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

-- too little: the share that gets away, and the weakest things that are enough
total, base = 375, 330 -- 50 short, 45 over the base: 50 % are caught
local info = check.Look()
eq(info.state, "short", "short"); eq(info.loss, 50, "half gets away"); eq(Steps(info), "", "nothing in the bags")
eq(info.rest, 50, "all of it missing"); eq(info.get, 6530, "the weakest lure of the trader that is enough")
counts[6532], counts[6533] = 3, 1
info = check.Look(); eq(Steps(info), "lure6532+75", "75 is enough, not the 100"); eq(info.rest, nil, "nothing missing"); eq(info.get, nil, "nothing to get")
counts[291005] = 2; eq(Steps(check.Look()), "lure291005+60", "the free Camper's Lure first")
total = 415; counts[13930], counts[4594] = 5, 5; counts[291005] = nil
eq(Steps(check.Look()), "food4594+12", "10 short: a meal is enough, the weaker one"); total = 340
eq(Steps(check.Look()), "lure6532+75 food4594+12", "85 short: lure and meal")
counts[6533] = nil; total = 300; info = check.Look()
eq(Steps(info), "lure6532+75 food13930+18", "125 short: the strongest of both"); eq(info.rest, 32, "still missing"); eq(info.get, 6533, "a stronger lure helps")
-- what is active counts only with what is better
fm.supply.lureID, fm.supply.lureSeconds, total = 6532, 500, 375; counts[6533] = 1
eq(Steps(check.Look()), "lure6533+25 food13930+18", "on top of the lure that is on"); fm.supply.lureID = nil
eq(Steps(check.Look()), "food13930+18", "an unknown lure is on: no guess about another"); eq(check.Look().get, nil, "and nothing to get")
fm.supply.lureSeconds = nil; total = 300
-- a lure above the rank is not named
rank = 60; counts = {}; eq(check.Look().get, 6530, "rank 60: the strongest that rank allows"); rank = 300
-- gear comes first and may be enough
gain, pieces, total = 35, { { id = 19970, slot = 16, gain = 35 } }, 390
eq(Steps(check.Look()), "gear19970+35", "the pole in the bags is enough")

-- the page: three buttons, the lure waits for the pole
total, held, counts = 300, false, { [6532] = 3, [13930] = 5 }
local content = Frame(); content.GetWidth = function() return 300 end
module.Build(content)
local high = module.Draw(content)
local cells = {}
for _, f in ipairs(ALL_FRAMES) do if f.scripts.PostClick then cells[#cells + 1] = f end end
eq(#cells, 3, "gear, lure, food")
eq(cells[1].attrs.type, nil, "gear: put on by the addon"); eq(cells[2].attrs.type, nil, "no pole in hand: no lure")
eq(cells[3].attrs.macrotext, "/use item:13930", "the meal")
for _, b in ipairs(cells) do b.scripts.PostClick(b) end
eq(worn, 1, "gear put on"); eq(table.concat(used, ","), "food13930", "the meal is noted, the blocked lure not")
held = true; module.Draw(content)
eq(cells[2].attrs.type, "item", "pole in hand: the lure is used"); eq(cells[2].attrs.item, "Item6532", "by name"); eq(cells[2].attrs["target-slot"], 16, "on the pole")
eq(module.attention(), true, "the dot while fish get away"); fm.mode.on = false; eq(module.attention(), false, "not outside fishing mode")
base = 100; assert(module.Draw(content) < high, "enough: a small page"); eq(cells[1].shown, false, "no buttons")

-- another zone: the list with its search, a pick, back to where you stand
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
module.Draw(content); eq(shownText, "Here: Deadwind Pass", "the dropdown names the place")
local plain = CreateFrame -- the list needs real texts and sizes
CreateFrame = function(...) local f = plain(...); f.GetText = function(self) return self.text end; f.GetHeight = function() return 250 end; return f end
field:SetMenuOpen(true)
local list = _G.frame_PylosFishingPlaceList
eq(list.shown, true, "open"); eq(#list.places, 5, "where I am and four places"); eq(list.places[1], false, "where I am first")
list.search:SetText("west"); list.search.scripts.OnTextChanged(list.search)
eq(list.rows[1].text.text, "Westfall", "found"); eq(list.rows[2].shown, false, "nothing else")
list.search.scripts.OnEnterPressed(list.search)
eq(list.shown, false, "picked: closed"); eq(check.place.map, 1, "Enter takes the first"); eq(redraws, 1, "drawn at once")
module.Draw(content); eq(shownText, "Westfall", "its name on the dropdown")
fm.mode.on = true; eq(module.attention(), true, "the dot stays with the place you stand at")
field:SetMenuOpen(true); eq(#list.places, 5, "the search starts empty")
list.rows[1].scripts.OnClick(list.rows[1]); eq(check.place, nil, "back to where you stand")
field:SetMenuOpen(true); field:SetMenuOpen(true); eq(list.shown, false, "a second click closes")
print("skill check tests ok")
