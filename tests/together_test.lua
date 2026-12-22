-- Offline check: one whole cast through Tuning, Steps, Keys, Mode and Line together, with the real calls between them.
local dir = arg[1]
dofile(dir .. "/tests/frame_stub.lua")()
local H = dofile(dir .. "/tests/harness.lua")
local fm = H.newFm()
local binds, channel, guid, held, session = {}, nil, nil, true, {}
ClearOverrideBindings = function() binds = {} end
SetOverrideBindingClick = function(_, _, key, button) binds[key] = button end
SetOverrideBinding = function(_, _, key, action) binds[key] = action end
BINDING_NAME_INTERACTTARGET = "Interact"
UnitChannelInfo = function()
    if channel then return "Fishing", nil, nil, channel * 1000, (channel + 30) * 1000, nil, nil, 1 end
end
UnitExists = function() return false end
UnitGUID = function() return guid end
UnitName = function() return "Bobber" end
local cvars = { SoftTargetInteract = "0" }
fm.GetCVar = function(n) return cvars[n] end
fm.SetCVar = function(n, v) cvars[n] = tostring(v) end
fm.db = { castKey = "F", keyReels = true, keyPrepares = true, equipMode = true, autoSupplies = false,
    biteTimes = { 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15 } }
fm.data = { FISHING_SPELLS = { [1] = true }, LURE_SPELLS = {}, BOBBER_ENTRY = "35591" }
fm.char.usualGear = {}
fm.rod = { Held = function() return held end, Favourite = function() return nil, {} end, Offer = function() end, WearGear = function() end,
    Stop = function() end, SwapBack = function() held = false end }
fm.supply = { WaterWalk = function() end }
for _, name in ipairs({ "ExpireSession", "NewSession", "StartReal", "StopClock", "StopReal", "ModeChanged",
    "LootWindowKind", "CastContext" }) do fm[name] = function() end end
fm.boxes = { Next = function() end }
fm.tally = {}
fm.pad = {}
fm.pad.Active = function() return false end
fm.tally.IsFishingLoot = function() return true end
fm.RunningSession = function() return session end
fm.tally.Zone = function() return {} end
fm.skillName = "Fishing"
for _, name in ipairs({ "Tuning", "Steps", "Keys", "Mode", "Line" }) do
    assert(loadfile(dir .. "/" .. name .. ".lua"))("PylosFishing", fm)
end
H.runAll(fm.inits); H.runAll(fm.logins)
H.eq(#fm.db.biteTimes, 11, "bite times of the older version taken over")

fm.mode.Toggle()
H.eq(cvars.SoftTargetInteract, "3", "setting changed"); H.eq(binds.F, "PylosFishingKey", "the key casts")

local function cast()
    channel = H.now; guid = nil
    H.emit(fm, "UNIT_SPELLCAST_CHANNEL_START", "player")
end
local function reelIn() channel = nil; H.emit(fm, "UNIT_SPELLCAST_CHANNEL_STOP", "player") end

cast(); H.eq(binds.F, "PylosFishingIdle", "locked right after the cast")
guid = "GameObject-0-1-2-3-35591-00AB"
H.advance(1); H.emit(fm, "PLAYER_SOFT_INTERACT_CHANGED")
H.eq(fm.line.bobber, "reached", "bobber found"); H.eq(binds.F, "PylosFishingKey", "before the first bite: cast anew")
H.advance(3.1); H.eq(binds.F, "INTERACTTARGET", "bites can come from 4 s on: reel in")
reelIn(); H.eq(binds.F, "PylosFishingKey", "line in: the key casts at once")
H.emit(fm, "LOOT_OPENED")
local count, last = H.fired(fm, "CAST_RESULT")
H.eq(count, 1, "one result"); H.eq(last[1], "catch", "caught"); H.eq(#fm.db.biteTimes, 12, "bite time noted")
H.advance(2); H.eq(session.missed, nil, "a catch is no miss")

cast(); H.advance(5); reelIn(); H.advance(2)
H.eq(session.missed, nil, "cut off: no miss"); H.eq(select(2, H.fired(fm, "CAST_RESULT"))[1], "cut", "cut off")
cast(); H.advance(30); reelIn(); H.advance(2)
H.eq(session.missed, 1, "no loot: missed"); H.eq(select(2, H.fired(fm, "CAST_RESULT"))[1], "missed", "result")

fm.mode.Toggle()
H.eq(cvars.SoftTargetInteract, "0", "setting back"); H.eq(next(binds), nil, "keys free"); H.eq(held, false, "weapon back")

-- a pole goes on: the off hand empties first, then the main hand changes
H.advance(1)
H.emit(fm, "PLAYER_EQUIPMENT_CHANGED", 16); held = true
H.emit(fm, "PLAYER_EQUIPMENT_CHANGED", 17); H.emit(fm, "PLAYER_EQUIPMENT_CHANGED", 16)
H.eq(fm.mode.on, true, "putting the pole on starts the mode")
print("together tests ok")
