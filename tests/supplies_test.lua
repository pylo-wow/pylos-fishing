local dir = arg[1]
local SECRET = {}
local BAUBLE, WORM, BRIGHT = 6529, 6530, 6532
local FOOD_HI, FOOD_LO, BUFF, RARE = 13927, 13928, 18230, 7777
local bags, now, level, held, combatRank = {}, 1000, 60, true, 60
local printed, ticks, modeFns, listeners = {}, {}, {}, {}
local auras, auraThrows = {}, false
local minLevel = { [FOOD_HI] = 45, [FOOD_LO] = 5 }
local zone, total = { 80, 175 }, 150
local macro, init = 0, nil
local talent, prices = 0, {}

local fm = { mode = {},
    data = {
        LURES = { [BAUBLE] = 25, [WORM] = 50, [BRIGHT] = 75, [291005] = 60 }, LURE_MIN_SKILL = { [WORM] = 50, [BRIGHT] = 100, [291005] = 50 },
        FOODS = { [FOOD_HI] = { 10, 18233 }, [FOOD_LO] = { 5, 18234 } }, FOOD_BUFF = BUFF,
    },
    db = { keyPrepares = true }, modeOn = false,
    rod = { Held = function() return held end },
    skill = {
        Rank = function() return combatRank end,
        ZoneNeeds = function() return zone[1], zone[2] end, Total = function() return total end,
    },
    LegacyRank = function(id) assert(id == 1225455, "Luremaster"); return talent end, MatPrice = function(id) return prices[id] end,
    IsHidden = function(v) return v == SECRET end,
    ItemCount = function(id) return bags[id] or 0 end,
    ItemName = function() return nil end, ItemLink = function(id) return "[" .. id .. "]" end,
    Whereabouts = function() return 10, "Zone" end,
    Print = function(t) printed[#printed + 1] = t end,
    char = { lureID = BRIGHT }, OnInit = function(fn) init = fn end,
    OnTick = function(fn) ticks[#ticks + 1] = fn end, WhenMode = function(fn) modeFns[#modeFns + 1] = fn end,
    Listen = function(ev, fn) listeners[ev] = fn end,
    keys = { Refresh = function() macro = macro + 1 end },
}
GetTime = function() return now end
UnitLevel = function() return level end
C_Item = { GetItemInfo = function(id) return "n", "l", 1, 1, minLevel[id] end }
C_UnitAuras = {
    GetPlayerAuraBySpellID = function(id)
        if auraThrows then error("restricted") end
        return auras[id]
    end,
}
local enchant = { true, 30000 }
GetWeaponEnchantInfo = function()
    if enchant.error then error("busy") end
    return enchant[1], enchant[2]
end
assert(loadfile(dir .. "/Locale.lua"))("PylosFishing", fm)
assert(loadfile(dir .. "/Supplies.lua"))("PylosFishing", fm)
local supply = fm.supply
assert(supply.lureID == nil); init(); assert(supply.lureID == BRIGHT, "the lure on the pole is known again after a /reload"); supply.lureID = nil
local function is(a, b, msg) assert(a == b, msg .. " (got " .. tostring(a) .. ", wanted " .. tostring(b) .. ")") end
local function tick() for _, fn in ipairs(ticks) do fn() end end

is(supply.ateAt, -100, "ate long ago"); is(supply.lureSeconds, nil, "no lure on the pole")

-- lureSeconds from the weapon enchant, only with a pole in hand; hidden or error keep the old value
tick(); is(supply.lureSeconds, 30, "seconds left")
enchant = { true, SECRET }; tick(); is(supply.lureSeconds, 30, "hidden time keeps the old value")
enchant = { SECRET, 5000 }; tick(); is(supply.lureSeconds, 30, "hidden flag keeps the old value")
enchant = { error = true }; tick(); is(supply.lureSeconds, 30, "error keeps the old value")
held = false; enchant = { false }; tick(); is(supply.lureSeconds, nil, "no pole in hand: no lure")
held = true; tick(); is(supply.lureSeconds, nil, "no enchant: none")
enchant = { true, 1500 }; tick(); is(supply.lureSeconds, 1.5, "milliseconds converted")
supply.lureSeconds = nil; enchant = { true, 40000 }; supply.RefreshLure(); is(supply.lureSeconds, 40, "read on the spot, without waiting for the tick (a pole just put on)")

-- Lure: usable means in bags and rank high enough
bags = { [BAUBLE] = 1, [WORM] = 2, [BRIGHT] = 1 }
supply.lureSeconds = nil; total = 150; combatRank = 60 -- bright needs 100: not usable
local id, bonus = supply.Lure(true); is(id, WORM, "strongest usable"); is(bonus, 50, "its bonus")
combatRank = 100; is(supply.Lure(true), BRIGHT, "rank reached the requirement")
combatRank = nil; is(supply.Lure(true), BRIGHT, "unknown rank: all usable")
combatRank = 60; bags = {}; is(supply.Lure(true), nil, "none in bags")
bags = { [BRIGHT] = 1 }; is(supply.Lure(), nil, "only an unusable one")

-- the gap rule: weakest lure that makes a catch certain (certain at 175, 25 short at total 150)
bags = { [BAUBLE] = 1, [WORM] = 1, [BRIGHT] = 1 }; combatRank = 100
is(supply.Lure(), BAUBLE, "gap 25: weakest that reaches it")
total = 149; is(supply.Lure(), WORM, "gap 26: next one"); total = 151; is(supply.Lure(), BAUBLE, "gap 24: weakest")
total = 125; is(supply.Lure(), WORM, "gap 50 is closed by exactly 50"); total = 124; is(supply.Lure(), BRIGHT, "gap 51")
total = 100; is(supply.Lure(), BRIGHT, "gap 75"); total = 99; is(supply.Lure(), BRIGHT, "nothing closes it: strongest")
total = 200; is(supply.Lure(), BAUBLE, "no gap at all: weakest")
total = 149; is(supply.Lure(true), BRIGHT, "strongest flag skips the gap")
-- the free Camper's Lure (+60) comes before a cheaper paid one when it is enough
local CAMPER = 291005
bags = { [BAUBLE] = 1, [WORM] = 1, [BRIGHT] = 1, [CAMPER] = 1 }
total = 150; is(supply.Lure(), CAMPER, "gap 25: the free one is enough")
total = 125; is(supply.Lure(), CAMPER, "gap 50: still enough (60)")
total = 100; is(supply.Lure(), BRIGHT, "gap 75: the free one is too weak, the paid one that closes it")
total = 200; is(supply.Lure(), CAMPER, "no gap: the free one")
total = 150; is(supply.Lure(true), BRIGHT, "strongest flag: no preference")
combatRank = 40; is(supply.Lure(), BAUBLE, "rank 40: the free one is not usable yet (needs 50)")
combatRank = 100; bags = { [BAUBLE] = 1, [WORM] = 1, [BRIGHT] = 1 }
-- a lure on the pole is part of the total
supply.lureSeconds = 10; fm.supply.lureID = BAUBLE; total = 150; is(supply.Lure(), WORM, "total 150 holds a 25 lure: gap 50")
fm.supply.lureID = WORM; is(supply.Lure(), BRIGHT, "total without a 50 lure is 100: gap 75 needs bright")
supply.lureSeconds = 10; fm.supply.lureID = nil; is(supply.Lure(), BRIGHT, "lure on pole unknown: strongest")
supply.lureSeconds = nil; total = nil; is(supply.Lure(), BRIGHT, "no skill: strongest")
total = 150; zone = { nil }; is(supply.Lure(), BRIGHT, "no zone data: strongest"); zone = { 80, 175 }
-- skill is enough without a lure: none, with Luremaster the cheapest
total = 175; is(supply.SkipLure(), true, "exactly enough: no lure"); total = 174; is(supply.SkipLure(), false, "one short: a lure")
total = 175; talent = 1; is(supply.SkipLure(), false, "Luremaster: always a lure"); is(supply.Lure(), BAUBLE, "no prices: the weakest")
prices = { [BAUBLE] = 50, [WORM] = 40, [BRIGHT] = 45 }; is(supply.Lure(), WORM, "the cheapest")
prices[BAUBLE] = nil; is(supply.Lure(), BAUBLE, "price of the weakest unknown: the weakest")
prices = { [BAUBLE] = 50, [WORM] = 40 }; total = 174; is(supply.Lure(), BAUBLE, "short: the weakest that is enough, not the price"); prices = {}
talent = 0; total = 200; supply.lureSeconds = 10; fm.supply.lureID = BAUBLE; is(supply.SkipLure(), true, "175 without the lure on the pole")
total = 199; is(supply.SkipLure(), false, "enough only because of the lure on the pole"); supply.lureSeconds = nil
total = 200; fm.db.lureChoice = WORM; is(supply.SkipLure(), false, "a pick is always used"); fm.db.lureChoice = nil
-- another zone, and skill that would come on top
fm.skill.NeedsOf = function(map, sub) if map == 5 then return sub and 180 or 105, sub and 275 or 200 end end
total = 150; is(supply.Lure(false, { map = 5 }), WORM, "zone 5 needs 200: gap 50"); is(supply.Lure(false, { map = 5, sub = "x" }), BRIGHT, "its sub-zone more")
is(supply.Lure(false, { map = 5 }, 25), BAUBLE, "25 more from the gear: gap 25"); is(supply.SkipLure({ map = 5 }, 50), true, "50 more: none"); is(supply.SkipLure({ map = 5 }, 49), false, "49: one")
is(supply.SkipLure({ map = 6 }), false, "a zone that is not known")
zone = { nil }; is(supply.SkipLure(), false, "no zone data: not skipped"); zone = { 80, 175 }; total = 150
-- the player's pick
fm.db.lureChoice = WORM; is(supply.Lure(), WORM, "pick wins"); is(supply.Lure(true), BRIGHT, "strongest ignores the pick")
combatRank = 40; is(supply.Lure(), BAUBLE, "pick too demanding: falls back"); is(fm.db.lureChoice, WORM, "and is kept")
combatRank = 100; bags[WORM] = nil; is(supply.Lure(), BAUBLE, "pick used up"); is(fm.db.lureChoice, nil, "pick cleared")
fm.db.lureChoice = WORM; supply.Lure(true); is(fm.db.lureChoice, WORM, "strongest does not touch the pick")

-- Food
bags = { [FOOD_HI] = 1, [FOOD_LO] = 1 }; level = 60
id, bonus = supply.Food(); is(id, FOOD_HI, "highest bonus"); is(bonus, 10, "its bonus")
level = 45; is(supply.Food(), FOOD_HI, "level equal"); level = 44; id, bonus = supply.Food(); is(id, FOOD_LO, "level just too low"); is(bonus, 5, "lower bonus")
minLevel[FOOD_HI] = nil; is(supply.Food(), FOOD_HI, "unknown level is fine"); minLevel[FOOD_HI] = 45
level = 4; is(supply.Food(), nil, "nothing usable")
level = 60; fm.db.foodChoice = FOOD_LO; is(supply.Food(), FOOD_LO, "pick wins"); is(supply.Food(true), FOOD_HI, "strongest skips pick")
level = 1; is(supply.Food(), nil, "pick too high-level and nothing else usable: none"); is(fm.db.foodChoice, FOOD_LO, "pick kept")
level = 60; bags[FOOD_LO] = nil; is(supply.Food(), FOOD_HI, "pick gone: best"); is(fm.db.foodChoice, nil, "pick cleared")
bags = {}; is(supply.Food(), nil, "no food")

-- aura based answers
auras = {}; is(supply.FoodOn(), false, "no buff")
local t, b = supply.FoodTimer(); is(t, nil, "no seconds"); is(b, nil, "no bonus")
auras[BUFF] = { expirationTime = now + 120, points = { 10 } }
is(supply.FoodOn(), true, "buff on"); t, b = supply.FoodTimer(); is(t, 120, "seconds left"); is(b, 10, "bonus")
auras[BUFF] = { expirationTime = SECRET, points = { SECRET } }; t, b = supply.FoodTimer(); is(t, nil, "hidden time"); is(b, nil, "hidden bonus")
auras[BUFF] = { expirationTime = now + 5, points = { SECRET } }; t, b = supply.FoodTimer(); is(t, 5, "time known"); is(b, nil, "bonus unknown")
auras[BUFF] = SECRET; is(supply.FoodOn(), nil, "hidden aura"); is(supply.FoodTimer(), nil, "hidden timer")
auraThrows = true; is(supply.FoodOn(), nil, "error: unknown"); is(supply.FoodTimer(), nil, "error: no timer"); auraThrows = false

-- Eating
auras = {}; supply.ateAt = now - 1.5; is(supply.Eating(), true, "1.5 s after")
supply.ateAt = now - 1.6; is(supply.Eating(), false, "just after the grace")
auras[18234] = { expirationTime = 0 }; is(supply.Eating(), true, "eating aura on")
auras[18234] = SECRET; is(supply.Eating(), false, "hidden aura does not count"); auras = {}

-- WaterWalk
is(supply.WaterWalk(), 0, "no buff")
auras[11319] = { expirationTime = now + 30 }; is(supply.WaterWalk(), 30, "seconds left")
auras[11319] = { expirationTime = 0 }; is(supply.WaterWalk(), math.huge, "no end")
auras[11319] = { expirationTime = SECRET }; is(supply.WaterWalk(), nil, "hidden end")
auras[11319] = SECRET; is(supply.WaterWalk(), nil, "hidden aura")
auras = {}; C_UnitAuras.GetAuraDataBySpellName = function(unit, name)
    assert(unit == "player" and name == "Water Walking", "lookup by name"); return { expirationTime = now + 9 }
end
is(supply.WaterWalk(), 9, "found by name when the id finds nothing")
auraThrows = true; is(supply.WaterWalk(), nil, "error"); auraThrows = false

-- hints
local function mode(on) for _, fn in ipairs(modeFns) do fn(on) end end
fm.db = { keyPrepares = true }; bags = {}; combatRank = 60; printed = {}
mode(false); is(#printed, 0, "mode off: silent")
mode(true); is(#printed, 1, "no lure: hint"); assert(printed[1]:find("Shiny Bauble", 1, true), "fallback name")
mode(true); is(#printed, 1, "said only once")
fm.ItemName = function() return "Lure Name" end; bags = {}; mode(true); is(#printed, 1, "still once")
bags = { [BRIGHT] = 1 }; mode(true); is(#printed, 2, "locked lure: hint"); assert(printed[2]:find("100") and printed[2]:find("60"), "its rank and yours")
mode(true); is(#printed, 2, "locked hint once")
bags = { [BRIGHT] = 1, [WORM] = 1 }; combatRank = 40; mode(true); is(#printed, 2, "locked again, same situation")
bags = { [BAUBLE] = 1 }; mode(true); is(#printed, 2, "usable lure: silent")
bags = {}; mode(true); is(#printed, 3, "situation changed: no-lure hint again"); assert(printed[3]:find("Lure Name", 1, true), "name from the game")
bags = { [BRIGHT] = 1, [WORM] = 1 }; mode(true); is(#printed, 4, "locked hint again after a usable one"); assert(printed[4]:find("%[6530%]"), "lowest requirement named")
fm.db.autoLure = false; bags = {}; printed = {}; mode(true); is(#printed, 0, "autoLure off"); fm.db.autoLure = nil
fm.db.keyPrepares = false; mode(true); is(#printed, 0, "keyPrepares off"); fm.db.keyPrepares = true

-- SKILL_UP: macro refresh always, newly usable lures named while in mode
printed = {}; bags = { [WORM] = 1, [BRIGHT] = 1, [BAUBLE] = 1 }; macro = 0; fm.mode.on = true; combatRank = 100
listeners.SKILL_UP(50, 49); is(macro, 1, "macro refreshed"); is(#printed, 1, "worm crossed 50"); assert(printed[1]:find("%[6530%]") and printed[1]:find("can be used"), "named")
printed = {}; listeners.SKILL_UP(100, 99); is(#printed, 1, "bright crossed 100"); assert(printed[1]:find("%[6532%]"), "bright named")
printed = {}; listeners.SKILL_UP(51, 50); is(#printed, 0, "nothing crossed")
listeners.SKILL_UP(100, 40); assert(printed[1]:find("%[6530%], %[6532%]"), "both named in one message"); is(#printed, 1, "one message")
printed = {}; bags = { [WORM] = 0 }; listeners.SKILL_UP(50, 49)
for _, p in ipairs(printed) do assert(not p:find("can be used"), "not in bags: not named") end; printed = {}
bags = { [WORM] = 1 }; fm.mode.on = false; listeners.SKILL_UP(50, 49); is(#printed, 0, "not in mode: silent"); is(macro, 6, "macro still refreshed")
fm.mode.on = true; fm.db.keyPrepares = false; listeners.SKILL_UP(50, 49); is(#printed, 0, "keyPrepares off: silent")
fm.db.keyPrepares = true; fm.keys = nil; listeners.SKILL_UP(50, 49); is(#printed, 1, "works without a macro function")

print("supplies tests ok")
