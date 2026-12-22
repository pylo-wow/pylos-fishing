-- Where a fish bites: the casts and catches per field of the zone map (db.catchSpots), and the map of them that the
-- collection of the Journal shows under a card. Kept on this computer only, like everything here.

local _, fm = ...
local L, LF = fm.L, fm.LF

local spots = {}
fm.spots = spots

local SIDE = 50 -- fields per side of a map: one is 2 % of it, so a zone holds some dozens, not one entry per cast
local MIN_SAMPLE, SURE_SAMPLE = 10, 30 -- casts of a field: under the first it is not shown, under the second pale (as the charts)
local GOOD = 1.5 -- this many times the zone's average is a very good place

--------------------------------------------------------------------
-- Counting
--------------------------------------------------------------------

-- db.catchSpots[mapID][field] = { n = casts, sub = sub-zone, items = { [id] = casts that brought it } }; x, y: 0 to 1,
-- where you stood. Only what has a card in the collection is counted.
local function Count(mapID, sub, x, y, ids)
    local all = fm.db.catchSpots
    if not (all and mapID and x and y) or (x == 0 and y == 0) then return end
    local function Field(v) return math.max(0, math.min(SIDE - 1, math.floor(v * SIDE))) end
    local key = Field(y) * SIDE + Field(x)
    all[mapID] = all[mapID] or {}
    local field = all[mapID][key] or { n = 0, items = {} }
    all[mapID][key] = field
    field.n, field.sub = field.n + 1, sub or ""
    local seen = {}
    for _, id in ipairs(ids) do
        if not seen[id] and (fm.data.IS_FISH[id] or fm.boxes.Is(id)) then
            seen[id] = true
            field.items[id] = (field.items[id] or 0) + 1
        end
    end
end

-- a finished cast with all its items (Stats.lua)
function spots.Count(ctx)
    local ids = {}
    for i, drop in ipairs(ctx.items) do ids[i] = drop.id end
    Count(ctx.map, ctx.sub, ctx.x, ctx.y, ids)
end

