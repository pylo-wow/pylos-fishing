-- Camping.lua: the row under the fish window with a button for each camp item of fishing that is in the bags: campfire,
-- Fishing Rack and Fishing Hut. A click uses the item. The buttons are secure: the row changes only out of combat, it
-- catches up after. Nothing in the bags: no row.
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

local UNKNOWN = "Interface/Icons/INV_Misc_QuestionMark"
local HEIGHT, ICON, STEP = 46, 30, 38

-- the item of this entry that is in the bags (the best kit first), and how many; nil when there is none
local function Pick(entry)
    for _, id in ipairs(entry.ids) do
        local n = fm.ItemCount(id)
        if n > 0 then return id, n end
    end
end
camp.Pick = Pick

local row
local cells = {}

local function Build(panel)
    row = CreateFrame("Frame", "PylosFishingCamp", panel)
    row:SetHeight(HEIGHT)
    fm.Hang(row, 1, true)
    row.label = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.label:SetPoint("LEFT", fm.NOTICE_PAD, 0)
    row.label:SetText(L("Camping"))
    for i, entry in ipairs(ITEMS) do
        local b = CreateFrame("Button", nil, row, "SecureActionButtonTemplate")
        b:SetSize(ICON, ICON)
        b:RegisterForClicks("LeftButtonUp")
        b:SetAttribute("useOnKeyDown", false)
        b:SetAttribute("type", "macro")
        b:SetHighlightTexture("Interface/Buttons/ButtonHilight-Square", "ADD")
        b.entry = entry
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local edge = b:CreateTexture(nil, "BACKGROUND")
        edge:SetColorTexture(0.55, 0.53, 0.48, 1)
        edge:SetPoint("TOPLEFT", -1, 1)
        edge:SetPoint("BOTTOMRIGHT", 1, -1)
        b:SetPushedTexture("Interface/Buttons/UI-Quickslot-Depress")
        b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        b.count:SetPoint("BOTTOMRIGHT", -2, 2)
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
            GameTooltip:AddLine(L("Click: use"), 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() fm.HideTooltip() end)
        -- the click uses the item: counted when it has left the bags (what the session used up)
        b:HookScript("PostClick", function(self)
            if self.id then fm.steps.WhenUsed(self.id) end
        end)
        cells[i] = b
    end
end

-- the buttons of what is in the bags, from the right edge on
function camp.Refresh()
    local panel = fm.PanelFrame and fm.PanelFrame()
    if not panel or InCombatLockdown() then return end
    if not row then Build(panel) end
    local x = -fm.NOTICE_PAD
    for i = #cells, 1, -1 do
        local b = cells[i]
        local id, n = Pick(b.entry)
        b:SetShown(id ~= nil)
        if id ~= b.id then
            b.id = id
            b.icon:SetTexture(id and fm.ItemIcon(id) or UNKNOWN)
            b:SetAttribute("macrotext", id and "/use item:" .. id or nil)
        end
        if id then
            b.count:SetText(n > 1 and n or "")
            b:ClearAllPoints()
            b:SetPoint("RIGHT", row, "RIGHT", x, 0) -- explicit frame: a protected frame refuses an implicit anchor
            x = x - STEP
        end
    end
    row:SetShown(x < -fm.NOTICE_PAD)
    fm.PlaceHung()
end

fm.OnTick(function() if not row then camp.Refresh() end end) -- the fish window is there
fm.On("BAG_UPDATE_DELAYED", camp.Refresh)
fm.On("PLAYER_REGEN_ENABLED", camp.Refresh)
