-- Offline check of supply.Plan (Supplies.lua): the one rule for lure and food, with the real items of Data.lua.
local dir = arg[1]
local H = dofile(dir .. "/tests/harness.lua")
local eq = H.eq
local BAUBLE, CRAWLER, LENS, CAMPER, BRIGHT, WORM, ATTRACTOR = 6529, 6530, 6811, 291005, 6532, 7307, 6533
local DELIGHT, FRENZY, CATFISH, COD, SPINEFIN, REDGILL = 6316, 5476, 4593, 4594, 8957, 13930

local fm = H.newFm()
assert(loadfile(dir .. "/Data.lua"))("PylosFishing", fm)
local bags, price, rank, level, skill, need, talent, now = {}, {}, 300, 60, 340, 425, 0, 1000
local enchant, meal, eating, asked = nil, nil, false, 0
fm.ItemCount = function(id) return bags[id] or 0 end
fm.LegacyRank = function() return talent end
fm.Whereabouts = function() return 1430 end
fm.skill = { Rank = function() return rank end, Total = function() return skill end,
    ZoneNeeds = function() if need then return need - 95, need end end,
    NeedsOf = function(map) if map == 5 then return 80, 175 end end }
fm.rod = { Held = function() return true end }
fm.worth = { Cost = function(id) asked = asked + 1; return fm.data.FREE[id] and 0 or price[id] or 0 end }
fm.db, fm.char = {}, {}
fm.WhenMode, fm.OnTick, fm.OnInit = function() end, function() end, function() end
GetTime = function() return now end
UnitLevel = function() return level end
C_Item = { GetItemInfo = function(id) return "n", "l", 1, 1, id == SPINEFIN and 45 or id == REDGILL and 35 or 1 end }
C_UnitAuras = { GetPlayerAuraBySpellID = function(id)
    if id == fm.data.FOOD_BUFF then return meal and { expirationTime = now + meal[1], points = { meal[2] } } end
    if eating and id == 1249514 then return { expirationTime = 0 } end
end }
GetWeaponEnchantInfo = function() if enchant then return true, enchant[1] * 1000, 0, enchant[2] end return false end
assert(loadfile(dir .. "/Supplies.lua"))("PylosFishing", fm)
local supply = fm.supply

local function all() return { [BAUBLE] = 5, [CRAWLER] = 5, [LENS] = 5, [BRIGHT] = 5, [WORM] = 5, [ATTRACTOR] = 5, [DELIGHT] = 5, [FRENZY] = 5, [CATFISH] = 5, [COD] = 5, [SPINEFIN] = 5, [REDGILL] = 5 } end
local function prices(t) price = t; now = now + 100 end -- the kept ones are too old then
local REAL = { [BAUBLE] = 15, [CRAWLER] = 25, [LENS] = 75, [BRIGHT] = 225, [WORM] = 269, [ATTRACTOR] = 700,
    [DELIGHT] = 225, [FRENZY] = 249, [CATFISH] = 7, [COD] = 6, [SPINEFIN] = 8400, [REDGILL] = 10 }
-- "lure food": what the key has to use
local function New(how) supply.RefreshLure(); local p = supply.Plan(how); return tostring(p.newLure or "-") .. " " .. tostring(p.newFood or "-") end
local function Why(how) supply.RefreshLure(); local p = supply.Plan(how); return tostring(p.noLure) .. ", " .. tostring(p.noFood) end
local function Pair(l, f) return tostring(l or "-") .. " " .. tostring(f or "-") end
prices(REAL)

