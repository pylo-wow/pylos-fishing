-- ExtraWindow.lua: on a Sunday in Stranglethorn Vale a second window hangs under the fish window, as wide
-- as it and in the same look (Skills window): before the Extravaganza a heading with the countdown and the hearthstone
-- check; while it runs the time left, a bar with the Tastyfish counter (x/40 until the Master Angler quest is handed in,
-- then just the fish in the bags) and the three rare fish of the week as icons. Numbers come from Extravaganza.lua.
local _, fm = ...
local L, LF = fm.L, fm.LF
local win = {}
fm.extraWindow = win

local STV = 1434
local BOOTY_BAY = { ["Booty Bay"] = true, ["Beutebucht"] = true } -- the hearthstone place as the client names it
-- shortcut: server time of the start (2 pm Sunday) and the end (2 hours later, the schools go on after it), no check
-- against the yell
local START, END, HAND_IN = 14 * 3600, 16 * 3600, 18 * 3600 -- the fish can be handed in for 2 more hours
win.START, win.END, win.HAND_IN = START, END, HAND_IN

local WIDTH, PAD = 300, 14
local INNER = WIDTH - 2 * PAD
local TOP, BAR_H, ROW_H, ICON = 62, 29, 30, 34 -- the blocks start under the label row
local BUTTON_X, GAP, SPACE, BOTTOM = 14, 14, 16, 20 -- left edge of the label; between the windows; between two rows; under the last row
local FOLDED_H, TOP_KEEP, BOTTOM_KEEP = 62, 71, 40 -- folded as the fish window is (Panel.lua): the label row and the clock, the corners cut by fm.FoldCorners
local PLUS, MINUS = "Interface/Buttons/UI-PlusButton-Up", "Interface/Buttons/UI-MinusButton-Up"
local CORNER = 5 -- the left corner of the portrait frame reaches 13 px out, that of the plain frame 8: the art is that much wider
local HEARTHSTONE = "Interface/Icons/INV_Misc_Rune_01"

local function Clock(seconds)
    seconds = math.max(0, math.floor(seconds))
    return ("%d:%02d:%02d"):format(math.floor(seconds / 3600), math.floor(seconds % 3600 / 60), seconds % 60)
end

-- Server weekday (1 = Sunday) and seconds into the server day. The game gives whole minutes: the seconds are counted from
-- the moment the minute was seen to change; before that first change they count as 0.
local lastMinute, edge
local function ServerNow()
    -- exact to the second: the server clock plus the offset measured from the calendar (Extravaganza.lua)
    local offset = fm.db and fm.db.serverOffset
    if offset and GetServerTime then
        local t = GetServerTime() + offset
        return (math.floor(t / 86400) + 4) % 7 + 1, t % 86400 -- 1 January 1970 was a Thursday; 1 = Sunday
    end
    local get = C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime
    local cal = get and get()
    if not cal then return nil end
    local minute = cal.hour * 60 + cal.minute
    local now = GetTime()
    if minute ~= lastMinute then
        edge = lastMinute and now or nil -- the first reading has no edge yet
        lastMinute = minute
    end
    return cal.weekday, minute * 60 + (edge and math.min(59, now - edge) or 0)
end
win.ServerNow = ServerNow

