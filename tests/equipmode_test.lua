-- Offline check of the equipMode option (Mode.lua): pole equipped -> fishing mode on.
-- Run: luajit.exe tests/equipmode_test.lua .
local BS = string.char(92)
local dir = (arg[1] or "."):gsub(BS, "/"):gsub("/$", "")

local combat, pole, events = false, false, {}
InCombatLockdown = function() return combat end
UnitIsDeadOrGhost = function() return false end
C_Timer = { After = function(_, f) f() end }
local started = 0
local ns; ns = { MAIN_HAND = 16, OFF_HAND = 17, IsHidden = function() end,
    ready = true, line = {},
    keys = { Refresh = function() end },
    rod = { Held = function() return pole end, CountBonus = function() end, Stop = function() end, WearGear = function() end },
    On = function(ev, fn) events[ev] = fn end,
    OnLogin = function(fn) ns.loginFn = fn end,
}
local db = { equipMode = true }

GetTime = function() return 0 end
ns.db = db
ns.char = { usualGear = {} }
ns.OnLogin = function(fn) ns.loginFn = fn end
ns.line.IsOut = function() return false end
ns.ItemName = function() return nil end
assert(loadfile(dir .. "/Mode.lua"))("PylosFishing", ns)

ns.mode.Set = function(on) if on == ns.mode.on then return end ns.mode.on = on; started = started + 1 end -- the real one needs the whole addon
local function EquipModeStart() events.PLAYER_REGEN_ENABLED() end
ns.loginFn()

local function equip(slot, has) pole = has; events.PLAYER_EQUIPMENT_CHANGED(slot) end
local function reset() ns.mode.on, started, pole, combat = false, 0, false, false; equip(16, false) end

-- pole equipped -> mode on
reset(); equip(16, true)
assert(ns.mode.on and started == 1, "pole equipped starts the mode")

-- other slot ignored
reset(); equip(5, true)
assert(not ns.mode.on, "other slot does nothing")

-- option off
reset(); db.equipMode = false; equip(16, true); db.equipMode = true
assert(not ns.mode.on, "option off does nothing")

-- pole to pole does not retrigger after the player stopped the mode
reset(); equip(16, true); ns.mode.on = false; equip(16, true)
assert(not ns.mode.on, "pole to pole does not retrigger")

-- combat swap: mode stays on, pole comes back after combat, no second start
reset(); equip(16, true)
combat = true; equip(16, false) -- fightSwap puts the weapon in
combat = false; equip(16, true) -- pole back after combat
assert(ns.mode.on and started == 1, "combat swap returns without a second start: " .. started)

-- pole equipped in combat: waits for the end of combat
reset(); combat = true; equip(16, true)
assert(not ns.mode.on, "no start in combat")
combat = false; EquipModeStart()
assert(ns.mode.on, "start after combat")

-- before login finished the event is ignored
reset(); ns.ready = false; equip(16, true); ns.ready = true
assert(not ns.mode.on, "ignored before ready")

-- after a reload the mode comes back, not after a fresh login, not with the option off
local function world(isReload) events.PLAYER_ENTERING_WORLD(not isReload, isReload) end
reset(); ns.char.fishing = true
world(false); assert(not ns.mode.on, "fresh login: stays off")
world(true); assert(not ns.mode.on, "logged out while fishing: a reload in town later does not start it")
reset(); ns.char.fishing = true
world(true); assert(ns.mode.on, "reload: on again")
-- a reload in combat: on again after the fight
reset(); ns.char.fishing = true; combat = true
world(true); assert(not ns.mode.on, "reload in combat: not yet")
combat = false; EquipModeStart(); assert(ns.mode.on, "reload in combat: on after the fight")
reset(); ns.char.fishing = false; world(true); assert(not ns.mode.on, "was off before")

print("equipmode tests ok")
