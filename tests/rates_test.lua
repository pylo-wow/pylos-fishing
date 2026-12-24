-- Offline check: Rates.lua (what pools and open water bring: the time of a catch, what was fished before, too little data).
local dir = arg[1]
local now, moved, fm_session = 1000, 0, nil
GetTime = function() return now end
local wall = 0; time = function() return wall end
local login
local price = { [1] = 100, [2] = 5000, [90] = 1 }
local fm; fm = { db = { fishRates = {}, zoneStats = {}, poolSpots = {}, journal = {} }, OnLogin = function(fn) login = fn end, extra = { Running = function(map, t, secs) return map == 9 and t + (secs or 0) >= 500 and t < 600 end }, poolMap = { Tournament = function(name) return name == "Tasty" end },
    worth = { Each = function(id) return price[id] or 0 end }, MapYards = function() return 1000, 1000 end,
    RunningSession = function() return fm_session end, FishingTime = function(s) return s.fished end, MovedSeconds = function() return moved end, SessionPools = function(e) return e.share end }
assert(loadfile(dir .. "/Rates.lua"))("PylosFishing", fm)
local rates, db = fm.rates, fm.db
local function eq(a, b, what) if type(b) == "number" and type(a) == "number" and math.abs(a - b) < 1e-6 then return end; if a ~= b then error((what or "") .. ": " .. tostring(a) .. " instead of " .. tostring(b), 2) end end
local function Catch(map, pool, new, id) rates.Count({ map = map, seconds = 10, items = { { id = id or 1, qty = 2 } }, newPool = new }, pool) end

-- fishing and the way since the catch before; the way to the pool goes to the pool
local open = function() return db.fishRates[7]["~open"] end
local function Go(seconds, moving, fishing) now, moved = now + seconds, moved + (moving or 0); if fm_session then fm_session.fished = fm_session.fished + (fishing or 0) end end
fm_session = { fished = 100, mapID = 7 }; local s = fm_session; fm.session = s
Catch(7); eq(open().secs, 10, "the first: its cast"); Go(30, 0, 30); Catch(7); eq(open().secs, 40, "two casts for one catch"); eq(open().items[1], 4, "pieces")
Go(500, 60, 20); Catch(7, "Wreck", true); Go(20, 0, 20); Catch(7, "Wreck")
local wreck = db.fishRates[7].Wreck
eq(wreck.secs, 100, "60 on the way, 40 of fishing; standing around is nothing"); eq(wreck.pools, 1, "one pool"); eq(wreck.n, 2, "two catches"); eq(s.poolSecs, 100, "the session's own"); eq(s.openSecs, 40)
Go(5, 5, 5); Catch(7, nil, true); eq(open().secs, 50, "never less than the cast"); eq(open().pools, 0, "open water is no pool"); Go(20, 15, 12); Catch(7); eq(open().secs, 70, "nor more than went by")
Go(900, 590, 10); Catch(7); eq(open().secs, 670, "a long search with a rest"); Go(900, 591, 10); Catch(7); eq(open().secs, 680, "a journey"); s.fished = 5; Go(9, 0, 0); Catch(7); eq(open().secs, 690, "the clock was set back")
Go(50, 50); Catch(8); eq(db.fishRates[8]["~open"].secs, 10, "nor a journey to another zone"); eq(s.openSecs, 690, "not of the session, it is somewhere else")
Go(40, 0, 40); rates.Skip({ map = 8, seconds = 10 }); Go(15, 0, 15); Catch(8); eq(db.fishRates[8]["~open"].secs, 25, "an unknown one takes its time along")
fm_session = nil; Go(15); Catch(8); eq(db.fishRates[8]["~open"].secs, 35, "without fishing mode: the cast"); Go(90, 30); Catch(8); eq(db.fishRates[8]["~open"].secs, 75, "and the way"); fm.session = nil

-- the tournament: nothing caught while it runs, and never its schools; the session is marked
fm_session = { fished = 0, mapID = 9 }; s = fm_session; fm.session = s; Catch(9); eq(s.contest, nil, "before it"); wall = 550; Go(100, 0, 100); Catch(9); Catch(9, "Oil", true); eq(s.contest, true, "it runs")
wall = 700; Go(30, 0, 30); Catch(9); eq(db.fishRates[9]["~open"].secs, 40, "its time is nobody's"); eq(db.fishRates[9].Oil, nil); s.contest = nil; Catch(9, "Tasty", true); eq(db.fishRates[9].Tasty, nil, "a school left over"); eq(s.contest, true)
s.contest, wall = nil, 550; rates.Skip({ map = 9 }); eq(s.contest, true, "not answered"); fm_session, fm.session, wall = nil, nil, 0

-- too little says nothing
db.fishRates = { [7] = { ["~open"] = { n = 100, secs = 1199, pools = 0, items = { [1] = 100 } }, Wreck = { n = 9, secs = 5000, pools = 9, items = { [1] = 9 } } } }
local o, p = rates.Zone(7); eq(o.perHour, nil, "19 minutes"); eq(p.perHour, nil, "nine pools"); eq(rates.Even(o, p), nil, "nothing to compare")
eq(rates.Zone(99), nil, "never fished"); eq(rates.Pool("Oil"), nil, "nor that pool")
-- rare finds, the tournament, from how many pools on
db.fishRates[7] = { ["~open"] = { n = 100, secs = 3600, pools = 0, items = { [1] = 100, [2] = 1 } },
    Wreck = { n = 30, secs = 1800, pools = 10, items = { [1] = 60, [90] = 1 } }, Oil = { n = 30, secs = 1800, pools = 10, items = { [1] = 40 } } }
