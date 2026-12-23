-- What is new, once after an update: a notice (Notice.lua) at the top of the screen, the first time the fish window is open
-- (login says nothing). It waits for the end of a fight, for the line, for an open journal and for the pool question. A
-- click opens the page in the journal; until that or the X it comes again.
-- For a release with something to tell: a new `version` and at most 7 points here, the old German texts out of deDE.lua.
-- A release with fixes only leaves this file alone: nobody sees a notice.
local _, fm = ...
local L, LF = fm.L, fm.LF
local news = {}
fm.news = news

news.version = "1.3.0"
news.points = { -- { icon, title, one sentence }
    { "INV_Misc_Book_09", "A new journal",
        "All in one window: tables that open into pages, a side list, a search and a way back. Settings and help are a tab of it." },
    { "INV_Misc_Map_01", "Maps of all waters",
        "The journal draws the lakes, rivers and coasts of every zone. Each one shows what you caught in it and the pools you know." },
    { "INV_Misc_Spyglass_02", "Hide the game interface while fishing",
        "Choose what goes: action bars, chat, minimap, buffs, names and more. In a fight all of it is back. Settings, Display, Game UI." },
    { "Trade_Fishing", "New zone block",
        "The fish window shows your chance to land a fish here on one bar and says what raises it." },
    { "INV_Misc_Fish_02", "Pools on the minimap",
        "The pools you have fished before are on the minimap too. Their new icon stays clear when it is small." },
    { "INV_Misc_Bell_01", "Your own volumes while fishing",
        "A slider each for master, effects, music, ambience and dialog, with example sounds." },
    { "INV_Misc_Coin_01", "Clearer session figures",
        "Catches per hour, share of misses, value of a catch and the way you covered." },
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
