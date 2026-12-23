-- Example sounds for the volume sliders (Settings.lua): play until stopped, at the volumes fishing mode has.
local _, fm = ...
local soundTest = {}
fm.soundTest = soundTest

local GAP = 1 -- seconds between two examples
-- sound kits (SoundKit table of the game): splash of the bobber, reeling in, coins / music of a forest, a jungle, plains /
-- the sea, a lake, a jungle / greetings of townspeople
local KITS = {
    SFX = { 3355, 3407, 120 },
    Music = { 2523, 5494, 2528 },
    Ambience = { 4164, 4183, 292652 },
    Dialog = { 5916, 5919, 5904, 5910, 5907 },
}
local TRACKS = { 8180778, 8181259, 8181309 } -- files of the three music kits: PlayMusic takes files
local CHANNELS = { volumeSFX = { "SFX" }, volumeMusic = { "Music" }, volumeAmbience = { "Ambience" }, volumeDialog = { "Dialog" },
    volumeMaster = { "SFX", "Music", "Ambience", "Dialog" } } -- all together, like fishing

local playing          -- option field whose examples play, nil: none
local serial = 0       -- counts up with every start and stop: older timers do nothing
local handles = {}     -- channel -> handle of the running sound
local at = {}          -- channel -> place in its list, so that the next start brings another example
local music = false    -- PlayMusic is on

local function Next(channel, mine)
    if mine ~= serial then return end
    local list = KITS[channel]
    at[channel] = (at[channel] or 0) % #list + 1
    if channel == "Music" and PlayMusic and StopMusic then -- in place of the zone's music instead of over it; repeats
        music = pcall(PlayMusic, TRACKS[at[channel]])
        return
    end
    local ok, _, handle = pcall(PlaySound, list[at[channel]], channel, nil, true)
    if ok and handle then handles[channel] = handle
    else C_Timer.After(GAP, function() Next(channel, mine) end) end -- the game did not play it: the next one
end

local function Silence()
    serial = serial + 1
    for channel, handle in pairs(handles) do
        handles[channel] = nil
        if StopSound then pcall(StopSound, handle) end -- no fade: the player's own volumes come back at once
    end
    if music then music = false; pcall(StopMusic) end
end

function soundTest.Playing() return playing end

function soundTest.Stop()
    if not playing then return end
    Silence()
    playing = nil
    fm.tuning.Preview(false)
end

function soundTest.Toggle(field)
    if playing == field then soundTest.Stop() return end
    Silence()
    playing = field
    fm.tuning.Preview(true)
    for _, channel in ipairs(CHANNELS[field]) do Next(channel, serial) end
end

-- The music was silent and is not any more: the game does not take it up on its own.
function soundTest.MusicAgain()
    if not music then return end
    local mine = serial
    C_Timer.After(0.3, function() if mine == serial and music then pcall(PlayMusic, TRACKS[at.Music]) end end)
end

fm.On("SOUNDKIT_FINISHED", function(handle)
    for channel, mine in pairs(handles) do
        if mine == handle then
            local now = serial
            handles[channel] = nil
            C_Timer.After(GAP, function() Next(channel, now) end)
            return
        end
    end
end)
