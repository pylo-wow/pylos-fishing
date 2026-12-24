-- BookCollection.lua: the tab "Collection" of the journal: a card for each fish (Cards.lua) and each container, and the
-- pools. The open card is the route's fish, it has no page of its own; an entry is the name of a pool.
local _, fm = ...
local L, LF = fm.L, fm.LF
local parts, list, book = fm.parts, fm.list, fm.book
local Money, Rate = parts.Money, parts.Rate
local GREY = list.GREY

local poolSort = { by = 3 }  -- gold per hour
local level = {}             -- ["fish" or "boxes"] = the tile chosen over the cards: the key of a tier, or "all" caught; nil: every card
local opened = {}            -- [item/zone] = true: the zones that show their sub-zones

local function Go(entry) book.Go({ tab = "collection", entry = entry }) end

--------------------------------------------------------------------
-- Cards
--------------------------------------------------------------------

local function Card(id, n)
    local tier, stars = fm.CardTier(n)
    return { id = id, n = n, tier = tier, stars = stars, name = tier and parts.Label(id) or "???", icon = tier and parts.Icon(id) or parts.QUESTION,
        click = function()
            local r = book.Route()
            book.Go({ tab = "collection", view = r.view, fish = r.fish ~= id and id or nil })
        end }
end

-- the most caught first; the same count stays in the order it came in
local function InOrder(cards)
    for i, c in ipairs(cards) do c.order = i end
    table.sort(cards, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.order < b.order end)
    return cards
end

local function Fish()
    local out = {}
    for i, c in ipairs(fm.Cards()) do out[i] = Card(c.id, c.n) end
    return InOrder(out)
end

