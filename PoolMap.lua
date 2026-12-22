-- Saved pool spots on the world map and the minimap.
-- One icon (a fishing pool) per place with known pool spots on the shown map, own frames on the map canvas (no map
-- data provider: Blizzard's pin classes taint in Forever). Schools share their places, so the tooltip lists every pool
-- seen there with its catches and visits. A round button in the map's top left column opens a small panel with
-- sliders for the icon size and opacity on both maps. The minimap shows the places of the zone you are in that lie inside its circle.

local _, fm = ...
local L, LF = fm.L, fm.LF

local MIN_SIZE, MAX_SIZE, MIN_OPACITY = 12, 48, 10 -- as in Options.lua
local CLUSTER_YARDS = 15 -- spots of different pools this close are one icon: schools share their places
local layer, pins, hooked, button, panel = nil, {}, false, nil, nil

-- The spots of a map as icons: { x, y, pools = { [name] = { n = catches, visits } }, names = sorted names }.
local function Clusters(mapID)
    local w, h = nil, nil
    if fm.MapYards then w, h = fm.MapYards(mapID) end -- map size in yards; unknown: 1000
    if not w then w, h = 1000, 1000 end
    local out = {}
    for _, spot in ipairs(fm.db.poolSpots and fm.db.poolSpots[mapID] or {}) do
        if spot.name and fm.IsPoolName and fm.IsPoolName(spot.name) then
            local c
            for _, other in ipairs(out) do
                local dx, dy = (other.x - spot.x) * w, (other.y - spot.y) * h
                if dx * dx + dy * dy <= CLUSTER_YARDS * CLUSTER_YARDS then c = other; break end
            end
            if not c then c = { x = spot.x, y = spot.y, pools = {}, names = {} }; out[#out + 1] = c end
            local p = c.pools[spot.name]
            if not p then p = { n = 0, visits = 0 }; c.pools[spot.name] = p; c.names[#c.names + 1] = spot.name end
            p.n, p.visits = p.n + (spot.n or 0), p.visits + (spot.visits or 0)
        end
    end
    for _, c in ipairs(out) do
        table.sort(c.names, function(p, q)
            if c.pools[p].n ~= c.pools[q].n then return c.pools[p].n > c.pools[q].n end
            return p < q
        end)
    end
    return out
end

local function Pin(parent)
    local pin = CreateFrame("Button", nil, parent)
    pin:SetFrameLevel(parent:GetFrameLevel() + 5)
    -- one round picture of its own (Media/pool.tga, made by tools/make_pool_icon.lua): gold
    -- fish and rim on a night blue disc, readable down to 12 px; the rim is part of the picture
    pin.icon = pin:CreateTexture(nil, "ARTWORK")
    pin.icon:SetAllPoints()
    pin.icon:SetTexture("Interface/AddOns/PylosFishing/Media/pool.tga")
    pin.glow = pin:CreateTexture(nil, "OVERLAY") -- the same disc, added on top while the mouse is over it
    pin.glow:SetAllPoints()
    pin.glow:SetTexture("Interface/AddOns/PylosFishing/Media/pool.tga")
    pin.glow:SetBlendMode("ADD")
    pin.glow:SetAlpha(0.35)
    pin.glow:Hide()
    pin:SetScript("OnEnter", function(self)
        self.glow:Show()
        local c = self.cluster
        if not c then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L("Fishing pool"), 1, 0.82, 0)
        for _, name in ipairs(c.names) do
            local p = c.pools[name]
            GameTooltip:AddLine(LF("%s: %d catches, fished %d times", name, p.n, p.visits), 1, 1, 1)
        end
        GameTooltip:Show()
    end)
    pin:SetScript("OnLeave", function(self) self.glow:Hide(); GameTooltip:Hide() end)
    pin:SetScript("OnHide", function(self) self.glow:Hide() end)
    return pin
end

local BuildButton
local function Update()
    local map = WorldMapFrame
    local canvas = map and map.ScrollContainer and map.ScrollContainer.Child
    if not (canvas and map:IsShown() and fm.db) then return end
    if not layer then
        layer = CreateFrame("Frame", nil, canvas)
        layer:SetAllPoints(canvas)
        layer:SetFrameLevel(canvas:GetFrameLevel() + 200)
        layer:SetFrameStrata("DIALOG") -- above the map's own overlays and pins (a frame level only ranks inside its strata)
        pcall(layer.SetIgnoreParentAlpha, layer, true) -- the map fades its own layers: the pins stay solid
    end
    local size = fm.db.poolMapSize
    local alpha = fm.db.poolMapOpacity / 100
    local clusters = Clusters(map:GetMapID() or 0)
    local w, h = canvas:GetWidth(), canvas:GetHeight()
    local k = 1 / math.max(canvas:GetScale() or 1, 0.05) -- the canvas scale is divided out: zooming keeps the size
    local used = 0
    for _, c in ipairs(clusters) do
        used = used + 1
        local pin = pins[used] or Pin(layer)
        pins[used] = pin
        pin.cluster = c
        pin:SetSize(size, size)
        pin:SetAlpha(alpha)
        pin:ClearAllPoints()
        pin:SetScale(k)
        pin:SetPoint("CENTER", layer, "TOPLEFT", c.x * w / k, -c.y * h / k)
        pin:Show()
    end
    for i = used + 1, #pins do pins[i]:Hide() end
end

--------------------------------------------------------------------
-- The minimap
--------------------------------------------------------------------

local MINI_MIN, MINI_MAX = 8, 32
local MINI_STEP = 0.05  -- seconds between two placings ...
local MINI_REST = 0.5   -- ... and while none is in sight
local MINI_READ = 10    -- seconds between two readings of the spots, for new numbers in the tooltip
local MINI_EDGE = 0.9   -- of the radius: further out an icon would lie on the frame
local mini, near = nil, {}
local places, placesOf, placesCount, placesAt = {}, nil, 0, 0 -- the icons of the zone: map, saved spots, when read

local function MiniPlaces(mapID)
    local spots = fm.db.poolSpots and fm.db.poolSpots[mapID]
    local count, now = spots and #spots or 0, GetTime()
    if mapID ~= placesOf or count ~= placesCount or now - placesAt > MINI_READ then
        places, placesOf, placesCount, placesAt = count > 0 and Clusters(mapID) or {}, mapID, count, now
    end
    return places
end

local function UpdateMini() -- true while an icon is in sight
    local any = false
    local mapID = fm.Whereabouts()
    local list = mapID and MiniPlaces(mapID) or {}
    local x, y, w, h, radius
    if #list > 0 then
        x, y = fm.MapPosition(mapID)
        w, h = fm.MapYards(mapID)
        radius = C_Minimap and C_Minimap.GetViewRadius and C_Minimap.GetViewRadius()
    end
    local facing = 0
    if fm.GetCVar("rotateMinimap") == "1" then facing = fm.Facing() end
    if not (x and y and w and radius and radius > 0 and facing) then list = {} end -- no position in instances
    local square = GetMinimapShape and GetMinimapShape() == "SQUARE" -- set by addons that change the minimap
    local sin, cos = math.sin(facing or 0), math.cos(facing or 0)
    local halfW, halfH = Minimap:GetWidth() / 2, Minimap:GetHeight() / 2
    local size, alpha = fm.db.poolMiniSize, fm.db.poolMiniOpacity / 100
    for i = 1, math.max(#list, #near) do -- an icon keeps its place while it is in sight, so its tooltip stays
        local c, pin = list[i], near[i]
        local right, up, inside = 0, 0, false
        if c then
            local east, north = (c.x - x) * w, (y - c.y) * h
            right, up = (east * cos + north * sin) / radius, (north * cos - east * sin) / radius
            inside = (square and math.max(math.abs(right), math.abs(up)) or math.sqrt(right * right + up * up)) <= MINI_EDGE
        end
        if inside then
            if not pin then
                pin = Pin(mini)
                if pin.SetMouseClickEnabled then pin:SetMouseClickEnabled(false) end -- a click still pings the minimap
            end
            pin.cluster = c
            pin:SetSize(size, size)
            pin:SetAlpha(alpha)
            pin:ClearAllPoints()
            pin:SetPoint("CENTER", Minimap, "CENTER", right * halfW, up * halfH)
        end
        if pin then pin:SetShown(inside) end
        near[i] = pin or false
        any = any or inside
    end
    return any
end

-- The options of the group "Pools".
fm.poolMap = {}
function fm.poolMap.Refresh()
    if not mini then
        if not Minimap then return end
        mini = CreateFrame("Frame", nil, Minimap)
        mini:SetAllPoints(Minimap)
        mini:SetFrameLevel(Minimap:GetFrameLevel() + 1)
        local since, step = 0, MINI_STEP
        mini:SetScript("OnUpdate", function(_, elapsed)
            since = since + elapsed
            if since < step then return end
            since = 0
            step = UpdateMini() and MINI_STEP or MINI_REST
        end)
    end
    mini:SetShown(fm.db.poolMinimap ~= false)
    Update()
end

-- A slider with a label and its value; stores a whole number in fm.db[key].
local function Slider(parent, y, label, key, min, max, unit)
    local text = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    text:SetPoint("TOPLEFT", 12, y)
    text:SetText(L(label))
    local shown = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    shown:SetPoint("TOPRIGHT", -12, y)
    local slider = CreateFrame("Slider", nil, parent)
    slider:SetSize(176, 16)
    slider:SetPoint("TOPLEFT", 12, y - 16)
    slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(min, max)
    slider:SetValueStep(1)
    if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
    local bar = slider:CreateTexture(nil, "BACKGROUND")
    bar:SetColorTexture(1, 1, 1, 0.18)
    bar:SetHeight(4)
    bar:SetPoint("LEFT"); bar:SetPoint("RIGHT")
    slider:SetThumbTexture("Interface/Buttons/WHITE8x8")
    local thumb = slider:GetThumbTexture()
    if thumb then thumb:SetSize(8, 16); thumb:SetVertexColor(1, 0.82, 0) end
    slider:SetScript("OnValueChanged", function(_, value, byUser)
        value = math.floor(value + 0.5)
        shown:SetText(value .. unit)
        if byUser and fm.db[key] ~= value then fm.db[key] = value; Update() end
    end)
    slider:EnableMouseWheel(true)
    slider:SetScript("OnMouseWheel", function(self, delta)
        local value = math.max(min, math.min(max, fm.db[key] + delta * (max > 60 and 5 or 1)))
        fm.db[key] = value
        self:SetValue(value)
        Update()
    end)
    slider.refresh = function() slider:SetValue(fm.db[key]) end
    return slider
end

local function BuildPanel()
    panel = CreateFrame("Frame", nil, WorldMapFrame, BackdropTemplateMixin and "BackdropTemplate" or nil)
    panel:SetSize(200, 220)
    panel:SetFrameStrata("FULLSCREEN_DIALOG")
    panel:EnableMouse(true)
    panel:SetPoint("TOPLEFT", button, "TOPRIGHT", 10, 0)
    if fm.ApplyWindowStyle then fm.ApplyWindowStyle(panel) end
    for y, title in pairs({ [-12] = "World map", [-114] = "Minimap" }) do
        local head = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        head:SetPoint("TOPLEFT", 12, y)
        head:SetText(L(title))
    end
    panel.sliders = { -- the minimap follows by itself, it is placed all the time
        Slider(panel, -32, "Icon size", "poolMapSize", MIN_SIZE, MAX_SIZE, " px"),
        Slider(panel, -70, "Opacity", "poolMapOpacity", MIN_OPACITY, 100, "%"),
        Slider(panel, -134, "Icon size", "poolMiniSize", MINI_MIN, MINI_MAX, " px"),
        Slider(panel, -172, "Opacity", "poolMiniOpacity", MIN_OPACITY, 100, "%"),
    }
    panel:SetScript("OnShow", function() for _, s in ipairs(panel.sliders) do s.refresh() end end)
    panel:Hide()
end

-- The round button in the column at the map's top left (the pin button, Questie's buttons): through the
-- Krowi_WorldMapButtons library that Questie and GatherLite carry, which stacks them one under the other and adds ours
-- below the last; without the library our own button under the corner. Look of the Minimap tracking buttons, as GatherLite's.
function BuildButton()
    local map = WorldMapFrame
    local stack = LibStub and LibStub("Krowi_WorldMapButtons-1.4", true)
    local ok, made = pcall(function()
        if stack and stack.Add then return stack:Add(nil, "BUTTON") end
        local own = CreateFrame("Button", nil, map)
        own:SetPoint("TOPLEFT", map.ScrollContainer or map, "TOPLEFT", 3, -32)
        own.fallback = true
        return own
    end)
    if not ok then return end
    button = made
    button.Refresh = button.Refresh or function() end -- the library calls it on every map change
    button:SetSize(32, 32)
    button:SetFrameLevel(map:GetFrameLevel() + 20)
    button:RegisterForClicks("LeftButtonUp")
    button:SetHighlightTexture(136477) -- Interface\Minimap\UI-Minimap-ZoomButton-Highlight
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetTexture(136430) -- Interface\Minimap\MiniMap-TrackingBorder
    border:SetPoint("TOPLEFT")
    local ground = button:CreateTexture(nil, "BACKGROUND")
    ground:SetSize(20, 20)
    ground:SetTexture(136467) -- Interface\Minimap\UI-Minimap-Background
    ground:SetPoint("TOPLEFT", 7, -5)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(17, 17)
    icon:SetTexture("Interface/Icons/Trade_Fishing")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetPoint("TOPLEFT", 7, -6)
    button:SetScript("OnClick", function()
        if not panel then BuildPanel() end
        panel:SetShown(not panel:IsShown())
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Pylos Fishing", 1, 0.82, 0)
        GameTooltip:AddLine(L("Pool icons: size and opacity"), 1, 1, 1)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function Hook()
    if hooked or not WorldMapFrame then return end
    hooked = true
    pcall(hooksecurefunc, WorldMapFrame, "OnMapChanged", Update)
    pcall(hooksecurefunc, WorldMapFrame, "OnCanvasScaleChanged", Update) -- zoom: keep the pins the same size
    WorldMapFrame:HookScript("OnShow", Update)
    BuildButton()
end

fm.OnLogin(Hook)
fm.OnLogin(fm.poolMap.Refresh)
fm.On("ADDON_LOADED", function(name) if name == "Blizzard_WorldMap" then Hook() end end) -- load on demand
