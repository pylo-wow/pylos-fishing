-- Offline check: Cards.lua: tiers, counts from every zone, the announcement of a new tier
local dir = arg[1]
local listens, alerts, shown, login = {}, {}, {}, nil
time = function() return 500 end
date = function(format, t) return "day" .. t end
C_Map = { GetMapInfo = function(id) return id == 1 and { name = "Tanaris" } or nil end }
local ns = {
    db = { zoneStats = {}, cardReveal = true, firstCatch = {} }, data = { RARE = { [77] = true }, FISH = { 10, 20 }, IS_FISH = { [10] = true, [20] = true, [77] = true } },
    OnLogin = function(fn) login = fn end, Listen = function(ev, fn) listens[ev] = fn end,
    Print = function(text) alerts[#alerts + 1] = text end,
    RevealCard = function(id, tier, n) shown[#shown + 1] = id .. " " .. tier.key .. " " .. n end,
    ItemName = function(id) return "item" .. id end,
}
assert(loadfile(dir .. "/Locale.lua"))("PylosFishing", ns)
assert(loadfile(dir .. "/Cards.lua"))("PylosFishing", ns)

local function Tier(n) local t = ns.CardTier(n) return t and t.key end
assert(Tier(0) == nil and Tier(1) == "bronze" and Tier(99) == "bronze" and Tier(100) == "silver", "bronze from 1, silver from 100")
assert(Tier(499) == "silver" and Tier(500) == "gold" and Tier(999) == "gold" and Tier(1000) == "mithril" and Tier(2499) == "mithril"
    and Tier(2500) == "thorium" and Tier(4999) == "thorium" and Tier(5000) == "arcanite", "the metals")
assert(ns.CardNext(0).n == 1 and ns.CardNext(1).n == 100 and ns.CardNext(100).n == 500 and ns.CardNext(2500).n == 5000 and ns.CardNext(5000) == nil, "next tier")
local function Stars(n) return select(2, ns.CardTier(n)) end
assert(Stars(24) == 0 and Stars(25) == 1 and Stars(75) == 3 and Stars(100) == 0 and Stars(749) == 1 and Stars(750) == 2 and Stars(15000) == 3, "stars")
assert(ns.CardGoal(1) == 25 and ns.CardGoal(75) == 100 and ns.CardGoal(571) == 625 and ns.CardGoal(4375) == 5000 and ns.CardGoal(5000) == 7500 and ns.CardGoal(15000) == nil, "the next goal")
for i, tier in ipairs(ns.CARD_TIERS) do -- the stars of a metal lie before the next one
    local top = i > 1 and ns.CARD_TIERS[i - 1].n or math.huge
    assert(#tier.stars == 3 and tier.n < tier.stars[1] and tier.stars[1] < tier.stars[2] and tier.stars[2] < tier.stars[3] and tier.stars[3] < top, tier.key)
end

-- a rare fish: a few are enough, no stars
local rare = {}; for i, n in ipairs({ 1, 2, 3, 4, 5, 10, 19, 20 }) do local t, stars = ns.CardTier(n, 77); rare[i] = t.key .. stars .. "/" .. tostring(ns.CardGoal(n, 77)) end
assert(table.concat(rare, " ") == "bronze0/2 silver0/3 gold0/5 gold0/5 mithril0/10 thorium0/20 thorium0/20 arcanite0/nil", "rare: " .. table.concat(rare, " "))
for i = 2, #ns.CARD_TIERS do assert(ns.CARD_TIERS[i].rare < ns.CARD_TIERS[i - 1].rare, "each more than the one before") end

-- counted in every zone, from before the cards too
ns.db.zoneStats = { a = { items = { [10] = 60 } }, b = { items = { [10] = 39, [30] = 5 } } }
assert(ns.FishCaught(10) == 99 and ns.FishCaught(20) == 0, "all zones together")
local cards = ns.Cards()
assert(#cards == 2 and cards[1].tier.key == "bronze" and cards[2].tier == nil, "one card unlocked")

-- the catch is counted before CATCH fires: crossing 99 -> 100 is announced once
local function Catch(ev, id, qty, zone)
    local items = ns.db.zoneStats[zone or "a"].items
    items[id] = (items[id] or 0) + qty
    listens[ev]({ { id = id, qty = qty } })
end
Catch("CATCH", 10, 1)
assert(#alerts == 1 and alerts[1] == "Silver card: item10", "silver: " .. tostring(alerts[1]))
Catch("CATCH", 10, 1)
assert(#alerts == 1, "no second announcement")
Catch("CATCH", 20, 1)
assert(alerts[2] == "New card: item20", "a new card")
Catch("CATCH", 30, 1)
assert(#alerts == 2, "not a fish of the cards")
-- more of the same window (CATCH_MORE) can push it over the line too
ns.db.zoneStats.b.items[10] = 498 - ns.db.zoneStats.a.items[10]
Catch("CATCH_MORE", 10, 2, "b")
assert(alerts[3] == "Gold card: item10", "gold from a late report")
-- one window with the same fish twice: one announcement
ns.db.zoneStats.a.items[20] = 99
ns.db.zoneStats.a.items[20] = 101
listens.CATCH({ { id = 20, qty = 1 }, { id = 20, qty = 1 } })
assert(#alerts == 4 and alerts[4] == "Silver card: item20", "counted together")
assert(#shown == 4 and shown[1] == "10 silver 100" and shown[2] == "20 bronze 1" and shown[3] == "10 gold 500"
    and shown[4] == "20 silver 100", "every announcement shows its card: " .. table.concat(shown, ", "))
-- effects off: the raid warning as before, no card
local warned
ns.Alert = function(text) warned = text end
ns.db.cardReveal = false
ns.db.zoneStats.a.items[20] = 499
Catch("CATCH", 20, 1)
assert(warned == "Gold card: item20" and #shown == 4, "effects off: warning only")
-- a container is announced like a fish
ns.boxes = { Is = function(id) return id == 40 end }
ns.db.cardReveal = true
Catch("CATCH", 40, 1)
assert(#shown == 5 and shown[5] == "40 bronze 1", "a container: its card is shown too")
-- a star: a line in the chat and the small effect, no card; a better metal in the same catch counts alone
local star
local count; ns.RevealStar = function(id, tier, n, at) star, count = id .. " " .. tier.key .. " " .. n, at end
ns.db.zoneStats.a.items[40] = 24
Catch("CATCH", 40, 1)
assert(#shown == 5 and star == "40 bronze 1" and alerts[#alerts] == "Bronze card, star 1: item40", "first star: " .. tostring(alerts[#alerts]))
star = nil; Catch("CATCH", 40, 1); assert(star == nil, "told once")
Catch("CATCH", 40, 60); assert(star == "40 bronze 3" and count == 75, "two at once: the last one, with its own count: " .. tostring(count))
star = nil; ns.db.zoneStats.a.items[40] = 74; Catch("CATCH", 40, 30); assert(star == nil and shown[6] == "40 silver 100", "the metal")
ns.db.cardReveal, warned = false, nil; ns.db.zoneStats.a.items[40] = 199; Catch("CATCH", 40, 1)
assert(star == nil and warned == nil and alerts[#alerts] == "Silver card, star 1: item40", "effects off: only the chat")
ns.db.cardReveal = true; ns.db.zoneStats.a.items[77] = 1; Catch("CATCH", 77, 1); assert(shown[#shown] == "77 silver 2", "the second rare fish: silver")
-- the first catch: when and where, kept from then on; before from the sessions, where they hold every one
local function First(id) return table.concat({ ns.FirstCatch(id) }, " ") end
assert(First(77) == "", "not told: nothing")
ns.db.zoneStats.a.items[77] = 1; listens.CATCH({ { id = 77, qty = 1 } }, { mapID = 1, name = "x" }); assert(First(77) == "day500 Tanaris", First(77))
time = function() return 900 end; ns.db.zoneStats.a.items[77] = 2; listens.CATCH({ { id = 77, qty = 1 } }, { name = "Cave" }); assert(First(77) == "day500 Tanaris", "the second does not count")
ns.JournalEntries = function() return { { id = 30, zone = "Cave", items = { [10] = 2, [20] = 1 } }, { id = 20, mapID = 1, items = { [10] = 1, [20] = 1 } } } end
login(); assert(First(10) == "" and First(77) == "day500 Tanaris", "only once")
ns.db.firstCatch, ns.db.zoneStats = nil, { a = { items = { [10] = 3, [20] = 3 } } }; login()
assert(First(10) == "day20 Tanaris" and First(20) == "", "the oldest session; one missing: not known")
ns.JournalEntries = function() return { { id = 30, zone = "Cave", items = { [10] = 3 } } } end; ns.db.firstCatch = nil; login(); assert(First(10) == "day30 Cave", "a zone without a map")
print("cards tests ok")
