-- Offline check: CatchMap.lua (casts and catches per field of a map, the log counted in once, the map drawn from the game's art)
local dir = arg[1]
local Frame = dofile(dir .. "/tests/frame_stub.lua")()
local logins, shown = {}, {}
local tip = { SetOwner = function() end, SetText = function(_, s) shown.title = s end, AddLine = function(_, s) shown[#shown + 1] = s end, Show = function() end }
local ns = { list = { Dropdown = function(_, click) local b = Frame(); b.Write = function(text) b.text = text end; b:SetScript("OnClick", click); return b end }, areaFish = {}, L = function(s) return s end, LF = function(s, ...) return s:format(...) end, OnLogin = function(fn) logins[#logins + 1] = fn end,
    data = { IS_FISH = { [5] = true, [9] = true } }, boxes = { Is = function(id) return id == 7 end },
    Tooltip = function() return tip end, HideTooltip = function() end, db = { catchSpots = {}, waterCatches = {} } }
assert(loadfile(dir .. "/CatchMap.lua"))("PylosFishing", ns)
assert(loadfile(dir .. "/Waters.lua"))("PylosFishing", ns)
assert(loadfile(dir .. "/WaterMap.lua"))("PylosFishing", ns)
ns.DrawPoolPins = function() end -- PoolMap.lua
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
assert(db.catchSpots[3][25 * 50 + 25].items[5] == nil, "not caught before the cast is counted")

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
db.catchLog = { CatchLine(56, "Eel Swarm"), CatchLine(56, ""), CatchLine(55, "9") }
logins[2](); logins[2]()
assert(db.catchSpots[9][275].pool[5] == 2 and db.catchSpots[9][275].open[5] == 2, "pool and open water of the full lines, once")

-- reading: the most first; a zone or field without the fish is not there
db.catchSpots = {
    [1] = { [0] = { sub = "A", items = { [5] = 16 } }, [51] = { sub = "B", items = { [5] = 4 }, pool = { [5] = 1 }, open = { [5] = 2 } }, [3] = { sub = "", items = { [7] = 1 } }, [4] = { sub = "B", items = { [5] = 1 } } },
    [2] = { [0] = { sub = "D", items = { [5] = 1 } } },
    [4] = { [0] = { sub = "F", items = { [7] = 9 } } },
}
C_Map = { GetMapInfo = function(id) return { name = "zone" .. id } end }
local fields, subs = spots.Fields(5, 1)
assert(#fields == 3 and fields[1].sub == "A" and fields[3].n == 1 and fields[2].x == 0.03 and fields[2].y == 0.03, "the most first, in the middle of its field")
assert(#subs == 2 and subs[2].key == "B" and subs[2].n == 5, "sub-zones")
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
local rows3 = spots.MapOf(1, 5)
local at = {}
row.canvas.SetPoint = function(_, _, x, y) at.x, at.y = x, y end
row.canvas.SetSize = function(_, w) at.w = w end
spots.DrawMap(row, rows3, 500)
-- first the whole zone; the button shows the part with the places of the fish: here the upper left corner, 30 % of the zone
assert(row.zoom.text == "Only the places" and at.w == 500, "opens with the whole zone"); row.zoom.scripts.OnClick()
assert(row.zoom.shown and row.zoom.text == "Whole zone" and math.abs(at.w - 500 / 0.3) < 1e-6 and at.x == 0 and at.y == 0, "close to the places, not over the edge")
spots.DrawMap(row, rows3, 500); assert(reads == 2, "the art is not set again")
row.zoom.scripts.OnClick()
assert(row.zoom.text == "Only the places" and at.w == 500, "the whole zone")
assert(row.used == 14, "12 tiles and 2 explored pieces, none for the mouse-over part")
local last, part = row.pieces[12], row.pieces[14]
assert(last.file == 112 and last.x == 384 and last.y == -256 and last.w == 116 and last.right == 232 / 256 and last.bottom == 88 / 256, "the last tile is cut")
assert(part.file == 202 and part.x == 133 and part.y == -10 and part.w == 22 and part.right == 44 / 64 and part.bottom == 100 / 128, "the rest of an explored part")
spots.DrawMap(row, rows3, 500); assert(reads == 3, "the art is set once per zoom")
-- the choice in the corner: only where there is one; another fish leaves the part shown as it is
assert(not row.filter.shown, "none")
local asked; rows3.filter = { text = "Eel", click = function(button) asked = button end }
spots.DrawMap(row, rows3, 500); assert(row.filter.shown and row.filter.text == "Eel"); row.filter.scripts.OnClick(row.filter); assert(asked == row.filter, "clicked")
local function At(x, y) return { key = 1, x = x, y = y, n = 1, sub = "", open = 0 } end
spots.DrawMap(row, { id = 2, item = 9, fields = { At(0.6, 0.5), At(0.7, 0.4) } }, 300)
assert(row.zoom.text == "Only the places" and at.w == 300, "another zone: the whole of it again"); row.zoom.scripts.OnClick()
assert(row.zoom.text == "Whole zone" and math.abs(at.w - 1000) < 1e-6 and math.abs(at.x + 500) < 1e-6 and math.abs(at.y - 200) < 1e-6, "its places in the middle")
local part = row.size; spots.DrawMap(row, { id = 2, item = 5, fields = { At(0.6, 0.5), At(0.7, 0.4) } }, 300); assert(row.size == part, "another fish: still close")
spots.DrawMap(row, { id = 1, item = 9, fields = { At(0.1, 0.5), At(0.95, 0.4) } }, 300)
assert(not row.zoom.shown and at.w == 300, "places all over the zone: no button")
-- + and -: the middle stays; dragging moves the part shown, not over the edge
local wide = { id = 1, item = 9, fields = { At(0.1, 0.5), At(0.95, 0.4) } }
row.closer.scripts.OnClick()
assert(math.abs(row.size - 1 / 1.5) < 1e-9 and math.abs(row.left - 1 / 6) < 1e-9 and math.abs(row.top - 1 / 6) < 1e-9, "closer, around the middle")
assert(row.zoom.shown and row.zoom.text == "Whole zone", "the button leads back")
local cx, cy = 100, 100
GetCursorPosition = function() return cx, cy end
row.box.GetEffectiveScale = function() return 1 end
row.box.scripts.OnMouseDown(row.box, "LeftButton")
cx, cy = 130, 80; row.box.scripts.OnUpdate()
assert(math.abs(row.left - (1 / 6 - 0.1 / 1.5)) < 1e-9 and math.abs(row.top - (1 / 6 - 0.1 / 1.5)) < 1e-9, "the map follows the mouse")
cx = 1000; row.box.scripts.OnUpdate(); assert(row.left == 0, "up to the edge")
row.box.scripts.OnMouseUp(row.box); assert(row.box.scripts.OnUpdate == nil, "let go")
spots.DrawMap(row, wide, 300); assert(row.left == 0 and row.size < 1, "stays while the list is drawn again")
for _ = 1, 20 do row.closer.scripts.OnClick() end; assert(row.size == 0.12, "no closer than that")
for _ = 1, 20 do row.wider.scripts.OnClick() end; assert(row.size == 1 and row.left == 0 and not row.zoom.shown, "back to the whole zone")
spots.DrawMap(row, { id = 1, item = 9, fields = {} }, 500)
assert(not row.zoom.shown, "nothing caught: no button")
C_Map.GetMapArtLayers = function() end
spots.DrawMap(row, rows3, 400); assert(row.used == 0 and not row.pieces[1].shown , "no art")
print("ok")
