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
fm.routeAreas = { [7] = { { "Upper half", 0, 0, 100, 0, 100, 50, 0, 50 }, { { 5, 6 }, 0, 70, 50, 0, 100, 0, 100, 100, 0, 100 }, { "Alone", 70, 70, 90, 70, 90, 90, 70, 90 } } }
C_Map = { GetAreaInfo = function(id) return "Area " .. id end }
fm.settings = { POOL_ICONS = { {}, {} }, Slider = function() return function() end end }
fm.char = {}
-- a square of four places, given crosswise, and one that belongs to the tournament
fm.poolKinds = {}
fm.poolPlaces = { [7] = { 20000, 20000, 80000, 80000, 80000, 20000, 20000, 80000, 50000, 50000 } }
fm.tournamentPlaces, fm.poolTiers = { [7] = { 5 } }, {}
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

-- where the first beginning is not the best one (Hillsbrad was 7 % longer from it)
local worse = 0
for _ = 1, 30 do
    local p = {}; for i = 1, 25 do p[i] = { math.random() * 100, math.random() * 100 } end
    local _, one = route.Order(p, true); p[1], p[13] = p[13], p[1]; local _, two = route.Order(p, true); worse = worse + math.abs(one / two - 1) / 30
end
assert(worse < 0.022, "hardly depends on which place is the first: " .. worse)
-- a line: without the way back to the first
tour, length = route.Order({ { 0, 0 }, { 30, 0 }, { 10, 0 }, { 20, 5 } }, true)
eq(table.concat(tour, " "), "1 3 4 2", "along the coast"); Near(length, 10 + 2 * math.sqrt(125), "one way")
for n = 1, 4 do local p = {}; for i = 1, n do p[i] = { i, i * i } end; eq(#(route.Order(p, true)), n, n .. " places in a line") end
eq(#(route.Order({})), 0, "no place")

-- what there is to choose, and choosing it by its name
local function Names() local out = {}; for i, item in ipairs(route.Choices(7)) do out[i] = item.name .. (item.note and " (" .. item.note .. ")" or "") end; return table.concat(out, ", ") end
local function Choose(name) for _, item in ipairs(route.Choices(7)) do if item.name == name then item.run(); return fm.char.route end end; error("not to choose: " .. name) end
eq(Names(), "Whole zone (4 places), Upper half (2 places), Area 5, Area 6 (3 places), Empty route", "without the tournament's place, without a stretch of one")
-- round the square: a loop, the nearest first and the way round where the second one is nearer
local r = Choose("Whole zone")
eq(#r.stops, 4, "without the tournament"); eq(r.loop, true, "a loop"); eq(r.stops[r.at][1], 0.2, "the nearest first"); eq(r.stops[r.at][2], 0.2, "the nearest first")
eq(said[1], 'Route "Whole zone": 4 places, a loop of 2400 yd. Not every place has a pool right now.', "says how long")
eq(Names():sub(1, 9), "End route", "to end it")
-- the world map: four legs, and the bright one from you to the next stop
local lines
for _, f in ipairs(ALL_FRAMES) do if f.lines and f.lines[5] then lines = f.lines end end
eq(lines[5].alpha, 1, "bright"); Near(lines[5].ax, 100, "from you"); Near(lines[5].bx, 200, "to the next"); Near(lines[5].by, -200, "down is minus")
At(0.15, 0.1); Near(lines[5].ax, 150, "moves with you"); eq(r.reached, nil, "not there yet")
-- there, and gone again: the next one; standing still changes nothing
local function Next(k) return (k + r.dir - 1) % #r.stops + 1 end
local first = r.at
At(0.19, 0.2); eq(r.at, first, "there"); eq(r.reached, true, "there"); At(0.2, 0.24); eq(r.at, first, "fishing beside it")
At(0.2, 0.26); eq(r.at, Next(first), "gone from it: the next"); eq(r.reached, nil, "not there yet")
local third = Next(Next(first)); At(unpack(r.stops[third])); eq(r.at, third, "one left out by walking past")
At(0.5, 0.5); eq(r.at, Next(third), "and on"); At(unpack(r.stops[r.at])); At(0.5, 0.5); eq(r.at, first, "round again")
-- another zone: nothing moves, no bright line; no position: nothing breaks
here = 8; At(0.8, 0.8); eq(r.at, first, "elsewhere"); eq(lines[5].shown, false, "not you on this map"); here = 7
px, py = nil, nil; Tick(); eq(r.at, first, "no position"); heard.LINE_OUT(); px, py = 0.5, 0.5
-- as a line, and a loop again
route.Turn(); r = fm.char.route; eq(r.loop, false, "a line now"); eq(#r.stops, 4, "over the same places"); eq(lines[5].shown, false, "one leg less")
eq(said[#said], 'Route "Whole zone": 4 places, 1800 yd one way. Not every place has a pool right now.', "one way"); route.Turn(); eq(fm.char.route.loop, true, "and back")

-- a coast of ten places: by itself a line, there and back
local coast = {}
for i = 1, 10 do coast[2 * i - 1], coast[2 * i] = i * 9000, 50000 end
fm.poolPlaces[7], fm.tournamentPlaces[7] = coast, nil
local function X(k) return math.floor(r.stops[k][1] * 1000 + 0.5) / 90 end -- the number of a place from the left
local function To(n) At(n * 0.09, 0.5) end
px, py = 0.05, 0.5; r = Choose("Whole zone"); eq(r.loop, false, "a line"); eq(X(r.at), 1, "from this end")
for n = 1, 10 do To(n); eq(X(r.at), n, "along it") end
To(9.4); eq(X(r.at), 9, "turned round at the end"); for n = 9, 1, -1 do To(n); eq(X(r.at), n, "back") end
To(1.6); eq(X(r.at), 2, "and there again")
-- begun in the middle: the nearer end first
px, py = 0.27, 0.5; r = Choose("Whole zone"); To(3); To(2.4); eq(X(r.at), 2, "to the nearer end")
px, py = 0.72, 0.5; r = Choose("Whole zone"); To(8); To(8.6); eq(X(r.at), 9, "to the other end")
px, py = 0.9, 0.5; r = Choose("Whole zone"); To(10); To(9.4); eq(X(r.at), 9, "from the end inward")
-- turned round on the way: not at the first one behind you, but at the second; and one look back is not turning round
px, py = 0.05, 0.5; r = Choose("Whole zone"); for n = 1, 6 do To(n) end; To(6.6); eq(X(r.at), 7, "heading for the seventh")
To(5); eq(X(r.at), 7, "one back"); To(6.6); To(7); eq(X(r.at), 7, "went on"); To(7.6); To(6); To(5); eq(X(r.at), 5, "two back: turned round"); To(4.4); eq(X(r.at), 4, "goes on that way")
-- fishing at the one before the last one: turned round at once; fishing at the same or a later one: not
px, py = 0.05, 0.5; r = Choose("Whole zone"); for n = 1, 5 do To(n) end; heard.LINE_OUT(); To(5.6); To(5); heard.LINE_OUT(); To(5.6); eq(X(r.at), 6, "the same again")
To(4); heard.LINE_OUT(); To(3.4); eq(X(r.at), 3, "back from there")
-- lost it and came in elsewhere: two in a row are enough, one is not
px, py = 0.05, 0.5; r = Choose("Whole zone"); To(1); To(1.6); To(8); eq(X(r.at), 2, "one far ahead"); To(9); eq(X(r.at), 9, "two: from there on"); To(9.6); eq(X(r.at), 10, "in that direction")
-- fishing far ahead: from there on
px, py = 0.05, 0.5; r = Choose("Whole zone"); To(1); To(1.6); To(8); heard.LINE_OUT(); eq(X(r.at), 8, "fishing there: from there on")
-- set by hand: { stops }, which one is next, from which one you come
local function Set(stops, loop, at, dir) r = { map = 7, name = "x", stops = stops, loop = loop, at = at, dir = dir, begun = true }; fm.char.route = r end
local ten = {}; for k = 1, 10 do ten[k] = { k * 0.09, 0.5 } end
Set(ten, false, 10, 1); To(8); To(2); eq(r.at, 10, "two far from each other: not a direction"); Set(ten, false, 9, 1); To(7); eq(r.at, 9, "one back near the end")
for _, start in ipairs({ { 1, 1 }, { 10, -1 } }) do -- begun at either end: inward
    Set(ten, false, 1, 1); r.begun = nil; px, py = start[1] * 0.09, 0.5; Tick(); eq(r.at, start[1], "at an end"); eq(r.dir, start[2], "inward")
end
-- the way to the next one leads back past the two before it: goes on all the same
Set({ { 0.4, 0.47 }, { 0.34, 0.47 }, { 0.28, 0.5 }, { 0.7, 0.5 } }, false, 3, 1)
for x = 28, 70 do At(x / 100, 0.485); eq(r.dir, 1, "on the way to it") end; eq(r.at, 4, "arrived")
-- a round of four, fishing at every one: always the same way
for dir = -1, 1, 2 do
    Set({ { 0.2, 0.2 }, { 0.8, 0.2 }, { 0.8, 0.8 }, { 0.2, 0.8 } }, true, 1, dir)
    for _ = 1, 9 do At(unpack(r.stops[r.at])); heard.LINE_OUT(); eq(r.dir, dir, "the same way"); At(0.5, 0.5) end
end
-- stops close together: the way to the next one leads past a later one
fm.poolPlaces[7] = { 10000, 50000, 20000, 50000, 20000, 54000, 24000, 54000, 24000, 50000, 40000, 50000 }
px, py = 0.1, 0.5; r = Choose("Whole zone"); At(0.1, 0.5); At(0.15, 0.5); local to = r.at
local later = Next(Next(to)); local s, l = r.stops[to], r.stops[later]; At(l[1] + (s[1] - l[1]) * 0.45, l[2] + (s[2] - l[2]) * 0.45); eq(r.at, to, "still the next one")

-- taken out and put in by right click: the order of the others stays, the next one too
fm.poolPlaces[7] = coast; px, py = 0.05, 0.5; r = Choose("Whole zone"); for n = 1, 5 do To(n) end; To(5.6)
local function All() local out = {}; for k = 1, #r.stops do out[k] = X(k) end; if out[1] > out[#out] then local t = {}; for k = 1, #out do t[k] = out[#out + 1 - k] end; out = t end; return table.concat(out, " ") end
eq(route.At(7, 0.27, 0.505) ~= false, true, "on the route"); eq(route.At(7, 0.27, 0.6), false, "beside it"); eq(route.At(8, 0.27, 0.5), nil, "no route there")
route.Switch(7, 0.27, 0.5); eq(All(), "1 2 4 5 6 7 8 9 10", "the third taken out"); eq(X(r.at), 6, "still the sixth next")
route.Switch(7, 0.54, 0.5); eq(All(), "1 2 4 5 7 8 9 10", "the next one taken out"); eq(X(r.at), 7, "the one after it")
route.Switch(7, 0.27, 0.5); eq(All(), "1 2 3 4 5 7 8 9 10", "put in where it belongs"); eq(X(r.at), 7, "still the seventh")
route.Switch(7, 0.09, 0.5); route.Switch(7, 0.9, 0.5); route.Switch(7, 0.9, 0.5); eq(All(), "2 3 4 5 7 8 9 10", "at an end too"); route.Switch(8, 0.18, 0.5); eq(#r.stops, 8, "another map: nothing")
for n = 2, 10 do if n ~= 6 then route.Switch(7, n * 0.09, 0.5) end end; eq(#r.stops, 0, "all taken out"); Tick(); heard.LINE_OUT()
-- the same on a loop, every one of them as the next one, in both directions
fm.poolPlaces[7] = { 20000, 20000, 80000, 80000, 80000, 20000, 20000, 80000 }
for dir = -1, 1, 2 do for at = 1, 4 do for out = 1, 4 do
    px, py = nil, nil; r = Choose("Whole zone"); r.at, r.dir = at, dir
    local gone, want = r.stops[out], r.stops[out == at and Next(at) or at]
    route.Switch(7, gone[1], gone[2]); assert(r.stops[r.at] == want, "the next one: " .. dir .. " " .. at .. " " .. out)
    route.Switch(7, gone[1], gone[2]); eq(#r.stops, 4, "in again"); assert(r.stops[r.at] == want, "still the next one")
    local around = 0; for k = 1, 4 do local a, b = r.stops[k], r.stops[k % 4 + 1]; around = around + math.abs(a[1] - b[1]) + math.abs(a[2] - b[2]) end; Near(around, 2.4, "no crossing")
end end end

-- your own ones: from nothing, saved, chosen again, replaced, deleted
local ask, picked; fm.Ask, fm.Pick = function(spec) ask = spec end, function(spec) picked = spec end; strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
fm.poolPlaces[7] = coast; px, py = 0.05, 0.5; r = Choose("Empty route"); eq(#r.stops, 0, "nothing yet"); Tick(); route.Turn(); route.Turn(); r = fm.char.route
for _, n in ipairs({ 4, 2, 3 }) do route.Switch(7, n * 0.09, 0.5) end; eq(All(), "2 3 4", "in their order"); Tick(); eq(X(r.at), 2, "from here")
route.Save(); eq(ask.input, "My route", "a name to change"); ask.run("  "); eq(fm.db.routes, nil, "no name: not saved"); ask.run(" Bay "); eq(fm.db.routes[7][1].name, "Bay", "saved"); eq(r.name, "Bay", "its name now")
route.Switch(7, 0.36, 0.5); eq(#fm.db.routes[7][1].stops, 3, "the saved one stays as it was"); r = Choose("Bay"); eq(#r.stops, 3, "chosen again"); eq(r.own, true, "a saved one")
route.Switch(7, 0.36, 0.5); eq(#fm.db.routes[7][1].stops, 3, "changed, but not saved yet"); route.Save(); ask.run("Bay"); eq(#fm.db.routes[7][1].stops, 2, "saved again"); eq(#fm.db.routes[7], 1, "one of this name")
r = Choose("Whole zone"); route.Save(); ask.run("Bay"); eq(#fm.db.routes[7][1].stops, 2, "another route: asks first"); assert(ask.text:find("already"), "asks"); ask.run(); eq(#fm.db.routes[7][1].stops, 10, "replaced"); eq(#fm.db.routes[7], 1, "still one")
route.Delete(); ask.run(); eq(#fm.db.routes[7], 0, "deleted"); eq(fm.char.route, nil, "and over")
-- /pf route, and the button
route.Choose(); eq(Names(), "Whole zone (10 places), Area 5, Area 6 (9 places), Empty route", "the list"); eq(#picked.items, 3, "all of it"); picked.pick(picked.items[1]); eq(#fm.char.route.stops, 10, "chosen"); route.Stop()
here = 9; route.Choose(); eq(said[#said], "Too few pools are known here for a route.", "nothing to choose"); here = 7
-- a route of the first version, without a direction
fm.char.route = { map = 7, stops = { { 1, 1 } }, at = 1 }; for _, fn in ipairs(logins) do fn() end; eq(fm.char.route, nil, "an old one is over")

-- planned from afar: begins where you come in
here = 8; r = Choose("Whole zone"); eq(r.begun, nil, "not yet"); here = 7; px, py = 0.9, 0.5; Tick()
eq(r.begun, true, "in the zone"); eq(X(r.at), 10, "from here"); route.Stop()

-- while the tournament runs its place counts too
fm.poolPlaces[7], fm.tournamentPlaces[7] = { 20000, 20000, 80000, 80000, 80000, 20000, 20000, 80000, 50000, 50000 }, { 5 }
local function Count() return #Choose("Whole zone").stops end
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
px, py = 0.2, 0.15; Choose("Whole zone")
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

-- the map of the journal: lines, buttons, the right click
local mouse
fm.spots = { Cursor = function() return unpack(mouse) end }
fm.list = { Dropdown = function(parent, click) local b = CreateFrame("Button", nil, parent); b.scripts.OnClick = click; b.Write = function(s) b.text = s end; return b end }
fm.Tooltip = function() return { SetOwner = function() end, SetText = function() end, Show = function() end, AddLine = function(_, s) mouse.tip = s end } end
local row = { canvas = CreateFrame("Frame"), box = CreateFrame("Frame") }
row.box.HookScript = function(f, event, fn) f.scripts[event] = fn end
local function Draw(map) fm.DrawPoolPins(row, map, 500, 500) end
fm.book.Refresh = function() Draw(7) end
Draw(7); local b = row.routeButtons; r = fm.char.route
eq(b.choose.text, "Whole zone", "its name"); eq(b.turn.text, "Loop", "its kind"); eq(b.save.shown, true, "to save"); eq(b.delete.shown, false, "not a saved one"); Near(row.routeLines.lines[1].ax, r.stops[1][1] * 500, "lines")
local function PinAt(x) for _, pin in ipairs(row.poolPins) do if pin.shown and math.abs(pin.cluster.x - x) < 0.01 then return pin end end end
local pin = PinAt(0.5); eq(pin.alpha, 0.35, "the tournament's place is not on it: pale"); eq(PinAt(0.8).alpha, 1, "a stop")
mouse = { 0.51, 0.5 }; row.box.scripts.OnMouseUp(row.box, "LeftButton"); eq(#r.stops, 4, "only the right button")
row.box.scripts.OnMouseUp(row.box, "RightButton"); eq(#r.stops, 5, "put in"); eq(PinAt(0.5).alpha, 1, "on it now"); eq(mouse.tip, "Right click: take it out of the route", "the tooltip says the other thing")
row.box.scripts.OnMouseUp(row.box, "RightButton"); eq(#r.stops, 4, "taken out"); eq(PinAt(0.5).alpha, 0.35, "pale again")
mouse = { 0.55, 0.5 }; row.box.scripts.OnMouseUp(row.box, "RightButton"); eq(#r.stops, 4, "beside every icon: nothing")
b.turn.scripts.OnClick(); eq(b.turn.text, "There and back", "a line"); b.save.scripts.OnClick(b.save); ask.run("Mine"); eq(b.delete.shown, true, "saved: can be deleted"); eq(b.choose.text, "Mine", "its name")
route.Stop(); Draw(7); eq(mini.shown, false, "gone from the minimap"); eq(row.routeLines.shown, false, "and from the map"); eq(b.choose.text, "Choose a route", "again"); eq(b.turn.shown, false, "nothing to turn"); eq(PinAt(0.5).alpha, 1, "no route: none is pale")
mouse = { 0.5, 0.5 }; row.box.scripts.OnMouseUp(row.box, "RightButton"); eq(fm.char.route, nil, "no route: nothing")
Draw(9); eq(b.choose.shown, false, "no pools: no button"); Draw(false); eq(b.choose.shown, false, "the map of a fish: no button")

-- the ready-made ones: every corner on the map, every place in at most one of them, and hardly one in none
fm.routeAreas = nil; assert(loadfile(dir .. "/RouteAreas.lua"))("PylosFishing", fm); assert(loadfile(dir .. "/PoolPlaces.lua"))("PylosFishing", fm)
local german = io.open(dir .. "/Locales/deDE.lua"):read("*a")
C_Map = { GetAreaInfo = function(id) return "area" .. id end }; fm.db.poolSpots, fm.db.routes, here = {}, nil, nil
for map, areas in pairs(fm.routeAreas) do
    for _, area in ipairs(areas) do
        assert(#area % 2 == 1 and #area >= 7, map .. ": corners"); for i = 2, #area do assert(area[i] >= 0 and area[i] <= 100, map .. ": on the map") end
        assert(type(area[1]) == "table" or german:find('de["' .. area[1] .. '"]', 1, true), "no German name: " .. tostring(area[1]))
    end
    if fm.poolPlaces[map] then
        local sum, all, ways = 0, nil, 0
        for _, item in ipairs(route.Choices(map)) do local n = item.note and tonumber(item.note:match("%d+")); if item.name == "Whole zone" then all = n elseif n then sum, ways = sum + n, ways + 1 end end
        eq(ways, #areas, map .. ": every one can be chosen"); assert(sum <= all and sum >= all - 4, map .. ": " .. sum .. " of " .. all)
    end
end
print("route tests ok")
