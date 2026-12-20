-- Offline check: Cards.lua: tiers, counts from every zone, the announcement of a new tier
local dir = arg[1]
local listens, alerts, shown = {}, {}, {}
local ns = {
    db = { zoneStats = {}, cardReveal = true }, data = { FISH = { 10, 20 }, IS_FISH = { [10] = true, [20] = true } },
    Listen = function(ev, fn) listens[ev] = fn end,
    Print = function(text) alerts[#alerts + 1] = text end,
    RevealCard = function(id, tier, n) shown[#shown + 1] = id .. " " .. tier.key .. " " .. n end,
    ItemName = function(id) return "item" .. id end,
}
assert(loadfile(dir .. "/Locale.lua"))("PylosFishing", ns)
assert(loadfile(dir .. "/Cards.lua"))("PylosFishing", ns)

local function Tier(n) local t = ns.CardTier(n) return t and t.key end
assert(Tier(0) == nil and Tier(1) == "bronze" and Tier(99) == "bronze" and Tier(100) == "silver", "bronze from 1, silver from 100")
assert(Tier(999) == "silver" and Tier(1000) == "gold" and Tier(4999) == "gold" and Tier(5000) == "diamond", "gold from 1000, diamond from 5000")
assert(ns.CardNext(0).n == 1 and ns.CardNext(1).n == 100 and ns.CardNext(100).n == 1000 and ns.CardNext(1000).n == 5000 and ns.CardNext(5000) == nil, "next tier")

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
ns.db.zoneStats.b.items[10] = 998 - ns.db.zoneStats.a.items[10]
Catch("CATCH_MORE", 10, 2, "b")
assert(alerts[3] == "Gold card: item10", "gold from a late report")
-- one window with the same fish twice: one announcement
ns.db.zoneStats.a.items[20] = 99
ns.db.zoneStats.a.items[20] = 101
listens.CATCH({ { id = 20, qty = 1 }, { id = 20, qty = 1 } })
assert(#alerts == 4 and alerts[4] == "Silver card: item20", "counted together")
assert(#shown == 4 and shown[1] == "10 silver 100" and shown[2] == "20 bronze 1" and shown[3] == "10 gold 1000"
    and shown[4] == "20 silver 101", "every announcement shows its card: " .. table.concat(shown, ", "))
-- effects off: the raid warning as before, no card
local warned
ns.Alert = function(text) warned = text end
ns.db.cardReveal = false
ns.db.zoneStats.a.items[20] = 999
Catch("CATCH", 20, 1)
assert(warned == "Gold card: item20" and #shown == 4, "effects off: warning only")
-- a container is announced like a fish
ns.boxes = { Is = function(id) return id == 40 end }
ns.db.cardReveal = true
Catch("CATCH", 40, 1)
assert(#shown == 5 and shown[5] == "40 bronze 1", "a container: its card is shown too")
print("cards tests ok")
