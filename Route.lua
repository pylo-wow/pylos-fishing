-- A route over pool places of a zone (the icons its map shows, PoolMap.lua), drawn on the world map, the minimap and the map
-- of the journal: a loop, or a line you walk there and back. Over the whole zone, over one of its stretches (RouteAreas.lua),
-- or your own. A pool cannot be seen by the addon, so the route goes to places, not to pools that are there.
-- Kept per character: fm.char.route = { map, name, own = it is a saved one, loop, stops = { { x, y }, ... } in the order of the
-- trip, at = the next one, dir = 1 or -1, reached = you were there, begun = you were in the zone since it was planned,
-- stray = a stop you passed that was not to come, cast = the stop you fished at last }.
-- Your own ones, for all characters: fm.db.routes = { [map] = { { name, loop, stops }, ... } }; "Erase all records" leaves them.

local _, fm = ...
local L, LF = fm.L, fm.LF

local NEAR, LEAVE = 30, 45 -- yards: at a stop, gone from it again (you stand about 15 yards beside the pool)
local AHEAD = 4            -- so many stops can be left out by walking past; further ones only by fishing there
-- a loop is the better trip when a line is hardly shorter: not below this share of it, or only by so many of its legs (a pond)
local LINE, CLOSE = 0.85, 1.5
local PALE, BRIGHT = 0.4, 1
local route = { changes = 0 } -- counts them, so the pool icons are drawn anew
fm.route = route

--------------------------------------------------------------------
-- The order
--------------------------------------------------------------------