-- Once: the casts of the cast log, so the map has something from the start (fields of a line: Stats.lua FillFromLog).
function spots.FillFromLog()
    local db = fm.db
    if db.catchSpotsFromLog then return end
    db.catchSpotsFromLog = true
    for _, line in ipairs(db.castLog or {}) do
        local f, ids = {}, {}
        for piece in (line .. "|"):gmatch("([^|]*)|") do f[#f + 1] = piece end
        for id in (f[14] or ""):gmatch("(%d+):%d+") do ids[#ids + 1] = tonumber(id) end
        local x, y = tonumber(f[6]), tonumber(f[7])
        Count(tonumber(f[4]), f[5], x and x / 1000, y and y / 1000, ids)
    end
end
fm.OnLogin(spots.FillFromLog)

--------------------------------------------------------------------
-- Reading
--------------------------------------------------------------------

-- The zones with a map for this item, the best first (one with few casts comes after those with enough):
-- { map, name, n casts, hits, rate }.
function spots.Zones(id)
    local out = {}
    for mapID, fields in pairs(fm.db.catchSpots or {}) do
        local z = { map = mapID, n = 0, hits = 0 }
        local shown = false
        for _, field in pairs(fields) do
            z.n, z.hits = z.n + field.n, z.hits + (field.items[id] or 0)
            shown = shown or field.n >= MIN_SAMPLE
        end
        if shown and z.hits > 0 then
            local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
            z.name, z.rate = info and info.name or "?", z.hits / z.n
            out[#out + 1] = z
        end
    end
    table.sort(out, function(a, b)
        local sureA, sureB = a.n >= SURE_SAMPLE, b.n >= SURE_SAMPLE
        if sureA ~= sureB then return sureA end
        if a.rate ~= b.rate then return a.rate > b.rate end
        return a.map < b.map
    end)
    return out
end

-- The fields of a map with enough casts, the best last (it lies on top), and its sub-zones with the item, the best first.
function spots.Fields(id, mapID)
    local fields, subs, byName = {}, {}, {}
    for key, field in pairs(fm.db.catchSpots[mapID] or {}) do
        local hits = field.items[id] or 0
        if field.n >= MIN_SAMPLE then
            fields[#fields + 1] = { key = key, x = (key % SIDE + 0.5) / SIDE, y = (math.floor(key / SIDE) + 0.5) / SIDE,
                n = field.n, hits = hits, rate = hits / field.n, sub = field.sub }
        end
        local s = byName[field.sub]
        if not s then s = { name = field.sub, n = 0, hits = 0 }; byName[field.sub] = s end
        s.n, s.hits = s.n + field.n, s.hits + hits
    end
    for _, s in pairs(byName) do
        s.rate = s.hits / s.n
        if s.n >= MIN_SAMPLE and s.hits > 0 then subs[#subs + 1] = s end
    end
    table.sort(fields, function(a, b) if a.rate ~= b.rate then return a.rate < b.rate end return a.key < b.key end)
    table.sort(subs, function(a, b) if a.rate ~= b.rate then return a.rate > b.rate end return a.name < b.name end)
    return fields, subs
end

local function Percent(rate) return (rate > 0 and rate < 0.0995 and "%.1f%%" or "%.0f%%"):format(rate * 100) end
local function Place(sub) return sub ~= "" and sub or L("(no sub-zone)") end

local picked = {} -- [item id] = the map picked for it; not saved

-- The rows of the Journal under a card: heading, choice of the zone (from two on), map, sub-zones. Empty without data.
function spots.Rows(id)
    local zones = spots.Zones(id)
    if not zones[1] then return {} end
    local zone = zones[1]
    for _, z in ipairs(zones) do
        if z.map == picked[id] then zone = z end
        z.text = z.name .. "  " .. Percent(z.rate)
        z.pick = function() picked[id] = z.map end
    end
    local fields, subs = spots.Fields(id, zone.map)
    local rows = { { head = { "Where caught", zones[2] and "" or zone.name } } }
    if zones[2] then rows[2] = { zones = zones, zone = zone, item = id } end
    rows[#rows + 1] = { map = { id = zone.map, fields = fields, rate = zone.rate } }
    for _, s in ipairs(subs) do
        rows[#rows + 1] = { name = Place(s.name), text = Percent(s.rate), fill = s.rate / subs[1].rate,
            tip = { title = Place(s.name), LF("%d catches in %d casts (%.0f%%)", s.hits, s.n, s.rate * 100) } }
    end
    return rows
end

--------------------------------------------------------------------
-- The map
--------------------------------------------------------------------

local LEGEND_H, DOT = 22, 12
local BEST, GOODISH, LESS, NEVER = { 1, 0.42, 0.17 }, { 0.95, 0.76, 0.19 }, { 0.31, 0.61, 0.88 }, { 0.54, 0.54, 0.54 }
local ROUND = "Interface/CharacterFrame/TempPortraitAlphaMask"

local function Color(field, average)
    return field.hits == 0 and NEVER or field.rate >= GOOD * average and BEST or field.rate >= average and GOODISH or LESS
end

function spots.Height(width) return math.floor(width * 2 / 3) + LEGEND_H end -- the zone maps are 3 to 2

-- one piece of the map's art; x, y, w, h in the pixels of the map, the file is fileW x fileH
local function Piece(row, file, x, y, w, h, fileW, fileH, sub)
    row.used = row.used + 1
    local t = row.pieces[row.used]
    if not t then t = row.box:CreateTexture(nil, "BACKGROUND"); row.pieces[row.used] = t end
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
    local field = dot.field
    local GameTooltip = fm.Tooltip()
    GameTooltip:SetOwner(dot, "ANCHOR_TOP")
    GameTooltip:SetText(Place(field.sub), 1, 1, 1)
    GameTooltip:AddLine(LF("%d catches in %d casts (%.0f%%)", field.hits, field.n, field.rate * 100), 0.8, 0.8, 0.8)
    GameTooltip:Show()
end

local function MakeDot(row, i)
    local dot = CreateFrame("Frame", nil, row.box)
    dot:SetSize(DOT, DOT)
    dot:SetFrameLevel(row.box:GetFrameLevel() + i)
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
    dot.color = Disc("OVERLAY", 1)
    dot:EnableMouse(true)
    dot:SetScript("OnEnter", DotTip)
    dot:SetScript("OnLeave", function() fm.HideTooltip() end)
    return dot
end

function spots.MakeMap(row)
    row.pieces, row.dots = {}, {}
    row.box = CreateFrame("Frame", nil, row)
    row.box:SetPoint("TOPLEFT")
    local shade = row.box:CreateTexture(nil, "BORDER") -- the dots stand out better
    shade:SetAllPoints()
    shade:SetColorTexture(0, 0, 0, 0.25)
    row.legend = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.legend:SetPoint("BOTTOMLEFT", 2, 5)
    row:SetScript("OnHide", function() row.art = nil end) -- what was explored meanwhile is there the next time
end

function spots.DrawMap(row, map, width)
    local height = spots.Height(width) - LEGEND_H
    row.box:SetSize(width, height)
    DrawArt(row, map.id, width)
    for i, field in ipairs(map.fields) do
        local dot = row.dots[i] or MakeDot(row, i)
        row.dots[i], dot.field = dot, field
        dot:ClearAllPoints()
        dot:SetPoint("CENTER", row.box, "TOPLEFT", field.x * width, -field.y * height)
        local c = Color(field, map.rate)
        dot.color:SetVertexColor(c[1], c[2], c[3])
        dot:SetAlpha(field.n >= SURE_SAMPLE and 1 or 0.55)
        dot:Show()
    end
    for i = #map.fields + 1, #row.dots do row.dots[i]:Hide() end
    local function Part(color, text) return ("|cff%02x%02x%02x%s|r"):format(color[1] * 255, color[2] * 255, color[3] * 255, text) end
    local parts = {}
    if GOOD * map.rate <= 1 then parts[1] = Part(BEST, LF("from %s", Percent(GOOD * map.rate))) end
    parts[#parts + 1] = Part(GOODISH, LF("from %s", Percent(map.rate)))
    parts[#parts + 1] = Part(LESS, L("less"))
    parts[#parts + 1] = Part(NEVER, L("never"))
    parts[#parts + 1] = "|cff999999" .. LF("pale: under %d casts", SURE_SAMPLE) .. "|r"
    row.legend:SetText(table.concat(parts, "   "))
end
