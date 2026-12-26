-- Offline check: PoolMap.lua (icons for the named pool spots of the shown map and on the minimap).
local dir = arg[1]
dofile(dir .. "/tests/frame_stub.lua")()
local login, shown = {}, true
local canvas = CreateFrame("Frame"); canvas.GetWidth = function() return 1000 end; canvas.GetHeight = function() return 500 end
WorldMapFrame = CreateFrame("Frame")
WorldMapFrame.ScrollContainer = { Child = canvas }
WorldMapFrame.GetMapID = function() return 7 end
WorldMapFrame.IsShown = function() return shown end
local hooks = {}
hooksecurefunc = function(_, _, fn) hooks[#hooks + 1] = fn end
ITEM_QUALITY_COLORS = { [3] = { r = 0, g = 0.4, b = 1 } }
local ns = { poolPlaces = {}, poolTiers = {}, poolKinds = {}, ItemIcon = function() return 5 end, ItemName = function(id) return "trunk " .. id end, boxes = { Is = function(id) return id == 21150 end },
    OnLogin = function(fn) login[#login + 1] = fn end, On = function() end,
    IsPoolName = function(n) return n:find("School") ~= nil or n:find("Wreckage") ~= nil end,
    ItemIcon = function(id) return "icon" .. id end,
    GetItemInfo = function(id) return "n", "l", 3 end,
    db = { poolMap = true, poolMapSize = 24, poolMapOpacity = 100, poolMiniSize = 16, poolMiniOpacity = 100, poolLoot = { ["Sagefish School"] = { [21153] = 12, [21150] = 2 }, ["Floating Wreckage"] = { [21150] = 8, [3820] = 1 } },
        poolSpots = { [7] = { { name = "Sagefish School", x = 0.5, y = 0.2, n = 3, visits = 1 }, { name = "Floating Wreckage", x = 0.3, y = 0.3, n = 2 }, { name = "Oily Blackmouth School", x = 0.5002, y = 0.2, n = 4, visits = 2 },
            { name = "Fishing Bobber", x = 0.1, y = 0.1, n = 1 } } } } }
assert(loadfile(dir .. "/Locale.lua"))("PylosFishing", ns)
assert(loadfile(dir .. "/PoolMap.lua"))("PylosFishing", ns)
for _, fn in ipairs(login) do fn() end
assert(#hooks == 2, "map change and zoom hooked")
hooks[1]()
local clusters = {}
for _, fr in ipairs(ALL_FRAMES) do if fr.cluster and fr.shown then clusters[#clusters + 1] = fr.cluster end end
assert(#clusters == 2, "two places: schools sharing one are one icon, the bobber is no pool, got " .. #clusters)
table.sort(clusters, function(p, q) return #p.names > #q.names end)
local shared = clusters[1]
assert(#shared.names == 2 and shared.names[1] == "Oily Blackmouth School" and shared.pools["Sagefish School"].n == 3
    and shared.pools["Oily Blackmouth School"].visits == 2, "the shared place lists both pools with catches and visits")

-- the minimap: the places inside its circle, north up or turned with the player
local now, cvar, facing, radius, px, py = 100, "0", 0, 100, 0.5, 0.25
GetTime = function() return now end
C_Minimap = { GetViewRadius = function() return radius end }
ns.GetCVar = function() return cvar end
ns.Facing = function() return facing end
ns.Whereabouts = function() return 7 end
ns.MapYards = function() return 1000, 1000 end
ns.MapPosition = function() return px, py end
Minimap = CreateFrame("Frame"); Minimap.GetWidth = function() return 200 end; Minimap.GetHeight = function() return 200 end
local before = #ALL_FRAMES
ns.poolMap.Refresh()
local mini = ALL_FRAMES[before + 1]
local function Draw()
    now = now + 11 -- the spots are read again
    mini.scripts.OnUpdate(mini, 1)
    local seen = {}
    for i = before + 2, #ALL_FRAMES do if ALL_FRAMES[i].cluster and ALL_FRAMES[i].shown then seen[#seen + 1] = ALL_FRAMES[i] end end
    return seen
end
local at = {}
local plain = CreateFrame
CreateFrame = function(...) local f = plain(...); f.SetPoint = function(_, _, _, _, a, b) at[f] = { a, b } end; return f end
local function Near(pin, a, b, what) assert(math.abs(at[pin][1] - a) < 0.01 and math.abs(at[pin][2] - b) < 0.01, what .. ": " .. at[pin][1] .. ", " .. at[pin][2]) end
local seen = Draw()
assert(seen[1].picture == "pool", "its picture"); assert(#seen == 1 and #seen[1].cluster.names == 2, "only the place in range, 50 yards north; the other one is 206 yards away")
Near(seen[1], 0, 50, "north is up, half way to the edge")
local size, alpha
seen[1].SetSize = function(_, w) size = w end; seen[1].SetAlpha = function(_, a) alpha = a end
Draw(); assert(size == 16 and alpha == 1, "the standard size")
ns.db.poolMiniSize, ns.db.poolMiniOpacity = 24, 50; Draw(); assert(size == 24 and alpha == 0.5, "size and opacity of its own")
py = 0.2325; Draw(); assert(math.abs(alpha - 0.25) < 0.001, "32 yards: half faded, " .. alpha)
py = 0.22; assert(#Draw() == 0, "close by: gone"); ns.db.poolMiniFade = false; Draw(); assert(alpha == 0.5, "option off: whole"); ns.db.poolMiniFade = nil; py = 0.24; Draw(); assert(math.abs(alpha - 0.5) < 0.001, "40 yards: whole"); py = 0.25
cvar, facing = "1", math.pi / 2; Near(Draw()[1], 50, 0, "turned: looking west, north is right")
facing = math.pi; Near(Draw()[1], 0, -50, "looking south, north is down")
facing = nil; assert(#Draw() == 0, "turned without a facing: nothing in a wrong place")
cvar = "0"; radius = 55; assert(#Draw() == 0, "zoomed in: on the frame, not shown")
radius = 100; px = nil; assert(#Draw() == 0, "no position in an instance")
px, py = 0.4, 0.25; assert(#Draw() == 0, "outside of the circle")
px = 0.43; radius = 80; assert(#Draw() == 0, "in the corner of a square"); GetMinimapShape = function() return "SQUARE" end
assert(#Draw() == 1, "a square minimap has corners"); GetMinimapShape = nil
ns.db.poolMinimap = false; ns.poolMap.Refresh(); assert(mini.shown == false, "option off")
ns.db.poolMinimap = true; ns.poolMap.Refresh(); assert(mini.shown == true, "and on")

local picked; ns.water = { Item = function(id) return ("|T%s:16:16|t %s"):format(ns.ItemIcon(id), ns.ItemName(id)) end, Picked = function() return picked end, Keep = function() end } -- WaterMap.lua
-- the map of the waters: the same icons on the canvas of a row, not made again while nothing changed, gone on another map
local row = { canvas = plain("Frame"), box = plain("Frame") }
local options, refreshed, redrawn = {}, 0, 0
ns.settings = { POOL_ICONS = { { kind = "any", field = "poolMap" }, { kind = "any", field = "poolMapSize" }, { kind = "any", field = "poolMapOpacity" } }, builders = { any = function(option) options[option.field] = option; return function() refreshed = refreshed + 1 end end } }
ns.book = { Refresh = function() redrawn = redrawn + 1; ns.DrawPoolPins(row, 7, 900, 600) end }
ns.DrawPoolPins(row, 7, 900, 600)
assert(#row.poolPins == 2 and row.poolPins[1].shown and row.poolPins[1].cluster.names[1] == "Oily Blackmouth School", "one icon per place")
assert(math.abs(at[row.poolPins[1]][1] - 450) < 1e-6 and math.abs(at[row.poolPins[1]][2] + 120) < 1e-6, "at its place")
local first = row.poolPins[1].cluster
ns.DrawPoolPins(row, 7, 900, 600); assert(row.poolPins[1].cluster == first, "not again")
ns.db.poolSpots[7][1].n = 9; ns.DrawPoolPins(row, 7, 900, 600); assert(row.poolPins[1].cluster.pools["Sagefish School"].n == 9, "a new catch"); ns.db.poolSpots[7][1].n = 3
do -- the player said it was another pool: as many catches, another name
    ns.DrawPoolPins(row, 7, 900, 600); local spot = ns.db.poolSpots[7][1]; local name = spot.name
    spot.name, ns.poolRev = "Floating Wreckage", 1; ns.DrawPoolPins(row, 7, 900, 600); assert(row.poolPins[1].cluster.pools["Floating Wreckage"], "the new name")
    spot.name, ns.poolRev = name, 2; ns.DrawPoolPins(row, 7, 900, 600)
end
ns.DrawPoolPins(row, 7, 1800, 1200); assert(#row.poolPins == 2 and at[row.poolPins[1]][1] == 900, "zoomed: moved, not more")
local tip = {}
ns.Tooltip = function() return { SetOwner = function() end, SetText = function() end, AddLine = function(_, s) tip[#tip + 1] = s end, Show = function() end } end
local one = row.poolPins[1]; one.scripts.OnEnter(one); assert(not tip or #tip == 0, "the mouse only lights it up"); assert(row.poolOver == one and one.glow.shown); one.scripts.OnLeave(one); assert(not row.poolOver and not one.glow.shown)
local pressed = {}; row.box.GetScript = function(_, name) return function(box, button) assert(box == row.box); pressed[#pressed + 1] = name .. button end end
one.scripts.OnMouseDown(one, "LeftButton"); one.scripts.OnMouseUp(one, "LeftButton"); assert(table.concat(pressed, " ") == "OnMouseDownLeftButton OnMouseUpLeftButton", "a click goes to the map")
picked = one.cluster; ns.LightPools(row); assert(one.glow.shown and not row.poolPins[2].glow.shown, "lit while its tooltip is open"); picked = nil; ns.LightPools(row)
row.poolPins[1].Tip(); assert(#tip == 2 and tip[1]:find("Oily Blackmouth School"), "what was caught there")
ns.DrawPoolPins(row, 77, 900, 600); assert(not row.poolPins[1].shown and not row.poolPins[2].shown and not row.poolControls.shown, "another map: none, no sliders")
-- its sliders: the values of the settings, the icons follow at once
ns.DrawPoolPins(row, 7, 900, 600); assert(row.poolControls.shown and options.poolMapSize and options.poolMapOpacity, "sliders where pools are")
local wide, solid, pin = nil, nil, row.poolPins[1]
pin.SetSize = function(_, w) wide = w end; pin.SetAlpha = function(_, a) solid = a end
refreshed = 0; ns.db.poolMapSize, ns.db.poolMapOpacity = 40, 50; options.poolMapSize.changed(40)
assert(redrawn == 1 and wide == 40 and solid == 0.5 and refreshed == 2, "moved: the icons, the box and both sliders follow")
ns.db.poolMap = false; ns.poolMap.Refresh(); ns.book.Refresh(); local held = {}; ns.poolMap.Held(7, held)
assert(not row.poolPins[1].shown and not row.poolPins[2].shown and not row.poolControls.shown and next(held) == nil, "switched off in the settings: no icons, no sliders")
shown = true; hooks[1](); for _, fr in ipairs(ALL_FRAMES) do assert(not (fr.cluster and fr.shown and fr.ground ~= mini), "nor on the world map") end
ns.db.poolMap = true; ns.poolMap.Refresh(); ns.book.Refresh(); assert(row.poolPins[1].shown, "on again")
ns.db.poolMapSize, ns.db.poolMapOpacity = 24, 100

-- known places: grey until fished there; a catch next to one is shown on it; the option takes only the grey ones away
ns.db.poolKnown, ns.poolPlaces[7] = true, { 50800, 20000, 80000, 80000 } -- 8 yards beside the shared place, and far from all
local function Grey() local grey, gold = {}, {}
    for _, p in ipairs(row.poolPins) do if p.shown then local to = p.cluster.names[1] and gold or grey; to[#to + 1] = p end end
    return grey, gold
end
for _, p in ipairs(row.poolPins) do p.icon.SetDesaturated = function(_, on) p.isGrey = on end; p.SetFrameLevel = function(_, n) p.height = n end end
ns.DrawPoolPins(row, 7, 1000, 1000)
local grey, gold = Grey()
assert(#grey == 1 and #gold == 2, "one not fished, two fished: " .. #grey .. ", " .. #gold)
assert(at[gold[1]][1] == 508 and #gold[1].cluster.names == 2 and gold[1].isGrey == false, "both schools on the known place, in colour")
assert(grey[1].cluster.x == 0.8, "the far one is not fished"); assert(gold[1].height == 11 and grey[1].height == 10, "over the grey ones")
row.canvas.GetFrameLevel = function() return 50 end; ns.DrawPoolPins(row, 7, 2000, 2000); assert(gold[1].height == 56 and grey[1].height == 55, "the window was raised: still on its map")
tip = {}; grey[1].Tip(); assert(#tip == 1 and tip[1] == "Not fished yet", "says so")
ns.db.poolSpots[7][5] = { name = "Sagefish School", x = 0.803, y = 0.8, n = 1, visits = 1 }
ns.DrawPoolPins(row, 7, 1000, 1000); grey, gold = Grey(); assert(#grey == 0 and #gold == 3, "fished there: not grey any more")
ns.db.poolSpots[7][5] = nil; px, py, radius = 0.8, 0.85, 100
ns.DrawPoolPins(row, 77, 1000, 1000); shown = false -- journal and world map are out of the way
ns.poolMap.Refresh(); seen = Draw(); assert(#seen == 1 and not seen[1].cluster.names[1], "on the minimap too")
ns.db.poolKnown = false; ns.poolMap.Refresh(); mini.scripts.OnUpdate(mini, 1); assert(not seen[1].shown, "the option, at once")
ns.DrawPoolPins(row, 7, 1000, 1000); grey, gold = Grey(); assert(#grey == 0 and #gold == 2 and at[gold[1]][1] == 508, "the fished ones stay where they are")
ns.db.poolKnown = true; ns.DrawPoolPins(row, 7, 1000, 1000); assert(#Grey() == 1, "on again: drawn again")
ns.db.poolSpots[7], ns.db.poolKnown = nil, true; ns.DrawPoolPins(row, 7, 1000, 1000); grey, gold = Grey(); assert(#grey == 2 and #gold == 0, "a zone never fished")
-- the trunk of a place: its colour on the rim, its name in the tooltip
local function Tiers() local out = {}; for _, p in ipairs(row.poolPins) do if p.shown then out[#out + 1] = p.cluster.tier or "-" end end; return table.concat(out, " ") end
local function Again() row.poolShows = nil; ns.DrawPoolPins(row, 7, 1000, 1000) end
local color, rim
for _, p in ipairs(row.poolPins) do p.rim.SetVertexColor = function(_, r, g, b) color[p] = { r, g, b } end; p.rim.SetShown = function(_, on) rim[p] = on end end
color, rim = {}, {}; ns.poolPlaces[7], ns.poolTiers[7] = { 10000, 10000, 50000, 50000, 90000, 90000 }, "104"
ns.db.poolSpots[7] = { { name = "Sagefish School", x = 0.42, y = 0.45, n = 1, visits = 1 }, { name = "Sagefish School", x = 0.7, y = 0.75, n = 1, visits = 1 } }
Again(); assert(Tiers() == "1 0 4 1 4", "of the place, a new place as the next one that has a trunk: " .. Tiers())
local first, none, third = row.poolPins[1], row.poolPins[2], row.poolPins[3]
assert(rim[first] and rim[third] and not rim[none] and color[first][3] == 1 and color[third][2] == 0.35, "a colour of its own, none: the rim of the picture")
tip = {}; third.Tip(); assert(tip[1]:find("t trunk 21228", 1, true) and tip[2] == "Not fished yet", "named: " .. tostring(tip[1])); tip = {}; none.Tip(); assert(tip[1] == "Not fished yet", "no trunk: no line")
ns.poolTiers[7] = "204"; Again(); tip = {}; first.Tip(); assert(rim[first] and color[first][1] == 0.12 and color[first][3] == 0 and tip[1]:find("t trunk 21113", 1, true), "the Watertight Trunk is green")
-- looking for a fish or a trunk: only the places with it, all as solid as the slider says
do
    local solidOf = {}
    ns.poolKinds[7] = "ad h c" -- Oily Blackmouth and Sagefish, wreckage, eels; Sagefish was fished at the fourth place and beside it at the fifth
    ns.db.poolMapOpacity = 80
    local function For(item)
        row.poolShows = nil; ns.DrawPoolPins(row, 7, 1000, 1000, item); local out = {}
        for _, p in ipairs(row.poolPins) do if p.shown then out[#out + 1] = math.floor(p.cluster.x * 100 + 0.5); assert(solidOf[p] == 0.8, "solid") end end
        return table.concat(out, " ")
    end
    for _, p in ipairs(row.poolPins) do p.SetAlpha = function(_, a) solidOf[p] = a end end
    assert(For(nil) == "10 50 90 42 70", For(nil)); assert(For(6358) == "10", For(6358)); assert(For(13422) == "90", For(13422)); assert(For(21071) == "10 42 70", For(21071)); assert(For(4603) == "" and row.poolControls.shown, "none")
    assert(For(21113) == "10 42" and For(21228) == "90 70", "trunks: " .. For(21113) .. " " .. For(21228)); For(nil); ns.db.poolMapOpacity = 100
    local on, ids = {}, {}; ns.poolMap.Held(7, on); for id in pairs(on) do ids[#ids + 1] = id end; table.sort(ids)
    assert(table.concat(ids, " ") == "6358 13422 21071 21113 21228", "all the map can show: " .. table.concat(ids, " ")); ns.poolKinds[7] = nil
end
ns.poolPlaces[7], ns.poolTiers[7] = nil, nil; Again(); assert(Tiers() == "- -", "a zone the addon does not know: " .. Tiers())
ns.db.poolSpots[7][1].trunks = { [21150] = 2, [21228] = 1 }; Again(); assert(Tiers() == "3 -", "what came out of this very one: " .. Tiers())
ns.poolPlaces[7], ns.poolTiers[7] = { 42000, 45000, 70000, 75000 }, "44"; Again(); assert(Tiers() == "3 4", "surer than the list: " .. Tiers()); ns.poolPlaces[7], ns.poolTiers[7] = nil, nil
-- the pools that can appear at a place: what was fished there stands with its catches, the rest below
ns.poolPlaces[7], ns.poolKinds[7] = { 42000, 45000, 70000, 75000, 90000, 90000 }, "dh gh -"; Again()
local function Lines(i) tip = {}; row.poolPins[i].Tip(); return table.concat(tip, " / ") end
assert(Lines(1):find("Sagefish School: 1 catches, fished 1 times / Can also appear here: / Floating Wreckage", 1, true), Lines(1))
ns.db.poolSpots[7] = nil; Again(); assert(Lines(1) == "Not fished yet / Can appear here: / Sagefish School / Floating Wreckage", Lines(1))
assert(Lines(2):find("School of Tastyfish (tournament) / Floating Wreckage", 1, true), Lines(2)); assert(Lines(3) == "Not fished yet", Lines(3))
local fish, own = ns.poolMap.Fish(7); assert(fish[21071] == 1 and fish[19807] == 1 and not fish[6358] and not own, "places per fish")
ns.poolPlaces[7], ns.poolKinds[7] = nil, nil
ns.db.poolSpots[7] = { { name = "Sagefish School", x = 0.42, y = 0.45, n = 1, visits = 1 }, { name = "Sagefish School", x = 0.7, y = 0.75, n = 1, visits = 1 } }
fish, own = ns.poolMap.Fish(7); assert(fish[21071] == 2 and own, "a zone without data: the own places")
-- the German client has several names for one kind, and the greater sagefish hold the word of the others
ns.db.poolSpots[7] = { { name = "Ein wimmelnder Schwarm öliger Schwarzmaulfische", x = 0.42, y = 0.45, n = 1 }, { name = "Weisenfischschwarm", x = 0.1, y = 0.1, n = 1 }, { name = "Schwarm großer Weisenfische", x = 0.9, y = 0.9, n = 1 } }
local isPool = ns.IsPoolName; ns.IsPoolName = function() return true end; fish = ns.poolMap.Fish(7); assert(fish[6358] == 1 and fish[21071] == 1 and fish[21153] == 1, "German names")
ns.db.poolSpots[7] = { { name = "Treibende Wrackteile", x = 0.42, y = 0.45, n = 1 } }; ns.poolPlaces[7], ns.poolKinds[7] = { 42000, 45000 }, "ah"; Again()
assert(Lines(1):find("Can also appear here: / Oily Blackmouth School$"), "wreckage stands above: " .. Lines(1)); ns.poolPlaces[7], ns.poolKinds[7], ns.IsPoolName = nil, nil, isPool
ns.db.poolSpots[7] = { { name = "Sagefish School", x = 0.42, y = 0.45, n = 1, visits = 1 }, { name = "Sagefish School", x = 0.7, y = 0.75, n = 1, visits = 1 } }
-- close places are one icon with their number, closer in each stands for itself again
do
    local before = ns.db.poolSpots[7]
    ns.poolPlaces[7], ns.poolKinds[7], ns.poolTiers[7] = { 40000, 40000, 41000, 40000, 42000, 40000, 80000, 80000 }, "d dh h -", "1131"
    ns.db.poolSpots[7] = { { name = "Sagefish School", x = 0.4, y = 0.4, n = 2, visits = 1 } }
    local function Shown(size) row.size, row.poolShows = size, nil; ns.DrawPoolPins(row, 7, 1000 / size, 1000 / size)
        local n, bundle = 0, nil; for _, pin in ipairs(row.poolPins) do if pin.shown then n = n + 1; if pin.cluster.count then bundle = pin end end end return n, bundle end
    local n, bundle = Shown(1); assert(n == 2 and bundle and bundle.cluster.count == 3 and bundle.cluster.new == 2, "three as one: " .. n)
    assert(at[bundle][1] == 410, "on the place in their middle: " .. at[bundle][1]); assert(bundle.cluster.tier == 0 and #bundle.cluster.tiers == 2, "two trunks: no colour of one")
    tip = {}; bundle.Tip(); local text = table.concat(tip, " / ")
    assert(text:find("2 not fished yet / Sagefish School: 2 catches, fished 1 times / Can also appear here: / Floating Wreckage", 1, true), text)
    n, bundle = Shown(0.25); assert(n == 4 and not bundle, "closer in: each for itself, " .. n)
    n, bundle = Shown(1); assert(n == 2 and bundle, "and back")
    -- a coast full of places: no icon lies on another, none is lost
    local many = {}; for i = 0, 39 do many[#many + 1] = 30000 + i * 1100; many[#many + 1] = 50000 + (i * i * 37) % 900 end
    ns.poolPlaces[7], ns.poolKinds[7], ns.poolTiers[7], ns.db.poolSpots[7] = many, nil, nil, nil
    for _, size in ipairs({ 1, 0.5, 0.2 }) do
        Shown(size); local on, sum = {}, 0
        for _, pin in ipairs(row.poolPins) do if pin.shown then on[#on + 1] = pin; sum = sum + (pin.cluster.count or 1) end end
        assert(sum == 40, "all places: " .. sum)
        for i, p in ipairs(on) do for j = 1, i - 1 do local a, b = p.cluster, on[j].cluster
            local big = 1.2 * ns.db.poolMapSize; local far = ((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) ^ 0.5 * 1000 / size
            assert(far >= ((a.count and big or ns.db.poolMapSize) + (b.count and big or ns.db.poolMapSize)) / 2, "apart: " .. far) end end
    end
    row.size, ns.poolPlaces[7], ns.poolKinds[7], ns.poolTiers[7], ns.db.poolSpots[7] = nil, nil, nil, nil, before
end
-- a zone without data (the Riverglades): only what came out of the very spot; the old catch log is counted in, once
local function Line(n, pool, x, item)
    local f = {}
    for i = 1, n do f[i] = "" end
    f[8], f[12], f[13], f[17], f[n - 1] = 2548, x, 500, item, pool
    return table.concat(f, "|")
end
ns.db.poolSpots[2548] = {}
for i, x in ipairs({ 0.2, 0.4, 0.6, 0.8 }) do ns.db.poolSpots[2548][i] = { name = "Sagefish School", x = x, y = 0.5, n = 1, visits = 1 } end
ns.db.catchLog = { Line(56, "Sagefish School", 203, 21150), Line(56, "Sagefish School", 397, 21228), Line(56, "Sagefish School", 203, 6358),
    Line(56, "Floating Wreckage", 600, 21228), Line(56, "Sagefish School", 620, 21228), Line(55, "Sagefish School", 800, 21228) }
ns.db.trunksFromLog = nil; login[1](); login[1]()
local got = {}; for i, c in ipairs(ns.poolMap.Clusters(2548)) do got[i] = c.tier or "-" end
assert(table.concat(got, " ") == "3 4 - -", "another pool, too far, old line: not counted: " .. table.concat(got, " "))
assert(ns.db.poolSpots[2548][1].trunks[21150] == 1, "once")
-- the places of a session: one icon each with its casts, the picture says from what; close ones together
ns.db.poolMap, ns.db.poolMapSize, ns.db.poolMapOpacity, ns.db.poolSpots[7] = false, 10, 100, { { name = "Sagefish School", x = 0.5, y = 0.2, n = 3 } }
local fished = { { x = 0.1, y = 0.1, casts = 3, open = { [5] = 2 } }, { x = 0.5, y = 0.5, casts = 4, pools = { ["Eel Swarm"] = { [5] = 1, [6] = 3 } } }, { x = 0.9, y = 0.9, casts = 1 } }
local function Icons(width) ns.DrawPoolPins(row, 7, width, width, nil, fished)
    local out = {}
    for _, p in ipairs(row.poolPins) do if p.shown then out[#out + 1] = p.picture .. " " .. p.number.text end end
    table.sort(out); return table.concat(out, ", ")
end
assert(Icons(1000) == "openwater 1, openwater 3, pool 4", "hook and fish, also with the pools switched off: " .. Icons(1000))
fished[3].x, fished[3].y, fished[3].pools = 0.505, 0.5, { ["Eel Swarm"] = { [6] = 1 } }; fished[3].open = { [7] = 1 }
assert(Icons(1000) == "openwater 3, poolopen 5", "both at one place: half and half, the casts of all: " .. Icons(1000)); assert(Icons(9000) == "openwater 3, pool 4, poolopen 1", "zoomed in they part: " .. Icons(9000))
do -- the number stands beside its icon, at the right edge of the map left of it
    local keep, side = fished, {}
    fished = { { x = 0.5, y = 0.5, casts = 3, open = {} }, { x = 0.99, y = 0.9, casts = 4, open = {} } }; Icons(1000)
    for _, p in ipairs(row.poolPins) do if p.shown then p.number.SetPoint = function(_, at) side[p.cluster.x] = at end end end
    fished[1].casts = 5; Icons(1000); assert(side[0.5] == "LEFT" and side[0.99] == "RIGHT", "beside it"); fished = keep
end
Icons(1000); tip = {}
ns.Tooltip = function() return { SetOwner = function() end, SetText = function(_, s) tip[#tip + 1] = s end, AddLine = function(_, s) tip[#tip + 1] = s end, AddDoubleLine = function(_, s, n) tip[#tip + 1] = s:gsub("|T.-|t ", "") .. " x" .. n end, Show = function() end } end
for _, p in ipairs(row.poolPins) do if p.picture == "poolopen" and p.shown then p.Tip() end end
assert(table.concat(tip, "; ") == "5 casts; 2 places; Open water; trunk 7 x1; Eel Swarm; trunk 6 x4; trunk 5 x1", table.concat(tip, "; "))
fished[1].open[5] = 9; local old = row.poolPins[1].cluster; Icons(1000); assert(row.poolPins[1].cluster ~= old, "a new catch: drawn again")
-- where it was attacked: a sword beside the icon, not on it; alone right at its place; gone with the session's map
do
    local pins = { { x = 0.1, y = 0.1, casts = 3, open = { [5] = 2 } } }
    ns.DrawPoolPins(row, 7, 1000, 1000, nil, pins, { { x = 0.1, y = 0.1, n = 1 }, { x = 0.6, y = 0.6, n = 2 }, { x = 0.605, y = 0.6, n = 1 } })
    local swords = {}
    for _, p in ipairs(row.poolPins) do if p.shown and p.picture == "fight" then swords[#swords + 1] = p end end
    assert(#swords == 2, #swords)
    if swords[1].cluster.x > swords[2].cluster.x then swords[1], swords[2] = swords[2], swords[1] end
    local dx, dy = (swords[1].cluster.x - 0.1) * 1000, (swords[1].cluster.y - 0.1) * 1000
    assert(math.abs(math.sqrt(dx * dx + dy * dy) - 14) < 0.01 and dx > 0 and dy < 0, "touches it at the top right")
    assert(swords[1].number.text == "" and swords[2].number.text == 3, "how often")
    assert(swords[2].cluster.y == 0.6, "nothing in the way: at its place")
    tip = {}; swords[1].Tip(); swords[2].Tip(); assert(table.concat(tip, "; ") == "Attacked here; Attacked here 3 times", table.concat(tip, "; "))
end
ns.db.poolMap = true; ns.DrawPoolPins(row, 7, 1000, 1000); assert(row.poolPins[1].picture == "pool" and row.poolPins[1].number.text == "", "the pools of the zone again")
-- the data itself: pairs inside the map
ns.poolPlaces = nil; assert(loadfile(dir .. "/PoolPlaces.lua"))("PylosFishing", ns)
local places = 0
for map, list in pairs(ns.poolPlaces) do
    assert(#ns.poolTiers[map] == #list / 2 and not ns.poolTiers[map]:find("[^0-4]"), "a trunk for every place: " .. map)
    local _, kinds = ns.poolKinds[map]:gsub("%S+", ""); assert(kinds == #list / 2 and not ns.poolKinds[map]:find("[^a-k %-]"), "kinds for every place: " .. map)
    assert(#list > 0 and #list % 2 == 0, "pairs: " .. map); places = places + #list / 2
    for _, v in ipairs(list) do assert(v > 0 and v < 100000, "inside the map: " .. map) end
end
assert(places > 500, "places: " .. places)
print("poolmap tests ok")
