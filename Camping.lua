-- The camping window: a button for each camp item of fishing. A tab at the lower right of the fish window slides it out and back.
-- The buttons are secure: nothing moves or changes in a fight.
local _, fm = ...
local L = fm.L
local camp = {}
fm.camp = camp

-- Expert, Journeyman and Basic campfire kit. shortcut: the first one in the bags is used, no choice
local KITS = { 279974, 279961, 279981 }
local ITEMS = {
    { name = "Campfire", ids = KITS },
    { name = "Fishing Rack", ids = { 279965 } },
    { name = "Fishing Hut", ids = { 279966 } },
}
camp.ITEMS = ITEMS

local UNKNOWN = "Interface/Icons/INV_Misc_QuestionMark"
local TOP, ICON, LABEL_H, BOTTOM = 14, 40, 34, 6 -- the slot art reaches 15 px past the icon
local HEAD, FOOT = 29, 3 -- over the buttons (title and X) and under them, with the bars of the frame
local HEIGHT = HEAD + TOP + ICON + LABEL_H + BOTTOM + FOOT
local TAB_SCALE, TAB_LOW, TAB_IN = 0.75, 10, 2 -- size of the journal's side tabs; over the lower edge of the fish window; under its metal
local DURATION = 0.25    -- seconds
local GAP = fm.NOTICE_GAP
local MARGIN = 20        -- what the slot leaves free around the window

-- the item of this entry in the bags (the best kit first) and how many
local function Pick(entry)
    for _, id in ipairs(entry.ids) do
        local n = fm.ItemCount(id)
        if n > 0 then return id, n end
    end
end
camp.Pick = Pick

local cells = {}

