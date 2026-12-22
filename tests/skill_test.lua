local dir = arg[1]
local SECRET = {}
local handlers, listeners, fired, inits = {}, {}, {}, {}

local fm = { L = function(s) return s end, LF = string.format,
    data = { LURES = { [6529] = 25, [6530] = 50 }, ZONE_BASE = { [10] = 100 }, SUBZONE_BASE = { [10] = { Pond = 150 } } },
    db = {}, rod = { bonus = nil }, skillName = "Fishing", lastLureID = nil,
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
is(skill.Odds(99), nil, "no zone data")
prof.rank = SECRET; is(skill.Odds(10), nil, "unknown skill"); prof.rank = 100

-- Measured: own catches at about this skill against the table (base 100, nothing gets away from 195)
fm.db.outcomes = { [10] = { [""] = { [200] = { 40, 10 }, [205] = { 7, 4 }, [230] = { 300, 0 } }, Pond = { [200] = { 0, 90 } } } }
local percent, away, hooked = skill.Measured(10, 195, 200); is(percent, 77, "47 of 61"); is(away, 14, "got away"); is(hooked, 61, "hooked")
is(skill.Measured(10, 195, 230), nil, "further up nothing got away"); is(skill.Measured(99, 195, 200), nil, "nothing fished there")
fm.db.outcomes[11] = { [""] = { [185] = { 50, 6 }, [200] = { 40, 0 } } }; fm.data.ZONE_BASE[11] = 100
is(skill.Measured(11, 195, 195), nil, "getaways below the safe skill are what the table says")
is(skill.Percent(10, 195, 120), 25, "20 over the base"); is(select(2, skill.Percent(10, 195, 200)), 14, "with the getaways it comes from"); is(select("#", skill.Percent(10, 195, 230)), 1, "the table holds")
prof.rank = 200; is(skill.Odds(10), 0.77, "the chance follows"); prof.rank = 230; is(skill.Odds(10), 1, "and is full again further up")
fm.db.outcomes[10][""] = { [200] = { 90, 2 } }; is(skill.Measured(10, 195, 200), nil, "two getaways are no proof")
fm.db.outcomes[10][""] = { [200] = { 10, 5 } }; is(skill.Measured(10, 195, 200), nil, "15 fish are too few")
fm.db.outcomes[10][""] = { [200] = { 900, 3 } }; is(skill.Measured(10, 195, 200), 99, "never 100 with getaways"); fm.db.outcomes = nil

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

-- Reach, NextRank: what your character level allows, and what the next rank takes
local level, bags, bank = 60, {}, {}
UnitLevel = function() return level end
fm.data.NEXT_RANK = { [75] = { skill = 50, level = 10 }, [150] = { skill = 125, level = 20 }, [225] = { skill = 225, level = 35 } }
fm.data.EXPERT_BOOK, fm.data.ARTISAN_FISH = 1, { 2, 3, 4, 5 }
fm.ItemCount, fm.BankCount, fm.ItemLink = function(id) return bags[id] or 0 end, function(id) return bank[id] or 0 end, function() return "[Book]" end
for l, top in pairs({ [9] = 75, [10] = 150, [20] = 225, [34] = 225, [35] = 300, [60] = 300 }) do level = l; is(skill.Reach(75), top, "level " .. l) end
is(skill.Reach(300), 300, "nothing above 300"); level = 60
is(skill.NextRank(49, 75), nil, "too early"); is(skill.NextRank(50, 75), "A fishing trainer teaches you the next rank.", "from 50 on")
level = 9; is(skill.NextRank(74, 75), nil, "too low a level: said at the cap only"); is(skill.NextRank(75, 75), "The next rank of Fishing needs character level 10.", "at the cap"); level = 60
is(skill.NextRank(124, 150), nil, "too early for the book"); is(skill.NextRank(125, 150), "Buy [Book] in Booty Bay for the next rank.", "the book")
bank = { [1] = 1, [3] = 1 }; is(skill.NextRank(150, 150), "Get [Book] from the bank for the next rank.", "in the bank")
bags = { [1] = 1, [2] = 1 }; is(skill.NextRank(150, 150), "Read [Book] for the next rank.", "in the bags")
is(skill.NextRank(224, 225), nil, "the quest asks for 225"); is(skill.NextRank(225, 225), "Nat Pagle in Dustwallow Marsh teaches you the next rank, you have 2 of his 4 fish.", "his fish from the bags and the bank")
is(skill.NextRank(300, 300), nil, "the end")

print("skill tests ok")