db.fishRates[8] = { Wreck = { n = 10, secs = 600, pools = 5, items = { [1] = 150 } } }
o, p = rates.Zone(7)
eq(o.perHour, 15000, "open water"); eq(o.rarePerHour, 5000, "one in a hundred"); eq(o.sure, true); eq(p.pools, 20, "two kinds"); eq(p.perHour, 10001, "pools"); eq(math.floor(p.perPool), 500, "one of them")
eq(rates.Even(o, p), 30, "15000 of 500 each"); eq(rates.Pool("Wreck").pools, 15, "in all zones"); eq(rates.Pool("Wreck", 8).perHour, nil, "in one"); eq(rates.Pool("Wreck").sure, false, "40 minutes")

-- once: the catch log, one line per item, and the sessions outside of it
local function Line(at, map, x, id, pool, fields)
    local f = {}; for i = 1, fields or 56 do f[i] = "" end
    f[1], f[8], f[14], f[15], f[17], f[18] = at, map, x, 500, id, 1
    if #f == 56 then f[55] = pool or "" end
    return table.concat(f, "|")
end
db.fishRates = {}
db.catchLog = { Line(900000, 7, 500, 1, nil, 54), Line(1000000, 7, 500, 1), Line(1000000, 7, 500, 2), Line(1000030, 7, 500, 1), Line(1000130, 7, 600, 1, "Wreck"), Line(1000150, 7, 601, 1, "Wreck"),
    Line(1000200, 7, 700, 1, "Wreck"), Line(1002000, 7, 700, 1, "Wreck") }
db.zoneStats = { a = { mapID = 7, catches = 100 }, b = { mapID = "8", catches = 100 }, c = { catches = 9 } }
db.poolSpots = { [7] = { { n = 50 } }, [8] = { { n = 4 } } }
local function Session(id, map, more) local e = { id = id, mapID = map, real = 100, catches = 5, items = { [1] = 5 } }; for k, v in pairs(more or {}) do e[k] = v end; return e end
db.journal = { Session(5, 8), Session(6, 7), Session(1000100, 8), Session(2000000, 7, { share = 0.1 }), Session(2000001, 8, { share = 1 }), Session(2000002, 8, { real = false, seconds = 40 }), Session(3) }
login(); eq(db.fishRatesFilled, 2)
o, wreck = db.fishRates[7]["~open"], db.fishRates[7].Wreck
eq(db.journal[2].openCatches, nil, "the log knows no pools yet"); eq(db.journal[3].openCatches, nil, "another zone")
do -- each catch to the session it was made in
    local rows, kept = fm.db.journal, fm.db.fishRates; fm.db.journal = { Session(1000000, 7), Session(1000000, 8), Session(1000100, 7), Session(1009999, 7) }; fm.db.fishRatesFilled = true; login()
    local a, b, c, d = unpack(fm.db.journal); eq(a.openCatches, 2, "two catches, three items"); eq(a.poolCatches, nil); eq(b.openCatches, nil); eq(c.poolCatches, 4, "four at pools"); eq(c.contest, nil); eq(d.poolCatches, nil, "begun later"); fm.db.journal = rows
    local log = fm.db.catchLog; fm.db.catchLog = { Line(450, 9, 500, 1), Line(520, 9, 500, 1, "Oil"), Line(520, 9, 500, 2, "Oil"), Line(700, 9, 500, 1), Line(800, 9, 500, 1, "Tasty") }
    fm.db.journal = { Session(400, 9), Session(690, 9), Session(300, 9, { real = 250, share = 0 }) }; fm.db.fishRatesFilled = nil; login(); eq(fm.db.fishRates[9]["~open"].n, 2, "not while it ran"); eq(fm.db.fishRates[9].Oil or fm.db.fishRates[9].Tasty, nil); eq(fm.db.journal[1].contest, true); eq(fm.db.journal[2].contest, true, "its school")
    fm.db.catchLog = {}; fm.db.journal = { Session(300, 9, { real = 250, share = 0 }), Session(300, 9, { share = 0 }) }; fm.db.fishRatesFilled = nil; login(); eq(fm.db.fishRates[9]["~open"].n, 5, "a session into it does not count, the other does"); fm.db.catchLog, fm.db.fishRates, fm.db.journal = log, kept, rows
end
eq(o.n, 7, "two of the log, five of the open session"); eq(o.secs, 150, "20, 30 and the session"); eq(o.items[2], 1, "two items, one catch"); eq(wreck.n, 4); eq(wreck.pools, 3, "walked on; came back later"); eq(wreck.secs, 190, "100, 20, 50 and one after a break")
eq(db.fishRates[8]["~open"].n, 10, "a zone without pools: its sessions, but not those of the log or at pools"); eq(db.fishRates[8]["~open"].secs, 140, "real time, else fishing time")
fm.session = { catches = 3 }; login(); eq(o.n, 7, "once"); eq(fm.session.unsplit, true, "a session from before this was counted")
fm.session = { catches = 3, openSecs = 40 }; login(); eq(fm.session.unsplit, nil, "a reload later"); fm.session = { catches = 0 }; login(); eq(fm.session.unsplit, nil, "nothing caught yet")
print("rates tests ok")
