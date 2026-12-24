-- BookCollection.lua: the tab "Collection" of the journal: a card for each fish (Cards.lua), the rare ones (data.RARE) apart, and each container, and the
-- pools. What is open in it, a card or a pool, is the entry of the route; its details stand in a box under it.
local _, fm = ...
local L, LF = fm.L, fm.LF
local parts, list, book = fm.parts, fm.list, fm.book
local Money, Rate = parts.Money, parts.Rate
local GREY = list.GREY

local poolSort = { by = 3 }  -- gold per hour
local level = {}             -- ["fish", "rare" or "boxes"] = the tile chosen over the cards: the key of a tier, or "all" caught; nil: every card
local opened = {}            -- [item/zone] = true: the zones that show their sub-zones

--------------------------------------------------------------------
-- Cards
--------------------------------------------------------------------

local function Card(id, n)
    local tier, stars = fm.CardTier(n, id)
    return { id = id, n = n, tier = tier, stars = stars, name = tier and parts.Label(id) or "???", icon = tier and parts.Icon(id) or parts.QUESTION,
        click = function() book.Toggle(id) end }
end

-- the most caught first; the same count stays in the order it came in
local function InOrder(cards)
    for i, c in ipairs(cards) do c.order = i end
    table.sort(cards, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.order < b.order end)
    return cards
end

