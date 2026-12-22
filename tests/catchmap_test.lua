-- Offline check: CatchMap.lua (casts and catches per field of a map, the log counted in once, the map drawn from the game's art)
local dir = arg[1]
local Frame = dofile(dir .. "/tests/frame_stub.lua")()
local logins, shown = {}, {}
local tip = { SetOwner = function() end, SetText = function(_, s) shown.title = s end, AddLine = function(_, s) shown[#shown + 1] = s end, Show = function() end }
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

-- counting: every piece caught; junk has no card; nothing caught or no position: no field
Cast(1, 0.505, 0.101, "Bay", 5, 6, 7)
local field = db.catchSpots[1][5 * 50 + 25]
assert(field.items[5] == 3 and field.items[7] == 3 and field.items[6] == nil and field.sub == "Bay", "fish and container")
Cast(1, 0.519, 0.119, "Bay", 5); assert(field.items[5] == 6, "the same field")
Cast(1, 1, 1, "Edge", 5); assert(db.catchSpots[1][2499].items[5] == 3, "the edge belongs to the last field")
Cast(2, nil, nil, "Cave", 5); Cast(2, 0, 0, "Cave", 5); Cast(nil, 0.5, 0.5, "", 5); Cast(2, 0.5, 0.5, "Lake"); Cast(2, 0.5, 0.5, "Lake", 6)
assert(db.catchSpots[2] == nil, "nothing to mark")

Cast(1, 0.501, 0.111, "Bay", 6)
local dots = spots.Fields(5, 1)
assert(field.at[1] == 2 and math.abs(dots[1].x - 0.512) < 1e-9 and math.abs(dots[1].y - 0.11) < 1e-9, "the dot is where the fish were caught on average, junk does not move it")

-- pool or open water: told a moment later, or before the cast itself is counted
spots.Water({ map = 1, x = 0.505, y = 0.101, sub = "Bay", items = { { id = 5, qty = 2 }, { id = 6, qty = 1 } } }, true)
spots.Water({ map = 1, x = 0.505, y = 0.101, sub = "Bay", items = { { id = 5, qty = 1 } } }, false)
assert(field.pool[5] == 2 and field.pool[6] == nil and field.open[5] == 1 and field.items[5] == 6, "beside the count, not on top")
spots.Water({ map = 3, x = 0.5, y = 0.5, sub = "", items = { { id = 5, qty = 1 } } }, true)
assert(#spots.Zones(5) == 1, "not on the map before the cast is counted")

-- the logs go in once
db.catchSpots = {}
db.castLog = { "1|3|10|9|Pond|505|101|1|2||0|catch|5.0|5:2,6:1|1", "1|3|10|9|Pond|505|101|1|2||0|missed|5.0||1", "1|3|10|9|Pond|||1|2||0|catch|5.0|5:1|1" }
logins[1](); logins[1]()
assert(db.catchSpots[9][275].items[5] == 2, "what was caught at a known position, once")
local placed = db.catchSpots[9][275].at
assert(placed[1] == 1 and placed[2] == 5050 and placed[3] == 1010, "with its place")
db.catchSpots[9][275].at, db.catchSpotsPlaced = nil, nil -- a save from before the places
logins[1](); logins[1]()
placed = db.catchSpots[9][275]
assert(placed.at[1] == 1 and placed.at[2] == 5050 and placed.items[5] == 2, "gets them once, the catches not again")
local function CatchLine(n, pool)
    local f = {}
    for i = 1, n do f[i] = "" end
    f[8], f[10], f[14], f[15], f[17], f[18], f[n - 1] = 9, "Pond", 505, 101, 5, 2, pool
    return table.concat(f, "|")
end
local stats = io.open(dir .. "/Stats.lua"):read("*a")
local _, bars = stats:match('CATCH_FORMAT = "(.-)"'):gsub("|", "")
db.catchLog = { CatchLine(bars + 1, "Eel Swarm"), CatchLine(bars + 1, ""), CatchLine(bars, "9") }
logins[2](); logins[2]()
assert(db.catchSpots[9][275].pool[5] == 2 and db.catchSpots[9][275].open[5] == 2, "pool and open water of the full lines, once")

-- reading: the most first; a zone or field without the fish is not there
db.catchSpots = {
    [1] = { [0] = { sub = "A", items = { [5] = 16 } }, [51] = { sub = "B", items = { [5] = 4 }, pool = { [5] = 1 }, open = { [5] = 2 } }, [3] = { sub = "", items = { [7] = 1 } }, [4] = { sub = "B", items = { [5] = 1 } } },
    [2] = { [0] = { sub = "D", items = { [5] = 1 } } },
    [4] = { [0] = { sub = "F", items = { [7] = 9 } } },
}
C_Map = { GetMapInfo = function(id) return { name = "zone" .. id } end }
local zones = spots.Zones(5)
assert(#zones == 2 and zones[1].key == 1 and zones[1].n == 21 and zones[2].key == 2, "zones, the most first")
assert(#spots.Zones(9) == 0 and #spots.Rows(9) == 0, "never caught: nothing to show")
local fields, subs = spots.Fields(5, 1)
assert(#fields == 3 and fields[1].sub == "A" and fields[3].n == 1 and fields[2].x == 0.03 and fields[2].y == 0.03, "the most first, in the middle of its field")
assert(#subs == 2 and subs[2].key == "B" and subs[2].n == 5, "sub-zones")
local rows = spots.Rows(5)
assert(rows[1].head[1] == "Where caught" and rows[2].zone == rows[2].zones[1] and rows[2].zone.text == "zone1  21" and rows[3].map.id == 1
    and rows[4].name == "A" and rows[4].fill == 1 and rows[5].text == "5", "heading, zones, map, sub-zones")
rows[2].zones[2].pick()
rows = spots.Rows(5)
assert(rows[3].map.id == 2 and rows[4].text == "1", "the picked zone")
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
row.canvas.CreateTexture = function()
    local t = Frame()
    t.SetTexture = function(self, f) self.file = f end
    t.SetTexCoord = function(self, _, r, _, b) self.right, self.bottom = r, b end
    t.SetPoint = function(self, _, x, y) self.x, self.y = x, y end
    t.SetSize = function(self, w, h) self.w, self.h = w, h end
    return t
end
rows = spots.Rows(5)
local at = {}
row.canvas.SetPoint = function(_, _, x, y) at.x, at.y = x, y end
row.canvas.SetSize = function(_, w) at.w = w end
spots.DrawMap(row, rows[3].map, 500)
-- first the part with the dots: here the upper left corner, 30 % of the zone; the button shows the whole zone
assert(row.zoom.shown and row.zoom.text == "Whole zone" and math.abs(at.w - 500 / 0.3) < 1e-6 and at.x == 0 and at.y == 0, "close to the places, not over the edge")
row.dots[1].SetPoint = function(_, _, _, _, x, y) at.dotX, at.dotY = x, y end
spots.DrawMap(row, rows[3].map, 500); assert(reads == 1 and math.abs(at.dotX - 50 / 3) < 1e-6, "the dot goes with it")
row.zoom.scripts.OnClick()
assert(row.zoom.text == "Only the places" and at.w == 500 and math.abs(at.dotX - 5) < 1e-6, "the whole zone")
assert(row.used == 14, "12 tiles and 2 explored pieces, none for the mouse-over part")
local last, part = row.pieces[12], row.pieces[14]
assert(last.file == 112 and last.x == 384 and last.y == -256 and last.w == 116 and last.right == 232 / 256 and last.bottom == 88 / 256, "the last tile is cut")
assert(part.file == 202 and part.x == 133 and part.y == -10 and part.w == 22 and part.right == 44 / 64 and part.bottom == 100 / 128, "the rest of an explored part")
spots.DrawMap(row, rows[3].map, 500); assert(reads == 2, "the art is set once per zoom")
assert(#row.dots == 3, "a dot per place, however close")
row.dots[2].scripts.OnEnter(row.dots[2])
assert(shown.title == "B" and shown[1] == "4 caught" and shown[2] == "1 from a pool" and shown[3] == "2 from open water" and #shown == 3, "tooltip")
assert(row.legend.text:find("Open water") and not row.legend.text:find("|r   .*Pool") and row.legend.text:find("Not known"), "only the colours on the map: " .. row.legend.text)
local function At(x, y) return { key = 1, x = x, y = y, n = 1, sub = "", pool = 0, open = 0 } end
spots.DrawMap(row, { id = 1, item = 9, fields = { At(0.6, 0.5), At(0.7, 0.4) } }, 300)
assert(row.zoom.text == "Whole zone" and math.abs(at.w - 1000) < 1e-6 and math.abs(at.x + 500) < 1e-6 and math.abs(at.y - 200) < 1e-6, "another fish: close again, its places in the middle")
spots.DrawMap(row, { id = 1, item = 9, fields = { At(0.1, 0.5), At(0.95, 0.4) } }, 300)
assert(not row.zoom.shown and at.w == 300, "places all over the zone: no button")
-- + and -: the middle stays; dragging moves the part shown, not over the edge
local wide = { id = 1, item = 9, fields = { At(0.1, 0.5), At(0.95, 0.4) } }
row.closer.scripts.OnClick()
assert(math.abs(row.size - 1 / 1.5) < 1e-9 and math.abs(row.left - 1 / 6) < 1e-9 and math.abs(row.top - 1 / 6) < 1e-9, "closer, around the middle")
assert(not row.dots[1].shown and not row.dots[2].shown and row.zoom.shown and row.zoom.text == "Whole zone", "dots outside are gone, the button leads back")
local cx, cy = 100, 100
GetCursorPosition = function() return cx, cy end
row.box.GetEffectiveScale = function() return 1 end
row.box.scripts.OnMouseDown(row.box, "LeftButton")
cx, cy = 130, 80; row.box.scripts.OnUpdate()
assert(math.abs(row.left - (1 / 6 - 0.1 / 1.5)) < 1e-9 and math.abs(row.top - (1 / 6 - 0.1 / 1.5)) < 1e-9, "the map follows the mouse")
cx = 1000; row.box.scripts.OnUpdate(); assert(row.left == 0 and row.dots[1].shown, "up to the edge")
row.box.scripts.OnMouseUp(row.box); assert(row.box.scripts.OnUpdate == nil, "let go")
spots.DrawMap(row, wide, 300); assert(row.left == 0 and row.size < 1, "stays while the list is drawn again")
for _ = 1, 20 do row.closer.scripts.OnClick() end; assert(row.size == 0.12, "no closer than that")
for _ = 1, 20 do row.wider.scripts.OnClick() end; assert(row.size == 1 and row.left == 0 and not row.zoom.shown, "back to the whole zone")
spots.DrawMap(row, { id = 1, item = 9, fields = {} }, 500)
assert(not row.dots[1].shown, "no dots left")
C_Map.GetMapArtLayers = function() end
spots.DrawMap(row, rows[3].map, 400); assert(row.used == 0 and not row.pieces[1].shown and row.dots[1].shown, "no art: only the dots")
print("ok")
