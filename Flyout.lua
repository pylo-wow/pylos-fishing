local _, fm = ...
local L, LF = fm.L, fm.LF

-- the common base of the journal and the settings window. Both are a window next to the
-- fish window with side tabs, a pin, the same size and the same way of docking; only the content differs.
--   fm.flyout.Create{ name, title, panel, tabs = { { key, name, icon } }, selected = function() return key end,
--                     onTab = function(key), onDock = function(), onShow = function() }
-- returns the frame, with: f.tabs (the tab buttons), f.side ("left" or "right": where it sits, the tabs on the outer
-- edge), f.free (pinned off: moves freely), f.width, f.PlaceTabs(), f.Dock().

local flyout = {}
fm.flyout = flyout

local GAP = 12                       -- the two frames side by side
local TAB_W, TAB_H, TAB_TOP = 56, 50, 32 -- width and height for the docking room and where the tab has no size yet
local SIDE_H = 500
local all = {}

-- always 1.5 times as wide as the fish window (room for session and item names)
function fm.SideWidth(panel)
    return math.floor(panel:GetWidth() * 1.5)
end

-- always the same fixed height, less on a small screen
function fm.SideHeight(panel)
    local screen = UIParent and UIParent:GetHeight() or SIDE_H
    local k = panel and UIParent and panel:GetEffectiveScale() / UIParent:GetEffectiveScale() or 1
    return math.floor(math.min(SIDE_H, screen / k * 0.9))
end

-- "left" of the fish window, "right" when the screen has no room there; outer: room the tabs need on the outer edge.
local function PickSide(panel, width, outer)
    local k = panel:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local right, left = panel:GetRight(), panel:GetLeft()
    local fitsRight = right and (right + GAP + width + outer) * k <= UIParent:GetWidth()
    if type(left) ~= "number" then return (fitsRight or not right) and "right" or "left" end
    local fitsLeft = (left - GAP - width - outer) * k >= 0
    return not fitsLeft and fitsRight and "right" or "left"
end

-- the side the journal and the settings window take beside the fish window, open or not (Extras.lua: its tabs go opposite)
function flyout.Side(panel, tabWidth) return PickSide(panel, fm.SideWidth(panel), tabWidth or TAB_W) end

-- Docks the flyout there. Returns the side it took.
local function DockBeside(f, panel, width, outer)
    if InCombatLockdown() then return end
    if f.free then f:SetWidth(width) return end -- pinned off: stays where the player put it
    local useRight = PickSide(panel, width, outer) == "right"
    f:ClearAllPoints()
    if useRight then
        f:SetPoint("TOPLEFT", panel, "TOPRIGHT", GAP, 0)
    else
        f:SetPoint("TOPRIGHT", panel, "TOPLEFT", -GAP, 0)
    end
    f:SetWidth(width)
    return useRight and "right" or "left"
end

-- the pin in the title bar: a click sets the window free (drag it anywhere), the next click docks it again
local function PinButton(f)
    local b = CreateFrame("Button", nil, f)
    b:SetSize(18, 18)
    b:SetPoint("RIGHT", f.CloseButton, "LEFT", 0, 0)
    b:SetFrameLevel(510) -- the level of the title bar, else its art covers the button
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    local atlas = "friends-icon-pinned" -- the pushpin of the recent allies list
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then icon:SetAtlas(atlas) else icon:SetTexture("Interface/Icons/INV_Misc_Map_01") end
    local function Look() icon:SetAlpha(f.free and 1 or 0.55) end
    Look()
    b:SetScript("OnClick", function()
        if InCombatLockdown() then fm.Print(L("The window stays as it is until the fight is over.")) return end
        f.free = not f.free or nil
        Look()
        if not f.free then flyout.DockAll() end
    end)
    b:SetScript("OnEnter", function(self)
        local GameTooltip = fm.Tooltip()
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(L(f.free and "Attach to the fish window" or "Detach and move freely"), 1, 1, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() fm.HideTooltip() end)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) if self.free and not InCombatLockdown() then self:StartMoving() end end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    return b
end

