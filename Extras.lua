-- Extras.lua: small things that go with fishing, one module each. With all closed their tabs hang from the lower edge of
-- the fish window. A click opens the page of a module right at the fish window; the tabs then stand at the side of the
-- page, opposite to where the journal and the settings window dock (Flyout.lua). The open tab or the X closes the page
-- and the tabs are back at the fish window. All of it slides: the tabs behind the edge of the fish window, the page out
-- from under it, the tabs out from behind the page; closing runs the same way back. Modules (Camping.lua, ExtraWindow.lua, SkillCheck.lua) add themselves:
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

local TAB_GAP, TAB_X = 0, 24
local REACH = 34 -- how long a closed tab is: the art is pressed to this length (it is longer, the tabs were too high)
-- Where the metal of the frames ends (measured on the art): 0.5 px outside the lower edge of a frame (so does the upper edge
-- of the page), 3 px outside the upper edge of the fish window. The tabs start just under the metal, the page touches it.
local DOCK_BELOW, DOCK_ABOVE = 0, 2
local PAGE_BELOW, PAGE_ABOVE = 1, 3
local SIDE_TOP, SIDE_IN = 6, 2 -- the first side tab under the upper edge of the page, and how far they reach under its metal
local ART_W, ART_H = 43, 50 -- the side tab art when the game does not say (it sets the size of the template)
local ICON = 24
local TITLE_H = 20 -- the name of the module and the X
local PAGE_PAD, PAGE_FOOT = 9 + TITLE_H, 3 -- over and under the content of the page, with the bars of its frame (5 px)
local mods = {}
local holder, page, below, pending, layout
local dock, slot, rail -- the frames that cut off what slides behind an edge: of the tabs, of the page, of the side tabs
local open             -- the module on the page: the chosen one, and while the page closes the one that was
local progress, goal = 0, 0 -- of the slide: 0 = tabs at the fish window, 1 = page open with the tabs at its side
local tabsBelow, pageHeight, tabWide, order = true, 0, ART_W, {}
local DURATION = 0.45  -- seconds for the whole way
local MARGIN = 20      -- what the cutting frames leave free on the sides where nothing is cut

