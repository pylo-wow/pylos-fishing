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
local init
fm.WhenMode, fm.OnTick, fm.OnInit = function() end, function() end, function(fn) init = fn end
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
-- "lure food": what the key has to use
local function New(how) supply.RefreshLure(); local p = supply.Plan(how); return tostring(p.newLure or "-") .. " " .. tostring(p.newFood or "-") end
local function Why(how) supply.RefreshLure(); local p = supply.Plan(how); return tostring(p.noLure) .. ", " .. tostring(p.noFood) end
local function Pair(l, f) return tostring(l or "-") .. " " .. tostring(f or "-") end

-- 340 of 425: 85 short
bags = all(); eq(New(), Pair(BRIGHT, COD), "+75 and +12 together, not +100 or +18")
bags[BRIGHT] = nil; eq(New(), Pair(WORM, COD), "the other +75"); bags[WORM] = nil; eq(New(), Pair(ATTRACTOR), "without a +75: +100 alone is enough")
bags = all(); skill = 400; eq(New(), Pair(BAUBLE), "25 short")
skill = 407; eq(New(), Pair(nil, REDGILL), "18 short: the meal alone, Redgill before Spinefin"); skill = 422; eq(New(), Pair(nil, DELIGHT), "3 short: the smallest")
skill = 385; eq(New(), Pair(BAUBLE, REDGILL), "40 short: +43, not +50"); skill = 375; eq(New(), Pair(CRAWLER), "50 short: Nightcrawlers before the Lens")
bags[CAMPER] = 1; skill = 347; eq(New(), Pair(CAMPER, REDGILL), "78 short: of two with +78 the one with the weaker lure"); bags[CAMPER] = nil
-- enough or nothing to be had
skill = 425; eq(New(), Pair(), "enough: nothing"); eq(Why(), "none needed here, none needed here", "and why")
talent = 1; eq(New(), Pair(BAUBLE), "with Luremaster the weakest lure, no meal"); eq(Why(), "nil, none needed here", "only the meal is not needed")
bags = {}; eq(Why(), "nothing usable in the bag, none needed here", "Luremaster without a lure"); talent = 0
skill = 340; eq(Why(), "nothing usable in the bag, nothing usable in the bag", "empty bags")
bags = all(); skill = 250; eq(New(), Pair(ATTRACTOR, REDGILL), "not enough: the strongest")
skill = 200; eq(New(), Pair(), "not one fish even with the strongest: nothing is wasted"); eq(Why(), "every fish gets away anyway, every fish gets away anyway", "and why")
skill = 207; eq(New(), Pair(), "exactly 0 %"); skill = 208; eq(New(), Pair(ATTRACTOR, REDGILL), "1 %: it helps")
need = nil; skill = 400; eq(New(), Pair(ATTRACTOR, REDGILL), "need not known: the same"); need = 425
skill = nil; eq(New(), Pair(ATTRACTOR, REDGILL), "skill not known: the same")
-- the price is only shown: of a minute, known or not
eq(asked, 0, "the plan asks for no price"); price = { [BAUBLE] = 15, [ATTRACTOR] = 700, [REDGILL] = 30 }
local function Cost(id) local c, unknown = supply.PerMinute(id); return c .. " " .. unknown end
eq(Cost(BAUBLE), "1.5 0", "10 minutes"); eq(Cost(ATTRACTOR), "140 0", "5 minutes"); eq(Cost(REDGILL), "2 0", "a meal 15"); eq(Cost(CAMPER), "0 0", "free"); eq(Cost(COD), "0 1", "not known")
-- what skill and level allow
bags = all(); skill, rank = 270, 60; eq(New(), Pair(CRAWLER, REDGILL), "skill 60: no +75"); rank = 300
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
eq(New(), Pair(), "eating: nothing more"); eating = false; now = now + 1; eq(New(), Pair(nil, SPINEFIN), "broken off: another one"); eating = true; now = now + 20
eq(New(), Pair(nil, SPINEFIN), "long after the key: another meal, it gives nothing"); eating = false; bags = all(); supply.foodID = nil

enchant, meal, skill, bags, supply.foodID, supply.ateAt, eating = { 500, 265 }, { 20, 18 }, 425, { [ATTRACTOR] = 1 }, REDGILL, now - 5, true
eq(New(), Pair(), "the last meal over one that runs out: the lure stays")
enchant, meal, eating, bags, supply.foodID = nil, nil, false, all(), nil

-- the two switches of 1.1.0 become one: with one off nothing is used up unasked
for _, was in ipairs({ { true, true, nil }, { false, true, false }, { true, false, false }, { false, false, false } }) do
    fm.db = { autoLure = was[1], autoFood = was[2] }; init(); eq(fm.db.autoSupplies, was[3], "taken over"); eq(fm.db.autoLure, nil, "the old one is gone")
end
fm.db = {}
-- switched off
skill = 340; fm.db.autoSupplies = false; eq(New(), Pair(), "off: neither"); eq(New({ all = true }), Pair(BRIGHT, COD), "what they would be"); fm.db.autoSupplies = nil
eq(New({ all = true, noPole = true }), Pair(nil, REDGILL), "no pole: no lure")
-- another zone: nothing is on there; and skill on top
enchant = { 500, 265 }; meal = { 500, 18 }; skill = 243; eq(New({ place = { map = 5 } }), Pair(BAUBLE), "150 of 175, with what is on taken off")
eq(New({ place = { map = 5 }, extra = 25 }), Pair(), "25 more from the gear"); eq(New({ place = { map = 6 } }), Pair(ATTRACTOR, REDGILL), "a zone that is not known"); enchant, meal = nil, nil
print("plan tests ok")
