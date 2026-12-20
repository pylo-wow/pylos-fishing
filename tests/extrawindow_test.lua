-- Offline check: ExtraWindow.lua: phases of the Sunday window, the counters, the server seconds, showing and hiding
local dir = arg[1]
local Frame = dofile(dir .. "/tests/frame_stub.lua")()
local H = dofile(dir .. "/tests/harness.lua")
local fm = H.newFm()
local cal = { weekday = 1, hour = 13, minute = 0 }
C_DateAndTime = { GetCurrentCalendarTime = function() return cal end }
local bind, map, bags = "Booty Bay", 1434, 0
GetBindLocation = function() return bind end
time = function() return 1797771550 end
date = function(f, t) return os.date("!" .. f, t) end
fm.Whereabouts = function() return map end
fm.ItemCount = function() return bags end
fm.ItemName = function(id) return "item" .. id end
fm.Root = function() return UIParent end
fm.ApplyWindowStyle = function() end
fm.FoldCorners = function() end; fm.Tooltip = function() return GameTooltip end; fm.HideTooltip = function() end; fm.ItemIcon = function(id) return "icon" .. id end; fm.SkillsBackground = function() end; fm.StretchArt = function() end
local panel = Frame("panel"); panel.shown = true; panel.scale = 0.9
panel.GetScale = function() return 0.9 end
fm.PanelFrame = function() return panel end
fm.db = { extravaganza = {}, extraDone = {} }
assert(loadfile(dir .. "/Extravaganza.lua"))("PylosFishing", fm)
assert(loadfile(dir .. "/ExtraWindow.lua"))("PylosFishing", fm)
local win, ex = fm.extraWindow, fm.extra
local function eq(a, b, m) assert(a == b, m .. ": got " .. tostring(a) .. ", wanted " .. tostring(b)) end

-- before the start: countdown from the first reading, seconds counted once the minute has changed
local s = win.Status()
eq(s.phase, "before", "before"); eq(s.lines[1], "Starts in 1:00:00", "first reading: whole minute")
eq(s.lines[2], "|cff33ff33Hearthstone is set to Booty Bay|r", "hearthstone ok")
H.now = H.now + 20; s = win.Status(); eq(s.lines[1], "Starts in 1:00:00", "same minute: no edge yet")
cal.minute = 1; H.now = H.now + 40; win.Status(); H.now = H.now + 15
eq(win.Status().lines[1], "Starts in 0:58:45", "15 s after the edge: 13:01:15")
bind = "Orgrimmar"; assert(win.Status().lines[2]:find("Hearthstone: Orgrimmar. Set it to Booty Bay"), "hearthstone hint")

-- running: time left, counter 0/40 until the win, rare fish of the week
cal.hour, cal.minute = 14, 30; win.Status(); H.now = H.now + 60; win.Status() -- a new edge
s = win.Status(); eq(s.phase, "running", "running"); eq(s.rares[1].reward, 19969, "rare fish carries its reward for the tooltip"); eq(s.lines[1], "Ends in 1:29:01", "time left (59 s into the minute)"); eq(s.lines[2], "Tastyfish: 0/40", "counter"); eq(s.lines[3], "Rare this week: none yet", "no rare")
bags = 12
H.listen(fm, "CATCH", { { id = 19806, qty = 1 }, { id = 19807, qty = 1 } })
s = win.Status(); eq(s.lines[2], "Tastyfish: 12/40", "bags counted"); eq(s.lines[3], "Rare this week: item19806", "rare named")
H.emit(fm, "QUEST_TURNED_IN", 8193); bags = 3
s = win.Status(); eq(s.lines[2], "Tastyfish: 3", "after the win only the fish in the bags")

