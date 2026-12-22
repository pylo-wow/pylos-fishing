-- Extras.lua: small things that go with fishing, one module each. Their tabs, small ones, stand at the lower right of the
-- fish window. A click opens the page of a module under the fish window, as far from it as the journal is; it slides
-- out from behind it and back. The open tab or the X closes it. Modules (Camping.lua, ExtraWindow.lua, SkillCheck.lua)
-- add themselves:
--   fm.extras.Add{ key, name, icon, visible = function() return bool end, attention = function() return bool end (optional: a
--                  dot on the tab), autoOpen = function() return token end (optional: the page opens by itself once for each
--                  token, a string such as the day; nil = not now), inactive = function() return bool end (optional: the icon is
--                  greyed out), last = true (optional: the tab stands last), item = item id (optional: the tab shows its icon, `icon` until it is known), tip = function() return { line, ... } end (optional: more lines in the tab's tooltip),
--                  Build = function(content) end,
--                  Draw = function(content) return height end }
-- `content` is the frame of the module in the page window; Draw fills it and says how high it needs to be.
-- Under the fish window when the screen has room there, else the same turned over above it. The page may hold secure
-- buttons (use buttons): size, place and what is shown change only out of combat.
local _, fm = ...
local L = fm.L
local extras = {}
fm.extras = extras

local TAB_SCALE = 0.75 -- of the side tabs of the journal
local TAB_GAP = 6 -- between two tabs
local TAB_LOW, TAB_IN = 10, 2 -- the last tab over the lower edge of the fish window; how far they reach under its metal
local ART_W, ART_H = 43, 50 -- the side tab art when the game does not say (it sets the size of the template)
local TITLE_H = 20 -- the name of the module and the X
local PAGE_PAD, PAGE_FOOT = 9 + TITLE_H, 3 -- over and under the content of the page, with the bars of its frame (5 px)
local mods = {}
local holder, page, slot, pending, layout -- slot: cuts off what of the page is still behind the fish window
local below = true
local open             -- the module on the page: the chosen one, and while the page closes the one that was
local progress, goal = 0, 0 -- of the slide: 0 = closed, 1 = open
local pageHeight, order = 0, {}
local DURATION = 0.25  -- seconds for the slide
local MARGIN = 20      -- what the slot leaves free around the page

function extras.Add(module) mods[#mods + 1] = module end
function extras.Frame() return holder end -- the page's place, and the parent of the tabs (Zen.lua fades it)
function extras.MouseOver() -- the tabs stand outside of the holder
    if not (holder and holder:IsShown()) then return false end
    if holder:IsMouseOver() then return true end
    for _, module in ipairs(mods) do
        if module.button:IsShown() and module.button:IsMouseOver() then return true end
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

-- a tab of the module at the fish window, the one of the journal (Flyout.lua) but smaller
local function MakeTab(module, level)
    local b = fm.flyout.MakeTab(holder, { key = module.key, name = L(module.name), icon = module.icon }, function() Select(module) end)
    b.ApplySide("right")
    b:SetScale(TAB_SCALE)
    b:SetFrameLevel(level)
    b.dot = b:CreateTexture(nil, "OVERLAY", nil, 7)
    b.dot:SetSize(14, 14)
    b.dot:SetPoint("TOPRIGHT", -4, -4)
    b.dot:SetColorTexture(0.9, 0.2, 0.15, 1)
    b:SetScript("OnEnter", function(self)
        local lines = { L(module.name) }
        for _, line in ipairs(module.tip and module.tip() or {}) do lines[#lines + 1] = line end
        fm.ShowTip(self, "ANCHOR_RIGHT", lines)
    end)
    return b
end

local function TabSize(tab) -- on the screen of the fish window
    local w, h = tab:GetWidth(), tab:GetHeight()
    return (w and w > 0 and w or ART_W) * TAB_SCALE, (h and h > 0 and h or ART_H) * TAB_SCALE
end

local function Build(panel)
    holder = CreateFrame("Frame", "PylosFishingExtraWindow", fm.Root())
    -- under the fish window; the tabs have their own level, under its metal
    holder:SetFrameStrata(panel:GetFrameStrata())
    holder:SetFrameLevel(math.max(panel:GetFrameLevel() - 3, 0))
    slot = CreateFrame("Frame", nil, holder)
    slot:SetClipsChildren(true)
    -- the page: the frame and background of the fish window
    page = CreateFrame("Frame", nil, slot)
    fm.ApplyPanelStyle(page, panel:GetFrameLevel() + 8)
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
        module.button = MakeTab(module, panel:GetFrameLevel() + 2)
        module.frame = CreateFrame("Frame", nil, page)
        module.frame:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -PAGE_PAD)
        module.frame:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, -PAGE_PAD)
        module.frame:SetHeight(1)
        module.Build(module.frame)
        module.frame:Hide()
    end
    extras.room = math.ceil(TabSize(mods[1].button)) - TAB_IN -- the journal keeps clear of the tabs (Flyout.lua)
    panel:SetClampRectInsets(0, extras.room, 0, 0) -- and the edge of the screen too
    holder:Hide()
end

-- puts the page where it is at this point of the slide, slow at both ends
local function Slide()
    if not open then return end
    local panel, gap = fm.PanelFrame(), fm.flyout.GAP
    local hidden = (1 - progress * progress * (3 - 2 * progress)) * (gap + pageHeight + MARGIN)
    local y = below and hidden - gap or gap - hidden
    page:SetPoint(below and "TOPLEFT" or "BOTTOMLEFT", panel, below and "BOTTOMLEFT" or "TOPLEFT", 0, y)
    page:SetPoint(below and "TOPRIGHT" or "BOTTOMRIGHT", panel, below and "BOTTOMRIGHT" or "TOPRIGHT", 0, y)
end

-- The tabs at the right edge of the fish window, the page under it or over it. Only when something changed.
local function Place(panel)
    local gap = fm.flyout.GAP
    local _, tabH = TabSize(mods[1].button)
    tabH = tabH + TAB_GAP
    local tall = panel:GetHeight()
    local fits = not tall or tall >= #order * tabH + 2 * TAB_LOW -- else (folded) from its upper edge down
    local keys = { tostring(fits), tostring(below), open and open.key or "-", pageHeight }
    for _, module in ipairs(order) do keys[#keys + 1] = module.key end
    local key = table.concat(keys, ",")
    if key == layout then return end
    layout = key
    for i, module in ipairs(order) do
        local b = module.button
        b:ClearAllPoints() -- the offsets of a scaled frame are in its own scale
        if fits then b:SetPoint("BOTTOMLEFT", panel, "BOTTOMRIGHT", -TAB_IN / TAB_SCALE, (TAB_LOW + (#order - i) * tabH) / TAB_SCALE)
        else b:SetPoint("TOPLEFT", panel, "TOPRIGHT", -TAB_IN / TAB_SCALE, -(TAB_LOW + (i - 1) * tabH) / TAB_SCALE) end
    end
    -- `f` from the lower or upper edge of the fish window on, over its width
    local function Hang(f, more, height)
        f:ClearAllPoints()
        f:SetPoint(below and "TOPLEFT" or "BOTTOMLEFT", panel, below and "BOTTOMLEFT" or "TOPLEFT", -more, 0)
        f:SetPoint(below and "TOPRIGHT" or "BOTTOMRIGHT", panel, below and "BOTTOMRIGHT" or "TOPRIGHT", more, 0)
        f:SetHeight(height)
    end
    Hang(holder, 0, open and gap + pageHeight or 1)
    Hang(slot, MARGIN, gap + pageHeight + MARGIN)
    page:ClearAllPoints()
    page:SetHeight(math.max(1, pageHeight))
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
        panel:HookScript("OnSizeChanged", extras.Refresh)
    end
    local first, last, chosen, still = {}, {}, nil, false
    for _, module in ipairs(mods) do
        if module.visible() then
            local into = module.last and last or first -- from the top down, the tabs with `last` at the end
            into[#into + 1] = module
            local token = module.autoOpen and module.autoOpen()
            fm.db.extrasAuto = fm.db.extrasAuto or {}
            if token and fm.db.extrasAuto[module.key] ~= token then -- once for each token: closing it again keeps it closed
                fm.db.extrasAuto[module.key] = token
                fm.db.extrasPage = module.key
            end
            if module.key == fm.db.extrasPage then chosen = module end
            still = still or module == open
        end
        module.button:SetShown(module.visible() and true or false)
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
    pageHeight = 0
    if open then
        page.title:SetText(L(open.name))
        pageHeight = PAGE_PAD + open.Draw(open.frame) + PAGE_FOOT
        local room = panel:GetBottom()
        below = not room or room >= fm.flyout.GAP + pageHeight
    end
    Place(panel)
    page:SetShown(open ~= nil)
    Slide()
    -- the page has its width only now: draw once more, or the icons move into place a second later
    if open then open.Draw(open.frame) end
    for _, module in ipairs(order) do
        local on = module == chosen
        local idle = module.inactive and module.inactive() and true or false -- greyed out: nothing to do now
        local dot = not on and module.attention and module.attention() and true or false
        local b = module.button
        b:SetChecked(on)
        if module.item then b.Icon:SetTexture(fm.ItemIcon(module.item) or module.icon) end -- the icon of an item, once the game knows it
        if b.Icon.SetDesaturated then b.Icon:SetDesaturated(idle) end
        b.Icon:SetAlpha(idle and 0.45 or on and 1 or 0.8)
        b.dot:SetShown(dot)
    end
    holder:SetScale(panel:GetScale())
    holder:Show()
    if progress ~= goal then holder:SetScript("OnUpdate", extras.Step) end
end

-- each frame while the page slides; a long frame (the first drawing of a page) does not jump
function extras.Step(_, elapsed)
    if InCombatLockdown() then return end
    local step = math.min(elapsed, 0.05) / DURATION
    progress = progress < goal and math.min(goal, progress + step) or math.max(goal, progress - step)
    Slide()
    if progress == goal then
        holder:SetScript("OnUpdate", nil)
        extras.Refresh() -- closed: the page goes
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
