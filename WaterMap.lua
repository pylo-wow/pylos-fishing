-- The waters of a zone: what was caught in which of them (db.waterCatches), and their shapes on the map of
-- the journal (CatchMap.lua). A water is a pond, a lake, or a part of a
-- river or the sea with its own sub-zone (Waters.lua has the shapes).

local _, fm = ...
local L, LF = fm.L, fm.LF

local water = {}
fm.water = water

local AHEAD = 15 -- yards: the bobber lands about this far in front of you
local REACH = 60 -- yards: the water of a catch is not further away than this
local FIELD = 120 -- the same for old catches that have only their field of the map, not their place

--------------------------------------------------------------------
-- The shapes
--------------------------------------------------------------------

local SIGN = {} -- [byte] = 0 to 90; the signs from # to ~ without the backslash
for byte = 35, 126 do
    if byte ~= 92 then SIGN[byte] = byte - (byte > 92 and 36 or 35) end
end

-- reads one number after the other, and whether there are more
local function Reader(text)
    local at = 1
    return function()
        local v = SIGN[text:byte(at)]
        at = at + 1
        if v < 78 then return v end
        at = at + 1
        return 78 + (v - 78) * 91 + SIGN[text:byte(at - 1)]
    end, function() return at <= #text end
end

-- the pieces of a shape as { x, y, width, height, x, ... } in cells of the grid
local function Pieces(text)
    local Next, More = Reader(text)
    local out, y = {}, 0
    while More() do
        y = y + Next()
        local n = #out
        out[n + 1], out[n + 2], out[n + 3], out[n + 4] = Next(), y, Next(), Next()
    end
    return out
end

