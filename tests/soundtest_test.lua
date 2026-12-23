-- Offline check: SoundTest.lua: examples follow each other until stopped, only one channel at a time.
local dir = arg[1]
local H = dofile(dir .. "/tests/harness.lua")
local fm = H.newFm()
local played, stopped, preview, tracks, refuse = {}, {}, {}, {}, false
fm.tuning = { Preview = function(on) preview[#preview + 1] = on end }
local handle = 0
PlaySound = function(kit, channel, _, finish)
    if refuse then return false end
    assert(finish == true, "asks to be told when it is over")
    handle = handle + 1; played[#played + 1] = { kit = kit, channel = channel, handle = handle }
    return true, handle
end
StopSound = function(h) stopped[h] = true end
PlayMusic = function(file) tracks[#tracks + 1] = file end
local musicStops = 0
StopMusic = function() musicStops = musicStops + 1 end
loadfile(dir .. "/SoundTest.lua")("PylosFishing", fm)
local t = fm.soundTest

t.Toggle("volumeSFX")
H.eq(t.Playing(), "volumeSFX", "plays"); H.eq(played[1].kit, 3355, "the splash first"); H.eq(played[1].channel, "SFX", "its channel")
H.emit(fm, "SOUNDKIT_FINISHED", 999); H.advance(2); H.eq(#played, 1, "another sound ended: nothing")
H.emit(fm, "SOUNDKIT_FINISHED", played[1].handle); H.advance(2)
H.eq(#played, 2, "the next example"); assert(played[2].kit ~= 3355, "another one")
-- another channel: the first one stops
t.Toggle("volumeDialog")
H.eq(stopped[played[2].handle], true, "stopped"); H.eq(played[3].channel, "Dialog", "voices"); H.eq(t.Playing(), "volumeDialog", "one at a time")
-- stopped between two examples: no next one
H.emit(fm, "SOUNDKIT_FINISHED", played[3].handle); t.Toggle("volumeDialog"); H.advance(5)
H.eq(#played, 3, "silence"); H.eq(t.Playing(), nil, "off"); H.eq(preview[#preview], false, "the player's volumes are back")
-- music in place of the zone's; everything together for the master volume
t.Toggle("volumeMusic"); H.eq(#tracks, 1, "a track"); t.MusicAgain(); H.advance(1); H.eq(#tracks, 2, "taken up again"); t.Stop(); H.eq(musicStops, 1, "the zone's music again")
t.MusicAgain(); H.advance(1); H.eq(#tracks, 2, "not playing: nothing")
local before = #played; t.Toggle("volumeMaster"); H.eq(#played, before + 3, "effects, ambience, voices"); H.eq(#tracks, 3, "and music"); t.Stop()
-- the game refuses a sound: tried again, and it ends with the button
refuse = true; t.Toggle("volumeSFX"); H.advance(3); refuse = false; H.advance(1); assert(#played > before + 3, "goes on when it can")
t.Stop(); local n = #played; H.advance(5); H.eq(#played, n, "stopped for good")
print("soundtest tests ok")
