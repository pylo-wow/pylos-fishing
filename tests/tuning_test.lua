local dir = arg[0]:gsub("[^/\\]*$", "")
local H = dofile(dir .. "harness.lua")
local eq = H.eq

local fm = H.newFm()
local cv, refused, writes = {}, {}, {}
function fm.GetCVar(name) return cv[name] end
function fm.SetCVar(name, value)
    writes[#writes + 1] = name .. "=" .. tostring(value)
    if not refused[name] then cv[name] = tostring(value) end
end
fm.mode = { on = false }
assert(loadfile(arg[1] .. "/Tuning.lua"))("PylosFishing", fm)
local tuning = fm.tuning
eq(tuning.waiting, false, "waiting starts false")

local function reset()
    for k in pairs(cv) do cv[k] = nil end
    for k in pairs(refused) do refused[k] = nil end
    for i = #writes, 1, -1 do writes[i] = nil end
    fm.char.tuned = {}
    fm.db = {}
end
local function note(name) return fm.char.tuned[name] end

-- ---- the cooldown manager is switched off by its option only, and comes back
reset()
cv.cooldownViewerEnabled = "1"
fm.db = {}; tuning.Apply()
eq(cv.cooldownViewerEnabled, "1", "cooldown manager stays without the option")
fm.db = { hideCooldowns = true }; tuning.Apply()
eq(cv.cooldownViewerEnabled, "0", "cooldown manager off")
tuning.Restore()
eq(cv.cooldownViewerEnabled, "1", "cooldown manager back")
reset()
fm.db = { hideCooldowns = true }; tuning.Apply()
eq(cv.cooldownViewerEnabled, nil, "a game without the setting is left alone")

-- ---- Apply: options, notes, thresholds
reset()
fm.db = { rightClickCast = true, loudSplash = true, quickLoot = true }
cv.autoInteract = "1"
cv.Sound_EnableAllSound, cv.Sound_EnableSFX, cv.Sound_SFXVolume = "0", "1", "0.5"
cv.Sound_MusicVolume, cv.Sound_AmbienceVolume, cv.Sound_EnablePetSounds = "0.50", "0.4", "1"
cv.Sound_DialogVolume, cv.Sound_EnableSoundWhenGameIsInBG = "1", "0"
cv.SoftTargetInteract, cv.SoftTargetInteractArc, cv.SoftTargetInteractRange = "0", "1", "50"
cv.SoftTargetIconGameObject, cv.SoftTargetIconInteract = "0", "" -- "" = unknown, untouched
cv.SoftTargetEnemy, cv.SoftTargetFriend, cv.SoftTargetNameplateEnemy = "1", "1", "1"
cv.SoftTargetIconEnemy, cv.SoftTargetTooltipEnemy = "1", nil
cv.autoLootDefault, cv.maxFPSBk = "0", "30"
tuning.Apply()
eq(cv.autoInteract, "0", "click-to-move off")
eq(#fm.texts, 1, "click-to-move told once")
eq(note("autoInteract").before, "1", "before noted")
eq(note("autoInteract").ours, "0", "ours noted")
eq(cv.Sound_EnableAllSound, "1", "all sound on")
eq(note("Sound_EnableSFX"), nil, "already right is not noted")
eq(cv.Sound_SFXVolume, "1", "sfx volume raised to 1")
eq(cv.Sound_MusicVolume, "0.15", "music to 30 percent, two decimals")
eq(cv.Sound_AmbienceVolume, "0", "ambience off")
eq(cv.Sound_EnablePetSounds, "0", "pet sounds off")
eq(cv.Sound_DialogVolume, "0", "dialog off")
eq(cv.Sound_EnableSoundWhenGameIsInBG, "1", "sound in background on")
eq(cv.SoftTargetInteract, "3", "soft interact 3")
eq(cv.SoftTargetInteractArc, "2", "arc raised to 2")
eq(cv.SoftTargetInteractRange, "50", "range above 30 is left alone")
eq(note("SoftTargetInteractRange"), nil, "range not noted")
eq(cv.SoftTargetIconGameObject, "1", "game object icon")
eq(cv.SoftTargetIconInteract, "", "unknown setting untouched")
eq(cv.SoftTargetEnemy .. cv.SoftTargetFriend .. cv.SoftTargetNameplateEnemy .. cv.SoftTargetIconEnemy, "0000",
    "noSoftEnemy is on when nil")
eq(cv.SoftTargetTooltipEnemy, nil, "nil setting untouched")
eq(cv.autoLootDefault, "1", "auto loot")
eq(cv.maxFPSBk, "60", "background frame rate raised to 60")
eq(note("maxFPSBk").before, "30", "fps before")

-- a second change keeps the first before; same value as numbers is not a change
cv.Sound_SFXVolume = "0.2"
tuning.Apply()
eq(note("Sound_SFXVolume").before, "0.5", "second change keeps the first before")
cv.SoftTargetInteract = "3.00"
local n = #writes
tuning.Apply()
for i = n + 1, #writes do assert(not writes[i]:find("SoftTargetInteract=", 1, true), "3.00 equals 3") end
eq(#fm.texts, 1, "still told once")

-- options off, refused, thresholds of the frame rate
reset()
fm.db = { noSoftEnemy = false }
cv.SoftTargetEnemy, cv.SoftTargetInteract, cv.Sound_EnableAllSound, cv.autoInteract = "1", "3", "0", "1"
cv.maxFPSBk = "59"
tuning.Apply()
eq(cv.SoftTargetEnemy, "1", "noSoftEnemy false")
eq(cv.Sound_EnableAllSound, "0", "loudSplash off")
eq(cv.autoInteract, "1", "rightClickCast off")
eq(cv.maxFPSBk, "60", "59 raised")
tuning.Restore(); cv.maxFPSBk = "60"; writes = {}
tuning.Apply()
eq(#writes, 0, "60 stays")
reset(); cv.maxFPSBk = "0"; tuning.Apply(); eq(cv.maxFPSBk, "0", "0 = no limit stays")
reset(); cv.maxFPSBk, cv.useMaxFPSBk = "20", "0"; tuning.Apply(); eq(cv.maxFPSBk, "20", "switch off: untouched")
reset(); cv.maxFPSBk, cv.useMaxFPSBk = "20", "1"; tuning.Apply(); eq(cv.maxFPSBk, "60", "switch on: raised")
reset(); cv.maxFPSBk = "20"; refused.maxFPSBk = true; tuning.Apply()
eq(note("maxFPSBk"), nil, "refused change is not noted")
reset(); fm.db = { loudSplash = true }; cv.Sound_MusicVolume = "0.01"; tuning.Apply()
eq(cv.Sound_MusicVolume, "0", "tiny music volume goes to 0")

-- ---- the volume sliders
reset()
cv.Sound_MasterVolume, cv.Sound_SFXVolume, cv.Sound_MusicVolume, cv.Sound_EnableMusic = "0.4", "0.5", "0.5", "0"
cv.Sound_AmbienceVolume, cv.Sound_EnableAmbience, cv.Sound_DialogVolume = "1", "1", "1"
fm.db = { loudSplash = true }; fm.mode.on = true
tuning.Apply()
eq(cv.Sound_MasterVolume, "0.4", "master: the player's own until it is moved")
eq(tuning.Volume("volumeMaster"), 40, "and the slider shows it")
eq(tuning.Volume("volumeMusic"), 0, "music switched off in the game: 0"); eq(cv.Sound_EnableMusic, "0", "and it stays off")
fm.db.volumeMaster, fm.db.volumeMusic, fm.db.volumeAmbience = 70, 40, 25
eq(tuning.Volumes(), true, "the music can be heard again")
eq(cv.Sound_MasterVolume .. cv.Sound_MusicVolume .. cv.Sound_AmbienceVolume, "0.70.40.25", "moved: at once")
eq(cv.Sound_EnableMusic, "1", "a volume the player picked switches the music on")
fm.db.volumeMusic = 0; tuning.Volumes(); eq(cv.Sound_EnableMusic, "0", "at 0 as before")
fm.db.volumeMusic, fm.db.volumeMaster = 40, nil; tuning.Volumes()
eq(cv.Sound_MasterVolume, "0.4", "back to the standard: the player's own")
fm.mode.on = false; tuning.Restore()
eq(cv.Sound_MasterVolume .. cv.Sound_SFXVolume .. cv.Sound_MusicVolume .. cv.Sound_AmbienceVolume .. cv.Sound_EnableMusic, "0.40.50.510", "everything back")
-- the examples: the volumes only while they play, also with the option off
fm.db = { volumeSFX = 80 }
eq(tuning.Volumes(), false, "not fishing: nothing changes"); eq(cv.Sound_SFXVolume, "0.5", "nothing")
tuning.Preview(true); eq(cv.Sound_SFXVolume, "0.8", "examples: the volume of fishing mode")
tuning.Preview(false); eq(cv.Sound_SFXVolume, "0.5", "examples over: back")
-- moved up from 0 step by step: the short off and on of the game's music is not taken for the player's choice
cv.Sound_EnableMusic = "1"; fm.db = { loudSplash = true, volumeMusic = 0 }; fm.mode.on = true; tuning.Apply()
fm.db.volumeMusic = 1; tuning.Volumes(); eq(cv.Sound_EnableMusic, "0", "off for a moment")
fm.db.volumeMusic = 2; tuning.Volumes(); eq(note("Sound_EnableMusic"), nil, "not noted")
H.advance(1); fm.mode.on = false; tuning.Restore(); H.advance(1)
eq(cv.Sound_EnableMusic, "1", "the player's music is still on")

-- ---- Restore
reset()
fm.db = { loudSplash = true }
cv.Sound_SFXVolume, cv.SoftTargetInteract, cv.SoftTargetInteractArc = "0.5", "0", "1"
cv.Sound_MusicVolume = "0.40"
tuning.Apply()
cv.SoftTargetInteract = "1" -- the player changed it meanwhile
tuning.Restore()
eq(cv.Sound_SFXVolume, "0.5", "put back")
eq(cv.SoftTargetInteractArc, "1", "put back arc")
eq(cv.SoftTargetInteract, "1", "changed by the player: left alone")
eq(next(fm.char.tuned), nil, "store emptied")
eq(cv.Sound_MusicVolume, "0.40", "music volume back")

-- in combat: later
reset()
fm.db = {}
cv.SoftTargetInteract = "0"
tuning.Apply()
H.combat = true
tuning.Restore()
eq(tuning.waiting, true, "waiting in combat")
eq(cv.SoftTargetInteract, "3", "not restored in combat")
H.combat = false
H.emit(fm, "PLAYER_REGEN_ENABLED")
eq(tuning.waiting, false, "no longer waiting")
eq(cv.SoftTargetInteract, "0", "restored after combat (mode off)")
fm.mode.on = true
tuning.Apply()
H.combat = true
tuning.Reapply()
eq(tuning.waiting, true, "Reapply in combat only marks")
H.combat = false
writes = {}
cv.SoftTargetInteract = "0"; fm.char.tuned = {}
H.emit(fm, "PLAYER_REGEN_ENABLED")
eq(cv.SoftTargetInteract, "3", "after combat with the mode on: reapplied")
fm.mode.on = false
tuning.Restore()
H.emit(fm, "PLAYER_REGEN_ENABLED") -- nothing waiting: no effect
eq(cv.SoftTargetInteract, "0", "restore again")

-- Reapply out of combat: restore then apply with the changed option
reset()
fm.db = {}
cv.SoftTargetInteract, cv.autoInteract, cv.autoLootDefault = "0", "1", "0"
fm.db.quickLoot = true
tuning.Apply()
fm.db.quickLoot = false
fm.db.rightClickCast = true
fm.mode.on = true
tuning.Reapply()
eq(cv.autoLootDefault, "0", "option off: put back")
eq(cv.autoInteract, "0", "option on: applied")
fm.mode.on = false
fm.db.quickLoot = true
tuning.Reapply()
eq(cv.autoLootDefault, "0", "mode off: an option changes nothing in the game")

-- atLogout copies the notes
reset()
fm.db = {}
cv.SoftTargetInteract = "0"
tuning.Apply()
tuning.Restore(true)
eq(fm.db.tunedAtLogout.SoftTargetInteract.before, "0", "copy before")
eq(fm.db.tunedAtLogout.SoftTargetInteract.ours, "3", "copy ours")
eq(cv.SoftTargetInteract, "0", "restored at logout")
reset()
tuning.Restore(true)
fm.db = {}
H.combat = true
fm.char.tuned = { A = { before = "1", ours = "2" } }
tuning.Restore(true)
eq(fm.db.tunedAtLogout.A.ours, "2", "copied even in combat")
eq(fm.char.tuned.A ~= nil, true, "kept in combat")
H.combat = false
fm.char.tuned = {}

-- music that was muted comes back with an off/on switch
reset()
cv.Sound_MusicVolume, cv.Sound_EnableMusic = "0.00", "1"
fm.char.tuned = { Sound_MusicVolume = { before = "0.01", ours = "0.00" } }
tuning.Restore()
eq(cv.Sound_MusicVolume, "0.01", "muted music volume back")
eq(cv.Sound_EnableMusic, "0", "music switched off first")
H.advance(0.19); eq(cv.Sound_EnableMusic, "0", "not yet back on")
H.advance(0.02); eq(cv.Sound_EnableMusic, "1", "music back on after 0.2 s")
cv.Sound_MusicVolume, cv.Sound_EnableMusic = "0.00", "0"
fm.char.tuned = { Sound_MusicVolume = { before = "0.5", ours = "0.00" } }
tuning.Restore()
eq(cv.Sound_EnableMusic, "0", "music was off: stays off")
cv.Sound_MusicVolume, cv.Sound_EnableMusic = "0.15", "1"
fm.char.tuned = { Sound_MusicVolume = { before = "0.5", ours = "0.15" } }
tuning.Restore()
eq(cv.Sound_EnableMusic, "1", "music was not muted: no switch")

-- immersion mode: names hidden, restored, hidden again
reset()
tuning.HideNames(true)
cv.UnitNameNPC, cv.nameplateShowEnemies, cv.UnitNameHostleNPC = "1", "1", "1"
tuning.HideNames(true)
eq(cv.UnitNameNPC .. cv.nameplateShowEnemies .. cv.UnitNameHostleNPC, "000", "names hidden")
eq(note("UnitNameNPC").before, "1", "name noted")
fm.zenActive = true
tuning.Restore()
eq(cv.UnitNameNPC, "0", "immersion mode active: names hidden again after restore")
fm.zenActive = false
fm.mode.on = false
tuning.HideNames(false)
eq(cv.UnitNameNPC .. cv.nameplateShowEnemies, "11", "names back, mode off")
fm.db = {}
cv.SoftTargetInteract = "0"
tuning.HideNames(true)
fm.mode.on = true
tuning.Apply()
tuning.HideNames(false)
eq(cv.UnitNameNPC, "1", "names back, mode on")
eq(cv.SoftTargetInteract, "3", "fishing settings applied again, mode on")
fm.mode.on = false
tuning.Restore()
-- all names are in the list
reset()
local names = { "UnitNameFriendlyPlayerName", "UnitNameEnemyPlayerName", "UnitNameNPC", "UnitNameNonCombatCreatureName",
    "UnitNameFriendlySpecialNPCName", "UnitNameInteractiveNPC", "UnitNameHostleNPC", "UnitNameFriendlyPetName",
    "UnitNameEnemyPetName", "UnitNameFriendlyMinionName", "UnitNameEnemyMinionName", "UnitNameFriendlyGuardianName",
    "UnitNameEnemyGuardianName", "UnitNameFriendlyTotemName", "UnitNameEnemyTotemName", "nameplateShowEnemies",
    "nameplateShowFriends", "nameplateShowFriendlyPlayers", "nameplateShowFriendlyNPCs", "UnitNameOwn" }
for _, name in ipairs(names) do cv[name] = "1" end
tuning.HideNames(true)
for _, name in ipairs(names) do eq(cv[name], "0", name) end
tuning.Restore()
-- the option: gone in fishing mode, back in a fight, the player's own setting comes back
cv.UnitNameOwn = "0"; fm.db = { hideNames = true }; fm.mode.on = true; tuning.Apply(); eq(cv.UnitNameNPC .. cv.nameplateShowEnemies, "00", "option: gone")
H.emit(fm, "PLAYER_REGEN_DISABLED"); eq(cv.UnitNameNPC .. cv.nameplateShowEnemies .. cv.UnitNameOwn, "110", "back in a fight, what was off stays off")
tuning.HideNames(false); eq(cv.UnitNameNPC, "1", "immersion ends with the fight: still there")
H.emit(fm, "PLAYER_REGEN_ENABLED"); eq(cv.UnitNameNPC, "0", "gone after it"); fm.mode.on = false; tuning.Restore(); eq(cv.UnitNameNPC, "1", "mode off: back")

-- ---- login and logout
reset()
fm.db = {}
cv.SoftTargetInteract, cv.Sound_SFXVolume = "0", "0.5"
tuning.Apply()
fm.db.tunedAtLogout = { Sound_SFXVolume = { before = "0.5", ours = "1" }, X = { before = "1", ours = "2" } }
cv.Sound_SFXVolume, cv.X = "1", "5" -- X is no longer ours
H.runAll(fm.logins)
eq(cv.SoftTargetInteract, "0", "login: left over from the last run is put back")
eq(cv.Sound_SFXVolume, "0.5", "login: copy from logout is applied")
eq(cv.X, "5", "login: not ours any more, left alone")
eq(fm.db.tunedAtLogout, nil, "login: copy cleared")
fm.db = {}
cv.SoftTargetInteract = "0"
tuning.Apply()
H.emit(fm, "PLAYER_LOGOUT")
eq(cv.SoftTargetInteract, "0", "logout restores")
eq(fm.db.tunedAtLogout.SoftTargetInteract.ours, "3", "logout copy")

-- ---- the store
fm.char, fm.db = {}, {}
H.runAll(fm.inits)
eq(type(fm.char.tuned), "table", "store created")
eq(fm.db.tunedAtLogout, nil, "no copy without old data")

-- ---- the quest tracker
local shown, onShow = true, nil
ObjectiveTrackerFrame = { Hide = function() shown = false end, Show = function() shown = true end,
    IsShown = function() return shown end, HookScript = function(_, _, fn) onShow = fn end }
reset(); fm.db = { hideQuests = true }
fm.mode.on = false; tuning.Apply(); eq(shown, true, "mode off: tracker stays")
fm.mode.on = true; tuning.Apply(); eq(shown, false, "mode on: tracker hidden")
shown = true; onShow(ObjectiveTrackerFrame); eq(shown, false, "hidden again when the game shows it")
tuning.Restore(); fm.mode.on = false; tuning.Restore(); eq(shown, true, "mode off: tracker back")
fm.db.hideQuests = false; fm.mode.on = true; tuning.Apply(); eq(shown, true, "option off: tracker stays")
fm.db.hideQuests = true; tuning.Apply(); H.combat = true; fm.mode.on = false; tuning.Restore()
eq(shown, false, "not touched in a fight"); H.combat = false; H.emit(fm, "PLAYER_REGEN_ENABLED"); eq(shown, true, "back after the fight")
ObjectiveTrackerFrame = nil

-- ---- the line to type in: gone with the chat while nobody writes in it, it opens as always
do
    local active, box = nil, { shown = true }
    function box:IsShown() return self.shown end
    function box:Show() self.shown = true end
    function box:Hide() self.shown = false end
    function box:Deactivate() active = nil end -- style "IM": it stays shown
    ChatFrameUtil = { GetActiveWindow = function() return active end, GetLastActiveWindow = function() return box end }
    local before = hooksecurefunc
    hooksecurefunc = function(t, name, fn) local old = t[name]; t[name] = function(...) old(...); fn(...) end end
    ChatFrame1EditBox = box
    fm.db = { hideChat = true }; fm.mode.on = true; tuning.Frames(); eq(box.shown, false, "gone with the chat")
    active = box; box:Show(); tuning.Frames(); eq(box.shown, true, "opened to write"); box:Deactivate(); eq(box.shown, false, "sent: gone again")
    H.emit(fm, "PLAYER_REGEN_DISABLED"); eq(box.shown, true, "back in a fight"); box:Deactivate(); eq(box.shown, true, "and it stays")
    H.emit(fm, "PLAYER_REGEN_ENABLED"); eq(box.shown, false, "gone after it")
    active = box; box:Show(); fm.mode.on = false; tuning.Frames(); eq(box.shown, true, "the mode ends while writing"); box:Deactivate(); eq(box.shown, true, "back for good")
    box:Hide(); fm.mode.on = true; tuning.Frames(); fm.mode.on = false; tuning.Frames(); eq(box.shown, false, "style classic: was hidden, stays hidden")
    ChatFrameUtil, ChatFrame1EditBox, hooksecurefunc = nil, nil, before
end

-- ---- frames that are gone in fishing mode, but not in a fight
do
    local function Named(...)
        local names = { ... }
        return { GetRolesetNames = function() return names end, AddRoleset = function(_, n) assert(not H.combat, "locked"); names[#names + 1] = n end,
            RemoveRoleset = function(_, n) assert(not H.combat, "locked"); for i, have in ipairs(names) do if have == n then table.remove(names, i) end end end,
            Is = function() return table.concat(names, " ") end }
    end
    local function Fight(on) if on then H.emit(fm, "PLAYER_REGEN_DISABLED"); H.combat = true else H.combat = false; H.emit(fm, "PLAYER_REGEN_ENABLED") end end
    FocusFrame, PartyFrame = Named("unitFrames"), Named("unitFrames")
    PlayerFrame, TargetFrame, MainActionBar = Named("unitFrames"), Named("unitFrames", "alwaysBlocked"), Named("actionBars")
    local editMode = {}
    EventRegistry = { RegisterCallback = function(_, event, fn) editMode[event] = fn end }
    fm.logins[1]()
    fm.db = { hideUnits = true, hideBars = true, hideBar1 = true, hideBar4 = false, hideXP = true, hideChat = true, hideCastBar = true, hideHealKit = true }
    PlayerCastingBarFrame, DurabilityFrame = Named(), Named("statusBars")
    ChatFrame1, ChatFrame10Tab = Named("chat"), Named("chat")
    StatusTrackingBarManager, BagsBar = Named("statusBars"), Named("microMenu")
    MultiBarRight = Named("actionBars")
    fm.mode.on = true; tuning.Apply(); eq(PlayerFrame.Is(), "unitFrames alwaysBlocked", "gone"); eq(FocusFrame.Is(), "unitFrames alwaysBlocked", "focus"); eq(PlayerCastingBarFrame.Is(), "alwaysBlocked", "cast bar"); eq(DurabilityFrame.Is(), "statusBars", "small displays not chosen"); eq(ChatFrame1.Is() .. ChatFrame10Tab.Is(), "chat alwaysBlockedchat alwaysBlocked", "chat windows and tabs"); eq(StatusTrackingBarManager.Is(), "statusBars alwaysBlocked", "experience"); eq(BagsBar.Is(), "microMenu", "bags not chosen"); eq(MultiBarRight.Is(), "actionBars", "bar 4 is not chosen"); fm.db.hideBar4 = true; tuning.Reapply(); eq(MultiBarRight.Is(), "actionBars alwaysBlocked", "chosen now"); eq(PartyFrame.Is(), "unitFrames alwaysBlocked", "group"); eq(MainActionBar.Is(), "actionBars alwaysBlocked", "the bar too"); eq(TargetFrame.Is(), "unitFrames alwaysBlocked", "hidden by another addon: once")
    Fight(true); eq(PlayerFrame.Is(), "unitFrames", "back in a fight"); Fight(false); eq(PlayerFrame.Is(), "unitFrames alwaysBlocked", "gone after it")
    editMode["EditMode.Enter"](); eq(PlayerFrame.Is(), "unitFrames", "Edit Mode: all there"); editMode["EditMode.Exit"](); eq(PlayerFrame.Is(), "unitFrames alwaysBlocked", "closed: gone")
    fm.db.hideBars = false; tuning.Reapply(); eq(MainActionBar.Is(), "actionBars", "option off"); eq(PlayerFrame.Is(), "unitFrames alwaysBlocked", "the other stays")
    fm.mode.on = false; tuning.Restore(); eq(PlayerFrame.Is(), "unitFrames", "mode off: back"); eq(TargetFrame.Is(), "unitFrames alwaysBlocked", "theirs stays")
    H.combat = true; fm.mode.on = true; tuning.Apply(); eq(PlayerFrame.Is(), "unitFrames", "begun in a fight: not yet"); Fight(false); eq(PlayerFrame.Is(), "unitFrames alwaysBlocked", "after it")
    fm.mode.on = false; tuning.Restore(); PlayerFrame, TargetFrame, MainActionBar, FocusFrame, PartyFrame, MultiBarRight, StatusTrackingBarManager, BagsBar, ChatFrame1, ChatFrame10Tab, PlayerCastingBarFrame, DurabilityFrame = nil
end

print("tuning tests ok")
