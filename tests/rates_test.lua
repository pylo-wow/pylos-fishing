-- Offline check: Rates.lua (what pools and open water bring: the time of a catch, what was fished before, too little data).
local dir = arg[1]
local now = 1000
GetTime = function() return now end
local login
local price = { [1] = 100, [2] = 5000, [90] = 1 }
local fm = { db = { fishRates = {}, zoneStats = {}, poolSpots = {}, journal = {} }, OnLogin = function(fn) login = fn end, extra = { TASTY = 90 },
    worth = { Each = function(id) return price[id] or 0 end }, MapYards = function() return 1000, 1000 end,
    RealSeconds = function(s) return s.clock end, SessionPools = function(e) return e.share end }
assert(loadfile(dir .. "/Rates.lua"))("PylosFishing", fm)
local rates, db = fm.rates, fm.db
local function eq(a, b, what) if type(b) == "number" and type(a) == "number" and math.abs(a - b) < 1e-6 then return end; if a ~= b then error((what or "") .. ": " .. tostring(a) .. " instead of " .. tostring(b), 2) end end
local function Catch(map, pool, new, id) rates.Count({ map = map, seconds = 10, items = { { id = id or 1, qty = 2 } }, newPool = new }, pool) end

-- the time since the catch before, the way to the pool goes to the pool
local open = function() return db.fishRates[7]["~open"] end
Catch(7); eq(open().secs, 10, "the first: its cast"); now = now + 30; Catch(7); eq(open().secs, 40, "since the one before"); eq(open().items[1], 4, "pieces")
now = now + 200; Catch(7, "Wreck", true); now = now + 20; Catch(7, "Wreck")
local wreck = db.fishRates[7].Wreck
eq(wreck.secs, 220, "with the way"); eq(wreck.pools, 1, "one pool"); eq(wreck.n, 2, "two catches")
now = now + 5; Catch(7, nil, true); eq(open().secs, 50, "never less than the cast"); eq(open().pools, 0, "open water is no pool")
now = now + 601; Catch(7); eq(open().secs, 60, "a break is no way"); now = now + 50; Catch(8); eq(db.fishRates[8]["~open"].secs, 10, "nor a journey to another zone")
now = now + 40; rates.Skip({ map = 8, seconds = 10 }); now = now + 15; Catch(8); eq(db.fishRates[8]["~open"].secs, 25, "an unknown one takes its time along")
-- the clock of the session stands while the player is away
local s = { clock = 500, realSince = 1, mapID = 8 }; fm.session = s
Catch(8); now, s.clock = now + 400, 530; Catch(8); eq(db.fishRates[8]["~open"].secs, 65, "30 of the 400 seconds"); eq(s.openSecs, 40, "the session's own"); s.clock = 510; Catch(8); eq(s.openSecs, 50, "set back")
now, s.clock = now + 60, 570; Catch(9, "Wreck", true); eq(s.poolSecs, nil, "another zone than the session's"); fm.session = nil

-- too little says nothing
db.fishRates = { [7] = { ["~open"] = { n = 100, secs = 1199, pools = 0, items = { [1] = 100 } }, Wreck = { n = 9, secs = 5000, pools = 9, items = { [1] = 9 } } } }
local o, p = rates.Zone(7); eq(o.perHour, nil, "19 minutes"); eq(p.perHour, nil, "nine pools"); eq(rates.Even(o, p), nil, "nothing to compare")
eq(rates.Zone(99), nil, "never fished"); eq(rates.Pool("Oil"), nil, "nor that pool")
-- rare finds, the tournament, from how many pools on
db.fishRates[7] = { ["~open"] = { n = 100, secs = 3600, pools = 0, items = { [1] = 100, [2] = 1 } }, Tasty = { n = 50, secs = 9000, pools = 20, items = { [90] = 50 } },
    Wreck = { n = 30, secs = 1800, pools = 10, items = { [1] = 60, [90] = 1 } }, Oil = { n = 30, secs = 1800, pools = 10, items = { [1] = 40 } } }
db.fishRates[8] = { Wreck = { n = 10, secs = 600, pools = 5, items = { [1] = 150 } } }
o, p = rates.Zone(7)
eq(o.perHour, 15000, "open water"); eq(o.rarePerHour, 5000, "one in a hundred"); eq(o.sure, true); eq(p.pools, 20, "without the tournament"); eq(p.perHour, 10001, "pools"); eq(math.floor(p.perPool), 500, "one of them")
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
login()
o, wreck = db.fishRates[7]["~open"], db.fishRates[7].Wreck
eq(o.n, 7, "two of the log, five of the open session"); eq(o.secs, 150, "20, 30 and the session"); eq(o.items[2], 1, "two items, one catch"); eq(wreck.n, 4); eq(wreck.pools, 3, "walked on; came back later"); eq(wreck.secs, 190, "100, 20, 50 and one after a break")
eq(db.fishRates[8]["~open"].n, 10, "a zone without pools: its sessions, but not those of the log or at pools"); eq(db.fishRates[8]["~open"].secs, 140, "real time, else fishing time")
fm.session = { catches = 3 }; login(); eq(o.n, 7, "once"); eq(fm.session.unsplit, true, "a session from before this was counted")
fm.session = { catches = 3, openSecs = 40 }; login(); eq(fm.session.unsplit, nil, "a reload later"); fm.session = { catches = 0 }; login(); eq(fm.session.unsplit, nil, "nothing caught yet")
print("rates tests ok")
