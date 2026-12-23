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
local newOpen, listOpen = false, false -- the zones not fished yet: in the table, in the list
local filter = nil                 -- the camp buff the catches are shown for
local group = nil                  -- waters, sub-zones or pools
local opened = {}                  -- [key] = true: the places that show their items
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

-- the chance to land a hooked fish with the skill you have now (what is on counts)
local function Chance(safe, total)
    if not (safe and total) then return nil end
    local percent = fm.skill.Percent(safe, total)
    return percent, percent == 100 and list.GREEN or percent >= 50 and list.GOLD or list.ORANGE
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

local function Columns(total)
    local function Percentage(z) return (Chance(Safe(z.id), total)) end
    return {
        { name = "Zone", get = function(z) return z.name end },
        { name = "Gold/h", width = 90, get = function(z) return z.journal and z.journal.goldPerHour end, text = function(z) return z.journal and Money(z.journal.goldPerHour) end },
        { name = "Time", width = 92, get = function(z) return z.journal and z.journal.seconds end, text = function(z) return z.journal and fm.Duration(z.journal.seconds) end },
        { name = "Catches/h", width = 80, get = function(z) return z.journal and z.journal.catchesPerHour end,
            text = function(z) return z.journal and ("%.0f"):format(z.journal.catchesPerHour or 0) end },
        { name = "Sessions", width = 74, get = function(z) return z.journal and z.journal.n end, text = function(z) return z.journal and tostring(z.journal.n) end },
        { name = "Safe from", width = 74, get = function(z) return Safe(z.id) end, text = function(z) local safe = Safe(z.id); return safe and tostring(safe) end },
        { name = "Chance now", width = 90, get = Percentage, text = function(z)
            local percent, color = Chance(Safe(z.id), total)
            return percent and percent .. "%", color
        end },
    }
end

