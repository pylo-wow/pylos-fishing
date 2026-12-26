-- The small window with the options of the cast window (settings.CAST in Options.lua). While it is open the cast window beside it
-- shows all it has at once and no bar goes on (castBar.Demo, flight.Demo). A cast or a fight closes it.
local _, fm = ...
local L = fm.L
local castOptions = {}
fm.castOptions = castOptions

local WIDTH, PAD, HEAD, FOOT = 340, 10, 32, 42
local ROW, CAP = 27, 26
local BESIDE = 260 -- from the middle of the cast window: past the outer icons of the arcs

local win, placed
local caps = {} -- section -> its title

local function Close() win:Hide() end

-- on the other side of the catches; a larger cast window may reach under it, then it can be dragged
local function Place()
    local arcs = fm.db.castLook == "arcs"
    local key = arcs and fm.db.catchSide or fm.db.castLook
    if key == placed then return end
    placed = key
    local x = fm.flight.CenterOf(fm.castBar.Frame()) or UIParent:GetWidth() / 2
    local left = arcs and fm.db.catchSide == "right" or not arcs and x > UIParent:GetWidth() * 0.6
    local away = BESIDE * math.max(1, arcs and fm.CastScale() or 1)
    win:ClearAllPoints()
    win:SetPoint(left and "TOPRIGHT" or "TOPLEFT", UIParent, "BOTTOMLEFT", x + (left and -away or away), UIParent:GetHeight() / 2 + 290)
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
    fm.book.Close()
    fm.castBar.Demo(true) -- first: it stands beside it
    placed = nil
    win:Show()
    castOptions.Refresh()
end

fm.Listen("LINE_OUT", function() if win then Close() end end)
fm.On("PLAYER_REGEN_DISABLED", function() if win then Close() end end)
