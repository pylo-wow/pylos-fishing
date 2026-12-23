-- The fish window: start/stop button, zone with skill bar, session, caught items.
-- Every block can be folded.
--
-- Layout: one pass (Layout) stacks the blocks from the top with a running y. Everything is anchored to the
-- window frame by offset, because protected buttons (the use-icons, the container button) refuse anchors on
-- frames that are not part of the window. Layout is skipped in combat; texts still update.

local _, fm = ...
local L, LF = fm.L, fm.LF

local WIDTH, PAD = 300, 14
local INNER = WIDTH - 2 * PAD
local INSET = 3-- the art of the heading bars ends inside their width
local BODY = INNER - 2 * INSET     -- what stands under a bar
local BAR_INSET = 5                -- the zone block stands this much further in on both sides, in line with the heading bars
local HEAD_H = 24                  -- height of a block heading (a category bar)
local GAP = 6                      -- space between two blocks
local TOP = 62                     -- the blocks start under the portrait
local BUTTON_X = 64                -- the mode and immersion buttons start beside it
local HALF = math.floor((WIDTH - BUTTON_X - PAD - 4) / 2)
local GREY = "|cff999999"
local PLUS, MINUS = "Interface/Buttons/UI-PlusButton-Up", "Interface/Buttons/UI-MinusButton-Up"
local SORT_W, GROUPS_W, EACH_W = 47, 62, 50 -- the row above the list: three joined chips, two check boxes at the right end
local SESSION_H = 76                 -- the session figures: two rows of three columns (label over figure)
local STAT_W = math.floor(BODY / 3)           -- the three figures share the width evenly, each centred in its third
local CHIP_H = 16                    -- height of the chips above the caught list
local ROW_H = 18                     -- height of a line in the caught list (a 14 px icon plus air)
local MIN_LINES, MAX_LINES = 5, 20     -- lines of the caught list shown at once (setting catchLines); more rows scroll with the mouse wheel
local function Lines()
    local n = tonumber(fm.db and fm.db.catchLines) or MIN_LINES
    return math.max(MIN_LINES, math.min(MAX_LINES, math.floor(n + 0.5)))
end
local PER_HOUR_SECONDS = 60        -- gold and catches per hour only change this often (they jump with every catch) ...
local PER_HOUR_FRESH = 10 * 60     -- ... but in the first minutes since the first cast with every catch

local panel
local parts = {}                   -- the pieces of the window by name
local pendingMode                  -- mode changed in combat: handled when it ends

--------------------------------------------------------------------
-- Building
--------------------------------------------------------------------

-- A heading like a category of the Skills window; a click folds the block (db[flag]), not in combat (the icons
-- are protected).
local function FoldHead(label, flag, what)
    local h = CreateFrame("Button", nil, panel, "SkillsHeaderTemplate") -- its click acts on your skills: replaced
    h:SetSize(INNER, HEAD_H)
    fm.StretchArt(h)
    h.Name:SetText(L(label))
    h.flag = flag
    h:SetScript("OnClick", function()
        if InCombatLockdown() then fm.Print(LF("The %s cannot be folded in combat.", L(what))) return end
        fm.db[flag] = not fm.db[flag]
        fm.Redraw()
    end)
    h:SetScript("OnEnter", function(self)
        local GameTooltip = fm.Tooltip()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(LF(fm.db[flag] and "Click to show %s" or "Click to fold %s", L(what)), 1, 1, 1)
        GameTooltip:Show()
    end)
    h:SetScript("OnLeave", function() fm.HideTooltip() end)
    return h
end

local function Text(width, justify, spacing, parent)
    local fs = (parent or panel):CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetWidth(width)
    fs:SetJustifyH(justify or "LEFT")
    fs:SetJustifyV("TOP")
    fs:SetSpacing(spacing or 2)
    return fs
end

-- A small picture button at the right end of the session heading.
local function SessionButton(texture, x, onClick, title, tip)
    local b = CreateFrame("Button", nil, panel)
    b:SetSize(16, 16)
    b:SetNormalTexture(texture)
    b:SetHighlightTexture("Interface/Buttons/UI-Common-MouseHilight", "ADD")
    b.x = x
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self)
        fm.ShowTip(self, "ANCHOR_TOP", { title, { tip, 1, 0.82, 0, true } })
    end)
    b:SetScript("OnLeave", function() fm.HideTooltip() end)
    return b
end

-- Where the window sits: the saved position of the current mode (immersion mode may have its own), else the normal one.
function fm.PlacePanel()
    if not panel then return end
    local pos = fm.char[fm.PosField("windowPos")] or fm.char.windowPos
    local k = fm.WindowScale()
    panel:SetScale(k)
    panel:ClearAllPoints()
    if pos then panel:SetPoint(pos[1], UIParent, pos[2], pos[3] / k, pos[4] / k)
    else panel:SetPoint("TOPRIGHT", UIParent, "RIGHT", -60 / k, 150 / k) end
    if fm.DockJournal then fm.DockJournal() end
end

-- The window hangs by its top edge: when its height changes only the bottom moves. Anchors the window to its top
-- left corner where it stands and saves that (a position saved by the game after a drag, or an older one, may be
-- anchored at the middle or the bottom).
function fm.AnchorPanelTop()
    local left, top = panel:GetLeft(), panel:GetTop()
    if not left or not top then return end
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    local k = fm.WindowScale()
    fm.char[fm.PosField("windowPos")] = { "TOPLEFT", "BOTTOMLEFT", left * k, top * k }
end

-- The hover light of a row or chip: a flat, faint white (the glow texture of the game looks like a blue smear when
-- it is stretched over a row).
local function FlatHighlight(button)
    button:SetHighlightTexture("Interface/Buttons/WHITE8x8", "ADD")
    local tex = button:GetHighlightTexture()
    if tex and tex.SetVertexColor then tex:SetVertexColor(1, 1, 1, 0.1) end
end

