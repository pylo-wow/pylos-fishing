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
    "nameplateShowFriends", "nameplateShowFriendlyPlayers", "nameplateShowFriendlyNPCs", "UnitNameOwn",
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

-- Frames that are gone while fishing mode is on, by option. The game has a tag for it (a "roleset"): a frame that carries it is
-- not drawn and takes no mouse, yet to all other code it is shown as before, and the keys of the action bars go on working.
-- In a fight they are back. The tag cannot be changed then.
local TAG = "alwaysBlocked"
local FRAMES = {
    hideUnits = { "PlayerFrame", "PetFrame", "PetCastingBarFrame", "PersonalResourceDisplayFrame", "TargetFrame", "ComboFrame",
        "FocusFrame", "BossTargetFrameContainer", "PartyFrame", "CompactRaidFrameContainer", "CompactRaidFrameManager" },
    -- the bars with the numbers of the game's settings, only while hideBars is on
    hideBar1 = { "MainActionBar", "GamepadMainActionBarFrame" },
    hideBar2 = { "MultiBarBottomLeft" },
    hideBar3 = { "MultiBarBottomRight" },
    hideBar4 = { "MultiBarRight" },
    hideBar5 = { "MultiBarLeft" },
    hideBar6 = { "MultiBar5" },
    hideBar7 = { "MultiBar6" },
    hideBar8 = { "MultiBar7" },
    hideBarStance = { "StanceBar", "MultiCastActionBarFrame" },
    hideBarPet = { "PetActionBar" },
    hideXP = { "StatusTrackingBarManager" }, -- experience and reputation
    hideMenu = { "MicroMenuContainer" },
    hideBags = { "BagsBar" },
    hideMinimap = { "MinimapCluster" },
    hideBuffs = { "BuffFrame", "DebuffFrame" },
    hideMeter = { "DamageMeter" }, -- its windows hang under it
    hideChat = { "GeneralDockManager", "QuickJoinToastButton", "TextToSpeechButtonFrame", "ChatFrameToggleVoiceDeafenButton",
        "ChatFrameToggleVoiceMuteButton" }, -- the line to type in: see ChatLine
    hideCastBar = { "PlayerCastingBarFrame", "OverlayPlayerCastingBarFrame" },
    hidePadHelp = { "GamepadPersistentInputLegend" },
    hideSmall = { "SwingTimerMainHandFrame", "SwingTimerOffHandFrame", "SwingTimerRangedFrame", "DurabilityFrame", "QueueStatusButton",
        "ExtraAbilityContainer", "ZoneAbilityFrame", "UIWidgetTopCenterContainerFrame" },
    hideHealKit = { "HealKitAnchor", "HealKitBuffButton", "HealKitFocusAnchor", "HealKitFocusTotAnchor", "HealKitSpotAnchor" },
}
for i = 1, 10 do
    table.insert(FRAMES.hideChat, "ChatFrame" .. i)
    table.insert(FRAMES.hideChat, "ChatFrame" .. i .. "Tab")
end
local tagged = {} -- [frame] = true: by us
local fighting, editing = false, false -- the game's Edit Mode is open: all frames are there to be moved

local function Tagged(frame) -- by another addon (HealKit does it to the target frame): that one stays theirs
    for _, name in ipairs(frame:GetRolesetNames()) do if name == TAG then return true end end
    return false
end

-- The line to type in stays on screen, faint, in the chat style "IM" of the game. It must not get the tag: it would not open.
-- So it is only hidden while nobody writes in it (the game shows it itself when it opens).
local lineGone, lineHidden = false, false
local lines = {} -- [i] = true: hooked
local function HideLine(box)
    if lineGone and box:IsShown() then lineHidden = true; box:Hide() end
end
local function ChatLine(gone)
    if gone == lineGone or not ChatFrameUtil then return end
    lineGone = gone
    if gone then
        for i = 1, 10 do
            local box = _G["ChatFrame" .. i .. "EditBox"]
            if box then
                if not lines[i] then lines[i] = true; hooksecurefunc(box, "Deactivate", HideLine) end
                if box ~= ChatFrameUtil.GetActiveWindow() then HideLine(box) end
            end
        end
    elseif lineHidden then
        lineHidden = false
        local box = ChatFrameUtil.GetLastActiveWindow()
        if box then box:Show() end
    end
end

function tuning.Frames()
    if InCombatLockdown() then tuning.waiting = true return end
    ChatLine(fm.mode.on and fm.db.hideChat and not fighting and not editing or false)
    for field, names in pairs(FRAMES) do
        local want = fm.mode.on and fm.db[field] and (fm.db.hideBars or not field:find("^hideBar")) and not fighting and not editing
        for _, name in ipairs(names) do
            local frame = _G[name]
            if frame and want and not tagged[frame] and not Tagged(frame) then -- pcall: a refusal must not stop the fishing
                tagged[frame] = pcall(frame.AddRoleset, frame, TAG) or nil
            elseif frame and not want and tagged[frame] and pcall(frame.RemoveRoleset, frame, TAG) then
                tagged[frame] = nil
            end
        end
    end
end