local function Fish() -- the usual ones, the rare ones
    local usual, rare = {}, {}
    for _, c in ipairs(fm.Cards()) do
        local into = fm.data.RARE[c.id] and rare or usual
        into[#into + 1] = Card(c.id, c.n)
    end
    return InOrder(usual), InOrder(rare)
end

local function Boxes() -- only those that were fished: some clams come from creatures alone
    local out = {}
    for _, c in ipairs(fm.JournalContainers()) do
        local n = fm.FishCaught(c.id)
        if n > 0 then out[#out + 1] = Card(c.id, n) end
    end
    return InOrder(out)
end

local function Fits(card, key) return not key or card.tier ~= nil and (key == "all" or card.tier.key == key) end

-- those of the chosen tile; a card not caught yet has no name to find
local function Search(cards, query, key)
    local out = {}
    for _, c in ipairs(cards) do if Fits(c, key) then out[#out + 1] = c end end
    return fm.Found(out, query, function(c) return c.tier and c.name or "" end)
end

local Overview

-- Fills the page: under the row of the open card a box with its details fills the window.
local function CardTable(page, cards, query, view, open)
    local got, by = 0, {}
    for _, c in ipairs(cards) do
        if c.tier then got = got + 1; by[c.tier.key] = (by[c.tier.key] or 0) + 1 end
    end
    local function Tile(value, name, color, key, n) -- a second click shows all again; there is nothing behind a 0
        local on = level[view] == key
        return { value, name, color, on = on, click = (on or n > 0) and function() level[view] = not on and key or nil; book.Refresh() end or nil }
    end
    local tiles = { Tile(("%d/%d"):format(got, #cards), "collected", nil, "all", got) }
    for i = #fm.CARD_TIERS, 1, -1 do
        local tier = fm.CARD_TIERS[i]
        local n = by[tier.key] or 0
        tiles[#tiles + 1] = Tile(tostring(n), tier.name, tier.color, tier.key, n)
    end
    local lines, row, shown = { { tiles = tiles }, { gap = 4 } }, nil, nil
    local found = Search(cards, query, level[view])
    for i, c in ipairs(found) do
        if (i - 1) % parts.PER_ROW == 0 then row = { id = c.id, cards = {} }; lines[#lines + 1] = row end
        row.cards[#row.cards + 1] = c
        if c.id == open then c.on, row.on, shown = true, true, c end
        if row.on and (i % parts.PER_ROW == 0 or i == #found) then
            local sides, top, left = Overview(shown)
            lines[#lines + 1] = { panel = sides, top = top, left = left, of = shown.id, color = shown.tier and shown.tier.color or GREY }
            lines[#lines + 1] = { gap = 9 }
        end
    end
    if #found == 0 then lines[#lines + 1] = { note = L((query ~= "" or level[view]) and "Nothing found." or "No container caught yet.") } end
    page.full = lines
end

--------------------------------------------------------------------
-- The details of a card
--------------------------------------------------------------------

local function CaughtIn(id) -- every zone it was caught in, the most first
    local zones = {}
    for key, zone in pairs(fm.db.zoneStats or {}) do
        local n = zone.items and zone.items[id]
        if n and n > 0 then zones[#zones + 1] = { id = tonumber(zone.mapID or key), name = zone.name or "?", n = n } end
    end
    table.sort(zones, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.name < b.name end)
    return zones
end

-- Zones the fish is known for and was not caught in yet, by name.
local function AlsoIn(id, zones)
    local seen, out = {}, {}
    for _, z in ipairs(zones) do seen[z.name], seen[z.id or 0] = true, true end
    for map in pairs(fm.zoneFish) do
        local info = fm.spots.Known(map)[id] and C_Map.GetMapInfo(map)
        if info and not seen[info.name] and not seen[map] then out[#out + 1] = { id = map, name = info.name } end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- The columns of that box.
local WIDE = { caught = 48, pools = 64, map = 44, inside = 190 }
local LEFT_BOX = 470 -- the left side for a container with its contents
local shownZone = {} -- [pool] = the zone whose map is shown
local chosen = {} -- [fish] = the zone whose map is shown

-- in how many places its pools can appear; a fish only
local function Pools(id, map)
    local places, own = nil, nil
    if map then places, own = fm.poolMap.Fish(map) end
    local n = places and places[id]
    return { text = n and LF(own and "%d own" or n == 1 and "%d place" or "%d places", n) or "-", width = WIDE.pools, color = not n and GREY or nil }
end

-- the map of a zone with this container chosen; none where it could not show it
local function MapCell(id, map, there)
    if not there then return { text = "", width = WIDE.map } end
    return { text = L("Map"), width = WIDE.map, arrow = true, color = list.GOLD, click = function() book.OpenMap(map, id) end }
end

-- Every zone, first those it was caught in, then the others the fish is known for; the head of the list; the zone on the map. A click on a
-- zone of a fish shows its map, the sign before it folds out its sub-zones. A container has only the count and a link to the map.
-- secret: a fish not caught yet, only the names of the zones.
local function Zones(id, zones, also, fish, secret)
    local lines, shown, known = {}, nil, false -- known: some map can show where it is caught
    local there = {} -- [zone] = its map can show where it is caught; asked once each, all its waters are looked through
    for _, of in ipairs({ zones, also }) do for _, z in ipairs(of) do
        if z.id and there[z.id] == nil then there[z.id] = fm.spots.OnMap(z.id)[id] or false end
        known = known or there[z.id]
    end end
    local function Cells(n, pools, go)
        if not fish then return { { text = n, width = WIDE.caught }, go or { text = "", width = WIDE.map } } end
        return { { text = n, width = WIDE.caught }, pools or { text = "", width = WIDE.pools } }
    end
    local function Row(z, line, n)
        lines[#lines + 1] = line
        if not fish then line.cells = Cells(n, nil, MapCell(id, z.id, there[z.id])) return end
        line.cells = Cells(n, Pools(id, not secret and z.id))
        if z.id and (secret or not known or there[z.id]) then
            line.map, line.click = z.id, function() chosen[id] = z.id; book.Refresh() end
            if not shown or chosen[id] == z.id then shown = z.id end
        end
    end
    for _, z in ipairs(zones) do
        local fold, _, subs = id .. "/" .. z.name, fm.spots.Fields(id, z.id)
        local line = { name = z.name }
        Row(z, line, tostring(z.n))
        if subs[1] then
            line.arrow = opened[fold] and "open" or "closed"
            line.fold = function() opened[fold] = not opened[fold] or nil; book.Refresh() end
            if not line.click then line.click, line.fold = line.fold, nil end
        end
        for _, s in ipairs(opened[fold] and subs or {}) do
            lines[#lines + 1] = { name = s.key ~= "" and s.key or L("(no sub-zone)"), indent = 24, color = GREY, cells = Cells(tostring(s.n)) }
        end
    end
    for _, z in ipairs(also) do Row(z, { name = z.name, color = GREY }, "-") end
    for _, line in ipairs(lines) do line.on = shown and line.map == shown or nil end
    return lines, { head = L("Zones") .. " " .. #zones .. (#also > 0 and "/" .. #zones + #also or ""),
        cells = Cells(L("Caught"), { text = L("Pools"), width = WIDE.pools }) }, shown
end

local function Inside(id)
    local inside, lines = fm.boxes.Is(id) and fm.ContainerContents(id), {}
    if not inside or #inside.list == 0 then return end
    for i, item in ipairs(inside.list) do
        lines[i] = parts.Item(item.id)
        lines[i].cells = { { text = item.text, width = WIDE.inside } }
    end
    return lines, { head = L("Inside"), cells = { { text = LF("%d opened", inside.opens), width = WIDE.inside, color = GREY } } }
end

-- The two sides of the box under a card, the line that stays over the left one and how wide that is. Name, level and count are on the card.
function Overview(card)
    local id = card.id
    local secret = not card.tier -- a fish not caught yet: the same box, but only its zones and when it bites
    local fish, box, zones = fm.data.IS_FISH[id], fm.boxes.Is(id), CaughtIn(id)
    local also = fish and AlsoIn(id, zones) or {}
    if secret and #also == 0 then return { { { note = L("Catch this fish once to unlock its card.") } }, {} }, nil, LEFT_BOX end
    local price
    if secret then price = nil elseif box then price = fm.worth.PerOpening(id) else price = fm.worth.Usual(id) end
    local tiles = { { price and Money(price) or "-", box and "value per opening" or "average price" } }
    if fish then
        local bites = fm.data.BITES[id]
        if bites == nil then bites = "any time" end
        tiles[2] = { bites and L(bites) or "?", "bites" }
    end
    if fm.CookLines then
        local title, cook, best = fm.CookLines(id)
        if title and secret then
            tiles[#tiles + 1] = { "-", "craft profit" }
        elseif title then -- the recipes are in its tooltip
            local tip = { title = title }
            for i, row in ipairs(cook) do tip[i] = row[1] .. ": " .. row[2] end
            tiles[#tiles + 1] = { best or "-", "craft profit", tip = tip }
        end
    end
    local day, zone = fm.FirstCatch(id)
    tiles[#tiles + 1] = { day or "-", day and LF("first in %s", zone) or "first caught", tip = day and { title = L("first caught"), day .. ", " .. zone } or nil }
    local found, head, map = Zones(id, zones, also, fish, secret)
    local left, top = Inside(id)
    if left then
        local right = { { tiles = tiles }, head }
        for _, line in ipairs(found) do right[#right + 1] = line end
        return { left, right }, top, LEFT_BOX
    end
    local sides, width = parts.Sides(book.HEIGHT - list.HEIGHTS.cards, found, tiles, secret and map and { id = map, places = {}, bare = true } or map, id)
    return sides, head, width
end

--------------------------------------------------------------------
-- Pools
--------------------------------------------------------------------

local POOL_COLUMNS = {
    { name = "Pool", get = function(p) return p.name end },
    { name = "Catches", width = 60, get = function(p) return p.catches end, text = function(p) return tostring(p.catches) end },
    { name = "Gold/h", width = 110, get = function(p) return p.goldPerHour end, text = function(p) return p.goldPerHour and Money(p.goldPerHour) end },
    { name = "Catches/h", width = 110, get = function(p) return p.perHour end, text = function(p) return p.perHour and ("%.0f"):format(p.perHour) end },
    { name = "per pool", width = 90, get = function(p) return p.perPool end, text = function(p) return p.perPool and Rate(p.perPool) end },
}

local function PoolName(p) return p.name end

local function PoolTable(pools, query, chosen)
    if #pools == 0 then return { { note = L("No pool fished yet (pools are found by hovering them).") } } end
    local lines = list.Table({ columns = POOL_COLUMNS, items = fm.Found(pools, query, PoolName), state = poolSort, again = book.Refresh,
        row = function(p) return { id = p.name, name = p.name, on = p.name == chosen, click = function() book.Toggle(p.name) end } end })
    local open = pools.open
    if open then
        lines[#lines + 1] = { name = L("Open water, to compare"), color = GREY, cells = { { text = "", width = 60 }, { text = Money(open.goldPerHour), width = 110 },
            { text = ("%.0f"):format(open.perHour), width = 110 }, { text = "", width = 90 } } }
    end
    return lines
end

-- The box of a pool: the zones it was fished in (a click shows the map of one) and what it held; at the right what the table does not say.
local function PoolBox(p, open)
    local zones, amounts, shown = {}, {}, nil
    for id, n in pairs(p.zones) do
        local info = C_Map.GetMapInfo(id)
        if info then zones[#zones + 1] = { id = id, name = info.name, n = n } end
    end
    table.sort(zones, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.name < b.name end)
    for _, z in ipairs(zones) do if shownZone[p.name] == z.id then shown = z end end
    shown = shown or zones[1]
    local lines = { { head = L("Zones") .. " " .. #zones, cells = { { text = L("Catches"), width = 76 } } } }
    for _, z in ipairs(zones) do
        lines[#lines + 1] = { name = z.name, on = z == shown, click = function() shownZone[p.name] = z.id; book.Refresh() end, cells = { { text = tostring(z.n), width = 76 } } }
    end
    for _, l in ipairs(p.loot) do amounts[l.id] = l.amount end
    for _, line in ipairs(parts.Loot(amounts, true)) do lines[#lines + 1] = line end
    local more = open and open.goldPerHour > 0 and p.goldPerHour and (p.goldPerHour / open.goldPerHour - 1) * 100
    local tiles = { { p.perCatch and Money(p.perCatch) or "-", "value per catch" }, { tostring(p.visits), "pools fished" },
        { more and ("%+.0f%%"):format(more) or "-", "to open water", tip = open and { title = L("Gold/h"), LF("Open water brings %s per hour", Money(open.goldPerHour)) } or nil } }
    local sides, width = parts.Sides(book.BOX, lines, tiles, shown and shown.id, p.loot[1] and p.loot[1].id)
    return { panel = sides, left = width }
end

--------------------------------------------------------------------
-- The tab
--------------------------------------------------------------------

local function Page(route, query)
    local pools = fm.JournalPools()
    local cards = { boxes = Boxes() }
    cards.fish, cards.rare = Fish()
    local view = (cards[route.view] or route.view == "pools") and route.view or "fish"
    local page = { views = { { "fish", L("Fish") .. " " .. #cards.fish }, { "rare", L("Trophies") .. " " .. #cards.rare }, { "boxes", L("Containers") .. " " .. #cards.boxes }, { "pools", L("Pools") .. " " .. #pools } }, view = view }
    if cards[view] then
        CardTable(page, cards[view], query, view, route.entry)
        return page
    end
    page.full = PoolTable(pools, query, route.entry)
    for _, p in ipairs(pools) do if p.name == route.entry then page.title, page.box = p.name, PoolBox(p, pools.open) end end
    return page
end

book.Add{ key = "collection", name = "Collection", icon = "Interface/Icons/INV_Misc_Note_02", order = 1, Page = Page }
