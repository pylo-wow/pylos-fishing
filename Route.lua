-- A round trip over the pools of a zone (the icons its map shows, PoolMap.lua), drawn on the world map, the minimap and
-- the map of the journal. A pool cannot be seen by the addon, so the route goes to places, not to pools that are there.
-- Kept per character: fm.char.route = { map, stops = { { x, y }, ... } in the order of the trip, at = the next one,
-- reached = you were there, begun = you were in the zone since it was planned }.

local _, fm = ...
local L, LF = fm.L, fm.LF

local NEAR, LEAVE = 30, 45 -- yards: at a stop, gone from it again (you stand about 15 yards beside the pool)
local AHEAD = 4            -- so many stops can be left out by walking past; further ones only by fishing there
local PALE, BRIGHT = 0.4, 1
local route = {}
fm.route = route

--------------------------------------------------------------------
-- The order
--------------------------------------------------------------------

-- The order of a short round trip over points { x, y } in yards: always to the nearest one, then every change that
-- makes it shorter: a piece turned round, or up to three stops put elsewhere. Returns the numbers and the length.
function route.Order(points)
    local n = #points
    local d, tour, used = {}, { 1 }, { true }
    for i = 1, n do
        d[i] = {}
        for j = 1, n do d[i][j] = math.sqrt((points[i][1] - points[j][1]) ^ 2 + (points[i][2] - points[j][2]) ^ 2) end
    end
    for k = 2, n do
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
    return tour, length
end

--------------------------------------------------------------------
-- Planning and following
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
    if fm.Whereabouts() == mapID then return fm.MapPosition(mapID) end
end

local function Far(r, k, x, y)
    local w, h = Yards(r.map)
    local stop = r.stops[k]
    return math.sqrt(((stop[1] - x) * w) ^ 2 + ((stop[2] - y) * h) ^ 2)
end

-- From here: the nearest stop first, then the way round with the nearer second one.
local function Begin(r, x, y)
    local n, best = #r.stops, 1
    for k = 2, n do if Far(r, k, x, y) < Far(r, best, x, y) then best = k end end
    local on, back, stops = r.stops[best % n + 1], r.stops[(best - 2) % n + 1], {}
    local turned = Far(r, best, back[1], back[2]) < Far(r, best, on[1], on[2])
    for k = 1, n do stops[k] = r.stops[(best - 1 + (turned and 1 - k or k - 1)) % n + 1] end
    r.stops, r.at, r.reached, r.begun = stops, 1, nil, true
end

local function Redraw()
    fm.poolMap.Refresh()
    route.Mini()
end

function route.Plan(mapID)
    local stops = mapID and Stops(mapID) or {}
    if #stops < 2 then fm.Print("Too few pools are known here for a route.") return end
    local w, h = Yards(mapID)
    local points, r = {}, { map = mapID, stops = {}, at = 1 }
    for i, stop in ipairs(stops) do points[i] = { stop[1] * w, stop[2] * h } end
    local order, length = route.Order(points)
    for k, i in ipairs(order) do r.stops[k] = stops[i] end
    local x, y = Place(mapID)
    if x and y then Begin(r, x, y) end
    fm.char.route = r
    fm.Print(LF("Route over %d pool places, %s. Not every place has a pool right now.", #stops, fm.Distance(length)))
    Redraw()
end

function route.Stop()
    fm.char.route = nil
    Redraw()
end

function route.Toggle(mapID) -- the button of a zone's map; /pf route: the zone you are in
    local r = fm.char.route
    if r and (not mapID or r.map == mapID) then
        route.Stop()
        fm.Print("The route is over.")
    else
        route.Plan(mapID or (fm.Whereabouts()))
    end
end

-- The next stop: walked past one, on to the one after it.
local function Follow()
    local r = fm.char.route
    local x, y
    if r then x, y = Place(r.map) end
    if not (x and y) then return end
    if not r.begun then Begin(r, x, y); Redraw(); return end
    local n = #r.stops
    local best, bestFar
    for ahead = 0, math.min(AHEAD, n - 1) do
        local k = (r.at - 1 + ahead) % n + 1
        local far = Far(r, k, x, y)
        if far <= NEAR and (not best or far < bestFar) then best, bestFar = k, far end
    end
    if best then
        r.at, r.reached = best, true
    elseif r.reached and Far(r, r.at, x, y) > LEAVE then
        r.at, r.reached = r.at % n + 1, nil
    end
end
fm.OnTick(function()
    Follow()
    if fm.char.route then route.World() end -- the leg from you to the next stop moves with you; the journal draws itself every second
end)

fm.Listen("LINE_OUT", function() -- fishing at any stop: the route goes on from there
    local r = fm.char.route
    local x, y
    if r then x, y = Place(r.map) end
    if not (x and y) then return end
    local best = r.at
    for k = 1, #r.stops do if Far(r, k, x, y) < Far(r, best, x, y) then best = k end end
    if Far(r, best, x, y) <= NEAR then r.at, r.reached, r.begun = best, true, true end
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
    local legs = n > 2 and n or 1
    for k = 1, legs do
        local a, b = r.stops[k], r.stops[k % n + 1]
        Line(f, k, PALE, thick, "TOPLEFT", a[1] * width, -a[2] * height, b[1] * width, -b[2] * height)
    end
    local x, y = Place(mapID)
    if x and y then
        local to = r.stops[r.at]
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

-- On a row of CatchMap.lua, with the button; count: how many places its map shows.
function route.Journal(row, mapID, width, height, count)
    row.routeLines = Draw(row.routeLines, row.canvas, 4, mapID, width, height, 2)
    local b = row.routeButton
    if not b then
        if not mapID then return end
        b = CreateFrame("Button", nil, row.box, "UIPanelButtonTemplate")
        b:SetSize(120, 20)
        b:SetPoint("TOPLEFT", 4, -4)
        b:SetScript("OnClick", function() route.Toggle(row.routeMap); fm.book.Refresh() end)
        row.routeButton = b
    end
    row.routeMap = mapID
    local on = mapID and fm.char.route and fm.char.route.map == mapID
    b:SetFrameLevel(row.box:GetFrameLevel() + 11) -- over the pool icons
    b:SetText(L(on and "End route" or "Plan a route"))
    b:SetShown(mapID and (on or count > 1) or false)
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
    if view then
        local n = #r.stops
        local x, y = fm.poolMap.ToMini(view, r.stops[1][1], r.stops[1][2])
        for k = 1, n > 2 and n or 1 do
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
fm.OnLogin(route.Mini)
