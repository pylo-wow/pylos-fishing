-- The small window with the options of the cast window (settings.CAST in Options.lua). While it is open the cast window beside it
-- shows all it has at once and no bar goes on (castBar.Demo, flight.Demo). A cast or a fight closes it. And the notice that leads to
-- it: after the first cast with the arcs, for those who knew the cast window without them.
local _, fm = ...
local L = fm.L
local castOptions = {}
fm.castOptions = castOptions

local WIDTH, PAD, HEAD, FOOT = 340, 10, 32, 42
local ROW, CAP = 27, 26
local BESIDE = 260 -- from the middle of the cast window: past the outer icons of the arcs

local win, placed, notice
local caps = {} -- section -> its title

local function Close() win:Hide() end

-- on the other side of the catches, its top `up` over the middle of the screen
local function Beside(frame, up)
    local arcs = fm.db.castLook == "arcs"
    local x = fm.flight.CenterOf(fm.castBar.Frame()) or UIParent:GetWidth() / 2
    local left = arcs and fm.db.catchSide == "right" or not arcs and x > UIParent:GetWidth() * 0.6
    local away = BESIDE * math.max(1, arcs and fm.CastScale() or 1)
    frame:ClearAllPoints()
    frame:SetPoint(left and "TOPRIGHT" or "TOPLEFT", UIParent, "BOTTOMLEFT", x + (left and -away or away), UIParent:GetHeight() / 2 + up)
end

-- a larger cast window may reach under it, then it can be dragged
local function Place()
    local key = fm.db.castLook == "arcs" and fm.db.catchSide or fm.db.castLook
    if key == placed then return end
    placed = key
    Beside(win, 290)
end

local function Cap(section)
    local cap = caps[section]
    if not cap then
        cap = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        cap:SetText(L(section))
        caps[section] = cap
    end
    return cap
end

function castOptions.Refresh()
    if not (win and win:IsShown()) then return end
    fm.flight.Demo(true) -- it can be switched on and off here
    Place()
    for _, cap in pairs(caps) do cap:Hide() end
    local y, section = HEAD, nil
    for _, option in ipairs(fm.settings.CAST) do
        local row, shown = fm.settings.Row(option, win, ROW), fm.settings.Shown(option)
        row.frame:SetShown(shown)
        if shown then
            if option.section ~= section then
                section = option.section
                local cap = Cap(section)
                cap:SetPoint("TOPLEFT", PAD + 8, -y - 9)
                cap:Show()
                y = y + CAP
            end
            row.refresh()
            row.frame:SetAlpha(fm.settings.Dim(option) and 0.45 or 1)
            row.frame:SetPoint("TOPLEFT", PAD, -y)
            y = y + ROW
        end
    end
    win:SetHeight(y + FOOT)
end

local function Build()
    win = fm.NewDialog("PylosFishingCastOptions", fm.RANK_BOOK)
    win:SetFrameStrata("HIGH") -- under the game's color picker
    win:SetFrameLevel(100)     -- over the cast window
    win:SetWidth(WIDTH)
    win:SetMovable(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", 0, -12)
    title:SetText(L("Cast window"))
    fm.CloseButton(win, Close)
    fm.list.Button(win, L("Reset"), fm.settings.AskCast):SetPoint("BOTTOMLEFT", PAD + 4, PAD + 2)
    fm.list.Button(win, L("Done"), Close):SetPoint("BOTTOMRIGHT", -PAD - 4, PAD + 2)
    win:HookScript("OnHide", function()
        if fm.barColors.picking then ColorPickerFrame:Hide() end
        fm.castBar.Demo(false)
        fm.flight.Demo(false)
    end)
end

function castOptions.Frame() return win end

function castOptions.Open()
    if InCombatLockdown() then fm.Print(L("Not possible in combat.")) return end
    if not win then Build() end
    if notice then notice:Hide() end
    fm.book.Close()
    fm.castBar.Demo(true) -- first: it stands beside it
    placed = nil
    win:Show()
    castOptions.Refresh()
end

---------------- the notice

local function OtherLook() return L(fm.db.castLook == "arcs" and "Old look" or "New look") end

local function Switch(button) -- it stays open: to look at both
    fm.db.castLook = fm.db.castLook == "arcs" and "window" or "arcs"
    fm.castBar.Place()
    fm.settings.Refresh()
    button.Write(OtherLook())
end

function castOptions.Tell()
    if not notice then
        notice = fm.NewDialog("PylosFishingNewLook", fm.RANK_ASK)
        fm.DressNotice(notice, "Interface/Icons/Trade_Fishing", function() notice:Hide() end)
        local high = notice.Write(L("New cast window"), L("Now as arcs around your character. You can change and customize it any time in the settings.")) + 10
        notice.look = fm.list.Button(notice, nil, Switch)
        notice.look:SetPoint("TOPLEFT", fm.NOTICE_PAD, -high)
        fm.list.Button(notice, L("Customize"), castOptions.Open):SetPoint("TOPRIGHT", -fm.NOTICE_PAD, -high)
        notice:SetHeight(high + 22 + fm.NOTICE_PAD)
        notice:HookScript("OnHide", function() fm.db.arcsTold = true end)
    end
    notice.look.Write(OtherLook())
    Beside(notice, 60)
    notice:Show()
end

fm.OnInit(function() if fm.newPlayer then fm.db.arcsTold = true end end) -- they know no other

fm.Listen("CAST_RESULT", function()
    if fm.db.arcsTold or fm.db.castLook ~= "arcs" or not (fm.mode.on and fm.db.castTimer) or InCombatLockdown() then return end
    if not (win and win:IsShown()) then castOptions.Tell() end
end)

fm.Listen("LINE_OUT", function() if win then Close() end end)
fm.On("PLAYER_REGEN_DISABLED", function()
    if win then Close() end
    if notice and notice:IsShown() then notice:Hide(); fm.db.arcsTold = false end -- again after the next cast
end)
