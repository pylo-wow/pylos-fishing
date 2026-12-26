-- What is new, once after an update: comes with the fish window, waits for the end of a fight, the line, the journal and the pool
-- question, and comes again until the page was opened or the X clicked.
-- A release with something to tell: a new `version`, at most 7 points, the old German texts out of deDE.lua. Fixes only: leave it.
local _, fm = ...
local L, LF = fm.L, fm.LF
local news = {}
fm.news = news

news.version = "1.5.0"
news.points = { -- { icon, title, one sentence }
    { "Trade_Fishing", "A new cast window",
        "Arcs around your character: the cast on the left, lure and food on the right. The old look is still there." },
    { "INV_Misc_Gear_01", "Customize it live",
        "Settings, Cast window, Customize: style, size, opacity and the color of every bar, with a preview beside it." },
    { "INV_Misc_Fish_02", "See what got away",
        "A lost fish shows up in the catch display, coins out of a container too. The caught list counts a catch when its icon lands." },
    { "INV_Sword_04", "Your keys in a fight",
        "The cast key does its usual job as soon as a fight begins, and your weapon comes back at once." },
    { "INV_Misc_Map_01", "Clearer maps",
        "Pools fade from the minimap when you are close. The map of a session shows where you were attacked." },
    { "INV_Potion_08", "No sudden swim",
        "30 seconds before water walking ends you get a message and a sound. The cast key no longer drinks the draught." },
    { "INV_Misc_Note_02", "Tidier settings",
        "Sorted by what you see or do, with short names and texts." },
}

local win

local function Seen() fm.db.newsSeen = news.version; if win then win:Hide() end end

function news.Hide() if win then win:Hide() end end -- for now: it comes again

local function Build()
    win = CreateFrame("Button", "PylosFishingNews", fm.Root()) -- stays visible in immersion mode
    win:Hide()
    win:SetFrameStrata("DIALOG")
    win:SetPoint("TOP", 0, -140)
    fm.ApplyWindowStyle(win)
    fm.DressNotice(win, "Interface/Icons/INV_Misc_Book_09", Seen)
    win:SetHeight(win.Write(LF("New in %s", news.version), L("Click to see what has changed.")) + fm.NOTICE_PAD)
    win:SetScript("OnClick", function() news.Show() end)
    fm.FadeTogether(function() return win end)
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
    if panel and panel:IsShown() and not fm.book.IsShown() and not fm.PoolAsking() then
        if not win then Build() end
        win:Show()
    end
end)
