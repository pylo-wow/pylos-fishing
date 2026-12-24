-- Worth.lua: what items are worth (vendor or auction house), session totals, money spent, income per hour.
local _, fm = ...
local worth = {}
fm.worth = worth

worth.SOURCES = {
    { "chain", "Default" },
    { "DBRegionSaleAvg", "Region sale avg" },
    { "DBMarket", "Market value" },
    { "DBMinBuyout", "Min buyout" },
    { "DBRecent", "Recent value" },
    { "DBHistorical", "Historical" },
    { "DBRegionMarketAvg", "Region market avg" },
    { "DBRegionHistorical", "Region historical" },
    { "DBRegionMinBuyoutAvg", "Region min buyout" },
}

-- region sales first: listings run about 1.4 times above what really sells
local CHAIN = "first(DBRegionSaleAvg, DBMarket, DBMinBuyout)"
local KEEP_SECONDS = 5
local kept = {}

local function tsmExpression()
    local choice = fm.db.tsmSource
    for _, source in ipairs(worth.SOURCES) do
        if source[1] == choice and choice ~= "chain" then return choice end
    end
    return CHAIN
end

local function price(ok, value)
    return ok and type(value) == "number" and value > 0 and value or nil
end

function worth.Auctionator()
    return Auctionator ~= nil and Auctionator.API ~= nil and Auctionator.API.v1 ~= nil
        and Auctionator.API.v1.GetAuctionPriceByItemID ~= nil
end

function worth.Auction(id)
    if worth.Auctionator() then
        local value = price(pcall(Auctionator.API.v1.GetAuctionPriceByItemID, "PylosFishing", id))
        if value then return value, "Auctionator" end
    end
    if TSM_API and TSM_API.GetCustomPriceValue then
        local value = price(pcall(TSM_API.GetCustomPriceValue, tsmExpression(), "i:" .. id))
        if value then return value, "TSM" end
    end
end

function worth.Of(id)
    local now = GetTime()
    local hit = kept[id]
    if hit and now - hit.at < KEEP_SECONDS then return hit.value, hit.source end
    local vendor = fm.VendorPrice(id) or 0
    local value, source = vendor, vendor > 0 and "vendor" or nil
    local auction = not fm.data.RARE[id] and worth.Auction(id) -- a trophy goes to the vendor, whatever somebody asks for one
    local margin = 1 + (tonumber(fm.db.ahMinOverVendor) or 0) / 100
    auction = auction and math.floor(auction * 0.95) -- the auction house keeps 5 %
    if auction and auction > vendor and auction >= vendor * margin then value, source = auction, "AH" end
    kept[id] = { value = value, source = source, at = now }
    return value, source
end

-- Prices move: only those of the last 14 days count. db.catchPrices[id] = { [day] = { pieces, sum of their prices } }
local PRICE_DAYS = 14
local function Today() return math.floor(time() / 86400) end

function worth.Note(id, qty, price)
    local days = fm.db.catchPrices[id] or {}
    fm.db.catchPrices[id] = days
    local day = days[Today()] or { 0, 0 }
    days[Today()] = day
    day[1], day[2] = day[1] + qty, day[2] + price * qty
end

-- The average price of an item when it was caught in these days and of how many pieces, nil without one.
function worth.Average(id)
    local n, sum, first = 0, 0, Today() - PRICE_DAYS + 1
    for day, e in pairs(fm.db.catchPrices and fm.db.catchPrices[id] or {}) do
        if type(day) == "number" and day >= first then n, sum = n + e[1], sum + e[2] end
    end
    if n > 0 then return fm.data.RARE[id] and worth.Of(id) or sum / n, n end -- a trophy: what was noted may be an auction price
end

-- What makes a catch special is no fixed sum but how much more it is worth than usual (Flight.lua): a catch, and a line of it, than the
-- usual one of the zone, the median of its last catches (one treasure does not move it); a line out of a container than what
-- that kind of container gives on average. Until enough are known only the quality counts.
-- How many times the usual: db.catchStep2 to 4 and db.boxStep2 to 4, set in the options.
local CATCHES, OPENINGS_MIN = 100, 5
worth.CATCHES_MIN = 10
local LEAST = 100 -- below 1 silver nothing is special, however little is usual

