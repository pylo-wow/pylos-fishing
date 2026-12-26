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

local TARGET_SETTINGS = { "SoftTargetEnemy", "SoftTargetFriend", "SoftTargetNameplateEnemy", "SoftTargetIconEnemy", "SoftTargetTooltipEnemy" }

-- numbers compare as numbers ("0.30" = 0.3), everything else as text
local function same(a, b)
    return a == b or (tonumber(a) ~= nil and tonumber(a) == tonumber(b))
end

-- true when the change was made and noted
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

-- only while the game still holds our value
local function putBack(name, note)
    local cur = fm.GetCVar(name)
    if cur ~= nil and same(cur, note.ours) and not same(cur, note.before) then
        fm.SetCVar(name, note.before)
        return true
    end
    return false
end

-- Frames that are gone while fishing. With this "roleset" of the game a frame is not drawn and takes no mouse, but all other code
-- sees it as shown and the action bar keys go on working. In a fight they are back: the tag cannot be changed then.
local TAG = "alwaysBlocked"
local FRAMES = {
    hideQuests = { "ObjectiveTrackerFrame", "QuestWatchFrame", "WatchFrame", "Questie_BaseFrame" },
    hideCooldowns = { "EssentialCooldownViewer", "UtilityCooldownViewer", "BuffIconCooldownViewer", "BuffBarCooldownViewer" },
    hideUnits = { "PlayerFrame", "PetFrame", "PetCastingBarFrame", "PersonalResourceDisplayFrame", "TargetFrame", "ComboFrame",
        "FocusFrame", "BossTargetFrameContainer", "PartyFrame", "CompactRaidFrameContainer", "CompactRaidFrameManager" },
    -- numbered as in the game's settings, only while hideBars is on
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
    hideXP = { "StatusTrackingBarManager" },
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
local tagged = {} -- [frame] = true
local fighting, editing = false, false -- the game's Edit Mode is open

local function Tagged(frame) -- by another addon (HealKit): that one stays theirs
    for _, name in ipairs(frame:GetRolesetNames()) do if name == TAG then return true end end
    return false
end

-- The line to type in (chat style "IM") would not open with the tag: it is hidden while nobody writes in it.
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

-- The option (0 to 100), or while it was never moved a standard made from the player's own volume. A channel that is switched off
-- in the game is switched on for a volume the player picked.
local VOLUMES = {
    volumeMaster = { cvar = "Sound_MasterVolume", standard = function(own) return own end },
    volumeSFX = { cvar = "Sound_SFXVolume", standard = function() return 100 end }, -- the splash
    volumeMusic = { cvar = "Sound_MusicVolume", switch = "Sound_EnableMusic", standard = function(own) return own * 0.3 end },
    volumeAmbience = { cvar = "Sound_AmbienceVolume", switch = "Sound_EnableAmbience", standard = function() return 0 end },
    volumeDialog = { cvar = "Sound_DialogVolume", switch = "Sound_EnableDialog", standard = function() return 0 end },
}
local previewing = false -- the settings play examples (SoundTest.lua)
local waking = false     -- music off for a moment by wakeMusic, not the player's choice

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
        elseif fm.char.tuned[channel.cvar] then set(channel.cvar, own(channel.cvar)) end
        if channel.switch and fm.db[field] then
            if volume > 0 then if own(channel.switch) ~= "1" then set(channel.switch, 1) end
            elseif fm.char.tuned[channel.switch] then set(channel.switch, own(channel.switch)) end
        end
    end
    set("Sound_EnablePetSounds", 0)
    setAll({ "Sound_EnableSoundWhenGameIsInBG", "Sound_EnableSFX", "Sound_EnableAllSound" }, 1)
end

-- The game does not resume music muted by volume. When we switched it on ourselves it started with that.
local function wakeMusic()
    if waking or fm.char.tuned.Sound_EnableMusic or tonumber(fm.GetCVar("Sound_EnableMusic")) ~= 1 then return end
    waking = true
    fm.SetCVar("Sound_EnableMusic", 0)
    C_Timer.After(0.2, function() waking = false; fm.SetCVar("Sound_EnableMusic", 1) end)
end

-- True when the music can be heard again.
function tuning.Volumes()
    if not (previewing or fm.mode.on and fm.db.loudSplash) then return false end
    local silent = tonumber(fm.GetCVar("Sound_MusicVolume")) == 0
    applySound()
    if not silent or tonumber(fm.GetCVar("Sound_MusicVolume")) == 0 then return false end
    wakeMusic()
    return true
end

-- for as long as the examples play
function tuning.Preview(on)
    previewing = on
    if on then applySound()
    elseif not fm.mode.on then tuning.Restore()
    elseif not fm.db.loudSplash then tuning.Reapply() end
end

local function Off(names, off)
    if off then return setAll(names, 0) end
    for _, name in ipairs(names) do
        local note = fm.char.tuned[name]
        if note then putBack(name, note); fm.char.tuned[name] = nil end
    end
end

-- Names and nameplates in the world, and the controller's targeting; not in a fight.
local function Names()
    local calm = fm.mode.on and not fighting
    Off(NAME_SETTINGS, fm.zenActive or calm and fm.db.hideNames)
    Off(TARGET_SETTINGS, calm and fm.db.noSoftEnemy ~= false)
end

function tuning.Apply()
    local db = fm.db
    Names()
    tuning.Frames()
    if db.rightClickCast and set("autoInteract", 0) and not told then
        told = true
        fm.Print("Right clicks on the ground do not move you for now: a quick double click would end in the water. After fishing your setting returns.")
    end
    if db.loudSplash then applySound() end
    set("SoftTargetInteract", 3) -- reeling in is the game's interact action
    atLeast("SoftTargetInteractArc", 2)
    atLeast("SoftTargetInteractRange", 30)
    setAll({ "SoftTargetIconGameObject", "SoftTargetIconInteract" }, 1)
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
    tuning.Frames()
    local musicBack = false
    for name, note in pairs(tuned) do
        if putBack(name, note) and name == "Sound_MusicVolume" and tonumber(note.ours) == 0
            and (tonumber(note.before) or 0) > 0 then
            musicBack = true
        end
        tuned[name] = nil
    end
    if musicBack and not atLogout then wakeMusic() end -- at the logout its timer would never switch it on again
    if fm.zenActive and not atLogout then tuning.HideNames(true) end
    if previewing and not atLogout then applySound() end
end

function tuning.Reapply()
    if not fm.mode.on then return end -- nothing to renew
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

-- the game was closed while fishing
fm.OnLogin(function()
    tuning.Restore()
    for name, note in pairs(fm.db.tunedAtLogout or {}) do putBack(name, note) end
    fm.db.tunedAtLogout = nil
end)

fm.On("PLAYER_LOGOUT", function()
    if waking then fm.SetCVar("Sound_EnableMusic", 1) end -- the timer does not come any more
    tuning.Restore(true)
end)

fm.OnInit(function()
    fm.char.tuned = fm.char.tuned or {}
end)