-- The volumes of fishing mode: the option (0 to 100), or while it was never moved the standard, made from the player's own
-- volume. The channels that can be switched off in the game are switched on for a volume the player picked.
local VOLUMES = {
    volumeMaster = { cvar = "Sound_MasterVolume", standard = function(own) return own end },
    volumeSFX = { cvar = "Sound_SFXVolume", standard = function() return 100 end }, -- the splash
    volumeMusic = { cvar = "Sound_MusicVolume", switch = "Sound_EnableMusic", standard = function(own) return own * 0.3 end },
    volumeAmbience = { cvar = "Sound_AmbienceVolume", switch = "Sound_EnableAmbience", standard = function() return 0 end },
    volumeDialog = { cvar = "Sound_DialogVolume", switch = "Sound_EnableDialog", standard = function() return 0 end },
}
local previewing = false -- the settings play examples (SoundTest.lua)
local waking = false     -- wakeMusic has the music off for a moment: that is not the player's choice

-- the player's own value of a setting, also while ours is on
local function own(name)
    local note = fm.char.tuned[name]
    if note then return note.before end
    if waking and name == "Sound_EnableMusic" then return "1" end
    return fm.GetCVar(name)
end

function tuning.Volume(field)
    local picked, channel = fm.db[field], VOLUMES[field]
    if picked then return picked end
    if channel.switch and own(channel.switch) == "0" then return 0 end
    return math.floor(channel.standard((tonumber(own(channel.cvar)) or 1) * 100) + 0.5)
end

local function applySound()
    for field, channel in pairs(VOLUMES) do
        local volume = tuning.Volume(field)
        if fm.db[field] or field ~= "volumeMaster" then set(channel.cvar, volume / 100)
        elseif fm.char.tuned[channel.cvar] then set(channel.cvar, own(channel.cvar)) end -- the standard again
        if channel.switch and fm.db[field] then
            if volume > 0 then if own(channel.switch) ~= "1" then set(channel.switch, 1) end
            elseif fm.char.tuned[channel.switch] then set(channel.switch, own(channel.switch)) end
        end
    end
    set("Sound_EnablePetSounds", 0)
    setAll({ "Sound_EnableSoundWhenGameIsInBG", "Sound_EnableSFX", "Sound_EnableAllSound" }, 1)
end

-- The game does not resume music that was muted by volume on its own. Not when we switched it on ourselves: then it
-- started with that.
local function wakeMusic()
    if waking or fm.char.tuned.Sound_EnableMusic or tonumber(fm.GetCVar("Sound_EnableMusic")) ~= 1 then return end
    waking = true
    fm.SetCVar("Sound_EnableMusic", 0)
    C_Timer.After(0.2, function() waking = false; fm.SetCVar("Sound_EnableMusic", 1) end)
end

-- A volume was moved. True when the music can be heard again.
function tuning.Volumes()
    if not (previewing or fm.mode.on and fm.db.loudSplash) then return false end
    local silent = tonumber(fm.GetCVar("Sound_MusicVolume")) == 0
    applySound()
    if not silent or tonumber(fm.GetCVar("Sound_MusicVolume")) == 0 then return false end
    wakeMusic()
    return true
end

-- The volumes of fishing mode for as long as the examples play.
function tuning.Preview(on)
    previewing = on
    if on then applySound()
    elseif not fm.mode.on then tuning.Restore()
    elseif not fm.db.loudSplash then tuning.Reapply() end
end

-- The names and nameplates in the world: gone in fishing mode with the option hideNames, but not in a fight.
local function Names()
    if fm.zenActive or fm.mode.on and fm.db.hideNames and not fighting then return setAll(NAME_SETTINGS, 0) end
    for _, name in ipairs(NAME_SETTINGS) do
        local note = fm.char.tuned[name]
        if note then putBack(name, note); fm.char.tuned[name] = nil end
    end
end

function tuning.Apply()
    local db = fm.db
    Names()
    tuning.Quests()
    tuning.Frames()
    if db.rightClickCast and set("autoInteract", 0) and not told then
        told = true
        fm.Print("Right clicks on the ground do not move you for now: a quick double click would end in the water. After fishing your setting returns.")
    end
    if db.loudSplash then applySound() end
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
    tuning.Frames()
    local musicBack = false
    for name, note in pairs(tuned) do
        if putBack(name, note) and name == "Sound_MusicVolume" and tonumber(note.ours) == 0
            and (tonumber(note.before) or 0) > 0 then
            musicBack = true
        end
        tuned[name] = nil
    end
    if musicBack then wakeMusic() end
    if fm.zenActive and not atLogout then tuning.HideNames(true) end
    if previewing and not atLogout then applySound() end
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

fm.OnLogin(function()
    if not EventRegistry then return end
    EventRegistry:RegisterCallback("EditMode.Enter", function() editing = true; tuning.Frames() end, tuning)
    EventRegistry:RegisterCallback("EditMode.Exit", function() editing = false; tuning.Frames() end, tuning)
end)
fm.On("PLAYER_REGEN_DISABLED", function() fighting = true; tuning.Frames(); Names() end) -- comes just before all that is locked
fm.On("PLAYER_REGEN_ENABLED", function()
    fighting = false
    tuning.Frames()
    Names()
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
