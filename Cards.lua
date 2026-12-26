-- Collector cards, one per fish (data.FISH): bronze with the first catch, better metals with more (CARD_TIERS), up to three stars on the way.
-- The count is that of all zones (db.zoneStats).

local _, fm = ...
local L, LF = fm.L, fm.LF

-- Highest first. n: the count that brings it, rare: that of a fish of data.RARE, which has no stars; stars: the counts that bring them; color:
-- the card edge, from mithril up that of the icon of its bar; rays: how bright they are behind the icon in the journal.
fm.CARD_TIERS = {
    { n = 5000, rare = 20, stars = { 7500, 10000, 15000 }, key = "arcanite", name = "Arcanite", color = { 1, 0.38, 0.10 }, rays = 1.9 },
    { n = 2500, rare = 10, stars = { 3125, 3750, 4375 }, key = "thorium", name = "Thorium", color = { 0.25, 0.85, 0.68 }, rays = 1.6 },
    { n = 1000, rare = 5, stars = { 1375, 1750, 2125 }, key = "mithril", name = "Mithril", color = { 0.76, 0.90, 0.56 }, rays = 1.3 },
    { n = 500, rare = 3, stars = { 625, 750, 875 }, key = "gold", name = "Gold", color = { 1, 0.82, 0.10 }, rays = 1 },
    { n = 100, rare = 2, stars = { 200, 300, 400 }, key = "silver", name = "Silver", color = { 0.80, 0.82, 0.88 } },
    { n = 1, rare = 1, stars = { 25, 50, 75 }, key = "bronze", name = "Bronze", color = { 0.80, 0.50, 0.25 } },
}

local function From(tier, id) return fm.data.RARE[id] and tier.rare or tier.n end

-- the tier reached and how many of its stars, nil below the first
function fm.CardTier(n, id)
    for _, tier in ipairs(fm.CARD_TIERS) do
        if (n or 0) >= From(tier, id) then
            local stars = 0
            for _, at in ipairs(fm.data.RARE[id] and {} or tier.stars) do if n >= at then stars = stars + 1 end end
            return tier, stars
        end
    end
end

-- the next tier and its count, nil at the highest
function fm.CardNext(n, id)
    local tiers = fm.CARD_TIERS
    for i = #tiers, 1, -1 do
        if (n or 0) < From(tiers[i], id) then return tiers[i], From(tiers[i], id) end
    end
end

-- how many bring the next star or tier, nil with all of them
function fm.CardGoal(n, id)
    local tier, stars = fm.CardTier(n, id)
    local _, at = fm.CardNext(n, id)
    return tier and not fm.data.RARE[id] and tier.stars[stars + 1] or at
end

-- all zones together
function fm.FishCaught(id)
    local n = 0
    for _, zone in pairs(fm.db.zoneStats or {}) do n = n + (zone.items and zone.items[id] or 0) end
    return n
end

-- All cards in the order of data.FISH: { id, n, tier }.
function fm.Cards()
    local list = {}
    for i, id in ipairs(fm.data.FISH) do
        local n = fm.FishCaught(id)
        list[i] = { id = id, n = n, tier = fm.CardTier(n, id) }
    end
    return list
end

-- A new card or a better tier: a line in the chat and the card shown big, with the effects off a raid warning. A star comes onto the card
-- shown again. On the card stands the count that brought it, not 301 when two were caught at once.
local function Announce(drops, record)
    local got = {}
    for _, drop in ipairs(drops or {}) do
        if fm.data.IS_FISH[drop.id] or fm.boxes and fm.boxes.Is(drop.id) then got[drop.id] = (got[drop.id] or 0) + (drop.qty or 1) end
    end
    for id, qty in pairs(got) do
        local after = fm.FishCaught(id)
        local tier, stars = fm.CardTier(after, id)
        local before, had = fm.CardTier(after - qty, id)
        if not before and record then fm.db.firstCatch[id] = { time(), tonumber(record.mapID) or record.name } end
        if tier and tier == before and stars > had then
            fm.Print(LF("%s card, star %d: %s", L(tier.name), stars, fm.ItemName(id) or L("a fish")))
            if fm.db.cardReveal and fm.RevealStar then fm.RevealStar(id, tier, stars, tier.stars[stars]) end
        elseif tier and tier ~= before then
            local name = fm.ItemName(id) or L("a fish")
            local text = tier.key == "bronze" and LF("New card: %s", name) or LF("%s card: %s", L(tier.name), name)
            if fm.db.cardReveal and fm.RevealCard then
                fm.Print(text)
                fm.RevealCard(id, tier, From(tier, id))
            else
                fm.Alert(text)
            end
        end
    end
end

-- db.firstCatch[id] = { time, map id or the name of the zone }. Once from the sessions kept: only what they hold every catch of.
fm.OnLogin(function()
    if fm.db.firstCatch then return end
    fm.db.firstCatch = {}
    local seen = {}
    for _, e in ipairs(fm.JournalEntries()) do -- newest first
        for id, n in pairs(e.items or {}) do
            local s = seen[id] or { n = 0 }
            seen[id], s.n = s, s.n + n
            s.first = { e.id, tonumber(e.mapID) or e.zone }
        end
    end
    for id, s in pairs(seen) do if s.n >= fm.FishCaught(id) then fm.db.firstCatch[id] = s.first end end
end)

-- the day and the zone of it, nil when not known
function fm.FirstCatch(id)
    local first = fm.db.firstCatch and fm.db.firstCatch[id]
    if not first then return nil end
    local info = type(first[2]) == "number" and C_Map.GetMapInfo(first[2])
    return date("%d.%m.%y", first[1]), info and info.name or type(first[2]) == "string" and first[2] or "?"
end

fm.Listen("CATCH", Announce)
fm.Listen("CATCH_MORE", Announce) -- what the same window held more of
