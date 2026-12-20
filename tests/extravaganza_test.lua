-- Offline check: Extravaganza.lua: weekly records, times to 40 fish and to the win, rare fish, the rebuild from the logs
local dir = arg[1]
local H = dofile(dir .. "/tests/harness.lua")
local fm = H.newFm()
local wall = 1797771550 -- a Sunday, 2026-12-20 (UTC)
time = function() return wall end
date = function(fmt, t) return os.date(fmt:sub(1, 1) == "!" and fmt or "!" .. fmt, t) end
fm.db = { extravaganza = {}, extraDone = {}, catchLog = {}, castLog = {} }
fm.ItemCount = function(id) return id == 19972 and 1 or 0 end
assert(loadfile(dir .. "/Extravaganza.lua"))("PylosFishing", fm)
local ex = fm.extra
local function eq(a, b, m) assert(a == b, m .. ": got " .. tostring(a) .. ", wanted " .. tostring(b)) end

-- the yell starts the week, fish are counted, the 40th is noted
H.emit(fm, "CHAT_MSG_MONSTER_YELL", "Let the Fishing Tournament... BEGIN!")
local w = ex.Week(wall)
eq(w.started, wall, "start yell")
H.emit(fm, "CHAT_MSG_MONSTER_YELL", "something else entirely")
for i = 1, 39 do wall = wall + 10; H.listen(fm, "CATCH", { { id = 19807, qty = 1 } }) end
eq(w.fish, 39, "39 fish"); eq(w.at40, nil, "not yet 40")
wall = wall + 10; H.listen(fm, "CATCH", { { id = 19807, qty = 1 }, { id = 19806, qty = 1 }, { id = 19808, qty = 1 } })
eq(w.fish, 40, "40 fish"); eq(w.rares[19806], 1, "rare counted"); eq(w.mace, 1, "mace counted")
local to40, toWin = ex.Spans(w)
eq(to40, 390, "390 s from the first fish to the 40th (server time not known)"); eq(toWin, nil, "not won yet")
H.listen(fm, "CATCH_MORE", { { id = 19807, qty = 2 } }); eq(w.fish, 42, "more of the same window")
H.listen(fm, "CATCH", { { id = 6358, qty = 1 } }); eq(w.fish, 42, "other fish ignored")

-- from 2 pm server time once the offset is measured: 13:59:40 UTC is 14:59:40 on a server one hour ahead
C_DateAndTime = { GetCurrentCalendarTime = function() return { hour = 14, minute = 0 } end }
GetServerTime = function() return 1797771600 + 30 end
ex.MeasureOffset(); eq(fm.db.serverOffset, 3600, "offset rounded to a quarter hour")
eq(ex.StartOf(1797771550 + 100), 1797771600, "2 pm of the server day"); eq(ex.Base(w), 1797771600, "base is 2 pm")
eq(select(1, ex.Spans(w)), 1797771550 + 400 - 1797771600, "time to 40 counted from 2 pm")
fm.db.serverOffset = nil

-- hand-in
wall = wall + 20
H.emit(fm, "QUEST_TURNED_IN", 8193)
eq(w.won, true, "won"); local _, win = ex.Spans(w); eq(win, wall - (1797771550 + 10), "time to the win, from the first fish")
H.emit(fm, "QUEST_TURNED_IN", 8224); eq(fm.db.extraDone[19806], true, "rare quest noted")
local rares = ex.Rares()
eq(rares[3].done, true, "queenfish done"); eq(rares[3].caught, 1, "queenfish caught"); eq(rares[2].done, true, "hat owned counts as done"); eq(rares[1].done, false, "racer not done")

-- a week without yell counts from the first fish; the weeks come newest first
wall = wall + 7 * 86400
H.listen(fm, "CATCH", { { id = 19807, qty = 1 } })
local w2 = ex.Week(wall)
eq(ex.Base(w2), wall, "first fish is the base"); eq(ex.Weeks()[1], w2, "newest first")

-- rebuilt once from the logs; the week with the pole is the won one
fm.db = { extravaganza = {}, extraDone = {}, extraBackfilled = false,
    catchLog = {}, castLog = {} }
local function catch(t, id, qty) local f = {}; for i = 1, 18 do f[i] = "" end; f[1], f[17], f[18] = t, id, qty; return table.concat(f, "|") end
local function cast(t, pole) local f = {}; for i = 1, 18 do f[i] = "" end; f[1], f[18] = t, pole; return table.concat(f, "|") end
local t0 = 1797771550
for i = 1, 40 do fm.db.catchLog[#fm.db.catchLog + 1] = catch(t0 + i * 30, 19807, 1) end
fm.db.catchLog[#fm.db.catchLog + 1] = catch(t0 - 7 * 86400, 19807, 3)
fm.db.catchLog[#fm.db.catchLog + 1] = catch(t0, 6358, 1)
fm.db.castLog = { cast(t0 - 100, 6256), cast(t0 + 1500, 19970), cast(t0 + 9000, 19970) }
ex.Backfill()
local weeks = ex.Weeks()
eq(#weeks, 2, "two weeks rebuilt"); eq(weeks[1].fish, 40, "40 fish"); eq(weeks[1].won, true, "won from the pole"); eq(weeks[1].wonAbout, true, "time only about")
eq(weeks[2].fish, 3, "older week"); eq(weeks[2].won, nil, "older week not won")
local _, toWin2 = ex.Spans(weeks[1]); eq(toWin2, 1500 - 30, "about 1470 s from the first fish")
ex.Backfill(); eq(weeks[1].fish, 40, "rebuilt only once")
print("extravaganza ok")

-- the coin: a purchase that costs it is noted for the latest event of the week
local sunday = fm.db.extravaganza["2026-12-20"]
wall = sunday.time + 3 * 86400 -- Wednesday after it
GetMerchantItemCostInfo = function(i) return 1 end
GetMerchantItemCostItem = function(i, k) return "icon", 1, "|cff0070dd|Hitem:274026::::|h[Extravagant Extravaganza Coin]|h|r" end
GetMerchantItemLink = function(i) return "|cff0070dd|Hitem:19979::::|h[Hook of the Master Angler]|h|r" end
ex.Purchase(3, 1)
eq(sunday.bought and sunday.bought[19979], 1, "the Hook was bought with the coin this week")
GetMerchantItemCostItem = function(i, k) return "icon", 5, "|Hitem:6358::::|h[Oily Blackmouth]|h" end
ex.Purchase(4, 1)
eq(sunday.bought[19979], 1, "a purchase paid with something else is not noted"); eq(next(sunday.bought, 19979), nil, "only the coin purchase")
H.emit(fm, "QUEST_TURNED_IN", 8224)
eq(sunday.bought[19971], 1, "the first hand-in of a rare fish notes its reward"); eq(fm.db.extraDone[19806], true, "and marks the fish")
H.emit(fm, "QUEST_TURNED_IN", 8224)
eq(sunday.bought[19971], 1, "a second hand-in of the same fish adds nothing")
print("coin ok")
-- the week is the server's day: a US server (UTC-8) seen from a PC whose date is already Monday
fm.db.serverOffset = -8 * 3600
local monday = math.floor(1797771550 / 86400) * 86400 + 86400 + 1800 -- Monday 00:30 UTC
eq(ex.Week(monday).day, os.date("!%Y-%m-%d", monday - 86400), "still Sunday on the server")