function extras.Add(module) mods[#mods + 1] = module end
function extras.Frame() return holder end -- spans the fish window's width and the tabs or the page (Zen.lua fades it)
function extras.MouseOver() -- the side tabs stand outside of the holder
    if not (holder and holder:IsShown()) then return false end
    if holder:IsMouseOver() then return true end
    for _, module in ipairs(mods) do
        if module.side:IsShown() and module.side:IsMouseOver() then return true end
    end
    return false
end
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

-- the tooltip of a tab: the name of the module and its own lines
local function TabTip(module, tab, anchor)
    tab:SetScript("OnEnter", function(self)
        local lines = { L(module.name) }
        for _, line in ipairs(module.tip and module.tip() or {}) do lines[#lines + 1] = line end
        fm.ShowTip(self, anchor(), lines)
    end)
    tab:SetScript("OnLeave", function() fm.HideTooltip() end)
end

local function Dot(parent)
    local dot = parent:CreateTexture(nil, "OVERLAY", nil, 7)
    dot:SetSize(9, 9)
    dot:SetPoint("TOPRIGHT", -6, -6)
    dot:SetColorTexture(0.9, 0.2, 0.15, 1)
    return dot
end

-- The docking edge of the side tab art is on its left (the art is made for a right edge). Turned by DOCK_UP it points
-- up; mirrored first (as the journal mirrors its tabs for the left edge), it points down. Mirrored, not turned the other
-- way: turned, the light and the dark edge of the art swap sides.
local DOCK_UP = -math.pi / 2

-- A tab at the fish window in the look of the game's side tabs (LargeSideTabButtonTemplate, as on the journal and the
-- options window), turned to hang from its edge. Child frames draw over their parent's art, so icon and dot sit on a
-- frame on top.
local function MakeTab(module, level)
    local b = CreateFrame("Frame", nil, dock, "LargeSideTabButtonTemplate")
    b:SetFrameLevel(level)
    local w, h = b:GetWidth(), b:GetHeight()
    w, h = (w and w > 0) and w or ART_W, (h and h > 0) and h or ART_H
    b.wide = h -- how much of the edge it takes
    b:SetSize(h, REACH) -- lies across: the long side along the edge
    for _, t in ipairs({ b.Background, b.HighlightTexture }) do t:SetSize(REACH, h) end
    b.Icon:Hide()
    b.TabGlow:Hide()
    b.SelectedTexture:Hide()
    local top = CreateFrame("Frame", nil, b)
    top:SetAllPoints()
    top:SetFrameLevel(level + 4)
    b.icon = top:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(ICON, ICON)
    b.icon:SetPoint("CENTER")
    b.icon:SetTexture(module.icon)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.dot = Dot(top)
    b:SetCustomOnMouseUpHandler(function(_, _, upInside) if upInside ~= false then Select(module) end end)
    TabTip(module, b, function() return tabsBelow and "ANCHOR_BOTTOM" or "ANCHOR_TOP" end)
    return b
end

-- the tab of the module at the side of the page, as on the journal
local function MakeSideTab(module, level)
    local b = fm.flyout.MakeTab(rail, { key = module.key, name = L(module.name), icon = module.icon }, function() Select(module) end)
    b:SetFrameLevel(level)
    b.dot = Dot(b)
    TabTip(module, b, function() return b.side == "right" and "ANCHOR_RIGHT" or "ANCHOR_LEFT" end)
    b:Hide()
    return b
end

-- the art turned to the fish window above (isBelow) or below it
local function DressTab(b, isBelow)
    for _, t in ipairs({ b.Background, b.HighlightTexture }) do
        if isBelow then t:SetTexCoord(0, 1, 0, 1) else t:SetTexCoord(1, 0, 0, 1) end
        t:SetRotation(DOCK_UP)
    end
end

-- from the edge of the fish window: where the tabs start, where the page starts, and the height of the whole
local function Dock(isBelow) return isBelow and DOCK_BELOW or DOCK_ABOVE end
local function PageAt(isBelow) return isBelow and PAGE_BELOW or PAGE_ABOVE end
local function Height(isBelow, chosen, pageH)
    return chosen and PageAt(isBelow) + pageH or Dock(isBelow) + REACH
end

-- The side of the page for the tabs: opposite to the journal and the settings window, so neither covers them; the other
-- one when the screen ends there.
local function TabSide(panel, wide)
    local k = panel:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local left, right = panel:GetLeft(), panel:GetRight()
    if fm.flyout.Side(panel, wide) == "left" then
        return right and (right + wide) * k > UIParent:GetWidth() and "left" or "right"
    end
    return left and left - wide < 0 and "right" or "left"
end

local function Build(panel)
    holder = CreateFrame("Frame", "PylosFishingExtraWindow", fm.Root())
    -- under the fish window; the tabs have their own level over both windows
    holder:SetFrameStrata(panel:GetFrameStrata())
    holder:SetFrameLevel(math.max(panel:GetFrameLevel() - 3, 0))
    local function Cutter(level)
        local f = CreateFrame("Frame", nil, holder)
        f:SetFrameLevel(level)
        f:SetClipsChildren(true)
        return f
    end
    dock, slot, rail = Cutter(panel:GetFrameLevel() + 1), Cutter(holder:GetFrameLevel() + 1), Cutter(panel:GetFrameLevel() + 1)
    -- the page: the frame and background of the fish window
    page = CreateFrame("Frame", nil, slot)
    fm.ApplyPanelStyle(page, panel:GetFrameLevel() + 8) -- its edges over the tabs, as those of the fish window
    page:Hide()
    page.title = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    page.title:SetPoint("TOPLEFT", 14, -9)
    local close = CreateFrame("Button", nil, page, "UIPanelCloseButton")
    close:SetSize(20, 20)
    close:SetPoint("TOPRIGHT", -5, -6)
    close:SetScript("OnClick", function()
        fm.db.extrasPage = nil
        extras.Refresh()
    end)
    page.close = close
    for _, module in ipairs(mods) do
        module.button = MakeTab(module, panel:GetFrameLevel() + 2) -- under the metal of the windows
        module.side = MakeSideTab(module, panel:GetFrameLevel() + 2)
        module.frame = CreateFrame("Frame", nil, page)
        module.frame:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -PAGE_PAD)
        module.frame:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, -PAGE_PAD)
        module.frame:SetHeight(1)
        module.Build(module.frame)
        module.frame:Hide()
    end
    holder:Hide()