-- 340 of 425: 85 short
bags = all(); eq(New(), Pair(BRIGHT, COD), "+75 and +12 together, not +100")
bags[BRIGHT], bags[WORM] = nil, nil; eq(New(), Pair(ATTRACTOR), "without a +75: +100 alone is enough")
bags = all(); skill = 400; eq(New(), Pair(BAUBLE), "25 short: a lure for 15c in 10 min, no food gives that much")
skill = 407; eq(New(), Pair(nil, REDGILL), "18 short: the meal alone, 10c for 15 min")
skill = 413; eq(New(), Pair(nil, COD), "12 short: the cheaper meal")
skill = 350; eq(New(), Pair(BRIGHT), "75 short: no meal on top")
-- enough or nothing to be had
skill = 425; eq(New(), Pair(), "enough: nothing"); eq(Why(), "none needed here, none needed here", "and why")
talent = 1; eq(New(), Pair(BAUBLE), "with Luremaster the cheapest lure, no meal"); eq(Why(), "nil, none needed here", "only the meal is not needed")
bags = {}; eq(Why(), "nothing usable in the bag, none needed here", "Luremaster without a lure"); talent = 0
skill = 340; eq(Why(), "nothing usable in the bag, nothing usable in the bag", "empty bags")
bags = all(); skill = 200; eq(New(), Pair(ATTRACTOR, REDGILL), "never enough: the strongest, of equal ones the cheaper")
need = nil; skill = 400; eq(New(), Pair(ATTRACTOR, REDGILL), "need not known: the same"); need = 425
skill = nil; eq(New(), Pair(ATTRACTOR, REDGILL), "skill not known: the same")
-- cost per minute, equal bonus, the free one, prices not known
prices({ [BRIGHT] = 300, [WORM] = 200, [ATTRACTOR] = 160 }); bags = { [BRIGHT] = 1, [WORM] = 1, [ATTRACTOR] = 1 }; skill = 350
eq(New(), Pair(WORM), "20 a minute beats 30, and 32 of the one that lasts 5 minutes")
prices({ [BAUBLE] = 1 }); bags = { [BAUBLE] = 1, [CAMPER] = 1 }; skill = 410; eq(New(), Pair(CAMPER), "the free one first")
prices({}); eq(New(), Pair(CAMPER), "also without any price"); bags[CAMPER] = nil; bags[CRAWLER] = 1; eq(New(), Pair(BAUBLE), "no prices: the weaker")
prices({ [CRAWLER] = 500 }); eq(New(), Pair(CRAWLER), "a price that is not known comes last")
asked = 0; New(); New(); eq(asked, 2, "only the unknown one is asked for again"); prices(REAL)
-- what skill and level allow
bags = all(); skill, rank = 200, 60; eq(New(), Pair(CRAWLER, REDGILL), "skill 60: no +75"); rank = 300
level = 40; bags[REDGILL] = nil; eq(New(), Pair(ATTRACTOR, COD), "level 40: no Spinefin"); level = 60; eq(New(), Pair(ATTRACTOR, SPINEFIN), "level 60: it, when it is the only one")
bags = all(); skill = 340

