-- BookZones.lua: the tab "Zones" of the journal, with the pools as its second view (BookPools.lua). The table compares all zones; the box of the open one shows what
-- decides a trip and its map, its catches, its waters and sub-zones and the gear it asks for (the part of the route). An entry is a map id (or the name of a zone
-- without one), "map:area" for a sub-zone with a skill of its own, or "here": where you stand, it goes with you.
local _, fm = ...
local L, LF = fm.L, fm.LF
local parts, list, book = fm.parts, fm.list, fm.book
local Money, Percent = parts.Money, parts.Percent
local GREY = list.GREY

local HERE = "here"
local tableSort = { by = 2 }       -- gold per hour in open water
local newOpen = false          -- the zones not fished yet are shown
local filter = nil                 -- the camp buff the catches are shown for
local group = nil                  -- waters, sub-zones or pools
local opened = {}                  -- [key] = true: the places that show their items
local missingShut = false          -- the fish not caught in the zone yet are folded
local showAll = {}                 -- the groups of the gear with every item

--------------------------------------------------------------------
-- The zones
--------------------------------------------------------------------

local names = {} -- [map id] = its name; the game's, it does not change
local function MapName(id)
    if names[id] == nil and type(id) == "number" then
        local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(id)
        names[id] = info and info.name or nil
    end
    return names[id]
end

-- in saved data a map id may have become a text
local function At(saved, id) return saved and id and (saved[id] or saved[tostring(id)]) end

local function Gold(z) return z.journal and z.journal.goldPerHour or 0 end