local function BuildButtons(content)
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
        b.cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
        b.cooldown:SetAllPoints()
        fm.SlotArt(b, 15)
        b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        b.count:SetPoint("BOTTOMRIGHT", -2, 2)
        b.label = content:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        b.label:SetPoint("TOP", b, "BOTTOM", 0, -12)
        b.label:SetText(L(entry.name))
        b:SetScript("OnEnter", function(self)
            local GameTooltip = fm.Tooltip()
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            -- the lines from the item's data: the game's own tooltip would carry what other addons add to it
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
        -- counted when it has left the bags
        b:HookScript("PostClick", function(self)
            if self.id then fm.steps.WhenUsed(self.id) end
        end)
        cells[i] = b
    end
end

-- the longest of the entry: of several kits the used one may be gone from the bags
local function DrawCooldowns()
    for _, b in ipairs(cells) do
        local start, duration
        for _, id in ipairs(b.entry.ids) do
            local s, d = C_Container.GetItemCooldown(id)
            if s and d and not fm.IsHidden(s) and not fm.IsHidden(d) and d > 0 and (not start or s + d > start + duration) then start, duration = s, d end
        end
        fm.Sweep(b, start, duration)
    end
end

local function Draw(width)
    local column = width / #cells
    for i, b in ipairs(cells) do
        local id, n = Pick(b.entry)
        b.id = id
        b.icon:SetTexture(fm.ItemIcon(id or b.entry.ids[#b.entry.ids]) or UNKNOWN)
        b.icon:SetDesaturated(not id)
        b.icon:SetAlpha(id and 1 or 0.5)
        b.count:SetText(n and n > 1 and n or "")
        b:ClearAllPoints()
        b:SetPoint("TOP", b:GetParent(), "TOPLEFT", column * (i - 0.5), -HEAD - TOP)
        b:SetAttribute("macrotext", id and "/use item:" .. id or nil)
    end
    DrawCooldowns()
end

-- `holder`: its place at the fish window (Notice.lua); `slot` cuts off what of the page is still behind the fish window

local holder, slot, page, tab
local progress, below = 0, true -- of the slide: 0 = closed, 1 = open

-- slow at both ends
local function Slide()
    local panel = holder:GetParent()
    local hidden = (1 - progress * progress * (3 - 2 * progress)) * (GAP + HEIGHT + MARGIN)
    page:ClearAllPoints()
    page:SetPoint(below and "TOPLEFT" or "BOTTOMLEFT", panel, below and "BOTTOMLEFT" or "TOPLEFT", 0, below and hidden - GAP or GAP - hidden)
    holder:SetHeight(math.max(1, HEIGHT - hidden)) -- what hangs under it goes along
end

local function Step(_, elapsed) -- a long frame (the first drawing) does not jump
    if InCombatLockdown() then return end
    local step = math.min(elapsed, 0.05) / DURATION
    progress = fm.db.campOpen and math.min(1, progress + step) or math.max(0, progress - step)
    if progress == 0 or progress == 1 then return camp.Refresh() end -- there
    Slide()
end

local function Toggle()
    fm.db.campOpen = not fm.db.campOpen
    camp.Refresh()
end

local function Build(panel)
    holder = CreateFrame("Frame", "PylosFishingCamp", panel)
    holder.full = HEIGHT
    function holder.Placed(under)
        below = under
        slot:ClearAllPoints()
        slot:SetPoint(under and "TOPLEFT" or "BOTTOMLEFT", panel, under and "BOTTOMLEFT" or "TOPLEFT", -MARGIN, 0)
        Slide()
    end
    slot = CreateFrame("Frame", nil, holder)
    slot:SetClipsChildren(true)
    page = CreateFrame("Frame", nil, slot)
    page:EnableMouse(true)
    page:SetHeight(HEIGHT)
    fm.ApplyPanelStyle(page, page:GetFrameLevel() + 8)
    local title = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 14, -9)
    title:SetText(L("Camping"))
    page.close = fm.CloseButton(page, Toggle)
    BuildButtons(page)
    tab = fm.book.MakeTab(panel, { key = "camping", name = L("Camping"), icon = "Interface/Icons/Spell_Fire_Fire" }, Toggle)
    tab:SetScale(TAB_SCALE)
    tab:SetPoint("BOTTOMLEFT", panel, "BOTTOMRIGHT", -TAB_IN / TAB_SCALE, TAB_LOW / TAB_SCALE) -- offsets in its own scale
    local w = tab:GetWidth()
    panel:SetClampRectInsets(0, math.ceil((w and w > 0 and w or 43) * TAB_SCALE) - TAB_IN, 0, 0) -- the tab stays on the screen too
    holder.tab = tab
    fm.Hang(holder, 1, true)
    progress = fm.db.campOpen and 1 or 0 -- open since the last time: it comes without a slide
end

function camp.Refresh()
    local panel = fm.PanelFrame and fm.PanelFrame()
    if not panel or InCombatLockdown() then return end
    if not holder then Build(panel) end
    local open = fm.db.campOpen and true or false
    tab:SetChecked(open)
    tab.Icon:SetAlpha(open and 1 or 0.8)
    local there = progress == (open and 1 or 0)
    local width = panel:GetWidth()
    holder:SetWidth(width)
    slot:SetSize(width + 2 * MARGIN, GAP + HEIGHT + MARGIN)
    page:SetWidth(width)
    Draw(width)
    holder:SetScript("OnUpdate", not there and Step or nil)
    holder:SetShown(open or not there)
    fm.PlaceHung()
end

fm.OnTick(function() if not holder then camp.Refresh() end end) -- the fish window is there
fm.On("BAG_UPDATE_DELAYED", camp.Refresh)
fm.On("BAG_UPDATE_COOLDOWN", DrawCooldowns)
fm.On("PLAYER_REGEN_DISABLED", function() -- comes just before the buttons are locked
    if not holder then return end
    progress = fm.db.campOpen and 1 or 0
    camp.Refresh()
end)
fm.On("PLAYER_REGEN_ENABLED", camp.Refresh)
