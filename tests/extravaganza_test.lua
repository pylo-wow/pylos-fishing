-- Offline check: Extravaganza.lua: weekly records, times to 40 fish and to the win, rare fish
local dir = arg[1]
local H = dofile(dir .. "/tests/harness.lua")
local fm = H.newFm()
local wall = 1797771550 -- a Sunday, 2026-12-20 (UTC)
time = function() return wall end
date = function(fmt, t) return os.date(fmt:sub(1, 1) == "!" and fmt or "!" .. fmt, t) end
fm.db = { extravaganza = {}, extraDone = {} }
fm.ItemCount = function(id) return id == 19972 and 1 or 0 end
assert(loadfile(dir .. "/Extravaganza.lua"))("PylosFishing", fm)
local ex = fm.extra
fm.LinkID = function(link) return tonumber(link:match("item:(%d+)")) end
local function eq(a, b, m) assert(a == b, m .. ": got " .. tostring(a) .. ", wanted " .. tostring(b)) end

-- fish are counted, the 40th is noted
local w = ex.Week(wall)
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

print("extravaganza ok")

-- the coin: a purchase that costs it is noted for the latest event of the week
fm.db.extravaganza["2026-12-27"] = nil
local sunday = fm.db.extravaganza["2026-12-20"]; sunday.bought, fm.db.extraDone = nil, {}
wall = sunday.time + 3 * 86400 -- Wednesday after it
GetMerchantItemCostInfo = function(i) return 1 end
GetMerchantItemCostItem = function(i, k) return "icon", 1, "|cff0070dd|Hitem:274026::::|h[Extravagant Extravaganza Coin]|h|r" end
GetMerchantItemLink = function(i) return "|cff0070dd|Hitem:19979::::|h[Hook of the Master Angler]|h|r" end
local hooks = 0
fm.ItemCount = function(id) return id == 19979 and hooks or 0 end
ex.Purchase(3); H.advance(3)
eq(sunday.bought, nil, "the bags were full: nothing bought")
ex.Purchase(3); ex.Purchase(3); hooks = 1; H.advance(3) -- clicked twice, one coin
eq(sunday.bought and sunday.bought[19979], 1, "the Hook was bought with the coin this week")
GetMerchantItemCostItem = function(i, k) return "icon", 5, "|Hitem:6358::::|h[Oily Blackmouth]|h" end
ex.Purchase(4); hooks = 2; H.advance(3)
eq(sunday.bought[19979], 1, "a purchase paid with something else is not noted"); eq(next(sunday.bought, 19979), nil, "only the coin purchase")
H.emit(fm, "QUEST_TURNED_IN", 8224)
eq(sunday.bought[19971], 1, "the first hand-in of a rare fish notes its reward"); eq(fm.db.extraDone[19806], true, "and marks the fish")
H.emit(fm, "QUEST_TURNED_IN", 8224)
eq(sunday.bought[19971], 1, "a second hand-in of the same fish adds nothing")
print("coin ok")
-- the week is the server's day: a US server (UTC-8) seen from a PC whose date is already Monday
fm.db.serverOffset = -8 * 3600
local sun = ex.StartOf(1797771550); eq(ex.Day(sun, "%w"), "0", "a Sunday")
eq(ex.Running(1434, sun - 1) or ex.Running(1434, sun + 7200) or ex.Running(1, sun) or ex.Running(1434, sun + 86400 + 60) or ex.Running(1434, sun - 600, 599), false, "before, after, elsewhere, on Monday")
eq(ex.Running(1434, sun) and ex.Running(1434, sun + 7199) and ex.Running(1434, sun - 600, 600), true, "two hours; a session that goes into it")
local monday = math.floor(1797771550 / 86400) * 86400 + 86400 + 1800 -- Monday 00:30 UTC
eq(ex.Week(monday).day, os.date("!%Y-%m-%d", monday - 86400), "still Sunday on the server")