-- what is on counts; 263 to 266 are the enchants of the lures
enchant = { 500, 265 }; skill = 415; eq(supply.Plan().newLure, nil, "read"); eq(New(), Pair(nil, COD), "+75 on, 10 short: the cheapest meal for it"); eq(supply.lureID, BRIGHT, "known by its enchant")
eq(supply.Plan().lure, BRIGHT, "it is part of the plan"); eq(supply.Plan().lureBonus, 75, "with its bonus")
skill = 425; eq(New(), Pair(), "enough with it"); eq(Why(), "nil, none needed here", "a lure is on")
enchant = { 24, 265 }; eq(New(), Pair(BRIGHT), "runs out: a new one, its bonus is not part of the 350"); enchant = { 25, 265 }; eq(New(), Pair(), "25 s still hold")
enchant = nil; skill = 358; meal = { 500, 18 }; eq(New(), Pair(BRIGHT), "a meal is on: 67 short"); skill = 425 + 18; eq(New(), Pair(), "enough also without it")
meal = { 29, 18 }; skill = 425; eq(New(), Pair(nil, REDGILL), "the meal runs out"); meal = { 30, 18 }; eq(New(), Pair(), "30 s still hold"); meal = nil
-- another zone asks for more: first the other side, then a stronger one
enchant = { 500, 263 }; skill = 407; eq(New(), Pair(nil, REDGILL), "+25 on, 18 short: a meal"); skill = 365; eq(New(), Pair(BRIGHT, COD), "60 short of it: a stronger lure too")
skill = 350; eq(New(), Pair(ATTRACTOR), "75 short: +100 for +25"); enchant = nil
meal = { 500, 3 }; skill = 418; bags = { [REDGILL] = 1 }; eq(New(), Pair(nil, REDGILL), "a stronger meal over a weak one"); meal = nil; bags = all()
-- a lure of unknown strength stays and is not doubled
enchant = { 500, 999 }; supply.lureID, supply.triedLure = BRIGHT, BRIGHT; skill = 340; eq(New(), Pair(nil, REDGILL), "unknown enchant: kept"); eq(supply.lureID, nil, "it is not the one of the key")
supply.triedLure = CAMPER; skill = 425; New(); eq(supply.lureID, CAMPER, "the Camper's Lure, when the key used it"); eq(supply.Plan().lureBonus, 60, "its bonus")
-- a stronger one that did not stick, and one that did
enchant = { 500, 263 }; supply.lureID, supply.triedLure = ATTRACTOR, ATTRACTOR; New(); eq(supply.lureID, BAUBLE, "the old one is still on")
enchant = { 600, 265 }; supply.lureID, supply.triedLure = WORM, WORM; New(); eq(supply.lureID, WORM, "of two with the same enchant the one of the key"); enchant = nil

-- the last meal is being eaten: it counts, no lure for its share
skill = 407; bags = all(); bags[REDGILL] = nil; supply.foodID, supply.ateAt, eating = REDGILL, now - 5, true
eq(New(), Pair(), "eating: nothing more"); eating = false; now = now + 1; eq(New(), Pair(BAUBLE), "broken off: something else"); eating = true; now = now + 20
eq(New(), Pair(BAUBLE), "long after the key: another meal, it gives nothing"); eating = false; bags = all(); supply.foodID = nil

enchant, meal, skill, bags, supply.foodID, supply.ateAt, eating = { 500, 265 }, { 20, 18 }, 425, { [ATTRACTOR] = 1 }, REDGILL, now - 5, true
eq(New(), Pair(), "the last meal over one that runs out: the lure stays")
enchant, meal, eating, bags, supply.foodID = nil, nil, false, all(), nil

-- one side switched off: the other does not count on it
skill = 340; fm.db.autoLure = false; eq(New(), Pair(nil, REDGILL), "no lure: the strongest meal"); skill = 407; eq(New(), Pair(nil, REDGILL), "enough with it")
skill = 340; fm.db.autoLure, fm.db.autoFood = nil, false; eq(New(), Pair(ATTRACTOR), "no food: +100"); eq(New({ all = true }), Pair(BRIGHT, COD), "what both would take")
eq(New({ all = true, noPole = true }), Pair(nil, REDGILL), "no pole: no lure"); fm.db.autoFood = nil
-- another zone: nothing is on there; and skill on top
enchant = { 500, 265 }; meal = { 500, 18 }; skill = 243; eq(New({ place = { map = 5 } }), Pair(BAUBLE), "150 of 175, with what is on taken off")
eq(New({ place = { map = 5 }, extra = 25 }), Pair(), "25 more from the gear"); eq(New({ place = { map = 6 } }), Pair(ATTRACTOR, REDGILL), "a zone that is not known"); enchant, meal = nil, nil

local l, f = supply.Strongest(); eq(l, 100, "strongest lure"); eq(f, 18, "strongest meal"); bags = {}; l, f = supply.Strongest(); eq(l + f, 0, "none")
print("plan tests ok")