-- The picture of a zone (Media/waters<map>.blp) holds all its waters, each in three layers (fill, rim, glow) cut into square tiles. A
-- layer: { side of a tile on the map, number of its first tile in the picture, column, row, column, ... }.
local MAP, INNER = 1002, 30 -- pixels: the width of a zone map; what a tile shows (1 more on each side is the neighbour's)
local LAYERS = 3

local function Tiles(text, first)
    local Next = Reader(text)
    local out = {}
    for n = 1, LAYERS do
        local layer = { INNER / (Next() / 2), first }
        for k = 1, 2 * Next() do layer[k + 2] = Next() end
        out[n], first = layer, first + (#layer - 2) / 2
    end
    return out, first
end

local read = {} -- [map id] = its waters: { { map, key, name, pieces, layers, sea, fish }, ... } with cols, rows, wide, tall and
-- byKey; fish = what is known to be caught there (ZoneFish.lua), nil: not known

-- The waters of a zone map, or nil when the addon has none for it.
function water.Of(mapID)
    local raw = mapID and fm.waters[mapID]
    if not raw or read[mapID] then return raw and read[mapID] end
    local zone = { cols = raw.cols, rows = raw.rows, wide = raw.wide, tall = raw.tall, height = raw.height, byKey = {} }
    local tile = 0
    for i = 1, #raw, 3 do
        local area = math.abs(raw[i])
        local name = C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(area) or "?"
        local sub = area ~= raw.zone and name or ""
        if sub == "" then name = LF(raw[i] < 0 and "%s (sea)" or "%s (inland)", name) -- no sub-zone of its own
        elseif raw[i] < 0 and fm.areaFish[raw[i]] then name = LF("%s (coast)", C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(raw.zone) or "?") end -- several with the same fish
        local pieces = Pieces(raw[i + 1])
        -- the key in the save is its first cell, so it is found again when the shapes were made anew
        local one = { map = mapID, key = pieces[2] * raw.cols + pieces[1], name = name, sub = sub, pieces = pieces, sea = raw[i] < 0,
            fish = fm.areaFish[raw[i]] or fm.areaFish[area] or fm.areaFish[raw.zone] }
        one.layers, tile = Tiles(raw[i + 2], tile)
        zone[#zone + 1], zone.byKey[one.key] = one, one
        for _, id in ipairs(one.fish or {}) do fm.ItemName(id) end -- the game loads a name it does not know yet: there for the tooltip
    end
    read[mapID] = zone
    return zone
end

-- The water nearest to a place of the map (0 to 1), at most `reach` yards away, or nil.
function water.Near(zone, x, y, reach)
    local wide, tall = zone.wide / zone.cols, zone.tall / zone.rows
    x, y = x * zone.cols, y * zone.rows
    local best, found = reach * reach, nil
    for _, one in ipairs(zone) do
        local p = one.pieces
        for i = 1, #p, 4 do
            local dx = math.max(p[i] - x, x - p[i] - p[i + 2], 0) * wide
            local dy = math.max(p[i + 1] - y, y - p[i + 1] - p[i + 3], 0) * tall
            local far = dx * dx + dy * dy
            if far <= best and (far < best or not found) then best, found = far, one end
        end
    end
    return found
end

--------------------------------------------------------------------
-- Counting
--------------------------------------------------------------------

-- db.waterCatches[mapID][water key] = { items = { [id] = how many were caught }, pool, open = { [id] = of these } }
local function Add(all, key, into, id, qty)
    local c = all[key]
    if not c then c = { items = {}, pool = {}, open = {} }; all[key] = c end
    c[into][id] = (c[into][id] or 0) + qty
end

-- What was caught on a map, begun with the catches the collection has already: each belongs to the water next to its place.
local function Saved(mapID, zone)
    local all = fm.db.waterCatches[mapID]
    if all then return all end
    all = {}
    fm.db.waterCatches[mapID] = all
    for _, place in ipairs(fm.spots.Places(mapID)) do
        local one = water.Near(zone, place.x, place.y, place.field.at and REACH or FIELD)
        for _, into in ipairs(one and { "items", "pool", "open" } or {}) do
            for id, qty in pairs(place.field[into] or {}) do Add(all, one.key, into, id, qty) end
        end
    end
    return all
end

-- A catch (Stats.lua, Pools.lua through CatchMap.lua, before it counts there). into: "items", then "pool" or "open".
function water.Count(ctx, into)
    local zone = water.Of(ctx.map)
    if not (zone and ctx.x and ctx.y) or (ctx.x == 0 and ctx.y == 0) then return end
    local all = Saved(ctx.map, zone)
    local x, y = ctx.x, ctx.y
    if ctx.facing then -- 0 is north, a quarter turn is west
        x, y = x - math.sin(ctx.facing) * AHEAD / zone.wide, y - math.cos(ctx.facing) * AHEAD / zone.tall
    end
    local one = water.Near(zone, x, y, REACH)
    for _, item in ipairs(one and ctx.items or {}) do
        if fm.spots.HasCard(item.id) then Add(all, one.key, into, item.id, item.qty) end
    end
end

local function Sum(items)
    local n = 0
    for _, qty in pairs(items) do n = n + qty end
    return n
end

-- The waters of a map with catches, the most first: { { one = the water, n, items, pool, open }, ... }.
function water.Fished(mapID)
    local zone, by, out = water.Of(mapID), {}, {}
    if not zone then return out end
    for key, c in pairs(Saved(mapID, zone)) do
        local one = zone.byKey[key]
            or water.Near(zone, (key % zone.cols + 0.5) / zone.cols, (math.floor(key / zone.cols) + 0.5) / zone.rows, REACH)
        if one then
            for _, into in ipairs({ "items", "pool", "open" }) do
                for id, qty in pairs(c[into]) do Add(by, one, into, id, qty) end
            end
        end
    end
    for one, c in pairs(by) do
        c.one, c.n = one, Sum(c.items)
        if c.n > 0 then out[#out + 1] = c end
    end
    table.sort(out, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.one.key < b.one.key end)
    return out
end

--------------------------------------------------------------------
-- The map (drawn on the one of CatchMap.lua) and the water under the mouse
--------------------------------------------------------------------

-- the colours of fill, rim and glow
local LIT = { { 0.27, 0.6, 1, 0.4 }, { 0.65, 0.84, 1, 0.65 } } -- with a fish chosen: where it is caught
local EMPTY = { { 0.85, 0.93, 1, 0.12 }, { 0.85, 0.93, 1, 0.3 } } -- the others: faint
local POINTED = { { 1, 0.8, 0.24, 0.5 }, { 1, 0.94, 0.67, 0.95 }, { 1, 0.8, 0.24, 0.9 } }
local TILE, SHEET = 32, 1024 -- pixels: a tile in the picture, the width of the picture
local EDGE = 3 -- pixels beside a water that still count, a pond is small

local pointed -- the water under the mouse
local picked, pickedOn -- the water or the pools (a cluster of PoolMap.lua) whose tooltip is open, and the map it was clicked on
local maps = {} -- [row of CatchMap.lua] = true: the maps that show waters

-- the tiles of one layer of a water, put on the map: { from, to } in row.waterTiles
local function Lay(row, one, n)
    local layer, k = one.layers[n], row.waterWidth / MAP
    local side, tall = layer[1] * k, water.Of(one.map).height
    local from = row.waterUsed + 1
    for i = 3, #layer, 2 do
        row.waterUsed = row.waterUsed + 1
        local t = row.waterTiles[row.waterUsed]
        if not t then
            t = row.canvas:CreateTexture(nil, "ARTWORK")
            t:SetSnapToPixelGrid(false) -- no seams between the tiles
            t:SetTexelSnappingBias(0)
            row.waterTiles[row.waterUsed] = t
        end
        local tile = layer[2] + (i - 3) / 2
        local x, y = tile % (SHEET / TILE) * TILE, math.floor(tile / (SHEET / TILE)) * TILE
        t:SetTexture("Interface/AddOns/PylosFishing/Media/waters" .. one.map .. ".blp")
        t:SetTexCoord((x + 1) / SHEET, (x + 1 + INNER) / SHEET, (y + 1) / tall, (y + 1 + INNER) / tall)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", layer[i] * side, -layer[i + 1] * side)
        t:SetSize(side, side)
    end
    return { from, row.waterUsed }
end

-- colours a water: golden under the mouse and while its tooltip is open, else blue, or faint without the chosen fish
local function Paint(row, one)
    local gold = one == pointed or one == picked
    local colors = gold and POINTED or row.waterLit[one] and LIT or EMPTY
    local at = row.waterAt[one] or {}
    row.waterAt[one] = at
    for n = 1, LAYERS do
        local color = colors[n]
        if color and not at[n] then at[n] = Lay(row, one, n) end
        local part = at[n] or { 1, 0 } -- not laid: none
        for i = part[1], part[2] do
            local t = row.waterTiles[i]
            if color then
                t:SetVertexColor(unpack(color))
                t:SetDrawLayer(gold and "OVERLAY" or "ARTWORK", n % LAYERS) -- the glow lies lowest, the rim on top
            end
            t:SetShown(color and true or false)
        end
    end
end

-- Whether a water is drawn near this place: far out the sea fades away (the picture has no tiles there).
local function Drawn(one, x, y)
    local layer = one.layers[1]
    local column, line = math.floor(x * MAP / layer[1]), math.floor(y * MAP * 2 / 3 / layer[1])
    for i = 3, #layer, 2 do
        if layer[i] == column and layer[i + 1] == line then return true end
    end
    return false
end

local function Repaint(before, one)
    for row in pairs(maps) do
        if before and before.map == row.map.id then Paint(row, before) end
        if one and one.map == row.map.id then Paint(row, one) end
    end
end

-- Marks a water on the map (nil: none).
function water.Point(one)
    if one == pointed then return end
    local before = pointed
    pointed = one
    Repaint(before, one)
end

local function Item(id)
    return ("|T%s:16:16|t %s"):format(fm.ItemIcon(id) or "Interface/Icons/INV_Misc_QuestionMark", fm.ItemName(id) or "?")
end

-- Your own catches count only in the waters nothing is known of (the new zones): elsewhere the list of the water says it all.
function water.Own(fished)
    local out = {}
    for _, c in ipairs(fished) do if not (c.one.fish and c.one.fish[1]) then out[#out + 1] = c end end
    return out
end

function water.Tip(owner, anchor, one, mapID, tip)
    local GameTooltip = tip or fm.Tooltip()
    GameTooltip:SetOwner(owner, anchor)
    GameTooltip:SetText(one.name, 1, 1, 1)
    local needs = fm.SkillTile(mapID, one.sub) -- { "130 / 225", label, colour by your skill }
    if needs[1] ~= "-" then GameTooltip:AddDoubleLine(L(needs[2]), (needs[3] or "") .. needs[1], 0.8, 0.8, 0.8, 1, 1, 1) end
    local c
    for _, f in ipairs(water.Own(water.Fished(mapID))) do if f.one == one then c = f end end
    if not c then
        local known = one.fish and one.fish[1]
        GameTooltip:AddLine(L(known and "Can be caught here:" or "no data"), known and 1 or 0.6, known and 0.82 or 0.6, known and 0 or 0.6)
        for _, id in ipairs(one.fish or {}) do GameTooltip:AddLine(Item(id), 1, 1, 1) end
        GameTooltip:Show()
        return
    end
    GameTooltip:AddLine(LF("%d caught", c.n), 0.8, 0.8, 0.8)
    local list = {}
    for id, n in pairs(c.items) do if not fm.data.TROPHY[id] then list[#list + 1] = { id = id, n = n } end end
    table.sort(list, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.id < b.id end)
    for _, item in ipairs(list) do
        GameTooltip:AddDoubleLine(Item(item.id), ("%.0f%%"):format(math.max(1, item.n / c.n * 100)), 1, 1, 1, 1, 0.82, 0)
    end
    fm.spots.TipWater(GameTooltip, Sum(c.pool), Sum(c.open))
    GameTooltip:Show()
end

local function Under(row, x, y) -- the water at this place of the map
    local zone = water.Of(row.map.id)
    local one = water.Near(zone, x, y, EDGE / row.waterWidth * zone.wide)
    if one and one.sea and not Drawn(one, x, y) then return nil end
    return one
end

-- marks the water under the mouse; runs only while the mouse is on the map
local function Follow(row)
    local x, y = fm.spots.Cursor(row)
    if x == row.mouseX and y == row.mouseY then return end
    row.mouseX, row.mouseY = x, y
    water.Point(Under(row, x, y))
end

-- The tooltip of a water or of pools stays open where it was clicked, one at a time. pin: the icon of the pools.
local pickTip
local function Pick(row, one, pin)
    local before, beforeOn = picked, pickedOn
    picked, pickedOn = one, one and row
    Repaint(before and before.layers and before, one and one.layers and one)
    if beforeOn then fm.LightPools(beforeOn) end
    fm.LightPools(row)
    if not one then
        if pickTip then pickTip:Hide() end
        return
    end
    if not pickTip then
        pickTip = CreateFrame("GameTooltip", "PylosFishingWaterTooltip", fm.Root(), "GameTooltipTemplate")
        pickTip:SetFrameStrata("TOOLTIP")
    end
    if pin then pin.Tip(pickTip) else water.Tip(row.box, "ANCHOR_NONE", one, row.map.id, pickTip) end
    local x, y = GetCursorPosition()
    local scale = pickTip:GetEffectiveScale()
    pickTip:ClearAllPoints()
    pickTip:SetPoint("BOTTOMLEFT", fm.Root(), "BOTTOMLEFT", x / scale + 12, y / scale + 4)
end

-- A click on the map: opens the tooltip of the pools or the water there; on the same again, or beside them, closes it.
function water.Click(row)
    local pin = row.poolOver
    local one = pin and pin.cluster
    if not one and row.waterShows then one = Under(row, fm.spots.Cursor(row)) end
    if one == picked then one = nil end
    if one or picked then Pick(row, one, pin) end
end

function water.Picked() return picked end

-- The pools of this map are drawn anew: the open tooltip stays if they still stand together at the same place.
function water.Keep(row, clusters)
    if not picked or picked.layers or pickedOn ~= row then return end
    for _, c in ipairs(clusters) do
        if c.x == picked.x and c.y == picked.y and c.count == picked.count then picked = c return end
    end
    water.Close(row)
end

function water.Close(row) -- the tooltip opened on this map
    if picked and pickedOn == row then Pick(row, nil) end
end

-- The waters to colour: all, with a fish chosen those it is known for, or was caught in where nothing is known.
local function Lit(map, fished)
    local out = {}
    for _, one in ipairs(water.Of(map.id) or {}) do
        if not map.item then out[one] = true end
        for _, id in ipairs(one.fish or {}) do if id == map.item then out[one] = true end end
    end
    for _, c in ipairs(water.Own(fished)) do if c.items[map.item] then out[c.one] = true end end
    return out
end

-- Draws the waters of the map into its canvas, `width` wide; fished: water.Fished, nil takes them off the row.
function water.Draw(row, fished, width)
    if picked and picked.layers and (not fished or picked.map ~= row.map.id) then water.Close(row) end
    if not row.waterTiles then
        if not fished then return end
        row.waterTiles = {}
        row.watch = CreateFrame("Frame", nil, row.box)
        row.watch:SetScript("OnUpdate", function() Follow(row) end)
        row.box:SetScript("OnEnter", function() row.mouseX = nil; row.watch:SetShown(row.waterShows ~= nil) end)
        row.box:SetScript("OnLeave", function()
            row.watch:Hide()
            if row.waterShows then water.Point(nil) end
        end)
        row.watch:Hide()
    end
    local shows, lit
    if fished then
        shows, lit = { row.map.id, width }, Lit(row.map, fished)
        for _, one in ipairs(water.Of(row.map.id)) do if lit[one] then shows[#shows + 1] = one.key end end
        shows = table.concat(shows, ":")
    end
    if shows == row.waterShows then return end
    row.waterShows, row.waterUsed, row.waterAt, row.waterLit, row.waterWidth = shows, 0, {}, lit, width
    for _, t in ipairs(row.waterTiles) do t:Hide() end
    maps[row] = fished and true or nil
    if not fished then row.watch:Hide() return end
    for _, one in ipairs(water.Of(row.map.id)) do Paint(row, one) end
end
