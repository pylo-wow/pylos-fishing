-- The look all windows share, and the tooltip they use.
local _, fm = ...

-- immersion mode hides UIParent and with it the game's tooltip: the addon's windows use
-- one of their own then
local ownTip
function fm.Tooltip()
    if not fm.zenActive then return GameTooltip end
    if not ownTip then
        ownTip = CreateFrame("GameTooltip", "PylosFishingTooltip", fm.Root(), "GameTooltipTemplate")
        ownTip:SetFrameStrata("TOOLTIP")
    end
    return ownTip
end

function fm.HideTooltip()
    GameTooltip:Hide()
    if ownTip then ownTip:Hide() end
end

-- Shows a tooltip at `owner`: lines = { title, { text, r, g, b, wrap, right text }, ... }; a string line is white.
function fm.ShowTip(owner, anchor, lines)
    local GameTooltip = fm.Tooltip()
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
    GameTooltip:SetText(fm.L(lines[1]), 1, 1, 1)
    for i = 2, #lines do
        local line = lines[i]
        if type(line) == "string" then line = { line, 1, 1, 1 } end
        if line[6] then -- a text at the right
            GameTooltip:AddDoubleLine(fm.L(line[1]), line[6], line[2] or 1, line[3] or 1, line[4] or 1, 1, 1, 1)
        else
            GameTooltip:AddLine(fm.L(line[1]), line[2] or 1, line[3] or 1, line[4] or 1, line[5])
        end
    end
    GameTooltip:Show()
end

-- Themes (three options: db.theme for the fish window and all small windows, db.themeCast, db.themeJournal): what is behind the content of every window. "blizzard": the stone and the dark art of
-- the game's own windows. "glass": the same frames, behind them only a dark, slightly see-through ground. Every window
-- gets its background from one of the three functions below, so a new one follows the theme by itself.
fm.THEMES = { { "blizzard", "Blizzard" }, { "glass", "Blizzard Glass" } }
local GLASS = { 0.04, 0.04, 0.05, 0.75 }
local grounds = {} -- { field of the option, art = { textures of "blizzard" }, glass = texture }

local function Paint(ground)
    local glass = fm.db ~= nil and fm.db[ground.field] == "glass"
    for _, tex in ipairs(ground.art) do tex:SetShown(not glass) end
    ground.glass:SetShown(glass)
end

function fm.ApplyTheme()
    for _, ground in ipairs(grounds) do Paint(ground) end
end

