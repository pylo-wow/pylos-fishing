local dir = arg[1]
dofile(dir .. "/tests/frame_stub.lua")()

local init, login, modeFns, calls, tips = nil, nil, {}, {}, {}
local shift, hidden = false, 0
local fm = { settings = { Toggle = function() calls[#calls + 1] = "settings" end },
    mode = { Toggle = function() calls[#calls + 1] = "mode" end },
    db = {}, modeOn = false,
    OnInit = function(fn) init = fn end, OnLogin = function(fn) login = fn end,
    WhenMode = function(fn) modeFns[#modeFns + 1] = fn end,
    SwitchWindow = function() calls[#calls + 1] = "panel" end,
    ShowTip = function(owner, anchor, lines) tips[#tips + 1] = { owner = owner, anchor = anchor, lines = lines } end,
    HideTooltip = function() hidden = hidden + 1 end,
    RealSeconds = function(s) return s.real end, Duration = function(sec) return sec .. "s" end,
    Money = function(c) return c .. "c" end, worth = { PerHour = function() return 1200, 600, 900 end },
}
-- frames made by the code: give the button recordable positions, and the minimap a size and a centre
local base, points = CreateFrame, {}
CreateFrame = function(kind, name, ...)
    local f = base(kind, name, ...)
    if name == "PylosFishingMapButton" then
        f.SetPoint = function(_, ...) points[#points + 1] = { ... } end
        f.CreateTexture = function()
            local t = base(); t.SetDesaturated = function(self, v) self.grey = v end; return t
        end
    end
    return f
end
Minimap = base("Frame", "Minimap")
Minimap.GetWidth = function() return 140 end
Minimap.GetCenter = function() return 500, 400 end
Minimap.GetEffectiveScale = function() return 2 end
IsShiftKeyDown = function() return shift end
GetMouseButtonClicked = nil
local cursor = { 1000, 800 }
GetCursorPosition = function() return cursor[1], cursor[2] end
local registered
AddonCompartmentFrame = { RegisterAddon = function(_, info) registered = info end }

assert(loadfile(dir .. "/Locale.lua"))("PylosFishing", fm)
assert(loadfile(dir .. "/MapButton.lua"))("PylosFishing", fm)
local mapButton = fm.mapButton
local function is(a, b, msg) assert(a == b, msg .. " (got " .. tostring(a) .. ", wanted " .. tostring(b) .. ")") end

mapButton.Refresh() -- before login: harmless
for _, fn in ipairs(modeFns) do fn(true) end
is(frame_PylosFishingMapButton, nil, "nothing created before login")

-- login: button, default angle, shown only by the setting, icon colour by mode
fm.db = { minimapButton = true }; login()
local b = frame_PylosFishingMapButton
assert(b, "button created"); is(b.name, "PylosFishingMapButton", "frame name")
local p = points[#points]; is(p[1], "CENTER", "point"); is(p[2], Minimap, "relative to the minimap")
local r, a = 75, math.rad(215)
assert(math.abs(p[4] - r * math.cos(a)) < 1e-9 and math.abs(p[5] - r * math.sin(a)) < 1e-9, "default angle 215 on the edge")
is(b.shown, true, "shown by the setting")
assert(b.icon and b.icon.grey == true, "grey while mode is off")
fm.mode.on = true; for _, fn in ipairs(modeFns) do fn(true) end; is(b.icon.grey, false, "colour while mode is on")
fm.mode.on = false; for _, fn in ipairs(modeFns) do fn(false) end; is(b.icon.grey, true, "grey again")
fm.db.minimapButton = false; mapButton.Refresh(); is(b.shown, false, "hidden by the setting")
fm.db.minimapButton = nil; mapButton.Refresh(); is(b.shown, false, "missing setting: hidden")
fm.db.minimapButton = true; mapButton.Refresh(); is(b.shown, true, "shown again")

-- clicks
local function click(button, withShift) shift = withShift or false; b.scripts.OnClick(b, button) end
click("LeftButton"); click("LeftButton", true); click("MiddleButton"); click("RightButton"); click("RightButton", true); click("Button4")
is(table.concat(calls, ","), "panel,panel,mode,settings,settings", "left, shift-left, middle, right, shift-right")

-- tooltip: no session, then a session without catches, then with catches
b.scripts.OnEnter(b)
local tip = tips[#tips]; is(tip.owner, b, "owner"); is(tip.lines[1], "Pylos Fishing", "title"); is(tip.lines[2][1], "Not fishing", "mode line")
is(#tip.lines, 5, "title, mode, three clicks"); assert(tip.lines[3]:find("Left:"), "left click")
assert(tip.lines[4]:find("Middle:") and tip.lines[5]:find("Right:"), "middle and right click")
fm.session = { catches = 0, real = 100 }; b.scripts.OnEnter(b); is(#tips[#tips].lines, 5, "no catches: no session lines")
fm.session = { catches = 12, real = 3600 }; fm.mode.on = true; b.scripts.OnEnter(b); tip = tips[#tips]
is(tip.lines[2][1], "Fishing keys are active", "mode on"); is(#tip.lines, 9, "session lines added")
is(tip.lines[3], "Session: 3600s", "duration"); is(tip.lines[4], "Catches: 12", "catches"); is(tip.lines[5], "Value: 1200c", "value")
is(tip.lines[6], "Per hour: 600c", "per real hour")
b.scripts.OnLeave(b); assert(hidden >= 1, "tooltip hidden on leave")

-- dragging: the angle follows the cursor, the tooltip stays away meanwhile
local shownBefore = #tips
b.scripts.OnDragStart(b); assert(b.scripts.OnUpdate, "follows the cursor")
b.scripts.OnEnter(b); is(#tips, shownBefore, "no tooltip while dragging")
cursor = { 1000, 1000 + 0 }; b.scripts.OnUpdate(b) -- scale 2: cursor at (500, 500), centre (500, 400): straight up
assert(math.abs(fm.db.mapButtonAngle - 90) < 1e-9, "angle 90, got " .. tostring(fm.db.mapButtonAngle))
p = points[#points]; assert(math.abs(p[4]) < 1e-9 and math.abs(p[5] - 75) < 1e-9, "moved to the top edge")
cursor = { 800, 800 }; b.scripts.OnUpdate(b) -- (400, 400): straight left
assert(math.abs(fm.db.mapButtonAngle - 180) < 1e-9, "angle 180")
cursor = { 1000, 600 }; b.scripts.OnUpdate(b) -- (500, 300): straight down, a negative angle becomes 270
assert(math.abs(fm.db.mapButtonAngle - 270) < 1e-9, "angle 270")
b.scripts.OnDragStop(b); is(b.scripts.OnUpdate, nil, "stops following")
b.scripts.OnEnter(b); is(#tips, shownBefore + 1, "tooltip works again")

-- addon menu entry
assert(registered, "registered"); is(registered.text, "Pylos Fishing", "text"); is(registered.notCheckable, true, "not checkable")
assert(registered.icon:find("Trade_Fishing"), "icon")
calls = {}
registered.func("PylosFishing", { buttonName = "RightButton" }); registered.func("PylosFishing", { buttonName = "LeftButton" })
GetMouseButtonClicked = function() return "RightButton" end; registered.func("PylosFishing", {})
shift = true; GetMouseButtonClicked = function() return "LeftButton" end; registered.func("PylosFishing", { buttonName = "RightButton" })
is(table.concat(calls, ","), "settings,panel,settings,panel", "menu clicks work like the button; the mouse call wins")
local owner = {}; registered.funcOnEnter(owner); is(tips[#tips].owner, owner, "menu tooltip owner"); is(tips[#tips].lines[1], "Pylos Fishing", "same tooltip")
local h = hidden; registered.funcOnLeave(); is(hidden, h + 1, "menu leave hides it")

-- no Minimap, no menu: login is harmless
Minimap, AddonCompartmentFrame, frame_PylosFishingMapButton = nil, nil, nil
fm.mapButton = nil
assert(loadfile(dir .. "/MapButton.lua"))("PylosFishing", fm); login()
is(frame_PylosFishingMapButton, nil, "no minimap: no button"); fm.mapButton.Refresh()

print("mapbutton tests ok")
