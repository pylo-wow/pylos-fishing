-- BookPools.lua: the view "Pools" of the tab "Zones": what one pool of each kind gives, and in the box of the open one where it was
-- fished and what is in it.
local _, fm = ...
local L = fm.L
local parts, list, book = fm.parts, fm.list, fm.book
local Money, Rate = parts.Money, parts.Rate
local GREY = list.GREY

local poolSort = { by = 2 }  -- the worth of one pool
local shownZone = {}         -- [pool] = the zone whose map is shown

local COLUMNS = {
    { name = "Pool", get = function(p) return p.name end },
    { name = "per pool", width = 90, get = function(p) return p.worth end, text = function(p) return p.worth and Money(p.worth) end },
    { name = "Catches/pool", width = 104, get = function(p) return p.perPool end, text = function(p) return p.perPool and Rate(p.perPool) end },
    { name = "Gold/h", width = 90, get = function(p) return p.goldPerHour end,
        text = function(p) if p.goldPerHour then return Money(p.goldPerHour), not p.sure and GREY or nil end end },
    { name = "Pools", width = 70, get = function(p) return p.visits end, text = function(p) return tostring(p.visits) end },
}

local function PoolName(p) return p.name end

local function PoolTable(pools, query, chosen)
    if #pools == 0 then return { { note = L("No pool fished yet (pools are found by hovering them).") } } end
    return list.Table({ columns = COLUMNS, items = fm.Found(pools, query, PoolName), state = poolSort, again = book.Refresh,
        row = function(p) return { id = p.name, name = p.name, on = p.name == chosen, click = function() book.Toggle(p.name) end } end })
end

-- The zones it was fished in (a click shows the map of one) and what one pool holds, the most worth first.
local function PoolBox(p)
    local zones, shown = {}, nil
    for id, n in pairs(p.zones) do
        local info = C_Map.GetMapInfo(id)
        if info then zones[#zones + 1] = { id = id, name = info.name, n = n } end
    end
    table.sort(zones, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.name < b.name end)
    for _, z in ipairs(zones) do if shownZone[p.name] == z.id then shown = z end end
    shown = shown or zones[1]
    local lines = { { head = L("Zones") .. " " .. #zones, cells = { { text = L("per pool"), width = 70 }, { text = L("Pools"), width = 70 } } } }
    for _, z in ipairs(zones) do
        local rate = fm.rates.Pool(p.name, z.id)
        lines[#lines + 1] = { name = z.name, on = z == shown, click = function() shownZone[p.name] = z.id; book.Refresh() end,
            cells = { { text = rate and rate.perPool and Money(rate.perPool) or "-", width = 70 }, { text = tostring(z.n), width = 70 } } }
    end
    lines[#lines + 1] = { head = L("In one pool"), cells = { { text = L("Value"), width = 70 }, { text = L("on average"), width = 70 } } }
    for _, item in ipairs(p.inside) do
        local row = parts.Item(item.id)
        row.cells = { { text = item.worth > 0 and Money(item.worth) or "-", width = 70 }, { text = item.n < 0.05 and "<0.1" or Rate(item.n), width = 70, color = GREY } }
        lines[#lines + 1] = row
    end
    if #p.inside == 0 then lines[#lines + 1] = { note = L("Too few of them fished yet.") } end
    local sides, width = parts.Sides(book.BOX, lines, nil, shown and shown.id, p.loot[1] and p.loot[1].id)
    return { panel = sides, left = width }
end

function book.PoolPage(page, pools, entry, query)
    page.full = PoolTable(pools, query, entry)
    for _, p in ipairs(pools) do if p.name == entry then page.title, page.box = p.name, PoolBox(p) end end
    return page
end
