-- Window.lua: what the addon's own windows share. Escape closes them one after the other: the game hides every frame of
-- UISpecialFrames with one press, so a single stand-in is registered there, shown while a window is open. When the game
-- hides it, the topmost window closes, and with the next frame it stands in for the one below. In immersion mode Escape
-- is bound to a button of ours, which asks here first (Zen.lua).
local _, fm = ...

fm.RANK_BOOK, fm.RANK_ASK, fm.RANK_PICK = 1, 2, 3 -- the journal lies lowest, a choice on top

local windows = {} -- { frame, rank, close }
local standIn, closing, syncing

local function Top()
    local top
    for _, w in ipairs(windows) do
        if w.frame:IsShown() and (not top or w.rank > top.rank) then top = w end
    end
    return top
end

local function Sync()
    if closing or not standIn then return end
    syncing = true
    standIn:SetShown(Top() ~= nil)
    syncing = false
end

-- Closes the topmost window; false when none is open.
function fm.CloseTopWindow()
    local top = Top()
    if not top then return false end
    top.close()
    return true
end

-- fm.keepWindows: the game closes all windows for the start of immersion mode, ours stay (Zen.lua)
local function Hidden()
    if syncing then return end
    closing = true
    if not fm.keepWindows then fm.CloseTopWindow() end
    C_Timer.After(0, function() closing = false; Sync() end) -- not in the same press
end

-- `close`: what Escape does, without it the frame is hidden
function fm.AddWindow(frame, rank, close)
    if not standIn then
        standIn = CreateFrame("Frame", "PylosFishingEscape") -- no parent: a hidden interface does not hide it
        standIn:Hide()
        standIn:SetScript("OnHide", Hidden)
        if UISpecialFrames then table.insert(UISpecialFrames, "PylosFishingEscape") end
    end
    windows[#windows + 1] = { frame = frame, rank = rank, close = close or function() frame:Hide() end }
    frame:HookScript("OnShow", Sync)
    frame:HookScript("OnHide", Sync)
    Sync()
end
