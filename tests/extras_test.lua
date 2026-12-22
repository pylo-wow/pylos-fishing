-- Offline check of Extras.lua: the tabs at the fish window, a page opens and closes with its tab, modules that are not
-- visible have no tab, nothing changes in a fight, placement below or above the fish window.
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
fm.ApplyWindowStyle, fm.ApplyPanelStyle = function() end, function() end
fm.StretchArt = function() end
local panel = Frame("panel"); panel.shown = true
panel.GetScale = function() return 1 end
fm.PanelFrame = function() return panel end
fm.db = {}
local tick
fm.OnTick = function(fn) tick = fn end
UIParent.GetWidth, UIParent.GetHeight = function() return 1920 end, function() return 1080 end
UIParent.GetEffectiveScale, panel.GetEffectiveScale = function() return 1 end, function() return 1 end
local left = 800
panel.GetWidth, panel.GetLeft, panel.GetRight = function() return 300 end, function() return left end, function() return left + 300 end
assert(loadfile(dir .. "/Flyout.lua"))("PylosFishing", fm)
assert(loadfile(dir .. "/Extras.lua"))("PylosFishing", fm)
local function eq(a, b, m) assert(a == b, m .. ": got " .. tostring(a) .. ", wanted " .. tostring(b)) end

local aVisible, bVisible, bDot, aIdle = true, true, false, false
local drawn = { a = 0, b = 0 }
fm.extras.Add{ key = "a", name = "Page A", icon = "iconA", visible = function() return aVisible end,
    inactive = function() return aIdle end, tip = function() return { "line one" } end,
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
eq(w.set, 1, "no page chosen: only the tabs")
eq(drawn.a + drawn.b, 0, "no page drawn")
local buttons = {}
for _, f in ipairs(ALL_FRAMES) do if f.scripts.OnClick and f.scripts.OnEnter then buttons[#buttons + 1] = f end end
-- lets the slide run to its end; returns how many frames it took
local function Settle()
    local n = 0
    while w.scripts.OnUpdate do w.scripts.OnUpdate(w, 0.02); n = n + 1; assert(n < 100, "the slide ends") end
    return n
end
eq(#buttons, 3, "one icon per module")
assert(buttons[1].shown and buttons[2].shown, "both icons shown")

-- opening: the page slides out from behind the fish window; the tabs stay where they are
local page
for _, f in ipairs(ALL_FRAMES) do if rawget(f, "title") and rawget(f, "close") then page = f end end
local pageY
page.SetPoint = function(_, _, _, _, _, y) pageY = y end
buttons[1].scripts.OnClick()
eq(fm.db.extrasPage, "a", "the tab chooses the page")
eq(w.set, 94, "gap 12 and page A 82")
assert(drawn.a > 0 and drawn.b == 0, "only the chosen page is drawn")
assert(drawn.a % 2 == 0, "drawn again once the page is placed (its width is known then)")
assert(pageY > 80, "the page is behind the fish window")
local lastY, jump = pageY, 0
for _ = 1, 40 do
    if not w.scripts.OnUpdate then break end
    w.scripts.OnUpdate(w, 0.0167); jump = math.max(jump, math.abs(lastY - pageY)); lastY = pageY
end
eq(w.scripts.OnUpdate, nil, "done in time"); assert(jump < 14, "smooth: at most " .. jump .. " px a frame")
eq(pageY, -fm.flyout.GAP, "as far from the fish window as the journal"); assert(buttons[1].shown and buttons[2].shown, "the tabs stay")

buttons[2].scripts.OnClick()
eq(fm.db.extrasPage, "b", "another tab switches"); eq(w.scripts.OnUpdate, nil, "without a slide")
eq(w.set, 124, "gap and page B 112")

-- closing, turned round half way, closed by the X
buttons[2].scripts.OnClick(); eq(fm.db.extrasPage, nil, "the open tab closes the page")
for _ = 1, 6 do w.scripts.OnUpdate(w, 0.02) end
eq(page.shown, true, "the page is still on its way"); local half = pageY; assert(half > -12, "moving")
buttons[2].scripts.OnClick(); eq(pageY, half, "turned round from where it is"); Settle(); eq(pageY, -12, "open again")
page.close.scripts.OnClick(); eq(fm.db.extrasPage, nil, "the X closes"); Settle()
eq(w.set, 1, "only the tabs again"); eq(page.shown, false, "no page")

-- a fight begins in the middle: at the end at once
buttons[1].scripts.OnClick(); w.scripts.OnUpdate(w, 0.02); H.emit(fm, "PLAYER_REGEN_DISABLED")
eq(pageY, -12, "open at once"); eq(w.scripts.OnUpdate, nil, "nothing moves in the fight")

-- the tabs: small, one above the other at the lower right; from the top down when the window is folded
local at = {}
for i = 1, 2 do buttons[i].SetPoint = function(_, p, _, _, _, y) at[i] = { p, y * 0.75 } end end
local function near(a, b, m) assert(math.abs(a - b) < 0.01, m .. ": " .. a) end
panel.GetHeight = function() return 400 end
fm.db.extrasPage = "b"; fm.extras.Refresh()
eq(at[1][1], "BOTTOMLEFT", "from the lower edge"); near(at[2][2], 10, "the last one lowest"); near(at[1][2], 47.5, "the first above it")
panel.GetHeight = function() return 60 end
fm.extras.Refresh(); eq(at[1][1], "TOPLEFT", "folded: from the upper edge"); near(at[1][2], -10, "first"); near(at[2][2], -47.5, "second")

-- the journal at the right keeps clear of the tabs
assert(fm.extras.room > 0, "room for the tabs")

-- a module with nothing to say has no icon and no page
fm.db.extrasPage = "b"; bVisible = false
fm.extras.Refresh()
Settle(); eq(buttons[2].shown, false, "no icon for a page that is not visible")
eq(w.set, 1, "the chosen page is gone: only the tabs")
-- an inactive page: its icon is greyed out and faint
aIdle = true; fm.extras.Refresh()
eq(buttons[1].Icon.alpha, 0.45, "greyed out: faint")
aIdle = false; fm.extras.Refresh()
assert(buttons[1].Icon.alpha ~= 0.45, "active again")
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
fm.db.extrasPage = nil; fm.extras.Refresh(); Settle()
local before = w.set
combat = true
buttons[1].scripts.OnClick()
eq(fm.db.extrasPage, "a", "the choice is kept in a fight")
eq(w.set, before, "the window does not change in a fight")
combat = false
H.emit(fm, "PLAYER_REGEN_ENABLED")
eq(w.set, 94, "after the fight the page opens"); Settle()

-- the page that opens by itself: once for each token, closing it keeps it closed
fm.db.extrasPage = nil; cOn = true; token = nil
fm.extras.Refresh(); eq(fm.db.extrasPage, nil, "no token: closed")
token = "monday"; fm.extras.Refresh(); eq(fm.db.extrasPage, "c", "the token opens it")
eq(w.set, 74, "gap and page C 62")
buttons[3].scripts.OnClick(); eq(fm.db.extrasPage, nil, "closed by hand")
fm.extras.Refresh(); eq(fm.db.extrasPage, nil, "the same token does not open it again")
token = "tuesday"; fm.extras.Refresh(); eq(fm.db.extrasPage, "c", "a new token does")
cOn = false; fm.db.extrasPage = nil

-- placement of an open page
fm.db.extrasPage = "a"
w.GetHeight = function() return 150 end
panel.GetBottom = function() return 600 end
fm.extras.Refresh(); eq(fm.extras.Below(), true, "room under the fish window: below")
panel.GetBottom = function() return 20 end
fm.extras.Refresh(); eq(fm.extras.Below(), false, "no room: above")
panel.GetBottom = function() return 600 end
fm.extras.Refresh(); eq(fm.extras.Below(), true, "room again: below")
print("extras ok")