-- What the window says, or nil when it has nothing to say (not Sunday, or not in Stranglethorn Vale):
-- { phase = "before" | "running" | "handin" | "over", label, clock, lines = { text, ... }, bar = { have, need, won }, hearth = { ok, bind },
--   rares = { { fish, got }, ... }, result }
function win.Status()
    local ex = fm.extra
    local weekday, sod = ServerNow()
    if fm.db.extraWindow == false or weekday ~= 1 or not sod or fm.Whereabouts() ~= STV then return nil end
    local week = ex.Week(time(), true)
    local won = week and week.won and true or false
    if sod < START then
        local bind = GetBindLocation and GetBindLocation() or "?"
        local ok = BOOTY_BAY[bind] == true
        return { phase = "before", label = L("Starts in"), clock = Clock(START - sod), hearth = { ok = ok, bind = bind },
            lines = { L("Starts in") .. " " .. Clock(START - sod), ok and ("|cff33ff33" .. L("Hearthstone is set to Booty Bay") .. "|r")
                or ("|cffffd100" .. LF("Hearthstone: %s. Set it to Booty Bay.", bind) .. "|r") } }
    end
    local have = fm.ItemCount(ex.TASTY)
    local handIn = sod >= END -- over, but the fish still count until the hand-in time is up
    local toHandIn = have > 0
    for _, r in ipairs(ex.RARE) do toHandIn = toHandIn or fm.ItemCount(r.fish) > 0 end
    local rares, names = {}, {}
    for i, r in ipairs(ex.RARE) do
        local got = week and (week.rares[r.fish] or 0) > 0 or false
        rares[i] = { fish = r.fish, reward = r.reward, got = got }
        if got then names[#names + 1] = fm.ItemName(r.fish) or (L("item") .. " " .. r.fish) end
    end
    if sod >= HAND_IN or (handIn and not toHandIn) then -- nothing left to hand in: no need to wait for 6 pm
        local caught = week and week.fish or 0
        return { phase = "over", label = L("Event over"), clock = won and ("|cff33ff33" .. L("Won") .. "|r") or L("No win"), rares = rares,
            bar = { have = caught, need = ex.NEEDED, won = won, text = LF("%d Tastyfish caught", caught) },
            lines = { L(won and "Event over: won" or "Event over: no win"), LF("%d Tastyfish caught", caught) } }
    end
    local label, left = L(handIn and "Hand in within" or "Ends in"), (handIn and HAND_IN or END) - sod
    return { phase = handIn and "handin" or "running", label = label, clock = Clock(left), rares = rares,
        -- from 4 pm the win is decided: the bar says so, the fish in the bags can still be handed in
        bar = { have = have, need = ex.NEEDED, won = won, text = handIn and ((won and (L("Won") .. " - ") or (L("No win") .. " - ")) .. LF("%d Tastyfish", have)) or nil },
        lines = { label .. " " .. Clock(left),
            won and LF("Tastyfish: %d", have) or LF("Tastyfish: %d/%d", have, ex.NEEDED),
            L("Rare this week:") .. " " .. (#names > 0 and table.concat(names, ", ") or L("none yet")) } }
end

local frame, parts = nil, {}

local function Text(parent, template, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlight")
    fs:SetJustifyH(justify or "LEFT")
    return fs
end

-- the bar of the Skills and Journal windows (SkillsBarTemplate): blue, green once won
local function BuildRare(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(ICON, ICON)
    b.border = b:CreateTexture(nil, "BACKGROUND")
    b.border:SetPoint("TOPLEFT", -2, 2); b.border:SetPoint("BOTTOMRIGHT", 2, -2)
    b.border:SetColorTexture(0.95, 0.72, 0.12, 1)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    b:SetScript("OnEnter", function(self) if self.fish then fm.extra.ShowRareTip(self, self.fish, self.reward) end end)
    b:SetScript("OnLeave", fm.extra.HideRareTip)
    return b
end

-- Same frame as the journal (title bar, no portrait), hung to the width of the fish window.
local function Build(panel)
    frame = CreateFrame("Frame", "PylosFishingExtraWindow", fm.Root(), "PortraitFrameTemplate")
    frame:SetFrameStrata("MEDIUM")
    frame:SetTitle(L("STV Fishing Extravaganza"))
    if frame.SetBorder then frame:SetBorder("ButtonFrameTemplateNoPortrait") end -- no big icon, as in the journal
    if frame.SetPortraitShown then frame:SetPortraitShown(false) end
    if frame.Bg then frame.Bg:Hide() end -- the template's rock texture is cut for the portrait frame and reaches past the plain edge
    local bg = fm.SkillsBackground(frame)
    if bg then bg:SetPoint("TOPLEFT", 5, -21) end -- the plain frame's left edge sits 3 px further in: the dark art must not reach past it
    local close = frame.CloseButton
    if close then close:Hide() end -- it follows the fish window
    -- the button of the fish window to fold: in the place of the close button, the same red look and size
    parts.fold = CreateFrame("Button", nil, frame)
    local cw, ch = close and close:GetWidth(), close and close:GetHeight()
    parts.fold:SetSize(type(cw) == "number" and cw > 0 and cw or 24, type(ch) == "number" and ch > 0 and ch or 24)
    if close then parts.fold:SetPoint("RIGHT", close, "RIGHT", 0, 0) else parts.fold:SetPoint("TOPRIGHT", -4, -1) end
    parts.fold:SetFrameLevel(math.max(510, frame:GetFrameLevel() + 10)) -- the level of the title bar (510 as in the fish window), else its art covers the button
    if parts.fold.SetHighlightAtlas then parts.fold:SetHighlightAtlas("RedButton-Highlight", "ADD")
    else parts.fold:SetHighlightTexture("Interface/Buttons/UI-Common-MouseHilight", "ADD") end
    parts.fold:SetScript("OnClick", function()
        fm.db.extraFolded = not fm.db.extraFolded
        win.Refresh()
    end)
    parts.fold:SetScript("OnEnter", function(self)
        fm.ShowTip(self, "ANCHOR_TOP", { L(fm.db.extraFolded and "Unfold the window" or "Fold the window"),
            { L("Only the countdown stays."), 1, 0.82, 0, true } })
    end)
    parts.fold:SetScript("OnLeave", function() fm.HideTooltip() end)
    -- what it is waiting for, and the clock
    parts.label = Text(frame, "GameFontNormal", "LEFT")
    parts.label:SetPoint("TOPLEFT", BUTTON_X, -34)
    parts.clock = Text(frame, "GameFontHighlightLarge", "RIGHT")
    parts.clock:SetPoint("TOPRIGHT", -PAD, -32)
    parts.bar = CreateFrame("StatusBar", nil, frame, "SkillsBarTemplate")
    parts.bar:SetWidth(INNER)
    parts.bar:SetPoint("TOPLEFT", PAD, -TOP)
    -- the hearthstone check, and the result after the end
    parts.row = CreateFrame("Frame", nil, frame)
    parts.row:SetSize(INNER, ROW_H)
    parts.row:SetPoint("TOPLEFT", PAD, -TOP)
    parts.rowIcon = parts.row:CreateTexture(nil, "ARTWORK")
    parts.rowIcon:SetSize(26, 26)
    parts.rowIcon:SetPoint("LEFT", 2, 0)
    parts.rowIcon:SetTexture(HEARTHSTONE)
    parts.rowIcon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    parts.rowText = Text(parts.row, "GameFontHighlight", "LEFT")
    parts.rowText:SetPoint("LEFT", parts.rowIcon, "RIGHT", 10, 0)
    parts.rowText:SetPoint("RIGHT", parts.row, "RIGHT", -2, 0)
    -- the rare fish of the week
    parts.rareLabel = Text(frame, "GameFontNormalSmall", "LEFT")
    parts.rareLabel:SetText(L("Rare fish this week"))
    parts.rares = {}
    for i = 1, #fm.extra.RARE do parts.rares[i] = BuildRare(frame) end
    frame:Hide()
end

-- Under the fish window when the screen has room for it there, else above it.
local below
local function Place(panel)
    local room = panel:GetBottom()
    local wantBelow = not room or room >= frame:GetHeight() + GAP
    if wantBelow == below then return end
    below = wantBelow
    frame:ClearAllPoints()
    if below then
        frame:SetPoint("TOPLEFT", panel, "BOTTOMLEFT", -CORNER, -GAP)
        frame:SetPoint("TOPRIGHT", panel, "BOTTOMRIGHT", 0, -GAP)
    else
        frame:SetPoint("BOTTOMLEFT", panel, "TOPLEFT", -CORNER, GAP)
        frame:SetPoint("BOTTOMRIGHT", panel, "TOPRIGHT", 0, GAP)
    end
end
function win.Below() return below end

local function Set(shown, ...) for _, f in ipairs({ ... }) do f:SetShown(shown) end end

-- the line of the row: after its icon, or from the left edge when there is none
local function TextBeside(icon)
    parts.rowText:ClearAllPoints()
    parts.rowText:SetPoint("LEFT", icon and parts.rowIcon or parts.row, icon and "RIGHT" or "LEFT", icon and 10 or 4, 0)
    parts.rowText:SetPoint("RIGHT", parts.row, "RIGHT", -2, 0)
end

local function Draw(s)
    parts.label:SetText(s.label)
    parts.clock:SetText(s.clock)
    local folded = fm.db.extraFolded and true or false
    if parts.fold.SetNormalAtlas and parts.fold.SetPushedAtlas then -- the red style of the close button
        local atlas = folded and "RedButton-Expand" or "RedButton-Condense"
        parts.fold:SetNormalAtlas(atlas)
        parts.fold:SetPushedAtlas(atlas .. "-Pressed")
    else
        parts.fold:SetNormalTexture(folded and PLUS or MINUS)
    end
    local running = s.bar ~= nil -- running or handing in: bar and rare fish
    Set(running and not folded, parts.bar, parts.rareLabel)
    Set(not running and not folded, parts.row)
    for _, b in ipairs(parts.rares) do b:SetShown(running and not folded) end
    local height = TOP + ROW_H + BOTTOM
    if running then
        local b = s.bar
        local frac = b.won and 1 or math.min(1, b.have / b.need)
        local bar = parts.bar
        local CT = ColoredProgressBarMixin and ColoredProgressBarMixin.ColorType
        if CT and bar.SetFillTextureByColorType then bar:SetFillTextureByColorType(b.won and CT.Green or CT.Blue) end
        bar.Fill:SetShown(frac > 0) -- a width of 0 would draw the whole art
        if frac > 0 then
            bar:SetFillWidth(frac * (INNER - 12))
            bar.Fill:SetTexCoord(0, frac, 1, 0)
        end
        bar:SetText(b.text or (b.won and LF("Tastyfish %d", b.have) or LF("Tastyfish %d/%d", b.have, b.need)))
        local y = -(TOP + BAR_H + SPACE)
        parts.rareLabel:ClearAllPoints()
        parts.rareLabel:SetPoint("LEFT", frame, "TOPLEFT", PAD + 2, y - ICON / 2)
        for i, r in ipairs(s.rares) do
            local b2 = parts.rares[i]
            b2.fish, b2.reward = r.fish, r.reward
            b2.icon:SetTexture(fm.ItemIcon(r.fish) or "Interface/Icons/INV_Misc_QuestionMark")
            if b2.icon.SetDesaturated then b2.icon:SetDesaturated(not r.got) end
            b2.icon:SetAlpha(r.got and 1 or 0.5)
            b2.border:SetShown(r.got)
            b2:ClearAllPoints()
            b2:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -(PAD + 2) - (#s.rares - i) * (ICON + 10), y)
        end
        height = -y + ICON + BOTTOM
    elseif s.phase == "before" then
        parts.rowIcon:SetTexture(HEARTHSTONE)
        parts.rowIcon:Show()
        TextBeside(true)
        parts.rowText:SetText(s.hearth.ok and ("|cff33ff33" .. L("Hearthstone is set to Booty Bay") .. "|r")
            or ("|cffffd100" .. LF("Hearthstone: %s. Set it to Booty Bay.", s.hearth.bind) .. "|r"))
    end
    frame:SetHeight(folded and FOLDED_H or height)
    fm.FoldCorners(frame, folded, TOP_KEEP, BOTTOM_KEEP)
end

function win.Frame() return frame end
function win.FoldButton() return parts.fold end

local hooked
function win.Refresh()
    local panel = fm.PanelFrame and fm.PanelFrame()
    if panel and not hooked then
        hooked = true -- follow the fish window at once, not with the next tick
        panel:HookScript("OnShow", win.Refresh)
        panel:HookScript("OnHide", win.Refresh)
    end
    local status = panel and panel:IsShown() and win.Status() or nil
    if not status then
        if frame then frame:Hide() end
        return
    end
    if not frame then Build(panel) end
    frame:SetScale(panel:GetScale())
    Draw(status)
    Place(panel)
    frame:Show()
end

fm.OnTick(win.Refresh)
