-- Where a fish was caught and how often: the catches per field of the zone map (db.catchSpots), and the map that the
-- journal shows of a zone (Book.lua). Kept on this computer only, like everything here.

local _, fm = ...
local L, LF = fm.L, fm.LF

local spots = {}
fm.spots = spots

local SIDE = 50 -- fields per side of a map: one is 2 % of it, so a zone holds some dozens, not one entry per cast

--------------------------------------------------------------------
-- Counting
--------------------------------------------------------------------

-- db.catchSpots[mapID][field] = { sub = sub-zone, items = { [id] = how many were caught }, pool = { [id] = of these from
-- a pool }, open = { [id] = from open water }, at = { casts, x, y } }; what is in neither pool nor open is not known.
-- at: the sums of where you stood (in 1/10000 of the map), their average is the place of the dot. x, y: 0 to 1; items:
-- { { id, qty } }; into: the list they count in, "items" with the place, "at" only the place. Only what has a card in the
-- collection is counted.
local function Count(mapID, sub, x, y, items, into)
    local all = fm.db.catchSpots
    if not (all and mapID and x and y) or (x == 0 and y == 0) then return end
    local function Field(v) return math.max(0, math.min(SIDE - 1, math.floor(v * SIDE))) end
    local key = Field(y) * SIDE + Field(x)
    local field
    for _, item in ipairs(items) do
        if spots.HasCard(item.id) then
            all[mapID] = all[mapID] or {}
            field = all[mapID][key] or { items = {} }
            all[mapID][key], field.sub = field, sub or ""
            if into ~= "at" then
                field[into] = field[into] or {}
                field[into][item.id] = (field[into][item.id] or 0) + item.qty
            end
        end
    end
    if field and (into == "items" or into == "at") then
        local at = field.at or { 0, 0, 0 }
        field.at = at
        at[1], at[2], at[3] = at[1] + 1, at[2] + math.floor(x * 10000 + 0.5), at[3] + math.floor(y * 10000 + 0.5)
    end
end

function spots.HasCard(id) return fm.data.IS_FISH[id] or fm.boxes.Is(id) end

-- a finished cast with all its items (Stats.lua)
function spots.Count(ctx)
    fm.water.Count(ctx, "items") -- first: it may begin with what is counted here already
    Count(ctx.map, ctx.sub, ctx.x, ctx.y, ctx.items, "items")
end

-- the same catch once it is decided whether it came from a pool, by the addon or your answer (Pools.lua)
function spots.Water(ctx, pool)
    fm.water.Count(ctx, pool and "pool" or "open")
    Count(ctx.map, ctx.sub, ctx.x, ctx.y, ctx.items or {}, pool and "pool" or "open")
end

