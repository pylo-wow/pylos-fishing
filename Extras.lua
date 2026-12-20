-- Extras.lua: tabs hanging from the lower edge of the fish window, for the small things that go with fishing. One tab
-- with an icon per module; a click on a tab opens that module's page in a small window under the tabs, a second click
-- closes it, and with no tab chosen only the tabs are there. Modules (Camping.lua, ExtraWindow.lua) add themselves:
--   fm.extras.Add{ key, name, icon, visible = function() return bool end, attention = function() return bool end (optional: a
--                  dot on the tab), autoOpen = function() return token end (optional: the page opens by itself once for each
--                  token, a string such as the day; nil = not now), Build = function(content) end,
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
local TAB_W, TAB_H, TAB_GAP, TAB_X, OVERLAP = 40, 36, 4, 24, 5 -- a tab reaches OVERLAP px behind the fish window art
local ICON = 24
local PAGE_PAD = 10 -- under the top edge of the page window
local EDGE = { 0.54, 0.42, 0.18 } -- the bronze of the frames
local FILL, FILL_ON = { 0.13, 0.09, 0.06 }, { 0.2, 0.14, 0.09 }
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

local function Line(b)
    local t = b:CreateTexture(nil, "BORDER")
    t:SetColorTexture(EDGE[1], EDGE[2], EDGE[3], 1)
    return t
end

-- a tab: dark fill, bronze edges on the sides and at the far end (the end away from the fish window; the open tab has none
-- there, it runs into the page), the icon, the dot
local function MakeTab(module)
    local b = CreateFrame("Button", nil, holder)
    b:SetSize(TAB_W, TAB_H)
    b.fill = b:CreateTexture(nil, "BACKGROUND")
    b.fill:SetAllPoints()
    b.left, b.right, b.far = Line(b), Line(b), Line(b)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(ICON, ICON)
    b.icon:SetPoint("CENTER")
    b.icon:SetTexture(module.icon)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.dot = b:CreateTexture(nil, "OVERLAY", nil, 3)
    b.dot:SetSize(9, 9)
    b.dot:SetPoint("TOPRIGHT", -3, -3)
    b.dot:SetColorTexture(0.9, 0.2, 0.15, 1)
    b:SetHighlightTexture("Interface/Buttons/ButtonHilight-Square", "ADD")
    b:SetScript("OnClick", function() Select(module) end)
    b:SetScript("OnEnter", function(self) fm.ShowTip(self, below and "ANCHOR_BOTTOM" or "ANCHOR_TOP", { L(module.name) }) end)
    b:SetScript("OnLeave", function() fm.HideTooltip() end)
    return b
end

-- the lines of a tab on the side of the screen it hangs to
local function DressTab(b, isBelow)
    for _, t in ipairs({ b.left, b.right, b.far }) do t:ClearAllPoints() end
    b.left:SetPoint("TOPLEFT"); b.left:SetPoint("BOTTOMLEFT"); b.left:SetWidth(2)
    b.right:SetPoint("TOPRIGHT"); b.right:SetPoint("BOTTOMRIGHT"); b.right:SetWidth(2)
    if isBelow then b.far:SetPoint("BOTTOMLEFT"); b.far:SetPoint("BOTTOMRIGHT") else b.far:SetPoint("TOPLEFT"); b.far:SetPoint("TOPRIGHT") end
    b.far:SetHeight(2)
end

local function Build(panel)
    holder = CreateFrame("Frame", "PylosFishingExtraWindow", fm.Root())
    -- one level under the fish window, so that its art covers the top of the tabs
    holder:SetFrameStrata(panel:GetFrameStrata())
    holder:SetFrameLevel(math.max(panel:GetFrameLevel() - 3, 0))
    -- the page: stone and bronze (the look of the cast timer)
    page = CreateFrame("Frame", nil, holder)
    fm.ApplyWindowStyle(page, OUTSET)
    page:Hide()
    for _, module in ipairs(mods) do
        module.button = MakeTab(module)
        module.button:SetFrameLevel(page:GetFrameLevel() + 3) -- the open tab covers the edge of the page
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
    local tabs = TAB_H - OVERLAP
    holder:ClearAllPoints()
    holder:SetPoint(isBelow and "TOPLEFT" or "BOTTOMLEFT", panel, isBelow and "BOTTOMLEFT" or "TOPLEFT", -LEFT, 0)
    holder:SetPoint(isBelow and "TOPRIGHT" or "BOTTOMRIGHT", panel, isBelow and "BOTTOMRIGHT" or "TOPRIGHT", RIGHT, 0)
    holder:SetHeight(tabs + (chosen and pageH + 2 * OUTSET - 2 or 0))
    local corner, y = isBelow and "TOPLEFT" or "BOTTOMLEFT", isBelow and OVERLAP or -OVERLAP
    for i, module in ipairs(list) do
        local b = module.button
        b:ClearAllPoints()
        b:SetPoint(corner, holder, corner, TAB_X + (i - 1) * (TAB_W + TAB_GAP), y)
        DressTab(b, isBelow)
    end
    page:ClearAllPoints()
    local shift = tabs + OUTSET - 2 -- the box of the page reaches OUTSET past its window and 2 px under the tabs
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
    if not (panel:IsShown() and #list > 0) then holder:Hide() return end
    local pageH = 0
    if chosen then
        chosen.frame:Show()
        pageH = PAGE_PAD + chosen.Draw(chosen.frame)
    end
    -- room for the tabs and the page under the fish window, else above it
    local room = panel:GetBottom()
    local need = TAB_H - OVERLAP + (chosen and pageH + 2 * OUTSET or 0)
    below = not room or room >= need
    Place(panel, below, list, chosen, pageH)
    for _, module in ipairs(list) do
        local b = module.button
        local on = module == chosen
        local fill = on and FILL_ON or FILL
        b.fill:SetColorTexture(fill[1], fill[2], fill[3], 1)
        b.far:SetShown(not on)
        b.icon:SetAlpha(on and 1 or 0.75)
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