end

local function SideHeight(tab)
    local h = tab:GetHeight()
    return h and h > 0 and h or ART_H
end

-- the way from a to b of the slide as 0..1, slow at both ends
local function Ease(a, b)
    local u = math.max(0, math.min(1, (progress - a) / (b - a)))
    return u * u * (3 - 2 * u)
end

-- Puts tabs and page where they are at this point of the slide. The tabs go one shortly after the other.
local function Slide()
    local panel = fm.PanelFrame()
    local later = 0.08 / math.max(1, #order - 1)
    for i, module in ipairs(order) do
        local wait = (i - 1) * later
        local b, away = module.button, Ease(wait, 0.27 + wait)
        local out = tabsBelow and 1 or -1
        b:SetShown(away < 1)
        b:SetPoint(tabsBelow and "TOPLEFT" or "BOTTOMLEFT", dock, tabsBelow and "TOPLEFT" or "BOTTOMLEFT",
            TAB_X + (i - 1) * (b.wide + TAB_GAP), out * away * REACH)
        local tab, there = module.side, Ease(0.65 + wait, 0.92 + wait)
        local x, y = (1 - there) * tabWide, -SIDE_TOP - (i - 1) * SideHeight(tab)
        tab:SetShown(there > 0)
        if tab.side == "right" then tab:SetPoint("TOPLEFT", rail, "TOPLEFT", -x, y) else tab:SetPoint("TOPRIGHT", rail, "TOPRIGHT", x, y) end
    end
    if open then
        local hidden = (1 - Ease(0.2, 0.75)) * (pageHeight + MARGIN)
        local y = below and hidden - PAGE_BELOW or PAGE_ABOVE - hidden
        page:SetPoint(below and "TOPLEFT" or "BOTTOMLEFT", panel, below and "BOTTOMLEFT" or "TOPLEFT", 0, y)
        page:SetPoint(below and "TOPRIGHT" or "BOTTOMRIGHT", panel, below and "BOTTOMRIGHT" or "TOPRIGHT", 0, y)
    end
end

-- Tabs and page on the side of the fish window with room (each its own: the tabs need less); the holder is as wide as
-- the fish window. Only when something changed.
local function Place(panel, side)
    local keys = { tostring(tabsBelow), tostring(below), open and open.key or "-", pageHeight, side or "-" }
    for _, module in ipairs(order) do keys[#keys + 1] = module.key end
    local key = table.concat(keys, ",")
    if key == layout then return end
    layout = key
    -- `f` over the full width of the fish window, from `gap` outside of its lower or upper edge
    local function Hang(f, isBelow, gap, more, height)
        f:ClearAllPoints()
        f:SetPoint(isBelow and "TOPLEFT" or "BOTTOMLEFT", panel, isBelow and "BOTTOMLEFT" or "TOPLEFT", -more, isBelow and -gap or gap)
        f:SetPoint(isBelow and "TOPRIGHT" or "BOTTOMRIGHT", panel, isBelow and "BOTTOMRIGHT" or "TOPRIGHT", more, isBelow and -gap or gap)
        f:SetHeight(height)
    end
    Hang(holder, below, 0, 0, Height(below, open, pageHeight))
    Hang(dock, tabsBelow, Dock(tabsBelow), 0, REACH + MARGIN)
    Hang(slot, below, below and 0 or PAGE_ABOVE - 1, MARGIN, pageHeight + 2 * MARGIN)
    page:ClearAllPoints()
    page:SetHeight(math.max(1, pageHeight))
    for _, module in ipairs(mods) do
        module.button:ClearAllPoints()
        module.side:ClearAllPoints()
        if side and module.side.side ~= side then module.side.ApplySide(side) end
    end
    if side then -- beside the page, from just under its metal
        rail:ClearAllPoints()
        local y = below and -PAGE_BELOW or 0
        if side == "right" then rail:SetPoint("TOPLEFT", holder, "TOPRIGHT", -SIDE_IN, y) else rail:SetPoint("TOPRIGHT", holder, "TOPLEFT", SIDE_IN, y) end
        rail:SetSize(tabWide + MARGIN, pageHeight)
    end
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
    local first, last, chosen, still = {}, {}, nil, false
    for _, module in ipairs(mods) do
        if module.visible() then
            local into = module.last and last or first -- side by side from the left, the tabs with `last` at the end
            into[#into + 1] = module
            local token = module.autoOpen and module.autoOpen()
            fm.db.extrasAuto = fm.db.extrasAuto or {}
            if token and fm.db.extrasAuto[module.key] ~= token then -- once for each token: closing it again keeps it closed
                fm.db.extrasAuto[module.key] = token
                fm.db.extrasPage = module.key
            end
            if module.key == fm.db.extrasPage then chosen = module end
            still = still or module == open
        else
            module.button:Hide()
            module.side:Hide()
        end
    end
    for _, module in ipairs(last) do first[#first + 1] = module end
    order = first
    goal = chosen and 1 or 0
    if not (panel:IsShown() and #order > 0) then holder:Hide() return end
    if not holder:IsShown() or (open and not chosen and not still) then progress = goal end -- it comes as it is, without a slide
    if chosen then open = chosen elseif progress == 0 then open = nil end
    -- the open page is not hidden and shown again: its tooltip would blink
    for _, module in ipairs(mods) do module.frame:SetShown(module == open) end
    -- room under the fish window, else above it
    local room = panel:GetBottom()
    local function Fits(module) return not room or room >= Height(true, module, pageHeight) end
    local side
    if open then
        page.title:SetText(L(open.name))
        pageHeight = math.max(PAGE_PAD + open.Draw(open.frame) + PAGE_FOOT, 2 * SIDE_TOP + #order * SideHeight(open.side)) -- the tabs need room
        local wide = open.side:GetWidth()
        tabWide = wide and wide > 0 and wide or ART_W
        side = TabSide(panel, tabWide)
    else
        pageHeight = 0
    end
    tabsBelow = Fits(nil)
    below = Fits(open)
    Place(panel, side)
    page:SetShown(open ~= nil)
    Slide()
    -- the page has its width only now: draw once more, or the icons move into place a second later
    if open then open.Draw(open.frame) end
    for _, module in ipairs(order) do
        local on = module == chosen
        local idle = module.inactive and module.inactive() and true or false -- greyed out: nothing to do now
        local dot = not on and module.attention and module.attention() and true or false
        DressTab(module.button, tabsBelow)
        module.side:SetChecked(on)
        for b, icon in pairs({ [module.button] = module.button.icon, [module.side] = module.side.Icon }) do
            if module.item then icon:SetTexture(fm.ItemIcon(module.item) or module.icon) end -- the icon of an item, once the game knows it
            if icon.SetDesaturated then icon:SetDesaturated(idle) end
            icon:SetAlpha(idle and 0.45 or on and 1 or 0.8)
            b.dot:SetShown(dot)
        end
    end
    holder:SetScale(panel:GetScale())
    holder:Show()
    if progress ~= goal then holder:SetScript("OnUpdate", extras.Step) end
end

-- each frame while something slides; a long frame (the first drawing of a page) does not jump
function extras.Step(_, elapsed)
    if InCombatLockdown() then return end
    local step = math.min(elapsed, 0.05) / DURATION
    progress = progress < goal and math.min(goal, progress + step) or math.max(goal, progress - step)
    Slide()
    if progress == goal then
        holder:SetScript("OnUpdate", nil)
        extras.Refresh() -- closed: the page goes, the holder is as high as the tabs
    end
end

fm.OnTick(extras.Refresh)
fm.On("BAG_UPDATE_DELAYED", extras.Refresh)
fm.On("PLAYER_REGEN_DISABLED", function() -- comes just before the buttons are locked: to the end of the slide at once
    if holder and progress ~= goal then
        progress = goal
        holder:SetScript("OnUpdate", nil)
        extras.Refresh()
    end
end)
fm.On("PLAYER_REGEN_ENABLED", function() if pending then extras.Refresh() end end)
