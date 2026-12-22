local dir = arg[1]
local SECRET = {}
local handlers, listeners, fired, inits = {}, {}, {}, {}
local lure, food, activeFood = { 6529, 25 }, { 13927, 10 }, { 0, 0 }

local fm = {
    data = { LURES = { [6529] = 25, [6530] = 50 }, ZONE_BASE = { [10] = 100 }, SUBZONE_BASE = { [10] = { Pond = 150 } } },
    db = {}, rod = { bonus = nil }, skillName = "Fishing", lastLureID = nil,
    supply = {
        Lure = function() return lure[1], lure[2] end, Food = function() return food[1], food[2] end,
        FoodTimer = function() return activeFood[1], activeFood[2] end,
    },
    IsHidden = function(v) return v == SECRET end,
    On = function(ev, fn) handlers[ev] = fn end,
    Listen = function(ev, fn) listeners[ev] = fn end,
    Fire = function(ev, ...) fired[#fired + 1] = { ev, ... } end,
    OnLogin = function(fn) handlers.LOGIN = fn end, OnInit = function(fn) inits[#inits + 1] = fn end,
    FishingTime = function(s) return s.seconds end,
}
local prof = { rank = 100, max = 150, mod = 10, index = 3 }
GetProfessions = function() return 1, 2, nil, prof.index end
GetProfessionInfo = function() return "Fishing", 0, prof.rank, prof.max, 0, 0, 0, prof.mod end
local sub = ""
GetSubZoneText = function() return sub end
assert(loadfile(dir .. "/Skill.lua"))("PylosFishing", fm)
local skill = fm.skill
local function is(a, b, msg) assert(a == b, msg .. " (got " .. tostring(a) .. ", wanted " .. tostring(b) .. ")") end
local function close(a, b, msg) assert(a and math.abs(a - b) < 1e-9, msg .. " (got " .. tostring(a) .. ", wanted " .. b .. ")") end
local function init() for _, fn in ipairs(inits) do fn() end end

-- Rank: from the professions, hidden and unknown give nil
init()
local r, m, b = skill.Rank(); is(r, 100, "rank"); is(m, 150, "max"); is(b, 10, "bonus")
prof.mod = nil; is(select(3, skill.Rank()), 0, "missing modifier is 0"); prof.mod = 10
prof.rank = SECRET; is(skill.Rank(), nil, "hidden rank"); prof.rank = 100
prof.mod = SECRET; is(skill.Rank(), nil, "hidden bonus"); prof.mod = 10
prof.index = nil; is(skill.Rank(), nil, "profession not learned")
GetProfessions = function() return 1, 2, nil, prof.index end; prof.index = 3

-- Total
is(skill.Total(), 110, "rank + bonus"); fm.rod.bonus = 5
local t, tr, tm, tb = skill.Total(); is(t, 110, "worn gear is in the bonus of the game, not added again"); is(tr, 100, "rank"); is(tm, 150, "max"); is(tb, 10, "bonus alone")
prof.rank = SECRET; is(skill.Total(), nil, "hidden: nil, no arithmetic"); prof.rank = 100

-- ZoneNeeds
local base, safe = skill.ZoneNeeds(10); is(base, 100, "zone base"); is(safe, 195, "certain")
sub = "Pond"; base, safe = skill.ZoneNeeds(10); is(base, 150, "sub-zone first"); is(safe, 245, "sub-zone certain")
sub = "Elsewhere"; is(skill.ZoneNeeds(10), 100, "unknown sub-zone: zone"); sub = ""
is(skill.ZoneNeeds(99), nil, "no data"); is(skill.ZoneNeeds(nil), nil, "no map")
-- NeedsOf: the same by name, without asking the game where you stand
base, safe = skill.NeedsOf(10, "Pond"); is(base, 150, "by name: sub-zone"); is(safe, 245, "its certain")
is(skill.NeedsOf(10, "Elsewhere"), 100, "by name: unknown sub-zone falls back"); is(skill.NeedsOf(10), 100, "without sub-zone"); is(skill.NeedsOf(99, "Pond"), nil, "no data")

-- Odds: 5% at base, 1 point per point, capped (total = 115 here)
fm.rod.bonus = 0; prof.mod = 0; prof.rank = 99
is(skill.Odds(10), 0.04, "below base"); prof.rank = 100; is(skill.Odds(10), 0.05, "at base")
prof.rank = 101; is(skill.Odds(10), 0.06, "one above"); prof.rank = 194; is(skill.Odds(10), 0.99, "just below certain")
prof.rank = 195; is(skill.Odds(10), 1, "certain"); prof.rank = 400; is(skill.Odds(10), 1, "capped")
prof.rank = 90; is(skill.Odds(10), 0, "never below 0")
prof.rank = 100; is(skill.Odds(10, 20), 0.25, "extra points"); is(skill.Odds(99), nil, "no zone data")
prof.rank = SECRET; is(skill.Odds(10), nil, "unknown skill"); prof.rank = 100

-- OddsPrepared: only what lure and food add beyond what is active
lure, food, activeFood = { 6530, 50 }, { 13927, 10 }, { 0, 0 }
fm.supply.lureSeconds = nil
local odds, added = skill.OddsPrepared(10); is(added, 60, "lure + food"); is(odds, 0.65, "odds with both")
fm.supply.lureSeconds = 60; fm.supply.lureID = 6529; activeFood = { 100, 4 }
odds, added = skill.OddsPrepared(10); is(added, 25 + 6, "difference to what is active"); close(odds, 0.36, "odds")
fm.supply.lureID = 6530; activeFood = { 100, 12 }; odds, added = skill.OddsPrepared(10); is(added, 0, "never negative")
fm.supply.lureID = nil; odds, added = skill.OddsPrepared(10); is(added, 0, "active lure unknown: no second one on top")
lure, food = {}, {}; fm.supply.lureSeconds = nil; odds, added = skill.OddsPrepared(10); is(added, 0, "nothing in bags"); is(odds, 0.05, "plain odds")

-- Pace measuring
prof.rank, prof.mod = 10, 0
handlers.LOGIN()
local function catches(n) for _ = 1, n do listeners.CATCH() end end
catches(7); prof.rank = 11; handlers.SKILL_LINES_CHANGED()
is(#fired, 1, "rise fires SKILL_UP"); is(fired[1][1], "SKILL_UP", "event"); is(fired[1][2], 11, "new"); is(fired[1][3], 10, "old")
is(next(fm.db.pace), nil, "catches before the first rise are not booked")
catches(4); prof.rank = 12; handlers.CHAT_MSG_SKILL()
is(#fired, 2, "second rise"); is(fm.db.pace[0].gained, 1, "point booked on the old rank's band"); is(fm.db.pace[0].catches, 4, "catches booked")
handlers.CHAT_MSG_SKILL(); handlers.SKILL_LINES_CHANGED(); is(#fired, 2, "no rise, no event")
catches(3); prof.rank = 27; handlers.SKILL_LINES_CHANGED()   -- 15 points at once, from band 0
is(fm.db.pace[0].gained, 16, "points added"); is(fm.db.pace[0].catches, 7, "catches added")
catches(2); prof.rank = 28; handlers.SKILL_LINES_CHANGED()
is(fm.db.pace[25].gained, 1, "band of the old rank"); is(fm.db.pace[25].catches, 2, "catches there")
prof.rank = SECRET; handlers.SKILL_LINES_CHANGED(); is(#fired, 4, "hidden rank is ignored"); prof.rank = 28
prof.rank = 20; handlers.SKILL_LINES_CHANGED(); catches(1); prof.rank = 21; handlers.SKILL_LINES_CHANGED()
is(fm.db.pace[0].gained, 17, "after a fall the new base counts"); is(fm.db.pace[0].catches, 8, "its catches")

-- the store
fm.db = { pace = { [0] = { gained = 1, catches = 1 }, } }; init(); is(fm.db.pace[0].gained, 1, "existing pace kept")
fm.db = {}; init(); is(type(fm.db.pace), "table", "pace created")

-- CatchesFor: measured needs 2 points
fm.db.pace = { [0] = { gained = 1, catches = 5 }, [25] = { gained = 2, catches = 7 }, [100] = { gained = 4, catches = 60 } }
local c, measured = skill.CatchesFor(10); is(c, 1, "one point is too few: rule"); is(measured, false, "not measured")
c, measured = skill.CatchesFor(49); is(c, 3.5, "measured band"); is(measured, true, "measured")
c, measured = skill.CatchesFor(25); is(c, 3.5, "band start"); c = skill.CatchesFor(24); is(c, 1, "band below")
is(skill.CatchesFor(74), 1, "below 75 a catch per point"); c, measured = skill.CatchesFor(75); is(c, 1, "at 75: 2500/25 = 100%")
close(skill.CatchesFor(150), 4, "2500/100 = 25% per catch"); is(select(2, skill.CatchesFor(150)), false, "rule is not measured")
is(skill.CatchesFor(100), 15, "measured at 100")

-- Forecast: ranks 70..77 need 5 + 1 + 1.04 + 1.08 = 8.12 catches, rounded up
fm.db.pace = {}
prof.rank, prof.max, prof.mod = 70, 78, 0
local fmax, need, secs = skill.Forecast()
is(fmax, 78, "maximum"); is(need, 9, "catches rounded up"); is(secs, 180, "20 s per catch without a session")
fm.session = { catches = 9, seconds = 90 }; is(select(3, skill.Forecast()), 180, "below 10 catches: 20 s")
fm.session = { catches = 10, seconds = 50 }; is(select(3, skill.Forecast()), 45, "from 10 catches: measured, 5 s each")
fm.session = nil
fm.db.pace = { [75] = { gained = 3, catches = 6 } } -- 2 catches per point at 75..99: ranks 75-77 need 6
prof.rank = 75; fmax, need = skill.Forecast(); is(need, 6, "measured pace used")
prof.rank, prof.max = 150, 150; is(skill.Forecast(), nil, "at the maximum")
prof.rank = SECRET; is(skill.Forecast(), nil, "unknown")

print("skill tests ok")
