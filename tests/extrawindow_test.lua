-- Offline check: ExtraWindow.lua: phases of the Sunday window, the counters, the server seconds, showing and hiding
local dir = arg[1]
local Frame = dofile(dir .. "/tests/frame_stub.lua")()
LIVE_FRAMES = LiveFrames()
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
fm.CloseButton = function(f, click) local b = CreateFrame("Button", nil, f); b:SetScript("OnClick", click); return b end
fm.ApplyWindowStyle = function() end
fm.FoldCorners = function() end; fm.Tooltip = function() return GameTooltip end; fm.HideTooltip = function() end; fm.ItemIcon = function(id) return "icon" .. id end; fm.SkillsBackground = function() end; fm.StretchArt = function() end
local panel = Frame("panel"); panel.shown = true; panel.scale = 0.9
panel.GetScale = function() return 0.9 end
fm.PanelFrame = function() return panel end
fm.db = { extravaganza = {}, extraDone = {} }
assert(loadfile(dir .. "/Extravaganza.lua"))("PylosFishing", fm)
assert(loadfile(dir .. "/Notice.lua"))("PylosFishing", fm)
assert(loadfile(dir .. "/ExtraWindow.lua"))("PylosFishing", fm)
local win, ex = fm.extraWindow, fm.extra
local function eq(a, b, m) assert(a == b, m .. ": got " .. tostring(a) .. ", wanted " .. tostring(b)) end

-- before the start: countdown from the first reading, seconds counted once the minute has changed
local s = win.Status()
eq(s.phase, "before", "before"); eq(s.clock, "1:00:00", "first reading: whole minute")
eq(s.hearth.ok, true, "hearthstone ok")
H.now = H.now + 20; s = win.Status(); eq(s.clock, "1:00:00", "same minute: no edge yet")
cal.minute = 1; H.now = H.now + 40; win.Status(); H.now = H.now + 15
eq(win.Status().clock, "0:58:45", "15 s after the edge: 13:01:15")
bind = "Orgrimmar"; s = win.Status(); assert(not s.hearth.ok and s.hearth.bind == "Orgrimmar", "hearthstone hint")

-- running: time left, counter 0/40 until the win, rare fish of the week
cal.hour, cal.minute = 14, 30; win.Status(); H.now = H.now + 60; win.Status() -- a new edge
s = win.Status(); eq(s.phase, "running", "running"); eq(s.rares[1].reward, 19969, "rare fish carries its reward for the tooltip"); eq(s.clock, "1:29:01", "time left (59 s into the minute)"); eq(s.bar.have, 0, "counter"); eq(s.rares[3].got, false, "no rare")
bags = 12
H.listen(fm, "CATCH", { { id = 19806, qty = 1 }, { id = 19807, qty = 1 } })
s = win.Status(); eq(s.bar.have, 12, "bags counted"); eq(s.rares[3].got, true, "rare marked")
H.emit(fm, "QUEST_TURNED_IN", 8193); bags = 3
s = win.Status(); eq(s.bar.won and s.bar.have, 3, "after the win only the fish in the bags")

-- over (2 hours after the start), other weekday, other zone, window shown only with the fish window
cal.hour, cal.minute = 18, 5; win.Status(); H.now = H.now + 60; win.Status()
s = win.Status(); eq(s.phase, "over", "over"); eq(s.clock, "|cff33ff33Won|r", "the result in the clock's place"); eq(s.bar.text, "1 Tastyfish caught", "what was caught this week")
cal.hour, cal.minute, cal.weekday = 14, 30, 2; eq(win.Status(), nil, "Monday: nothing")
cal.weekday, map = 1, 1; eq(win.Status(), nil, "elsewhere: nothing")
map = 1434
-- what stands on it (when it comes and its height: notice_test.lua)
local function Seen(text) for _, fr in ipairs(ALL_FRAMES) do if fr.text == text then return fr end end end
local function Like(text) for _, fr in ipairs(ALL_FRAMES) do if type(fr.text) == "string" and fr.text:find(text) then return fr end end end
cal.weekday = 1; cal.hour, cal.minute = 14, 30; win.Status(); H.now = H.now + 60
win.Refresh()
assert(Seen("Extravaganza") and Like("^Ends in 1:%d%d:%d%d$") and Seen("Tastyfish 3"), "running: heading and bar text")
cal.hour, cal.minute = 13, 0; win.Status(); H.now = H.now + 60
win.Refresh()
assert(Like("^Starts in %d:%d%d:%d%d$") and Seen("|cffffd100Hearthstone: Orgrimmar. Set it to Booty Bay.|r"), "before: heading and the hearthstone note")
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
s = win.Status(); eq(s.phase, "running", "server clock: running"); eq(s.clock, "1:59:30", "exact to the second")
GetServerTime = function() return sunday + 14 * 3600 + 59 * 60 + 59 end
eq(win.Status().clock, "0:00:01", "one second before 4 pm")
GetServerTime = function() return sunday + 15 * 3600 end
eq(win.Status().phase, "handin", "4 pm server time: hand-in time")
eq(win.Status().bar.text, "Won - " .. bags .. " Tastyfish", "from 4 pm the result is in the bar")
fm.extra.Week(time(), true).won = false
eq(win.Status().bar.text, "No win - " .. bags .. " Tastyfish", "not handed in by 4 pm: no win")
fm.extra.Week(time(), true).won = true
local kept = bags; bags = 0
eq(win.Status().phase, "over", "nothing left to hand in: the over text right away"); bags = kept
GetServerTime = function() return sunday + 15 * 3600 + 30 end
eq(win.Status().clock, "1:59:30", "counts to 6 pm")
GetServerTime = function() return sunday + 17 * 3600 end
eq(win.Status().phase, "over", "6 pm server time: over")
GetServerTime = function() return sunday + 12 * 3600 + 59 * 60 + 30 end
eq(win.Status().clock, "0:00:30", "before: counts to 2 pm")
-- the PC's date is already Monday, the server (UTC-8) still has Sunday evening: the window came for Sunday
fm.db.serverOffset, fm.db.extrasAuto = -8 * 3600, nil
time = function() return sunday + 86400 + 1800 end; GetServerTime = time
win.Refresh(); eq(fm.db.extrasAuto.extravaganza:sub(1, 10), os.date("!%Y-%m-%d", sunday), "the day by the server clock")
print("server clock ok")