-- Once: the catches of the cast log, so the map has something from the start (fields of a line: Stats.lua FillFromLog).
-- The places came later: a save that has the catches already gets only those.
function spots.FillFromLog()
    local db = fm.db
    local into = not db.catchSpotsFromLog and "items" or not db.catchSpotsPlaced and "at"
    if not into then return end
    db.catchSpotsFromLog, db.catchSpotsPlaced = true, true
    for _, line in ipairs(db.castLog or {}) do
        local f, items = {}, {}
        for piece in (line .. "|"):gmatch("([^|]*)|") do f[#f + 1] = piece end
        for id, qty in (f[14] or ""):gmatch("(%d+):(%d+)") do items[#items + 1] = { id = tonumber(id), qty = tonumber(qty) } end
        local x, y = tonumber(f[6]), tonumber(f[7])
        Count(tonumber(f[4]), f[5], x and x / 1000, y and y / 1000, items, into)
    end
end
fm.OnLogin(spots.FillFromLog)

-- Once: pool or open water of the catches in the catch log (up to 1.2.0 one line per item: 8 map, 10
-- sub-zone, 14 and 15 place, 17 item, 18 amount, 55 pool name). Shorter lines are from before the pools were told by their tooltip: not known.
local FULL = 56
function spots.WaterFromLog()
    local db = fm.db
    if db.catchSpotsWater then return end
    db.catchSpotsWater = true
    for _, line in ipairs(db.catchLog or {}) do
        local f = {}
        for piece in (line .. "|"):gmatch("([^|]*)|") do f[#f + 1] = piece end
        local x, y, id = tonumber(f[14]), tonumber(f[15]), tonumber(f[17])
        if #f == FULL and id then
            Count(tonumber(f[8]), f[10], x and x / 1000, y and y / 1000, { { id = id, qty = tonumber(f[18]) or 1 } },
                f[FULL - 1] ~= "" and "pool" or "open")
        end
    end
end
fm.OnLogin(spots.WaterFromLog)

--------------------------------------------------------------------
-- Reading
--------------------------------------------------------------------

local function MostFirst(a, b)
    if a.n ~= b.n then return a.n > b.n end
    return a.key < b.key
end

-- The fish a zone is known for, without its own catches: { [id] = true }: its open water (ZoneFish.lua, data.MORE_IN) and its pools.
-- Empty for a zone the addon has no list for.
function spots.Known(mapID)
    local out = {}
    for _, id in ipairs(fm.zoneFish[mapID] or {}) do out[id] = true end
    if not next(out) then return out end
    for id in pairs(fm.poolMap.Fish(mapID)) do out[id] = true end
    for id, maps in pairs(fm.data.MORE_IN) do
        for _, map in ipairs(maps) do if map == mapID then out[id] = true end end
    end
    return out
end

-- Where in the map a field is: the average place of its casts, without one its middle.
local function PlaceOf(key, field)
    if field.at then return field.at[2] / field.at[1] / 10000, field.at[3] / field.at[1] / 10000 end
    return (key % SIDE + 0.5) / SIDE, (math.floor(key / SIDE) + 0.5) / SIDE
end

-- Every field of a map: { { x, y, field }, ... } (WaterMap.lua).
function spots.Places(mapID)
    local out = {}
    for key, field in pairs((fm.db.catchSpots or {})[mapID] or {}) do
        local x, y = PlaceOf(key, field)
        out[#out + 1] = { x = x, y = y, field = field }
    end
    return out
end

-- The fields of a map this item was caught in and their sub-zones, the most first.
function spots.Fields(id, mapID)
    local fields, subs, byName = {}, {}, {}
    for key, field in pairs(fm.db.catchSpots[mapID] or {}) do
        local n = field.items[id]
        if n then
            local x, y = PlaceOf(key, field)
            fields[#fields + 1] = { key = key, x = x, y = y, n = n, sub = field.sub, open = field.open and field.open[id] or 0 }
            local s = byName[field.sub]
            if not s then s = { key = field.sub, n = 0 }; byName[field.sub] = s; subs[#subs + 1] = s end
            s.n = s.n + n
        end
    end
    table.sort(fields, MostFirst)
    table.sort(subs, MostFirst)
    return fields, subs
end

--------------------------------------------------------------------
-- The map
--------------------------------------------------------------------

local STEP, NEAREST = 1.5, 0.12 -- one click on + or -; the smallest part the buttons reach
local CLICK = 4 -- pixels: the mouse moved further is dragging
local POOL, OPEN = { 0.25, 0.85, 1 }, { 1, 0.42, 0.17 }

function spots.Height(width) return math.floor(width * 2 / 3) end -- the zone maps are 3 to 2

-- one piece of the map's art; x, y, w, h in the pixels of the map, the file is fileW x fileH
local function Piece(row, file, x, y, w, h, fileW, fileH, sub)
    row.used = row.used + 1
    local t = row.pieces[row.used]
    if not t then t = row.canvas:CreateTexture(nil, "BACKGROUND"); row.pieces[row.used] = t end
    t:SetDrawLayer("BACKGROUND", sub)
    t:SetTexture(file, nil, nil, "TRILINEAR")
    t:SetTexCoord(0, w / fileW, 0, h / fileH)
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", x * row.k, -y * row.k)
    t:SetSize(w * row.k, h * row.k)
    t:Show()
end

local function FileSize(pixels, least) -- a piece at the edge lies in the smallest file of 16, 32, 64 ... that holds it
    local size = least or 16
    while size < pixels do size = size * 2 end
    return size
end

-- The art of the zone map as the world map draws it where all is explored: the ground in tiles, over it every piece (MapArt.lua; the
-- game itself names only those the character has explored).
local function DrawArt(row, mapID, width)
    local key = mapID .. ":" .. width
    if row.art == key then return end
    row.art, row.used = key, 0
    local layers = C_Map.GetMapArtLayers and C_Map.GetMapArtLayers(mapID)
    local layer, files = layers and layers[1], C_Map.GetMapArtLayerTextures and C_Map.GetMapArtLayerTextures(mapID, 1)
    if layer and files then
        local tileW, tileH = layer.tileWidth, layer.tileHeight
        row.k = width / layer.layerWidth
        local cols, rows = math.ceil(layer.layerWidth / tileW), math.ceil(layer.layerHeight / tileH)
        for r = 0, rows - 1 do
            for c = 0, cols - 1 do
                Piece(row, files[r * cols + c + 1], c * tileW, r * tileH, math.min(tileW, layer.layerWidth - c * tileW),
                    math.min(tileH, layer.layerHeight - r * tileH), tileW, tileH, -7)
            end
        end
        for _, part in ipairs(fm.mapArt[mapID] or {}) do
            local partW, partH, left, top = unpack(part, 1, 4)
            local wide = math.ceil(partW / tileW)
            for i = 0, #part - 5 do
                local x, y = i % wide * tileW, math.floor(i / wide) * tileH
                local w, h = math.min(tileW, partW - x), math.min(tileH, partH - y)
                Piece(row, part[i + 5], left + x, top + y, w, h, FileSize(w, part.least), FileSize(h, part.least), -6)
            end
        end
    end
    for i = row.used + 1, #row.pieces do row.pieces[i]:Hide() end
end

-- the lines of a tooltip: how many came from a pool and from open water
function spots.TipWater(tip, pool, open)
    if pool > 0 then tip:AddLine(LF("%d from a pool", pool), unpack(POOL)) end
    if open > 0 then tip:AddLine(LF("%d from open water", open), unpack(OPEN)) end
end

-- Shows this part of the map until another one is wanted (row.view).
local function Look(row, left, top, size)
    local function Edge(v) return math.max(0, math.min(1 - size, v)) end
    row.view = { Edge(left), Edge(top), size }
    spots.DrawMap(row, row.map, row.width)
end

local function Zoom(row, by, x, y) -- this point of the window (0 to 1) stays where it is, without one the middle
    local size = math.max(NEAREST, math.min(1, row.size * by))
    local less = row.size - size
    Look(row, row.left + less * (x or 0.5), row.top + less * (y or 0.5), size)
end

local function Cursor(row)
    local x, y = GetCursorPosition()
    local scale = row.box:GetEffectiveScale()
    return x / scale, y / scale
end

-- the place of the map under the mouse, 0 to 1
function spots.Cursor(row)
    local x, y = Cursor(row)
    return row.left + (x - row.box:GetLeft()) / row.width * row.size,
        row.top + (row.box:GetTop() - y) / spots.Height(row.width) * row.size
end

-- open: for a small map that always shows the whole zone, the click on the button in its corner; else one to move
-- and zoom in, and close = the click on its cross
function spots.MakeMap(row, open, close)
    row.pieces = {}
    row.box = CreateFrame("Frame", nil, row) -- the window on the map
    row.box:SetPoint("TOPLEFT")
    row.box:SetClipsChildren(true)
    row.canvas = CreateFrame("Frame", nil, row.box) -- the whole map behind it
    local shade = row.canvas:CreateTexture(nil, "BORDER") -- the waters stand out better
    shade:SetAllPoints()
    shade:SetColorTexture(0, 0, 0, 0.25)
    local function Drop() row.box:SetScript("OnUpdate", nil) end
    row:SetScript("OnHide", function()
        Drop()
        row.view, row.shows, row.poolShows = nil, nil, nil
        fm.water.Point(nil)
        fm.water.Close(row)
    end)
    -- dragging moves the part shown, a click opens the tooltip of an icon or a water
    row.box:EnableMouse(true)
    local pressX, pressY
    row.box:SetScript("OnMouseDown", function(box, button)
        if button ~= "LeftButton" then return end
        local x, y = Cursor(row)
        pressX, pressY = x, y
        if row.size == 1 then return end
        local left, top = row.left, row.top
        box:SetScript("OnUpdate", function()
            local nowX, nowY = Cursor(row)
            Look(row, left - (nowX - x) / row.width * row.size, top + (nowY - y) / spots.Height(row.width) * row.size, row.size)
        end)
    end)
    row.box:SetScript("OnMouseUp", function(_, button)
        Drop()
        if button ~= "LeftButton" or not pressX then return end
        local x, y = Cursor(row)
        if math.abs(x - pressX) <= CLICK and math.abs(y - pressY) <= CLICK then fm.water.Click(row) end
        pressX = nil
    end)
    if open then
        row.open = CreateFrame("Button", nil, row.box)
        row.open:SetSize(20, 20)
        row.open:SetPoint("TOPRIGHT", -4, -4)
        row.open:SetNormalAtlas("RedButton-Expand") -- the one of the world map
        row.open:SetPushedAtlas("RedButton-Expand-Pressed")
        row.open:SetHighlightAtlas("RedButton-Highlight", "ADD")
        row.open:SetScript("OnClick", open)
        return
    end
    local function Button(width, point, x, y, text, click)
        local b = CreateFrame("Button", nil, row.box, "UIPanelButtonTemplate")
        b:SetSize(width, 20)
        b:SetPoint(point, x, y)
        b:SetText(text)
        b:SetScript("OnClick", click)
        return b
    end
    row.cross = fm.CloseButton(row.box, close)
    row.zoom = Button(110, "TOPRIGHT", -30, -6, L("Whole zone"), function() Look(row, 0, 0, 1) end)
    row.closer = Button(24, "BOTTOMRIGHT", -4, 26, "+", function() Zoom(row, 1 / STEP) end)
    row.wider = Button(24, "BOTTOMRIGHT", -4, 4, "-", function() Zoom(row, STEP) end)
    row.filter = fm.list.Dropdown(row.box)
    row.filter:SetPoint("TOPLEFT", 8, -8)
    row.box:EnableMouseWheel(true)
    row.box:SetScript("OnMouseWheel", function(_, delta)
        local x, y = spots.Cursor(row)
        Zoom(row, delta > 0 and 1 / STEP or STEP, (x - row.left) / row.size, (y - row.top) / row.size)
    end)
end

-- map: see spots.MapOf, or { id, places, session }: only the places of a session (Journal.lua), bare = true: only the zone itself, not to be enlarged; filter = { text, menu (list.Dropdown) }: the choice in its corner, or none
function spots.DrawMap(row, map, width)
    local height = spots.Height(width)
    if row.shows ~= map.id then row.view = { 0, 0, 1 } end -- another zone begins with the whole zone
    row.map, row.width, row.shows = map, width, map.id
    local left, top, size = unpack(row.view)
    row.left, row.top, row.size = left, top, size
    if row.open then
        row.open:SetShown(not map.bare)
        row.open:SetFrameLevel(row.box:GetFrameLevel() + 10) -- over the pool icons
    else
        row.zoom:SetShown(size < 1)
        row.closer:SetEnabled(size > NEAREST)
        row.wider:SetEnabled(size < 1)
        row.filter:SetShown(map.filter ~= nil)
        if map.filter then row.filter.Write(map.filter.text, map.filter.menu) end
        for _, b in ipairs({ row.zoom, row.closer, row.wider, row.filter, row.cross }) do b:SetFrameLevel(row.box:GetFrameLevel() + 10) end -- over the pool icons
    end
    local mapW, mapH = width / size, height / size
    row.box:SetSize(width, height)
    row.canvas:SetSize(mapW, mapH)
    row.canvas:ClearAllPoints()
    row.canvas:SetPoint("TOPLEFT", -left * mapW, top * mapH)
    DrawArt(row, map.id, mapW)
    fm.water.Draw(row, map.waters, mapW)
    fm.DrawPoolPins(row, map.id, mapW, mapH, map.item, map.places)
    if map.places and not map.bare and not row.note then
        row.note = row.canvas:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.note:SetPoint("CENTER")
        row.note:SetText(L("No places known for this session"))
    end
    if row.note then row.note:SetShown(map.places ~= nil and not map.bare and not map.places[1]) end
end

-- What the map of a zone can show the waters or pools of: { [id] = true }. Not all that was caught there: early catches
-- have no place.
function spots.OnMap(mapID)
    local out = {}
    for _, id in ipairs(fm.zoneFish[mapID] or {}) do out[id] = true end
    for _, c in ipairs(fm.water.Own(fm.water.Fished(mapID))) do for id in pairs(c.items) do out[id] = true end end
    fm.poolMap.Held(mapID, out)
    for id in pairs(fm.data.TROPHY) do out[id] = nil end
    return out
end

-- The map of a zone with its waters (nil: the addon has no shapes for it) and pools. item: a fish or a container, only what
-- it is caught in stands out.
function spots.MapOf(mapID, item)
    return { id = mapID, item = item, waters = fm.water.Of(mapID) and fm.water.Fished(mapID) or nil }
end
