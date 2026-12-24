-- BookZones.lua: the tab "Zones" of the journal. The table compares all zones; a zone's page shows what decides a trip,
-- its catches, its waters and sub-zones, its map and the gear it asks for. An entry is a map id (or the name of a zone
-- without one), "map:area" for a sub-zone with a skill of its own, or "here": where you stand, it goes with you.
local _, fm = ...
local L, LF = fm.L, fm.LF
local parts, list, book = fm.parts, fm.list, fm.book
local Money, Percent = parts.Money, parts.Percent
local GREY = list.GREY

local HERE = "here"
local tableSort = { by = 2 }       -- gold per hour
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

-- Every zone: { id, name, casts, catches, escapes, items, journal = its sessions (fm.JournalZones), fished, subs =
-- { { key, name } } with a skill of their own }: the fished ones, the most gold per hour first, and the others by name.
local function Zones()
    local by, fished, new, seen = {}, {}, {}, {}
    local function Zone(id, name)
        id = tonumber(id) or id
        local z = by[id]
        if not z then
            z = { id = id, casts = 0, catches = 0, escapes = 0, items = {}, fished = true, subs = {} }
            by[id], fished[#fished + 1] = z, z
        end
        z.name = z.name or name
        return z
    end
    for key, c in pairs(fm.db.zoneStats or {}) do
        local z = Zone(c.mapID or key, c.name)
        z.casts, z.catches, z.escapes, z.items = c.casts or 0, c.catches or 0, c.escapes or 0, c.items or {}
    end
    for _, j in ipairs(fm.JournalZones()) do if j.mapID then Zone(j.mapID, j.name).journal = j end end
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
            seen[name], by[id] = true, { id = id, name = name, casts = 0, catches = 0, escapes = 0, items = {}, subs = {} }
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
        return by[id] or { id = id, name = name, casts = 0, catches = 0, escapes = 0, items = {}, subs = {} }, sub, nil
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

local function Go(entry, view) book.Go({ tab = "zones", entry = entry, view = view }) end

local function Columns()
    return {
        { name = "Zone", get = function(z) return z.name end },
        { name = "Gold/h", width = 76, beside = true, get = function(z) return z.journal and z.journal.goldPerHour end, text = function(z) return z.journal and Money(z.journal.goldPerHour) end },
        { name = "Time", width = 92, get = function(z) return z.journal and z.journal.seconds end, text = function(z) return z.journal and fm.Duration(z.journal.seconds) end },
        { name = "Catches/h", width = 80, get = function(z) return z.journal and z.journal.catchesPerHour end,
            text = function(z) return z.journal and ("%.0f"):format(z.journal.catchesPerHour or 0) end },
        { name = "Sessions", width = 74, get = function(z) return z.journal and z.journal.n end, text = function(z) return z.journal and tostring(z.journal.n) end },
        { name = "Safe from", width = 74, get = function(z) return Safe(z.id) end, text = function(z) local safe = Safe(z.id); return safe and tostring(safe) end },
    }
end

local pageFor -- the zone of the page the list was last drawn for

-- With the zone of a page: the list beside it.
local function ZoneTable(fished, new, query, entry, view)
    local columns, beside = Columns(), entry ~= nil
    if entry ~= pageFor then
        pageFor = entry
        for _, z in ipairs(new) do newOpen = newOpen or z.id == entry end -- the chosen one can be seen
    end
    local function Name(z) return z.name end
    local function Row(z, color)
        return { id = z.id, name = z.name, color = color, on = entry == z.id, click = function() Go(z.id, view) end }
    end
    local lines = list.Table({ columns = columns, items = fm.Found(fished, query, Name), state = tableSort, again = book.Refresh, beside = beside,
        row = function(z) return Row(z) end })
    if #fished == 0 then lines[2] = { note = L("No zone has data yet. Cast a line, and this table fills.") } end
    new = fm.Found(new, query, Name)
    if #new > 0 then
        local open = newOpen or query ~= ""
        lines[#lines + 1] = { head = L("Not fished yet"), count = #new, arrow = open and "open" or "closed", click = function() newOpen = not newOpen; book.Refresh() end }
        local more = open and list.Table({ columns = columns, items = new, state = tableSort, again = book.Refresh, beside = beside,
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
            escapes = s.escapes or 0, items = s.items or {} }
    end
    table.sort(subs, function(a, b) if a.casts ~= b.casts then return a.casts > b.casts end return a.name < b.name end)
    return subs
end

local VISITED = 8

local function MostVisited(z)
    local subs = SubZones(z.id)
    local rows = { { head = L("Most visited"), click = #subs > 0 and function() group = "subs"; Go(z.id, "places") end or nil,
        cells = #subs > 0 and { { text = LF("all %d", #subs), width = 70, arrow = true, color = GREY } } or nil } }
    for i = 1, math.min(VISITED, #subs) do
        local s = subs[i]
        rows[#rows + 1] = { name = s.name, cells = { { text = tostring(s.casts), width = 40 }, { text = Percent(s.catches, s.casts), width = 40, color = GREY } },
            tip = { title = s.name, LF("%d casts, %s caught", s.casts, Percent(s.catches, s.casts)) } }
    end
    if #subs == 0 then rows[2] = { note = L("Nothing counted yet.") } end
    return rows
end

local function Overview(z, sub, place)
    local tile = fm.SkillTile(type(z.id) == "number" and z.id or nil, sub)
    local needs = { (tile[3] or "") .. tile[1], tile[2] }
    local lines = { { title = z.name, icon = parts.ZONE_ICON } }
    local function Add(line) lines[#lines + 1] = line end
    local j = z.journal
    if j then
        Add({ cap = j.n == 1 and L("From 1 session") or LF("From %d sessions", j.n) })
        Add({ tiles = { { Money(j.goldPerHour), "gold per hour" }, { fm.Duration(j.seconds), "fished" }, { ("%.0f"):format(j.catchesPerHour or 0), "catches per hour" },
            { Money(j.value), "value of the catches" } } })
    end
    if z.casts > 0 then
        Add({ cap = LF("From all %d casts", z.casts) })
        Add({ tiles = { { tostring(z.catches), "catches" }, { z.escapes > 0 and ("%d (%s)"):format(z.escapes, Percent(z.escapes, z.catches + z.escapes)) or "0", "got away" }, needs } })
    else
        Add({ gap = 6 })
        Add({ tiles = { needs } })
    end
    if type(z.id) == "number" then Add({ advice = (fm.check.Hint(fm.check.Look(place))) }) end
    if z.casts > 0 then
        Add({ pair = { parts.Most(z.items, VISITED, function() Go(z.id, "loot") end), MostVisited(z) } })
    end
    return lines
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
            local row, price = parts.Item(id), parts.Price(id)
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
        if spot.name and fm.IsPoolName(spot.name) then -- older spots may carry "Fishing Bobber"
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
            if isSub and p.escapes > 0 then
                lines[#lines + 1] = { note = "     " .. LF("%d got away (%s of the fish hooked)", p.escapes, Percent(p.escapes, p.catches + p.escapes)) }
            end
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
    local ids, out = fm.spots.Known(z.id), {}
    for id, n in pairs(z.items) do if n > 0 and fm.spots.HasCard(id) and fm.spots.Shows(id, z.id) then ids[id] = true end end
    for id in pairs(ids) do
        local n = z.items[id] or 0
        if fm.FishCaught(id) > 0 then out[#out + 1] = { key = id, name = parts.Label(id), icon = parts.Icon(id), n = n, note = n > 0 and LF("%d caught", n) or nil } end
    end
    table.sort(out, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.name < b.name end)
    return out
end

local function Map(z, route)
    local items, shown = ToFind(z), nil
    for _, item in ipairs(items) do if item.key == route.fish then shown = item end end
    table.insert(items, 1, { key = 0, name = L("All fish") })
    local map = fm.spots.MapOf(z.id, shown and shown.key)
    map.filter = { text = shown and ("|T%s:16:16|t %s"):format(shown.icon, shown.name) or L("All fish"), click = function(button)
        fm.Pick({ title = L("What are you looking for?"), items = items, chosen = shown and shown.key or 0, anchor = button,
            pick = function(item) book.Go({ tab = "zones", entry = route.entry, view = "map", fish = item.key }) end })
    end }
    return map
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
    local z, sub, place
    if route.entry then z, sub, place = Resolve(route.entry, by) end
    if not z then
        return { search = "Search a zone", full = ZoneTable(fished, new, query) }
    end
    local views = { { "overview", L("Overview") }, { "loot", L("Catches") }, { "places", L("Places") } }
    if type(z.id) == "number" then
        views[4], views[5] = { "map", L("Map") }, { "gear", L("Gear") }
    end
    local view = "overview"
    for _, v in ipairs(views) do if v[1] == route.view then view = route.view end end
    local page = { title = (view == "gear" or route.entry == HERE) and sub and z.name .. ": " .. sub or z.name, views = views, view = view, search = "Search a zone" }
    if view ~= "gear" and route.entry ~= HERE then sub, place = nil, { map = z.id } end -- the others are about the whole zone
    if view == "map" then
        page.map = Map(z, route)
        page.choose = { text = z.name, click = function(button)
            fm.Pick({ title = L("Zone"), items = Choices(fished, new), chosen = z.id, anchor = button, pick = function(item)
                book.Go({ tab = "zones", entry = item.key, view = "map", fish = route.fish })
            end })
        end }
        return page
    end
    page.list = ZoneTable(fished, new, query, z.id, route.view)
    if view == "loot" then page.detail = Catches(z)
    elseif view == "places" then page.detail = Places(z)
    elseif view == "gear" then page.detail = Gear(z, sub, place)
    else
        page.detail = Overview(z, sub, place)
    end
    return page
end

book.Add{ key = "zones", name = "Zones", icon = parts.ZONE_ICON, order = 1, Page = Page }

-- The gear for the water you stand at; a second time closes the journal (the zone block, Zone.lua).
function fm.OpenSkillCheck()
    local route = book.IsShown() and book.Route()
    if route and route.tab == "zones" and route.entry == HERE and route.view == "gear" then return fm.ToggleJournal() end
    book.Open({ tab = "zones", entry = HERE, view = "gear" })
end