-- the game's side tab: the art is made for a right edge, so it is as it is on the right and mirrored on the left,
-- with icon and mask moved to match
local function MakeTab(f, def, onTab)
    local tab = CreateFrame("Frame", nil, f, "LargeSideTabButtonTemplate")
    tab.key = def.key
    tab:SetFillToInterior(true)
    tab.Icon:SetTexture(def.icon)
    local x = tab.GetFinalIconAnchorOffsets and tab:GetFinalIconAnchorOffsets() or -4
    tab.ApplySide = function(side)
        local left = side ~= "right"
        tab.side = side
        for _, key in ipairs({ "Background", "SelectedTexture", "TabGlow", "HighlightTexture" }) do
            if left then tab[key]:SetTexCoord(1, 0, 0, 1) else tab[key]:SetTexCoord(0, 1, 0, 1) end
        end
        local ix = left and -x or x
        tab.GetFinalIconAnchorOffsets = function() return ix, 0 end
        tab.Icon:ClearAllPoints()
        tab.Icon:SetPoint("CENTER", ix, 0)
        tab.Mask:ClearAllPoints()
        tab.Mask:SetPoint("CENTER", left and -2 * x or 0, 0)
    end
    tab.ApplySide("left")
    tab:SetCustomOnMouseUpHandler(function(_, _, upInside)
        if upInside == false then return end
        onTab(def.key)
    end)
    tab:SetScript("OnEnter", function(self) -- the template's own tooltip is not shown in immersion mode
        local GameTooltip = fm.Tooltip()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(def.name, 1, 1, 1)
        GameTooltip:Show()
    end)
    tab:SetScript("OnLeave", function() fm.HideTooltip() end)
    return tab
end

flyout.MakeTab = MakeTab -- for the page of the extra window (Extras.lua)

function flyout.Create(spec)
    local panel = spec.panel
    local f = CreateFrame("Frame", spec.name, panel or UIParent, "PortraitFrameTemplate")
    f:SetTitle(spec.title)
    if f.SetBorder then f:SetBorder("ButtonFrameTemplateNoPortrait") end -- no big icon
    if f.SetPortraitShown then f:SetPortraitShown(false) end
    fm.SkillsBackground(f)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:Hide()
    f.CloseButton:SetScript("OnClick", function() f:Hide() end)
    f.width = panel and fm.SideWidth(panel) or 450
    f:SetWidth(f.width)
    f.tabs = {}
    for i, def in ipairs(spec.tabs) do f.tabs[i] = MakeTab(f, def, spec.onTab) end

    function f.PlaceTabs()
        local side = f.side or "left"
        local selected = spec.selected()
        for i, tab in ipairs(f.tabs) do
            tab:SetChecked(tab.key == selected)
            if tab.side ~= side then tab.ApplySide(side) end
            tab:ClearAllPoints()
            local y = -TAB_TOP - (i - 1) * (tab:GetHeight() or TAB_H)
            if side == "right" then tab:SetPoint("TOPLEFT", f, "TOPRIGHT", -2, y) else tab:SetPoint("TOPRIGHT", f, "TOPLEFT", 2, y) end
        end
    end

    function f.Dock()
        if panel and not InCombatLockdown() then
            f.width = fm.SideWidth(panel)
            local tab = f.tabs[1] and f.tabs[1]:GetWidth() or TAB_W -- the art's width, wider in this client
            f.side = DockBeside(f, panel, f.width, tab) or f.side -- the tabs sit on the outer edge
        end
        f.PlaceTabs()
        if spec.onDock then spec.onDock() end
    end

    if panel then
        f:SetFrameLevel(panel:GetFrameLevel() + 6)
        f.pinButton = PinButton(f)
    end
    f:SetScript("OnShow", function() -- one flyout at a time, they sit at the same place
        for _, other in ipairs(all) do if other ~= f then other:Hide() end end
        f.Dock()
        if spec.onShow then spec.onShow() end
    end)
    all[#all + 1] = f
    return f
end

-- docks every flyout again (the fish window moved or changed)
function flyout.DockAll()
    for _, f in ipairs(all) do f.Dock() end
end
fm.DockJournal = flyout.DockAll
