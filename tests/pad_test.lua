local dir = arg[1] or "."
local H = dofile(dir .. "/tests/harness.lua")
dofile(dir .. "/tests/frame_stub.lua")()

local fm = H.newFm()
fm.db = {}
local binds, redraws, cvars = 0, 0, {}
fm.keys = { Bind = function() binds = binds + 1 end, Label = function(c) return "<" .. c .. ">" end }
function fm.Redraw() redraws = redraws + 1 end
function fm.Root() return UIParent end
function fm.GetCVar(name) return cvars[name] end
fm.mode = { on = true }
local bindingAction, mods = "", {}
GetBindingAction = function() if bindingAction == "error" then error("x") end return bindingAction end
IsAltKeyDown = function() return mods.alt end
IsControlKeyDown = function() return mods.ctrl end
IsShiftKeyDown = function() return mods.shift end

loadfile(dir .. "/Gamepad.lua")("PylosFishing", fm)
local pad = fm.pad
local function said(part)
    for _, t in ipairs(fm.texts) do if t:find(part, 1, true) then return true end end
    return false
end

-- Assign
H.combat = true
H.eq(pad.Assign("padCast", "PAD1"), false, "combat")
H.combat = false
H.eq(fm.db.padCast, nil, "nothing set in combat")
H.eq(pad.Assign("nonsense", "PAD1"), false, "unknown slot")
bindingAction = "TARGETSELF"
BINDING_NAME_TARGETSELF = "Target Self"
H.eq(pad.Assign("padCast", "PAD1"), true, "set")
H.eq(binds .. redraws, "11", "bound and redrawn")
H.eq(said("<PAD1>") and said("Target Self") and said("returns afterwards"), true, "action named")
H.eq(pad.Assign("padStop", "PAD1"), false, "taken by another slot")
H.eq(fm.db.padStop, nil, "not set")
bindingAction = "PYLOSFISHING_TOGGLE"
fm.texts = {}
pad.Assign("padStop", "PAD2")
H.eq(said("normally does"), false, "our own action is not mentioned")
bindingAction = "error"
H.eq(pad.Assign("padMount", "PAD4"), true, "GetBindingAction throws")
pad.Clear("padMount")
H.eq(fm.db.padMount, nil, "cleared")

-- Defaults
fm.db = { padWalk = "PAD3" }
binds = 0
pad.Defaults(true)
H.eq(fm.db.padCast .. fm.db.padStop .. fm.db.padMount .. fm.db.padWalk, "PAD1PAD2PAD4PAD3", "wish lists")
H.eq(binds, 1, "one bind when quiet")
fm.db = { padCast = "PAD3" }
pad.Defaults(true)
H.eq(fm.db.padWalk, nil, "wish already used")
H.eq(fm.db.padMount, "PAD4", "mount")
fm.db = {}
fm.texts = {}
pad.Defaults(false)
H.eq(fm.db.padCast .. fm.db.padWalk, "PAD1PAD3", "not quiet goes through Assign")
H.eq(#fm.texts > 0, true, "chat lines")
fm.db = {}
H.combat = true; pad.Defaults(true); H.combat = false
H.eq(fm.db.padCast, nil, "no defaults in combat")


-- Catch
fm.db = {}
local result = "unset"
local function done(c) result = c end
H.combat = true
H.eq(pad.Catch(done), false, "combat")
H.combat = false
local catcher
local function frameOf() return ALL_FRAMES[#ALL_FRAMES] end
H.eq(pad.Catch(done), true, "waiting")
catcher = frameOf()
H.eq(pad.catching and catcher.shown, true, "catching")
cvars.GamePadEmulateShift = "PAD5"
cvars.GamePadEmulateCtrl = "NONE"
catcher.scripts.OnGamePadButtonDown(catcher, "PAD5")
H.eq(pad.catching, true, "emulated modifier skipped")
mods.shift, mods.alt = true, true
catcher.scripts.OnGamePadButtonDown(catcher, "PAD2")
H.eq(result, "ALT-SHIFT-PAD2", "modifiers in order")
H.eq(fm.db.padCast, "ALT-SHIFT-PAD2", "assigned")
H.eq(not pad.catching and not catcher.shown, true, "frame hidden afterwards")
mods = {}

-- refused, Esc, combat, missing button support
fm.db = { padStop = "PAD3" }
pad.Catch(done, "padCast")
catcher.scripts.OnGamePadButtonDown(catcher, "PAD3")
H.eq(result, nil, "refused gives nil")
H.eq(pad.catching, false, "not catching after refusal")
result = "unset"
pad.Catch(done, "padCast")
catcher.scripts.OnKeyDown(catcher, "ESCAPE")
H.eq(result, nil, "Esc gives nil")
result = "unset"
pad.Catch(done, "padCast")
H.emit(fm, "PLAYER_REGEN_DISABLED")
H.eq(result == nil and not pad.catching, true, "combat ends the wait")
catcher.EnableGamePadButton = false
fm.texts = {}
H.eq(pad.Catch(done), false, "no controller buttons")
H.eq(said("/pf pad PAD1"), true, "hint given")
catcher.EnableGamePadButton = nil

-- Active
local devices, active = { 1, 2 }, 1
C_GamePad = { IsEnabled = function() return true end, GetActiveDeviceID = function() return active end,
    GetAllDeviceIDs = function() return devices end }
GamepadMainActionBarFrame = CreateFrame("Frame"); GamepadMainActionBarFrame:Show()
H.eq(pad.Active(), true, "active")
active = 9
H.eq(pad.Active(), false, "device not in the list")
C_GamePad.GetAllDeviceIDs = function() error("x") end
H.eq(pad.Active(), true, "list throws: id is enough")
C_GamePad.GetAllDeviceIDs = nil
active = nil
H.eq(pad.Active(), false, "no id")
active = 1
GamepadMainActionBarFrame:Hide()
cvars.GamePadEnable = "0"
H.eq(pad.Active(), false, "interface hidden and cvar off")
cvars.GamePadEnable = nil
H.eq(pad.Active(), true, "cvar unreadable")
C_GamePad.IsEnabled = function() error("x") end
H.eq(pad.Active(), false, "IsEnabled throws")
C_GamePad.IsEnabled = function() return true end

-- FreeCursor
local freed = 0
CanAutoSetGamePadCursorControl = function() return true end
SetGamePadCursorControl = function() freed = freed + 1 end
pad.FreeCursor()
H.eq(freed, 1, "freed")
LootFrame = CreateFrame("Frame"); LootFrame:Show()
pad.FreeCursor()
H.eq(freed, 1, "loot window open")
LootFrame:Hide()
fm.mode.on = false
pad.FreeCursor()
H.eq(freed, 1, "not in fishing mode")
fm.mode.on = true
CanAutoSetGamePadCursorControl = function() error("x") end
pad.FreeCursor()
CanAutoSetGamePadCursorControl, SetGamePadCursorControl = nil, nil
pad.FreeCursor() -- both missing: nothing happens
CanAutoSetGamePadCursorControl = function() return false end
SetGamePadCursorControl = function() freed = freed + 1 end
pad.FreeCursor()
H.eq(freed, 1, "game says no")
CanAutoSetGamePadCursorControl = function() return true end
H.timers = {}
pad.FreeCursorSoon()
H.advance(0.31); H.eq(freed, 2, "after 0.3 s")
H.advance(1); H.eq(freed, 3, "after 1 s")
H.emit(fm, "LOOT_CLOSED")
H.advance(0.11); H.eq(freed, 4, "after loot closed")

print("pad tests ok")
