local dir = arg[1]
local now, vendor, sales = 100, {}, { Auctionator = {}, TSM = {} }
local calls = { auctionator = 0, tsm = 0 }
local active, session = nil, nil
local fm = {
    db = { catchStep2 = 4, catchStep3 = 15, catchStep4 = 60, boxStep2 = 1, boxStep3 = 2, boxStep4 = 4 }, data = { FREE = { [77] = true }, RARE = { [88] = true } },
    VendorPrice = function(id) return vendor[id] end,
    RunningSession = function() return active end,
    RealSeconds = function(s) return s.real end, FishingTime = function(s) return s.fish end,
}
GetTime = function() return now end
local tsmExpr, login
fm.OnLogin = function(fn) login = fn end
assert(loadfile(dir .. "/Worth.lua"))("PylosFishing", fm)
local worth = fm.worth
local function is(a, b, msg) assert(a == b, msg .. " (got " .. tostring(a) .. ", wanted " .. tostring(b) .. ")") end

-- what one is worth: the average when caught, else the price now; a container what is in it, on average of its openings
fm.boxes = { Is = function(id) return id == 50 or id == 51 end }
local day = 20000
time = function() return day * 86400 + 5 end
fm.db.catchPrices = { [60] = { n = 4, sum = 400 }, [63] = { n = 1, sum = 9 } } -- of an old version, without days
is(worth.Average(60), nil, "without a date it does not count"); fm.db.catchValues = {}; login(); is(next(fm.db.catchPrices), nil, "and goes at the login")
worth.Note(60, 1, 40); day = day + 1; worth.Note(60, 2, 130); worth.Note(60, 1, 100); local each, n = worth.Average(60); is(each, 100, "pieces over the days"); is(n, 4, "how many")
day = day + 12; is(worth.Average(60), 100, "the 14th day still counts"); day = day + 1; is(worth.Average(60), 120, "the first day is out"); login()
is(fm.db.catchPrices[60][20000], nil, "thrown away"); is(fm.db.catchPrices[60][20001][1], 3, "the newer one stays"); day = day + 1; is(worth.Average(60), nil, "all too old: none")
login(); is(next(fm.db.catchPrices), nil, "empty"); worth.Note(60, 1, 100); vendor[60], vendor[61], vendor[50] = 1, 30, 9
fm.db.boxContents = { [50] = { opened = 4, copper = 200, [60] = 2, [61] = 10 }, [51] = { opened = 2, [62] = 1 } }
is(worth.Usual(60), 100, "average when caught"); is(worth.Usual(61), 30, "none: the price now"); is(worth.Usual(62), nil, "nothing known")
is(worth.PerOpening(50), 125.5, "coins, 2 at 1 (the price now), 10 at 30, by 4"); is(worth.Usual(50), 125.5, "not its vendor price"); is(worth.PerOpening(51), nil, "nothing in it has a price"); is(worth.PerOpening(60), nil, "never opened")
fm.db.catchPrices, fm.db.boxContents, vendor[60], vendor[61], vendor[50] = nil, nil, nil, nil, nil; worth.Reset()

