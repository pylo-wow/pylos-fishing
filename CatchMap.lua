-- Where a fish was caught and how often: the catches per field of the zone map (db.catchSpots), and the map of them that the
-- collection of the Journal shows under a card. Kept on this computer only, like everything here.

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

-- The zones this item was caught in, the most first: { key = map id, name, n }.
function spots.Zones(id)
    local out = {}
    for mapID, fields in pairs(fm.db.catchSpots or {}) do
        local n = 0
        for _, field in pairs(fields) do n = n + (field.items[id] or 0) end
        if n > 0 then
            local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
            out[#out + 1] = { key = mapID, name = info and info.name or "?", n = n }
        end
    end
    table.sort(out, MostFirst)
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
            fields[#fields + 1] = { key = key, x = x, y = y, n = n, sub = field.sub,
                pool = field.pool and field.pool[id] or 0, open = field.open and field.open[id] or 0 }
            local s = byName[field.sub]
            if not s then s = { key = field.sub, n = 0 }; byName[field.sub] = s; subs[#subs + 1] = s end
            s.n = s.n + n
        end
    end
    table.sort(fields, MostFirst)
    table.sort(subs, MostFirst)
    return fields, subs
end

local function Place(sub) return sub ~= "" and sub or L("(no sub-zone)") end

local picked = {} -- [item id] = the map picked for it; not saved

-- The rows of the Journal under a card: heading, choice of the zone (from two on), map, sub-zones. Empty without data.
function spots.Rows(id)
    local zones = spots.Zones(id)
    if not zones[1] then return {} end
    local zone = zones[1]
    for _, z in ipairs(zones) do
        if z.key == picked[id] then zone = z end
        z.text = z.name .. "  " .. z.n
        z.pick = function() picked[id] = z.key end
    end
    local fields, subs = spots.Fields(id, zone.key)
    local rows = { { head = { "Where caught", zones[2] and "" or zone.name } } }
    if zones[2] then rows[2] = { zones = zones, zone = zone, item = id } end
    rows[#rows + 1] = { map = { id = zone.key, item = id, fields = fields } }
    for _, s in ipairs(subs) do
        rows[#rows + 1] = { name = Place(s.key), text = tostring(s.n), fill = s.n / subs[1].n }
    end
    return rows
end

--------------------------------------------------------------------
-- The map
--------------------------------------------------------------------

local DOT = 6 -- pixels
local CLOSEST, MARGIN = 0.3, 0.04 -- the smallest part of the zone shown (closer, its art would blur); room around the outer dots
local STEP, NEAREST = 1.5, 0.12 -- one click on + or -; the smallest part the buttons reach
local POOL, OPEN, UNKNOWN = { 0.25, 0.85, 1 }, { 1, 0.42, 0.17 }, { 0.75, 0.75, 0.75 }
local ROUND = "Interface/CharacterFrame/TempPortraitAlphaMask"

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

local function FileSize(pixels) -- a piece at the edge lies in the smallest file of 16, 32, 64 ... that holds it
    local size = 16
    while size < pixels do size = size * 2 end
    return size
end

-- The art of the zone map as the world map draws it: the ground in tiles, over it the parts already explored.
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
        local explored = C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures(mapID)
        for _, part in ipairs(explored or {}) do
            local wide, tall = math.ceil(part.textureWidth / tileW), math.ceil(part.textureHeight / tileH)
            for r = 0, part.isShownByMouseOver and -1 or tall - 1 do
                for c = 0, wide - 1 do
                    local w, h = math.min(tileW, part.textureWidth - c * tileW), math.min(tileH, part.textureHeight - r * tileH)
                    Piece(row, part.fileDataIDs[r * wide + c + 1], part.offsetX + c * tileW, part.offsetY + r * tileH, w, h,
                        w < tileW and FileSize(w) or tileW, h < tileH and FileSize(h) or tileH, part.isDrawOnTopLayer and -5 or -6)
                end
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

local function DotTip(dot)
    local GameTooltip = fm.Tooltip()
    GameTooltip:SetOwner(dot, "ANCHOR_TOP")
    GameTooltip:SetText(Place(dot.field.sub), 1, 1, 1)
    GameTooltip:AddLine(LF("%d caught", dot.field.n), 0.8, 0.8, 0.8)
    spots.TipWater(GameTooltip, dot.field.pool, dot.field.open)
    GameTooltip:Show()
end

local function MakeDot(row, i)
    local dot = CreateFrame("Frame", nil, row.box)
    dot:SetSize(DOT, DOT)
    dot:SetHitRectInsets(-2, -2, -2, -2) -- easier to point at than it is big
    dot:SetFrameLevel(row.box:GetFrameLevel() + 1 + i)
    local disc, mask = dot:CreateTexture(nil, "ARTWORK"), dot:CreateMaskTexture()
    disc:SetAllPoints()
    disc:SetTexture("Interface/Buttons/WHITE8x8")
    mask:SetTexture(ROUND, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(disc)
    disc:AddMaskTexture(mask)
    dot.disc = disc
    dot:EnableMouse(true)
    dot:SetMouseClickEnabled(false) -- a click goes to the map under it, to drag it
    dot:SetScript("OnEnter", DotTip)
    dot:SetScript("OnLeave", function() fm.HideTooltip() end)
    return dot
end

-- The part of the zone that holds all the dots: its left and upper edge and its size, as shares of the map.
local function Part(fields)
    if not fields[1] then return 0, 0, 1 end
    local left, right, top, bottom = 1, 0, 1, 0
    for _, field in ipairs(fields) do
        left, right = math.min(left, field.x), math.max(right, field.x)
        top, bottom = math.min(top, field.y), math.max(bottom, field.y)
    end
    local size = math.max(CLOSEST, right - left + 2 * MARGIN, bottom - top + 2 * MARGIN)
    if size > 0.85 then return 0, 0, 1 end -- hardly closer than the whole zone
    local function Edge(from, to) return math.max(0, math.min(1 - size, (from + to - size) / 2)) end
    return Edge(left, right), Edge(top, bottom), size
end

-- Shows this part of the map until another one is wanted (row.view; without it the part with the dots).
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

-- large: the map of the large window, there the wheel zooms (in the Journal it scrolls the list)
function spots.MakeMap(row, large)
    row.pieces, row.dots = {}, {}
    row.box = CreateFrame("Frame", nil, row) -- the window on the map
    row.box:SetPoint("TOPLEFT")
    row.box:SetClipsChildren(true)
    row.canvas = CreateFrame("Frame", nil, row.box) -- the whole map behind it
    local shade = row.canvas:CreateTexture(nil, "BORDER") -- the dots stand out better
    shade:SetAllPoints()
    shade:SetColorTexture(0, 0, 0, 0.25)
    local function Button(width, point, x, y, text, click)
        local b = CreateFrame("Button", nil, row.box, "UIPanelButtonTemplate")
        b:SetSize(width, 20)
        b:SetPoint(point, x, y)
        b:SetText(text)
        b:SetScript("OnClick", click)
        return b
    end
    row.zoom = Button(110, "TOPRIGHT", -4, -4, "", function()
        if row.size < 1 then Look(row, 0, 0, 1) else row.view = nil; spots.DrawMap(row, row.map, row.width) end
    end)
    row.closer = Button(24, "BOTTOMRIGHT", -4, 26, "+", function() Zoom(row, 1 / STEP) end)
    row.wider = Button(24, "BOTTOMRIGHT", -4, 4, "-", function() Zoom(row, STEP) end)
    if large then
        row.box:EnableMouseWheel(true)
        row.box:SetScript("OnMouseWheel", function(_, delta)
            local x, y = spots.Cursor(row)
            Zoom(row, delta > 0 and 1 / STEP or STEP, (x - row.left) / row.size, (y - row.top) / row.size)
        end)
    else
        row.enlarge = Button(110, "TOPLEFT", 4, -4, L("Large map"), function() spots.OpenLarge(row.map) end)
    end
    -- dragging moves the part shown
    row.box:EnableMouse(true)
    row.box:SetScript("OnMouseDown", function(box, button)
        if button ~= "LeftButton" or row.size == 1 then return end
        local x, y = Cursor(row)
        local left, top = row.left, row.top
        box:SetScript("OnUpdate", function()
            local nowX, nowY = Cursor(row)
            if nowX == x and nowY == y and not row.view then return end -- a click only
            Look(row, left - (nowX - x) / row.width * row.size, top + (nowY - y) / spots.Height(row.width) * row.size, row.size)
        end)
    end)
    local function Drop() row.box:SetScript("OnUpdate", nil) end
    row.box:SetScript("OnMouseUp", Drop)
    row:SetScript("OnHide", function() -- what was explored meanwhile is there the next time
        Drop()
        row.art, row.view, row.shows, row.poolShows = nil, nil, nil, nil
        fm.water.Point(nil)
    end)
end

-- map: { id, fields = the places } with item = the fish whose dots are drawn, or waters = the fished waters (WaterMap.lua)
function spots.DrawMap(row, map, width)
    local height = spots.Height(width)
    local shows = (map.item or "waters") .. ":" .. map.id
    -- another fish or zone begins with its places, the waters with the whole zone
    if row.shows ~= shows then row.view = map.waters and { 0, 0, 1 } or nil end
    row.map, row.width, row.shows = map, width, shows
    local left, top, size = Part(map.fields)
    local close = size < 1
    if row.view then left, top, size = unpack(row.view) end
    row.left, row.top, row.size = left, top, size
    row.zoom:SetShown(size < 1 or close)
    row.zoom:SetText(size < 1 and L("Whole zone") or L("Only the places"))
    row.closer:SetEnabled(size > NEAREST)
    row.wider:SetEnabled(size < 1)
    local dots = map.waters and {} or map.fields
    for _, b in ipairs({ row.zoom, row.closer, row.wider, row.enlarge }) do b:SetFrameLevel(row.box:GetFrameLevel() + #dots + 10) end -- over the pool icons too
    local mapW, mapH = width / size, height / size
    row.box:SetSize(width, height)
    row.canvas:SetSize(mapW, mapH)
    row.canvas:ClearAllPoints()
    row.canvas:SetPoint("TOPLEFT", -left * mapW, top * mapH)
    DrawArt(row, map.id, mapW)
    fm.water.Draw(row, map.waters, mapW)
    fm.DrawPoolPins(row, map.waters and map.id, mapW, mapH)
    for i, field in ipairs(dots) do
        local dot = row.dots[i] or MakeDot(row, i)
        local color = field.pool > field.open and POOL or field.open > 0 and OPEN or UNKNOWN -- where most of them came from
        dot.disc:SetVertexColor(unpack(color))
        row.dots[i], dot.field = dot, field
        dot:ClearAllPoints()
        dot:SetPoint("CENTER", row.box, "TOPLEFT", (field.x - left) * mapW, -(field.y - top) * mapH)
        dot:SetShown(field.x >= left and field.x <= left + size and field.y >= top and field.y <= top + size)
    end
    for i = #dots + 1, #row.dots do row.dots[i]:Hide() end
end

--------------------------------------------------------------------
-- The large window
--------------------------------------------------------------------

local SHARE, WIDEST = 0.8, 1002 -- of the screen's width and height; the art of the zone maps is not wider than that
local EDGE, HEAD = 8, 28 -- room for the frame around the map and for its title
local window

-- The map of a zone with its fished waters, or with the places of one fish.
function spots.MapOf(mapID, item)
    if item then return { id = mapID, item = item, fields = (spots.Fields(item, mapID)) } end
    return { id = mapID, waters = fm.water.Fished(mapID), fields = spots.Places(mapID) }
end

local function DrawLarge()
    local map, root = window.shows, fm.Root()
    local width = math.floor(math.min(WIDEST, root:GetWidth() * SHARE, root:GetHeight() * SHARE * 1.5))
    window:SetSize(width + 2 * EDGE, spots.Height(width) + HEAD + EDGE)
    window.map:SetSize(width, spots.Height(width))
    local info = C_Map.GetMapInfo and C_Map.GetMapInfo(map.id)
    local zone = info and info.name or "?"
    window:SetTitle(map.item and (fm.ItemName(map.item) or "?") .. " - " .. zone or zone)
    spots.DrawMap(window.map, spots.MapOf(map.id, map.item), width)
end

local function BuildLarge()
    window = CreateFrame("Frame", "PylosFishingLargeMap", fm.Root(), "PortraitFrameTemplate")
    if window.SetBorder then window:SetBorder("ButtonFrameTemplateNoPortrait") end
    if window.SetPortraitShown then window:SetPortraitShown(false) end
    fm.SkillsBackground(window)
    window:SetFrameStrata("HIGH") -- over the Journal
    window:SetToplevel(true)
    window:SetClampedToScreen(true)
    window:EnableMouse(true)
    fm.MakeDraggable(window)
    window:SetPoint("CENTER")
    window:Hide()
    window.CloseButton:SetScript("OnClick", function() window:Hide() end)
    window:HookScript("OnHide", function()
        if window:IsShown() then return end -- only the whole interface is hidden
        local journal = window.journal
        window.journal = nil
        if journal and not fm.flyout.AnyOpen() then journal:Show() end -- where it was
    end)
    if UISpecialFrames then table.insert(UISpecialFrames, "PylosFishingLargeMap") end -- Esc
    window.map = CreateFrame("Frame", nil, window)
    window.map:SetPoint("TOPLEFT", EDGE, -HEAD)
    spots.MakeMap(window.map, true)
    local since = 0
    window:SetScript("OnUpdate", function(_, elapsed) -- a catch shows up while it is open
        since = since + elapsed
        if since >= 1 then since = 0; DrawLarge() end
    end)
end

-- Opens a map of the Journal in the large window. The Journal makes room and comes back when the map is closed.
function spots.OpenLarge(map)
    if not window then BuildLarge() end
    window.shows = map
    local journal = fm.JournalFrame()
    if journal and journal:IsShown() then
        window.journal = journal
        journal:Hide()
    end
    DrawLarge()
    window:Show()
end

function spots.CloseLarge() if window then window:Hide() end end

-- Whether the Journal waits for the large map to close (it counts as open at a reload).
function spots.JournalWaits() return window ~= nil and window.journal ~= nil end
