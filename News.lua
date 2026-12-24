-- What is new, once after an update: a notice (Notice.lua) at the top of the screen, the first time the fish window is open
-- (login says nothing). It waits for the end of a fight, for the line, for an open journal and for the pool question. A
-- click opens the page in the journal; until that or the X it comes again.
-- For a release with something to tell: a new `version` and at most 7 points here, the old German texts out of deDE.lua.
-- A release with fixes only leaves this file alone: nobody sees a notice.
local _, fm = ...
local L, LF = fm.L, fm.LF
local news = {}
fm.news = news

news.version = "1.4.0"
news.points = { -- { icon, title, one sentence }
    { "INV_Misc_Coin_01", "Pools or open water?",
        "The journal rates both apart in every zone and says from how many pools an hour on they are worth the way." },
    { "INV_Misc_Map_01", "Known places of pools",
        "World map, minimap and journal show where pools can appear, grey until you fish there. The rim shows the trunk they can hold." },
    { "INV_Misc_Fish_02", "New collector cards",
        "Six metals with three stars each, a table for the trophies, and the zones of every fish you still miss." },
    { "INV_Misc_PocketWatch_01", "Sessions in detail",
        "Where you fished, how long at pools and what your containers gave, with a filter over the table." },
    { "INV_Misc_Spyglass_02", "One map for each zone",
        "Choose a fish and its waters and pools stand out. Click a water to see what can be caught in it." },
    { "INV_Misc_Bell_01", "Sounds for good catches",
        "The more a catch is worth against the usual one of the zone, the bigger the sound. Another one says when a meal is finished." },
    { "Trade_Fishing", "A second cast key",
        "Set it in the settings under Keybinds. It does the same as the first." },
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
