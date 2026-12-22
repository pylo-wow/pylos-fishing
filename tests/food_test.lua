-- Offline check of the Pylos Fishing food step (Data.lua, Supplies.lua food part, Cast.lua PrepStep)
local dir = arg[1]
local now, auras, bag, level = 100, {}, {}, 30
C_Timer = { After = function() end }
GetTime = function() return now end
InCombatLockdown = function() return false end
UnitLevel = function() return level end
C_UnitAuras = { GetPlayerAuraBySpellID = function(id) return auras[id] and {} or nil end }
C_Item = { GetItemInfo = function(id) return "x", nil, nil, nil, (id == 13930 and 35 or 5) end }
local ns; ns = { rod = {}, skill = {}, supply = {}, mode = {}, boxes = { Next = function() end, All = function() local c = ns.boxes.Next(); return { c } end }, CountItemUse = function() end, RememberContainer = function() end,
    line = { IsOut = function() end }, keys = { Refresh = function() end },
    MAIN_HAND = 16, OFF_HAND = 17, IsHidden = function() end, D = function() end }
ns.ItemCount = function(id) return bag[id] or 0 end
ns.rod.Held = function() return true end
ns.skill.Rank = function() end
local handlers = {}
ns.char = ns.char or {}; ns.On = function(event, fn) handlers[event] = fn end; ns.OnInit = function() end; ns.OnLogin = function() end; ns.OnTick = function() end
ns.supply.lureSeconds = 60 -- lure active
ns.db = { keyPrepares = true }

local function run(file) assert(loadfile(dir .. "/" .. file))("PylosFishing", ns) end
run("Locale.lua")
run("Data.lua")
ns.data = ns.data or ns.data
-- Cast.lua creates frames: load it with permissive frame stubs
local listens = {}
local modeOn
ns.WhenMode = function(fn) modeOn = modeOn or fn end; ns.Listen = function(event, fn) listens[event] = fn end
run("Supplies.lua")
dofile(dir .. "/tests/frame_stub.lua")()
run("Steps.lua")
ns.mode.on = true
ns.worth = { Cost = function() return 0 end }
ns.LegacyRank = function() return 0 end
ns.Whereabouts, ns.skill.ZoneNeeds, ns.skill.Total = function() end, function() end, function() end -- need not known: the strongest

local function step() local s, id = ns.steps.Now(); return tostring(s) .. ":" .. tostring(id) end
assert(step() == "nil:nil", "no food in bags -> cast")
bag[4594], bag[13930], bag[6316] = 2, 1, 5
assert(step() == "food:4594", "level 30: Rockscale Cod, Redgill needs 35: " .. step())
level = 40
assert(step() == "food:13930", "level 40: Redgill " .. step())
ns.supply.ateAt = now -- pressed
assert(step() == "eating:nil", "grace after use")
now = now + 2; auras[1249514] = true
assert(step() == "eating:nil", "eating aura")
now = now + 9; auras[1249514] = nil; auras[1249521] = true
assert(step() == "nil:nil", "buff -> cast")
auras[1249521] = nil; now = now + 5
assert(step() == "food:13930", "buff gone -> eat again")
ns.supply.ateAt = now; now = now + 3
assert(step() == "nil:nil", "interrupted eating -> cast, no immediate re-eat")
-- buff arrives while still eating: offer cast at once
ns.supply.ateAt = now + 20; now = now + 21; auras[1249514] = true
assert(step() == "eating:nil", "eating, no buff yet")
auras[1249521] = true
assert(step() == "nil:nil", "buff while eating -> cast")
local left = ns.supply.FoodTimer()
assert(left == nil, "aura stub has no expirationTime -> nil")
C_UnitAuras.GetPlayerAuraBySpellID = function(id) return auras[id] and { expirationTime = now + 600, points = { 12 } } or nil end
local l, b = ns.supply.FoodTimer()
assert(l == 600 and b == 12, "timer and bonus")
local lasting = C_UnitAuras.GetPlayerAuraBySpellID
for _, c in ipairs({ { 30, "nil:nil" }, { 29, "food:13930" } }) do
    C_UnitAuras.GetPlayerAuraBySpellID = function(id) return id == 1249521 and { expirationTime = now + c[1] } or nil end
    ns.supply.ateAt = -100
    assert(step() == c[2], c[1] .. " s of food buff left: " .. step())