-- db.catchValues[map] = { { value, day }, ... }: its last catches, without containers, the oldest first
local function Trim(list) -- the last 100, none older than the prices may be
    local first = Today() - PRICE_DAYS + 1
    while list[1] and (#list > CATCHES or list[1][2] < first) do table.remove(list, 1) end
end

function worth.NoteCatch(map, value)
    if not map or value <= 0 then return end
    local all = fm.db.catchValues
    local list = all[map] or {}
    all[map] = list
    list[#list + 1] = { value, Today() }
    Trim(list)
end

-- What a catch in the zone is usually worth and from how many catches, nil without one.
function worth.UsualCatch(map)
    local sorted = {}
    for i, e in ipairs(map and fm.db.catchValues[map] or {}) do sorted[i] = e[1] end
    table.sort(sorted)
    return sorted[math.ceil(#sorted / 2)], #sorted
end

-- The copper from which a line is of the second, third and fourth step: out of container `boxID`, else caught on `map`.
function worth.Marks(map, boxID)
    local usual, step
    if boxID then
        local each, n = worth.PerOpening(boxID)
        if each and n >= OPENINGS_MIN then usual, step = each, "boxStep" end
    else
        local each, n = worth.UsualCatch(map)
        if n >= worth.CATCHES_MIN then usual, step = each, "catchStep" end
    end
    local marks = {}
    for i = 1, 3 do marks[i] = usual and math.max(LEAST, usual * fm.db[step .. i + 1]) or math.huge end
    return marks
end

fm.OnLogin(function() -- older days go, and the averages without a date of versions up to 1.3
    local first = Today() - PRICE_DAYS + 1
    for id, days in pairs(fm.db.catchPrices) do
        for day in pairs(days) do if type(day) ~= "number" or day < first then days[day] = nil end end
        if not next(days) then fm.db.catchPrices[id] = nil end
    end
    for map, list in pairs(fm.db.catchValues) do
        for i, e in ipairs(list) do if type(e) == "number" then list[i] = { e, Today() } end end -- noted without a day, never in a release
        Trim(list)
        if not list[1] then fm.db.catchValues[map] = nil end
    end
end)

-- What came out of a container is worth, on average of all its openings, at the prices now: coins and items; nil: never opened, or no price known.
function worth.PerOpening(id)
    local loot = fm.db.boxContents and fm.db.boxContents[id]
    if not loot or (loot.opened or 0) == 0 then return nil end
    local sum = loot.copper or 0
    for item, n in pairs(loot) do
        if type(item) == "number" then sum = sum + n * worth.Of(item) end
    end
    return sum > 0 and sum / loot.opened or nil, loot.opened
end

-- the price now; of a container not opened yet what is in it on average (its vendor price before the first one was opened)
function worth.Each(id)
    return fm.boxes.Is(id) and worth.PerOpening(id) or worth.Of(id)
end

-- what one is worth: a container what is in it, else the average when it was caught lately, else the price now; nil without one
function worth.Usual(id)
    local price = fm.boxes.Is(id) and worth.PerOpening(id) or worth.Average(id) or worth.Of(id)
    return price and price > 0 and price or nil
end

function worth.Reset()
    kept = {}
end

function worth.Sum(items)
    local total = 0
    for id, amount in pairs(items or {}) do total = total + worth.Each(id) * amount end
    return total
end

-- containers that were opened count by what came out of them
function worth.Session(s)
    local total = worth.Sum(s.items)
    for container, contents in pairs(s.opened or {}) do
        local pieces = math.min(s.openedN and s.openedN[container] or 0, s.items and s.items[container] or 0)
        total = total - worth.Each(container) * pieces + worth.Sum(contents)
    end
    for _, copper in pairs(s.openedCopper or {}) do total = total + copper end
    return total
end

local EARLY_SECONDS = 180 -- what was used this long before the session began counts for it
local early = {} -- { { id, at, value }, ... }: uses while no session was running

local function AddCost(s, id, value)
    s.costs = s.costs or {}
    local cost = s.costs[id] or { n = 0, spent = 0 }
    cost.n = cost.n + 1
    cost.spent = cost.spent + value
    s.costs[id] = cost
end

-- What buying one costs: the cheaper of vendor and auction house (fm.MatPrice, Cooking.lua); without either price
-- the auction value, else the vendor's sell price times four (a quarter of what the lure or the meal cost). 0: not known.
function worth.Cost(id)
    if fm.data.FREE[id] then return 0 end
    local value = fm.MatPrice and fm.MatPrice(id)
    if value then return value end
    local of, source = worth.Of(id)
    return source == "AH" and of or of * 4
end

function worth.Spend(id)
    local value = worth.Cost(id)
    local s = fm.RunningSession()
    if s then return AddCost(s, id, value) end
    local now = GetTime()
    while early[1] and now - early[1].at > EARLY_SECONDS do table.remove(early, 1) end
    early[#early + 1] = { id = id, at = now, value = value }
end

-- A session begins to run (its first cast): the uses of the last 3 minutes before it count as its own.
function worth.Claim(s)
    if not early[1] then return end
    local now = GetTime()
    for _, use in ipairs(early) do
        if now - use.at <= EARLY_SECONDS then AddCost(s, use.id, use.value) end
    end
    early = {}
end

function worth.Spent(s)
    local total = 0
    for _, cost in pairs(s and s.costs or {}) do total = total + cost.spent end
    return total
end

-- Value of the session, per hour since its first cast, per hour of fishing.
function worth.PerHour()
    local s = fm.session
    if not s then return 0, 0, 0 end
    local total = worth.Session(s)
    return total, total * 3600 / math.max(60, fm.RealSeconds(s) - (s.lead or 0)), total * 3600 / math.max(60, fm.FishingTime(s))
end
