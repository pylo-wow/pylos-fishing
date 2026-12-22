-- Game settings (CVars) that are changed while fishing, and put back afterwards.
local _, fm = ...
local tuning = {}
fm.tuning = tuning
tuning.waiting = false

local told = false -- the click-to-move notice is shown once per session

local NAME_SETTINGS = {
    "UnitNameFriendlyPlayerName", "UnitNameEnemyPlayerName", "UnitNameNPC", "UnitNameNonCombatCreatureName",
    "UnitNameFriendlySpecialNPCName", "UnitNameInteractiveNPC", "UnitNameHostleNPC", "UnitNameFriendlyPetName",
    "UnitNameEnemyPetName", "UnitNameFriendlyMinionName", "UnitNameEnemyMinionName", "UnitNameFriendlyGuardianName",
    "UnitNameEnemyGuardianName", "UnitNameFriendlyTotemName", "UnitNameEnemyTotemName", "nameplateShowEnemies",
    "nameplateShowFriends", "nameplateShowFriendlyNPCs",
}

-- numbers compare as numbers ("0.30" = 0.3), everything else as text
local function same(a, b)
    return a == b or (tonumber(a) ~= nil and tonumber(a) == tonumber(b))
end

-- Changes one setting and notes it. True when the change was made and noted.
local function set(name, value)
    local found, notes = fm.GetCVar(name) or "", fm.char.tuned
    if found == "" or same(found, value) then return false end
    fm.SetCVar(name, value)
    local held = fm.GetCVar(name)
    if not held or same(held, found) then return false end -- the game refused
    notes[name] = notes[name] or { before = found }
    notes[name].ours = held
    return true
end

local function setAll(names, value)
    for _, name in ipairs(names) do set(name, value) end
end

local function atLeast(name, min)
    local cur = tonumber(fm.GetCVar(name))
    if cur and cur < min then set(name, min) end
end

-- Puts one noted setting back, but only while the game still holds our value.
local function putBack(name, note)
    local cur = fm.GetCVar(name)
    if cur ~= nil and same(cur, note.ours) and not same(cur, note.before) then
        fm.SetCVar(name, note.before)
        return true
    end
    return false
end

-- The quest tracker (the game's and Questie's) is hidden while fishing mode is on and the option is set. The frames are no
-- settings, so they are hidden by hand; a hook hides them again when their addon shows them anew.
local TRACKERS = { "ObjectiveTrackerFrame", "QuestWatchFrame", "WatchFrame", "Questie_BaseFrame" }
local hiddenByUs, hooked = {}, {}
local function questsHidden() return fm.mode.on and fm.db.hideQuests and true or false end
function tuning.Quests()
    if InCombatLockdown() then tuning.waiting = true return end
    local want = questsHidden()
    for _, name in ipairs(TRACKERS) do
        local frame = _G[name]
        if type(frame) == "table" and frame.Hide then
            if want then
                if not hooked[name] and frame.HookScript then
                    hooked[name] = true
                    frame:HookScript("OnShow", function(self) if questsHidden() and not InCombatLockdown() then self:Hide() end end)
                end
                if frame:IsShown() then hiddenByUs[name] = true; frame:Hide() end
            elseif hiddenByUs[name] then
                hiddenByUs[name] = nil
                frame:Show()
            end
        end
    end
end

function tuning.Apply()
    local db = fm.db
    tuning.Quests()
    if db.rightClickCast and set("autoInteract", 0) and not told then
        told = true
        fm.Print("Right clicks on the ground do not move you for now: a quick double click would end in the water. After fishing your setting returns.")
    end
    if db.loudSplash then
        setAll({ "Sound_DialogVolume", "Sound_EnablePetSounds", "Sound_AmbienceVolume" }, 0)
        local music = tonumber(fm.GetCVar("Sound_MusicVolume"))
        if music then set("Sound_MusicVolume", string.format("%.2f", music * 0.3)) end
        setAll({ "Sound_EnableSoundWhenGameIsInBG", "Sound_EnableSFX", "Sound_EnableAllSound" }, 1)
        atLeast("Sound_SFXVolume", 1)
    end
    set("SoftTargetInteract", 3) -- the key and the right click reel in with the game's interact action
    atLeast("SoftTargetInteractArc", 2)
    atLeast("SoftTargetInteractRange", 30)
    setAll({ "SoftTargetIconGameObject", "SoftTargetIconInteract" }, 1)
    if db.noSoftEnemy ~= false then
        setAll({ "SoftTargetEnemy", "SoftTargetFriend", "SoftTargetNameplateEnemy", "SoftTargetIconEnemy",
            "SoftTargetTooltipEnemy" }, 0)
    end
    if db.hideCooldowns then set("cooldownViewerEnabled", 0) end
    if db.quickLoot then set("autoLootDefault", 1) end
    -- a minimised game with a low background rate would swallow the splash
    local limit = tonumber(fm.GetCVar("maxFPSBk"))
    local switch = tonumber(fm.GetCVar("useMaxFPSBk"))
    if limit ~= 0 and (switch == nil or switch == 1) then atLeast("maxFPSBk", 60) end
end

function tuning.Restore(atLogout)
    local tuned = fm.char.tuned
    if atLogout and next(tuned) then
        -- the game may write its settings file before our logout handler runs
        local copy = {}
        for name, note in pairs(tuned) do copy[name] = { before = note.before, ours = note.ours } end
        fm.db.tunedAtLogout = copy
    end
    if InCombatLockdown() then
        tuning.waiting = true
        return
    end
    tuning.waiting = false
    tuning.Quests()
    local musicBack = false
    for name, note in pairs(tuned) do
        if putBack(name, note) and name == "Sound_MusicVolume" and tonumber(note.ours) == 0
            and (tonumber(note.before) or 0) > 0 then
            musicBack = true
        end
        tuned[name] = nil
    end
    -- the game does not resume music that was muted by volume on its own
    if musicBack and tonumber(fm.GetCVar("Sound_EnableMusic")) == 1 then
        fm.SetCVar("Sound_EnableMusic", 0)
        C_Timer.After(0.2, function() fm.SetCVar("Sound_EnableMusic", 1) end)
    end
    if fm.zenActive and not atLogout then tuning.HideNames(true) end
end

function tuning.Reapply()
    if not fm.mode.on then return end -- an option changed outside fishing mode: nothing to renew
    if InCombatLockdown() then
        tuning.waiting = true
        return
    end
    tuning.Restore()
    tuning.Apply()
end

function tuning.HideNames(on)
    if on then
        setAll(NAME_SETTINGS, 0)
    elseif fm.mode.on then
        tuning.Reapply()
    else
        tuning.Restore()
    end
end

fm.On("PLAYER_REGEN_ENABLED", function()
    if not tuning.waiting then return end
    tuning.waiting = false
    if fm.mode.on then tuning.Reapply() else tuning.Restore() end
end)

-- the game was closed while fishing: undo what the last run left behind
fm.OnLogin(function()
    tuning.Restore()
    for name, note in pairs(fm.db.tunedAtLogout or {}) do putBack(name, note) end
    fm.db.tunedAtLogout = nil
end)

fm.On("PLAYER_LOGOUT", function() tuning.Restore(true) end)

fm.OnInit(function()
    fm.char.tuned = fm.char.tuned or {}
end)
