-- BookCollection.lua: the tab "Collection" of the journal: a card for each fish (Cards.lua) and each container, and the
-- pools. An entry is an item id, or the name of a pool.
local _, fm = ...
local L, LF = fm.L, fm.LF
local parts, list, book = fm.parts, fm.list, fm.book
local Money, Rate = parts.Money, parts.Rate
local GREY = list.GREY

local poolSort = { by = 3 }  -- gold per hour
local opened = {}            -- [item/zone] = true: the zones that show their sub-zones
local picked = {}            -- [item] = the zone its map shows

local function Go(entry, view) book.Go({ tab = "collection", entry = entry, view = view }) end

--------------------------------------------------------------------
-- Cards
--------------------------------------------------------------------

local function Card(id, n)
    local tier = fm.CardTier(n)
    return { id = id, n = n, tier = tier, name = tier and parts.Label(id) or "???", icon = tier and parts.Icon(id) or parts.QUESTION,
        click = function() Go(id) end }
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

-- a card not caught yet has no name to find
local function Search(cards, query)
    return fm.Found(cards, query, function(c) return c.tier and c.name or "" end)
end

local function CardTable(cards, query)
    local got, by = 0, {}
    for _, c in ipairs(cards) do
        if c.tier then got = got + 1; by[c.tier.key] = (by[c.tier.key] or 0) + 1 end
    end
    local tiles = { { ("%d/%d"):format(got, #cards), "collected" } }
    for i = #fm.CARD_TIERS, 1, -1 do
        local tier = fm.CARD_TIERS[i]
        tiles[#tiles + 1] = { tostring(by[tier.key] or 0), tier.name, tier.color }
    end
    local lines, row = { { tiles = tiles }, { gap = 4 } }, nil
    local found = Search(cards, query)
    for i, c in ipairs(found) do
        if (i - 1) % parts.PER_ROW == 0 then row = { cards = {} }; lines[#lines + 1] = row end
        row.cards[#row.cards + 1] = c
    end
    if #found == 0 then lines[#lines + 1] = { note = L(query ~= "" and "Nothing found." or "No container caught yet.") } end
    return lines
end

local function CardList(cards, id, view, query)
    local lines = { { head = L(fm.boxes.Is(id) and "Containers" or "Fish"), cells = { { text = L("Caught"), width = 70 } } } }
    for i, c in ipairs(Search(cards, query)) do
        lines[i + 1] = { name = c.name, icon = c.icon, dim = not c.tier, on = c.id == id, click = function() Go(c.id, view) end,
            cells = c.tier and { { text = tostring(c.n), width = 46, color = GREY } } or nil }
    end
    return lines
end

--------------------------------------------------------------------
-- The page of a card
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

local function WhereCaught(lines, id)
    local zones, mapped = CaughtIn(id), {}
    for _, z in ipairs(fm.spots.Zones(id)) do mapped[tonumber(z.key) or z.key] = z.key end
    if #zones == 0 then return end
    lines[#lines + 1] = { head = L("Where caught"), cells = { { text = "", width = 120 }, { text = L("Caught"), width = 60 }, { text = "", width = 70 } } }
    for _, z in ipairs(zones) do
        local map, key = z.id and mapped[z.id], id .. "/" .. z.name
        lines[#lines + 1] = { name = z.name, arrow = map and (opened[key] and "open" or "closed") or nil,
            click = map and function() opened[key] = not opened[key] or nil; book.Refresh() end or nil,
            cells = { { bar = z.n / zones[1].n, width = 120 }, { text = tostring(z.n), width = 60 },
                map and { text = L("Map"), width = 70, arrow = true, color = list.GOLD, click = function() picked[id] = map; Go(id, "map") end } or { text = "", width = 70 } } }
        if map and opened[key] then
            local _, subs = fm.spots.Fields(id, map)
            for _, s in ipairs(subs) do
                lines[#lines + 1] = { name = s.key ~= "" and s.key or L("(no sub-zone)"), indent = 24, color = GREY,
                    cells = { { text = tostring(s.n), width = 60 }, { text = "", width = 70 } } }
            end
        end
    end
end

local function Overview(card, inside)
    local id, tier = card.id, card.tier
    if not tier then return { { title = "???", sub = L("Locked"), icon = parts.QUESTION }, { gap = 6 }, { note = L("Catch this fish once to unlock its card.") } } end
    local nextTier = fm.CardNext(card.n)
    local price = parts.Price(id)
    local lines = {
        { title = card.name, sub = L(tier.name) .. ", " .. (nextTier and LF("%d to %s", nextTier.n - card.n, L(nextTier.name)) or L("Complete")), icon = card.icon },
        { gap = 6 },
        { progress = nextTier and (card.n - tier.n) / (nextTier.n - tier.n) or 1, color = nextTier and nextTier.color or tier.color },
        { tiles = { { tostring(card.n), "caught" }, { price and Money(price) or "-", "average price" }, { price and Money(price * card.n) or "-", "total worth" },
            { tostring(#CaughtIn(id)), "zones" } } },
        { gap = 6 },
    }
    if inside and #inside.list > 0 then
        lines[#lines + 1] = { head = L("Inside"), cells = { { text = LF("%d opened", inside.opens), width = 220, color = GREY } } }
        for _, item in ipairs(inside.list) do
            local row = parts.Item(item.id)
            row.cells = { { text = item.text, width = 220 } }
            lines[#lines + 1] = row
        end
        lines[#lines + 1] = { gap = 8 }
    end
    WhereCaught(lines, id)
    local head, cook
    if fm.CookLines then head, cook = fm.CookLines(id) end -- (an "and" would keep only the first value)
    if head then -- what cooking it would bring
        lines[#lines + 1] = { gap = 8 }
        lines[#lines + 1] = { head = head }
        for _, row in ipairs(cook) do lines[#lines + 1] = { name = row[1], cells = { { text = row[2], width = 230 } } } end
    end
    return lines
end

-- When it was caught: its share of all catches, and in each zone the chance per cast. Not for trophy and tournament fish
-- (data.TIME_FISH): their few catches say nothing.
local function TimeOfDay(card)
    local lines, id = { { title = card.name, sub = L("Hours of the server clock"), icon = card.icon }, { gap = 6 } }, card.id
    local times = fm.CatchTimes(id) or {}
    if times.hours then
        lines[#lines + 1] = { head = L("All zones: share of all catches"), cells = { { text = L("by hour"), width = 90, color = GREY } } }
        lines[#lines + 1] = { chart = times.hours }
    end
    if times.months then
        lines[#lines + 1] = { head = L("All zones: share of all catches"), cells = { { text = L("by month"), width = 90, color = GREY } } }
        lines[#lines + 1] = { chart = times.months }
    end
    local zones = {}
    if (fm.data.TIME_FISH or {})[id] or (fm.data.CLAMS or {})[id] then
        for map, zb in pairs(fm.db.zoneBites or {}) do
            local n = zb.casts and zb.fish and parts.Sum(zb.fish[id]) or 0
            if n > 0 then
                local info = C_Map.GetMapInfo(tonumber(map))
                zones[#zones + 1] = { name = info and info.name or "?", zb = zb, n = n }
            end
        end
        table.sort(zones, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.name < b.name end)
    end
    for _, z in ipairs(zones) do
        lines[#lines + 1] = { head = LF("%s: chance per cast", z.name), cells = { { text = LF("%d casts counted", parts.Sum(z.zb.casts)), width = 160, color = GREY } } }
        lines[#lines + 1] = { chart = parts.Hours(z.zb.casts, function(h) return z.zb.fish[id][h] or 0 end) }
    end
    if #lines == 2 then lines[3] = { note = L("No catch with a time recorded yet.") } end
    return lines
end

--------------------------------------------------------------------
-- Pools
--------------------------------------------------------------------

local POOL_COLUMNS = {
    { name = "Pool", get = function(p) return p.name end },
    { name = "Catches", width = 90, get = function(p) return p.catches end, text = function(p) return tostring(p.catches) end },
    { name = "Gold/h", width = 110, get = function(p) return p.goldPerHour end, text = function(p) return p.goldPerHour and Money(p.goldPerHour) end },
    { name = "Catches/h", width = 110, get = function(p) return p.perHour end, text = function(p) return p.perHour and ("%.0f"):format(p.perHour) end },
    { name = "per pool", width = 90, get = function(p) return p.perPool end, text = function(p) return p.perPool and Rate(p.perPool) end },
}

local function PoolName(p) return p.name end

local function PoolTable(pools, query)
    if #pools == 0 then return { { note = L("No pool fished yet (pools are found by hovering them).") } } end
    local lines = list.Table({ columns = POOL_COLUMNS, items = fm.Found(pools, query, PoolName), state = poolSort, again = book.Refresh,
        row = function(p) return { id = p.name, name = p.name, click = function() Go(p.name) end } end })
    local open = pools.open
    if open then
        lines[#lines + 1] = { name = L("Open water, to compare"), color = GREY, cells = { { text = "", width = 90 }, { text = Money(open.goldPerHour), width = 110 },
            { text = ("%.0f"):format(open.perHour), width = 110 }, { text = "", width = 90 } } }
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

local function CardPage(route, cards, query)
    local card
    for _, c in ipairs(cards) do if c.id == route.entry then card = c end end
    if not card then return nil end
    local id, isBox = card.id, fm.boxes.Is(card.id)
    local zones = card.tier and fm.spots.Zones(id) or {}
    local views = { { "overview", L("Overview") } }
    if #zones > 0 then views[#views + 1] = { "map", L("Map") } end
    if card.tier then views[#views + 1] = { "time", L("Time of day") } end
    local view = "overview"
    for _, v in ipairs(views) do if v[1] == route.view then view = route.view end end
    local page = { title = card.name, views = views, view = view }
    if view == "map" then
        local shown = zones[1]
        for _, z in ipairs(zones) do if z.key == picked[id] then shown = z end end
        page.map = fm.spots.MapOf(shown.key, id)
        page.choose = { text = shown.name .. "  " .. shown.n, click = function(button)
            local items = {}
            for i, z in ipairs(zones) do items[i] = { key = z.key, name = z.name, note = tostring(z.n) } end
            fm.Pick({ title = L("Zone"), items = items, chosen = shown.key, anchor = button, pick = function(item) picked[id] = item.key; book.Refresh() end })
        end }
        return page
    end
    page.list = CardList(cards, id, route.view, query)
    page.detail = view == "time" and TimeOfDay(card) or Overview(card, isBox and fm.ContainerContents(id) or nil)
    return page
end

local function Page(route, query)
    if type(route.entry) == "number" then
        local page = CardPage(route, fm.boxes.Is(route.entry) and Boxes() or Fish(), query)
        if page then return page end
    end
    local pools = fm.JournalPools()
    if type(route.entry) == "string" then
        local lines, chosen = { { head = L("Pool"), cells = { { text = L("Catches"), width = 90 } } } }, nil
        for _, p in ipairs(pools) do if p.name == route.entry then chosen = p end end
        for i, p in ipairs(list.Sort(fm.Found(pools, query, PoolName), POOL_COLUMNS, poolSort)) do
            lines[i + 1] = { id = p.name, name = p.name, on = p == chosen, click = function() Go(p.name) end, cells = { { text = tostring(p.catches), width = 46, color = GREY } } }
        end
        if chosen then return { title = chosen.name, list = lines, detail = PoolPage(chosen, pools.open) } end
    end
    local fish, boxes = Fish(), Boxes()
    local view = (route.view == "boxes" or route.view == "pools") and route.view or "fish"
    return { views = { { "fish", L("Fish") .. " " .. #fish }, { "boxes", L("Containers") .. " " .. #boxes }, { "pools", L("Pools") .. " " .. #pools } }, view = view,
        full = view == "pools" and PoolTable(pools, query) or CardTable(view == "boxes" and boxes or fish, query) }
end

book.Add{ key = "collection", name = "Collection", icon = "Interface/Icons/INV_Misc_Note_02", order = 2, Page = Page,
    TableView = function(entry) return type(entry) == "string" and "pools" or type(entry) == "number" and fm.boxes.Is(entry) and "boxes" or nil end }
