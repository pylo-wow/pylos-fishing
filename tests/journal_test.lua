-- Offline check: Journal.lua (archiving sessions, averages) and the hooks in Session.lua; the window: book_test.lua
local dir = arg[1]
local Frame = dofile(dir .. "/tests/frame_stub.lua")()
local now, wall, combat = 1000, 5000, false
GetTime = function() return now end
time = function() return wall end
date = function() return "09.12 14:00" end
InCombatLockdown = function() return combat end
GameTooltip = Frame("tip")
local map, mapName = 100, "Tanaris"
local handlers, ticks, inits, listens = {}, {}, {}, {}
local ns = { boxes = {}, poolMap = { Tournament = function(name) return name == "School of Tastyfish" end },
    line = { IsOut = function() return true end }, mode = { on = false },
    worth = { Spend = function() end, Spent = function() return 0 end, Session = function(s) return s.value or 0 end, Sum = function(items) local t = 0 for _, n in pairs(items) do t = t + n end return t end },
    char = {}, db = { journal = {}, sessionGapMin = 15 },
    Whereabouts = function() return map, mapName end,
    On = function(ev, fn) handlers[ev] = fn end,
    OnTick = function(fn) ticks[#ticks + 1] = fn end,
    OnInit = function(fn) inits[#inits + 1] = fn end,
    Redraw = function() end, 
    SkillsBackground = function() end, StretchArt = function() end, ShortMoney = function(c) return c .. "c" end,
    Duration = function(sec) return math.floor(sec) .. "s" end,
    OnLogin = function() end, Listen = function(name, fn) listens[name] = fn end, MapYards = function() return 1000, 1000 end, data = { RARE = {}, FISH = { 10, 99 }, IS_FISH = { [10] = true, [99] = true }, CAMP_BUFF_IDS = { [1280341] = true, [1280342] = true } },
    ItemName = function(id) return "item" .. id end, ItemIcon = function(id) return "icon" .. id end, ItemCount = function() return 3 end,
}
assert(loadfile(dir .. "/Locale.lua"))("PylosFishing", ns)
assert(loadfile(dir .. "/Session.lua"))("PylosFishing", ns)
assert(loadfile(dir .. "/Cards.lua"))("PylosFishing", ns)
local skillDrawn = 0
ns.check = { Build = function() end, Draw = function() skillDrawn = skillDrawn + 1 end }
ns.OnLogin = ns.OnLogin or function() end
assert(loadfile(dir .. "/CatchMap.lua"))("PylosFishing", ns)
assert(loadfile(dir .. "/Waters.lua"))("PylosFishing", ns)
assert(loadfile(dir .. "/WaterMap.lua"))("PylosFishing", ns)
ns.DrawPoolPins = function() end -- PoolMap.lua
assert(loadfile(dir .. "/Journal.lua"))("PylosFishing", ns)
local db = ns.db

-- sessions go into the journal when they end; an empty one does not
ns.mode.on = true; ns.NewSession()
local s = ns.session
assert(s.zone == "Tanaris" and s.mapID == 100, "session knows its zone name")
ns.NewSession()
assert(#db.journal == 0, "nothing cast or caught: not worth a line")
s = ns.session
s.casts, s.catches, s.value, s.items = 10, 4, 400, { [1] = 3 }
s.elapsed, s.segSince = 600, nil -- as if 600 s of casts had been measured
ns.NewSession() -- "new session": the old one is saved
assert(#db.journal == 1, "saved")
local e = db.journal[1]
assert(e.zone == "Tanaris" and e.seconds == 600 and e.casts == 10 and e.catches == 4 and e.value == 400 and e.items[1] == 3, "numbers kept")
s = ns.session
s.casts, s.catches, s.value, s.items = 20, 8, 1200, {}
s.elapsed, s.segSince = 1200, nil -- 1200 s of casts measured
mapName, map = "Feralas", 200
ns.StopClock(); ns.StopReal(); wall = wall + 31 * 60
assert(ns.ExpireSession() and ns.session == nil and #db.journal == 2, "expired by a long pause: saved")
assert(db.journal[2].zone == "Tanaris" and db.journal[2].seconds == 1200, "zone of the start, not of the end")

-- averages: per hour of session time
local function ZoneTotals(id) for _, z in ipairs(ns.JournalZones()) do if z.mapID == id then return z end end return { n = 0 } end
local t = ZoneTotals(100)
assert(t.n == 2 and t.seconds == 1800 and t.value == 1600 and math.abs(t.goldPerHour - 3200) < 1e-6, "total gold per hour: 1600 in 1800 s")
assert(ZoneTotals(100).n == 2 and ZoneTotals(999).n == 0, "per zone")
db.journal[1].seconds, db.journal[2].seconds = 100, 100

-- the running session counts in the averages and tops the list
ns.NewSession(); ns.session.casts, ns.session.catches, ns.session.value = 5, 2, 100
now = now + 400
assert(ZoneTotals(200).n == 1, "running session counts for its zone")

-- two zones in one session: one line each, the walk belongs to the zone it led to
do
    local keep, running = db.journal, ns.session
    db.journal, ns.session = {}, nil
    map, mapName = 100, "Tanaris"; ns.mode.on = true; ns.NewSession()
    local z = ns.session
    z.casts, z.catches, z.value, z.items = 10, 4, 400, { [1] = 3 }
    z.elapsed, z.segSince = 250, nil; z.segSince, z.segKind = now, "gap" -- 250 s of fishing, then the last cast ended
    now = now + 300; z.realAtCast, z.fishAtCast, z.walkedAtCast, z.walked = ns.RealSeconds(z), 250, 70, 90
    now = now + 100; ns.ClosePart(z) -- the gap since the last cast (8 s) is not part of the first zone
    z.mapID, z.zone, z.walked = 200, "Feralas", 150
    z.casts, z.catches, z.value, z.items = 15, 6, 700, { [1] = 3, [2] = 2 }
    now = now + 200
    assert(ZoneTotals(100).value == 400 and ZoneTotals(200).value == 300, "running: split by zone")
    z.value = 300 -- prices fell: the whole session is now worth less than the closed part was
    assert(ZoneTotals(200).value == 0, "the part is worth nothing, not less")
    z.value = 700
    ns.NewSession()
    local a, b = db.journal[1], db.journal[2]
    assert(#db.journal == 2 and a.zone == "Tanaris" and a.real == 300 and a.seconds == 250 and a.casts == 10 and a.items[1] == 3, "first zone")
    assert(b.zone == "Feralas" and b.real == 300 and b.casts == 5 and b.value == 300 and b.items[1] == nil and b.items[2] == 2,
        "second zone, with the walk there")
    assert(a.walked == 70 and b.walked == 80, "the way too")
    db.journal, ns.session = keep, running
    map, mapName = 200, "Feralas"
end

-- gold per hour of real time over several sessions: all values over all times
do
    local keep, running = db.journal, ns.session
    db.journal = { { mapID = 300, seconds = 300, real = 600, casts = 1, catches = 1, value = 100 }, { mapID = 300, seconds = 300, real = 1200, casts = 1, catches = 1, value = 500 } }
    ns.session = nil
    assert(math.abs(ZoneTotals(300).goldPerHour - 1200) < 1e-6, "600 in 1800 s: " .. ZoneTotals(300).goldPerHour)
    db.journal, ns.session = keep, running
end

-- the tournament: its session is not rated, the part in the next zone is; its schools are no pools
do
    local s = { mapID = 1434, contest = true, casts = 20, catches = 20, items = {}, poolSecs = 60, openSecs = 60, places = { { poolCatches = 20 } } }
    ns.ClosePart(s); assert(ns.SessionPools(s.parts[1]) == nil and s.parts[1].contest and not s.contest, "no share, and over with the zone")
    assert(ns.SessionPools({ catches = 20, poolCatches = 5, openCatches = 15 }) == 0.25, "an old session: from its log")
    local spots, is = db.poolSpots, ns.IsPoolName; ns.IsPoolName = function() return true end; ns.rates = ns.rates or { Pool = function() end }
    db.poolSpots = { [1434] = { { name = "School of Tastyfish", n = 9, visits = 3 }, { name = "Oil", n = 9, visits = 3 } } }
    local pools = ns.JournalPools(); assert(#pools == 1 and pools[1].name == "Oil", "without the tournament"); db.poolSpots, ns.IsPoolName = spots, is
end

-- a session just begun does not replace the rate of the history
do
    local keep, running = db.journal, ns.session
    db.journal = { { mapID = 300, seconds = 3600, casts = 1, catches = 1, value = 3600 } }
    ns.session = { mapID = 300, casts = 1, catches = 1, items = {}, value = 500, elapsed = 0, real = 90 }
    assert(ZoneTotals(300).goldPerHour == 4100, "90 s of real time: still the fishing-time rate")
    db.journal, ns.session = keep, running
end

-- a session from before the zone name was stored: the name comes from its map id
C_Map = { GetMapInfo = function(id) return { name = "Zone" .. id } end }
local before = #db.journal
ns.ArchiveSession({ id = 1, mapID = 77, casts = 1, catches = 0, items = {}, elapsed = 1 })
assert(db.journal[#db.journal].zone == "Zone77", "zone name from the map id")
C_Map = nil

-- the cap on saved sessions
for i = 1, 600 do ns.ArchiveSession({ id = i, casts = 1, catches = 0, items = {}, elapsed = 1 }) end
assert(#db.journal == 500, "oldest sessions dropped: " .. #db.journal)

db.journal = {}
ns.session = nil
local function Entry(zone, map, seconds, items) return { id = 1, date = "01.01 10:00", zone = zone, mapID = map, seconds = seconds, casts = 10, catches = 5, escapes = 0, value = 100, items = items } end
db.journal = { Entry("Tanaris", 1, 3600, { [10] = 30, [11] = 6 }), Entry("Feralas", 2, 1800, { [10] = 30 }), Entry("Tanaris", 1, 3600, { [10] = 10 }) }
local zones = ns.JournalZones()
assert(#zones == 2 and zones[1].name == "Tanaris" and zones[1].n == 2 and zones[1].seconds == 7200, "zones: one entry each, longest fished first")
db.journal = { Entry("Tanaris", 1, 3600, { [10] = 30 }) }
-- a container: what was in it and how likely
db.containerHits = { [11] = { opens = 4, [500] = 3, [501] = 1 } }
db.boxContents = { [11] = { opened = 6, [500] = 9, [501] = 1, [502] = 3 } }
ns.boxes.Is = function(id) return id == 11 end
local inside = ns.ContainerContents(11)
assert(inside.opens == 4 and #inside.list == 3, "three items seen in it")
assert(inside.list[1].id == 500 and inside.list[1].text:find("^75%.0%%, about 1.5 each time"), "likeliest first: 3 of 4 openings, avg 1.5 per old opening: " .. inside.list[1].text)
assert(inside.list[2].id == 501 and inside.list[2].text == "25.0%", "chance only")
assert(inside.list[3].id == 502 and inside.list[3].text:find("per opening"), "from before the chances were counted: average only")
-- camp buffs: counted cast by cast
db.campFishing = {}
ns.CountCamp(1, { 1280341 }, true, { { id = 11, qty = 1 } })
ns.CountCamp(1, { 1280341, 5 }, false, {})
assert(db.campFishing[1280341][1].casts == 2 and db.campFishing[1280341][1].catches == 1 and not db.campFishing[5], "uncommon: casts and catches")

-- a session archived at a later login keeps the value taken at logout
db.journal = {}
ns.ArchiveSession({ id = 9, date = "01.01", mapID = 1, casts = 1, catches = 1, items = {}, value = 0, savedValue = 700 })
assert(db.journal[1].value == 700, "value from the logout")
-- the last 100 casts: old getaways drop out, a cancelled cast does not count, a zone has all its sub-zones
db.subFishing, db.zoneStats = {}, { ["7"] = {} }
for _ = 1, 20 do ns.CountSubZone(7, "Port", "escape", {}) end
local away, of = ns.RecentEscapes(db.subFishing[7].Port); assert(away == 20 and of == 20, "fewer than 100 yet")
ns.CountSubZone(7, "Port", "cancelled", {})
for _ = 1, 45 do ns.CountSubZone(7, "Port", "catch", {}); ns.CountSubZone(7, "Bay", "missed", {}) end
away, of = ns.RecentEscapes(db.zoneStats["7"]); assert(away == 10 and of == 100, "ten of them are older than 100 casts")
away, of = ns.RecentEscapes(db.subFishing[7].Port); assert(away == 20 and of == 65, "the sub-zone has its own")
away, of = ns.RecentEscapes(nil); assert(away == 0 and of == 0, "none yet")
ns.worth.Claim = function() end
-- where a session fished: casts by place, the catch once, from a pool or not as soon as that is known
db.journal, ns.session, ns.mode.on, map, mapName = {}, nil, true, 100, "Tanaris"; ns.NewSession(); s = ns.session
local function Cast(x, y, again)
    if not again then handlers.UNIT_SPELLCAST_CHANNEL_START("player"); s.casts = s.casts + 1 end
    local cast = { ctx = { map = map, x = x, y = y, items = { { id = 10, qty = 2 } } } }
    listens.LINE_OUT(cast, again); return cast.ctx
end
local a, b, c = Cast(0.5, 0.5), Cast(0.51, 0.5), Cast(0.6, 0.5)
assert(#s.places == 2 and s.places[1].casts == 2 and s.places[2].casts == 1, "10 yards further is the same place, 90 are not")
ns.CountPlace(a); assert(s.places[1].items[10] == 2, "not known yet")
ns.CountPlace(a, false); assert(not s.places[1].items[10] and s.places[1].open[10] == 2, "open water, moved over")
ns.CountPlace(b, "Eel Swarm"); assert(not s.places[1].pools, "not before the cast is finished"); ns.CountPlace(b); assert(s.places[1].pools["Eel Swarm"][10] == 2 and not s.places[1].items[10], "a pool")
Cast(0.5, 0.5, true); assert(s.places[1].casts == 2, "a reload during a cast does not count it again"); Cast(nil, nil); Cast(0, 0); assert(#s.places == 2, "no place known")
map, mapName = 200, "Feralas"; local d = Cast(0.6, 0.5); assert(#s.places == 1 and #s.parts[1].places == 2, "each zone has its own")
ns.CountPlace(c); ns.CountPlace(c, false); assert(s.parts[1].places[2].open[10] == 2, "a late catch goes to the old zone")
ns.StopClock(); listens.LINE_OUT({ ctx = { map = 200, x = 0.6, y = 0.5 } }); assert(s.places[1].casts == 1, "a paused session does not count")
ns.NewSession(); ns.CountPlace(d); ns.CountPlace(d, "Eel Swarm"); assert(db.journal[2].places[1].pools["Eel Swarm"][10] == 2, "answered after the session ended"); assert(not ns.session.places, "the next one begins without")
-- where it was attacked: in fishing mode, near ones counted together, each zone and session its own; also while away
do
    local px, py = 0.5, 0.5
    ns.MapPosition = function() return px, py end
    ns.NewSession(); s = ns.session; local fight = handlers.PLAYER_REGEN_DISABLED
    fight(); px = 0.51; fight(); px = 0.7; ns.StopClock(); fight()
    assert(#s.attacks == 2 and s.attacks[1].n == 2 and s.attacks[2].n == 1, "two places")
    ns.mode.on = false; fight(); ns.mode.on = true; px = nil; fight(); assert(#s.attacks == 2 and s.attacks[2].n == 1, "not without the mode or a place")
    px, map = 0.1, 100; fight(); assert(#s.attacks == 2, "another zone, nothing cast there yet")
    s.casts = 5; ns.ClosePart(s); assert(not s.attacks and #s.parts[1].attacks == 2, "stay with their zone"); map = 200
    ns.session = nil; fight(); ns.NewSession()
end
-- the share at pools: by the time, by the catches where the time was not kept; too few known say nothing
assert(db.journal[2].places[1].poolCatches == 1 and not db.journal[2].places[1].openCatches and db.journal[1].places[1].openCatches == 1, "each catch counted once")
local function Share(pool, open, catches, secs) return (ns.SessionPools({ catches = catches or pool + open, poolSecs = secs, openSecs = secs and 600, places = { { poolCatches = pool }, { openCatches = open } } })) end
assert(Share(8, 2) == 0.8 and Share(0, 12) == 0 and Share(8, 2, 10, 200) == 0.25, "the time goes first")
assert(Share(9, 0) == nil and Share(10, 0, 21) == nil and Share(10, 0, 20) == 1 and ns.SessionPools({ catches = 50 }) == nil, "too little known")
do
    local pool, open = ns.SessionSplit({ poolSecs = 600, openSecs = 200, places = { { poolCatches = 3, openCatches = 1, pools = { Eel = { [10] = 40 }, Oil = { [11] = 10 } }, open = { [10] = 5 } }, { poolCatches = 2 } } })
    assert(pool.n == 5 and pool.perHour == 300 and open.n == 1 and not open.perHour, "both apart, no rate for three minutes")
    s = ns.session; s.poolSecs = 90; ns.ClosePart(s); s.poolSecs, s.openSecs, s.casts = 150, 30, (s.casts or 0) + 1
    assert(s.parts[1].poolSecs == 90 and ns.JournalEntries()[1].poolSecs == 60 and ns.JournalEntries()[1].openSecs == 30, "each zone its own time"); s.unsplit = true; assert(not ns.JournalEntries()[1].poolSecs and not ns.JournalEntries()[1].openSecs, "not of a session begun before"); s.unsplit = nil; s.parts, s.poolSecs, s.openSecs, s.casts = nil, nil, nil, s.casts - 1
end
-- what came out of containers: each zone has its own
s = ns.session; s.casts, s.opened, s.openedN, s.openedCopper = 1, { [11] = { [500] = 2 } }, { [11] = 1 }, { [11] = 30 }
map, mapName = 100, "Tanaris"; Cast(0.5, 0.5); s.opened[11][500], s.opened[11][501], s.openedN[11], s.openedCopper[11] = 5, 1, 3, 40
local o = s.parts[1].opened[11]; assert(o.n == 1 and o.copper == 30 and o.items[500] == 2, "the first zone keeps its opening")
o = ns.JournalEntries()[1].opened[11]; assert(o.n == 2 and o.copper == 10 and o.items[500] == 3 and o.items[501] == 1, "the rest is the second one's"); assert(s.opened[11][500] == 5, "the session itself is not touched")
print("journal tests ok")
