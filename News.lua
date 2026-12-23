-- What is new, once after an update: a window beside the fish window, the first time that window is open (login says
-- nothing). It waits for the end of a fight, for the line and for an open journal, and comes again until it was closed.
-- For a release with something to tell: a new `version` and at most 7 points here, the old German texts out of deDE.lua.
-- A release with fixes only leaves this file alone: nobody sees a window.
local _, fm = ...
local L, LF = fm.L, fm.LF
local news = {}
fm.news = news

news.version = "1.2.0"
news.points = { -- { icon, title, one sentence }
    { "INV_Crate_01", "Containers open by themselves",
        "Chests, crates and clams open at the start of a cast and in pauses, without a key press. Needs auto loot and 5 free bag slots." },
    { "INV_Misc_Map_01", "Map of your catches",
        "Click a fish in the collection of the journal: a map shows where you caught it, in a pool or in open water. It fills from this version on." },
    { "INV_Misc_Book_09", "Skill check in the journal",
        "Pick a zone: your chance to land a fish there, and which pole, gear, lure and food would raise it." },
    { "Trade_Fishing", "New cast timer",
        "Shows what your key does next and what is missing, with buttons for lure and food, water walking and your mount." },
    { "INV_Misc_Coin_01", "Every catch with its own total",
        "Name and value of each item, the total under it. A new catch moves the older ones up." },
    { "INV_Misc_Orb_03", "Lure and food without waste",
        "The key takes the weakest pair with which no fish gets away, else the strongest." },
    { "INV_Misc_Gem_Crystal_02", "See-through windows",
        "All windows have a dark background now that you can slightly see through. The old look is in the settings under Display, theme Blizzard." },
}

local TOP, SIDE, ICON, GAP, FOOT = 40, 20, 36, 16, 50
local win, rows = nil, {}

local function Seen() fm.db.newsSeen = news.version end

local function Close() Seen(); win:Hide() end

-- the texts wrap with the width of the window, so its height follows them
local function Layout()
    local y = TOP
    for _, row in ipairs(rows) do
        row.text:SetWidth(win.width - 2 * SIDE - ICON - 12)
        row.icon:SetPoint("TOPLEFT", SIDE, -y)
        y = y + math.max(ICON, row.title:GetStringHeight() + 4 + row.text:GetStringHeight()) + GAP
    end
    win:SetHeight(y + FOOT - GAP)
end

local function Build(panel)
    win = fm.flyout.Create({ name = "PylosFishingNews", title = LF("New in %s", news.version), panel = panel, tabs = {},
        selected = function() end, onDock = Layout })
    for i, point in ipairs(news.points) do
        local row = {}
        row.icon = win:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(ICON, ICON)
        row.icon:SetTexture("Interface/Icons/" .. point[1])
        row.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
        row.title = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        row.title:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 12, 0)
        row.title:SetText(L(point[2]))
        row.text = win:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.text:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -4)
        row.text:SetJustifyH("LEFT")
        row.text:SetText(L(point[3]))
        rows[i] = row
    end
    local again = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    again:SetPoint("BOTTOMLEFT", SIDE, 20)
    again:SetText(L("Read it again: /pf news"))
    local ok = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    ok:SetSize(110, 24)
    ok:SetPoint("BOTTOMRIGHT", -SIDE, 14)
    ok:SetText(L("Got it"))
    ok:SetScript("OnClick", Close)
    win.CloseButton:SetScript("OnClick", Close)
end

local function Open(panel)
    if not win then Build(panel) end
    win:Show()
end

-- the page in the settings (Options.lua)
function news.Lines()
    local lines = { { cap = "Pylos Fishing " .. news.version } }
    for _, point in ipairs(news.points) do
        lines[#lines + 1] = { name = L(point[2]), icon = "Interface/Icons/" .. point[1], color = fm.list.GOLD }
        lines[#lines + 1] = { note = L(point[3]) }
        lines[#lines + 1] = { gap = 6 }
    end
    return lines
end

function news.Show()
    Seen()
    fm.book.Open({ tab = "settings", entry = "New in this version" })
end

fm.OnInit(function()
    if fm.newPlayer then Seen() end -- everything is new to them
end)

fm.OnTick(function()
    if fm.db.newsSeen == news.version or InCombatLockdown() or fm.line.IsOut() then return end
    local panel = fm.PanelFrame()
    if panel and panel:IsShown() and not fm.flyout.AnyOpen() and not fm.book.IsShown() then Open(panel) end
end)
