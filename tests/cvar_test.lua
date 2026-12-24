-- Offline test for the CVar safety net (Tuning.lua): values we set during fishing must not outlive a logout.
-- Usage: luajit tests/cvar_test.lua <addon dir>
local dir = arg[1] or "."
local cvars, combat, timers = {}, false, {}
InCombatLockdown = function() return combat end
C_Timer = { After = function(_, f) timers[#timers + 1] = f end }
local handlers = {}
local ns; ns = {
    GetCVar = function(n) return cvars[n] end,
    SetCVar = function(n, v) cvars[n] = tostring(v) end,
    On = function(ev, fn) handlers[ev] = fn end, OnLogin = function(fn) ns.login = fn end,
    Print = function() end, db = {}, char = {}, mode = {}, OnInit = function() end,
}
assert(loadfile(dir .. "/Tuning.lua"))("PylosFishing", ns)

-- during fishing: SoftTargetInteract 0 -> 3, recorded
cvars.SoftTargetInteract = "3"
ns.char.tuned = { SoftTargetInteract = { before = "0", ours = "3" } }

-- normal logout: restored and remembered
ns.tuning.Restore(true)
assert(cvars.SoftTargetInteract == "0", "restored at logout")
assert(next(ns.char.tuned) == nil and ns.db.tunedAtLogout.SoftTargetInteract.before == "0", "logout restore remembered for the account")

-- the game had already written the old value to its settings file: next login still sees 3 -> put it back
cvars.SoftTargetInteract = "3"
ns.login()
assert(cvars.SoftTargetInteract == "0", "stuck value undone at login")
assert(ns.db.tunedAtLogout == nil, "record used up")

ns.db.tunedAtLogout = nil
-- the value was restored properly (or the user changed it): leave it alone
ns.db.tunedAtLogout = { SoftTargetInteract = { before = "0", ours = "3" } }
cvars.SoftTargetInteract = "1"
ns.login()
assert(cvars.SoftTargetInteract == "1", "other values are not touched")

-- applying: sets and records, a second apply keeps the first old value, restore undoes it
ns.db = { quickLoot = true }
cvars.SoftTargetInteract, cvars.SoftTargetInteractArc, cvars.SoftTargetInteractRange = "0", "1", "10"
cvars.SoftTargetIconGameObject, cvars.SoftTargetIconInteract, cvars.autoLootDefault = "0", "0", "0"
ns.tuning.Apply()
assert(cvars.SoftTargetInteract == "3" and cvars.SoftTargetInteractArc == "2" and cvars.SoftTargetInteractRange == "30")
assert(cvars.autoLootDefault == "1" and ns.char.tuned.SoftTargetInteract.before == "0", "recorded")
cvars.SoftTargetInteract = "2"; ns.tuning.Apply()
assert(ns.char.tuned.SoftTargetInteract.before == "0", "first old value kept")
ns.mode.on = true; ns.tuning.Restore()
assert(cvars.SoftTargetInteract == "0" and cvars.SoftTargetInteractRange == "10" and cvars.autoLootDefault == "0", "restored")

-- no soft targeting of mobs while fishing, restored afterwards
ns.db = { noSoftEnemy = true }
cvars.SoftTargetEnemy, cvars.SoftTargetFriend, cvars.SoftTargetNameplateEnemy = "1", "1", "1"
cvars.SoftTargetIconEnemy, cvars.SoftTargetTooltipEnemy = "1", "1"
ns.tuning.Apply()
assert(cvars.SoftTargetEnemy == "0" and cvars.SoftTargetFriend == "0" and cvars.SoftTargetTooltipEnemy == "0", "soft enemy targeting off")
ns.tuning.Restore()
assert(cvars.SoftTargetEnemy == "1" and cvars.SoftTargetIconEnemy == "1", "soft enemy targeting back")
ns.db = { noSoftEnemy = false }
ns.tuning.Apply(); assert(cvars.SoftTargetEnemy == "1", "option off: untouched")

-- loud splash: music at 30%, ambience muted; music restarts after zero volume
ns.db = { loudSplash = true }
cvars.Sound_MusicVolume, cvars.Sound_AmbienceVolume, cvars.Sound_EnableMusic = "0.5", "0.6", "1"
cvars.Sound_EnableAllSound, cvars.Sound_EnableSFX, cvars.Sound_SFXVolume = "1", "1", "1"
cvars.Sound_EnablePetSounds, cvars.Sound_DialogVolume, cvars.Sound_EnableSoundWhenGameIsInBG = "1", "1", "0"
ns.tuning.Apply()
assert(tonumber(cvars.Sound_MusicVolume) == 0.15 and cvars.Sound_AmbienceVolume == "0" and cvars.Sound_DialogVolume == "0")
ns.tuning.Restore()
assert(tonumber(cvars.Sound_MusicVolume) == 0.5 and cvars.Sound_AmbienceVolume == "0.6", "sound restored")
-- music at 0: started again afterwards by switching it off and on; at a logout or reload no timer comes, so it is left on
do
    local note = { before = "0.5", ours = "0" }
    ns.char.tuned = { Sound_MusicVolume = note }; cvars.Sound_MusicVolume, timers = "0", {}
    ns.tuning.Restore(); assert(tonumber(cvars.Sound_EnableMusic) == 0 and #timers == 1, "off for a moment")
    handlers.PLAYER_LOGOUT(); assert(tonumber(cvars.Sound_EnableMusic) == 1, "a logout in that moment: on"); timers[1]()
    ns.char.tuned = { Sound_MusicVolume = note }; cvars.Sound_MusicVolume, timers = "0", {}
    handlers.PLAYER_LOGOUT(); assert(tonumber(cvars.Sound_EnableMusic) == 1 and tonumber(cvars.Sound_MusicVolume) == 0.5 and #timers == 0, "never off at a logout")
end

-- in combat nothing is touched until it ends
ns.db = {}
cvars.SoftTargetInteract = "0"; ns.tuning.Apply(); combat = true
ns.tuning.Restore(); assert(cvars.SoftTargetInteract == "3" and ns.tuning.waiting, "waits in combat")
combat = false; ns.mode.on = false; handlers.PLAYER_REGEN_ENABLED()
assert(cvars.SoftTargetInteract == "0", "restored after combat")

-- immersion mode: names of other players off, back when it ends; a running fishing mode keeps its own values
ns.char.tuned, ns.mode.on, ns.zenActive, combat = {}, false, false, false
cvars.UnitNameFriendlyPlayerName, cvars.UnitNameEnemyPlayerName, cvars.nameplateShowFriends = "1", "1", "1"
cvars.nameplateShowEnemies, cvars.UnitNameHostleNPC = "1", "1"
cvars.UnitNameFriendlyPetName = "1"
ns.zenActive = true; ns.tuning.HideNames(true)
assert(cvars.UnitNameFriendlyPetName == "0", "pet names off")
assert(cvars.nameplateShowEnemies == "0" and cvars.UnitNameHostleNPC == "0", "enemy nameplates and names off")
assert(cvars.UnitNameFriendlyPlayerName == "0" and cvars.UnitNameEnemyPlayerName == "0" and cvars.nameplateShowFriends == "0", "names off in immersion")
ns.zenActive = false; ns.tuning.HideNames(false)
assert(cvars.UnitNameFriendlyPlayerName == "1" and cvars.UnitNameEnemyPlayerName == "1" and cvars.nameplateShowFriends == "1" and cvars.nameplateShowEnemies == "1", "names back when it ends")
-- fishing mode ends inside immersion mode: restore gives the names back, then they go off again
ns.db = {}
cvars.SoftTargetInteract, cvars.SoftTargetInteractArc, cvars.SoftTargetInteractRange = "0", "1", "10"
cvars.SoftTargetIconGameObject, cvars.SoftTargetIconInteract = "0", "0"
ns.mode.on, ns.zenActive = true, true
ns.tuning.HideNames(true); ns.tuning.Apply()
assert(cvars.SoftTargetInteract == "3" and cvars.UnitNameFriendlyPlayerName == "0")
ns.mode.on = false; ns.tuning.Restore()
assert(cvars.SoftTargetInteract == "0", "fishing values back")
assert(cvars.UnitNameFriendlyPlayerName == "0", "names stay off while immersion runs")
ns.zenActive = false; ns.tuning.HideNames(false)
assert(cvars.UnitNameFriendlyPlayerName == "1", "names back when immersion ends")
-- immersion ends in combat while fishing mode runs: waits, then both come back right
ns.mode.on, ns.zenActive = true, true
ns.tuning.HideNames(true); ns.tuning.Apply()
combat, ns.zenActive = true, false; ns.tuning.HideNames(false)
assert(cvars.UnitNameFriendlyPlayerName == "0" and ns.tuning.waiting, "locked in combat: waits")
combat = false; handlers.PLAYER_REGEN_ENABLED()
assert(cvars.UnitNameFriendlyPlayerName == "1" and cvars.SoftTargetInteract == "3", "after combat: names back, fishing values set again")
-- a setting changed in combat while fishing: nothing is applied twice, the end of the fight does it
ns.char.tuned, ns.mode.on, ns.zenActive, combat = {}, true, false, false
ns.db = { loudSplash = true }
cvars.Sound_MusicVolume, cvars.Sound_EnableAllSound, cvars.Sound_EnableSFX, cvars.Sound_SFXVolume = "1", "1", "1", "1"
ns.tuning.Apply()
assert(tonumber(cvars.Sound_MusicVolume) == 0.3, "music at 30%")
combat = true; ns.tuning.Reapply()
assert(tonumber(cvars.Sound_MusicVolume) == 0.3 and ns.tuning.waiting, "in combat: music untouched, waits")
combat = false; handlers.PLAYER_REGEN_ENABLED()
assert(tonumber(cvars.Sound_MusicVolume) == 0.3, "after combat: 30% of the real volume again")
ns.mode.on = false; ns.tuning.Restore()
assert(tonumber(cvars.Sound_MusicVolume) == 1, "restored to the real volume")
print("cvar tests ok")