-- `art` lies between these offsets from the corners of `f`; so does the glass that takes its place
local function Themed(f, field, art, left, top, right, bottom)
    local glass = f:CreateTexture(nil, "BACKGROUND", nil, -5)
    glass:SetColorTexture(unpack(GLASS))
    glass:SetPoint("TOPLEFT", left, top)
    glass:SetPoint("BOTTOMRIGHT", right, bottom)
    grounds[#grounds + 1] = { field = field or "theme", art = art, glass = glass }
    Paint(grounds[#grounds])
end

-- One look for all windows, the one of the other Pylos addons: darkened stone background and the game's bronze
-- "Dialog" frame (not the silver dialog border). The look is a frame (`f.fmBox`) just outside `f` (`outset` px, 6 by
-- default) and one level below it, so the layout of `f` stays as it is; dressed on its first show. Returns the box.
local WINDOW_BG_ALPHA = 0.8 -- the stone is a little see-through
function fm.ApplyWindowStyle(f, outset)
    if f.fmBox then return f.fmBox end
    outset = outset or 6
    local box = CreateFrame("Frame", nil, f)
    box:SetPoint("TOPLEFT", f, "TOPLEFT", -outset, outset)
    box:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", outset, -outset)
    box:SetFrameLevel(math.max(f:GetFrameLevel() - 1, 0))
    box.bg = box:CreateTexture(nil, "BACKGROUND")
    box.bg:SetPoint("TOPLEFT", 4, -4)
    box.bg:SetPoint("BOTTOMRIGHT", -4, 4)
    Themed(box, nil, { box.bg }, 4, -4, -4, 4)
    local function Dress()
        if box.dressed then return end
        box.dressed = true
        box.bg:SetTexture("Interface/FrameGeneral/UI-Background-Rock", "REPEAT", "REPEAT")
        box.bg:SetHorizTile(true)
        box.bg:SetVertTile(true)
        box.bg:SetVertexColor(0.55, 0.55, 0.55)
        box.bg:SetAlpha(WINDOW_BG_ALPHA)
        NineSliceUtil.ApplyLayoutByName(box, "Dialog")
        if box.Center then box.Center:SetAlpha(WINDOW_BG_ALPHA) end
    end
    box:SetScript("OnShow", Dress)
    if box:IsVisible() then Dress() end
    f.fmBox = box
    return box
end

-- size of the fish window and the cast timer, 0.6 to 1.5 as the player sees it; the real scale is 90% of that
-- (what used to look right at 90% is the new 100%). Saved positions are in
-- UIParent units, so a window keeps its corner when the size changes (SetPoint offsets count in the frame's own scale).
function fm.WindowScale() return 0.9 * math.max(0.6, math.min(1.5, (fm.db and fm.db.windowScale or 100) / 100)) end

-- the look of the game's Skills window, shared by the fish window and the journal:
-- its dark background on a portrait frame (without the streaks under the title)
function fm.SkillsBackground(frame, field, plain) -- plain: without a portrait the left bar stands 5 px further in
    local left = plain and 7 or 2
    if frame.TopTileStreaks then frame.TopTileStreaks:Hide() end
    local bg = frame:CreateTexture(nil, "BACKGROUND", nil, -5)
    bg:SetAtlas("UI-Character-Info-General-BG")
    bg:SetPoint("TOPLEFT", left, -21)
    if plain and frame.Bg then frame.Bg:SetPoint("TOPLEFT", left, -21) end
    bg:SetPoint("BOTTOMRIGHT", -2, 2)
    Themed(frame, field, { bg, frame.Bg }, left, -21, -2, 2) -- Bg: the template's stone, under the art
    return bg
end

-- The look of the fish window for a window without a title (the cast bar, Meter.lua, the camping window, Camping.lua): the same frame
-- layout as the fish window, so a frame with the same left and right edge has its bars exactly under those of the fish
-- window. The upper edge is the lower one turned over, as the game's own has the title bar in it; the corners keep the
-- CORNER px at the bend, the rest of them is side bar and would overlap on a low page. The metal is a frame of its own at
-- `level`, so what docks to the page (the tabs) ends under its edge as it does at the fish window. The bars take 5 px of
-- `f` on every side. Returns the metal.
local CORNER = 30
function fm.ApplyPanelStyle(f, level, field)
    local metal = CreateFrame("Frame", nil, f)
    metal:SetAllPoints()
    metal:SetFrameLevel(level)
    NineSliceUtil.ApplyLayoutByName(metal, "PortraitFrameTemplate")
    for _, side in ipairs({ "Left", "Right" }) do
        local atlas = "UI-Frame-Metal-CornerBottom" .. side
        for _, edge in ipairs({ "Top", "Bottom" }) do
            local tex = metal[edge .. side .. "Corner"]
            tex:SetTexCoord(0, 1, 0, 1)
            tex:SetAtlas(atlas, true) -- the whole corner: its own size
            local w, h = tex:GetSize()
            local from = 1 - CORNER / h
            if edge == "Top" then tex:SetTexCoord(0, 1, 1, from) else tex:SetTexCoord(0, 1, from, 1) end
            tex:SetAtlas(atlas)
            tex:SetSize(w, CORNER)
        end
    end
    -- as far out as the lower corners. Their offsets are read, not written here: Forever changes those of the standard
    -- layout (Blizzard_SharedXML/Camelot/NineSliceLayoutOverrides.lua)
    for _, side in ipairs({ "Left", "Right" }) do
        local _, _, _, x, y = metal["Bottom" .. side .. "Corner"]:GetPoint(1)
        metal["Top" .. side .. "Corner"]:SetPoint("TOP" .. side:upper(), x, -y)
    end
    metal.TopEdge:SetTexCoord(0, 1, 1, 0)
    metal.TopEdge:SetAtlas("_UI-Frame-Metal-EdgeBottom", true)
    local bg = f:CreateTexture(nil, "BACKGROUND", nil, -5)
    bg:SetAtlas("UI-Character-Info-General-BG")
    bg:SetPoint("TOPLEFT", 2, -2) -- to the middle of the bars
    bg:SetPoint("BOTTOMRIGHT", -2, 2)
    Themed(f, field, { bg }, 2, -2, -2, 2)
    return metal
end

-- Frame art folded lower than its corners (Panel.lua, ExtraWindow.lua): the corners reach past each other and the side bars
-- stick out, so the corners are cut: the top ones keep `topKeep` pixels, the bottom ones their lowest `bottomKeep`; they
-- overlap a little, the top ones are drawn over the bottom ones, the side edges hide. Unfolded: the art as it was.
local function CutCorner(tex, top, h)
    tex.pfAtlas = tex.pfAtlas or tex:GetAtlas()
    if not tex.pfAtlas then return end
    tex:SetTexCoord(0, 1, 0, 1)
    tex:SetAtlas(tex.pfAtlas, true) -- the whole corner: its own size
    local w, full = tex:GetWidth(), tex:GetHeight()
    if not (w and full and full > h) then return end
    local part = h / full
    if top then tex:SetTexCoord(0, 1, 0, part) else tex:SetTexCoord(0, 1, 1 - part, 1) end
    tex:SetAtlas(tex.pfAtlas)
    tex:SetSize(w, h)
end

function fm.FoldCorners(frame, folding, topKeep, bottomKeep)
    local nine = frame.NineSlice
    if type(nine) ~= "table" then return end
    for _, key in ipairs({ "LeftEdge", "RightEdge" }) do
        if nine[key] then nine[key]:SetShown(not folding) end
    end
    for _, key in ipairs({ "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner" }) do
        local tex = nine[key]
        if tex then
            local top = key:find("^Top") ~= nil
            if top then
                tex.pfLayer = tex.pfLayer or { tex:GetDrawLayer() }
                local layer, sub = tex.pfLayer[1], tex.pfLayer[2] or 0
                if layer then tex:SetDrawLayer(layer, folding and math.min(7, sub + 1) or sub) end
            end
            if folding then
                CutCorner(tex, top, top and topKeep or bottomKeep)
            elseif tex.pfAtlas then
                tex:SetTexCoord(0, 1, 0, 1)
                tex:SetAtlas(tex.pfAtlas, true)
            end
        end
    end
end

-- The bar art of SkillsHeaderTemplate has a fixed width: stretched to the row's own.
function fm.StretchArt(header, keep)
    for _, region in ipairs({ header:GetRegions() }) do
        if region ~= header.Name and region ~= header.StateIcon and region ~= keep
            and region.GetObjectType and region:GetObjectType() == "Texture" then
            region:ClearAllPoints()
            region:SetAllPoints(header)
        end
    end
end

-- A dialog frame in the common look: named, clamped to the screen, closes with Esc (rank: Window.lua).
function fm.NewDialog(name, rank)
    local dialog = CreateFrame("Frame", name, fm.Root(), -- stays visible in immersion mode
         BackdropTemplateMixin and "BackdropTemplate" or nil)
    dialog:SetFrameStrata("FULLSCREEN_DIALOG"); dialog:SetClampedToScreen(true); dialog:EnableMouse(true)
    fm.ApplyWindowStyle(dialog)
    dialog:Hide()
    fm.AddWindow(dialog, rank)
    return dialog
end

-- Left-drag moves the frame.
function fm.MakeDraggable(frame)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
end
