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
C_Map = { GetAreaInfo = function(id) return "area" .. id end }

-- the shapes the addon ships: whole, inside the map, no two pieces on one cell
local count = 0
for mapID, raw in pairs(ns.waters) do
    count = count + 1
    local zone, taken = water.Of(mapID), {}
    assert(#zone == (#raw) / 2 and #zone > 5, "all waters read")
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
assert(count == 2 and ns.waters[1413] and ns.waters[1446] and water.Of(1) == nil and water.Of(nil) == nil, "The Barrens and Tanaris")
-- known places: the oasis of the Barrens from two shores, the coast of Ratchet, Steamwheedle Port
local barrens = water.Of(1413)
assert(water.Near(barrens, 0.5598, 0.4245, 60).name == "area388" and water.Near(barrens, 0.553, 0.424, 60).name == "area388", "The Stagnant Oasis, whichever side")
assert(water.Near(barrens, 0.6341, 0.3672, 60).name == "area392", "Ratchet")
assert(water.Near(water.Of(1446), 0.6756, 0.2076, 60).name == "area976" or water.Near(water.Of(1446), 0.6756, 0.2076, 60).name == "area977", "Steamwheedle Port")
assert(water.Near(barrens, 0.5, 0.7, 60) == nil, "no water there")

-- a small zone of 100 x 60 cells, one yard each: a pond, a sea without a sub-zone, a pond without catches
local ABC = {}
for b = 35, 126 do if b ~= 92 then ABC[#ABC + 1] = string.char(b) end end
local function Num(v) if v < 78 then return ABC[v + 1] end v = v - 78; return ABC[79 + math.floor(v / 91)] .. ABC[v % 91 + 1] end
local function Shape(...) local s, last, p = "", 0, { ... } for i = 1, #p, 4 do s = s .. Num(p[i + 1] - last) .. Num(p[i]) .. Num(p[i + 2]) .. Num(p[i + 3]); last = p[i + 1] end return s end
ns.waters[9] = { zone = 1, cols = 100, rows = 60, wide = 100, tall = 60, 2, Shape(10, 10, 5, 5), -1, Shape(80, 0, 20, 60), 3, Shape(40, 10, 5, 2, 42, 12, 3, 3), 1, Shape(90, 0, 1, 1) }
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
    t.SetColorTexture = function(self, r) self.red = r end
    t.SetPoint = function(self, _, x, y) self.x, self.y = x, y end
    t.SetSize = function(self, w, h) self.w, self.h = w, h end
    return t
end
local map = { id = 9, waters = water.Fished(9), fields = spots.Places(9) }
spots.DrawMap(row, map, 300)
assert(row.size == 1 and row.zoom.shown and #row.dots == 0, "the whole zone first, no dots")
local pond, dry = row.waterPieces[1], zone[4]
assert(laid == 3 and pond.shown and pond.red == 0.27 and pond.x == 30 and math.abs(pond.y + 100 / 3) < 1e-6 and pond.w == 15, "both fished ponds: 1 and 2 pieces")
spots.DrawMap(row, map, 300); assert(laid == 3, "not again")
local mx, my = 36, -40
GetCursorPosition = function() return mx, my end
row.box.GetEffectiveScale = function() return 1 end
row.box.GetLeft = function() return 0 end
row.box.GetTop = function() return 0 end
local told = 0
water.onPoint = function() told = told + 1 end
row.box.scripts.OnEnter(); assert(row.watch.shown, "watches")
row.watch.scripts.OnUpdate()
assert(water.IsPointed(zone[1]) and pond.red == 1 and told == 1 and shown.title == "area2" and shown[1] == "8 caught" and shown[2] == "|Ticon:16:16|t item5 75%"
    and shown[#shown - 1] == "1 from a pool" and shown[#shown] == "4 from open water", "the pond under the mouse")
mx = 250; row.watch.scripts.OnUpdate()
assert(pond.red == 0.27 and shown.title == "area1 (sea)" and shown[1] == "no data" and laid == 4 and row.waterPieces[4].red == 1, "a water without catches shows only under the mouse")
mx = 200; row.watch.scripts.OnUpdate(); assert(not row.waterPieces[4].shown and hidden == 1 and not water.IsPointed(zone[2]), "beside it: nothing")
water.Point(zone[1]); assert(pond.red == 1, "from the list"); row.box.scripts.OnLeave(); assert(pond.red == 0.27 and not row.watch.shown, "gone")
row.closer.scripts.OnClick(); assert(math.abs(pond.w - 22.5) < 1e-6, "zoomed with the map")
-- two zones opened, two maps: a water lights up only on its own
ns.waters[10] = { zone = 1, cols = 100, rows = 60, wide = 100, tall = 60, 2, Shape(10, 10, 5, 5) }
db.waterCatches[10] = { [1010] = { items = { [5] = 1 }, pool = {}, open = {} } }
local other = Frame()
spots.MakeMap(other)
other.canvas.CreateTexture = row.canvas.CreateTexture
spots.DrawMap(other, { id = 10, waters = water.Fished(10), fields = {} }, 300)
local before, second, twin = laid, other.waterPieces[1], water.Of(10)[1]
water.Point(zone[1]); assert(pond.red == 1 and second.red == 0.27 and laid == before, "the first map only")
water.Point(twin); assert(pond.red == 0.27 and second.red == 1 and laid == before, "the second map only")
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
C_Map.GetMapInfo = function(id) return { name = "zone" .. id } end
spots.DrawMap(row, spots.MapOf(9), 300)
row.enlarge.scripts.OnClick()
local large
for _, f in ipairs(ALL_FRAMES) do if f.map and f.map.box then large = f end end
assert(large.shown and large.map.width == 921 and large.map.size == 1 and #large.map.waterPieces == 3 and not large.map.enlarge, "large, with the waters, no button to itself")
assert(UISpecialFrames[1] == "PylosFishingLargeMap", "Esc closes it")
large.map.box.GetEffectiveScale, large.map.box.GetLeft, large.map.box.GetTop = function() return 1 end, function() return 0 end, function() return 0 end
mx, my = 921 / 4, -614 / 4
large.map.box.scripts.OnMouseWheel(large.map.box, 1)
local ax, ay = spots.Cursor(large.map)
assert(math.abs(large.map.size - 1 / 1.5) < 1e-9 and math.abs(ax - 0.25) < 1e-9 and math.abs(ay - 0.25) < 1e-9, "what is under the mouse stays there")
large.map.box.scripts.OnMouseWheel(large.map.box, -1); assert(large.map.size == 1, "and out again")
db.waterCatches[9][zone[2].key] = { items = { [5] = 1 }, pool = {}, open = {} }
large.scripts.OnUpdate(large, 1); assert(#large.map.map.waters == 3, "a new catch shows up")
large.map.waterPieces[1].SetColorTexture = function(self, r) self.red = r end
water.Point(zone[1]); assert(row.waterPieces[1].red == 1 and large.map.waterPieces[1].red == 1, "both maps light up"); water.Point(nil)
spots.DrawMap(row, spots.MapOf(9, 5), 300); row.enlarge.scripts.OnClick()
assert(large.shown and large.map.dots[1].shown, "another map takes its place")
row.enlarge.scripts.OnClick(); assert(not large.shown, "the same again: closed")
print("ok")
