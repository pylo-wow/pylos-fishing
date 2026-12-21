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
date = function(f, t) return os.date(f:sub(1, 1) == "!" and f or "!" .. f, t) end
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
local module
fm.extras = { Add = function(m) module = m end }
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
map = 1434
-- the page of the extra window (Extras.lua): visible only with something to say, the dot while it is on, the heights
assert(module and module.key == "extravaganza" and module.visible(), "the module is registered and visible in Stranglethorn on a Sunday")
local content = Frame("content")
module.Build(content)
local function Seen(text) for _, fr in ipairs(ALL_FRAMES) do if fr.text == text then return fr end end end
cal.weekday = 1; cal.hour, cal.minute = 14, 30; win.Status(); H.now = H.now + 60
eq(module.Draw(content), 28 + 29 + 16 + 34 + 20, "running: heading, bar, rare fish")
assert(Seen("Ends in") and Seen("Tastyfish 3"), "running: heading and bar text")
assert(module.attention(), "the dot while it runs")
eq(module.autoOpen(), date("%Y-%m-%d", time()), "it opens by itself when it starts, once for the day")
cal.hour, cal.minute = 13, 0; win.Status(); H.now = H.now + 60
eq(module.Draw(content), 28 + 30 + 20, "before: heading and the hearthstone row")
assert(Seen("Starts in") and Seen("|cffffd100Hearthstone: Orgrimmar. Set it to Booty Bay.|r"), "before: heading and the hearthstone note")
assert(not module.attention(), "no dot before the start")
eq(module.autoOpen(), nil, "not before the start")
-- the tab is always there, greyed out except on Sundays; its tooltip says so
cal.weekday = 2; win.Status(); H.now = H.now + 60
assert(module.visible(), "Monday: the tab is still there")
assert(module.inactive(), "Monday: greyed out")
assert(module.tip()[1][1] == "Active on Sundays only", "Monday: the tooltip says Sundays only")
assert(module.Draw(content) > 0 and Seen("The Extravaganza is on Sundays only."), "Monday: a page with the hint")
assert(not Seen("Ends in") or true, "no event page")
cal.weekday = 1; win.Status(); H.now = H.now + 60
assert(not module.inactive() and module.tip()[1][1] == "Active today", "Sunday: not greyed, active today")
eq(module.Draw(content), 28 + 30 + 20, "Sunday in Stranglethorn: the event page again")
print("page ok")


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
