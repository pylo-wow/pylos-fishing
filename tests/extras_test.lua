-- Offline check of Extras.lua: the row of icons, a page opens and closes with its icon, only the row with none chosen,
-- modules that are not visible have no icon, nothing changes in a fight, placement below or above the fish window.
local dir = arg[1]
local Frame = dofile(dir .. "/tests/frame_stub.lua")()
local H = dofile(dir .. "/tests/harness.lua")
local fm = H.newFm()
local combat = false
InCombatLockdown = function() return combat end
fm.Root = function() return UIParent end
fm.SkillsBackground = function() end
fm.ShowTip = function() end
fm.HideTooltip = function() end
local folds = {}
fm.FoldCorners = function(_, folding) folds[#folds + 1] = folding end
local panel = Frame("panel"); panel.shown = true
panel.GetScale = function() return 1 end
fm.PanelFrame = function() return panel end
fm.db = {}
local tick
fm.OnTick = function(fn) tick = fn end
assert(loadfile(dir .. "/Extras.lua"))("PylosFishing", fm)
local function eq(a, b, m) assert(a == b, m .. ": got " .. tostring(a) .. ", wanted " .. tostring(b)) end

local aVisible, bVisible, bDot = true, true, false
local drawn = { a = 0, b = 0 }
fm.extras.Add{ key = "a", name = "Page A", icon = "iconA", visible = function() return aVisible end,
    Build = function() end, Draw = function() drawn.a = drawn.a + 1; return 50 end }
fm.extras.Add{ key = "b", name = "Page B", icon = "iconB", visible = function() return bVisible end, attention = function() return bDot end,
    Build = function() end, Draw = function() drawn.b = drawn.b + 1; return 80 end }

local cOn, token = false, nil -- a page that opens by itself, once for each token
fm.extras.Add{ key = "c", name = "Page C", icon = "iconC", visible = function() return cOn end, autoOpen = function() return token end,
    Build = function() end, Draw = function() return 30 end }

local window
local made = CreateFrame
CreateFrame = function(kind, name, ...)
    local f = made(kind, name, ...)
    if name == "PylosFishingExtraWindow" then window = f; f.SetHeight = function(self, h) self.set = h end end
    return f
end

fm.extras.Refresh()
local w = window
assert(w and w.shown, "the window is there with the panel")
eq(w.set, 62, "no page chosen: only the title and the row of icons")
eq(folds[#folds], true, "closed: the corners cut")
eq(drawn.a + drawn.b, 0, "no page drawn")
local buttons = {}
for _, f in ipairs(ALL_FRAMES) do if f.scripts and f.scripts.OnClick and f.scripts.OnEnter then buttons[#buttons + 1] = f end end
eq(#buttons, 3, "one icon per module")
assert(buttons[1].shown and buttons[2].shown, "both icons shown")

buttons[1].scripts.OnClick()
eq(fm.db.extrasPage, "a", "the icon chooses the page")
eq(w.set, 62 + 50, "page A: the row and its height")
eq(folds[#folds], false, "open: the art as it is")
assert(drawn.a > 0 and drawn.b == 0, "only the chosen page is drawn")

buttons[2].scripts.OnClick()
eq(fm.db.extrasPage, "b", "another icon switches")
eq(w.set, 62 + 80, "page B")

buttons[2].scripts.OnClick()
eq(fm.db.extrasPage, nil, "the same icon closes the page")
eq(w.set, 62, "only the row again")

-- a module with nothing to say has no icon and no page
fm.db.extrasPage = "b"; bVisible = false
fm.extras.Refresh()
eq(buttons[2].shown, false, "no icon for a page that is not visible")
eq(w.set, 62, "the chosen page is gone: only the row")
bVisible = true; bDot = true; fm.db.extrasPage = "a"
fm.extras.Refresh()
eq(buttons[2].dot.shown, true, "the dot on an icon whose page is not open")
fm.db.extrasPage = "b"; fm.extras.Refresh()
eq(buttons[2].dot.shown, false, "no dot on the open page")

-- nothing at all to show: no window
aVisible, bVisible = false, false
fm.extras.Refresh(); eq(w.shown, false, "no module: no window")
aVisible, bVisible = true, true

-- fish window hidden: the window follows
panel.shown = false; fm.extras.Refresh(); eq(w.shown, false, "hidden with the fish window")
panel.scripts.OnShow(); -- (panel.shown is still false: the hook just runs Refresh)
panel.shown = true; panel.scripts.OnShow(); eq(w.shown, true, "shown with the fish window, at once")

-- a fight: the choice is kept, nothing moves, then it catches up
fm.db.extrasPage = nil; fm.extras.Refresh()
local before = w.set
combat = true
buttons[1].scripts.OnClick()
eq(fm.db.extrasPage, "a", "the choice is kept in a fight")
eq(w.set, before, "the window does not change in a fight")
combat = false
H.emit(fm, "PLAYER_REGEN_ENABLED")
eq(w.set, 62 + 50, "after the fight the page opens")

-- the page that opens by itself: once for each token, closing it keeps it closed
fm.db.extrasPage = nil; cOn = true; token = nil
fm.extras.Refresh(); eq(fm.db.extrasPage, nil, "no token: closed")
token = "monday"; fm.extras.Refresh(); eq(fm.db.extrasPage, "c", "the token opens it")
eq(w.set, 62 + 30, "and draws it")
buttons[3].scripts.OnClick(); eq(fm.db.extrasPage, nil, "closed by hand")
fm.extras.Refresh(); eq(fm.db.extrasPage, nil, "the same token does not open it again")
token = "tuesday"; fm.extras.Refresh(); eq(fm.db.extrasPage, "c", "a new token does")
cOn = false; fm.db.extrasPage = nil

-- placement
w.GetHeight = function() return 150 end
panel.GetBottom = function() return 600 end
fm.extras.Refresh(); eq(fm.extras.Below(), true, "room under the fish window: below")
panel.GetBottom = function() return 20 end
fm.extras.Refresh(); eq(fm.extras.Below(), false, "no room: above")
panel.GetBottom = function() return 600 end
fm.extras.Refresh(); eq(fm.extras.Below(), true, "room again: below")
print("extras ok")