end
C_UnitAuras.GetPlayerAuraBySpellID = lasting
auras = {}
ns.mode.on = false; now = now + 20
assert(step() == "nil:nil", "mode off -> no food")
-- fish window toggles: autoLure / autoFood = false skip those steps
ns.mode.on = true; auras = {}; now = now + 20; ns.supply.ateAt = -100
bag[6529] = 3
ns.supply.lureSeconds = nil
assert(step() == "lure:6529", "lure step")
ns.db.autoLure = false
assert(step() == "food:13930", "autoLure off: lure skipped, food next")
ns.db.autoFood = false
assert(step() == "nil:nil", "both off: plain cast")
ns.db.autoLure, ns.db.autoFood = nil, nil
assert(step() == "lure:6529", "options unset = on")
ns.supply.lureSeconds = 25
assert(step() == "food:13930", "25 s left: the lure still holds")
ns.supply.lureSeconds = 24
assert(step() == "lure:6529", "under 25 s: renewed before the next cast")
ns.supply.lureSeconds = nil
local total = 282
ns.skill.ZoneNeeds, ns.skill.Total = function() return 205, 300 end, function() return total end
assert(step() == "food:13930", "no lure needed: food next")
total = 300; assert(step() == "nil:nil", "neither is needed: cast")
total = 282; ns.supply.foodID, ns.supply.ateAt, bag[13930] = 13930, now, 0
assert(step() == "eating:nil", "the last meal: no lure while it is eaten"); bag[13930], ns.supply.ateAt = 1, -100
-- a lure that works is only replaced by a stronger one, and not again and again when the player says no
total, ns.supply.lureSeconds, ns.supply.lureID, bag[13930], bag[4594] = 260, 300, 6529, 0, 0; bag[6532] = 1
assert(step() == "lure:6532", "a stronger one is needed: " .. step())
ns.steps.step, ns.steps.item = "lure", 6532; ns.steps.Pressed(); ns.supply.lureID = 6529; now = now + 60
assert(step() == "nil:nil", "not again after a minute"); now = now + 61; assert(step() == "lure:6532", "after two minutes")
ns.supply.lureSeconds, ns.supply.lureID, bag[6532] = nil, nil, 0; now = now + 20
ns.skill.ZoneNeeds, ns.skill.Total = function() end, function() end
local printed = {}
ns.Print = function(m) printed[#printed + 1] = m end
ns.ItemName = function(id) return "item" .. id end
ns.ItemLink = ns.ItemName
ns.skill.Rank = function() return 100 end
bag[6529], bag[6532] = 1, 0
modeOn(true)
assert(#printed == 0, "usable lure in the bags: no message, got " .. tostring(printed[1]))
bag[6529], bag[6532] = 0, 1
ns.skill.Rank = function() return 50 end
modeOn(true)
assert(#printed >= 1, "only a locked lure: message")
-- containers: opened after the other steps; one that stays (bags full) is not tried again at once
ns.db.autoLure, ns.db.autoFood = false, false
ns.boxes.Next = function() return { id = 5523, bag = 1, slot = 3 }, 1 end
bag[5523] = 2
assert(step() == "open:5523", "container -> open step")
local function open() ns.steps.step, ns.steps.item = "open", 5523; ns.steps.Pressed() end
open()
assert(step() == "nil:nil", "still there after the press: cast")
now = now + 13
assert(step() == "open:5523", "retry after a while")
open(); bag[5523] = 1
assert(step() == "open:5523", "one less: the next one")
-- the last one opened (none left), then a new one is caught within the retry time: offered at once
open(); bag[5523] = 0
ns.boxes.Next = function() return nil, 0 end
assert(step() == "nil:nil", "bags empty after opening")
ns.boxes.Next = function() return { id = 5523, bag = 1, slot = 3 }, 1 end
bag[5523] = 1
assert(step() == "open:5523", "a new one is not held back by the one opened before")
ns.line.cast = {}
assert(ns.steps.Now() ~= "open", "not while the cast is not over")
assert(select(2, ns.steps.After(nil)) == 5523, "but announced as the next step")
ns.db.autoLure, ns.db.autoFood = nil, nil
ns.supply.lureSeconds = 45
assert(ns.steps.After(nil) ~= "lure", "45 s left: not announced yet")
ns.supply.lureSeconds, bag[6529] = 24, 1
ns.skill.Rank = function() return 100 end
assert(ns.steps.After(nil) == "lure", "under 30 s: next")
assert(ns.steps.After("lure") ~= "lure", "not the current one again")
ns.supply.lureSeconds = 600
ns.db.autoLure, ns.db.autoFood = false, false
bag[5523] = 2
assert(ns.steps.After("open") == "open", "two in the bags: another one is next")
bag[5523] = 1
assert(ns.steps.After("open") == "cast", "the last one opens now: a cast is next")
bag[5523] = 1
ns.line.cast = nil
ns.db.autoOpen = false
assert(step() == "nil:nil", "option off")
ns.db.autoOpen = nil; ns.boxes.Next = function() return nil, 0 end
assert(step() == "nil:nil", "nothing to open")
-- a lure apply that did not work frees the step at once; a press during the apply does not
local casting
UnitCastingInfo = function() return casting end
ns.db.autoLure, ns.supply.lureSeconds = nil, nil
ns.skill.Rank = function() return 100 end; bag[6529], bag[6532] = 1, 0
assert(step() == "lure:6529", "a lure is due")
ns.steps.step, ns.steps.item = "lure", 6529; ns.steps.Pressed()
casting = "Shiny Bauble"
handlers.UNIT_SPELLCAST_FAILED("player", "g", 8087)
assert(step() ~= "lure:6529", "still applying: the step stays held")
casting = nil
handlers.UNIT_SPELLCAST_INTERRUPTED("player", "g", 8087)
assert(step() == "lure:6529", "interrupted: the lure is next again")
-- a caught clam is announced before it reaches the bags
ns.db.autoOpen, ns.db.autoLure, ns.db.autoFood = nil, false, false
ns.boxes.Next = function() return nil, 0 end
ns.boxes.Is = function(id) return id == 5523 end
listens.CATCH({ { id = 5523, qty = 1 } })
local s, i = ns.steps.After(nil)
assert(s == "open" and i == 5523, "announced at the catch")
now = now + 4
assert(ns.steps.After(nil) == nil, "not forever")
print("food tests ok")
