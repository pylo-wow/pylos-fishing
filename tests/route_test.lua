-- Offline check: Route.lua with PoolMap.lua: the order, following it, the lines on the three maps, the tournament's places.
local dir = arg[1]
local H = dofile(dir .. "/tests/harness.lua")
dofile(dir .. "/tests/frame_stub.lua")()
local plain = CreateFrame
CreateFrame = function(...)
    local f = plain(...)
    f.CreateLine = function()
        local line = { shown = false }
        return setmetatable(line, { __index = { SetColorTexture = function(s, _, _, _, a) s.alpha = a end, SetThickness = function() end,
            SetStartPoint = function(s, _, _, x, y) s.ax, s.ay = x, y end, SetEndPoint = function(s, _, _, x, y) s.bx, s.by = x, y end,
            Show = function(s) s.shown = true end, Hide = function(s) s.shown = false end } })
    end
    return f
end
local fm = H.newFm()
local logins, ticks, heard, said = {}, {}, {}, {}
local here, px, py = 7, 0.1, 0.1
local canvas = CreateFrame("Frame"); canvas.GetWidth = function() return 1000 end; canvas.GetHeight = function() return 1000 end; canvas.GetScale = function() return 1 end
WorldMapFrame = CreateFrame("Frame"); WorldMapFrame.shown = true; WorldMapFrame.ScrollContainer = { Child = canvas }; WorldMapFrame.GetMapID = function() return 7 end
hooksecurefunc = function() end
Minimap = CreateFrame("Frame", "Minimap"); Minimap.GetWidth = function() return 200 end; Minimap.GetHeight = function() return 200 end
C_Minimap = { GetViewRadius = function() return 100 end }
GetTime = function() return 1 end
fm.OnLogin, fm.OnTick = function(fn) logins[#logins + 1] = fn end, function(fn) ticks[#ticks + 1] = fn end
fm.Listen, fm.On = function(name, fn) heard[name] = fn end, function() end
fm.Print = function(s) said[#said + 1] = s end
fm.L, fm.LF = function(s) return s end, string.format
fm.Whereabouts, fm.MapPosition = function() return here end, function() return px, py end
fm.MapYards, fm.GetCVar, fm.Facing = function() return 1000, 1000 end, function() return "0" end, function() return 0 end
fm.Distance = function(y) return ("%d yd"):format(y) end
fm.IsPoolName = function() return true end
local day, sod = 2, 0
fm.extraWindow = { START = 100, END = 200, ServerNow = function() return day, sod end }
fm.book = { Refresh = function() end }
fm.db = { poolSpots = {}, poolKnown = true, poolMapSize = 24, poolMapOpacity = 100, poolMiniSize = 16, poolMiniOpacity = 100, poolMinimap = true }
fm.settings = { POOL_ICONS = { {}, {} }, Slider = function() return function() end end }
fm.char = {}
-- a square of four places, given crosswise, and one that belongs to the tournament
fm.poolPlaces = { [7] = { 20000, 20000, 80000, 80000, 80000, 20000, 20000, 80000, 50000, 50000 } }
fm.tournamentPlaces = { [7] = { 5 } }
for _, name in ipairs({ "PoolMap", "Route" }) do assert(loadfile(dir .. "/" .. name .. ".lua"))("PylosFishing", fm) end
local route, eq = fm.route, H.eq
local function Near(a, b, what) assert(math.abs(a - b) < 0.01, what .. ": " .. tostring(a) .. ", wanted " .. b) end
local function Tick() for _, fn in ipairs(ticks) do fn() end end
local function At(x, y) px, py = x, y; Tick() end

-- the order: no crossings, never longer than what a blind search finds; every place once
local tour, length = route.Order({ { 0, 0 }, { 10, 10 }, { 10, 0 }, { 0, 10 } })
Near(length, 40, "round the square")
math.randomseed(3)
local over = 0
for _ = 1, 40 do
    local n, points = 7, {}
    for i = 1, n do points[i] = { math.random() * 100, math.random() * 100 } end
    local best = math.huge
    local function Try(list, k, sum)
        local function D(a, b) return math.sqrt((points[a][1] - points[b][1]) ^ 2 + (points[a][2] - points[b][2]) ^ 2) end
        if k > n then best = math.min(best, sum + D(list[n], list[1])); return end
        for i = k, n do list[k], list[i] = list[i], list[k]; Try(list, k + 1, sum + D(list[k - 1], list[k])); list[k], list[i] = list[i], list[k] end
    end
    Try({ 1, 2, 3, 4, 5, 6, 7 }, 2, 0)
    local seen = {}
    tour, length = route.Order(points)
    for _, i in ipairs(tour) do assert(not seen[i], "twice"); seen[i] = true end
    eq(#tour, n, "every place"); assert(length >= best - 0.01 and length < best * 1.12, "near the best: " .. length .. ", " .. best)
    over = over + (length / best - 1) / 40
end
assert(over < 0.006, "on average hardly longer than the best: " .. over)
math.randomseed(3); local sum = 0
for _ = 1, 20 do
    local p = {}
    for i = 1, 40 do p[i] = { math.random() * 100, math.random() * 100 } end
    sum = sum + select(2, route.Order(p)) / 20
end
assert(sum < 530, "many places: turning round and moving both help (without one of them 537 or more): " .. sum)
for n = 1, 4 do local p = {}; for i = 1, n do p[i] = { i, i * i } end; eq(#(route.Order(p)), n, n .. " places") end
eq(#(route.Order({ { 1, 1 }, { 1, 1 }, { 1, 1 }, { 1, 1 }, { 1, 1 } })), 5, "all in one place: comes to an end")

-- planned in the zone: the nearest first, without the tournament's place
route.Toggle(); local r = fm.char.route
eq(#r.stops, 4, "without the tournament"); eq(r.stops[1][1], 0.2, "the nearest first"); eq(r.stops[1][2], 0.2, "the nearest first")
eq(said[1], "Route over 4 pool places, 2400 yd. Not every place has a pool right now.", "says how long")
-- the world map: four legs, and the bright one from you to the next stop
local lines
for _, f in ipairs(ALL_FRAMES) do if f.lines and f.lines[5] then lines = f.lines end end
Near(lines[1].ax, 200, "a leg"); Near(lines[1].ay, -200, "a leg, down is minus")
eq(lines[5].alpha, 1, "bright"); Near(lines[5].ax, 100, "from you"); Near(lines[5].bx, 200, "to the next")
At(0.15, 0.1); Near(lines[5].ax, 150, "moves with you"); eq(r.at, 1, "not there yet")
-- there, and gone again: the next one; standing still changes nothing
At(0.19, 0.2); eq(r.at, 1, "there"); eq(r.reached, true, "there"); At(0.2, 0.24); eq(r.at, 1, "fishing beside it")
At(0.2, 0.26); eq(r.at, 2, "gone from it: the next"); eq(r.reached, nil, "not there yet")
local third = r.stops[3]; At(third[1], third[2]); eq(r.at, 3, "one left out by walking past")
At(0.5, 0.5); eq(r.at, 4, "and on"); local last = r.stops[4]; At(last[1], last[2]); At(0.5, 0.5); eq(r.at, 1, "round again")
-- another zone: nothing moves, no bright line; no position: nothing breaks
here = 8; At(0.8, 0.8); eq(r.at, 1, "elsewhere"); eq(lines[5].shown, false, "not you on this map"); here = 7
px, py = nil, nil; Tick(); eq(r.at, 1, "no position"); heard.LINE_OUT(); px, py = 0.5, 0.5

-- the way round begins with the nearer second stop
fm.tournamentPlaces[7] = nil
fm.poolPlaces[7] = { 10000, 10000, 90000, 10000, 90000, 40000, 10000, 40000 }; route.Plan(7); r = fm.char.route
px, py = 0.1, 0.1; route.Plan(7); r = fm.char.route; eq(r.stops[1][2], 0.1, "starts here"); eq(r.stops[2][1], 0.1, "down, the shorter way"); eq(r.stops[2][2], 0.4, "down")
for _, corner in ipairs({ { 0.9, 0.1 }, { 0.9, 0.4 }, { 0.1, 0.4 } }) do
    px, py = corner[1], corner[2]; route.Plan(7); r = fm.char.route
    eq(r.stops[1][1], px, "starts here"); eq(r.stops[1][2], py, "starts here"); eq(r.stops[2][1], px, "the short side first, whichever way round")
end

-- many stops: walking past only counts for the next ones, fishing anywhere
local many = {}
for i = 1, 20 do many[#many + 1], many[#many + 2] = i * 4500, i % 2 == 0 and 50000 or 51000 end
fm.poolPlaces[7] = many; px, py = 0.045, 0.51; route.Plan(7); r = fm.char.route; eq(#r.stops, 20, "twenty"); Tick()
At(r.stops[12][1], r.stops[12][2]); eq(r.at, 2, "far ahead: only passing"); heard.LINE_OUT(); eq(r.at, 12, "fishing there: from there on")

-- planned from afar: begins where you come in
here = 8; route.Plan(7); r = fm.char.route; eq(r.begun, nil, "not yet"); here = 7; px, py = 0.9, 0.5; Tick()
eq(r.begun, true, "in the zone"); Near(r.stops[1][1], 0.9, "from here")

-- while the tournament runs its place counts too
fm.poolPlaces[7], fm.tournamentPlaces[7] = { 20000, 20000, 80000, 80000, 80000, 20000, 20000, 80000, 50000, 50000 }, { 5 }
local function Count() route.Plan(7); return #fm.char.route.stops end
day, sod = 1, 99; eq(Count(), 4, "not before it"); sod = 100; eq(Count(), 5, "from 2 pm"); sod = 200; eq(Count(), 4, "until 4 pm"); day = 2
fm.db.poolSpots[7] = { { name = "School of Tastyfish", x = 0.5, y = 0.5, n = 1, visits = 1 } }; eq(Count(), 4, "fished on that day: still only then")
fm.db.poolSpots[7][2] = { name = "Oily Blackmouth School", x = 0.5, y = 0.5, n = 1, visits = 1 }; eq(Count(), 5, "another pool was there: always")
for _, name in ipairs({ "School of Tastyfish", "Ein Schwarm Leckerfische" }) do -- far from every known place
    fm.db.poolSpots[7] = { { name = name, x = 0.2, y = 0.2, n = 1, visits = 1 } }; eq(Count(), 4, "at a place of other pools: stays")
    fm.db.poolSpots[7] = { { name = name, x = 0.5, y = 0.9, n = 1, visits = 1 } }
    eq(Count(), 4, "found yourself: " .. name); day, sod = 1, 150; eq(Count(), 6, "while it runs"); day = 2
    fm.db.poolSpots[7][2] = { name = "Oily Blackmouth School", x = 0.5, y = 0.9, n = 1, visits = 1 }; eq(Count(), 5, "with another pool: always")
end
fm.db.poolSpots[7] = nil

-- the minimap: cut off at its edge, round or square
local function Cut(square, ...) local a, b, c, d = route.Clip(...); return a and ("%.2f %.2f %.2f %.2f"):format(a, b, c, d) or "none" end
eq(Cut(nil, -2, 0, 2, 0, 0.9), "-0.90 0.00 0.90 0.00", "through the circle"); eq(Cut(nil, 0, 0, 0, 2, 0.9), "0.00 0.00 0.00 0.90", "from you out")
eq(Cut(nil, 2, -1, 2, 1, 0.9), "none", "beside it"); eq(Cut(nil, 2, 0, 3, 0, 0.9), "none", "on its way out"); eq(Cut(nil, 0.1, 0.1, 0.1, 0.1, 0.9), "none", "no length")
eq(Cut(nil, 0.8, -2, 0.8, 2, 0.9, true), "0.80 -0.90 0.80 0.90", "the square"); eq(Cut(nil, 1, -2, 1, 2, 0.9, true), "none", "beside the square")
eq(Cut(nil, -2, 0.85, 2, 0.85, 0.9, true), "-0.90 0.85 0.90 0.85", "in its corners")
px, py = 0.2, 0.15; route.Plan(7)
local mini
for _, f in ipairs(ALL_FRAMES) do if f.lines and f.scripts.OnUpdate then mini = f end end
eq(mini.shown, true, "there with a route")
mini.scripts.OnUpdate(mini, 0.1)
local bright
for _, line in ipairs(mini.lines) do if line.shown then
    assert(math.sqrt(line.ax ^ 2 + line.ay ^ 2) < 90.01 and math.sqrt(line.bx ^ 2 + line.by ^ 2) < 90.01, "inside the circle")
    if line.alpha == 1 then bright = line end
end end
Near(bright.ax, 0, "from you"); Near(bright.by, -50, "50 yards south, half way to the edge")

-- the map of the journal: lines and the button, only where a route can be
local row = { canvas = CreateFrame("Frame"), box = CreateFrame("Frame") }
fm.DrawPoolPins(row, 7, 500, 500)
eq(row.routeButton.shown, true, "the button"); eq(row.routeButton.text, "End route", "its word"); Near(row.routeLines.lines[1].ax, fm.char.route.stops[1][1] * 500, "lines")
row.routeButton.scripts.OnClick(); eq(fm.char.route, nil, "ended"); eq(said[#said], "The route is over.", "says so"); eq(mini.shown, false, "gone from the minimap")
fm.DrawPoolPins(row, 7, 500, 500); eq(row.routeLines.shown, false, "and from the map"); eq(row.routeButton.text, "Plan a route", "again")
fm.DrawPoolPins(row, 9, 500, 500); eq(row.routeButton.shown, false, "no pools: no button")
fm.DrawPoolPins(row, false, 500, 500); eq(row.routeButton.shown, false, "the map of a fish: no button")
route.Plan(9); eq(fm.char.route, nil, "no route"); eq(said[#said], "Too few pools are known here for a route.", "and why")
print("route tests ok")
