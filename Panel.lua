-- The fish window. Layout stacks its blocks from the top. Everything is anchored to the window frame by offset: protected
-- buttons refuse anchors on frames that are not part of it. No layout in combat; texts still update.

local _, fm = ...
local L, LF = fm.L, fm.LF

local WIDTH, PAD = 300, 14
local INNER = WIDTH - 2 * PAD
local INSET = 3-- the art of the heading bars ends inside their width
local BODY = INNER - 2 * INSET
local BAR_INSET = 5                -- the zone block, in line with the heading bars
local HEAD_H = 24                  -- of a block heading
local GAP = 6
local TOP = 62                     -- the blocks start under the portrait
local BUTTON_X = 64                -- the mode and immersion buttons start beside it
local HALF = math.floor((WIDTH - BUTTON_X - PAD - 4) / 2)
local GREY = "|cff999999"
local PLUS, MINUS = "Interface/Buttons/UI-PlusButton-Up", "Interface/Buttons/UI-MinusButton-Up"
local SORT_W, GROUPS_W, EACH_W = 47, 62, 50 -- three joined chips, two check boxes
local SESSION_H = 76                 -- two rows of three figures
local STAT_W = math.floor(BODY / 3)
local CHIP_H = 16
local ROW_H = 18                     -- a 14 px icon plus air
local MIN_LINES, MAX_LINES = 5, 20     -- setting catchLines; more rows scroll
local function Lines()
    local n = tonumber(fm.db and fm.db.catchLines) or MIN_LINES
    return math.max(MIN_LINES, math.min(MAX_LINES, math.floor(n + 0.5)))
end
local PER_HOUR_SECONDS = 60        -- gold and catches per hour change this often (they jump with every catch) ...
local PER_HOUR_FRESH = 10 * 60     -- ... but in the first minutes since the first cast with every catch

local panel
local parts = {}                   -- the pieces of the window by name
local pendingMode                  -- mode changed in combat: handled when it ends

---------------- Building

-- A click folds the block (db[flag]), not in combat (protected icons).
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

-- the saved position of the current mode, else the normal one
function fm.PlacePanel()
    if not panel then return end
    local pos = fm.char[fm.PosField("windowPos")] or fm.char.windowPos
    local k = fm.WindowScale()
    panel:SetScale(k)
    panel:ClearAllPoints()
    if pos then panel:SetPoint(pos[1], UIParent, pos[2], pos[3] / k, pos[4] / k)
    else panel:SetPoint("TOPRIGHT", UIParent, "RIGHT", -60 / k, 150 / k) end
    if fm.PlaceHung then fm.PlaceHung() end
end

-- Hangs the window by its top left corner where it stands, and saves that: when its height changes only the bottom moves.
function fm.AnchorPanelTop()
    local left, top = panel:GetLeft(), panel:GetTop()
    if not left or not top then return end
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    local k = fm.WindowScale()
    fm.char[fm.PosField("windowPos")] = { "TOPLEFT", "BOTTOMLEFT", left * k, top * k }
end

-- flat, faint white: the game's glow looks like a blue smear when stretched
local function FlatHighlight(button)
    button:SetHighlightTexture("Interface/Buttons/WHITE8x8", "ADD")
    local tex = button:GetHighlightTexture()
    if tex and tex.SetVertexColor then tex:SetVertexColor(1, 1, 1, 0.1) end
end