local function Boxes() -- only those with data
    local out = {}
    for i, c in ipairs(fm.JournalContainers()) do out[i] = Card(c.id, fm.FishCaught(c.id)) end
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
            local sides, top, left = Overview(shown, i <= parts.PER_ROW)
            lines[#lines + 1] = { panel = sides, top = top, left = left, of = shown.id, close = shown.click, color = shown.tier and shown.tier.color or GREY }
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
local AROUND, BESIDE = 20, 50 -- what the edges, the space between the sides and the room of the scroll bars take of the box: in height, in width
local chosen = {} -- [fish] = the zone whose map is shown

-- in how many places its pools can appear; a fish only
local function Pools(id, map)
    local places, own = nil, nil
    if map then places, own = fm.poolMap.Fish(map) end
    local n = places and places[id]
    return { text = n and LF(own and "%d own" or n == 1 and "%d place" or "%d places", n) or "-", width = WIDE.pools, color = not n and GREY or nil }
end

local function BigMap(id, map) book.Go({ tab = "zones", entry = map, view = "map", fish = id }) end

-- the map of a zone with this container chosen; none where it could not show it
local function MapCell(id, map)
    if not (map and fm.spots.OnMap(map)[id]) then return { text = "", width = WIDE.map } end
    return { text = L("Map"), width = WIDE.map, arrow = true, color = list.GOLD, click = function() BigMap(id, map) end }
end

-- the small map: the zone with the waters and pools of this fish, `width` wide; if none are known for it (the trophy fish), with all of them
local small
local function SmallMap(id, map, width)
    if not small then
        small = CreateFrame("Frame", nil, book.Frame())
        fm.spots.MakeMap(small, function() BigMap(small.map.item, small.map.id) end)
    end
    fm.spots.DrawMap(small, fm.spots.MapOf(map, fm.spots.OnMap(map)[id] and id or nil), width)
    return { host = small, height = fm.spots.Height(width) }
end

-- Every zone, first those it was caught in, then the others the fish is known for; the head of the list; the zone on the map. A click on a
-- zone of a fish shows its map, the sign before it folds out its sub-zones. A container has only the count and a link to the map.
local function Zones(id, zones, also, fish)
    local lines, shown, known = {}, nil, false -- known: some map can show where it is caught
    for _, of in ipairs({ zones, also }) do for _, z in ipairs(of) do known = known or z.id and fm.spots.OnMap(z.id)[id] end end
    local function Cells(n, pools, go)
        if not fish then return { { text = n, width = WIDE.caught }, go or { text = "", width = WIDE.map } } end
        return { { text = n, width = WIDE.caught }, pools or { text = "", width = WIDE.pools } }
    end
    local function Row(z, line, n)
        lines[#lines + 1] = line
        if not fish then line.cells = Cells(n, nil, MapCell(id, z.id)) return end
        line.cells = Cells(n, Pools(id, z.id))
        if z.id and (not known or fm.spots.OnMap(z.id)[id]) then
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
-- first: it is open in the first row, the tiles stay over it, so the box is lower.
function Overview(card, first)
    local id = card.id
    if not card.tier then return { { { note = L("Catch this fish once to unlock its card.") } }, {} }, nil, LEFT_BOX end
    local fish, price, zones = fm.data.IS_FISH[id], parts.Price(id), CaughtIn(id)
    local tiles = { { price and Money(price) or "-", "average price" } }
    if fish then
        local bites = fm.data.BITES[id]
        if bites == nil then bites = "any time" end
        tiles[2] = { bites and L(bites) or "?", "bites" }
    end
    if fm.CookLines then
        local title, cook, best = fm.CookLines(id)
        if title then -- the recipes are in its tooltip
            local tip = { title = title }
            for i, row in ipairs(cook) do tip[i] = row[1] .. ": " .. row[2] end
            tiles[#tiles + 1] = { best or "-", "craft profit", tip = tip }
        end
    end
    local right = { { tiles = tiles, short = 24 } } -- beside the cross
    local found, head, map = Zones(id, zones, fish and AlsoIn(id, zones) or {}, fish)
    local left, top = Inside(id)
    if left then
        right[2] = head
        for _, line in ipairs(found) do right[#right + 1] = line end
        return { left, right }, top, LEFT_BOX
    end
    -- the map is as high as the box leaves room under its tiles, the zones have what is left of the width
    local high = book.HEIGHT - list.HEIGHTS.cards - (first and list.HEIGHTS.tiles + 4 or 0) - AROUND - list.HEIGHTS.tiles
    local width = math.floor(high * 1.5)
    if map then right[2] = SmallMap(id, map, width) end
    return { found, right }, head, book.WIDTH - BESIDE - width
end

--------------------------------------------------------------------
-- Pools
--------------------------------------------------------------------

local POOL_COLUMNS = {
    { name = "Pool", get = function(p) return p.name end },
    { name = "Catches", width = 60, beside = true, get = function(p) return p.catches end, text = function(p) return tostring(p.catches) end },
    { name = "Gold/h", width = 110, get = function(p) return p.goldPerHour end, text = function(p) return p.goldPerHour and Money(p.goldPerHour) end },
    { name = "Catches/h", width = 110, get = function(p) return p.perHour end, text = function(p) return p.perHour and ("%.0f"):format(p.perHour) end },
    { name = "per pool", width = 90, get = function(p) return p.perPool end, text = function(p) return p.perPool and Rate(p.perPool) end },
}

local function PoolName(p) return p.name end

local function PoolTable(pools, query, chosen) -- with a chosen one: the list beside its page
    local beside = chosen ~= nil
    if #pools == 0 then return { { note = L("No pool fished yet (pools are found by hovering them).") } } end
    local lines = list.Table({ columns = POOL_COLUMNS, items = fm.Found(pools, query, PoolName), state = poolSort, again = book.Refresh, beside = beside,
        row = function(p) return { id = p.name, name = p.name, on = p == chosen, click = function() Go(p.name) end } end })
    local open = pools.open
    if open then
        lines[#lines + 1] = { name = L("Open water, to compare"), color = GREY, cells = not beside and { { text = "", width = 60 }, { text = Money(open.goldPerHour), width = 110 },
            { text = ("%.0f"):format(open.perHour), width = 110 }, { text = "", width = 90 } } or nil }
    end
    return lines
end

local function PoolPage(p, open)
    local lines = { { title = p.name, sub = open and LF("Open water brings %s per hour", Money(open.goldPerHour)) or nil, icon = "Interface/Icons/INV_Fishingpole_02" }, { gap = 6 },
        { tiles = { { p.goldPerHour and Money(p.goldPerHour) or "-", "gold per hour" }, { p.perHour and ("%.0f"):format(p.perHour) or "-", "catches per hour" },
            { tostring(p.catches), "catches" }, { p.perPool and Rate(p.perPool) or "-", "per pool" } } }, { gap = 6 },
        { head = L("Loot"), cells = { { text = "", width = 120 }, { text = L("Count"), width = 60 }, { text = L("Share"), width = 60 } } } }
    for _, l in ipairs(p.loot) do
        local row = parts.Item(l.id)
        row.cells = { { bar = l.pct / 100, width = 120 }, { text = tostring(l.amount), width = 60 }, { text = ("%.0f%%"):format(l.pct), width = 60, color = GREY } }
        lines[#lines + 1] = row
    end
    if #p.loot == 0 then lines[#lines + 1] = { note = L("Nothing caught yet.") } end
    return lines
end

--------------------------------------------------------------------
-- The tab
--------------------------------------------------------------------

local function Page(route, query)
    local pools = fm.JournalPools()
    if type(route.entry) == "string" then
        local chosen
        for _, p in ipairs(pools) do if p.name == route.entry then chosen = p end end
        if chosen then return { title = chosen.name, list = PoolTable(pools, query, chosen), detail = PoolPage(chosen, pools.open) } end
    end
    local fish, boxes = Fish(), Boxes()
    local view = (route.view == "boxes" or route.view == "pools") and route.view or "fish"
    local page = { views = { { "fish", L("Fish") .. " " .. #fish }, { "boxes", L("Containers") .. " " .. #boxes }, { "pools", L("Pools") .. " " .. #pools } }, view = view }
    if view == "pools" then page.full = PoolTable(pools, query) else CardTable(page, view == "boxes" and boxes or fish, query, view, route.fish) end
    return page
end

book.Add{ key = "collection", name = "Collection", icon = "Interface/Icons/INV_Misc_Note_02", order = 1, Page = Page,
    TableView = function(entry) return entry and "pools" or nil end }