-- The order of a short trip over points { x, y } in yards, open: without the way from the last to the first. Always to the
-- nearest one, then every change that makes it shorter: a piece turned round, or up to three stops put elsewhere.
-- Returns the numbers and the length. first: the stop to begin with.
local function Trip(points, open, first)
    local count = #points
    local n = open and count + 1 or count -- a line is a loop with one more stop that is no way from anywhere: cut there
    local d, tour, used = {}, { first }, { [first] = true }
    if open then tour, used[n] = { n, first }, true end
    for i = 1, n do
        d[i] = {}
        for j = 1, n do
            local a, b = points[i], points[j]
            d[i][j] = a and b and math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2) or 0
        end
    end
    for k = #tour + 1, n do
        local from, best = d[tour[k - 1]], nil
        for j = 1, n do if not used[j] and (not best or from[j] < from[best]) then best = j end end
        tour[k], used[best] = best, true
    end
    local better = n > 3
    while better do
        better = false
        for i = 1, n - 2 do
            for j = i + 2, i == 1 and n - 1 or n do
                local a, b, c, e = tour[i], tour[i + 1], tour[j], tour[j % n + 1]
                if d[a][c] + d[b][e] < d[a][b] + d[c][e] - 0.01 then
                    local lo, hi = i + 1, j
                    while lo < hi do tour[lo], tour[hi] = tour[hi], tour[lo]; lo, hi = lo + 1, hi - 1 end
                    better = true
                end
            end
        end
        for len = 1, math.min(3, n - 3) do
            for i = 1, n - len + 1 do
                local first, last = tour[i], tour[i + len - 1]
                local before, after = tour[i > 1 and i - 1 or n], tour[(i + len - 1) % n + 1]
                local gain = d[before][first] + d[last][after] - d[before][after] - 0.01
                local where, turned
                for k = 1, n do
                    local out = k < i - 1 or k >= i + len -- both ends of this leg lie outside of the piece
                    if out and not (i == 1 and k == n) then
                        local u, v = tour[k], tour[k % n + 1]
                        local as, turn = d[u][first] + d[last][v] - d[u][v], d[u][last] + d[first][v] - d[u][v]
                        if as < gain then gain, where, turned = as, u, false end
                        if turn < gain then gain, where, turned = turn, u, true end
                    end
                end
                if where then
                    local piece, new = {}, {}
                    for k = 1, len do piece[k] = tour[turned and i + len - k or i + k - 1] end
                    for k = 1, n do
                        if k < i or k >= i + len then
                            new[#new + 1] = tour[k]
                            if tour[k] == where then for _, stop in ipairs(piece) do new[#new + 1] = stop end end
                        end
                    end
                    tour, better = new, true
                end
            end
        end
    end
    local length = 0
    for i = 1, n do length = length + d[tour[i]][tour[i % n + 1]] end
    if open then
        local cut, line = 1, {}
        while tour[cut] ~= n do cut = cut + 1 end
        for i = 1, count do line[i] = tour[(cut + i - 1) % n + 1] end
        tour = line
    end
    return tour, length
end

function route.Order(points, open) -- the best of three beginnings: the first stop, the one furthest from it, and from that one
    if not points[1] then return {}, 0 end
    local first, best, length = 1, nil, nil
    for _ = 1, 3 do
        local tour, long = Trip(points, open, first)
        if not best or long < length then best, length = tour, long end
        local from, far = points[first], -1
        for i, p in ipairs(points) do
            local d = (p[1] - from[1]) ^ 2 + (p[2] - from[2]) ^ 2
            if d > far then first, far = i, d end
        end
    end
    return best, length
end

--------------------------------------------------------------------
-- Planning
--------------------------------------------------------------------

local function Yards(mapID)
    local w, h = fm.MapYards(mapID)
    return w or 1000, h or 1000
end

local function Tournament() -- the pools with its fish are only there while it runs
    local win = fm.extraWindow
    local weekday, sod = win.ServerNow()
    return weekday == 1 and sod ~= nil and sod >= win.START and sod < win.END
end

local function Inside(area, x, y) -- area: { name, corner x, y, ... } in percent
    local inside, n = false, #area
    x, y = x * 100, y * 100
    local x1, y1 = area[n - 1], area[n]
    for i = 2, n, 2 do
        local x2, y2 = area[i], area[i + 1]
        if (y1 > y) ~= (y2 > y) and x < (x2 - x1) * (y - y1) / (y2 - y1) + x1 then inside = not inside end
        x1, y1 = x2, y2
    end
    return inside
end

local function Stops(mapID)
    local out, on = {}, Tournament()
    for _, c in ipairs(fm.poolMap.Clusters(mapID)) do
        local other = c.always
        for _, name in ipairs(c.names) do -- something else was caught there than "School of Tastyfish", "Ein Schwarm Leckerfische"
            other = other or not (name:lower():find("tastyfish", 1, true) or name:lower():find("leckerfisch", 1, true))
        end
        if on or other then out[#out + 1] = { c.x, c.y } end
    end
    return out
end

local function Place(mapID) -- where you are, when it is on this map
    if mapID and fm.Whereabouts() == mapID then return fm.MapPosition(mapID) end
end

local function Far(r, k, x, y)
    local w, h = Yards(r.map)
    local stop = r.stops[k]
    return math.sqrt(((stop[1] - x) * w) ^ 2 + ((stop[2] - y) * h) ^ 2)
end

local function Nearest(r, x, y)
    local w, h = Yards(r.map)
    local best, bestFar = nil, math.huge
    for k, stop in ipairs(r.stops) do
        local dx, dy = (stop[1] - x) * w, (stop[2] - y) * h
        local far = dx * dx + dy * dy
        if far < bestFar then best, bestFar = k, far end
    end
    return best, math.sqrt(bestFar)
end

local function Leg(r, k) -- from this stop to the one after it
    local to = r.stops[k % #r.stops + 1]
    return Far(r, k, to[1], to[2])
end

local function Length(r)
    local sum = 0
    for k = 1, #r.stops - (r.loop and 0 or 1) do sum = sum + Leg(r, k) end
    return sum
end

-- From here: the nearest stop first. A loop goes round where the second one is nearer, a line to its nearer end.
local function Begin(r, x, y)
    local n, k = #r.stops, Nearest(r, x, y)
    r.at, r.dir, r.reached, r.stray, r.cast, r.begun = k or 1, 1, nil, nil, nil, k ~= nil or nil
    if n < 2 then return end
    if r.loop then
        local on, back = r.stops[k % n + 1], r.stops[(k - 2) % n + 1]
        if Far(r, k, back[1], back[2]) < Far(r, k, on[1], on[2]) then r.dir = -1 end
        return
    end
    local before, after = 0, 0
    for i = 1, n - 1 do
        if i < k then before = before + Leg(r, i) else after = after + Leg(r, i) end
    end
    if k == n or k > 1 and before < after then r.dir = -1 end
end

local function Redraw()
    route.changes = route.changes + 1
    fm.poolMap.Refresh()
    route.Mini()
end

-- Puts the stops in order, as a loop (true), a line (false) or what suits them better (nil), and starts from here.
local function Arrange(r, loop)
    local w, h = Yards(r.map)
    local points, stops = {}, {}
    for i, stop in ipairs(r.stops) do points[i] = { stop[1] * w, stop[2] * h } end
    local order, length = route.Order(points, loop ~= true)
    if loop == nil then
        local round, around = route.Order(points)
        if #points > 2 and (length >= LINE * around or around - length <= CLOSE * length / (#points - 1)) then order, loop = round, true end
    end
    for k, i in ipairs(order) do stops[k] = r.stops[i] end
    r.stops, r.loop, r.begun = stops, loop or false, nil
end

local function Start(r)
    r.at, r.dir, r.reached, r.stray, r.cast, r.begun = 1, 1, nil, nil, nil, nil
    local x, y = Place(r.map)
    if x and y then Begin(r, x, y) end
    fm.char.route = r
    Redraw()
end

local function Tell(r)
    fm.Print(LF(r.loop and "Route \"%s\": %d places, a loop of %s. Not every place has a pool right now."
        or "Route \"%s\": %d places, %s one way. Not every place has a pool right now.", r.name, #r.stops, fm.Distance(Length(r))))
end

local function Saved(mapID, name) -- your route of this name, and its number
    for i, own in ipairs(fm.db.routes and fm.db.routes[mapID] or {}) do
        if own.name == name then return own, i end
    end
end

local function Copy(stops)
    local out = {}
    for k, stop in ipairs(stops) do out[k] = { stop[1], stop[2] } end
    return out
end

function route.Stop()
    fm.char.route = nil
    Redraw()
end

local function AreaName(area)
    if type(area[1]) == "string" then return L(area[1]) end
    local names = {}
    for i, id in ipairs(area[1]) do names[i] = C_Map.GetAreaInfo(id) or "?" end
    return table.concat(names, ", ")
end

-- What can be chosen for a zone: { { key, name, note = how many places, run }, ... }.
function route.Choices(mapID)
    local out, all, r = {}, Stops(mapID), fm.char.route
    local function Add(name, note, run) out[#out + 1] = { key = #out + 1, name = name, note = note, run = run } end
    local function Plan(name, stops)
        if #stops < 2 then return end
        Add(name, LF("%d places", #stops), function()
            local new = { map = mapID, name = name, stops = stops }
            Arrange(new)
            Start(new)
            Tell(new)
        end)
    end
    if r and r.map == mapID then Add(L("End route"), nil, function() route.Stop(); fm.Print("The route is over.") end) end
    Plan(L("Whole zone"), all)
    for _, area in ipairs(fm.routeAreas[mapID] or {}) do
        local stops = {}
        for _, stop in ipairs(all) do if Inside(area, stop[1], stop[2]) then stops[#stops + 1] = stop end end
        Plan(AreaName(area), stops)
    end
    for _, own in ipairs(fm.db.routes and fm.db.routes[mapID] or {}) do
        Add(own.name, LF("saved, %d", #own.stops), function()
            local new = { map = mapID, name = own.name, own = true, loop = own.loop, stops = Copy(own.stops) }
            Start(new)
            Tell(new)
        end)
    end
    if all[1] then
        Add(L("Empty route"), nil, function()
            Start({ map = mapID, name = L("My route"), loop = false, stops = {} })
            fm.Print("Right click the pools on the map of the journal to add them.")
        end)
    end
    return out
end

function route.Choose(mapID, anchor) -- the button of a zone's map; /pf route: the zone you are in
    mapID = mapID or (fm.Whereabouts())
    local items = mapID and route.Choices(mapID) or {}
    if not items[1] then fm.Print("Too few pools are known here for a route.") return end
    fm.Pick({ title = L("Choose a route"), items = items, anchor = anchor, pick = function(item) item.run(); fm.book.Refresh() end })
end

--------------------------------------------------------------------
-- Changing it
--------------------------------------------------------------------

function route.Turn() -- a loop becomes a line and back
    local r = fm.char.route
    Arrange(r, not r.loop)
    Start(r)
    Tell(r)
end

local SAME = 15 -- yards: a place and a stop this close are the same
-- The stop at a place, false: not on the route, nil: there is no route on this map.
function route.At(mapID, x, y)
    local r = fm.char.route
    if not (r and r.map == mapID) then return nil end
    local k, far = Nearest(r, x, y)
    return k and far <= SAME and k or false
end

-- Takes a place out of the route, or puts it in where the way gets the least longer. The order of the others stays.
function route.Switch(mapID, x, y)
    local r, k = fm.char.route, route.At(mapID, x, y)
    if k == nil then return end
    local stops, n = r.stops, #r.stops
    r.stray, r.cast = nil, nil
    if k then
        table.remove(stops, k)
        if k == r.at then r.reached = nil end
        if k < r.at or k == r.at and r.dir < 0 then r.at = r.at - 1 end
        r.at = math.max(1, r.loop and (r.at - 1) % math.max(1, n - 1) + 1 or math.min(r.at, n - 1))
    else
        local where, least = n + 1, n > 0 and Far(r, n, x, y) or 0
        if r.loop and n > 0 then least = math.huge end
        if not r.loop and n > 0 and Far(r, 1, x, y) < least then where, least = 1, Far(r, 1, x, y) end
        for i = 1, n - (r.loop and 0 or 1) do
            local more = Far(r, i, x, y) + Far(r, i % n + 1, x, y) - Leg(r, i)
            if more < least then where, least = i + 1, more end
        end
        table.insert(stops, where, { x, y })
        if n > 0 and where <= r.at then r.at = r.at + 1 end
    end
    Redraw()
end

local function Keep(mapID, r, name)
    local _, i = Saved(mapID, name)
    fm.db.routes = fm.db.routes or {}
    local list = fm.db.routes[mapID] or {}
    fm.db.routes[mapID] = list
    list[i or #list + 1] = { name = name, loop = r.loop, stops = Copy(r.stops) }
    r.name, r.own = name, true
    fm.Print(LF("Route \"%s\" saved.", name))
    fm.book.Refresh()
end

function route.Save(anchor)
    local r = fm.char.route
    fm.Ask({ title = L("Save route"), input = r.name, anchor = anchor, yes = L("Save"), run = function(name)
        name = strtrim(name)
        if name == "" or fm.char.route ~= r then return end
        if Saved(r.map, name) and not (r.own and r.name == name) then
            fm.Ask({ title = L("Save route"), anchor = anchor, yes = L("Replace"), run = function() Keep(r.map, r, name) end,
                text = LF("There is already a route \"%s\". Replace it?", name) })
        else
            Keep(r.map, r, name)
        end
    end })
end

function route.Delete(anchor)
    local r = fm.char.route
    fm.Ask({ title = L("Delete route"), anchor = anchor, yes = L("Delete"), text = LF("Your saved route \"%s\" is deleted.", r.name), run = function()
        local _, i = Saved(r.map, r.name)
        if i then table.remove(fm.db.routes[r.map], i) end
        if fm.char.route == r then route.Stop() end
        fm.book.Refresh()
    end })
end

--------------------------------------------------------------------
-- Following it
--------------------------------------------------------------------

-- The stop after this one, and the direction from there: at the end of a line it goes back.
local function Step(r, k, dir)
    local n = #r.stops
    if r.loop then return (k + dir - 1) % n + 1, dir end
    if k + dir < 1 or k + dir > n then dir = -dir end
    return math.max(1, math.min(n, k + dir)), dir
end

-- The stop so many before this one, nil: a line begins there.
local function Before(r, k, steps)
    local n = #r.stops
    k = k - r.dir * steps
    if r.loop then return steps < n and (k - 1) % n + 1 or nil end
    return k >= 1 and k <= n and k or nil
end

-- The next stop: walked past one, on to the one after it. Past two others in a row, the route goes on from
-- there and in their direction: you turned round, or began somewhere else.
local function Follow()
    local r = fm.char.route
    local x, y
    if r then x, y = Place(r.map) end
    if not (x and y and r.stops[1]) then return end
    if not r.begun then Begin(r, x, y); Redraw(); return end
    local n = #r.stops
    local best, bestFar
    local k, dir = r.at, r.dir
    for _ = 0, math.min(AHEAD, r.loop and math.floor((n - 1) / 2) or n - 1) do
        local far = Far(r, k, x, y)
        -- a later one only when the next one is left behind: stops lie close together, the way to it can lead past them
        if far <= NEAR and (not best or far < bestFar) and (k == r.at or Far(r, r.at, x, y) > 2 * NEAR) then best, bestFar = k, far end
        k, dir = Step(r, k, dir)
        if dir ~= r.dir then break end -- not past the end of a line
    end
    if best then
        r.at, r.reached, r.stray = best, true, nil
        return
    end
    if r.reached then
        if Far(r, r.at, x, y) > LEAVE then
            r.at, r.dir = Step(r, r.at, r.dir)
            r.reached = nil
        end
        return
    end
    local last = Before(r, r.at, 1)
    if last and Far(r, r.at, x, y) <= Far(r, r.at, r.stops[last][1], r.stops[last][2]) + LEAVE then return end -- on the way
    local near, far = Nearest(r, x, y)
    if far > NEAR or near == r.stray then return end
    local step = near - (r.stray or near)
    if r.loop and math.abs(step) > n / 2 then step = step > 0 and step - n or step + n end
    if step ~= 0 and math.abs(step) <= AHEAD then
        r.at, r.dir, r.reached, r.stray = near, step > 0 and 1 or -1, true, nil
    else
        r.stray = near
    end
end
fm.OnTick(function()
    Follow()
    if fm.char.route then route.World() end -- the leg from you to the next stop moves with you; the journal draws itself every second
end)

fm.Listen("LINE_OUT", function() -- fishing at any stop: the route goes on from there, the other way when you came back to it
    local r = fm.char.route
    local x, y
    if r then x, y = Place(r.map) end
    if not (x and y) then return end
    local best, far = Nearest(r, x, y)
    if not best or far > NEAR then return end
    if r.cast then
        for steps = 1, 3 do if Before(r, r.cast, steps) == best and best ~= r.at then r.dir = -r.dir break end end
    end
    r.at, r.reached, r.begun, r.stray, r.cast = best, true, true, nil, best
end)

--------------------------------------------------------------------
-- The lines
--------------------------------------------------------------------

local function Layer(parent, above)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints(parent)
    f:SetFrameLevel(parent:GetFrameLevel() + above)
    f.lines = {}
    return f
end

local function Line(f, i, alpha, thick, point, ax, ay, bx, by)
    local line = f.lines[i]
    if not line then line = f:CreateLine(nil, "ARTWORK"); f.lines[i] = line end
    line:SetColorTexture(1, 0.9, 0.35, alpha)
    line:SetThickness(thick)
    line:SetStartPoint(point, f, ax, ay)
    line:SetEndPoint(point, f, bx, by)
    line:Show()
end

local function Rest(f, used) for i = used + 1, #f.lines do f.lines[i]:Hide() end end

-- The route on a map of this size; f: its layer or nil when there was none yet. Returns the layer.
local function Draw(f, parent, above, mapID, width, height, thick)
    local r = fm.char.route
    if not (r and r.map == mapID) then
        if f then f:Hide() end
        return f
    end
    f = f or Layer(parent, above)
    local n = #r.stops
    local legs = r.loop and n > 2 and n or math.max(0, n - 1)
    for k = 1, legs do
        local a, b = r.stops[k], r.stops[k % n + 1]
        Line(f, k, PALE, thick, "TOPLEFT", a[1] * width, -a[2] * height, b[1] * width, -b[2] * height)
    end
    local x, y = Place(mapID)
    local to = r.stops[r.at]
    if x and y and to then
        legs = legs + 1
        Line(f, legs, BRIGHT, thick * 1.5, "TOPLEFT", x * width, -y * height, to[1] * width, -to[2] * height)
    end
    Rest(f, legs)
    f:Show()
    return f
end

local world = {}
function route.World(layer, mapID, width, height, k) -- without arguments: again as it was
    if layer then world.layer, world.map, world.width, world.height, world.k = layer, mapID, width, height, k end
    if world.layer and WorldMapFrame:IsShown() then
        world.lines = Draw(world.lines, world.layer, 1, world.map, world.width, world.height, 2 * world.k)
    end
end

-- On a row of CatchMap.lua, with its buttons in the upper left corner: which route, below it what can be done with it.
-- A right click on a pool takes it out of the route or adds it. count: how many places the map shows.
local function Buttons(row)
    local function Button(width, text, click)
        local b = CreateFrame("Button", nil, row.box, "UIPanelButtonTemplate")
        b:SetSize(width, 20)
        b:SetText(text)
        b:SetScript("OnClick", click)
        return b
    end
    local choose = fm.list.Dropdown(row.box, function(self) route.Choose(row.routeMap, self) end)
    choose:SetPoint("TOPLEFT", 8, -6)
    local turn = Button(130, "", function() route.Turn(); fm.book.Refresh() end)
    turn:SetPoint("TOPLEFT", choose, "BOTTOMLEFT", -4, -6)
    local save = Button(90, L("Save"), function(self) route.Save(self) end)
    save:SetPoint("LEFT", turn, "RIGHT", 4, 0)
    local delete = Button(90, L("Delete"), function(self) route.Delete(self) end)
    delete:SetPoint("LEFT", save, "RIGHT", 4, 0)
    row.box:HookScript("OnMouseUp", function(_, button)
        if button ~= "RightButton" or not row.routeMap then return end
        local x, y = fm.spots.Cursor(row)
        local best, bestFar = nil, fm.db.poolMapSize / 2 + 2 -- the icon under the mouse, the nearest of several
        for _, pin in ipairs(row.poolPins or {}) do
            if pin:IsShown() then
                local far = math.sqrt(((pin.cluster.x - x) * row.routeWidth) ^ 2 + ((pin.cluster.y - y) * row.routeHeight) ^ 2)
                if far <= bestFar then best, bestFar = pin, far end
            end
        end
        if not best then return end
        route.Switch(row.routeMap, best.cluster.x, best.cluster.y)
        fm.book.Refresh()
        best.Tip() -- says the other thing now
    end)
    return { choose = choose, turn = turn, save = save, delete = delete }
end

function route.Journal(row, mapID, width, height, count)
    row.routeLines = Draw(row.routeLines, row.canvas, 4, mapID, width, height, 2)
    row.routeMap, row.routeWidth, row.routeHeight = mapID, width, height
    if not (mapID or row.routeButtons) then return end
    row.routeButtons = row.routeButtons or Buttons(row)
    local b, r = row.routeButtons, fm.char.route
    if not (r and r.map == mapID) then r = nil end
    for _, button in pairs(b) do button:SetFrameLevel(row.box:GetFrameLevel() + 11) end -- over the pool icons
    b.choose.Write(r and r.name or L("Choose a route"))
    b.turn:SetText(L(r and r.loop and "Loop" or "There and back"))
    b.choose:SetShown(mapID and (r or count > 0 or fm.db.routes and fm.db.routes[mapID] and fm.db.routes[mapID][1]) and true or false)
    b.turn:SetShown(r ~= nil)
    b.save:SetShown(r ~= nil and r.stops[1] ~= nil)
    b.delete:SetShown(r ~= nil and r.own == true)
end

-- The part of a line inside the minimap (in shares of its radius, you are 0, 0), nil: none.
function route.Clip(ax, ay, bx, by, edge, square)
    local dx, dy = bx - ax, by - ay
    local from, to = 0, 1
    if square then
        for _, axis in ipairs({ { ax, dx }, { ay, dy } }) do
            local p, step = axis[1], axis[2]
            if step == 0 then
                if math.abs(p) > edge then return nil end
            else
                local t1, t2 = (-edge - p) / step, (edge - p) / step
                from, to = math.max(from, math.min(t1, t2)), math.min(to, math.max(t1, t2))
            end
        end
    else
        local a, b = dx * dx + dy * dy, ax * dx + ay * dy
        local root = b * b - a * (ax * ax + ay * ay - edge * edge)
        if a == 0 or root <= 0 then return nil end
        root = math.sqrt(root)
        from, to = math.max(0, (-b - root) / a), math.min(1, (-b + root) / a)
    end
    if from >= to then return nil end
    return ax + from * dx, ay + from * dy, ax + to * dx, ay + to * dy
end

local mini
local function DrawMini()
    local r = fm.char.route
    local view = r and fm.Whereabouts() == r.map and fm.poolMap.View(r.map)
    local used = 0
    local function Leg(alpha, thick, ax, ay, bx, by)
        ax, ay, bx, by = route.Clip(ax, ay, bx, by, view.edge, view.square)
        if not ax then return end
        used = used + 1
        Line(mini, used, alpha, thick, "CENTER", ax * view.halfW, ay * view.halfH, bx * view.halfW, by * view.halfH)
    end
    local n = r and #r.stops or 0
    if view and n > 0 then
        local x, y = fm.poolMap.ToMini(view, r.stops[1][1], r.stops[1][2])
        for k = 1, r.loop and n > 2 and n or n - 1 do
            local to = r.stops[k % n + 1]
            local nextX, nextY = fm.poolMap.ToMini(view, to[1], to[2])
            Leg(PALE, 2, x, y, nextX, nextY)
            x, y = nextX, nextY
        end
        local to = r.stops[r.at]
        Leg(BRIGHT, 3, 0, 0, fm.poolMap.ToMini(view, to[1], to[2]))
    end
    Rest(mini, used)
end

function route.Mini() -- made with the first route
    if not mini then
        if not (Minimap and fm.char.route) then return end
        mini = Layer(Minimap, 2)
        local since = 0
        mini:SetScript("OnUpdate", function(_, elapsed)
            since = since + elapsed
            if since < 0.05 then return end
            since = 0
            DrawMini()
        end)
    end
    mini:SetShown(fm.char.route ~= nil)
end
fm.OnLogin(function()
    local r = fm.char.route
    if r and not r.dir then fm.char.route = nil end -- of the first version, which knew only loops
    route.Mini()
end)
