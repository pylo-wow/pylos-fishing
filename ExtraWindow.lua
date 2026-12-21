-- ExtraWindow.lua: on a Sunday in Stranglethorn Vale the extra window (Extras.lua) has a page for the Extravaganza: before
-- it a heading with the countdown and the hearthstone check; while it runs the time left, a bar with the Tastyfish
-- counter (x/40 until the Master Angler quest is handed in, then just the fish in the bags) and the three rare fish of
-- the week as icons. Numbers come from Extravaganza.lua.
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
local TOP, BAR_H, ROW_H, ICON = 28, 29, 30, 34 -- the blocks start under the label row of the page
local BUTTON_X, SPACE, BOTTOM = 14, 16, 20 -- left edge of the label; between two rows; under the last row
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

local parts = {}

local function Text(parent, template, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlight")
    fs:SetJustifyH(justify or "LEFT")
    return fs
end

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

-- the page: what it is waiting for and the clock, the bar of the Skills and Journal windows (SkillsBarTemplate: blue,
-- green once won), the hearthstone check, the rare fish of the week
local function Build(content)
    parts.content = content
    parts.label = Text(content, "GameFontNormal", "LEFT")
    parts.label:SetPoint("TOPLEFT", BUTTON_X, -4)
    parts.clock = Text(content, "GameFontHighlightLarge", "RIGHT")
    parts.clock:SetPoint("TOPRIGHT", -PAD, -2)
    parts.bar = CreateFrame("StatusBar", nil, content, "SkillsBarTemplate")
    parts.bar:SetWidth(INNER)
    parts.bar:SetPoint("TOPLEFT", PAD, -TOP)
    -- the hearthstone check, and the result after the end
    parts.row = CreateFrame("Frame", nil, content)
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
    parts.rareLabel = Text(content, "GameFontNormalSmall", "LEFT")
    parts.rareLabel:SetText(L("Rare fish this week"))
    parts.rares = {}
    for i = 1, #fm.extra.RARE do parts.rares[i] = BuildRare(content) end
end

local function Set(shown, ...) for _, f in ipairs({ ... }) do f:SetShown(shown) end end

-- the line of the row: after its icon, or from the left edge when there is none
local function TextBeside(icon)
    parts.rowText:ClearAllPoints()
    parts.rowText:SetPoint("LEFT", icon and parts.rowIcon or parts.row, icon and "RIGHT" or "LEFT", icon and 10 or 4, 0)
    parts.rowText:SetPoint("RIGHT", parts.row, "RIGHT", -2, 0)
end

-- fills the page; returns its height
local function Draw(s)
    local content = parts.content
    if parts.hint then parts.hint:Hide() end
    Set(true, parts.label, parts.clock)
    parts.label:SetText(s.label)
    parts.clock:SetText(s.clock)
    local running = s.bar ~= nil -- running or handing in: bar and rare fish
    Set(running, parts.bar, parts.rareLabel)
    Set(not running, parts.row)
    for _, b in ipairs(parts.rares) do b:SetShown(running) end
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
        parts.rareLabel:SetPoint("LEFT", content, "TOPLEFT", PAD + 2, y - ICON / 2)
        for i, r in ipairs(s.rares) do
            local b2 = parts.rares[i]
            b2.fish, b2.reward = r.fish, r.reward
            b2.icon:SetTexture(fm.ItemIcon(r.fish) or "Interface/Icons/INV_Misc_QuestionMark")
            if b2.icon.SetDesaturated then b2.icon:SetDesaturated(not r.got) end
            b2.icon:SetAlpha(r.got and 1 or 0.5)
            b2.border:SetShown(r.got)
            b2:ClearAllPoints()
            b2:SetPoint("TOPRIGHT", content, "TOPRIGHT", -(PAD + 2) - (#s.rares - i) * (ICON + 10), y)
        end
        height = -y + ICON + BOTTOM
    elseif s.phase == "before" then
        parts.rowIcon:SetTexture(HEARTHSTONE)
        parts.rowIcon:Show()
        TextBeside(true)
        parts.rowText:SetText(s.hearth.ok and ("|cff33ff33" .. L("Hearthstone is set to Booty Bay") .. "|r")
            or ("|cffffd100" .. LF("Hearthstone: %s. Set it to Booty Bay.", s.hearth.bind) .. "|r"))
    end
    return height
end

-- The tab is always there, greyed out except on Sundays (server time), when the event can run.
local function Sunday() return (ServerNow()) == 1 end

local function DrawIdle()
    local content = parts.content
    if not parts.hint then
        parts.hint = Text(content, "GameFontHighlight", "LEFT")
        parts.hint:SetPoint("TOPLEFT", PAD, -TOP)
        parts.hint:SetPoint("TOPRIGHT", -PAD, -TOP)
        parts.hint:SetWordWrap(true)
    end
    Set(false, parts.label, parts.clock, parts.bar, parts.rareLabel, parts.row)
    for _, b in ipairs(parts.rares) do b:SetShown(false) end
    parts.hint:SetText(Sunday() and L("The Extravaganza runs here: go to Stranglethorn Vale.") or L("The Extravaganza is on Sundays only."))
    parts.hint:Show()
    return TOP + 40 + BOTTOM
end

fm.extras.Add{ key = "extravaganza", name = "STV Fishing Extravaganza", icon = "Interface/Icons/Trade_Fishing",
    item = 19970, -- the icon of the Arcanite Fishing Pole, as in the Journal
    visible = function() return fm.db.extraWindow ~= false end,
    inactive = function() return not Sunday() end,
    last = true,
    tip = function()
        return { { Sunday() and "Active today" or "Active on Sundays only", Sunday() and 0.25 or 0.6, Sunday() and 1 or 0.6, Sunday() and 0.25 or 0.6 },
            { "Sundays 2 pm to 4 pm server time in Stranglethorn Vale.", 0.8, 0.8, 0.8, true } }
    end,
    attention = function() local s = win.Status(); return s ~= nil and s.bar ~= nil and s.phase ~= "over" end, -- it is on
    autoOpen = function() local s = win.Status(); return s and s.phase == "running" and date("%Y-%m-%d", time()) or nil end, -- the start
    Build = Build, Draw = function() local s = win.Status(); if s then return Draw(s) end; return DrawIdle() end }
