-- Offline check: WaterMap.lua and Waters.lua (shapes read, a catch belongs to one water, old catches taken over once, the map)
local dir = arg[1]
local Frame = dofile(dir .. "/tests/frame_stub.lua")()
local shown = {}
local tip = { SetOwner = function() shown = {} end, SetText = function(_, s) shown.title = s end, AddLine = function(_, s) shown[#shown + 1] = s end,
    AddDoubleLine = function(_, a, b) shown[#shown + 1] = a .. " " .. b end, Show = function() end }
local ns = { CloseButton = function() return Frame() end, list = { Dropdown = function() local b = Frame(); b.Write = function(text, menu) b.text, b.menu = text, menu end; return b end }, L = function(s) return s end, LF = function(s, ...) return s:format(...) end, OnLogin = function() end,
    data = { IS_FISH = { [5] = true, [9] = true }, TROPHY = {} }, boxes = { Is = function(id) return id == 7 end },
    ItemIcon = function() return "icon" end, ItemName = function(id) return "item" .. id end,
    Tooltip = function() return tip end, db = { catchSpots = {}, waterCatches = {} } }
for _, name in ipairs({ "CatchMap", "Waters", "ZoneFish", "WaterMap" }) do assert(loadfile(dir .. "/" .. name .. ".lua"))("PylosFishing", ns) end
local water, spots, db = ns.water, ns.spots, ns.db
local poolsOf, poolsFor
ns.SkillTile = function(_, sub) return { sub == "area2" and "330 / 425" or "-", "skill: catch / safe", "" } end -- Journal.lua
ns.LightPools = function() end
ns.DrawPoolPins = function(_, mapID, _, _, item) poolsOf, poolsFor = mapID, item end -- PoolMap.lua
C_Map = { GetAreaInfo = function(id) return "area" .. id end }

-- the shapes the addon ships: whole, inside the map, no two pieces on one cell
local count, open = 0, 0 -- open: parts of the sea too far out to be drawn
for mapID, raw in pairs(ns.waters) do
    count = count + 1
    local zone, taken = water.Of(mapID), {}
    assert(#zone == (#raw) / 3 and #zone > 0, "all waters read")
    -- the picture: a white one of BLP2 with DXT5, as high as the data says, room for every tile, each tile used once
    local file = assert(io.open(dir .. "/Media/waters" .. mapID .. ".blp", "rb")); local blp = file:read("*a"); file:close()
    local function U32(at) local a, b, c, d = blp:byte(at + 1, at + 4); return a + b * 256 + c * 65536 + d * 16777216 end
    assert(blp:sub(1, 4) == "BLP2" and blp:byte(9) == 2 and blp:byte(10) == 8 and blp:byte(11) == 7 and U32(12) == 1024 and U32(16) == raw.height
        and #blp == 1172 + 1024 * raw.height, "the picture")
    local tile = 0
    for _, one in ipairs(zone) do
        for n = 1, 3 do
            assert(one.layers[n][2] == tile and #one.layers[n] % 2 == 0, "one tile after the other")
            tile = tile + (#one.layers[n] - 2) / 2
        end
        if #one.layers[1] == 2 then
            open = open + 1
            assert(one.sea and open <= 3, "drawn: " .. mapID .. " " .. one.name)
        end
    end
    assert(tile <= raw.height and (tile > raw.height / 2 or raw.height == 32), "it holds them, and not half of it is empty")
    for _, one in ipairs(zone) do
        local p = one.pieces
        assert(#p > 0 and #p % 4 == 0, "whole pieces")
        for i = 1, #p, 4 do
            assert(p[i] >= 0 and p[i + 1] >= 0 and p[i + 2] > 0 and p[i + 3] > 0 and p[i] + p[i + 2] <= zone.cols and p[i + 1] + p[i + 3] <= zone.rows, "inside the map")
            for y = p[i + 1], p[i + 1] + p[i + 3] - 1 do
                for x = p[i], p[i] + p[i + 2] - 1 do
                    local cell = y * zone.cols + x
                    assert(not taken[cell], "one water per place"); taken[cell] = true
                end
            end
        end
    end
end
for _, id in ipairs({ 1446, 1434, 1423 }) do for _, one in ipairs(water.Of(id)) do assert(one.name ~= "area978" and one.name ~= "area19" and one.name ~= "area2279", "nobody gets there") end end
assert(count == 48 and ns.waters[1413] and ns.waters[1454] and ns.waters[1455] and ns.waters[1434] and ns.waters[1446] and water.Of(1) == nil and water.Of(nil) == nil, "every zone with water of its own")
-- known places: the oasis of the Barrens from two shores, the coast of Ratchet, Steamwheedle Port
local barrens = water.Of(1413)
assert(water.Near(barrens, 0.5598, 0.4245, 60).name == "area388" and water.Near(barrens, 0.553, 0.424, 60).name == "area388", "The Stagnant Oasis, whichever side")
assert(water.Near(barrens, 0.6341, 0.3672, 60).name == "area17 (sea)", "Ratchet: the coast of the Barrens is one")
assert(water.Near(water.Of(1446), 0.6756, 0.2076, 60).name == "area440 (sea)", "Steamwheedle Port: the coast of Tanaris is one")
assert(water.Near(water.Of(1434), 0.274, 0.745, 60).name == "area33 (sea)" and water.Near(water.Of(1434), 0.39, 0.78, 60).name == "area297" and water.Near(water.Of(1434), 0.415, 0.18, 60).name == "area37", "Booty Bay: one coast in Stranglethorn too, but for Jaguero Isle and others with other fish or another skill")
-- the lists (pylos-dev/tools/water/lists.mjs): a water has the list of its sub-zone, one without that of the zone but for the fish of the other kind (sea, inland); Oily Blackmouth, left out in the lists of the sub-zones, by the kind of the water
do
    local function Has(map, area, id) -- in the waters of a map with this area (negative: its sea)
        local n = 0
        for i, one in ipairs(water.Of(map)) do
            if ns.waters[map][3 * i - 2] == area then
                n = n + 1; local on = false; for _, f in ipairs(one.fish or {}) do on = on or f == id end
                if not on then return false end
            end
        end
        assert(n > 0, "no water of " .. area); return true
    end
    assert(Has(1434, 37, 6308) and Has(1434, 37, 8365) and not Has(1434, 37, 6358) and not Has(1434, 37, 6359), "Lake Nazferiti: two fish")
    assert(water.Near(water.Of(1434), 0.36, 0.09, 60) == water.Near(water.Of(1434), 0.415, 0.18, 60), "the river through Lake Nazferiti is one water with it: they meet and have the same fish")
    assert(Has(1434, -33, 6358) and Has(1434, -33, 6359) and not Has(1434, -33, 6308) and not Has(1434, -297, 6358), "its coast: Oily Blackmouth, no river fish; none at Jaguero Isle")
    assert(Has(1446, -440, 13422) and not Has(1446, -440, 6358), "Tanaris: one coast, of high skill, no Oily Blackmouth")
    assert(Has(1447, 878, 6358) and Has(1448, 361, 6358) and Has(1450, 656, 6358) and not Has(1439, 148, 6358) and Has(1439, -148, 6358), "Oily Blackmouth in the inland water of high skill")
    local seas = {}; for _, one in ipairs(water.Of(1447)) do if one.sea then seas[#seas + 1] = one.name end end table.sort(seas)
    assert(table.concat(seas, " ") == "area1222 area1227 area16 (sea) area2321", "Azshara: the coast, the open sea and the two bays that ask for more skill: " .. table.concat(seas, " "))
    assert(Has(1447, -1227, 13888) and Has(1447, -1222, 13888) and not Has(1447, -16, 13888) and Has(1447, -16, 13754) and not Has(1447, -2321, 13754), "Darkclaw Lobster only in the bays")
    for _, id in ipairs({ 2482, 2521, 2548, 2652 }) do for _, one in ipairs(water.Of(id)) do assert(not one.fish, "nothing known of the new zones") end end
end
assert(water.Near(water.Of(1454), 0.359, 0.842, 10) and water.Near(water.Of(1455), 0.47, 0.188, 10) and water.Near(water.Of(1453), 0.47, 0.6, 10) and water.Near(water.Of(1453), 0.7, 0.64, 10), "water in buildings: Orgrimmar, Ironforge, the canals of Stormwind")
assert(water.Near(barrens, 0.5, 0.7, 60) == nil, "no water there")

-- a small zone of 100 x 60 cells, one yard each: a pond, a sea without a sub-zone, a pond without catches
local ABC = {}
for b = 35, 126 do if b ~= 92 then ABC[#ABC + 1] = string.char(b) end end
local function Num(v) if v < 78 then return ABC[v + 1] end v = v - 78; return ABC[79 + math.floor(v / 91)] .. ABC[v % 91 + 1] end
local function Shape(...) local s, last, p = "", 0, { ... } for i = 1, #p, 4 do s = s .. Num(p[i + 1] - last) .. Num(p[i]) .. Num(p[i + 2]) .. Num(p[i + 3]); last = p[i + 1] end return s end
-- the tiles: scale 1 (as 2), so a side is 30 of the 1002 pixels; fill, rim and glow
local function Tiles(...) -- { column, row, ... } per layer
    local s = ""
    for _, layer in ipairs({ ... }) do s = s .. Num(2) .. Num(#layer / 2); for _, v in ipairs(layer) do s = s .. Num(v) end end
    return s
end
local function One(c, l) return Tiles({ c, l }, { c, l }, { c, l }) end
ns.waters[9] = { zone = 1, cols = 100, rows = 60, wide = 100, tall = 60, height = 128, 2, Shape(10, 10, 5, 5), One(1, 2), -1, Shape(80, 0, 20, 60), Tiles({ 27, 4, 27, 5 }, { 27, 4 }, { 27, 4 }),
    3, Shape(40, 10, 5, 2, 42, 12, 3, 3), One(6, 2), 1, Shape(90, 0, 1, 1), One(14, 0) }
-- the pond knows two fish, one without a card; the sea has no list of its own: that of the zone; the pond without catches is one nobody gets to
ns.areaFish = { [1] = { 9, 11, 12 }, [2] = { 5, 9, 11 }, [3] = {} }
local zone = water.Of(9)
assert(zone[2].fish == ns.areaFish[1] and zone[1].fish == ns.areaFish[2], "the list of the sub-zone, else of the zone")
assert(zone[1].name == "area2" and zone[2].name == "area1 (sea)" and zone[4].name == "area1 (inland)", "names")
assert(zone[1].key == 1010 and zone[3].pieces[5] == 42 and zone[3].pieces[6] == 12, "key and pieces")

-- old catches belong to the water next to their place, once; what is too far from water to none
db.catchSpots[9] = { [1] = { sub = "", items = { [5] = 4, [7] = 1 }, pool = { [5] = 1 }, open = { [5] = 2 }, at = { 2, 2 * 1800, 2 * 2000 } } }
local function Cast(x, y, facing, id, qty) return { map = 9, sub = "", x = x, y = y, facing = facing, items = { { id = id, qty = qty }, { id = 6, qty = 1 } } } end
local cast = Cast(0.17, 0.2, nil, 5, 2)
spots.Water(cast, false); spots.Count(cast)
local c = db.waterCatches[9][1010]
assert(c.items[5] == 6 and c.items[7] == 1 and c.items[6] == nil and c.pool[5] == 1 and c.open[5] == 4, "taken over once, the new cast on top, junk not")
-- between two ponds: where you look decides (0 north, a quarter turn west)
spots.Count(Cast(0.27, 0.2, math.pi / 2, 9, 1)); spots.Count(Cast(0.27, 0.2, 3 * math.pi / 2, 9, 1))
assert(c.items[9] == 1 and db.waterCatches[9][1040].items[9] == 1, "west and east")
spots.Count({ map = 9, sub = "", items = { { id = 5, qty = 1 } } }); spots.Count(Cast(0, 0, nil, 5, 1)); spots.Count({ map = 77, x = 0.5, y = 0.5, sub = "", items = { { id = 5, qty = 1 } } })
assert(c.items[5] == 6 and db.waterCatches[77] == nil, "no place or no shapes: nothing")

local fished = water.Fished(9)
assert(#fished == 2 and fished[1].one == zone[1] and fished[1].n == 8 and fished[2].n == 1, "the most first")
db.waterCatches[9][1112] = { items = { [5] = 1 }, pool = {}, open = {} } -- a key of older shapes
assert(water.Fished(9)[1].n == 9, "found by its place"); db.waterCatches[9][1112] = nil

-- the map: all waters are blue, fished or not, the one under the mouse golden, on the map and in the list
local row = Frame()
spots.MakeMap(row)
local laid = 0
row.canvas.CreateTexture = function()
    laid = laid + 1
    local t = Frame()
    t.SetVertexColor = function(self, r) self.red = r end
    t.SetTexture = function(self, f) self.file = f end
    t.SetTexCoord = function(self, l, r, o, u) self.l, self.o, self.u = l, o, u end
    t.SetPoint = function(self, _, x, y) self.x, self.y = x, y end
    t.SetSize = function(self, w, h) self.w, self.h = w, h end
    return t
end
local map = { id = 9, waters = water.Fished(9) }
spots.DrawMap(row, map, 300)
assert(row.size == 1 and not row.zoom.shown, "the whole zone first")
local pond = row.waterTiles[1]
local side = 30 * 300 / 1002
assert(laid == 9 and pond.shown and pond.red == 0.27 and math.abs(pond.x - side) < 1e-6 and math.abs(pond.y + 2 * side) < 1e-6 and math.abs(pond.w - side) < 1e-6, "every water, fill and rim")
assert(pond.file == "Interface/AddOns/PylosFishing/Media/waters9.blp" and pond.l == 1 / 1024 and pond.o == 1 / 128 and pond.u == 31 / 128 and row.waterTiles[2].l == 33 / 1024, "their tiles in the picture")
assert(row.waterTiles[6].l == (7 * 32 + 1) / 1024 and row.waterTiles[6].red == 0.27, "the tiles of the waters before it are counted")
spots.DrawMap(row, map, 300); assert(laid == 9, "not again")
local sea = row.waterTiles[3]
assert(sea.shown and sea.red == 0.27 and row.waterTiles[8].red == 0.27, "nothing caught there yet: blue too")
local mx, my = 36, -40
GetCursorPosition = function() return mx, my end
row.box.GetEffectiveScale = function() return 1 end
row.box.GetLeft = function() return 0 end
row.box.GetTop = function() return 0 end
row.box.scripts.OnEnter(); assert(row.watch.shown, "watches")
local own = Frame(); for k, v in pairs(tip) do own[k] = v end; own.GetEffectiveScale = function() return 1 end; own.Show = function() own.open = true end; own.Hide = function() own.open = false end
ns.Root = function() return row end
local stubFrame = CreateFrame; CreateFrame = function(kind, ...) if kind == "GameTooltip" then return own end return stubFrame(kind, ...) end
local function Click(to) row.box.scripts.OnMouseDown(row.box, "LeftButton"); mx = to or mx; row.box.scripts.OnMouseUp(row.box, "LeftButton") end
row.watch.scripts.OnUpdate(); assert(pond.red == 1 and not shown.title, "the mouse only marks it")
Click()
assert(own.open and pond.red == 1 and shown.title == "area2" and shown[1] == "skill: catch / safe 330 / 425" and shown[2] == "Can be caught here:" and shown[3] == "|Ticon:16:16|t item5"
    and shown[4] == "|Ticon:16:16|t item9" and shown[5] == "|Ticon:16:16|t item11" and not shown[6], "what is known of it, not what you caught: the pond under the mouse: " .. table.concat(shown, ", "))
mx = 250; row.watch.scripts.OnUpdate(); assert(own.open and pond.red == 1 and sea.red == 1 and shown.title == "area2", "stays while the mouse is elsewhere, and its water golden")
Click()
assert(own.open and pond.red == 0.27 and shown.title == "area1 (sea)" and table.concat(shown, ",") == "Can be caught here:,|Ticon:16:16|t item9,|Ticon:16:16|t item11,|Ticon:16:16|t item12" and laid == 11 and sea.red == 1, "a water without catches")
Click(); assert(not own.open, "the same water again: closed"); Click(mx + 9); assert(not own.open, "dragged: no click"); mx = 250; Click(); assert(own.open); mx = 200; Click(); assert(not own.open, "beside the waters: closed")
mx = 250; Click(); row.scripts.OnHide(); assert(not own.open, "the map is gone"); spots.DrawMap(row, map, 300)
-- the pools: the same tooltip, one at a time; it stays while they stand together, zoomed out of each other it closes
do
    local pools, asked = { x = 0.1, y = 0.1, count = 3 }, nil
    local pin = { cluster = pools }; pin.Tip = function(t) asked = t; t:Show() end
    mx = 36; Click(); assert(own.open and pond.red == 1)
    row.poolOver = pin; Click(); assert(own.open and asked == own and water.Picked() == pools and pond.red ~= 1, "the icon over the water comes first")
    local again = { x = 0.1, y = 0.1, count = 3 }; water.Keep(row, { again }); assert(own.open and water.Picked() == again, "drawn anew")
    spots.DrawMap(row, map, 300); assert(own.open, "a water map drawn again does not close it")
    pin.cluster = again; Click(); assert(not own.open and not water.Picked(), "again: closed")
    Click(); water.Keep(row, { { x = 0.1, y = 0.1 } }); assert(not own.open, "not together any more"); row.poolOver = nil
end
mx = 290; row.watch.scripts.OnUpdate(); assert(sea.red == 0.27, "far out, where the sea has faded: nothing")
mx = 200; row.watch.scripts.OnUpdate(); assert(sea.red == 0.27, "beside it: nothing")
water.Point(zone[1]); assert(pond.red == 1); spots.DrawMap(row, map, 330); assert(pond.red == 1 and row.waterTiles[3].shown and row.waterUsed == 10, "resized: still golden"); spots.DrawMap(row, map, 300); row.box.scripts.OnLeave(); assert(pond.red == 0.27 and not row.watch.shown, "gone")
row.closer.scripts.OnClick(); assert(math.abs(pond.w - 1.5 * side) < 1e-6, "zoomed with the map")
-- two zones opened, two maps: a water lights up only on its own
ns.waters[10] = { zone = 1, cols = 100, rows = 60, wide = 100, tall = 60, height = 64, 2, Shape(10, 10, 5, 5), One(1, 2) }
db.waterCatches[10] = { [1010] = { items = { [5] = 1 }, pool = {}, open = {} } }
local other = Frame()
spots.MakeMap(other)
other.canvas.CreateTexture = row.canvas.CreateTexture
spots.DrawMap(other, { id = 10, waters = water.Fished(10) }, 300)
local second, twin = other.waterTiles[1], water.Of(10)[1]
water.Point(zone[1]); assert(pond.red == 1 and second.red == 0.27 and other.waterUsed == 2, "the first map only")
local before = row.waterUsed
water.Point(twin); assert(pond.red == 0.27 and second.red == 1 and row.waterUsed == before, "the second map only")
water.Point(nil); assert(second.red == 0.27, "and off")
-- a fish is chosen: blue is where it is known or was caught, whatever else was caught there
local function Blue(item)
    local out = {}
    spots.DrawMap(row, spots.MapOf(9, item), 300); assert(poolsFor == item, "the pools know it")
    for i, one in ipairs(zone) do out[i] = row.waterTiles[row.waterAt[one][1][1]].red == 0.27 and "x" or "-" end
    return table.concat(out)
end
assert(Blue(nil) == "xxxx", "without one: all, fished or not: " .. Blue(nil))
assert(Blue(11) == "xx-x" and Blue(5) == "x---" and Blue(7) == "----", "from the lists, not from the catches: " .. Blue(11) .. " " .. Blue(5) .. " " .. Blue(7))
ns.zoneFish, ns.poolMap = { [9] = { 11 } }, { Held = function(_, out) out[8] = true end }
local on = spots.OnMap(9); assert(on[11] and on[9] and on[8] and not on[7] and not on[77], "to choose from: the lists, the pools, the catches where nothing is known"); assert(spots.OnMap(77)[8], "a zone without shapes")
ns.data.TROPHY = { [7] = true, [11] = true }; on = spots.OnMap(9); assert(not on[11] and on[9], "no trophy fish to look for")
ns.data.TROPHY = {}
assert(Blue(9) == "xxxx", "caught in one nothing is known of"); assert(Blue(77) == "----", "nowhere")
local none = zone[3]; none.fish = nil; db.waterCatches[9][1040] = { items = { [5] = 3, [9] = 1 }, pool = { [5] = 1 }, open = { [5] = 2 } }; ns.data.TROPHY = { [9] = true }
water.Tip(row, "", none, 9); assert(shown[1] == "4 caught" and shown[2] == "|Ticon:16:16|t item5 75%" and shown[3] == "1 from a pool" and shown[4] == "2 from open water" and not shown[5], "nothing known: what you caught, no trophy fish: " .. table.concat(shown, ", "))
ns.data.TROPHY = {}; assert(Blue(5) == "x-x-" and spots.OnMap(9)[5], "also for a chosen fish")
db.waterCatches[9][1040] = nil; water.Tip(row, "", none, 9); assert(shown[1] == "no data" and not shown[2], "neither catches nor a list")
db.waterCatches[9][1040] = { items = { [9] = 1 }, pool = {}, open = {} }

-- another map with the same waters; the wheel zooms to the mouse; a new catch shows up
local large = { map = Frame() }
C_Map.GetMapInfo = function(id) return { name = "zone" .. id } end
spots.DrawMap(row, spots.MapOf(9), 300)
spots.MakeMap(large.map); spots.DrawMap(large.map, spots.MapOf(9), 921)
assert(large.map.size == 1 and #large.map.waterTiles == 9 and poolsOf == 9, "with the waters")
large.map.box.GetEffectiveScale, large.map.box.GetLeft, large.map.box.GetTop = function() return 1 end, function() return 0 end, function() return 0 end
mx, my = 921 / 4, -614 / 4
large.map.box.scripts.OnMouseWheel(large.map.box, 1)
local ax, ay = spots.Cursor(large.map)
assert(math.abs(large.map.size - 1 / 1.5) < 1e-9 and math.abs(ax - 0.25) < 1e-9 and math.abs(ay - 0.25) < 1e-9, "what is under the mouse stays there")
large.map.box.scripts.OnMouseWheel(large.map.box, -1); assert(large.map.size == 1, "and out again")
db.waterCatches[9][zone[2].key] = { items = { [5] = 1 }, pool = {}, open = {} }
spots.DrawMap(large.map, spots.MapOf(9), 921); assert(#large.map.map.waters == 3, "a new catch shows up")
large.map.waterTiles[1].SetVertexColor = function(self, r) self.red = r end
water.Point(zone[1]); assert(row.waterTiles[1].red == 1 and large.map.waterTiles[1].red == 1, "both maps light up"); water.Point(nil)
-- a zone without shapes: its art and pools, no waters
spots.DrawMap(large.map, spots.MapOf(77), 921); assert(large.map.map.waters == nil and poolsOf == 77 and large.map.size == 1 , "no shapes: no error")
print("ok")
