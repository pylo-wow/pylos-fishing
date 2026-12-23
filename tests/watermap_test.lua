-- Offline check: WaterMap.lua and Waters.lua (shapes read, a catch belongs to one water, old catches taken over once, the map)
local dir = arg[1]
local Frame = dofile(dir .. "/tests/frame_stub.lua")()
local shown = {}
local tip = { SetOwner = function() shown = {} end, SetText = function(_, s) shown.title = s end, AddLine = function(_, s) shown[#shown + 1] = s end,
    AddDoubleLine = function(_, a, b) shown[#shown + 1] = a .. " " .. b end, Show = function() end }
local hidden = 0
local ns = { L = function(s) return s end, LF = function(s, ...) return s:format(...) end, OnLogin = function() end,
    data = { IS_FISH = { [5] = true, [9] = true } }, boxes = { Is = function(id) return id == 7 end },
    ItemIcon = function() return "icon" end, ItemName = function(id) return "item" .. id end,
    Tooltip = function() return tip end, HideTooltip = function() hidden = hidden + 1 end, db = { catchSpots = {}, waterCatches = {} } }
for _, name in ipairs({ "CatchMap", "Waters", "WaterMap" }) do assert(loadfile(dir .. "/" .. name .. ".lua"))("PylosFishing", ns) end
local water, spots, db = ns.water, ns.spots, ns.db
local poolsOf
ns.SkillTile = function(_, sub) return { sub == "area2" and "330 / 425" or "-", "skill: catch / safe", "" } end -- Journal.lua
ns.DrawPoolPins = function(_, mapID) poolsOf = mapID end -- PoolMap.lua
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
assert(count == 48 and ns.waters[1413] and ns.waters[1454] and ns.waters[1455] and ns.waters[1434] and ns.waters[1446] and water.Of(1) == nil and water.Of(nil) == nil, "every zone with water of its own")
-- known places: the oasis of the Barrens from two shores, the coast of Ratchet, Steamwheedle Port
local barrens = water.Of(1413)
assert(water.Near(barrens, 0.5598, 0.4245, 60).name == "area388" and water.Near(barrens, 0.553, 0.424, 60).name == "area388", "The Stagnant Oasis, whichever side")
assert(water.Near(barrens, 0.6341, 0.3672, 60).name == "area392", "Ratchet")
assert(water.Near(water.Of(1446), 0.6756, 0.2076, 60).name == "area976" or water.Near(water.Of(1446), 0.6756, 0.2076, 60).name == "area977", "Steamwheedle Port")
assert(water.Near(water.Of(1434), 0.274, 0.745, 60).name == "area35", "Booty Bay")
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
local zone = water.Of(9)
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

-- the map: the fished ones are coloured, the one under the mouse golden, on the map and in the list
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
local map = { id = 9, waters = water.Fished(9), fields = spots.Places(9) }
spots.DrawMap(row, map, 300)
assert(row.size == 1 and row.zoom.shown and #row.dots == 0, "the whole zone first, no dots")
local pond, dry = row.waterTiles[1], zone[4]
local side = 30 * 300 / 1002
assert(laid == 9 and pond.shown and pond.red == 0.27 and math.abs(pond.x - side) < 1e-6 and math.abs(pond.y + 2 * side) < 1e-6 and math.abs(pond.w - side) < 1e-6, "every water, fill and rim, the fished ones blue")
assert(pond.file == "Interface/AddOns/PylosFishing/Media/waters9.blp" and pond.l == 1 / 1024 and pond.o == 1 / 128 and pond.u == 31 / 128 and row.waterTiles[2].l == 33 / 1024, "their tiles in the picture")
assert(row.waterTiles[6].l == (7 * 32 + 1) / 1024 and row.waterTiles[6].red == 0.27, "the tiles of the waters before it are counted")
spots.DrawMap(row, map, 300); assert(laid == 9, "not again")
local sea = row.waterTiles[3]
assert(sea.shown and sea.red == 0.85 and row.waterTiles[8].red == 0.85, "nothing caught there yet: faint")
local mx, my = 36, -40
GetCursorPosition = function() return mx, my end
row.box.GetEffectiveScale = function() return 1 end
row.box.GetLeft = function() return 0 end
row.box.GetTop = function() return 0 end
row.box.scripts.OnEnter(); assert(row.watch.shown, "watches")
row.watch.scripts.OnUpdate()
assert(pond.red == 1 and shown.title == "area2" and shown[1] == "skill: catch / safe 330 / 425" and shown[2] == "8 caught" and shown[3] == "|Ticon:16:16|t item5 75%"
    and shown[#shown - 1] == "1 from a pool" and shown[#shown] == "4 from open water", "the pond under the mouse")
mx = 250; row.watch.scripts.OnUpdate()
assert(pond.red == 0.27 and shown.title == "area1 (sea)" and shown[1] == "no data" and laid == 11 and sea.red == 1, "a water without catches")
mx = 290; row.watch.scripts.OnUpdate(); assert(sea.red == 0.85, "far out, where the sea has faded: nothing")
mx = 200; row.watch.scripts.OnUpdate(); assert(sea.red == 0.85 and hidden == 1, "beside it: nothing")
water.Point(zone[1]); assert(pond.red == 1); spots.DrawMap(row, map, 330); assert(pond.red == 1 and row.waterTiles[3].shown and row.waterUsed == 10, "resized: still golden"); spots.DrawMap(row, map, 300); row.box.scripts.OnLeave(); assert(pond.red == 0.27 and not row.watch.shown, "gone")
row.closer.scripts.OnClick(); assert(math.abs(pond.w - 1.5 * side) < 1e-6, "zoomed with the map")
-- two zones opened, two maps: a water lights up only on its own
ns.waters[10] = { zone = 1, cols = 100, rows = 60, wide = 100, tall = 60, height = 64, 2, Shape(10, 10, 5, 5), One(1, 2) }
db.waterCatches[10] = { [1010] = { items = { [5] = 1 }, pool = {}, open = {} } }
local other = Frame()
spots.MakeMap(other)
other.canvas.CreateTexture = row.canvas.CreateTexture
spots.DrawMap(other, { id = 10, waters = water.Fished(10), fields = {} }, 300)
local second, twin = other.waterTiles[1], water.Of(10)[1]
water.Point(zone[1]); assert(pond.red == 1 and second.red == 0.27 and other.waterUsed == 2, "the first map only")
local before = row.waterUsed
water.Point(twin); assert(pond.red == 0.27 and second.red == 1 and row.waterUsed == before, "the second map only")
water.Point(nil); assert(second.red == 0.27, "and off")
-- the same row shows a fish next
spots.DrawMap(row, { id = 9, item = 5, fields = spots.Fields(5, 9) }, 300)
assert(not pond.shown and row.dots[1].shown and dry, "the waters are off, the dots are back")
water.Point(zone[1]); assert(not pond.shown, "and stay off"); water.Point(nil)

-- the large window: the same map, as big as the screen allows; the wheel zooms to the mouse
local root = Frame()
root.GetWidth, root.GetHeight = function() return 1366 end, function() return 768 end
ns.Root, ns.SkillsBackground, ns.MakeDraggable = function() return root end, function() end, function() end
UISpecialFrames = {}
local journal, busy = Frame(), false -- it makes room for the map and comes back
journal.shown = true
ns.JournalFrame, ns.flyout = function() return journal end, { AnyOpen = function() return busy end }
assert(not spots.JournalWaits(), 'no large map yet'); spots.CloseLarge()
C_Map.GetMapInfo = function(id) return { name = "zone" .. id } end
spots.DrawMap(row, spots.MapOf(9), 300)
row.enlarge.scripts.OnClick()
local large
for _, f in ipairs(ALL_FRAMES) do if f.map and f.map.box then large = f end end
assert(large.shown and large.map.width == 921 and large.map.size == 1 and #large.map.waterTiles == 9 and poolsOf == 9 and not large.map.enlarge, "large, with the waters, no button to itself")
assert(UISpecialFrames[1] == "PylosFishingLargeMap", "Esc closes it")
assert(not journal.shown and spots.JournalWaits(), "the Journal is closed")
large.scripts.OnHide(); assert(not journal.shown and spots.JournalWaits(), "the interface hidden with Alt-Z: nothing")
spots.CloseLarge(); assert(not large.shown); large.scripts.OnHide(); assert(journal.shown and not spots.JournalWaits(), "and open again after it")
row.enlarge.scripts.OnClick(); busy = true; spots.CloseLarge(); large.scripts.OnHide()
assert(not journal.shown and not spots.JournalWaits(), "the settings are open in its place: it stays closed"); busy = false
row.enlarge.scripts.OnClick(); spots.CloseLarge(); large.scripts.OnHide(); assert(not journal.shown, "it was not open before: it stays closed")
row.enlarge.scripts.OnClick()
large.map.box.GetEffectiveScale, large.map.box.GetLeft, large.map.box.GetTop = function() return 1 end, function() return 0 end, function() return 0 end
mx, my = 921 / 4, -614 / 4
large.map.box.scripts.OnMouseWheel(large.map.box, 1)
local ax, ay = spots.Cursor(large.map)
assert(math.abs(large.map.size - 1 / 1.5) < 1e-9 and math.abs(ax - 0.25) < 1e-9 and math.abs(ay - 0.25) < 1e-9, "what is under the mouse stays there")
large.map.box.scripts.OnMouseWheel(large.map.box, -1); assert(large.map.size == 1, "and out again")
db.waterCatches[9][zone[2].key] = { items = { [5] = 1 }, pool = {}, open = {} }
large.scripts.OnUpdate(large, 1); assert(#large.map.map.waters == 3, "a new catch shows up")
large.map.waterTiles[1].SetVertexColor = function(self, r) self.red = r end
water.Point(zone[1]); assert(row.waterTiles[1].red == 1 and large.map.waterTiles[1].red == 1, "both maps light up"); water.Point(nil)
spots.DrawMap(row, spots.MapOf(9, 5), 300); row.enlarge.scripts.OnClick()
assert(large.shown and large.map.dots[1].shown and poolsOf == nil, "another map takes its place")
print("ok")
