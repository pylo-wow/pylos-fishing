-- Camping.lua: a tab with a campfire at the bottom left edge of the fish window opens a small window under it (as the
-- extra window hangs, ExtraWindow.lua) with a button for each camp item of fishing: campfire, Fishing Rack, Fishing Hut.
-- A click uses the item. The buttons are secure: nothing in the window changes while a fight is on, it catches up after.
local _, fm = ...
local L = fm.L
local camp = {}
fm.camp = camp

-- Expert, Journeyman and Basic campfire kit: the first one that is in the bags is used (shortcut: no choice between them)
local KITS = { 279974, 279961, 279981 }
local ITEMS = {
    { name = "Campfire", ids = KITS },
    { name = "Fishing Rack", ids = { 279965 } },
    { name = "Fishing Hut", ids = { 279966 } },
}
camp.ITEMS = ITEMS

local TAB_ICON = "Interface/Icons/Spell_Fire_Fire"
local UNKNOWN = "Interface/Icons/INV_Misc_QuestionMark"
local PAD, TOP, ICON, LABEL_H, BOTTOM = 14, 36, 40, 30, 14
local GAP, CORNER = 14, 5 -- under the fish window as the extra window is (ExtraWindow.lua)

-- the item of this entry that is in the bags (the best kit first), and how many; nil when there is none
local function Pick(entry)
    for _, id in ipairs(entry.ids) do
        local n = fm.ItemCount(id)
        if n > 0 then return id, n end
    end
end
camp.Pick = Pick

local frame, tab, cells, pending
local placed

local function Build(panel)
    frame = CreateFrame("Frame", "PylosFishingCampWindow", fm.Root(), "PortraitFrameTemplate")
    frame:SetFrameStrata("MEDIUM")
    frame:SetTitle(L("Camping"))
    if frame.SetBorder then frame:SetBorder("ButtonFrameTemplateNoPortrait") end -- no big icon, as in the journal
    if frame.SetPortraitShown then frame:SetPortraitShown(false) end
    if frame.Bg then frame.Bg:Hide() end
    local bg = fm.SkillsBackground(frame)
    if bg then bg:SetPoint("TOPLEFT", 5, -21) end
    if frame.CloseButton then
        frame.CloseButton:SetScript("OnClick", function() fm.db.campOpen = false; camp.Refresh() end)
    end
    frame:SetHeight(TOP + ICON + LABEL_H + BOTTOM)
    cells = {}
    for i, entry in ipairs(ITEMS) do
        local b = CreateFrame("Button", nil, frame, "SecureActionButtonTemplate")
        b:SetSize(ICON, ICON)
        -- explicit frame: a protected frame refuses an implicit anchor. The columns follow the width of the window.
        b:SetPoint("TOP", frame, "TOPLEFT", 0, -TOP)
        b:RegisterForClicks("LeftButtonUp")
        b:SetAttribute("useOnKeyDown", false)
        b:SetAttribute("type", "macro")
        b:SetHighlightTexture("Interface/Buttons/ButtonHilight-Square", "ADD")
        b.entry = entry
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        b.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
        b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        b.count:SetPoint("BOTTOMRIGHT", -2, 2)
        b.label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        b.label:SetPoint("TOP", b, "BOTTOM", 0, -4)
        b.label:SetText(L(entry.name))
        b:SetScript("OnEnter", function(self)
            local GameTooltip = fm.Tooltip()
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            -- the lines of the game's item tooltip from its data, not the tooltip itself: that would carry what other
            -- addons add to it
            local id = self.id or self.entry.ids[1]
            GameTooltip:SetText(fm.ItemName(id) or L(self.entry.name), 1, 1, 1)
            local data = C_TooltipInfo and C_TooltipInfo.GetHyperlink and C_TooltipInfo.GetHyperlink("item:" .. id)
            for n, line in ipairs(data and data.lines or {}) do
                local c = line.leftColor
                if n > 1 and line.leftText and line.leftText ~= "" then
                    GameTooltip:AddLine(line.leftText, c and c.r or 1, c and c.g or 1, c and c.b or 1, true)
                end
            end
            GameTooltip:AddLine(self.id and L("Click: use") or L("None in the bags"), 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() fm.HideTooltip() end)
        cells[i] = b
    end
    frame:Hide()
end

-- icon, count and what a click does; the macro only out of combat
local function Fill()
    local width = frame:GetWidth()
    local column = (type(width) == "number" and width > 0 and width or 300) / #cells
    for i, b in ipairs(cells) do
        local id, n = Pick(b.entry)
        b.id = id
        b.icon:SetTexture(fm.ItemIcon(id or b.entry.ids[#b.entry.ids]) or UNKNOWN)
        if b.icon.SetDesaturated then b.icon:SetDesaturated(not id) end
        b.icon:SetAlpha(id and 1 or 0.5)
        b.count:SetText(n and n > 1 and n or "")
        if not InCombatLockdown() then
            b:ClearAllPoints()
            b:SetPoint("TOP", frame, "TOPLEFT", column * (i - 0.5), -TOP)
            b:SetAttribute("macrotext", id and ("/use item:" .. id) or nil)
        else
            pending = true
        end
    end
end

-- under the fish window, or under the extra window when that hangs there; above when the screen has no room below
local function Place(panel)
    local extra = fm.extraWindow and fm.extraWindow.Frame and fm.extraWindow.Frame()
    local under = extra and extra:IsShown() and fm.extraWindow.Below() and extra or nil
    local anchor = under or panel
    local room = anchor:GetBottom()
    local below = not room or room >= frame:GetHeight() + GAP
    local key = tostring(anchor) .. tostring(below)
    if key == placed then return end
    placed = key
    local left = under and 0 or -CORNER
    frame:ClearAllPoints()
    if below then
        frame:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", left, -GAP)
        frame:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -GAP)
    else
        frame:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", left, GAP)
        frame:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", 0, GAP)
    end
end

local function BuildTab(panel)
    local def = { key = "camp", name = L("Camping"), icon = TAB_ICON }
    tab = fm.flyout.MakeTab(panel, def, function()
        fm.db.campOpen = not fm.db.campOpen
        camp.Refresh()
    end)
    tab:SetPoint("BOTTOMRIGHT", panel, "BOTTOMLEFT", 2, 30) -- the left edge, low down
end

function camp.Refresh()
    local panel = fm.PanelFrame and fm.PanelFrame()
    if not panel then return end
    if not frame and not InCombatLockdown() then Build(panel) end
    if not tab then BuildTab(panel) end
    local open = fm.db.campOpen and true or false
    -- the journal and the settings sit on the left of the fish window with their tabs, the same place: no tab then
    tab:SetShown(not (fm.flyout.AnyShown and fm.flyout.AnyShown()))
    tab:SetChecked(open)
    if not frame then pending = true return end
    local want = open and panel:IsShown()
    if InCombatLockdown() then -- protected buttons inside: shown, hidden and moved after the fight
        pending = pending or want ~= frame:IsShown()
        return
    end
    pending = false
    if not want then frame:Hide() return end
    frame:SetScale(panel:GetScale())
    Place(panel)
    Fill()
    frame:Show()
end

fm.OnTick(camp.Refresh)
fm.On("BAG_UPDATE_DELAYED", camp.Refresh)
fm.On("PLAYER_REGEN_ENABLED", function() if pending then camp.Refresh() end end)
