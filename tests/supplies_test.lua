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

local fm = { mode = {},
    data = {
        LURES = { [BAUBLE] = 25, [WORM] = 50, [BRIGHT] = 75, [291005] = 60 }, LURE_MIN_SKILL = { [WORM] = 50, [BRIGHT] = 100, [291005] = 50 },
        LURE_ENCHANTS = {}, FREE = {}, FOODS = { [FOOD_HI] = { 10, 18233 }, [FOOD_LO] = { 5, 18234 } }, FOOD_BUFF = BUFF,
    },
    db = {}, modeOn = false,
    rod = { Held = function() return held end },
    skill = {
        Rank = function() return combatRank end,
        ZoneNeeds = function() return zone[1], zone[2] end, Total = function() return total end,
    },
    LegacyRank = function(id) assert(id == 1225455, "Luremaster"); return 0 end,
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

supply.lureSeconds = nil; combatRank = 100 -- which lure and meal: tests/plan_test.lua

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
do -- the warning: once per draught, later when the cast key drinks it anyway
    local alerts = {}
    fm.Alert, fm.steps = function(text) alerts[#alerts + 1] = text end, { WALK_POTION = 8827 }
    local function Left(seconds) auras[11319] = seconds and { expirationTime = now + seconds } or nil; tick(); return #alerts end
    is(Left(31), 0, "time enough"); is(Left(29.4), 1, "soon over"); is(alerts[1], "Water walking ends in 30 seconds.", "says when"); is(Left(20), 1, "once")
    Left(600); is(Left(30), 2, "the next draught"); Left(nil); is(Left(5), 3, "it was gone in between")
    fm.db.autoWalk, fm.mode.on, bags[8827] = true, true, 1
    Left(600); is(Left(20), 3, "the cast key drinks"); is(Left(10), 4, "but did not")
    bags[8827] = nil; Left(600); is(Left(20), 5, "none left to drink")
    fm.db.walkWarn = false; Left(600); is(Left(20), 5, "option off")
    fm.db, fm.mode.on, auras = {}, nil, {}
end
auras[11319] = { expirationTime = now + 30 }; is(supply.WaterWalk(), 30, "seconds left")
auras[11319] = { expirationTime = 0 }; is(supply.WaterWalk(), math.huge, "no end")
auras[11319] = { expirationTime = SECRET }; is(supply.WaterWalk(), nil, "hidden end")
auras[11319] = SECRET; is(supply.WaterWalk(), nil, "hidden aura")
C_Spell = { GetSpellName = function(id) return id == 11319 and "Wasserwandeln" or nil end }
auras = {}; C_UnitAuras.GetAuraDataBySpellName = function(unit, name)
    assert(unit == "player" and name == "Wasserwandeln", "lookup by the name in the language of the client: " .. tostring(name)); return { expirationTime = now + 9 }
end
is(supply.WaterWalk(), 9, "found by name when the id finds nothing")
auraThrows = true; is(supply.WaterWalk(), nil, "error"); auraThrows = false

-- hints
local function mode(on) for _, fn in ipairs(modeFns) do fn(on) end end
fm.db = {}; bags = {}; combatRank = 60; printed = {}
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
fm.db.autoSupplies = false; bags = {}; printed = {}; mode(true); is(#printed, 0, "switched off"); fm.db.autoSupplies = nil

-- SKILL_UP: macro refresh always, newly usable lures named while in mode
printed = {}; bags = { [WORM] = 1, [BRIGHT] = 1, [BAUBLE] = 1 }; macro = 0; fm.mode.on = true; combatRank = 100
listeners.SKILL_UP(50, 49); is(macro, 1, "macro refreshed"); is(#printed, 1, "worm crossed 50"); assert(printed[1]:find("%[6530%]") and printed[1]:find("can be used"), "named")
printed = {}; listeners.SKILL_UP(100, 99); is(#printed, 1, "bright crossed 100"); assert(printed[1]:find("%[6532%]"), "bright named")
printed = {}; listeners.SKILL_UP(51, 50); is(#printed, 0, "nothing crossed")
listeners.SKILL_UP(100, 40); assert(printed[1]:find("%[6530%], %[6532%]"), "both named in one message"); is(#printed, 1, "one message")
printed = {}; bags = { [WORM] = 0 }; listeners.SKILL_UP(50, 49)
for _, p in ipairs(printed) do assert(not p:find("can be used"), "not in bags: not named") end; printed = {}
bags = { [WORM] = 1 }; fm.mode.on = false; listeners.SKILL_UP(50, 49); is(#printed, 0, "not in mode: silent"); is(macro, 6, "macro still refreshed")
fm.mode.on = true; fm.db.autoSupplies = false; listeners.SKILL_UP(50, 49); is(#printed, 0, "switched off: silent")
fm.db.autoSupplies = nil; fm.keys = nil; listeners.SKILL_UP(50, 49); is(#printed, 1, "works without a macro function")

print("supplies tests ok")