local function BuildWindow()
    panel = CreateFrame("Frame", "PylosFishingPanel", fm.Root(), "PortraitFrameTemplate")
    panel:SetSize(WIDTH, 400)
    -- the layer of the bags (MEDIUM); journal and settings inherit it. A click raises the
    -- window above a bag, a click on the bag raises the bag (both top level). Tried in game with Baganator.
    panel:SetFrameStrata("MEDIUM")
    panel:SetToplevel(true)
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    -- the window holds protected buttons: not movable or hideable in combat
    panel:SetScript("OnDragStart", function(self) if not InCombatLockdown() then self:StartMoving() end end)
    panel:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        fm.AnchorPanelTop()
        if fm.DockJournal then fm.DockJournal() end -- the journal goes to the side with room
    end)
    panel:SetTitle("Pylos Fishing")
    panel:SetPortraitToAsset("Interface/Icons/Trade_Fishing")
    -- The portrait is a button with a life of its own. The icon sits in a round window the size of the ring and never
    -- leaves it: under the mouse it zooms in, turns over like a card from the fishing icon to a book and lights up gold; pressed, it
    -- sinks and dims; on release it springs back with a flash. A left click opens the journal, a right click the options; a drag on it still moves the window.
    local WINDOW = 56 -- the round window: what the template's portrait showed
    local portrait = CreateFrame("Button", nil, panel)
    portrait:SetPoint("CENTER", panel, "TOPLEFT", 26, -22) -- the middle of the template's portrait
    portrait:SetSize(WINDOW, WINDOW)
    portrait:SetFrameLevel(450) -- above the portrait ring of the template (level 400)
    portrait:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    portrait:RegisterForDrag("LeftButton")
    local template = type(panel.PortraitContainer) == "table" and panel.PortraitContainer.portrait
    if template then template:SetAlpha(0) end -- the button draws the icon itself
    local mask = portrait:CreateMaskTexture()
    mask:SetTexture("Interface/CharacterFrame/TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetPoint("CENTER")
    mask:SetSize(WINDOW, WINDOW)
    local disc = portrait:CreateTexture(nil, "ARTWORK", nil, -1) -- one even dark ground under the icon, also while it turns
    disc:SetAllPoints(portrait)
    disc:SetColorTexture(0.07, 0.06, 0.05, 1)
    disc:AddMaskTexture(mask)
    local icon = portrait:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("CENTER")
    icon:SetTexture("Interface/Icons/Trade_Fishing")
    icon:SetTexCoord(0.04, 0.96, 0.04, 0.96) -- without the icon's own edge
    icon:AddMaskTexture(mask)
    local round = portrait:CreateMaskTexture() -- the icon is round itself: no square corners, however far it is zoomed out
    round:SetTexture("Interface/CharacterFrame/TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    round:SetAllPoints(icon)
    icon:AddMaskTexture(round)
    local light = portrait:CreateTexture(nil, "OVERLAY") -- gold light over the icon, and the flash of a click
    light:SetAllPoints(portrait)
    light:SetTexture("Interface/Buttons/WHITE8x8")
    light:SetBlendMode("ADD")
    light:SetVertexColor(1, 0.78, 0.3)
    light:SetAlpha(0)
    light:AddMaskTexture(mask)
    local IDLE, HOT, PRESSED = 0.78, 0.9, 0.7 -- zoom of the icon in its window: zoomed out, so the whole picture is seen
    local FISH, BOOK = "Interface/Icons/Trade_Fishing", "Interface/Icons/INV_Misc_Book_09"
    local zoom, speed, shade, shine, flash, turn = IDLE, 0, 1, 0, 0, 0 -- zoom and its speed; brightness; gold light; flash; 0 fishing icon .. 1 book
    local hover, down, face = false, false, FISH
    local function Draw()
        local width = math.max(0.03, math.abs(math.cos(math.pi * turn))) -- the card seen edge-on halfway
        local now = turn >= 0.5 and BOOK or FISH
        if now ~= face then face = now; icon:SetTexture(face) end
        icon:SetSize(WINDOW * zoom * width, WINDOW * zoom)
        icon:SetVertexColor(shade, shade, shade)
        light:SetAlpha(math.min(1, shine * 0.22 + flash))
    end
    local function Move(_, elapsed) -- a spring for the zoom, easing for the rest
        elapsed = math.min(elapsed, 0.05)
        local goal = down and PRESSED or (hover and HOT or IDLE)
        speed = speed + ((goal - zoom) * 300 - speed * 14) * elapsed
        zoom = zoom + speed * elapsed
        local ease = 1 - math.exp(-12 * elapsed)
        shade = shade + ((down and 0.6 or 1) - shade) * ease
        shine = shine + ((hover and not down and 1 or 0) - shine) * ease
        flash = flash * math.exp(-7 * elapsed)
        turn = turn + ((hover and 1 or 0) - turn) * (1 - math.exp(-11 * elapsed))
        Draw()
        if hover and not down and flash < 0.01 and math.abs(zoom - HOT) < 0.002 and math.abs(speed) < 0.02 and turn > 0.99 and shine > 0.99 then
            turn, shine = 1, 1
            Draw()
            portrait:SetScript("OnUpdate", nil)
        elseif not hover and not down and flash < 0.01 and math.abs(zoom - IDLE) < 0.002 and math.abs(speed) < 0.02
            and shine < 0.01 and turn < 0.01 then
            zoom, speed, flash, turn = IDLE, 0, 0, 0
            Draw()
            portrait:SetScript("OnUpdate", nil)
        end
    end
    local function Wake() portrait:SetScript("OnUpdate", Move) end
    Draw()
    portrait:SetScript("OnEnter", function(self)
        hover = true; Wake()
        fm.ShowTip(self, "ANCHOR_RIGHT", { L("Journal"), { L("Click to open the journal."), 1, 0.82, 0, true }, { L("Right click: options."), 0.7, 0.7, 0.7, true } })
    end)
    portrait:SetScript("OnLeave", function() hover, down = false, false; Wake(); fm.HideTooltip() end)
    portrait:SetScript("OnMouseDown", function() down = true; Wake() end)
    portrait:SetScript("OnMouseUp", function() down = false; flash = 0.45; Wake() end)
    portrait:SetScript("OnClick", function(_, which)
        if which == "RightButton" then fm.settings.Toggle() else fm.ToggleJournal() end
    end)
    portrait:SetScript("OnDragStart", function() down = false; Wake(); panel:GetScript("OnDragStart")(panel) end)
    portrait:SetScript("OnDragStop", function() panel:GetScript("OnDragStop")(panel) end)
    fm.SkillsBackground(panel)
    -- positioned first: a window without an anchor is invisible, so a later error must not leave it that way
    fm.PlacePanel()

    local close = panel.CloseButton
    close:SetScript("OnClick", function()
        if InCombatLockdown() then fm.Print(L("The window has to stay open until the fight is over.")) return end
        panel:Hide()
    end)
    -- folds the window to the mode and immersion buttons (db.windowFolded)
    parts.fold = CreateFrame("Button", nil, panel)
    local cw, ch = close:GetWidth(), close:GetHeight() -- exactly as big as the close button
    parts.fold:SetSize(type(cw) == "number" and cw > 0 and cw or 24, type(ch) == "number" and ch > 0 and ch or 24)
    parts.fold:SetPoint("RIGHT", close, "LEFT", 0, 0)
    parts.fold:SetFrameLevel(510) -- the level of the title bar, else its art covers the button
    if parts.fold.SetHighlightAtlas then parts.fold:SetHighlightAtlas("RedButton-Highlight", "ADD")
    else parts.fold:SetHighlightTexture("Interface/Buttons/UI-Common-MouseHilight", "ADD") end
    parts.fold:SetScript("OnClick", function()
        if InCombatLockdown() then fm.Print(L("Folding has to wait until the fight is over.")) return end
        fm.db.windowFolded = not fm.db.windowFolded
        fm.Redraw()
    end)
    parts.fold:SetScript("OnEnter", function(self)
        fm.ShowTip(self, "ANCHOR_TOP", { L(fm.db.windowFolded and "Unfold the window" or "Fold the window"), { L("Only the fishing mode and immersion buttons stay."), 1, 0.82, 0, true } })
    end)
    parts.fold:SetScript("OnLeave", function() fm.HideTooltip() end)

    parts.mode = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    parts.mode:SetSize(HALF, 22)
    parts.mode:SetPoint("TOPLEFT", BUTTON_X, -30)
    parts.mode:SetNormalFontObject("GameFontNormalSmall") -- the button is narrow beside the portrait
    parts.mode:SetScript("OnClick", function() fm.mode.Toggle() end)
    -- immersion mode (the game interface hidden, see Zen.lua) next to it
    parts.immersion = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    parts.immersion:SetSize(HALF, 22)
    parts.immersion:SetPoint("TOPLEFT", BUTTON_X + HALF + 4, -30)
    parts.immersion:SetNormalFontObject("GameFontNormalSmall")
    -- right click = start it together with fishing mode (db.zenAuto), shown as "auto"
    parts.immersion:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    parts.immersion:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            fm.db.zenAuto = not fm.db.zenAuto
            fm.Print(L(fm.db.zenAuto and "Immersion mode starts together with fishing mode." or "Immersion mode no longer starts with fishing mode."))
            fm.Redraw()
            if self:IsMouseOver() then self:GetScript("OnEnter")(self) end -- the tooltip shows the new state
        else
            fm.SwitchImmersion()
        end
    end)
    parts.immersion:SetScript("OnEnter", function(self)
        fm.ShowTip(self, "ANCHOR_TOP", { "Immersion mode", { "Hides the whole game interface like Alt+Z, except this window and the cast timer, and the names over players and creatures. Esc or Alt+Z brings it back.", 1, 0.82, 0, true },
            { "Left click: switch it on or off.", 1, 1, 1 },
            { LF("Right click: start it together with fishing mode. Now: %s.", L(fm.db.zenAuto and "on" or "off")), 1, 1, 1, true } })
    end)
    parts.immersion:SetScript("OnLeave", function() fm.HideTooltip() end)

    parts.zoneHead = FoldHead("Zone", "zoneCollapsed", "zone")
    parts.zonePercent = Text(40, "RIGHT", nil, parts.zoneHead)
    parts.zonePercent:SetPoint("RIGHT", parts.zoneHead, "RIGHT", -26, 0) -- left of the +/-
    parts.zoneTitle = Text(INNER - 116, "LEFT", nil, parts.zoneHead) -- on the bar, so its child
    parts.zoneTitle:SetPoint("LEFT", parts.zoneHead.Name, "RIGHT", 8, 0)
    parts.zoneTitle:SetWordWrap(false) -- one line, the bar is not higher
    parts.zone = fm.CreateZoneBlock(panel, BODY - 2 * BAR_INSET)

    parts.sessionHead = FoldHead("Session", "sessionCollapsed", "session")
    parts.sessionHead:SetScript("OnEnter", function(self) -- the bar holds the times: the tooltip explains them
        fm.ShowTip(self, "ANCHOR_RIGHT", fm.SessionTip(fm.session))
    end)
    parts.sessionTime = Text(150, "LEFT", nil, parts.sessionHead)
    parts.sessionTime:SetPoint("LEFT", parts.sessionHead.Name, "RIGHT", 8, 0)
    parts.sessionTime:SetPoint("RIGHT", parts.sessionHead, "RIGHT", -46, 0) -- up to the reset button
    parts.sessionTime:SetWordWrap(false) -- one line, the bar is not higher
    -- the figures of the session: caught, misses and their share of both; under them the catches per hour of
    -- fishing, what a catch was worth on average and what the supplies cost
    for i, label in ipairs({ "Caught", "Misses", "Miss rate", "Catches/h", "Value/catch", "Used up" }) do
        parts["statLabel" .. i] = Text(STAT_W, "CENTER")
        parts["statLabel" .. i]:SetText(GREY .. L(label) .. "|r")
        parts["statLabel" .. i]:SetWordWrap(false)
        local value = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        value:SetSize(STAT_W, 16)
        value:SetJustifyH("CENTER")
        value:SetWordWrap(false)
        parts["statValue" .. i] = value
    end
    parts.reset = SessionButton("Interface/TimeManager/ResetButton", 0, function()
        fm.NewSession() -- the old session ends
        fm.Redraw()
    end, "New session", "Ends the current session and starts a new one.")
    parts.reset:SetFrameLevel(parts.sessionHead:GetFrameLevel() + 2) -- on the bar

    parts.caughtHead = FoldHead("Caught", "caughtCollapsed", "caught list")
    parts.caughtValue = Text(178, "LEFT", nil, parts.caughtHead)
    parts.caughtValue:SetPoint("LEFT", parts.caughtHead.Name, "RIGHT", 8, 0)
    parts.caughtValue:SetWordWrap(false)

    -- every line of the list is a cell of its own at a fixed pitch: three texts with several lines would drift apart
    -- as soon as the name lines (with icons) are taller than the others
    parts.cells = {}
    parts.collapsed = {}                 -- heads ("g:fish") and containers (item id) folded in the list
    -- the bar behind a row: its length is the share of the biggest row
    local function NewBar()
        local bar = panel:CreateTexture(nil, "ARTWORK")
        bar:SetHeight(ROW_H - 2)
        bar:SetColorTexture(0, 0, 0, 0)
        return bar
    end
    -- the area of a row: click folds a head or container, shift-click links the item, hover shows the tooltip
    local function NewHit()
        local hit = CreateFrame("Button", nil, panel)
        hit:SetSize(BODY, ROW_H)
        FlatHighlight(hit)
        hit:SetScript("OnClick", function(self) fm.CatchRowClick(self.idx) end)
        hit:SetScript("OnEnter", function(self) fm.CatchRowTip(self, self.idx) end)
        hit:SetScript("OnLeave", function() fm.HideTooltip() end)
        return hit
    end
    local function Cell(width, justify)
        local fs = Text(width, justify)
        fs:SetHeight(ROW_H)
        fs:SetJustifyV("MIDDLE")
        fs:SetWordWrap(false)
        return fs
    end
    parts.scroll, parts.total = 0, 0     -- rows scrolled off the top, rows in all
    parts.listBox = CreateFrame("Frame", "PylosFishingCaughtList", panel) -- the area of the list, for the mouse wheel
    parts.listBox:SetSize(BODY, Lines() * ROW_H)
    parts.track = panel:CreateTexture(nil, "ARTWORK")
    parts.track:SetColorTexture(1, 1, 1, 0.08)
    parts.thumb = panel:CreateTexture(nil, "OVERLAY")
    parts.thumb:SetColorTexture(1, 0.82, 0, 0.6)
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel", function(_, delta)
        if not (parts.listBox:IsShown() and parts.listBox:IsMouseOver()) then return end
        local maxScroll = math.max(0, parts.total - Lines())
        local scroll = math.max(0, math.min(maxScroll, parts.scroll - delta))
        if scroll ~= parts.scroll then parts.scroll = scroll; fm.Redraw() end
    end)
    -- the cells follow the setting: more are made when it grows, the extra ones wait hidden in a pool
    parts.cellPool = {}
    function parts.FitCells()
        local want = Lines()
        while #parts.cells < want do
            parts.cells[#parts.cells + 1] = table.remove(parts.cellPool) or { name = Cell(BODY - 126), value = Cell(82, "RIGHT"), count = Cell(36, "RIGHT"), bar = NewBar(), hit = NewHit() }
            parts.cells[#parts.cells].hit.idx = #parts.cells
        end
        while #parts.cells > want do
            local cell = table.remove(parts.cells)
            for _, fs in pairs(cell) do fs:Hide() end
            parts.cellPool[#parts.cellPool + 1] = cell
        end
        parts.listBox:SetHeight(want * ROW_H)
    end
    parts.FitCells()
    parts.open = fm.boxes.CreateButton(panel, 0, 0, BODY) -- only shown when there is something to open
    -- the chips above the list: the order (value, amount, name), the groups, and the price of one
    parts.chips = {}
    parts.rule = panel:CreateTexture(nil, "ARTWORK") -- a hairline between the chips and the list
    parts.rule:SetSize(BODY, 1)
    parts.rule:SetColorTexture(1, 0.82, 0, 0.18)
    local function Chip(label, tip, isOn, onClick, x, toggle) -- toggle: the width of a check box
        local b = CreateFrame("Button", nil, panel)
        b.toggle, b.x = toggle, x
        b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        if toggle then -- a check box with its text: it is no sort order
            b:SetSize(toggle, CHIP_H)
            b.back = b:CreateTexture(nil, "BACKGROUND") -- the frame of the box
            b.back:SetSize(12, 12)
            b.back:SetPoint("LEFT")
            b.hollow = b:CreateTexture(nil, "ARTWORK", nil, 0) -- dark inside
            b.hollow:SetSize(10, 10)
            b.hollow:SetPoint("CENTER", b.back, "CENTER")
            b.hollow:SetColorTexture(0.05, 0.05, 0.05, 1)
            b.fill = b:CreateTexture(nil, "ARTWORK", nil, 1) -- its tick
            b.fill:SetSize(6, 6)
            b.fill:SetPoint("CENTER", b.back, "CENTER")
            b.label:SetPoint("LEFT", b.back, "RIGHT", 4, 0)
        else
            b:SetSize(SORT_W, CHIP_H)
            b.back = b:CreateTexture(nil, "BACKGROUND")
            b.back:SetAllPoints()
            b.line = b:CreateTexture(nil, "ARTWORK") -- the underline of the chip that is on
            b.line:SetPoint("BOTTOMLEFT")
            b.line:SetPoint("BOTTOMRIGHT")
            b.line:SetHeight(1)
            b.label:SetPoint("CENTER")
        end
        b.title = label
        FlatHighlight(b)
        b.isOn = isOn
        b:SetScript("OnClick", function() onClick(); fm.Redraw() end)
        b:SetScript("OnEnter", function(self) fm.ShowTip(self, "ANCHOR_TOP", { label, { tip, 1, 0.82, 0, true } }) end)
        b:SetScript("OnLeave", function() fm.HideTooltip() end)
        parts.chips[#parts.chips + 1] = b
    end
    local function Sort(key) return function() fm.db.catchSort = key end end
    Chip("Value", "Highest value shown first.", function() return fm.db.catchSort == "price" end, Sort("price"), 0)
    Chip("Amount", "Biggest pile first.", function() return fm.db.catchSort == "count" or fm.db.catchSort == nil end, Sort("count"), SORT_W + 1)
    Chip("Name", "A to Z.", function() return fm.db.catchSort == "name" end, Sort("name"), 2 * (SORT_W + 1))
    Chip("Groups", "Fish, containers and other catches under their own heads.", function() return fm.db.catchGroups and true or false end,
        function() fm.db.catchGroups = not fm.db.catchGroups end, BODY - EACH_W - GROUPS_W, GROUPS_W)
    Chip("Each", "The price of one instead of all of them together.", function() return fm.db.catchEach and true or false end,
        function() fm.db.catchEach = not fm.db.catchEach end, BODY - EACH_W, EACH_W)

    panel:SetScript("OnShow", function() fm.Redraw() end)
    parts.built = true
end

--------------------------------------------------------------------
-- Layout
--------------------------------------------------------------------

local function Place(frame, y, x)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", panel, "TOPLEFT", x or PAD + INSET, -y)
end

-- The slim bar right of the caught list: shows how far the list is scrolled; only when it scrolls at all.
local function PlaceScrollbar()
    local show = parts.listTop and not fm.db.windowFolded and not fm.db.caughtCollapsed and parts.total > Lines()
    parts.track:SetShown(show and true or false)
    parts.thumb:SetShown(show and true or false)
    if not show then return end
    local full = Lines() * ROW_H
    local size = math.max(12, full * Lines() / parts.total)
    local offset = (full - size) * parts.scroll / (parts.total - Lines())
    for _, tex in ipairs({ parts.track, parts.thumb }) do
        tex:ClearAllPoints()
        tex:SetWidth(3)
    end
    parts.track:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD + INNER - INSET + 2, -parts.listTop)
    parts.track:SetHeight(full)
    parts.thumb:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD + INNER - INSET + 2, -(parts.listTop + offset))
    parts.thumb:SetHeight(size)
end

-- Folding hides everything below the mode and immersion buttons (what was shown, to show it again) and cuts the
-- window short. Not in combat (the open button is protected). fm.panelFolded keeps the open button hidden too.
local KEEP = { mode = true, immersion = true, fold = true }
local function Collect(list, obj, depth)
    if type(obj) ~= "table" or depth > 2 then return end
    if type(obj.IsShown) == "function" and type(obj.Hide) == "function" then list[#list + 1] = obj return end
    for _, v in pairs(obj) do Collect(list, v, depth + 1) end
end

local function SetBodyHidden(hide)
    fm.panelFolded = hide
    if hide and not parts.folded then
        local all = {}
        for key, v in pairs(parts) do if not KEEP[key] then Collect(all, v, 0) end end
        parts.folded = {}
        for _, obj in ipairs(all) do
            if obj:IsShown() then parts.folded[#parts.folded + 1] = obj; obj:Hide() end
        end
    elseif not hide and parts.folded then
        for _, obj in ipairs(parts.folded) do obj:Show() end
        parts.folded = nil
        fm.boxes.Update() -- it shows itself only when there is something to open
    end
end

local function Arrow(head, folded)
    head.StateIcon:SetAtlas(folded and "common-button-list-plus" or "common-button-list-minus", true)
end

-- folded, the window is lower than the corners of its frame art (95 high at the top,
-- 100 at the bottom, 16 above and 3 below the window, measured in game): they reach past each other and their side
-- bars stick out. So the corners are cut: the top ones keep TOP_KEEP pixels (the portrait ring), the bottom ones their
-- lowest BOTTOM_KEEP; they overlap a little (cut to meet, the side bar had a gap under the ring in game) and the top
-- ones are drawn over the bottom ones. The side edges between them hide. As NineSlice.lua does it, the texture
-- coordinates are set before the atlas and count inside it (0..1 is the whole corner).
local FOLDED_H, TOP_KEEP, BOTTOM_KEEP = 62, 71, 40

local function FitCorners(folding) fm.FoldCorners(panel, folding, TOP_KEEP, BOTTOM_KEEP) end

-- Stacks the blocks; sets the window height. Not in combat.
local function Layout(session)
    local db = fm.db
    Place(parts.mode, 30, BUTTON_X)
    Place(parts.immersion, 30, BUTTON_X + HALF + 4)
    local folding = db.windowFolded and true or false
    if parts.fold.SetNormalAtlas and parts.fold.SetPushedAtlas then -- the red style of the close button
        local atlas = folding and "RedButton-Expand" or "RedButton-Condense"
        parts.fold:SetNormalAtlas(atlas)
        parts.fold:SetPushedAtlas(atlas .. "-Pressed")
    else
        parts.fold:SetNormalTexture(folding and PLUS or MINUS)
    end
    SetBodyHidden(folding)
    FitCorners(folding)
    if folding then panel:SetHeight(FOLDED_H) return end
    local y = TOP
    local function NextBlock(bottom) y = bottom + GAP end

    -- zone
    local folded = db.zoneCollapsed and true or false
    Arrow(parts.zoneHead, folded)
    Place(parts.zoneHead, y, PAD)
    parts.zone:SetShown(not folded)
    local bottom = y + HEAD_H
    if not folded then
        Place(parts.zone, y + HEAD_H + 4, PAD + INSET + BAR_INSET)
        bottom = bottom + 4 + parts.zone.height
    end
    NextBlock(bottom)

    -- session: no session means only the heading row
    local folded = (db.sessionCollapsed or not session) and true or false
    Arrow(parts.sessionHead, folded and session ~= nil)
    Place(parts.sessionHead, y, PAD)
    Place(parts.reset, y + 4, PAD + INNER + parts.reset.x - 44) -- left of the bar's +/-
    for i = 1, 6 do
        parts["statLabel" .. i]:SetShown(not folded)
        parts["statValue" .. i]:SetShown(not folded)
    end
    bottom = y + HEAD_H
    if not folded then
        local top = bottom + 4
        for i = 1, 6 do
            local x, y0 = PAD + INSET + ((i - 1) % 3) * STAT_W, top + 5 + (i > 3 and 40 or 0)
            Place(parts["statLabel" .. i], y0, x)
            Place(parts["statValue" .. i], y0 + 12, x)
        end
        bottom = top + SESSION_H
    end
    NextBlock(bottom)

    -- caught, only with a session: the Open button (right under the heading, so it stays where it is when the list
    -- grows; also while the list is folded), the chips and the list
    folded = (db.caughtCollapsed or not session) and true or false
    parts.caughtHead:SetShown(session ~= nil)
    if session then
        Arrow(parts.caughtHead, folded)
        Place(parts.caughtHead, y, PAD)
        bottom = y + HEAD_H
    end
    local lines, top = folded and 0 or (parts.rows or 0), bottom + 4
    local openShown = parts.open:IsShown()
    if openShown then
        Place(parts.open, top)
        bottom = top + 22
        top = bottom + 4
    end
    -- the chips sit under the Open button, only for a list with items
    local chips = not folded and parts.hasItems and true or false
    for _, chip in ipairs(parts.chips) do
        chip:SetShown(chips)
        if chips then Place(chip, top, PAD + INSET + chip.x) end
    end
    parts.rule:SetShown(chips)
    if chips then
        Place(parts.rule, top + CHIP_H + 3)
        bottom = top + CHIP_H + 4
        top = top + CHIP_H + 8
    end
    for i, cell in ipairs(parts.cells) do
        local on = i <= lines
        for _, fs in pairs(cell) do fs:SetShown(on) end
        if on then
            local rowY = top + (i - 1) * ROW_H
            Place(cell.bar, rowY + 1, PAD + INSET)
            Place(cell.hit, rowY, PAD + INSET)
            Place(cell.name, rowY)
            Place(cell.value, rowY, PAD + INNER - INSET - 40 - 82)
            Place(cell.count, rowY, PAD + INNER - INSET - 36)
        end
    end
    if lines > 0 then bottom = top + lines * ROW_H end
    parts.listBox:SetShown(not folded)
    Place(parts.listBox, top)
    parts.listTop = top
    PlaceScrollbar()
    NextBlock(bottom)

    panel:SetHeight(y - GAP + 14)
    if not (panel:GetPoint() or ""):find("TOP", 1, true) then fm.AnchorPanelTop() end -- an older position at the middle
end

--------------------------------------------------------------------
-- Content
--------------------------------------------------------------------

local function Clock(seconds)
    seconds = math.max(0, math.floor(seconds))
    local h, m, sec = math.floor(seconds / 3600), math.floor(seconds % 3600 / 60), seconds % 60
    if h > 0 then return ("%d:%02d:%02d"):format(h, m, sec) end
    return ("%d:%02d"):format(m, sec)
end

local function GreyOut(button, on)
    button:SetEnabled(on)
    local tex = button:GetNormalTexture()
    if tex then tex:SetDesaturated(not on); tex:SetAlpha(on and 1 or 0.45) end
end

-- Tooltip of the session bar: the fold hint, and what the times mean; the share of the fishing time with a line in
-- the water ("utilization") tells how much of it was spent waiting for a bite instead of looting and recasting.
function fm.SessionTip(s)
    local lines = { LF(fm.db.sessionCollapsed and "Click to show %s" or "Click to fold %s", L("session")) }
    if not s then return lines end
    local fishing, cast = fm.FishingTime(s), fm.CastSeconds(s)
    local text = "Effective time: casts and the gaps between them (up to 8 s each; walks and breaks do not count)."
    lines[#lines + 1] = { L(text), 1, 0.82, 0, true }
    lines[#lines + 1] = LF("Line in the water: %s of %s", fm.Duration(cast), fm.Duration(fishing))
    if fishing >= 60 then lines[#lines + 1] = LF("Utilization: %d%%", math.floor(cast / fishing * 100 + 0.5)) end
    lines[#lines + 1] = { "Total: the whole time fishing mode was on.", 0.7, 0.7, 0.7, true }
    lines[#lines + 1] = { "Active: effective time of the total time.", 0.7, 0.7, 0.7, true }
    lines[#lines + 1] = { "Misses: got away, too early or no catch. Cancelled casts do not count.", 0.7, 0.7, 0.7, true }
    lines[#lines + 1] = { "Catches/h: per hour of effective time.", 0.7, 0.7, 0.7, true }
    return lines
end

local function UpdateSession(s)
    if not s then
        parts.sessionTime:SetText(GREY .. L("No session") .. "|r")
        for i = 1, 6 do parts["statValue" .. i]:SetText("") end
    else
        local value, perHour, fishHour = fm.worth.PerHour()
        local now = GetTime()
        local fresh = fm.RealSeconds(s) - (s.lead or 0) < PER_HOUR_FRESH
            and (value ~= parts.perHourValue or s.catches ~= parts.perHourCatches)
        if parts.perHourFor ~= s or fresh or now - parts.perHourAt >= PER_HOUR_SECONDS then
            parts.perHourValue, parts.perHourCatches = value, s.catches
            parts.catchHour = math.floor((s.catches or 0) * 3600 / math.max(60, fm.FishingTime(s)) + 0.5) -- effective time, like the journal
            parts.perHourFor, parts.perHourAt, parts.perHour, parts.fishHour = s, now, perHour, fishHour
        end
        -- the bar of the list: the gold caught in the session (containers by what was inside), in brackets per hour
        parts.caughtValue:SetText(("%s (%s/h)"):format(fm.ShortMoney(value, true), fm.ShortMoney(parts.perHour, true)))
        local cost = fm.worth and fm.worth.Spent(s) or 0
        local caught, misses = s.catches or 0, (s.escapes or 0) + (s.early or 0) + (s.missed or 0) -- a cancelled cast is none
        parts.statValue1:SetText(caught)
        parts.statValue2:SetText(misses)
        parts.statValue3:SetText(caught + misses > 0 and math.floor(misses / (caught + misses) * 100 + 0.5) .. "%" or "-")
        parts.statValue6:SetText(cost > 0 and fm.ShortMoney(cost, true) or "-") -- costs of lures, food, potions
        local total, fishing = fm.RealSeconds(s), fm.FishingTime(s) -- fishing: casts and the gaps between them (Session.lua)
        parts.statValue4:SetText(parts.catchHour)
        parts.statValue5:SetText(caught > 0 and fm.ShortMoney(value / caught, true) or "-")
        local active = total > 0 and math.min(100, math.floor(fishing / total * 100 + 0.5)) .. "%" or "-"
        -- the bar of the session: effective time / total time (active), and whether it is paused
        parts.sessionTime:SetText(("%s/%s (%s)"):format(Clock(fishing), Clock(total), active) .. (s.realSince and "" or (" |cffff9933" .. L("paused") .. "|r")))
    end
    GreyOut(parts.reset, s and true or false)
end

-- A row of a new catch stays invisible while its icon flies in (Flight.lua), then fades in. held[id] = latest time
-- the row stays hidden anyway (a lost flight must not hide it for good); fading[id] = start of its fade-in.
local HOLD_MAX, FADE = 6, 0.3
local held, fading = {}, {}
local watcher

local function ApplyRowAlpha(now)
    for _, cell in ipairs(parts.cells or {}) do
        for _, fs in pairs(cell) do fs:SetAlpha(1) end
    end
    for id in pairs(held) do
        local cell = parts.rowOf and parts.rowOf[id] and parts.cells[parts.rowOf[id] - parts.scroll]
        if cell then for _, fs in pairs(cell) do fs:SetAlpha(0) end end
    end
    for id, t0 in pairs(fading) do
        local cell = parts.rowOf and parts.rowOf[id] and parts.cells[parts.rowOf[id] - parts.scroll]
        local a = math.min(1, (now - t0) / FADE)
        if cell then for _, fs in pairs(cell) do fs:SetAlpha(a * a * (3 - 2 * a)) end end
    end
end

local function WatchRows()
    local now = GetTime()
    for id, deadline in pairs(held) do
        if now >= deadline then held[id] = nil; fading[id] = now end
    end
    for id, t0 in pairs(fading) do
        if now - t0 >= FADE then fading[id] = nil end
    end
    ApplyRowAlpha(now)
    if not next(held) and not next(fading) then watcher:Hide() end
end

-- Flight.lua: the row of item `id` stays invisible until ReleaseCatchRow (the icon is nearly there).
function fm.HoldCatchRow(id)
    watcher = watcher or CreateFrame("Frame")
    watcher:SetScript("OnUpdate", WatchRows)
    held[id], fading[id] = GetTime() + HOLD_MAX, nil
    watcher:Show()
end

function fm.ReleaseCatchRow(id)
    if held[id] then held[id] = nil; fading[id] = GetTime() end
end

-- A bar fading out to the right (a plain colour where the client has no gradient); alpha 0 hides it.
local function Paint(bar, r, g, b, a1, a2)
    bar:SetColorTexture(r, g, b, a1)
    if a1 > 0 and bar.SetGradient and CreateColor then
        pcall(bar.SetGradient, bar, "HORIZONTAL", CreateColor(r, g, b, a1), CreateColor(r, g, b, a2))
    end
end

local function UpdateChips()
    for _, chip in ipairs(parts.chips or {}) do
        local on = chip.isOn()
        if chip.toggle then
            chip.back:SetColorTexture(on and 0.85 or 0.5, on and 0.68 or 0.5, on and 0.2 or 0.5, 0.9)
            chip.fill:SetColorTexture(1, 0.82, 0, on and 1 or 0)
            chip.label:SetText((on and "|cffffd100" or "|cff9d9d9d") .. L(chip.title) .. "|r")
        else
            chip.back:SetColorTexture(1, 0.82, 0, on and 0.22 or 0)
            chip.line:SetColorTexture(1, 0.82, 0, on and 0.9 or 0)
            chip.label:SetText((on and "|cffffd100" or "|cff9d9d9d") .. L(chip.title) .. "|r")
        end
    end
end

local function UpdateCaught(s)
    local rows, rowOf, sum, biggest = {}, nil, 0, 0
    if s and next(s.items) then
        rows, rowOf, sum, biggest = fm.CatchRows(s.items, s.opened, s.openedN, s.openedCopper,
            { groups = fm.db.catchGroups, each = fm.db.catchEach, collapsed = parts.collapsed })
    end
    local n = #rows
    parts.hasItems, parts.rowData, parts.sessionValue = n > 0, rows, sum
    parts.total = math.max(n, 1)
    parts.FitCells()
    parts.scroll = math.max(0, math.min(parts.scroll, parts.total - Lines())) -- items may have gone
    parts.rowOf, parts.rows = rowOf, math.min(parts.total, Lines())
    for i, cell in ipairs(parts.cells) do
        local row = rows[parts.scroll + i]
        local name, value, count, share, r, g, b, a = "", "", "", 0, 1, 0.82, 0, 0.3
        if row then
            name, value, count = fm.CatchCells(row)
            if row.kind == "group" then share = 1 -- a head has a band over the whole width
            elseif row.kind == "item" and biggest > 0 and row.shown > 0 then
                share = row.shown / biggest
                local quality = select(3, fm.GetItemInfo(row.id))
                local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality or 1]
                if color then r, g, b = color.r, color.g, color.b end
                a = 0.32
            end
        elseif n == 0 and i == 1 then
            name = GREY .. L("The fish are waiting") .. "|r"
        end
        cell.name:SetText(name)
        cell.value:SetText(value)
        cell.count:SetText(count)
        cell.bar:SetWidth(math.max(1, math.floor(BODY * share)))
        Paint(cell.bar, r, g, b, share > 0 and a or 0, 0.03)
    end
    UpdateChips()
    PlaceScrollbar()
    ApplyRowAlpha(GetTime())
end

-- What the row `idx` of the list shows (a head, an item, what came out of a container).
local function RowAt(idx) return parts.rowData and parts.rowData[parts.scroll + idx] end

-- A click on a row: a head or container folds, shift-click links the item in the chat.
function fm.CatchRowClick(idx)
    local row = RowAt(idx)
    if not row then return end
    if row.kind == "group" then
        parts.collapsed["g:" .. row.key] = not parts.collapsed["g:" .. row.key] or nil
    elseif row.id and IsShiftKeyDown and IsShiftKeyDown() then
        if ChatEdit_InsertLink then ChatEdit_InsertLink(fm.ItemLink(row.id)) end
        return
    elseif row.fold then
        parts.collapsed[row.id] = not parts.collapsed[row.id] or nil
    else
        return
    end
    fm.Redraw()
end

-- The tooltip of a row: the price and where it comes from, the value of the pile and its share of the session.
function fm.CatchRowTip(owner, idx)
    local row = RowAt(idx)
    if not row then return end
    local grey = function(text) return { text, 0.7, 0.7, 0.7, true } end
    local lines
    if row.kind == "group" then
        lines = { L(row.label), LF("Value: %s", fm.ShortMoney(row.value, true)),
            grey(LF(row.folded and "Click to show %s" or "Click to fold %s", L(row.label))) }
    elseif row.kind == "coins" then
        lines = { L("Coins"), LF("Value: %s", fm.ShortMoney(row.value, true)) }
    else
        lines = { (fm.GetItemInfo(row.id)) or "..." }
        local _, source = fm.worth.Of(row.id)
        lines[#lines + 1] = row.each > 0 and LF("Each: %s (%s)", fm.ShortMoney(row.each, true), L(source == "AH" and "auction house" or "vendor"))
            or L("No price known")
        lines[#lines + 1] = LF("Value: %s", fm.ShortMoney(row.value, true))
        if (parts.sessionValue or 0) > 0 and row.value > 0 then
            lines[#lines + 1] = LF("%d%% of the session value", math.floor(row.value / parts.sessionValue * 100 + 0.5))
        end
        if row.chest and (row.opened or 0) > 0 then
            lines[#lines + 1] = LF("Opened %d of %d", row.opened, row.count)
            if row.average then lines[#lines + 1] = LF("Average opening: %s", fm.ShortMoney(row.average, true)) end
        end
        if row.fold then lines[#lines + 1] = grey(L("Click: show or hide what came out.")) end
        lines[#lines + 1] = grey(L("Shift-click: link in the chat."))
        local head, cook
        if fm.CookLines then head, cook = fm.CookLines(row.id) end -- (an "and" would keep only the first value)
        if head then -- what cooking it would bring
            lines[#lines + 1] = { head, 1, 0.82, 0, true }
            for _, c in ipairs(cook) do lines[#lines + 1] = { c[1], 1, 1, 1, false, c[2] } end
        end
    end
    -- on the side of the screen where there is room
    local x = panel:GetCenter()
    local left = x and UIParent:GetWidth() and x * panel:GetEffectiveScale() < UIParent:GetWidth() * UIParent:GetEffectiveScale() / 2
    fm.ShowTip(owner, left and "ANCHOR_RIGHT" or "ANCHOR_LEFT", lines)
end

function fm.Redraw()
    if fm.settings and fm.settings.Refresh then fm.settings.Refresh() end -- an option changed by command or icon
    -- parts.built: the window is only filled once BuildWindow ran through (a half built window has no buttons yet)
    if not panel or not parts.built or not panel:IsShown() then return end
    parts.mode:SetText(fm.mode.on and ("|cff33ff33" .. L("Fishing") .. "|r") or L("Not fishing"))
    parts.immersion:SetText(fm.zenActive and (L("Immersion") .. ": |cff33ff33" .. L("on") .. "|r") or fm.db.zenAuto and (L("Immersion") .. ": |cffffd100auto|r") or (L("Immersion") .. ": " .. L("off")))
    local s = fm.session
    UpdateSession(s)
    UpdateCaught(s)

    local info = fm.ZoneInfo()
    parts.zoneTitle:SetText(info.title)
    parts.zonePercent:SetText(fm.db.zoneCollapsed and fm.ZonePercent(info) or "") -- unfolded it stands big below
    if not InCombatLockdown() then
        parts.zone.Fill(info, parts.zone:IsVisible())
        Layout(s)
    end
end

--------------------------------------------------------------------
-- Targets for Flight.lua
--------------------------------------------------------------------

-- Where the icon of item `id` sits in the caught list, in UIParent coordinates; the list heading when the row is
-- scrolled out of sight. nil while the window is hidden or the list folded (the icon then just fades out).
function fm.CaughtTarget(id)
    if not (panel and parts.built and panel:IsShown()) or fm.db.caughtCollapsed then return nil end
    local k = panel:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local row = parts.rowOf and parts.rowOf[id]
    local cell = row and parts.cells[row - parts.scroll] -- a row scrolled out of sight lands on the heading
    if cell and cell.name:IsShown() and cell.name:GetLeft() then
        return (cell.name:GetLeft() + 7) * k, (cell.name:GetTop() - ROW_H / 2) * k
    end
    local x, y = parts.caughtHead:GetCenter()
    if x then return x * k, y * k end
end

-- The skill bar of the zone block when it can be seen, else nil.
function fm.SkillBarTarget()
    local bar = parts.zone and parts.zone.skill
    if panel and parts.built and panel:IsShown() and parts.zone:IsShown() and bar:IsShown() then return bar end
end

--------------------------------------------------------------------
-- Showing and hiding
--------------------------------------------------------------------

local function ApplyModeNow()
    if InCombatLockdown() then pendingMode = true; return end
    pendingMode = false
    if fm.mode.on and panel and not panel:IsShown() then panel:Show() end -- fishing mode on opens the window
    fm.Redraw()
end
fm.WhenMode(function() C_Timer.After(0, ApplyModeNow) end)
fm.On("PLAYER_REGEN_ENABLED", function() if pendingMode then ApplyModeNow() end end)

-- Returns false when the window could not be changed (no window yet, or combat).
function fm.ShowWindow(shown)
    if panel == nil then return false end
    if InCombatLockdown() then
        fm.Print(L("The window opens and closes again after the fight."))
        return false
    end
    panel:SetShown(shown)
    return true
end

function fm.PanelFrame() return panel end

function fm.SwitchWindow()
    if panel then fm.ShowWindow(not panel:IsShown()) end
end

fm.OnLogin(function()
    -- a failing build is shown at once with its line (a half built window stays black otherwise)
    local ok, err = xpcall(BuildWindow, function(e) return tostring(e) .. " " .. (debugstack and debugstack(2, 2, 0) or "") end)
    if not ok then fm.Print("|cffff0000window build failed: " .. err .. "|r") return end
    -- the window comes up at login only when the setting says so (default off), and not
    -- on characters without Fishing
    local show = fm.db.showOnLogin and fm.ProfessionName() and true or false
    panel:SetShown(show) -- a new frame is shown at once: hide it when it should not come up
end)

fm.OnTick(function() fm.Redraw() end)
