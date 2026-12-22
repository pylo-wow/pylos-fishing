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

-- db.catchSpots[mapID][field] = { sub = sub-zone, items = { [id] = how many were caught } }; x, y: 0 to 1, where you
-- stood; items: { { id, qty } }. Only what has a card in the collection is counted.
local function Count(mapID, sub, x, y, items)
    local all = fm.db.catchSpots
    if not (all and mapID and x and y) or (x == 0 and y == 0) then return end
    local function Field(v) return math.max(0, math.min(SIDE - 1, math.floor(v * SIDE))) end
    local key = Field(y) * SIDE + Field(x)
    for _, item in ipairs(items) do
        if fm.data.IS_FISH[item.id] or fm.boxes.Is(item.id) then
            all[mapID] = all[mapID] or {}
            local field = all[mapID][key] or { items = {} }
            all[mapID][key], field.sub = field, sub or ""
            field.items[item.id] = (field.items[item.id] or 0) + item.qty
        end
    end
end

-- a finished cast with all its items (Stats.lua)
function spots.Count(ctx) Count(ctx.map, ctx.sub, ctx.x, ctx.y, ctx.items) end

-- Once: the catches of the cast log, so the map has something from the start (fields of a line: Stats.lua FillFromLog).
function spots.FillFromLog()
    local db = fm.db
    if db.catchSpotsFromLog then return end
    db.catchSpotsFromLog = true
    for _, line in ipairs(db.castLog or {}) do
        local f, items = {}, {}
        for piece in (line .. "|"):gmatch("([^|]*)|") do f[#f + 1] = piece end
        for id, qty in (f[14] or ""):gmatch("(%d+):(%d+)") do items[#items + 1] = { id = tonumber(id), qty = tonumber(qty) } end
        local x, y = tonumber(f[6]), tonumber(f[7])
        Count(tonumber(f[4]), f[5], x and x / 1000, y and y / 1000, items)
    end
end
fm.OnLogin(spots.FillFromLog)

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

-- The fields of a map this item was caught in and their sub-zones, the most first.
function spots.Fields(id, mapID)
    local fields, subs, byName = {}, {}, {}
    for key, field in pairs(fm.db.catchSpots[mapID] or {}) do
        local n = field.items[id]
        if n then
            fields[#fields + 1] = { key = key, x = (key % SIDE + 0.5) / SIDE, y = (math.floor(key / SIDE) + 0.5) / SIDE, n = n, sub = field.sub }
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

local DOT, NEAR = 10, 24 -- a dot; places closer than this to a bigger one count as one with it (all in pixels)
local CLOSEST, MARGIN = 0.3, 0.04 -- the smallest part of the zone shown (closer, its art would blur); room around the outer dots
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

local function DotTip(dot)
    local group = dot.group
    local GameTooltip = fm.Tooltip()
    GameTooltip:SetOwner(dot, "ANCHOR_TOP")
    GameTooltip:SetText(LF("%d caught", group.n), 1, 1, 1)
    for _, s in ipairs(group.subs) do GameTooltip:AddDoubleLine(Place(s.key), s.n, 0.8, 0.8, 0.8, 1, 1, 1) end
    GameTooltip:Show()
end

local function MakeDot(row, i)
    local dot = CreateFrame("Frame", nil, row.box)
    dot:SetSize(DOT, DOT)
    dot:SetFrameLevel(row.box:GetFrameLevel() + 1 + i)
    local function Disc(layer, inset)
        local t, mask = dot:CreateTexture(nil, layer), dot:CreateMaskTexture()
        t:SetPoint("TOPLEFT", inset, -inset)
        t:SetPoint("BOTTOMRIGHT", -inset, inset)
        t:SetTexture("Interface/Buttons/WHITE8x8")
        mask:SetTexture(ROUND, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(t)
        t:AddMaskTexture(mask)
        return t
    end
    Disc("ARTWORK", 0):SetVertexColor(0, 0, 0)
    Disc("OVERLAY", 1):SetVertexColor(1, 0.42, 0.17)
    dot.count = dot:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall") -- beside it: the dot is too small for a number
    dot.count:SetPoint("LEFT", dot, "RIGHT", 1, 0)
    dot:EnableMouse(true)
    dot:SetScript("OnEnter", DotTip)
    dot:SetScript("OnLeave", function() fm.HideTooltip() end)
    return dot
end

-- The part of the zone that holds all the dots: its left and upper edge and its size, as shares of the map.
local function Part(fields)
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

-- The dots at this zoom: a place joins the nearest bigger one within reach. The dot stays on the bigger one, where you
-- really stood (a middle could lie in the water). `fields`: the most first; mapW, mapH: the size of the whole map.
function spots.Groups(fields, mapW, mapH)
    local groups = {}
    for _, field in ipairs(fields) do
        local home, best = nil, NEAR * NEAR
        for _, g in ipairs(groups) do
            local dx, dy = (g.x - field.x) * mapW, (g.y - field.y) * mapH
            local far = dx * dx + dy * dy
            if far < best then home, best = g, far end
        end
        if not home then
            home = { x = field.x, y = field.y, n = 0, subs = {} }
            groups[#groups + 1] = home
        end
        home.n = home.n + field.n
        local sub
        for _, s in ipairs(home.subs) do if s.key == field.sub then sub = s end end
        if not sub then sub = { key = field.sub, n = 0 }; home.subs[#home.subs + 1] = sub end
        sub.n = sub.n + field.n
    end
    for _, g in ipairs(groups) do table.sort(g.subs, MostFirst) end
    return groups
end

function spots.MakeMap(row)
    row.pieces, row.dots = {}, {}
    row.box = CreateFrame("Frame", nil, row) -- the window on the map
    row.box:SetPoint("TOPLEFT")
    row.box:SetClipsChildren(true)
    row.canvas = CreateFrame("Frame", nil, row.box) -- the whole map behind it
    local shade = row.canvas:CreateTexture(nil, "BORDER") -- the dots stand out better
    shade:SetAllPoints()
    shade:SetColorTexture(0, 0, 0, 0.25)
    row.zoom = CreateFrame("Button", nil, row.box, "UIPanelButtonTemplate")
    row.zoom:SetSize(110, 20)
    row.zoom:SetPoint("TOPRIGHT", -4, -4)
    row.zoom:SetScript("OnClick", function()
        row.whole = row.whole ~= row.shows and row.shows or nil
        spots.DrawMap(row, row.map, row.width)
    end)
    row:SetScript("OnHide", function() row.art, row.whole = nil, nil end) -- what was explored meanwhile is there the next time
end

function spots.DrawMap(row, map, width)
    local height = spots.Height(width)
    row.map, row.width, row.shows = map, width, map.item .. ":" .. map.id
    if row.whole ~= row.shows then row.whole = nil end -- another fish or zone begins with its places again
    local left, top, size = Part(map.fields)
    row.zoom:SetShown(size < 1)
    row.zoom:SetText(row.whole and L("Only the places") or L("Whole zone"))
    row.zoom:SetFrameLevel(row.box:GetFrameLevel() + #map.fields + 2)
    if row.whole then left, top, size = 0, 0, 1 end
    local mapW, mapH = width / size, height / size
    row.box:SetSize(width, height)
    row.canvas:SetSize(mapW, mapH)
    row.canvas:ClearAllPoints()
    row.canvas:SetPoint("TOPLEFT", -left * mapW, top * mapH)
    DrawArt(row, map.id, mapW)
    local groups = spots.Groups(map.fields, mapW, mapH)
    for i, group in ipairs(groups) do
        local dot = row.dots[i] or MakeDot(row, i)
        row.dots[i], dot.group = dot, group
        dot:ClearAllPoints()
        dot:SetPoint("CENTER", row.box, "TOPLEFT", (group.x - left) * mapW, -(group.y - top) * mapH)
        dot.count:SetText(group.n)
        dot:Show()
    end
    for i = #groups + 1, #row.dots do row.dots[i]:Hide() end
end