-- the steps of a catch: how much more than the usual one of the zone (the median), of a container than its average
local function Steps(...) return table.concat(worth.Marks(...), " ") end
for i = 1, 9 do worth.NoteCatch(7, 100) end; is(Steps(7), "inf inf inf", "too few: only the quality"); worth.NoteCatch(7, 90000); worth.NoteCatch(7, 0); worth.NoteCatch(nil, 5)
is(#fm.db.catchValues[7], 10, "worth nothing or without a place: not counted"); is(Steps(7), "400 1500 6000", "a treasure does not move it"); fm.db.catchStep2 = 2.5; is(Steps(7), "250 1500 6000", "as typed in the options"); fm.db.catchStep2 = 4; is(Steps(8), "inf inf inf", "another zone on its own"); is(Steps(nil), "inf inf inf", "no zone")
for i = 1, 100 do worth.NoteCatch(7, 8) end; is(#fm.db.catchValues[7], 100, "the last 100"); is(Steps(7), "100 120 480", "nothing special below 1 silver")
fm.db.catchPrices = {}; day = day + 13; login(); is(#fm.db.catchValues[7], 100, "the 14th day still counts"); worth.NoteCatch(7, 30); day = day + 1; worth.NoteCatch(7, 40); is(#fm.db.catchValues[7], 2, "the old ones are out"); is(Steps(7), "inf inf inf", "too few again")
day = day + 14; fm.db.catchValues[8] = { 5, 6 }; login(); is(fm.db.catchValues[7], nil, "a zone long not fished"); is(worth.UsualCatch(8), 5, "noted without a day: as of today"); fm.db.catchPrices = nil
fm.db.boxContents = { [50] = { opened = 4, copper = 4000 } }; is(Steps(7, 50), "inf inf inf", "opened too seldom"); fm.db.boxContents[50].opened = 5; is(Steps(7, 50), "800 1600 3200", "by its average"); fm.db.boxContents = nil

-- SOURCES
is(#worth.SOURCES, 9, "nine sources"); is(worth.SOURCES[1][1], "chain", "default first"); is(worth.SOURCES[1][2], "Default", "its label")
is(worth.SOURCES[9][1], "DBRegionMinBuyoutAvg", "last value"); is(worth.SOURCES[9][2], "Region min buyout", "last label"); is(worth.SOURCES[5][1], "DBRecent", "recent value"); is(worth.SOURCES[5][2], "Recent value", "its label")

-- Auctionator / TSM access
is(worth.Auctionator(), false, "no Auctionator"); is(worth.Auction(1), nil, "no price source")
Auctionator = { API = { v1 = {} } }; is(worth.Auctionator(), false, "API without the function")
Auctionator.API.v1.GetAuctionPriceByItemID = function(who, id)
    calls.auctionator = calls.auctionator + 1
    assert(who == "PylosFishing", "caller name")
    if sales.Auctionator.error then error("boom") end
    return sales.Auctionator[id]
end
is(worth.Auctionator(), true, "Auctionator present")
TSM_API = { GetCustomPriceValue = function(expr, item)
    calls.tsm = calls.tsm + 1; tsmExpr = expr
    if sales.TSM.error then error("boom") end
    return sales.TSM[item]
end }
sales.Auctionator[1], sales.TSM["i:1"] = 500, 900
local v, src = worth.Auction(1); is(v, 500, "Auctionator first"); is(src, "Auctionator", "named")
sales.Auctionator[1] = 0; v, src = worth.Auction(1); is(v, 900, "zero does not count"); is(src, "TSM", "TSM next")
sales.Auctionator[1] = -5; is(worth.Auction(1), 900, "negative does not count")
sales.Auctionator[1] = "12"; is(worth.Auction(1), 900, "non-number does not count")
sales.Auctionator.error = true; is(worth.Auction(1), 900, "Auctionator error is caught"); sales.Auctionator.error = nil
sales.Auctionator[1] = nil; sales.TSM.error = true; is(worth.Auction(1), nil, "TSM error is caught"); sales.TSM.error = nil
sales.TSM["i:1"] = 0; is(worth.Auction(1), nil, "no positive price")
sales.TSM["i:1"] = 900
is(tsmExpr, "first(DBRegionSaleAvg, DBMarket, DBMinBuyout)", "default chain")
for _, choice in ipairs({ "chain", "bogus" }) do
    fm.db.tsmSource = choice; worth.Auction(1); is(tsmExpr, "first(DBRegionSaleAvg, DBMarket, DBMinBuyout)", choice .. " means chain")
end
fm.db.tsmSource = "DBMinBuyout"; worth.Auction(1); is(tsmExpr, "DBMinBuyout", "chosen source"); fm.db.tsmSource = nil

-- Of: vendor unless the auction price beats it by the threshold
Auctionator = nil; TSM_API.GetCustomPriceValue = function() return nil end
vendor[10] = 100; worth.Reset()
v, src = worth.Of(10); is(v, 100, "vendor"); is(src, "vendor", "source")
v, src = worth.Of(99); is(v, 0, "unknown"); is(src, nil, "no source")
local auction = {}
TSM_API.GetCustomPriceValue = function(_, item) return auction[item] end
auction["i:10"] = 100; worth.Reset(); v, src = worth.Of(10); is(src, "vendor", "equal is not higher")
auction["i:10"] = 110; worth.Reset(); v, src = worth.Of(10); is(v, 104, "higher wins with threshold 0"); is(src, "AH", "AH")
fm.db.ahMinOverVendor = 20
auction["i:10"] = 126; worth.Reset(); v, src = worth.Of(10); is(src, "vendor", "just below 20 percent over"); is(v, 100, "vendor value")
auction["i:10"] = 127; worth.Reset(); v, src = worth.Of(10); is(src, "AH", "exactly at the threshold"); is(v, 120, "AH value")
auction["i:10"] = 128; worth.Reset(); is(select(2, worth.Of(10)), "AH", "above")
fm.db.ahMinOverVendor = 0; auction["i:10"] = 100; worth.Reset(); is(select(2, worth.Of(10)), "vendor", "threshold 0 still needs higher")
vendor[11] = nil; auction["i:11"] = 7; worth.Reset(); v, src = worth.Of(11); is(v, 6, "no vendor price, only AH (5 % cut)"); is(src, "AH", "AH source")

-- kept 5 seconds
fm.db.ahMinOverVendor = nil; auction["i:10"] = 300; worth.Reset(); is(worth.Of(10), 285, "first look")
auction["i:10"] = 400; now = now + 4.9; is(worth.Of(10), 285, "kept for 5 seconds")
now = now + 0.1; is(worth.Of(10), 380, "looked up again after 5 seconds")
auction["i:10"] = 500; worth.Reset(); is(worth.Of(10), 475, "Reset forgets")
worth.Of(99); auction["i:99"] = 8; is(worth.Of(99), 0, "unknown value is kept too")

-- Sum
vendor = { [1] = 10, [2] = 100 }; auction = {}; worth.Reset()
is(worth.Sum({ [1] = 3, [2] = 2 }), 230, "sum"); is(worth.Sum({}), 0, "empty"); is(worth.Sum(nil), 0, "nil")

-- a container not opened yet counts by what others gave on average
fm.db.boxContents = { [50] = { opened = 2, [1] = 6 } }; is(worth.Each(50), 30, "6 at 10 out of 2")
is(worth.Session({ items = { [50] = 3 }, opened = { [50] = { [2] = 1 } }, openedN = { [50] = 1 } }), 2 * 30 + 100, "one by its contents, two by the average"); fm.db.boxContents = nil

-- Session: opened containers count by their contents
vendor = { [1] = 10, [50] = 1000, [3] = 5 }; worth.Reset()
is(worth.Session({ items = { [1] = 2 } }), 20, "plain, all three nil")
local s = { items = { [1] = 2, [50] = 3 }, opened = { [50] = { [3] = 40 } }, openedN = { [50] = 2 }, openedCopper = { [50] = 77 } }
is(worth.Session(s), 20 + 1000 + 200 + 77, "two of three containers replaced by contents, plus coins")
s.openedN[50] = 9; is(worth.Session(s), 20 + 0 + 200 + 77, "at most the amount held")
s.openedN = nil; is(worth.Session(s), 20 + 3000 + 200 + 77, "no count: nothing taken out")
s.openedN, s.items[50] = { [50] = 2 }, nil; is(worth.Session(s), 20 + 200 + 77, "container no longer in items")
s.items[50] = 3; s.opened, s.openedCopper = nil, nil; is(worth.Session(s), 20 + 3000, "opened and coins nil")
s.opened, s.openedCopper = { [50] = {} }, { [50] = 30, [51] = 12 }; s.openedN = { [50] = 3 }
is(worth.Session(s), 20 + 0 + 42, "coins per container summed")
is(worth.Session({}), 0, "empty session")

-- Spend / Spent
vendor[2] = 100; worth.Reset()
worth.Spend(1); active = { }; worth.Spend(1); worth.Spend(1); worth.Spend(2)
is(active.costs[1].n, 2, "two used"); is(active.costs[1].spent, 80, "at the present price (vendor: sell price times four)"); is(active.costs[2].n, 1, "other item")
vendor[1] = 15; worth.Reset(); worth.Spend(1); is(active.costs[1].spent, 140, "new price added"); is(active.costs[1].n, 3, "count")
is(worth.Spent(active), 140 + 400, "total spent"); is(worth.Spent(nil), 0, "nil session"); is(worth.Spent({}), 0, "no costs")
active = nil; worth.Spend(1) -- must not fail without a session
-- uses of the last 3 minutes before the session runs count for it
worth.Claim({}) -- (clears what the line above kept)
vendor[1], vendor[2] = 15, 100; worth.Reset(); active = nil
worth.Spend(1); now = now + 100; worth.Spend(2)     -- no session: kept
local mine = {}; worth.Claim(mine)
is(mine.costs[1].spent, 60, "the use 100 s before counts"); is(mine.costs[2].spent, 400, "and the last one")
local again = {}; worth.Claim(again); is(again.costs, nil, "claimed once")
worth.Spend(1); now = now + 181; local late = {}; worth.Claim(late)
is(late.costs, nil, "older than 3 minutes: not counted")
worth.Spend(1); now = now + 60; active = {}; worth.Spend(2); is(active.costs[2].n, 1, "a running session takes it at once")
local after = {}; worth.Claim(after); is(after.costs and after.costs[1] and after.costs[1].n, 1, "the earlier one is still waiting for a session"); active = nil

-- with a buy price known (vendor or auction house, the cheaper one): that, not the sell price times four
fm.MatPrice = function(id) if id == 1 then return 25, "vendor" end end
active = {}; worth.Spend(1); worth.Spend(2)
is(active.costs[1].spent, 25, "the cheapest buy price"); is(active.costs[2].spent, 400, "no buy price: as before")
is(worth.Cost(77), 0, "a free one costs nothing"); fm.MatPrice, active = nil, nil
-- PerHour
local a, b, c = worth.PerHour(); is(a + b + c, 0, "no session")
vendor = { [1] = 100 }; worth.Reset()
fm.session = { items = { [1] = 3 }, real = 7200, fish = 3600 }
a, b, c = worth.PerHour(); is(a, 300, "value"); is(b, 150, "per real hour"); is(c, 300, "per fishing hour")
fm.session.real, fm.session.fish = 59, 0; a, b, c = worth.PerHour(); is(b, 300 * 60, "under a minute counts as a minute"); is(c, 300 * 60, "fishing time too")
fm.session.real = 60; is(select(2, worth.PerHour()), 300 * 60, "exactly a minute")
fm.session.real = 120; is(select(2, worth.PerHour()), 300 * 30, "two minutes")
fm.session.real, fm.session.lead = 180, 60; is(select(2, worth.PerHour()), 300 * 30, "the walk before the first cast does not count"); fm.session.lead = nil
-- a trophy: the vendor's price, also where an auction price was noted; another fish keeps the auction house
vendor = { [88] = 7000, [89] = 7000 }; TSM_API.GetCustomPriceValue = function() return 90000 end; worth.Reset()
local value, from = worth.Of(88); is(value, 7000, "a trophy"); is(from, "vendor", "sold to the vendor"); is(select(2, worth.Of(89)), "AH", "another one")
fm.db.catchPrices = {}; worth.Note(88, 1, 85500); worth.Note(89, 1, 85500); is(worth.Average(88), 7000, "the noted auction price does not count"); is(worth.Usual(88), 7000, "nor here"); is(worth.Average(89), 85500, "for the other one it does")
print("worth tests ok")
