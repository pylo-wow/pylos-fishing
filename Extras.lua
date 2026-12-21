-- Extras.lua: side tabs (the game's look) hanging from the lower edge of the fish window, for the small things that go with fishing. One tab
-- with an icon per module; a click on a tab opens that module's page in a small window under the tabs, a second click
-- closes it, and with no tab chosen only the tabs are there. Modules (Camping.lua, ExtraWindow.lua) add themselves:
--   fm.extras.Add{ key, name, icon, visible = function() return bool end, attention = function() return bool end (optional: a
--                  dot on the tab), autoOpen = function() return token end (optional: the page opens by itself once for each
--                  token, a string such as the day; nil = not now), inactive = function() return bool end (optional: the icon is
--                  greyed out), last = true (optional: the tab stands last in the row), item = item id (optional: the tab shows its icon, `icon` until it is known), tip = function() return { line, ... } end (optional: more lines in the tab's tooltip),
--                  Build = function(content) end,
--                  Draw = function(content) return height end }
-- `content` is the frame of the module in the page window; Draw fills it and says how high it needs to be.
-- Under the fish window when the screen has room there, else the same turned over above it. The page may hold secure
-- buttons (use buttons): size, place and what is shown change only out of combat.
local _, fm = ...
local L = fm.L
local extras = {}
fm.extras = extras

local OUTSET = 6 -- the bronze frame of fm.ApplyWindowStyle sits this far outside the page window
local LEFT, RIGHT = 0, 4 -- how far the art of the fish window reaches past its frame; read off screenshots so the page lines up with the heading bars
local TAB_GAP, TAB_X, OVERLAP = 0, 24, 2 -- a tab reaches OVERLAP px into the fish window (as the side tabs)
local REACH = 34 -- how far a tab stands out: the art is pressed to this length (it is longer, the tabs were too high)
local PAGE_IN = 8 -- an open tab reaches this far into the page, over its edge (2 left a gap in the game)
local ART_W, ART_H = 43, 50 -- the side tab art when the game does not say (it sets the size of the template)
local ICON = 24
local PAGE_PAD = 10 -- under the top edge of the page window
local mods = {}
local holder, page, below, pending, layout

function extras.Add(module) mods[#mods + 1] = module end
function extras.Frame() return holder end -- spans the fish window's width and the tabs and the page (Zen.lua fades it)
function extras.Below() return below end

local function Select(module)
    fm.db.extrasPage = fm.db.extrasPage ~= module.key and module.key or nil
    extras.Refresh()
end

-- The look of an action bar button around the icon of `b` (b.icon): cut rim, black edge, the bronze slot, a pressed look,
-- and b.rim, a gold glow for "chosen" (hidden at first). The use buttons of the pages (Camping.lua) use it.
function extras.Dress(b, size)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local edge = b:CreateTexture(nil, "BACKGROUND")
    edge:SetColorTexture(0, 0, 0, 1)
    edge:SetPoint("TOPLEFT", -1, 1)
    edge:SetPoint("BOTTOMRIGHT", 1, -1)
    local pad = math.floor(size * 0.375)
    local slot = b:CreateTexture(nil, "OVERLAY")
    slot:SetTexture("Interface/Buttons/UI-Quickslot2")
    slot:SetPoint("TOPLEFT", -pad, pad)
    slot:SetPoint("BOTTOMRIGHT", pad, -pad)
    slot:SetAlpha(0.9)
    b:SetPushedTexture("Interface/Buttons/UI-Quickslot-Depress")
    b.rim = b:CreateTexture(nil, "OVERLAY", nil, 2)
    b.rim:SetTexture("Interface/Buttons/UI-ActionButton-Border")
    b.rim:SetBlendMode("ADD")
    b.rim:SetPoint("CENTER")
    b.rim:SetSize(size * 1.6, size * 1.6)
    b.rim:SetVertexColor(1, 0.82, 0.2, 0.9)
    b.rim:Hide()
end

-- The docking edge of the side tab art is on its left (the art is made for a right edge). Turned by DOCK_UP it points
-- up; mirrored first (as the journal mirrors its tabs for the left edge), it points down. Mirrored, not turned the other
-- way: turned, the light and the dark edge of the art swap sides (the open tab had two colours on each side).
local DOCK_UP = -math.pi / 2

local function Mirror(t, down)
    if down then t:SetTexCoord(1, 0, 0, 1) else t:SetTexCoord(0, 1, 0, 1) end
end

-- one piece of the side tab art on `parent`, centred on the tab, docking up or down
local function Art(b, parent, atlas, layer, down)
    local t = parent:CreateTexture(nil, layer)
    t:SetAtlas(atlas)
    t:SetSize(REACH, b.wide) -- before the turn: its length is the reach
    t:SetPoint("CENTER", b, "CENTER")
    Mirror(t, down)
    t:SetRotation(DOCK_UP)
    return t
end

-- A tab in the look of the game's side tabs (LargeSideTabButtonTemplate, as on the journal and the options window),
-- turned to hang from the edge of the fish window. Closed: the art with its docking edge at the fish window. Open: two
-- halves of the open art, the upper with its docking edge up, the lower with it down, so the tab docks to the fish
-- window and to the page at once. Child frames draw over their parent's art, so icon and dot sit on a frame on top.
local function MakeTab(module, level)
    local b = CreateFrame("Frame", nil, holder, "LargeSideTabButtonTemplate")
    b:SetFrameLevel(level)
    local w, h = b:GetWidth(), b:GetHeight()
    w, h = (w and w > 0) and w or ART_W, (h and h > 0) and h or ART_H
    b.reach, b.wide = REACH, h -- how far it stands out from the edge, how much of the edge it takes
    b:SetSize(h, REACH) -- lies across: the long side along the edge
    for _, t in ipairs({ b.Background, b.HighlightTexture }) do t:SetSize(REACH, h) end
    b.Icon:Hide()
    b.TabGlow:Hide()
    b.SelectedTexture:Hide()
    b.halves = {}
    for i = 1, 2 do
        local clip = CreateFrame("Frame", nil, b)
        clip:SetClipsChildren(true)
        clip:SetPoint(i == 1 and "TOPLEFT" or "BOTTOMLEFT")
        clip:SetPoint(i == 1 and "TOPRIGHT" or "BOTTOMRIGHT")
        clip:SetHeight(REACH / 2)
        local art = CreateFrame("Frame", nil, clip)
        art:SetAllPoints(b)
        Art(b, art, "common-sidetab", "BACKGROUND", i == 2)
        Art(b, art, "common-sidetab-selected", "OVERLAY", i == 2)
        clip:Hide()
        b.halves[i] = clip
    end
    local top = CreateFrame("Frame", nil, b)
    top:SetAllPoints()
    top:SetFrameLevel(level + 4)
    b.icon = top:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(ICON, ICON)
    b.icon:SetTexture(module.icon)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.dot = top:CreateTexture(nil, "OVERLAY")
    b.dot:SetSize(9, 9)
    b.dot:SetPoint("TOPRIGHT", -6, -6)
    b.dot:SetColorTexture(0.9, 0.2, 0.15, 1)
    b:SetCustomOnMouseUpHandler(function(_, _, upInside) if upInside ~= false then Select(module) end end)
    b:SetScript("OnEnter", function(self)
        local lines = { L(module.name) }
        for _, line in ipairs(module.tip and module.tip() or {}) do lines[#lines + 1] = line end
        fm.ShowTip(self, below and "ANCHOR_BOTTOM" or "ANCHOR_TOP", lines)
    end)
    b:SetScript("OnLeave", function() fm.HideTooltip() end)
    return b
end

-- closed: the art turned to the fish window above (isBelow) or below it; open: the two halves
local function DressTab(b, isBelow, on)
    for _, t in ipairs({ b.Background, b.HighlightTexture }) do
        Mirror(t, not isBelow)
        t:SetRotation(DOCK_UP)
    end
    b.Background:SetShown(not on)
    for _, half in ipairs(b.halves) do half:SetShown(on) end
    b.icon:ClearAllPoints()
    -- closed, the visible art sits toward the docking edge (as the template moves its icon 3 px)
    b.icon:SetPoint("CENTER", 0, on and 0 or (isBelow and 3 or -3))
end

-- height of the holder: the tabs reach out by `reach`, OVERLAP of it inside the fish window; the box of an open page
-- starts PAGE_IN above the end of the tab
local function Shift(reach) return reach - OVERLAP - PAGE_IN + OUTSET end
local function Height(reach, chosen, pageH)
    return chosen and Shift(reach) + pageH + OUTSET or reach - OVERLAP
end

local function Build(panel)
    holder = CreateFrame("Frame", "PylosFishingExtraWindow", fm.Root())
    -- under the fish window; the tabs have their own level over both windows
    holder:SetFrameStrata(panel:GetFrameStrata())
    holder:SetFrameLevel(math.max(panel:GetFrameLevel() - 3, 0))
    -- the page: stone and bronze (the look of the cast timer)
    page = CreateFrame("Frame", nil, holder)
    fm.ApplyWindowStyle(page, OUTSET)
    page:Hide()
    for _, module in ipairs(mods) do
        module.button = MakeTab(module, panel:GetFrameLevel() + 2) -- over the edges of both windows
        module.frame = CreateFrame("Frame", nil, page)
        module.frame:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -PAGE_PAD)
        module.frame:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, -PAGE_PAD)
        module.frame:SetHeight(1)
        module.Build(module.frame)
        module.frame:Hide()
    end
    holder:Hide()
end

-- tabs and page on the side of the fish window with room; the holder is as wide as the fish window
local function Place(panel, isBelow, list, chosen, pageH)
    local key = table.concat({ tostring(isBelow), #list, chosen and chosen.key or "-", pageH }, ",")
    if key == layout then return end
    layout = key
    local reach = list[1].button.reach
    holder:ClearAllPoints()
    holder:SetPoint(isBelow and "TOPLEFT" or "BOTTOMLEFT", panel, isBelow and "BOTTOMLEFT" or "TOPLEFT", -LEFT, 0)
    holder:SetPoint(isBelow and "TOPRIGHT" or "BOTTOMRIGHT", panel, isBelow and "BOTTOMRIGHT" or "TOPRIGHT", RIGHT, 0)
    holder:SetHeight(Height(reach, chosen, pageH))
    local corner, y = isBelow and "TOPLEFT" or "BOTTOMLEFT", isBelow and OVERLAP or -OVERLAP
    for i, module in ipairs(list) do
        local b = module.button
        b:ClearAllPoints()
        b:SetPoint(corner, holder, corner, TAB_X + (i - 1) * (b.wide + TAB_GAP), y)
    end
    page:ClearAllPoints()
    local shift = Shift(reach) -- the box of the page reaches OUTSET past its window
    page:SetPoint(corner, holder, corner, OUTSET, isBelow and -shift or shift)
    page:SetPoint(isBelow and "TOPRIGHT" or "BOTTOMRIGHT", holder, isBelow and "TOPRIGHT" or "BOTTOMRIGHT", -OUTSET, isBelow and -shift or shift)
    page:SetHeight(pageH)
end

local hooked
function extras.Refresh()
    local panel = fm.PanelFrame and fm.PanelFrame()
    if not panel then return end
    if InCombatLockdown() then pending = true return end -- secure buttons inside: nothing moves until the fight is over
    pending = false
    if not holder then Build(panel) end
    if not hooked then
        hooked = true -- follow the fish window at once, not with the next tick
        panel:HookScript("OnShow", extras.Refresh)
        panel:HookScript("OnHide", extras.Refresh)
    end
    local list, chosen = {}, nil
    for _, module in ipairs(mods) do
        if module.visible() then
            list[#list + 1] = module
            local token = module.autoOpen and module.autoOpen()
            fm.db.extrasAuto = fm.db.extrasAuto or {}
            if token and fm.db.extrasAuto[module.key] ~= token then -- once for each token: closing it again keeps it closed
                fm.db.extrasAuto[module.key] = token
                fm.db.extrasPage = module.key
            end
            if module.key == fm.db.extrasPage then chosen = module end
        end
        module.button:SetShown(false)
        module.frame:SetShown(false)
    end
    local ordered = {} -- side by side from the left, the tabs with `last` at the end
    for _, module in ipairs(list) do if not module.last then ordered[#ordered + 1] = module end end
    for _, module in ipairs(list) do if module.last then ordered[#ordered + 1] = module end end
    list = ordered
    if not (panel:IsShown() and #list > 0) then holder:Hide() return end
    local pageH = 0
    if chosen then
        chosen.frame:Show()
        pageH = PAGE_PAD + chosen.Draw(chosen.frame)
    end
    -- room for the tabs and the page under the fish window, else above it
    local room = panel:GetBottom()
    local need = Height(list[1].button.reach, chosen, pageH)
    below = not room or room >= need
    Place(panel, below, list, chosen, pageH)
    -- the page has its width only now: draw once more, or the icons move into place a second later
    if chosen then chosen.Draw(chosen.frame) end
    for _, module in ipairs(list) do
        local b = module.button
        local on = module == chosen
        DressTab(b, below, on)
        if module.item then b.icon:SetTexture(fm.ItemIcon(module.item) or module.icon) end -- the icon of an item, once the game knows it
        local idle = module.inactive and module.inactive() and true or false -- greyed out: nothing to do now
        if b.icon.SetDesaturated then b.icon:SetDesaturated(idle) end
        b.icon:SetAlpha(idle and 0.45 or on and 1 or 0.8)
        b.dot:SetShown(not on and module.attention and module.attention() and true or false)
        b:Show()
    end
    page:SetShown(chosen ~= nil)
    holder:SetScale(panel:GetScale())
    holder:Show()
end

fm.OnTick(extras.Refresh)
fm.On("BAG_UPDATE_DELAYED", extras.Refresh)
fm.On("PLAYER_REGEN_ENABLED", function() if pending then extras.Refresh() end end)
