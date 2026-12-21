-- Camping.lua: the camping page of the extra window (Extras.lua): a button for each camp item of fishing, campfire,
-- Fishing Rack and Fishing Hut. A click uses the item. The buttons are secure: the macro changes only out of combat,
-- it catches up after.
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
local TOP, ICON, LABEL_H, BOTTOM = 14, 40, 34, 14 -- the slot art reaches 15 px past the icon

-- the item of this entry that is in the bags (the best kit first), and how many; nil when there is none
local function Pick(entry)
    for _, id in ipairs(entry.ids) do
        local n = fm.ItemCount(id)
        if n > 0 then return id, n end
    end
end
camp.Pick = Pick

local cells = {}

local function Build(content)
    for i, entry in ipairs(ITEMS) do
        local b = CreateFrame("Button", nil, content, "SecureActionButtonTemplate")
        b:SetSize(ICON, ICON)
        b:SetPoint("TOP", content, "TOPLEFT", 0, -TOP) -- explicit frame: a protected frame refuses an implicit anchor
        b:RegisterForClicks("LeftButtonUp")
        b:SetAttribute("useOnKeyDown", false)
        b:SetAttribute("type", "macro")
        b:SetHighlightTexture("Interface/Buttons/ButtonHilight-Square", "ADD")
        b.entry = entry
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        fm.extras.Dress(b, ICON)
        b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        b.count:SetPoint("BOTTOMRIGHT", -2, 2)
        b.label = content:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        b.label:SetPoint("TOP", b, "BOTTOM", 0, -12)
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
        -- the click uses the item: counted when it has left the bags (what the session used up)
        b:HookScript("PostClick", function(self)
            if self.id and fm.steps then fm.steps.WhenUsed(self.id, "Camping") end
        end)
        cells[i] = b
    end
end

-- icon, count and what a click does; returns the height of the page
local function Draw(content)
    local width = content:GetWidth()
    local column = (type(width) == "number" and width > 0 and width or 300) / #cells
    for i, b in ipairs(cells) do
        local id, n = Pick(b.entry)
        b.id = id
        b.icon:SetTexture(fm.ItemIcon(id or b.entry.ids[#b.entry.ids]) or UNKNOWN)
        if b.icon.SetDesaturated then b.icon:SetDesaturated(not id) end
        b.icon:SetAlpha(id and 1 or 0.5)
        b.count:SetText(n and n > 1 and n or "")
        if b.column ~= column then
            b.column = column
            b:ClearAllPoints()
            b:SetPoint("TOP", content, "TOPLEFT", column * (i - 0.5), -TOP)
        end
        local macro = id and ("/use item:" .. id) or nil
        if b.macro ~= macro then
            b.macro = macro
            b:SetAttribute("macrotext", macro)
        end
    end
    return TOP + ICON + LABEL_H + BOTTOM
end

fm.extras.Add{ key = "camping", name = "Camping", icon = "Interface/Icons/Spell_Fire_Fire", visible = function() return true end,
    Build = Build, Draw = Draw }
