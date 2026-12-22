-- Offline check: CatchMap.lua (casts and catches per field of a map, the log counted in once, the map drawn from the game's art)
local dir = arg[1]
local Frame = dofile(dir .. "/tests/frame_stub.lua")()
local logins, shown = {}, {}
local tip = { SetOwner = function() end, SetText = function(_, s) shown.title = s end, AddLine = function(_, s) shown.line = s end, Show = function() end }
local ns = { L = function(s) return s end, LF = function(s, ...) return s:format(...) end, OnLogin = function(fn) logins[#logins + 1] = fn end,
    data = { IS_FISH = { [5] = true, [9] = true } }, boxes = { Is = function(id) return id == 7 end },
    Tooltip = function() return tip end, HideTooltip = function() end, db = { catchSpots = {} } }
assert(loadfile(dir .. "/CatchMap.lua"))("PylosFishing", ns)
local spots, db = ns.spots, ns.db
local function Cast(map, x, y, sub, ...)
    local items = {}
    for i, id in ipairs({ ... }) do items[i] = { id = id, qty = 3 } end
    spots.Count({ map = map, x = x, y = y, sub = sub, items = items })
end

-- counting: per cast, not per piece; junk has no card; no position, no field
Cast(1, 0.505, 0.101, "Bay", 5, 5, 6, 7)
local field = db.catchSpots[1][5 * 50 + 25]
assert(field.n == 1 and field.items[5] == 1 and field.items[7] == 1 and field.items[6] == nil and field.sub == "Bay", "one cast, one hit")
Cast(1, 0.519, 0.119, "Bay"); assert(field.n == 2, "a cast without a catch counts too")
Cast(1, 1, 1, "Edge"); assert(db.catchSpots[1][2499].n == 1, "the edge belongs to the last field")
Cast(2, nil, nil, "Cave", 5); Cast(2, 0, 0, "Cave", 5); Cast(nil, 0.5, 0.5, "", 5)
assert(db.catchSpots[2] == nil, "no position: nothing")

-- the cast log goes in once
db.catchSpots = {}
db.castLog = { "1|3|10|9|Pond|505|101|1|2||0|catch|5.0|5:2,6:1|1", "1|3|10|9|Pond|505|101|1|2||0|missed|5.0||1", "1|3|10|9|Pond|||1|2||0|catch|5.0|5:1|1" }
logins[1](); logins[1]()
assert(db.catchSpots[9][275].n == 2 and db.catchSpots[9][275].items[5] == 1, "two casts with a position, once")

-- reading: the best zone first, one with few casts after it; few casts in a field: not on the map
db.catchSpots = {
    [1] = { [0] = { n = 100, sub = "A", items = { [5] = 10 } }, [51] = { n = 20, sub = "B", items = { [5] = 10 } }, [2] = { n = 9, sub = "C", items = { [5] = 9 } },
        [3] = { n = 40, sub = "", items = {} } },
    [2] = { [0] = { n = 50, sub = "D", items = { [5] = 1 } } },
    [3] = { [0] = { n = 12, sub = "E", items = { [5] = 12 } } },
    [4] = { [0] = { n = 9, sub = "F", items = { [5] = 9 } } },
}
C_Map = { GetMapInfo = function(id) return { name = "zone" .. id } end }
local zones = spots.Zones(5)
assert(#zones == 3 and zones[1].map == 1 and zones[2].map == 2 and zones[3].map == 3, "enough casts first, then the rate; under 10 casts no map")
assert(#spots.Zones(9) == 0 and #spots.Rows(9) == 0, "never caught: nothing to show")
local fields, subs = spots.Fields(5, 1)
assert(#fields == 3 and fields[1].hits == 0 and fields[3].sub == "B" and fields[3].x == 0.03 and fields[3].y == 0.03, "the best on top, in the middle of its field")
assert(#subs == 2 and subs[1].name == "B" and subs[1].rate == 0.5, "sub-zones: enough casts and a catch")
local rows = spots.Rows(5)
assert(rows[1].head[1] == "Where caught" and rows[2].zone == rows[2].zones[1] and rows[3].map.id == 1 and rows[4].name == "B" and rows[4].fill == 1 and rows[5].text == "10%", "heading, zones, map, sub-zones")
rows[2].zones[2].pick()
rows = spots.Rows(5)
assert(rows[3].map.id == 2 and rows[4].text == "2.0%", "the picked zone; small rates with a decimal")
rows[2].zones[1].pick()

-- the art: tiles cut at the edge, explored parts from files of 16, 32, 64 ...; not again while nothing changed
local reads = 0
C_Map.GetMapArtLayers = function() reads = reads + 1; return { { layerWidth = 1000, layerHeight = 600, tileWidth = 256, tileHeight = 256 } } end
C_Map.GetMapArtLayerTextures = function() local t = {} for i = 1, 12 do t[i] = 100 + i end return t end
C_MapExplorationInfo = { GetExploredMapTextures = function() return {
    { textureWidth = 300, textureHeight = 100, offsetX = 10, offsetY = 20, fileDataIDs = { 201, 202 } },
    { textureWidth = 50, textureHeight = 50, offsetX = 0, offsetY = 0, fileDataIDs = { 203 }, isShownByMouseOver = true } } end }
local row = Frame()
spots.MakeMap(row)
row.box.CreateTexture = function()
    local t = Frame()
    t.SetTexture = function(self, f) self.file = f end
    t.SetTexCoord = function(self, _, r, _, b) self.right, self.bottom = r, b end
    t.SetPoint = function(self, _, x, y) self.x, self.y = x, y end
    t.SetSize = function(self, w, h) self.w, self.h = w, h end
    return t
end
rows = spots.Rows(5)
spots.DrawMap(row, rows[3].map, 500)
assert(row.used == 14, "12 tiles and 2 explored pieces, none for the mouse-over part")
local last, part = row.pieces[12], row.pieces[14]
assert(last.file == 112 and last.x == 384 and last.y == -256 and last.w == 116 and last.right == 232 / 256 and last.bottom == 88 / 256, "the last tile is cut")
assert(part.file == 202 and part.x == 133 and part.y == -10 and part.w == 22 and part.right == 44 / 64 and part.bottom == 100 / 128, "the rest of an explored part")
spots.DrawMap(row, rows[3].map, 500); assert(reads == 1, "the art is set once")
assert(#row.dots == 3 and row.dots[3].alpha == 0.55 and row.dots[2].alpha == 1, "a field under 30 casts is pale")
row.dots[3].scripts.OnEnter(row.dots[3])
assert(shown.title == "B" and shown.line == "10 catches in 20 casts (50%)", shown.line)
spots.DrawMap(row, { id = 1, fields = {}, rate = 0.9 }, 500)
assert(not row.dots[1].shown and not row.legend.text:find("135"), "no dots left; no colour that cannot be reached")
C_Map.GetMapArtLayers = function() end
spots.DrawMap(row, rows[3].map, 400); assert(row.used == 0 and not row.pieces[1].shown and row.dots[1].shown, "no art: only the dots")
print("ok")
