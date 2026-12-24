-- collector cards, one per fish of Forever (data.FISH). A fish caught once unlocks its
-- card in bronze, 100 caught make it silver, 1000 gold, 5000 diamond. The count is everything the addon has counted in every zone
-- (db.zoneStats), so the catches from before the cards existed are on them too.

local _, fm = ...
local L, LF = fm.L, fm.LF

-- From the highest down; `color` for the card edge in the journal and the reveal (CardReveal.lua).
fm.CARD_TIERS = {
    { n = 5000, key = "diamond", name = "Diamond", color = { 0.45, 0.85, 1 } },
    { n = 1000, key = "gold", name = "Gold", color = { 1, 0.82, 0.10 } },
    { n = 100, key = "silver", name = "Silver", color = { 0.80, 0.82, 0.88 } },
    { n = 1, key = "bronze", name = "Bronze", color = { 0.80, 0.50, 0.25 } },
}

-- The tier reached with `n` caught, nil below the first.
function fm.CardTier(n)
    for _, tier in ipairs(fm.CARD_TIERS) do
        if (n or 0) >= tier.n then return tier end
    end
end

-- The next tier to reach, nil at diamond.
function fm.CardNext(n)
    local tiers = fm.CARD_TIERS
    for i = #tiers, 1, -1 do
        if (n or 0) < tiers[i].n then return tiers[i] end
    end
end

-- How many of the fish were caught, all zones together.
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
        list[i] = { id = id, n = n, tier = fm.CardTier(n) }
    end
    return list
end

-- A new card or a better tier is announced when the catch counted pushes a fish or a container over the line: a line in the chat and
-- the card shown big (fm.RevealCard), with the effects off a raid warning as before.
local function Announce(drops)
    local got = {}
    for _, drop in ipairs(drops or {}) do
        if fm.data.IS_FISH[drop.id] or fm.boxes and fm.boxes.Is(drop.id) then got[drop.id] = (got[drop.id] or 0) + (drop.qty or 1) end
    end
    for id, qty in pairs(got) do
        local after = fm.FishCaught(id)
        local tier = fm.CardTier(after)
        if tier and tier ~= fm.CardTier(after - qty) then
            local name = fm.ItemName(id) or L("a fish")
            local text = tier.key == "bronze" and LF("New card: %s", name) or LF("%s card: %s", L(tier.name), name)
            if fm.db.cardReveal and fm.RevealCard then
                fm.Print(text)
                fm.RevealCard(id, tier, after)
            else
                fm.Alert(text)
            end
        end
    end
end

fm.Listen("CATCH", Announce)
fm.Listen("CATCH_MORE", Announce) -- what the same window held more of