-- Every zone: { id, name, casts, catches, recent = its record with the last casts, items, journal = its sessions (fm.JournalZones), fished, subs =
-- { { key, name } } with a skill of their own }: the fished ones, the most gold per hour first, and the others by name.
local function Zones()
    local by, fished, new, seen = {}, {}, {}, {}
    local function Zone(id, name)
        id = tonumber(id) or id
        local z = by[id]
        if not z then
            z = { id = id, casts = 0, catches = 0, items = {}, fished = true, subs = {} }
            by[id], fished[#fished + 1] = z, z
        end
        z.name = z.name or name
        return z
    end
    for key, c in pairs(fm.db.zoneStats or {}) do
        local z = Zone(c.mapID or key, c.name)
        z.casts, z.catches, z.recent, z.items = c.casts or 0, c.catches or 0, c, c.items or {}
    end
    for _, j in ipairs(fm.JournalZones()) do if j.mapID then Zone(j.mapID, j.name).journal = j end end
    for _, z in ipairs(fished) do z.open, z.pools = fm.rates.Zone(z.id) end
    for _, z in ipairs(fished) do
        z.name = z.name or MapName(z.id) or L("map") .. " " .. tostring(z.id)
        seen[z.name] = true
    end
    local ids = {}
    for id in pairs(fm.data.ZONE_BASE or {}) do if not by[id] then ids[#ids + 1] = id end end
    table.sort(ids)
    for _, id in ipairs(ids) do -- a zone with two maps is there once
        local name = MapName(id)
        if name and not seen[name] then
            seen[name], by[id] = true, { id = id, name = name, casts = 0, catches = 0, items = {}, subs = {} }
            new[#new + 1] = by[id]
        end
    end
    for id, areas in pairs(fm.data.SUBZONE_BASE or {}) do
        for area in pairs(by[id] and areas or {}) do
            local name = C_Map.GetAreaInfo(area)
            if name then table.insert(by[id].subs, { key = id .. ":" .. area, name = name }) end
        end
        if by[id] then table.sort(by[id].subs, function(a, b) return a.name < b.name end) end
    end
    table.sort(fished, function(a, b)
        if Gold(a) ~= Gold(b) then return Gold(a) > Gold(b) end
        if a.casts ~= b.casts then return a.casts > b.casts end
        return a.name < b.name
    end)
    table.sort(new, function(a, b) return a.name < b.name end)
    return fished, new, by
end

local function Safe(id, sub)
    if type(id) ~= "number" then return nil end
    local _, safe = fm.skill.NeedsOf(id, sub)
    return safe
end

local function Here()
    local id, name = fm.Whereabouts()
    local sub = GetSubZoneText and GetSubZoneText() or ""
    return id, name, sub ~= "" and sub ~= name and sub or nil
end

-- What an entry stands for: its zone, `sub` = the sub-zone the gear is asked for, `place` for the skill check (nil: here).
local function Resolve(entry, by)
    if entry == HERE then
        local id, name, sub = Here()
        return by[id] or { id = id, name = name, casts = 0, catches = 0, items = {}, subs = {} }, sub, nil
    end
    local map = type(entry) == "string" and tonumber(entry:match("^(%d+):%d+$"))
    if map and by[map] then
        for _, sub in ipairs(by[map].subs) do if sub.key == entry then return by[map], sub.name, { map = map, sub = sub.name } end end
    end
    return by[entry], nil, { map = entry }
end

--------------------------------------------------------------------
-- The table
--------------------------------------------------------------------

local function Go(entry, part) book.Go({ tab = "zones", view = book.Route().view, entry = entry, part = part }) end

-- the gold per hour of Rates.lua, grey while it is still mostly luck
local function PerHour(rate)
    if rate and rate.perHour then return Money(rate.perHour), not rate.sure and GREY or nil end
end

local function Columns()
    return {
        { name = "Zone", get = function(z) return z.name end },
        { name = "Open water", width = 100, get = function(z) return z.open and z.open.perHour end, text = function(z) return PerHour(z.open) end },
        { name = "Pools", width = 84, get = function(z) return z.pools and z.pools.perHour end, text = function(z) return PerHour(z.pools) end },
        { name = "Time", width = 92, get = function(z) return z.journal and z.journal.seconds end, text = function(z) return z.journal and fm.Duration(z.journal.seconds) end },
        { name = "Sessions", width = 74, get = function(z) return z.journal and z.journal.n end, text = function(z) return z.journal and tostring(z.journal.n) end },
        { name = "Safe from", width = 74, get = function(z) return Safe(z.id) end, text = function(z) local safe = Safe(z.id); return safe and tostring(safe) end },
    }
end

local lastOpen -- the open zone when the table was last drawn

local function ZoneTable(fished, new, query, entry)
    local columns = Columns()
    if entry ~= lastOpen then
        lastOpen = entry
        for _, z in ipairs(new) do newOpen = newOpen or z.id == entry end -- the chosen one can be seen
    end
    local function Name(z) return z.name end
    local function Row(z, color)
        local on = entry == z.id
        return { id = z.id, name = z.name, color = color, on = on, click = function() book.Toggle(on and book.Route().entry or z.id) end } -- open as "here" or a sub-zone too
    end
    local lines = list.Table({ columns = columns, items = fm.Found(fished, query, Name), state = tableSort, again = book.Refresh,
        row = function(z) return Row(z) end })
    if #fished == 0 then lines[2] = { note = L("No zone has data yet. Cast a line, and this table fills.") } end
    new = fm.Found(new, query, Name)
    if #new > 0 then
        local open = newOpen or query ~= ""
        lines[#lines + 1] = { head = L("Not fished yet"), count = #new, arrow = open and "open" or "closed", click = function() newOpen = not newOpen; book.Refresh() end }
        local more = open and list.Table({ columns = columns, items = new, state = tableSort, again = book.Refresh,
            row = function(z) return Row(z, GREY) end }) or {}
        for i = 2, #more do lines[#lines + 1] = more[i] end
    end
    return lines
end

--------------------------------------------------------------------
-- Overview
--------------------------------------------------------------------

local function SubZones(id)
    local subs = {}
    for name, s in pairs(At(fm.db.subFishing, id) or {}) do
        subs[#subs + 1] = { key = name, sub = name, name = name ~= "" and name or L("(no sub-zone)"), casts = s.casts or 0, catches = s.catches or 0,
            recent = s, items = s.items or {} }
    end
    table.sort(subs, function(a, b) if a.casts ~= b.casts then return a.casts > b.casts end return a.name < b.name end)
    return subs
end

local MOST = 5

local function MostVisited(z)
    local subs = SubZones(z.id)
    local rows = { { head = L("Most visited"), click = #subs > 0 and function() group = "subs"; Go(book.Route().entry, "places") end or nil,
        cells = #subs > 0 and { { text = LF("all %d", #subs), width = 70, arrow = true, color = GREY } } or nil } }
    for i = 1, math.min(MOST, #subs) do
        local s = subs[i]
        rows[#rows + 1] = { name = s.name, cells = { { text = tostring(s.casts), width = 40 }, { text = Percent(s.catches, s.casts), width = 40, color = GREY } },
            tip = { title = s.name, LF("%d casts, %s caught", s.casts, Percent(s.catches, s.casts)) } }
    end
    if #subs == 0 then rows[2] = { note = L("Nothing counted yet.") } end
    return rows
end

-- Open water and pools apart, and from how many pools an hour they are the better choice.
local function Rates(z)
    local lines = { { head = L("Water"), cells = { { text = L("Gold/h"), width = 64 }, { text = L("rare finds"), width = 88 }, { text = L("counted"), width = 70 } } } }
    for _, side in ipairs({ { "Open water", z.open }, { "Pools", z.pools } }) do
        local rate, text, color = side[2], PerHour(side[2])
        lines[#lines + 1] = { name = L(side[1]), cells = { { text = text or "-", width = 64, color = color },
            { text = text and rate.rarePerHour > 0 and Money(rate.rarePerHour) or "-", width = 88, color = GREY },
            { text = rate and (rate.pools > 0 and LF(rate.pools == 1 and "%d pool" or "%d pools", rate.pools) or fm.Duration(rate.secs)) or "-", width = 70, color = GREY } },
            tip = { title = L(side[1]), L("With the way between the pools. A container counts with what is in it on average."),
                L("Rare finds are in fewer than 1 of 50 catches. Grey: less than an hour, still mostly luck.") } }
    end
    if z.pools and z.pools.perPool then
        local even = fm.rates.Even(z.open, z.pools)
        lines[#lines + 1] = { advice = LF("One pool gives %s, you find %d an hour.", Money(z.pools.perPool), z.pools.pools / z.pools.secs * 3600 + 0.5)
            .. (even and " " .. LF("Pools pay off here from %d an hour.", even) or "") }
    end
    return lines
end

-- What the table does not say; the map stands beside it.
local function Overview(z, sub, place)
    local id = type(z.id) == "number" and z.id or nil
    local tile, j = fm.SkillTile(id, sub), z.journal
    local away, of = fm.RecentEscapes(z.recent)
    local lines = { { tiles = { { j and j.catches > 0 and Money(j.value / j.catches) or "-", "value per catch" },
        { of > 0 and Percent(away, of) or "-", "got away", tip = of > 0 and { title = L("got away"), LF("last %d casts", of) } or nil }, { (tile[3] or "") .. tile[1], tile[2] } } } }
    if id then lines[2] = { advice = (fm.check.Hint(fm.check.Look(place))) } end
    if z.casts > 0 then
        for _, more in ipairs({ Rates(z), parts.Most(z.items, MOST, function() Go(book.Route().entry, "loot") end), MostVisited(z) }) do
            for _, line in ipairs(more) do lines[#lines + 1] = line end
        end
    end
    return parts.Sides(book.BOX - list.STRIP, lines, nil, id)
end

--------------------------------------------------------------------
-- Catches: all, or those with a camp buff on
--------------------------------------------------------------------

-- The fish of the zone still to catch there. One without a card is not named, as in the collection.
local function Missing(lines, z)
    local known, ids = fm.spots.Known(z.id), {}
    for _, id in ipairs(fm.data.FISH) do if known[id] and (z.items[id] or 0) == 0 then ids[#ids + 1] = id end end
    if #ids == 0 then return end
    lines[#lines + 1] = { gap = 8 }
    lines[#lines + 1] = { head = L("Not caught here yet"), count = #ids, arrow = missingShut and "closed" or "open",
        click = function() missingShut = not missingShut; book.Refresh() end, cells = { { text = L("Each"), width = 66, color = GREY }, { text = "", width = 76 } } }
    if missingShut then return end
    local secret = 0
    for _, id in ipairs(ids) do
        if fm.FishCaught(id) > 0 then
            local row, price = parts.Item(id), fm.worth.Usual(id)
            row.color, row.cells = GREY, { { text = price and Money(price) or "-", width = 66, color = GREY }, { text = "", width = 76 } }
            lines[#lines + 1] = row
        else
            secret = secret + 1
        end
    end
    for _ = 1, secret do lines[#lines + 1] = { name = "???", icon = parts.QUESTION, color = GREY } end
end

local function Catches(z)
    local items, switch = z.items, { { name = L("All catches"), on = true, click = function() filter = nil; book.Refresh() end } }
    for _, buff in ipairs(fm.data.CAMP_BUFFS) do
        local c = At((fm.db.campFishing or {})[buff[1]], z.id)
        if c and (c.casts or 0) > 0 then
            local on = filter == buff[1]
            switch[#switch + 1] = { name = L(buff[2]), on = on, click = function() filter = buff[1]; book.Refresh() end }
            if on then switch[1].on, items = false, c.items or {} end
        end
    end
    local lines = {}
    if #switch > 1 then lines[1] = { switch = switch } end
    for _, line in ipairs(parts.Loot(items)) do lines[#lines + 1] = line end
    if items == z.items then Missing(lines, z) end -- not for those with a camp buff
    return lines
end

--------------------------------------------------------------------
-- Places: waters, sub-zones, pools. Three counters that cannot be added up, so one at a time.
--------------------------------------------------------------------

local function Waters(id)
    local out = {}
    for _, c in ipairs(type(id) == "number" and fm.water.Fished(id) or {}) do
        out[#out + 1] = { key = c.one.key, sub = c.one.sub, name = c.one.name, n = c.n, items = c.items, water = { c.one, id } }
    end
    return out
end

local function Pools(id) -- catches per pool name (Pools.lua saves the spots by zone)
    local by, out = {}, {}
    for _, spot in ipairs(At(fm.db.poolSpots, id) or {}) do
        if spot.name and fm.IsPoolName(spot.name) and not fm.poolMap.Tournament(spot.name) then -- older spots may carry "Fishing Bobber"
            local p = by[spot.name]
            if not p then p = { key = spot.name, name = spot.name, n = 0 }; by[spot.name], out[#out + 1] = p, p end
            p.n = p.n + (spot.n or 0)
        end
    end
    table.sort(out, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.name < b.name end)
    return out
end

local function Places(z)
    local subs = SubZones(z.id)
    for _, s in ipairs(subs) do s.n = s.casts end
    local groups = { { key = "waters", name = "Waters", places = Waters(z.id), none = "No catch could be given to a water yet." },
        { key = "subs", name = "Sub-zones", places = subs, none = "Nothing counted yet." },
        { key = "pools", name = "Pools", places = Pools(z.id), none = "No pool fished here yet." } }
    local shown
    for _, g in ipairs(groups) do if g.key == group then shown = g end end
    for _, g in ipairs(groups) do shown = shown or #g.places > 0 and g or nil end -- until one is chosen: the first with something in it
    shown = shown or groups[1]
    local switch = {}
    for i, g in ipairs(groups) do
        switch[i] = { name = L(g.name) .. " " .. #g.places, on = g == shown, click = function() group = g.key; book.Refresh() end }
    end
    local isSub, isPool = shown.key == "subs", shown.key == "pools"
    local lines = { { switch = switch }, { head = L(isSub and "Sub-zone" or isPool and "Pool" or "Water"), cells = { { text = "", width = 90 },
        { text = L(isSub and "Casts" or "Catches"), width = 60 }, { text = L(isSub and "Caught" or "Share"), width = 56 },
        not isPool and { text = L("Safe from"), width = 74 } or nil } } }
    local all = 0
    for _, p in ipairs(shown.places) do all = all + p.n end
    for _, p in ipairs(shown.places) do
        local key = z.id .. "/" .. shown.key .. "/" .. p.key
        local open = p.items and next(p.items) and opened[key]
        lines[#lines + 1] = { name = p.name, water = p.water, arrow = p.items and next(p.items) and (open and "open" or "closed") or nil,
            click = p.items and function() opened[key] = not opened[key] or nil; book.Refresh() end or nil,
            cells = { { bar = p.n / math.max(1, shown.places[1].n), width = 90 }, { text = tostring(p.n), width = 60 },
                { text = isSub and Percent(p.catches, p.casts) or Percent(p.n, all), width = 56, color = GREY },
                not isPool and { text = tostring(Safe(z.id, p.sub) or "-"), width = 74 } or nil } }
        if open then
            local away, of = fm.RecentEscapes(isSub and p.recent or nil)
            if away > 0 then lines[#lines + 1] = { note = "     " .. LF("%s got away in the last %d casts", Percent(away, of), of) } end
            local total = parts.Sum(p.items)
            for _, item in ipairs(parts.Sorted(p.items)) do
                local row = parts.Item(item.id)
                row.indent, row.cells = 24, { { text = tostring(item.n), width = 60 }, { text = Percent(item.n, total), width = 56, color = GREY },
                    not isPool and { text = "", width = 74 } or nil }
                lines[#lines + 1] = row
            end
        end
    end
    if #shown.places == 0 then lines[#lines + 1] = { note = L(shown.none) } end
    return lines
end

--------------------------------------------------------------------
-- The tab
--------------------------------------------------------------------

-- every zone with a map, to choose from on the map
local function Choices(fished, new)
    local out = {}
    for _, zones in ipairs({ fished, new }) do
        for _, z in ipairs(zones) do if type(z.id) == "number" then out[#out + 1] = { key = z.id, name = z.name } end end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- What to look for on the map: the fish and containers of the zone that have a card, the most caught there first.
local function ToFind(z)
    local out = {}
    for id in pairs(fm.spots.OnMap(z.id)) do
        local n = z.items[id] or 0
        if fm.FishCaught(id) > 0 then out[#out + 1] = { key = id, name = parts.Label(id), icon = parts.Icon(id), n = n, note = n > 0 and LF("%d caught", n) or nil } end
    end
    table.sort(out, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.name < b.name end)
    return out
end

-- The map of a zone over the page shown (book.OpenMap); over = { zone, fish = what stands out on it }. nil: no such zone.
local function Map(over)
    local fished, new, by = Zones()
    local z = Resolve(over.zone, by)
    if not z then return nil end
    local items, shown = ToFind(z), nil
    for _, item in ipairs(items) do if item.key == over.fish then shown = item end end
    table.insert(items, 1, { key = 0, name = L("All fish") })
    local map = fm.spots.MapOf(z.id, shown and shown.key)
    map.filter = { text = shown and ("|T%s:16:16|t %s"):format(shown.icon, shown.name) or L("All fish"), menu = function()
        return items, shown and shown.key or 0, function(item) book.OpenMap(z.id, item.key) end
    end }
    return { title = z.name, map = map, choose = { text = z.name, menu = function()
        return Choices(fished, new), z.id, function(item) book.OpenMap(item.key, over.fish) end
    end } }
end

local function Toggle(name) showAll[name] = not showAll[name] or nil; book.Refresh() end

-- Gear: for the zone, or for one of its sub-zones with a skill of its own
local function Gear(z, sub, place)
    local lines = fm.check.Lines(place, showAll, Toggle)
    if #z.subs == 0 then return lines end
    local switch = { { name = z.name, on = true, click = function() Go(z.id, "gear") end } }
    for i, own in ipairs(z.subs) do
        local on = own.name == sub
        if on then switch[1].on = false end
        switch[i + 1] = { name = own.name, on = on, click = function() Go(own.key, "gear") end }
    end
    table.insert(lines, 1, { switch = switch })
    return lines
end

local function Page(route, query)
    local fished, new, by = Zones()
    local pools = fm.JournalPools()
    local tables = { { "zones", L("Zones") .. " " .. #fished }, { "pools", L("Pools") .. " " .. #pools } }
    if route.view == "pools" then return book.PoolPage({ views = tables, view = "pools", search = "Search a pool" }, pools, route.entry, query) end
    local z, sub, place
    if route.entry then z, sub, place = Resolve(route.entry, by) end
    if not z then
        return { views = tables, view = "zones", search = "Search a zone", full = ZoneTable(fished, new, query) }
    end
    local spec = { { "overview", "Overview" }, { "loot", "Catches" }, { "places", "Places" }, type(z.id) == "number" and { "gear", "Gear" } or nil }
    local part, views = "overview", {}
    for _, v in ipairs(spec) do if v[1] == route.part then part = v[1] end end
    for i, v in ipairs(spec) do views[i] = { name = L(v[2]), on = v[1] == part, click = function() Go(route.entry, v[1]) end } end
    local title = (part == "gear" or route.entry == HERE) and sub and z.name .. ": " .. sub or z.name
    if part ~= "gear" and route.entry ~= HERE then sub, place = nil, { map = z.id } end -- the others are about the whole zone
    local sides, width
    if part == "loot" then sides = { Catches(z) }
    elseif part == "places" then sides = { Places(z) }
    elseif part == "gear" then sides = { Gear(z, sub, place) }
    else sides, width = Overview(z, sub, place) end
    return { title = title, views = tables, view = "zones", search = "Search a zone", full = ZoneTable(fished, new, query, z.id), box = { panel = sides, left = width, views = views } }
end

book.Add{ key = "zones", name = "Zones", icon = parts.ZONE_ICON, order = 2, Page = Page, Map = Map }

-- The gear for the water you stand at; a second time closes the journal (the zone block, Zone.lua).
function fm.OpenSkillCheck()
    local route = book.IsShown() and book.Route()
    if route and route.tab == "zones" and route.entry == HERE and route.part == "gear" then return fm.ToggleJournal() end
    book.Open({ tab = "zones", entry = HERE, part = "gear" })
end
