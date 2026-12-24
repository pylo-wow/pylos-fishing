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
            lines[#lines + 1] = { panel = Overview(shown), of = shown.id, close = shown.click, color = shown.tier and shown.tier.color or GREY }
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

-- The columns; the box under a card has two sides.
local WIDE = { caught = 48, bar = 80, pools = 64, open = 84, map = 44, inside = 110, cook = 170 }
local LEFT = 418                  -- the left side
local MOST = 6                    -- lines of a list in the box, so that it fits the window
local all = {}                    -- [list] = true: it shows all of them

-- How many of the n lines of a list are shown, and the line for the others.
local function Few(n, key)
    if n <= MOST then return n end
    local on = all[key]
    return on and n or MOST - 1, { id = key, name = on and L("Show less") or LF("Show all %d", n), arrow = on and "open" or "closed", color = list.GOLD,
        click = function() all[key] = not on or nil; book.Refresh() end }
end

-- in how many places its pools can appear, and whether it bites in open water; a fish only
local function Waters(id, map)
    local places, own = nil, nil
    if map then places, own = fm.poolMap.Fish(map) end
    local n, open = places and places[id], false
    for _, fish in ipairs(fm.zoneFish[map] or {}) do open = open or fish == id end
    for _, field in ipairs(map and fm.spots.Fields(id, map) or {}) do open = open or field.open > 0 end
    return { text = n and LF(own and "%d own" or n == 1 and "%d place" or "%d places", n) or "-", width = WIDE.pools, color = not n and GREY or nil },
        { text = open and L("yes") or "-", width = WIDE.open, color = open and list.GREEN or GREY }
end

-- the map of a zone with this fish chosen; none where it could not show the fish
local function MapCell(id, map)
    if not (map and fm.spots.OnMap(map)[id]) then return { text = "", width = WIDE.map } end
    return { text = L("Map"), width = WIDE.map, arrow = true, color = list.GOLD, click = function() book.Go({ tab = "zones", entry = map, view = "map", fish = id }) end }
end

local function WhereCaught(id, zones)
    local lines = {}
    if #zones == 0 then return lines end
    local fish = fm.data.IS_FISH[id]
    lines[#lines + 1] = { head = L("Where caught"), cells = fish and { { text = L("Caught"), width = WIDE.caught }, { text = L("Pools"), width = WIDE.pools },
        { text = L("Open water"), width = WIDE.open }, { text = "", width = WIDE.map } } or { { text = "", width = WIDE.bar }, { text = L("Caught"), width = WIDE.caught }, { text = "", width = WIDE.map } } }
    local n, rest = Few(#zones, id .. "/caught")
    for i = 1, n do
        local z = zones[i]
        local fold, _, subs = id .. "/" .. z.name, fm.spots.Fields(id, z.id)
        local go = MapCell(id, z.id)
        local cells = { { bar = z.n / zones[1].n, width = WIDE.bar }, { text = tostring(z.n), width = WIDE.caught }, go }
        if fish then
            local pools, open = Waters(id, z.id)
            cells = { { text = tostring(z.n), width = WIDE.caught }, pools, open, go }
        end
        lines[#lines + 1] = { name = z.name, arrow = subs[1] and (opened[fold] and "open" or "closed") or nil,
            click = subs[1] and function() opened[fold] = not opened[fold] or nil; book.Refresh() end or nil,
            cells = cells }
        if opened[fold] then
            for _, s in ipairs(subs) do
                lines[#lines + 1] = { name = s.key ~= "" and s.key or L("(no sub-zone)"), indent = 24, color = GREY,
                    cells = fish and { { text = tostring(s.n), width = WIDE.caught }, { text = "", width = WIDE.pools }, { text = "", width = WIDE.open }, { text = "", width = WIDE.map } }
                        or { { text = tostring(s.n), width = WIDE.caught }, { text = "", width = WIDE.map } } }
            end
        end
    end
    lines[#lines + 1] = rest
    return lines
end

local function AlsoFound(id, also)
    local lines = {}
    if #also == 0 then return lines end
    lines[#lines + 1] = { head = L("Also found in"), count = #also,
        cells = { { text = L("Pools"), width = WIDE.pools }, { text = L("Open water"), width = WIDE.open }, { text = "", width = WIDE.map } } }
    local n, rest = Few(#also, id .. "/also")
    for i = 1, n do
        local z = also[i]
        local pools, open = Waters(id, z.id)
        lines[#lines + 1] = { name = z.name, color = GREY, cells = { pools, open, MapCell(id, z.id) } }
    end
    lines[#lines + 1] = rest
    return lines
end

local function Inside(id)
    local inside, lines = fm.boxes.Is(id) and fm.ContainerContents(id), {}
    if not inside or #inside.list == 0 then return lines end
    lines[#lines + 1] = { head = L("Inside"), cells = { { text = LF("%d opened", inside.opens), width = WIDE.inside, color = GREY } } }
    local n, rest = Few(#inside.list, id .. "/inside")
    for i = 1, n do
        local item = inside.list[i]
        local row = parts.Item(item.id)
        row.cells = { { text = item.text, width = WIDE.inside } }
        lines[#lines + 1] = row
    end
    lines[#lines + 1] = rest
    return lines
end

local function Cooked(id) -- what cooking it would bring
    local head, cook
    if fm.CookLines then head, cook = fm.CookLines(id) end -- (an "and" would keep only the first value)
    if not head then return {} end
    local lines = { { head = head } }
    for _, row in ipairs(cook) do lines[#lines + 1] = { name = row[1], cells = { { text = row[2], width = WIDE.cook } } } end
    return lines
end

-- the lines of the box under a card
function Overview(card)
    local id = card.id
    if not card.tier then return { { title = "???", sub = L("Locked"), icon = parts.QUESTION }, { gap = 6 }, { note = L("Catch this fish once to unlock its card.") } } end
    local price = parts.Price(id)
    local zones = CaughtIn(id)
    local also = fm.data.IS_FISH[id] and AlsoIn(id, zones) or {}
    local tiles = { { tostring(card.n), "caught" }, { price and Money(price) or "-", "average price" } }
    if fm.data.IS_FISH[id] then
        local bites = fm.data.BITES[id]
        if bites == nil then bites = "any time" end
        tiles[3] = { bites and L(bites) or "?", "bites" }
    end
    tiles[#tiles + 1] = { #also > 0 and #zones .. "/" .. #zones + #also or tostring(#zones), "zones" }
    local left, right, cook = Inside(id), WhereCaught(id, zones), Cooked(id)
    if #left == 0 then left, right = right, AlsoFound(id, also) end
    if #right > 0 and #cook > 0 then right[#right + 1] = { gap = 8 } end
    for _, line in ipairs(cook) do right[#right + 1] = line end
    return { { title = card.name, icon = card.icon, stats = tiles }, { gap = 6 }, { pair = { left, right }, left = LEFT } }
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
