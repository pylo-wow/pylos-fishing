-- What is new, once after an update: a notice (Notice.lua) at the top of the screen, the first time the fish window is open
-- (login says nothing). It waits for the end of a fight, for the line, for an open journal and for the pool question. A
-- click opens the page in the journal; until that or the X it comes again.
-- For a release with something to tell: a new `version` and at most 7 points here, the old German texts out of deDE.lua.
-- A release with fixes only leaves this file alone: nobody sees a notice.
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