-- The portrait button: under the mouse it zooms in, turns over from the fishing icon to a book and lights up; pressed it sinks,
-- released it springs back. Left click: journal, right click: options, a drag moves the window.
local function Portrait()
    local WINDOW = 56 -- the round window: what the template's portrait showed
    local portrait = CreateFrame("Button", nil, panel)
    portrait:SetPoint("CENTER", panel, "TOPLEFT", 26, -22) -- the middle of the template's portrait
    portrait:SetSize(WINDOW, WINDOW)
    portrait:SetFrameLevel(450) -- above the portrait ring of the template (level 400)
    portrait:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    portrait:RegisterForDrag("LeftButton")
    local template = type(panel.PortraitContainer) == "table" and panel.PortraitContainer.portrait
    if template then template:SetAlpha(0) end
    local mask = portrait:CreateMaskTexture()
    mask:SetTexture("Interface/CharacterFrame/TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetPoint("CENTER")
    mask:SetSize(WINDOW, WINDOW)
    local disc = portrait:CreateTexture(nil, "ARTWORK", nil, -1) -- one even ground, also while it turns
    disc:SetAllPoints(portrait)
    disc:SetColorTexture(0.07, 0.06, 0.05, 1)
    disc:AddMaskTexture(mask)
    local icon = portrait:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("CENTER")
    icon:SetTexture("Interface/Icons/Trade_Fishing")
    icon:SetTexCoord(0.04, 0.96, 0.04, 0.96) -- without the icon's own edge
    icon:AddMaskTexture(mask)
    local round = portrait:CreateMaskTexture() -- no square corners, however far it is zoomed out
    round:SetTexture("Interface/CharacterFrame/TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    round:SetAllPoints(icon)
    icon:AddMaskTexture(round)
    local light = portrait:CreateTexture(nil, "OVERLAY")
    light:SetAllPoints(portrait)
    light:SetTexture("Interface/Buttons/WHITE8x8")
    light:SetBlendMode("ADD")
    light:SetVertexColor(1, 0.78, 0.3)
    light:SetAlpha(0)
    light:AddMaskTexture(mask)
    local IDLE, HOT, PRESSED = 0.78, 0.9, 0.7 -- zoomed out, so the whole picture is seen
    local FISH, BOOK = "Interface/Icons/Trade_Fishing", "Interface/Icons/INV_Misc_Book_09"
    local zoom, speed, shade, shine, flash, turn = IDLE, 0, 1, 0, 0, 0 -- turn: 0 fishing icon .. 1 book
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
end

local function BuildWindow()
    panel = CreateFrame("Frame", "PylosFishingPanel", fm.Root(), "PortraitFrameTemplate")
    panel:SetSize(WIDTH, 400)
    -- the layer of the bags, top level like them: the one clicked comes up
    panel:SetFrameStrata("MEDIUM")
    panel:SetToplevel(true)
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    panel:HookScript("OnSizeChanged", function() fm.PlaceHung() end) -- what hangs under it may need the other side
    -- the window holds protected buttons: not movable or hideable in combat
    panel:SetScript("OnDragStart", function(self)
        if InCombatLockdown() then return end
        self.dragged = true
        self:StartMoving()
    end)
    local function Drop()
        if not panel.dragged then return end
        panel.dragged = nil
        panel:StopMovingOrSizing()
        fm.AnchorPanelTop()
        fm.PlaceHung()
    end
    panel:SetScript("OnDragStop", Drop)
    fm.On("PLAYER_REGEN_DISABLED", Drop) -- comes just before the fight locks it
    panel:SetTitle("Pylos Fishing")
    panel:SetPortraitToAsset("Interface/Icons/Trade_Fishing")
    Portrait()
    fm.SkillsBackground(panel)
    -- first: a window without an anchor is invisible, a later error must not leave it that way
    fm.PlacePanel()

    local close = panel.CloseButton
    close:SetScript("OnClick", function()
        if InCombatLockdown() then fm.Print(L("The window has to stay open until the fight is over.")) return end
        panel:Hide()
    end)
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
    parts.mode:SetScript("OnClick", function()
        if not IsShiftKeyDown() then fm.mode.Toggle() return end
        fm.NewSession() -- the old session ends
        fm.Print("A new session begins.")
        fm.Redraw()
    end)
    parts.mode:SetScript("OnEnter", function(self)
        fm.ShowTip(self, "ANCHOR_TOP", { "Fishing mode", { "Click: start or stop. Shift-click: end the session and start a new one.", 1, 0.82, 0, true } })
    end)
    parts.mode:SetScript("OnLeave", function() fm.HideTooltip() end)
    parts.immersion = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    parts.immersion:SetSize(HALF, 22)
    parts.immersion:SetPoint("TOPLEFT", BUTTON_X + HALF + 4, -30)
    parts.immersion:SetNormalFontObject("GameFontNormalSmall")
    parts.immersion:SetScript("OnClick", function() fm.SwitchImmersion() end)
    parts.immersion:SetScript("OnEnter", function(self)
        fm.ShowTip(self, "ANCHOR_TOP", { "Immersion mode", { "Hides everything at once, other addons too; only this addon's windows stay. Esc, Alt+Z or a fight ends it. To hide only parts while fishing: Settings > Game UI.", 1, 0.82, 0, true },
            { "Click: switch it on or off.", 1, 1, 1 } })
    end)
    parts.immersion:SetScript("OnLeave", function() fm.HideTooltip() end)

    parts.zoneHead = FoldHead("Zone", "zoneCollapsed", "zone")
    parts.zonePercent = Text(40, "RIGHT", nil, parts.zoneHead)
    parts.zonePercent:SetPoint("RIGHT", parts.zoneHead, "RIGHT", -26, 0) -- left of the +/-
    parts.zoneTitle = Text(INNER - 116, "LEFT", nil, parts.zoneHead) -- on the bar, so its child
    parts.zoneTitle:SetPoint("LEFT", parts.zoneHead.Name, "RIGHT", 8, 0)
    parts.zoneTitle:SetWordWrap(false)
    parts.zone = fm.CreateZoneBlock(panel, BODY - 2 * BAR_INSET)

    parts.sessionHead = FoldHead("Session", "sessionCollapsed", "session")
    parts.sessionHead:SetScript("OnEnter", function(self)
        fm.ShowTip(self, "ANCHOR_RIGHT", fm.SessionTip(fm.session))
    end)
    parts.sessionTime = Text(150, "LEFT", nil, parts.sessionHead)
    parts.sessionTime:SetPoint("LEFT", parts.sessionHead.Name, "RIGHT", 8, 0)
    parts.sessionTime:SetPoint("RIGHT", parts.sessionHead, "RIGHT", -26, 0)
    parts.sessionTime:SetWordWrap(false) -- one line, the bar is not higher
    -- caught, misses and their share; catches per hour, what one was worth on average, what the supplies cost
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
    parts.caughtHead = FoldHead("Caught", "caughtCollapsed", "caught list")
    parts.caughtValue = Text(178, "LEFT", nil, parts.caughtHead)
    parts.caughtValue:SetPoint("LEFT", parts.caughtHead.Name, "RIGHT", 8, 0)
    parts.caughtValue:SetWordWrap(false)

    -- a cell for every line: three texts with several lines would drift apart, as the lines with icons are taller
    parts.cells = {}
    parts.collapsed = {}                 -- heads ("g:fish") and containers (item id) folded in the list
    -- its length is the share of the biggest row
    local function NewBar()
        local bar = panel:CreateTexture(nil, "ARTWORK")
        bar:SetHeight(ROW_H - 2)
        bar:SetColorTexture(0, 0, 0, 0)
        return bar
    end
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
    parts.listBox = CreateFrame("Frame", "PylosFishingCaughtList", panel)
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
    -- the extra ones wait hidden when the setting shrinks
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
    parts.chips = {}
    parts.rule = panel:CreateTexture(nil, "ARTWORK")
    parts.rule:SetSize(BODY, 1)
    parts.rule:SetColorTexture(1, 0.82, 0, 0.18)
    local function Chip(label, tip, isOn, onClick, x, toggle) -- toggle: the width of a check box
        local b = CreateFrame("Button", nil, panel)
        b.toggle, b.x = toggle, x
        b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        if toggle then
            b:SetSize(toggle, CHIP_H)
            b.back = b:CreateTexture(nil, "BACKGROUND") -- the frame of the box
            b.back:SetSize(12, 12)
            b.back:SetPoint("LEFT")
            b.hollow = b:CreateTexture(nil, "ARTWORK", nil, 0)
            b.hollow:SetSize(10, 10)
            b.hollow:SetPoint("CENTER", b.back, "CENTER")
            b.hollow:SetColorTexture(0.05, 0.05, 0.05, 1)
            b.fill = b:CreateTexture(nil, "ARTWORK", nil, 1)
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

---------------- Layout

local function Place(frame, y, x)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", panel, "TOPLEFT", x or PAD + INSET, -y)
end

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

-- Folding hides everything below the mode and immersion buttons and notes what was shown. Not in combat (the open button is
-- protected). fm.panelFolded keeps the open button hidden too.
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
        for _, cell in ipairs(parts.cellPool) do -- fewer lines chosen meanwhile
            for _, part in pairs(cell) do part:Hide() end
        end
        parts.folded = nil
        fm.boxes.Update()
    end
end

local function Arrow(head, folded)
    head.StateIcon:SetAtlas(folded and "common-button-list-plus" or "common-button-list-minus", true)
end

-- Folded, the window is lower than the corners of its frame art (95 px at the top, 100 at the bottom, 16 above and 3 below the
-- window): cut, overlapping a little (cut to meet, a gap showed under the ring), the top ones over the bottom ones. The
-- texture coordinates are set before the atlas and count inside it, as in NineSlice.lua.
local FOLDED_H, TOP_KEEP, BOTTOM_KEEP = 62, 71, 40

local function FitCorners(folding) fm.FoldCorners(panel, folding, TOP_KEEP, BOTTOM_KEEP) end

local SLIDE = 0.3 -- seconds
local slide -- see Slide
local function SlideLeft() -- 1 to 0
    if not slide then return 0 end
    local e = math.min(1, (GetTime() - slide.t0) / SLIDE)
    return 1 - e * e * (3 - 2 * e)
end

-- Not in combat.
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

    -- without a session only the heading
    local folded = (db.sessionCollapsed or not session) and true or false
    Arrow(parts.sessionHead, folded and session ~= nil)
    Place(parts.sessionHead, y, PAD)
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

    -- the open button stands right under the heading: it stays there when the list grows, and while it is folded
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
    local left = SlideLeft()
    for i, cell in ipairs(parts.cells) do
        local on = i <= lines
        for _, fs in pairs(cell) do fs:SetShown(on) end
        if on then
            local off = left * (slide and slide.off[parts.scroll + i] or 0)
            local rowY = top + math.max(0, math.min(lines - 1, i - 1 + off)) * ROW_H -- never out of the list
            Place(cell.bar, rowY + 1, PAD + INSET)
            Place(cell.hit, rowY, PAD + INSET)
            Place(cell.name, rowY)
            Place(cell.value, rowY, PAD + INNER - INSET - 40 - 82)
            Place(cell.count, rowY, PAD + INNER - INSET - 36)
        end
    end
    if lines > 0 then bottom = top + (lines + left * (slide and slide.rows or 0)) * ROW_H end
    parts.listBox:SetShown(not folded)
    Place(parts.listBox, top)
    parts.listTop = top
    PlaceScrollbar()
    NextBlock(bottom)

    panel:SetHeight(y - GAP + 14)
    if not (panel:GetPoint() or ""):find("TOP", 1, true) then fm.AnchorPanelTop() end -- an older position at the middle
end

---------------- Content

local function Clock(seconds)
    seconds = math.max(0, math.floor(seconds))
    local h, m, sec = math.floor(seconds / 3600), math.floor(seconds % 3600 / 60), seconds % 60
    if h > 0 then return ("%d:%02d:%02d"):format(h, m, sec) end
    return ("%d:%02d"):format(m, sec)
end

-- the fold hint, and what the times mean
function fm.SessionTip(s)
    local lines = { LF(fm.db.sessionCollapsed and "Click to show %s" or "Click to fold %s", L("session")) }
    if not s then return lines end
    local fishing, cast = fm.FishingTime(s), fm.CastSeconds(s)
    local text = "Effective time: casts and the gaps between them (up to 8 s each; walks and breaks do not count)."
    lines[#lines + 1] = { L(text), 1, 0.82, 0, true }
    lines[#lines + 1] = LF("Line in the water: %s of %s", fm.Duration(cast), fm.Duration(fishing))
    if fishing >= 60 then lines[#lines + 1] = LF("Utilization: %d%%", math.floor(cast / fishing * 100 + 0.5)) end
    if s.walked then lines[#lines + 1] = LF("Distance covered: %s", fm.Distance(s.walked)) end
    lines[#lines + 1] = { "Total: the whole time fishing mode was on.", 0.7, 0.7, 0.7, true }
    lines[#lines + 1] = { "Active: effective time of the total time.", 0.7, 0.7, 0.7, true }
    lines[#lines + 1] = { "Misses: got away or no catch. Casts cancelled or reeled in too early do not count.", 0.7, 0.7, 0.7, true }
    lines[#lines + 1] = { "Catches/h: per hour of effective time.", 0.7, 0.7, 0.7, true }
    return lines
end

-- A catch comes into the list with its icon (Flight.lua). waiting[id] = { n = caught but not in the list yet, till = latest time };
-- held[id] = { n, till }: a new row, invisible until its icon is there, not in the sum yet (a lost flight must not hide it for good);
-- fading[id] = start of its fade-in;
-- slide = { t0, off = { [row] = rows it still is from its place }, rows = the same for the length of the list,
-- sum = what the heading said before }.
local HOLD_MAX, WAIT_MAX, FADE = 6, 10, 0.3
local waiting, held, fading = {}, {}, {}
local watcher

-- caught, but its icon is not there yet; what was opened meanwhile counts anyway
local function Waiting(s, id)
    return waiting[id] and not (s.opened and s.opened[id]) and math.min(waiting[id].n, s.items[id] or 0) or 0
end

-- the gold caught (containers by what was inside), in brackets per hour; counts up when an icon lands
local function WriteSum()
    parts.sumShown = parts.sum + SlideLeft() * ((slide and slide.sum or parts.sum) - parts.sum)
    parts.caughtValue:SetText(("%s (%s/h)"):format(fm.ShortMoney(parts.sumShown, true), fm.ShortMoney(parts.perHour, true)))
end

local function UpdateSession(s)
    if not s then
        parts.sessionTime:SetText(GREY .. L("No session") .. "|r")
        for i = 1, 6 do parts["statValue" .. i]:SetText("") end
    else
        local value, perHour = fm.worth.PerHour()
        local now, sum = GetTime(), value
        for id in pairs(waiting) do sum = sum - fm.worth.Each(id) * Waiting(s, id) end
        for id, h in pairs(held) do sum = sum - fm.worth.Each(id) * math.min(h.n, s.items[id] or 0) end
        local fresh = fm.RealSeconds(s) - (s.lead or 0) < PER_HOUR_FRESH
            and (sum ~= parts.perHourValue or s.catches ~= parts.perHourCatches)
        if parts.perHourFor ~= s or fresh or now - parts.perHourAt >= PER_HOUR_SECONDS then
            parts.perHourValue, parts.perHourCatches = sum, s.catches
            parts.catchHour = math.floor((s.catches or 0) * 3600 / math.max(60, fm.FishingTime(s)) + 0.5) -- effective time, like the journal
            parts.perHourFor, parts.perHourAt, parts.perHour = s, now, value > 0 and perHour * sum / value or 0
        end
        parts.sum = sum
        WriteSum()
        local cost = fm.worth and fm.worth.Spent(s) or 0
        local caught, misses = s.catches or 0, (s.escapes or 0) + (s.missed or 0) -- reeled in too early or cancelled is none
        parts.statValue1:SetText(caught)
        parts.statValue2:SetText(misses)
        parts.statValue3:SetText(caught + misses > 0 and math.floor(misses / (caught + misses) * 100 + 0.5) .. "%" or "-")
        parts.statValue6:SetText(cost > 0 and fm.ShortMoney(cost, true) or "-")
        local total, fishing = fm.RealSeconds(s), fm.FishingTime(s)
        parts.statValue4:SetText(parts.catchHour)
        parts.statValue5:SetText(caught > 0 and fm.ShortMoney(value / caught, true) or "-")
        local active = total > 0 and math.min(100, math.floor(fishing / total * 100 + 0.5)) .. "%" or "-"
        -- effective time / total time (active)
        parts.sessionTime:SetText(("%s/%s (%s)"):format(Clock(fishing), Clock(total), active) .. (s.realSince and "" or (" |cffff9933" .. L("paused") .. "|r")))
    end
end

-- the items of the session as the list counts them
local function Landed(s)
    if not next(waiting) then return s.items end
    local now, items = GetTime(), {}
    for id, w in pairs(waiting) do if now >= w.till then waiting[id] = nil end end
    for id, n in pairs(s.items) do
        n = n - Waiting(s, id)
        if n > 0 then items[id] = n end
    end
    return items
end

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
    for id, h in pairs(held) do
        if now >= h.till then held[id] = nil; fading[id] = now end
    end
    for id, t0 in pairs(fading) do
        if now - t0 >= FADE then fading[id] = nil end
    end
    ApplyRowAlpha(now)
    if slide then
        if now - slide.t0 >= SLIDE then slide = nil end
        if parts.sum then WriteSum() end
        if panel:IsShown() and not InCombatLockdown() then Layout(fm.session) end
    end
    if not next(held) and not next(fading) and not slide then watcher:Hide() end
end

local function Watch()
    watcher = watcher or CreateFrame("Frame")
    watcher:SetScript("OnUpdate", WatchRows)
    watcher:Show()
end

-- { [key] = index } of the rows in the list; what lies in a container goes by the container too
local function RowKeys()
    local at, box = {}, nil
    for i, row in ipairs(parts.rowData or {}) do
        if row.kind == "item" then box = row.id end
        at[row.kind == "group" and "g:" .. row.key or row.kind == "item" and row.id or box .. ":" .. (row.id or "coins")] = i
    end
    return at
end

-- the list counts `n` more of `id`
local function TakeIn(id, n)
    local w = waiting[id]
    if not w then return end
    w.n = w.n - n
    if w.n <= 0 then waiting[id] = nil end
end

-- After a change of `id` the rows slide from where they stand to their new place, and the sum counts up.
local function Slide(id)
    if not (panel and parts.built and panel:IsShown()) then return end
    local before, rows, left, sum = RowKeys(), parts.rows or 0, SlideLeft(), parts.sumShown
    local running = slide
    fm.Redraw()
    local off, now = {}, GetTime()
    for key, i in pairs(RowKeys()) do
        local was = before[key]
        if was then off[i] = was + left * (running and running.off[was] or 0) - i
        elseif key ~= id then fading[key] = now end -- the head of a new group
    end
    slide = { t0 = now, off = off, rows = rows + left * (running and running.rows or 0) - (parts.rows or 0), sum = sum }
    Watch()
    fm.Redraw()
end

-- caught, its icon stands above the cast bar: the list does not count it yet
function fm.WaitCatchRow(id, n)
    local w = waiting[id] or { n = 0 }
    waiting[id] = w
    w.n, w.till = w.n + n, GetTime() + WAIT_MAX
end

-- the icon sets off: a new kind gets its row, empty. True when it did.
function fm.OpenCatchRow(id, n)
    if not waiting[id] or RowKeys()[id] then return false end
    held[id], fading[id] = { n = n, till = GetTime() + HOLD_MAX }, nil
    Watch()
    TakeIn(id, n)
    Slide(id)
    return true
end

-- the icon is there; n: what the list does not count yet
function fm.LandCatchRow(id, n)
    if held[id] then held[id] = nil; fading[id] = GetTime() end
    if n > 0 then TakeIn(id, n) end
    Slide(id)
end

-- Fades out to the right; alpha 0 hides it.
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
        else
            chip.back:SetColorTexture(1, 0.82, 0, on and 0.22 or 0)
            chip.line:SetColorTexture(1, 0.82, 0, on and 0.9 or 0)
        end
        chip.label:SetText((on and "|cffffd100" or "|cff9d9d9d") .. L(chip.title) .. "|r")
    end
end

local function UpdateCaught(s)
    local rows, rowOf, sum, biggest = {}, nil, 0, 0
    local items = s and Landed(s)
    if s and (next(items) or next(s.opened or {})) then
        rows, rowOf, sum, biggest = fm.CatchRows(items, s.opened, s.openedN, s.openedCopper,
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

local function RowAt(idx) return parts.rowData and parts.rowData[parts.scroll + idx] end

-- a head or container folds, a shift-click links the item
function fm.CatchRowClick(idx)
    local row = RowAt(idx)
    if not row then return end
    if row.kind == "group" then
        parts.collapsed["g:" .. row.key] = not parts.collapsed["g:" .. row.key] or nil
    elseif fm.ClickLink(row.id) then
        return
    elseif row.fold then
        parts.collapsed[row.id] = not parts.collapsed[row.id] or nil
    else
        return
    end
    fm.Redraw()
end

-- the price and its source, the value of the pile and its share of the session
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
        lines[#lines + 1] = row.chest and (row.average or fm.worth.PerOpening(row.id)) and LF("Average opening: %s", fm.ShortMoney(row.average or row.each, true))
            or row.each > 0 and LF("Each: %s (%s)", fm.ShortMoney(row.each, true), L(source == "AH" and "auction house" or "vendor"))
            or L("No price known")
        lines[#lines + 1] = LF("Value: %s", fm.ShortMoney(row.value, true))
        if (parts.sessionValue or 0) > 0 and row.value > 0 then
            lines[#lines + 1] = LF("%d%% of the session value", math.floor(row.value / parts.sessionValue * 100 + 0.5))
        end
        if row.chest and (row.opened or 0) > 0 then
            lines[#lines + 1] = LF("Opened %d of %d", row.opened, row.count)
        elseif row.bags then
            lines[#lines + 1] = LF("%d opened from the bags, none caught in this session", row.bags)
        end
        if row.fold then lines[#lines + 1] = grey(L("Click: show or hide what came out.")) end
        lines[#lines + 1] = grey(L("Shift-click: link in the chat."))
        local head, cook
        if fm.CookLines then head, cook = fm.CookLines(row.id) end -- (an "and" would keep only the first value)
        if head then
            lines[#lines + 1] = { head, 1, 0.82, 0, true }
            for _, c in ipairs(cook) do lines[#lines + 1] = { c[1], 1, 1, 1, false, c[2] } end
        end
    end
    local x = panel:GetCenter()
    local left = x and UIParent:GetWidth() and x * panel:GetEffectiveScale() < UIParent:GetWidth() * UIParent:GetEffectiveScale() / 2
    fm.ShowTip(owner, left and "ANCHOR_RIGHT" or "ANCHOR_LEFT", lines)
end

function fm.Redraw()
    if fm.settings and fm.settings.Refresh then fm.settings.Refresh() end -- an option changed by command or icon
    -- parts.built: a half built window has no buttons yet
    if not panel or not parts.built or not panel:IsShown() then return end
    parts.mode:SetText(fm.mode.on and ("|cff33ff33" .. L("Fishing") .. "|r") or L("Start fishing"))
    parts.immersion:SetText(fm.zenActive and (L("Immersion") .. ": |cff33ff33" .. L("on") .. "|r") or (L("Immersion") .. ": " .. L("off")))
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

---------------- Targets for Flight.lua

-- Where the icon of `id` sits in the list, in UIParent coordinates, else the heading; nil while hidden or folded.
function fm.CaughtTarget(id)
    if not (panel and parts.built and panel:IsShown()) or fm.db.caughtCollapsed then return nil end
    local k = panel:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local row = parts.rowOf and parts.rowOf[id]
    local cell = row and parts.cells[row - parts.scroll] -- scrolled out of sight
    if cell and cell.name:IsShown() and cell.name:GetLeft() then
        return (cell.name:GetLeft() + 7) * k, (cell.name:GetTop() - ROW_H / 2) * k
    end
    local x, y = parts.caughtHead:GetCenter()
    if x then return x * k, y * k end
end

-- nil when it cannot be seen
function fm.SkillBarTarget()
    local bar = parts.zone and parts.zone.skill
    if panel and parts.built and panel:IsShown() and parts.zone:IsShown() and bar:IsShown() then return bar end
end

---------------- Showing and hiding

local function ApplyModeNow()
    if InCombatLockdown() then pendingMode = true; return end
    pendingMode = false
    if fm.mode.on and panel and not panel:IsShown() then panel:Show() end
    fm.Redraw()
end
fm.WhenMode(function() C_Timer.After(0, ApplyModeNow) end)
fm.On("PLAYER_REGEN_ENABLED", function() if pendingMode then ApplyModeNow() end end)

-- False when the window could not be changed (none yet, or combat).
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
    -- said at once with its line: a half built window stays black otherwise
    local ok, err = xpcall(BuildWindow, function(e) return tostring(e) .. " " .. (debugstack and debugstack(2, 2, 0) or "") end)
    if not ok then fm.Print("|cffff0000window build failed: " .. err .. "|r") return end
    local show = fm.db.showOnLogin and fm.ProfessionName() and true or false
    panel:SetShown(show) -- a new frame is shown at once
end)

fm.OnTick(function() fm.Redraw() end)