-- over (2 hours after the start), other weekday, other zone, window shown only with the fish window
cal.hour, cal.minute = 18, 5; win.Status(); H.now = H.now + 60; win.Status()
s = win.Status(); eq(s.phase, "over", "over"); eq(s.clock, "|cff33ff33Won|r", "the result in the clock's place"); eq(s.bar.text, "1 Tastyfish caught", "what was caught this week")
cal.hour, cal.minute, cal.weekday = 14, 30, 2; eq(win.Status(), nil, "Monday: nothing")
cal.weekday, map = 1, 1; eq(win.Status(), nil, "elsewhere: nothing")
map = 1434; win.Refresh()
local shown
for _, f in ipairs(ALL_FRAMES) do if f.name == "PylosFishingExtraWindow" then shown = f end end
assert(shown and shown.shown, "window shown under the fish window")
local function Seen(text) for _, fr in ipairs(ALL_FRAMES) do if fr.text == text then return fr end end end
assert(Seen("Tastyfish 3") and Seen("Ends in"), "running: bar text and heading")
cal.weekday = 1; cal.hour, cal.minute = 13, 0; win.Status(); H.now = H.now + 60; win.Refresh()
assert(Seen("Starts in") and Seen("|cffffd100Hearthstone: Orgrimmar. Set it to Booty Bay.|r"), "before: heading and the hearthstone note")
panel.shown = false; win.Refresh(); eq(shown.shown, false, "hidden with the fish window")
-- follows the fish window at once: its show and hide scripts, no wait for the next tick
panel.shown = true; panel.scripts.OnShow(); eq(shown.shown, true, "shown with the fish window")
panel.shown = false; panel.scripts.OnHide(); eq(shown.shown, false, "hidden at once")
print("extrawindow ok")

-- placement: below the fish window when there is room, else above it
panel.shown = true
frame_PylosFishingExtraWindow.GetHeight = function() return 150 end
panel.GetBottom = function() return 600 end
win.Refresh(); eq(win.Below(), true, "room under the panel: below")
panel.GetBottom = function() return 20 end
win.Refresh(); eq(win.Below(), false, "no room: above")
panel.GetBottom = function() return 600 end
win.Refresh(); eq(win.Below(), true, "room again: below")
print("placement ok")

-- folded: only the label row and the clock, the bar and the rare fish hidden; the next click opens it again
local box = frame_PylosFishingExtraWindow
box.SetHeight = function(self, h) self.set = h end
cal.weekday, cal.hour, cal.minute = 1, 14, 30; win.Status(); H.now = H.now + 60
win.Refresh(); assert(box.set > 62, "open: the full height")
local open = 0
for _, fr in ipairs(ALL_FRAMES) do if fr.Fill and fr.shown then open = open + 1 end end
assert(open > 0, "the check sees the bar while open")
win.FoldButton().scripts.OnClick()
eq(fm.db.extraFolded, true, "folded"); eq(box.set, 62, "folded height")
local bars = 0
for _, fr in ipairs(ALL_FRAMES) do if fr.Fill and fr.shown then bars = bars + 1 end end
assert(bars < open, "folded: fewer parts shown (the bar and the rare fish are hidden)")
win.FoldButton().scripts.OnClick()
eq(fm.db.extraFolded, false, "unfolded"); assert(box.set > 62, "full height again")
print("fold ok")

-- the option: off, the window has nothing to say
fm.db.extraWindow = false
eq(win.Status(), nil, "option off: no window")
fm.db.extraWindow = nil
assert(win.Status(), "option back (a missing value counts as on)")

-- with the server clock and its offset: exact seconds, no minute edge needed
cal.weekday = 3; cal.hour = 0 -- the calendar is not used any more
fm.db.serverOffset = 3600
local sunday = math.floor(1797771550 / 86400) * 86400 -- 00:00 UTC of that Sunday
GetServerTime = function() return sunday + 13 * 3600 + 30 end -- 14:00:30 server time
s = win.Status(); eq(s.phase, "running", "server clock: running"); eq(s.lines[1], "Ends in 1:59:30", "exact to the second")
GetServerTime = function() return sunday + 14 * 3600 + 59 * 60 + 59 end
eq(win.Status().lines[1], "Ends in 0:00:01", "one second before 4 pm")
GetServerTime = function() return sunday + 15 * 3600 end
eq(win.Status().phase, "handin", "4 pm server time: hand-in time")
eq(win.Status().bar.text, "Won - " .. bags .. " Tastyfish", "from 4 pm the result is in the bar")
fm.extra.Week(time(), true).won = false
eq(win.Status().bar.text, "No win - " .. bags .. " Tastyfish", "not handed in by 4 pm: no win")
fm.extra.Week(time(), true).won = true
local kept = bags; bags = 0
eq(win.Status().phase, "over", "nothing left to hand in: the over text right away"); bags = kept
GetServerTime = function() return sunday + 15 * 3600 + 30 end
eq(win.Status().lines[1], "Hand in within 1:59:30", "counts to 6 pm")
GetServerTime = function() return sunday + 17 * 3600 end
eq(win.Status().phase, "over", "6 pm server time: over")
GetServerTime = function() return sunday + 12 * 3600 + 59 * 60 + 30 end
eq(win.Status().lines[1], "Starts in 0:00:30", "before: counts to 2 pm")
print("server clock ok")
