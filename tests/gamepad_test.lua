-- Offline check: Gamepad.lua slot assignment, default layout and controller detection.
local repo = arg and arg[1] or "."
local msgs = {}
dofile(repo .. "/tests/frame_stub.lua")()
local handlers = {}
local ns = {
    keys = { Bind = function() end, Label = function(k) return k end }, mode = {}, GetCVar = function(n) return GetCVar and GetCVar(n) end, IsHidden = function() return false end,
    Root = function() return {} end, db = {}, Print = function(t) msgs[#msgs + 1] = t end, On = function(e, f) handlers[e] = f end,
    OnLogin = function() end }
InCombatLockdown = function() return false end
GetBindingAction = function() return "" end
assert(loadfile(repo .. "/Locale.lua"))("PylosFishing", ns)
assert(loadfile(repo .. "/Gamepad.lua"))("PylosFishing", ns)

assert(ns.pad.Assign("padCast", "PAD1") and ns.db.padCast == "PAD1")
assert(not ns.pad.Assign("padStop", "PAD1"), "same button twice refused")
assert(not ns.pad.Assign("bogus", "PAD5"), "unknown slot refused")
ns.pad.Clear("padCast"); assert(ns.db.padCast == nil)

ns.db = {}; ns.pad.Defaults(); assert(ns.db.padCast == "PAD1" and ns.db.padStop == "PAD2" and ns.db.padMount == "PAD4" and ns.db.padWalk == "PAD3", "A fishes, B leaves, Y mounts, X draught")
ns.db = { padStop = "PAD1" }; ns.pad.Defaults(); assert(ns.db.padCast == "PAD3" and ns.db.padMount == "PAD4" and ns.db.padWalk == nil, "steps aside for the exit button; X is taken, no draught button")
assert(not ns.pad.Assign("padWalk", "PAD4"), "a button of another slot is refused")
GetBindingAction = function() return "JUMP" end; BINDING_NAME_JUMP = "Jump"
msgs = {}; ns.pad.Assign("padCast", "PAD7")
assert(msgs[2] and msgs[2]:find("Jump"), "tells which action it replaces")

assert(ns.pad.Active() == false, "no C_GamePad: inactive")
local devices = { 4 }
C_GamePad = { IsEnabled = function() return true end, GetActiveDeviceID = function() return 4 end,
    GetAllDeviceIDs = function() return devices end }
GetCVar = function() return "1" end
assert(ns.pad.Active() == true, "device connected")
devices = {}; assert(ns.pad.Active() == false, "no real device")
devices = { 4 }; GetCVar = function() return "0" end
assert(ns.pad.Active() == false, "GamePadEnable off")
GamepadReticle = { IsShown = function() return true end, }
assert(ns.pad.Active() == true, "controller interface visible")
-- the controller cursor is given back while fishing, unless a needed window is open
local control, canAuto = true, true
CanAutoSetGamePadCursorControl = function() return canAuto end
SetGamePadCursorControl = function(on) control = on end
ns.mode.on, ns.pad.Active = true, function() return true end
ns.pad.FreeCursor(); assert(control == false, "cursor released")
control = true; LootFrame = { IsShown = function() return true end }
ns.pad.FreeCursor(); assert(control == true, "loot window open: cursor stays")
LootFrame = nil; ns.mode.on = false
ns.pad.FreeCursor(); assert(control == true, "mode off: untouched")
ns.mode.on = true; canAuto = false
ns.pad.FreeCursor(); assert(control == true, "the game says no: untouched")
-- combat starts while the capture waits: the settings button must hear about it (else it stays on "Press a key...")
IsAltKeyDown, IsControlKeyDown, IsShiftKeyDown = function() return false end, function() return false end, function() return false end
local answered = "no"
assert(ns.pad.Catch(function(combo) answered = combo or "cancelled" end, "padCast"), "capture started")
assert(ns.pad.catching, "waiting for a button")
handlers.PLAYER_REGEN_DISABLED()
assert(not ns.pad.catching and answered == "cancelled", "combat ends the capture and answers the caller")
print("gamepad tests ok")