local function ZoneTable(fished, new, query)
    local columns = Columns((fm.skill.Total()))
    local function Name(z) return z.name end
    local lines = list.Table({ columns = columns, items = fm.Found(fished, query, Name), state = tableSort, again = book.Refresh,
        row = function(z) return { name = z.name, click = function() Go(z.id) end } end })
    if #fished == 0 then lines[2] = { note = L("No zone has data yet. Cast a line, and this table fills.") } end
    local t = fm.JournalTotals()
    if t.n > 0 and query == "" then
        lines[#lines + 1] = { name = L("All zones"), color = list.GOLD, cells = { { text = Money(t.goldPerHour), width = 90 }, { text = fm.Duration(t.seconds), width = 92 },
            { text = ("%.0f"):format(t.catchesPerHour or 0), width = 80 }, { text = tostring(t.n), width = 74 }, { text = "", width = 74 }, { text = "", width = 90 } } }
    end
    new = fm.Found(new, query, Name)
    if #new > 0 then
        local open = newOpen or query ~= ""
        lines[#lines + 1] = { gap = 8 }
        lines[#lines + 1] = { head = L("Not fished yet"), count = #new, arrow = open and "open" or "closed", click = function() newOpen = not newOpen; book.Refresh() end }
        local more = open and list.Table({ columns = columns, items = new, state = tableSort, again = book.Refresh,
            row = function(z) return { name = z.name, color = GREY, click = function() Go(z.id) end } end }) or {}
        for i = 2, #more do lines[#lines + 1] = more[i] end
    end
    return lines
end

--------------------------------------------------------------------
-- The list beside a page
--------------------------------------------------------------------

local unfolded, unfoldedFor -- the zone whose sub-zones are shown; the entry it was opened for

local function ZoneList(fished, new, entry, view, query)
    local lines = {}
    if entry ~= unfoldedFor then -- a zone opens with its page, the one before it closes
        unfoldedFor = entry
        unfolded = type(entry) == "string" and tonumber(entry:match("^(%d+):%d+$")) or entry
    end
    local function Rows(zones, cell, color)
        for _, z in ipairs(zones) do
            local own, open = #z.subs > 0, unfolded == z.id -- sub-zones that ask for a skill of their own
            lines[#lines + 1] = { name = z.name, color = color, on = entry == z.id, click = function() Go(z.id, view) end, cells = cell and { cell(z) } or nil,
                arrow = own and (open and "open" or "closed") or nil,
                fold = own and function() unfolded = not open and z.id or nil; book.Refresh() end or nil }
            for _, sub in ipairs(open and z.subs or {}) do
                lines[#lines + 1] = { name = sub.name, color = GREY, indent = 14, on = entry == sub.key, click = function() Go(sub.key, "gear") end,
                    cells = { { text = LF("Skill %d", Safe(z.id, sub.name) or 0), width = 70, color = GREY } } }
            end
        end
    end
    local function Name(z) return z.name end
    fished, new = fm.Found(fished, query, Name), fm.Found(new, query, Name)
    if #fished > 0 then
        lines[#lines + 1] = { head = L("Fished"), cells = { { text = L("Gold/h"), width = 70 } } }
        Rows(fished, function(z) return { text = z.journal and Money(z.journal.goldPerHour) or "-", width = 76 } end)
    end
    if #new > 0 then
        local open = listOpen or query ~= ""
        for _, z in ipairs(new) do -- the chosen one can always be seen
            open = open or z.id == entry
            for _, own in ipairs(z.subs) do open = open or own.key == entry end
        end
        lines[#lines + 1] = { head = L("Not fished yet"), count = #new, arrow = open and "open" or "closed", click = function() listOpen = not open; book.Refresh() end }
        if open then Rows(new, nil, GREY) end
    end
    return lines
end

--------------------------------------------------------------------
-- Overview
--------------------------------------------------------------------

-- the skill of each cast a fish got away at, with how many got away then, all sub-zones together (db.outcomes, kept
-- since later than the zone's count)
local function GetawaySkills(id)
    local by, skills, out = {}, {}, {}
    for _, bySkill in pairs(At(fm.db.outcomes, id) or {}) do
        for skill, o in pairs(bySkill) do
            if type(skill) == "number" and type(o) == "table" and (o[2] or 0) > 0 then
                if not by[skill] then by[skill] = 0; skills[#skills + 1] = skill end
                by[skill] = by[skill] + o[2]
            end
        end
    end
    table.sort(skills)
    for i, skill in ipairs(skills) do out[i] = ("%d (%d)"):format(skill, by[skill]) end
    return #out > 0 and table.concat(out, ", ") or nil
end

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

local function Overview(z, sub, place, rank, of)
    local tile = fm.SkillTile(type(z.id) == "number" and z.id or nil, sub)
    local percent, color = Chance(Safe(z.id, sub), (fm.skill.Total()))
    local needs, chance = { (tile[3] or "") .. tile[1], tile[2] }, { percent and percent .. "%" or "-", "chance now", color }
    local lines = { { title = z.name, sub = rank and LF("Rank %d of %d by gold per hour", rank, of) or z.fished and L("No session here yet") or L("You have not fished here yet"),
        icon = parts.ZONE_ICON } }
    local function Add(line) lines[#lines + 1] = line end
    local j = z.journal
    if j then
        Add({ cap = j.n == 1 and L("From 1 session") or LF("From %d sessions", j.n) })
        Add({ tiles = { { Money(j.goldPerHour), "gold per hour" }, { fm.Duration(j.seconds), "fished" }, { ("%.0f"):format(j.catchesPerHour or 0), "catches per hour" },
            { Money(j.value), "value of the catches" } } })
    end
    if z.casts > 0 then
        Add({ cap = LF("From all %d casts", z.casts) })
        Add({ tiles = { { tostring(z.catches), "catches" }, { z.escapes > 0 and ("%d (%s)"):format(z.escapes, Percent(z.escapes, z.catches + z.escapes)) or "0", "got away" }, needs, chance } })
    else
        Add({ gap = 6 })
        Add({ tiles = { needs, chance } })
    end
    if type(z.id) == "number" then Add({ advice = (fm.check.Hint(fm.check.Look(place))) }) end
    if z.casts > 0 then
        Add({ pair = { parts.Most(z.items, VISITED, function() Go(z.id, "loot") end), MostVisited(z) } })
        local skills = GetawaySkills(z.id)
        if skills then Add({ note = LF("Got away at skill: %s", skills) }) end
    end
    return lines
end

--------------------------------------------------------------------
-- Catches: all, or those with a camp buff on
--------------------------------------------------------------------

local CAMP_BUFFS = { { 1280341, "Uncommon Fishing" }, { 1280342, "Rare Fishing" } }

local function Catches(z)
    local items, note, switch = z.items, nil, { { name = L("All catches"), on = true, click = function() filter = nil; book.Refresh() end } }
    for _, buff in ipairs(CAMP_BUFFS) do
        local c = At((fm.db.campFishing or {})[buff[1]], z.id)
        if c and (c.casts or 0) > 0 then
            local on = filter == buff[1]
            switch[#switch + 1] = { name = L(buff[2]), on = on, click = function() filter = buff[1]; book.Refresh() end }
            if on then
                switch[1].on, items = false, c.items or {}
                note = LF("%d casts, %s caught", c.casts, Percent(c.catches or 0, c.casts))
            end
        end
    end
    local lines = {}
    if #switch > 1 then lines[1] = { switch = switch } end
    if note then lines[#lines + 1] = { note = note } end
    for _, line in ipairs(parts.Loot(items)) do lines[#lines + 1] = line end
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

local function Toggle(name) showAll[name] = not showAll[name] or nil; book.Refresh() end

local function Page(route, query)
    local fished, new, by = Zones()
    local z, sub, place
    if route.entry then z, sub, place = Resolve(route.entry, by) end
    if not z then return { search = "Search a zone", full = ZoneTable(fished, new, query) } end
    local views = { { "overview", L("Overview") }, { "loot", L("Catches") }, { "places", L("Places") } }
    if type(z.id) == "number" then
        views[4], views[5] = { "map", L("Map") }, { "gear", L("Gear") }
    end
    local view = "overview"
    for _, v in ipairs(views) do if v[1] == route.view then view = route.view end end
    local page = { title = (view == "gear" or route.entry == HERE) and sub and z.name .. ": " .. sub or z.name, views = views, view = view, search = "Search a zone" }
    if view == "map" then
        page.map = fm.spots.MapOf(z.id)
        page.choose = { text = z.name, click = function(button)
            fm.Pick({ title = L("Zone"), items = Choices(fished, new), chosen = z.id, anchor = button, pick = function(item) Go(item.key, "map") end })
        end }
        return page
    end
    page.list = ZoneList(fished, new, route.entry == HERE and z.id or route.entry, route.view, query)
    if view == "loot" then page.detail = Catches(z)
    elseif view == "places" then page.detail = Places(z)
    elseif view == "gear" then page.detail = fm.check.Lines(place, showAll, Toggle)
    else
        local rank, of = nil, 0
        for i, other in ipairs(fished) do
            if other.journal then of = of + 1; if other == z then rank = i end end
        end
        page.detail = Overview(z, sub, place, rank, of)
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
