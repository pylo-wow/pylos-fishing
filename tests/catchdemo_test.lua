-- Offline check: CatchDemo.lua (goes with it): the sounds and values of every catch, the real prices are back afterwards; the command
-- It runs in the stand-in game of flight_test.lua: its beginning, up to the function Run.
local file = assert(io.open(arg[1] .. "/tests/flight_test.lua")); local text = file:read("*a"):gsub("\r", ""); file:close()
local head = text:sub(1, select(2, text:find("\nlocal function Run%(.-\n")))
assert(loadstring(head .. [==[
local said, sounds, passed, later = {}, {}, nil, {}
ns.Print = function(m) said[#said + 1] = m end
PlaySound = function(id) sounds[#sounds + 1] = id end
C_Timer = { After = function(s, fn) later[#later + 1] = { now + s, fn } end }
SlashCmdList = { PYLOSFISHING = function(input) passed = input end }
assert(loadfile(repo .. "/CatchDemo.lua"))("PylosFishing", ns); login()
local of, quality, per = ns.worth.Of, ns.ItemQuality, ns.worth.PerOpening
local function Heard(what) sounds = {}; SlashCmdList.PYLOSFISHING("demo " .. what); Run(8); assert(not stage.shown, what .. ": over"); return table.concat(sounds, ",") end
local want = { "1221", "31578", "118238", "63971", "31578", "118238", "63971", "118238", "", "", "1221", "63971" }
for i, sound in ipairs(want) do local got = Heard(i); assert(got == sound, i .. ": " .. got) end
assert(ns.worth.Of == of and ns.ItemQuality == quality and ns.worth.PerOpening == per, "the real prices are back")
sounds, said = {}, {}; SlashCmdList.PYLOSFISHING("Demo")
assert(#later == #want, "all of them"); SlashCmdList.PYLOSFISHING("demo")
for _ = 1, 1400 do Run(0.05); for i = #later, 1, -1 do if now >= later[i][1] then table.remove(later, i)[2]() end end end
assert(#said == #want and table.concat(sounds, ",") == "1221,31578,118238,63971,31578,118238,63971,118238,1221,63971", "one after the other, begun again: only the new one " .. #said)
Run(8); assert(not stage.shown); said = {}; SlashCmdList.PYLOSFISHING("demo 99"); assert(said[1]:find("/pf demo", 1, true), "help")
sounds, later = {}, {}; SlashCmdList.PYLOSFISHING("demo sound"); assert(#later == 10); for _, t in ipairs(later) do t[2]() end; assert(#sounds == 10, "all to choose from")
sounds = {}; SlashCmdList.PYLOSFISHING("demo sound 2"); assert(sounds[1] == 1221 and #sounds == 1, "one"); SlashCmdList.PYLOSFISHING("demo sound 11"); assert(#sounds == 1 and said[#said]:find("1 to 10", 1, true), "help")
SlashCmdList.PYLOSFISHING("journal"); assert(passed == "journal", "the other commands stay")
print("catchdemo tests ok")
]==]))(...)
