-- Offline check: session lifetime (Session.lua)
local now, wall = 1000, 5000 -- GetTime() and time()
GetTime = function() return now end
local px, py, continent, taxi = 0, 0, 1, false
UnitPosition = function() return px, py, 0, continent end
UnitOnTaxi = function() return taxi end
time = function() return wall end
date = function() return "01.01 00:00" end
local map = 100
local handlers, ticks, inits = {}, {}, {}
local db = { sessionGapMin = 15 }
local ns = { line = { IsOut = function() return true end }, mode = { on = false },
    char = {}, db = db,
    Whereabouts = function() return map end,
    On = function(ev, fn) handlers[ev] = fn end,
    OnTick = function(fn) ticks[#ticks + 1] = fn end,
    OnInit = function(fn) inits[#inits + 1] = fn end,
    Redraw = function() end, IsHidden = function() return false end,
}
assert(loadfile(arg[1] .. "/Session.lua"))("PylosFishing", ns)

-- fishing mode on: runs; off: paused
ns.mode.on = true; ns.NewSession()
local s = ns.session
assert(s.segSince and s.mapID == 100 and not s.pausedAt, "starts running in this zone")
now = now + 60; ns.mode.on = false; ns.StopClock()
assert(ns.FishingTime(s) == 8 and s.pausedAt == wall, "paused: a gap without a cast counts 8 s, pause time noted")

-- mode off shorter than the limit: kept; on again goes on with the same session. Real time = time with the mode on.
ns.StopReal()
assert(ns.RealSeconds(s) == 60 and s.offAt == wall, "real time stops with the mode")
wall = wall + 14 * 60; ticks[1]()
assert(ns.session == s, "14 min off: kept")
ns.mode.on = true; ns.StartClock(); ns.StartReal()
assert(s.segSince and not s.pausedAt and not s.offAt, "resumed")
now = now + 30; assert(ns.FishingTime(s) == 16 and ns.RealSeconds(s) == 90, "real time goes on, the gap counts 8 s more")
ns.mode.on = false; ns.StopClock(); ns.StopReal()
wall = wall + 16 * 60; ticks[1]()
assert(ns.session == nil, "16 min off: ended")

-- mode on: a cast, a walk, a zone change keep the session; 16 min without a cast end it at the last cast
local parts, archived = 0
ns.ClosePart = function() parts = parts + 1 end
ns.ArchiveSession = function(old) archived = old end
ns.mode.on = true; ns.NewSession(); s = ns.session
handlers.UNIT_SPELLCAST_CHANNEL_START("player"); s.casts = 1
now, wall = now + 20, wall + 20; handlers.UNIT_SPELLCAST_CHANNEL_STOP("player")
now, wall = now + 100, wall + 100; ticks[1]()
assert(ns.RealSeconds(s) == 120 and ns.FishingTime(s) == 28 and ns.CastSeconds(s) == 20, "cast 20 s, gap capped at 8 s, the walk counts as real time only")
map = 200; handlers.UNIT_SPELLCAST_CHANNEL_START("player")
assert(ns.session == s and s.mapID == 200 and parts == 1, "other zone: same session, the old zone's part closed")
handlers.UNIT_SPELLCAST_CHANNEL_STOP("player")
now, wall = now + 16 * 60, wall + 16 * 60; ticks[1]()
assert(ns.session == nil and archived == s and ns.RealSeconds(s) == 120, "forgotten: real time up to the last cast")
handlers.UNIT_SPELLCAST_CHANNEL_START("player")
assert(ns.session and ns.session ~= s and ns.session.segSince, "next cast with the mode still on: new session")
handlers.UNIT_SPELLCAST_CHANNEL_STOP("player")
ns.ClosePart, ns.ArchiveSession = nil, nil
-- the way: every second of fishing mode, without taxis, jumps and what lies between two continents
do
    ns.ArchiveSession = function(old) archived = old end
    ns.mode.on = true; ns.NewSession(); s = ns.session
    local function Go(x, y, seconds) px, py, now = x, y, now + (seconds or 1); ticks[2]() end
    Go(5000, 0); assert(s.walked == 0, "the first place"); Go(5003, 4); assert(s.walked == 5, "5 yards")
    Go(5103, 4); assert(s.walked == 5, "100 yards in a second: a jump"); Go(5103, 14); assert(s.walked == 15, "goes on from there"); Go(5133, 14); assert(s.walked == 15, "a ship"); Go(5103, 14, 0.5)
    Go(5203, 14, 10); assert(s.walked == 115, "100 in ten seconds: a long frame")
    continent = 0; Go(5203, 15); assert(s.walked == 115, "another continent"); taxi = true; Go(5203, 40); taxi = false; Go(5203, 60); Go(5203, 61); assert(s.walked == 116, "not the taxi")
    handlers.UNIT_SPELLCAST_CHANNEL_START("player"); handlers.UNIT_SPELLCAST_CHANNEL_STOP("player"); Go(5203, 71); assert(s.walked == 126 and s.walkedAtCast == 116, "as it was at the last cast")
    ns.StopReal(); Go(5203, 81); ns.StartReal(); Go(5203, 91); assert(s.walked == 136, "paused: not counted, but what comes after")
    local sum = ns.MovedSeconds(); Go(5203, 91); Go(5203, 91.5); assert(ns.MovedSeconds() == sum, "standing"); Go(5203, 98); assert(ns.MovedSeconds() == sum + 1, "a second on the way"); ns.mode.on = false; ns.StopReal(); Go(5203, 105); assert(ns.MovedSeconds() == sum + 2, "without fishing mode too"); ns.mode.on = true; ns.StartReal()
    wall = wall + 16 * 60; ticks[1](); assert(ns.session == nil and archived.walked == 116, "forgotten: up to the last cast")
    ns.ArchiveSession = nil
end
-- the walk before the first cast is noted once; a session from before this was measured has none
ns.NewSession(); s = ns.session; now = now + 45
handlers.UNIT_SPELLCAST_CHANNEL_START("player"); now = now + 20; handlers.UNIT_SPELLCAST_CHANNEL_STOP("player")
handlers.UNIT_SPELLCAST_CHANNEL_START("player"); assert(s.lead == 45, "45 s to the first cast: " .. tostring(s.lead))
s.lead = nil; handlers.UNIT_SPELLCAST_CHANNEL_START("player"); assert(s.lead == 0, "older session: no walk known")
handlers.UNIT_SPELLCAST_CHANNEL_STOP("player")

-- logout / reload
ns.mode.on = true; ns.NewSession(); s = ns.session; s.catches = 3
now = now + 120
handlers.PLAYER_LOGOUT()
assert(ns.char.session == s and s.segSince == nil and s.elapsed == 8 and s.pausedAt, "logout: the open gap moved into elapsed (8 s at most)")
wall = wall + 100
ns.session = nil
inits[1]()
assert(ns.session == s and ns.char.session == nil and s.catches == 3 and not s.segSince, "back within 5 min: restored, paused")
handlers.PLAYER_LOGOUT(); wall = wall + 6 * 60
ns.session = nil; inits[1]()
assert(ns.session == nil and ns.char.session == nil, "back after 6 min: not restored")
ns.session = nil; ns.char.session, ns.char.sessionSavedAt = "garbage", wall; inits[1]()
assert(ns.session == nil, "damaged data ignored")

-- fishing time = the seconds of every cast + each gap between casts up to 8 s
ns.session = nil; ns.mode.on = true; ns.NewSession(); s = ns.session
now = now + 3; handlers.UNIT_SPELLCAST_CHANNEL_START("player")
assert(ns.FishingTime(s) == 3 and ns.CastSeconds(s) == 0, "a gap of 3 s counts 3 s")
now = now + 20; assert(ns.FishingTime(s) == 23 and ns.CastSeconds(s) == 20, "a cast counts while it runs")
handlers.UNIT_SPELLCAST_CHANNEL_STOP("player")
assert(s.fishAtCast == 23, "the time at the end of the cast is noted")
now = now + 5; assert(ns.FishingTime(s) == 28, "the open gap counts live")
now = now + 100; assert(ns.FishingTime(s) == 31, "a long gap counts 8 s")
handlers.UNIT_SPELLCAST_CHANNEL_START("player"); now = now + 20; handlers.UNIT_SPELLCAST_CHANNEL_STOP("player")
assert(s.elapsed == 51 and s.cast == 40 and ns.FishingTime(s) == 51, "two casts: 3 + 20 + 8 + 20")
handlers.UNIT_SPELLCAST_CHANNEL_START("other"); now = now + 100
assert(ns.FishingTime(s) == 59, "someone else's cast changes nothing")
-- a cast whose end never came counts 30 s at most
handlers.UNIT_SPELLCAST_CHANNEL_START("player"); now = now + 500
assert(ns.FishingTime(s) == 89 and ns.CastSeconds(s) == 70, "30 s at most")
handlers.UNIT_SPELLCAST_CHANNEL_STOP("player")
assert(s.elapsed == 89 and s.cast == 70, "closed at 30 s")
-- no idle timer: a quiet session stays running, the time just stops growing after a gap
now = now + 900; ticks[1]()
assert(s.segSince and ns.FishingTime(s) == 97, "a break adds 8 s, not 900")
-- the clock stopped by hand or by the mode stays stopped
ns.StartClock(); ns.StopClock(); local was = ns.FishingTime(s); handlers.UNIT_SPELLCAST_CHANNEL_START("player")
assert(not s.segSince and ns.FishingTime(s) == was, "paused by hand: a cast does not resume")
handlers.UNIT_SPELLCAST_CHANNEL_STOP("player")
ns.mode.on = false; handlers.UNIT_SPELLCAST_CHANNEL_START("player")
assert(not s.segSince, "mode off: no resume")
handlers.UNIT_SPELLCAST_CHANNEL_STOP("player")
-- a mode switched off in the middle of a cast: the cast counts up to then
ns.mode.on = true; ns.StartClock(); handlers.UNIT_SPELLCAST_CHANNEL_START("player"); was = ns.FishingTime(s)
now = now + 12; ns.mode.on = false; ns.StopClock(); handlers.UNIT_SPELLCAST_CHANNEL_STOP("player")
assert(ns.FishingTime(s) == was + 12 and s.cast == 82, "the cast counted its 12 s")
-- marked as away: both clocks go back to the last cast and stand, the mode stays on; only a cast starts them again
local afk = false; UnitIsAFK = function() return afk end
local function Flag(on, unit) afk = on; handlers.PLAYER_FLAGS_CHANGED(unit or "player") end
ns.mode.on = true; ns.session = nil; ns.NewSession(); s = ns.session; now = now + 20
Flag(true, "party1"); assert(s.realSince, "somebody else"); Flag(true); now = now + 100
assert(ns.RealSeconds(s) == 0 and ns.FishingTime(s) == 0 and not s.segSince, "away before the first cast: nothing counts")
Flag(false); now = now + 5; assert(ns.RealSeconds(s) == 0 and not s.segSince, "back: not yet")
handlers.UNIT_SPELLCAST_CHANNEL_START("player"); now = now + 10
assert(ns.RealSeconds(s) == 10 and s.segKind == "cast" and not s.away, "the cast starts them")
Flag(true); assert(ns.RealSeconds(s) == 10 and ns.FishingTime(s) == 10, "away with the line out: the cast counts"); Flag(false)
handlers.UNIT_SPELLCAST_CHANNEL_STOP("player"); handlers.UNIT_SPELLCAST_CHANNEL_START("player"); now = now + 20; handlers.UNIT_SPELLCAST_CHANNEL_STOP("player")
now = now + 300; assert(ns.RealSeconds(s) == 330 and ns.FishingTime(s) == 38); Flag(true)
assert(ns.RealSeconds(s) == 30 and ns.FishingTime(s) == 30 and s.cast == 30, "away: back to the end of the last cast"); Flag(false)
handlers.UNIT_SPELLCAST_CHANNEL_START("player"); handlers.UNIT_SPELLCAST_CHANNEL_STOP("player")
-- gone for good: it ends as without the mark, counted up to the last cast; mode off while away: nothing starts it
now = now + 300; wall = wall + 300; Flag(true); wall = wall + 9 * 60; ns.ExpireSession(); assert(ns.session == s, "14 min: kept")
ns.mode.on = false; ns.StopClock(); ns.StopReal(); Flag(false); assert(not s.realSince, "mode off: stays off"); Flag(true); ns.mode.on = true
wall = wall + 2 * 60; ns.ExpireSession(); assert(ns.session == nil and s.real == 30, "16 min: ended at the last cast")
-- the picked legacy talents: nodes with a purchased rank, tree:node:rank:spell
assert(ns.LegacyTalents() == nil, "no traits API: nothing")
Constants = { LegacyConsts = { LEGACY_TREE_PROFESSIONS_ID = 1187, LEGACY_TREE_ADVENTURE_ID = 1188, LEGACY_TREE_PROGRESSION_ID = 1189 } }
C_Traits = {
    GetConfigIDByTreeID = function(tree) return tree * 10 end,
    GetTreeNodes = function(tree) return tree == 1188 and { 5, 6, 7 } or {} end,
    GetNodeInfo = function(config, node)
        if node == 5 then return { ranksPurchased = 2, activeEntry = { entryID = 50 } } end
        if node == 6 then return { ranksPurchased = 0 } end
        return { ranksPurchased = 1, activeEntry = { entryID = 70 } }
    end,
    GetEntryInfo = function(config, entry) return { definitionID = entry } end,
    GetDefinitionInfo = function(def) return { spellID = def * 100 } end,
}
assert(ns.LegacyTalents() == nil, "read again only after 30 s")
now = now + 30
assert(ns.LegacyTalents() == "1188:5:2:5000,1188:7:1:7000", "bought nodes only: " .. tostring(ns.LegacyTalents()))
assert(ns.LegacyRank(5000) == 2 and ns.LegacyRank(7000) == 1 and ns.LegacyRank(500) == 0 and ns.LegacyRank(1188) == 0, "rank by spell")
Constants, C_Traits = nil, nil
print("session tests ok")
