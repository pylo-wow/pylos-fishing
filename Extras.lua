-- Extras.lua: the extra window under the fish window, for the small things that go with fishing. A row of icons at the
-- top, one per module; a click on an icon opens that module's page under the row, a second click closes it, and with
-- no icon chosen only the row is there. Modules (Camping.lua, ExtraWindow.lua) add themselves:
--   fm.extras.Add{ key, name, icon, visible = function() return bool end, attention = function() return bool end (optional: a
--                  dot on the icon), autoOpen = function() return token end (optional: the page opens by itself once for each
--                  token, a string such as the day; nil = not now), Build = function(content) end,
--                  Draw = function(content) return height end }
-- `content` is the frame of the module under the row; Draw fills it and says how high it needs to be.
-- The window may hold secure buttons (use buttons): size, place and what is shown change only out of combat.
local _, fm = ...
local L = fm.L
local extras = {}
fm.extras = extras

local GAP = 14 -- between the fish window and this one
local OUTSET = 6 -- the bronze frame of fm.ApplyWindowStyle sits this far outside the window
local LEFT, RIGHT = 0, -18 -- how far the outer edge of the art of the fish window is past its frame, measured from a screenshot (right: its frame is wider than the art)
local HEAD_H = 44 -- the bar with the icons: thick, a heading bar of the fish window
local PAD, TOP, BTN, STEP, ROW_Y = 22, 60, 32, 46, -14 -- the pages start under the bar
local CLOSED_H = 60 -- with no page: the bar
local mods = {}
local frame, below, pending

function extras.Add(module) mods[#mods + 1] = module end
function extras.Frame() return frame end
function extras.Below() return below end

local function Select(module)
    fm.db.extrasPage = fm.db.extrasPage ~= module.key and module.key or nil
    extras.Refresh()
end

-- The look of an action bar button around the icon of `b` (b.icon): cut rim, black edge, the bronze slot, a pressed look,
-- and b.rim, a gold glow for "chosen" (hidden at first). Shared by the icons here and the use buttons of the pages.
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

local function MakeButton(module)
    local b = CreateFrame("Button", nil, frame)
    b:SetSize(BTN, BTN)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexture(module.icon)
    extras.Dress(b, BTN)
    b.dot = b:CreateTexture(nil, "OVERLAY", nil, 3)
    b.dot:SetSize(10, 10)
    b.dot:SetPoint("TOPRIGHT", 4, 4)
    b.dot:SetColorTexture(0.9, 0.2, 0.15, 1)
    b:SetHighlightTexture("Interface/Buttons/ButtonHilight-Square", "ADD")
    b:SetScript("OnClick", function() Select(module) end)
    b:SetScript("OnEnter", function(self) fm.ShowTip(self, "ANCHOR_TOP", { L(module.name) }) end)
    b:SetScript("OnLeave", function() fm.HideTooltip() end)
    return b
end

-- Stone and bronze (the look of the cast timer), hung to the width of the fish window, with a thick bar on top like
-- the heading bars of the fish window that holds the icons. No heading text: the tooltip of an icon names its page.
local function Build()
    frame = CreateFrame("Frame", "PylosFishingExtraWindow", fm.Root())
    frame:SetFrameStrata("MEDIUM")
    fm.ApplyWindowStyle(frame, OUTSET)
    local bar = CreateFrame("Button", nil, frame, "SkillsHeaderTemplate")
    bar:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -8)
    bar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -8, -8)
    bar:SetHeight(HEAD_H)
    fm.StretchArt(bar)
    bar.Name:SetText("")
    if bar.StateIcon then bar.StateIcon:Hide() end
    bar:EnableMouse(false) -- the icons on it take the clicks; its own click acts on your skills
    bar:SetScript("OnClick", function() end)
    for _, module in ipairs(mods) do
        module.button = MakeButton(module)
        module.button:SetFrameLevel(bar:GetFrameLevel() + 2) -- above the bar
        module.frame = CreateFrame("Frame", nil, frame)
        module.frame:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -TOP)
        module.frame:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, -TOP)
        module.frame:SetHeight(1)
        module.Build(module.frame)
        module.frame:Hide()
    end
    frame:Hide()
end

-- Under the fish window when the screen has room for it there, else above it.
local function Place(panel)
    local room = panel:GetBottom()
    local wantBelow = not room or room >= frame:GetHeight() + GAP
    if wantBelow == below then return end
    below = wantBelow
    frame:ClearAllPoints()
    if below then
        frame:SetPoint("TOPLEFT", panel, "BOTTOMLEFT", OUTSET - LEFT, -GAP)
        frame:SetPoint("TOPRIGHT", panel, "BOTTOMRIGHT", RIGHT - OUTSET, -GAP)
    else
        frame:SetPoint("BOTTOMLEFT", panel, "TOPLEFT", OUTSET - LEFT, GAP)
        frame:SetPoint("BOTTOMRIGHT", panel, "TOPRIGHT", RIGHT - OUTSET, GAP)
    end
end

local hooked
function extras.Refresh()
    local panel = fm.PanelFrame and fm.PanelFrame()
    if not panel then return end
    if InCombatLockdown() then pending = true return end -- secure buttons inside: nothing moves until the fight is over
    pending = false
    if not frame then Build() end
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
    if not (panel:IsShown() and #list > 0) then frame:Hide() return end
    for i, module in ipairs(list) do
        local b = module.button
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD + (i - 1) * STEP, ROW_Y)
        b.rim:SetShown(module == chosen)
        b.dot:SetShown(module ~= chosen and module.attention and module.attention() and true or false)
        b:Show()
    end
    local height = CLOSED_H
    if chosen then
        chosen.frame:Show()
        height = TOP + chosen.Draw(chosen.frame)
    end
    frame:SetHeight(height)
    frame:SetScale(panel:GetScale())
    Place(panel)
    frame:Show()
end

fm.OnTick(extras.Refresh)
fm.On("BAG_UPDATE_DELAYED", extras.Refresh)
fm.On("PLAYER_REGEN_ENABLED", function() if pending then extras.Refresh() end end)
