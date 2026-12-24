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
local want = { "", "31578", "118238", "63971", "31578", "118238", "63971", "118238", "", "118238", "", "63971" }
for i, sound in ipairs(want) do local got = Heard(i); assert(got == sound, i .. ": " .. got) end
assert(ns.worth.Of == of and ns.ItemQuality == quality and ns.worth.PerOpening == per, "the real prices are back")
sounds, said = {}, {}; SlashCmdList.PYLOSFISHING("Demo")
assert(#later == #want, "all of them"); SlashCmdList.PYLOSFISHING("demo")
for _ = 1, 1400 do Run(0.05); for i = #later, 1, -1 do if now >= later[i][1] then table.remove(later, i)[2]() end end end
assert(#said == #want and table.concat(sounds, ",") == "31578,118238,63971,31578,118238,63971,118238,118238,63971", "one after the other, begun again: only the new one " .. #said)
Run(8); assert(not stage.shown); said = {}; SlashCmdList.PYLOSFISHING("demo 99"); assert(said[1]:find("/pf demo", 1, true), "help")
said = {}; ns.db.catchValues = { [1] = {}, [2] = {} }; ns.worth.UsualCatch = function(map) if map == 1 then return 200, 3 end return 900, 1 end; C_Map = { GetMapInfo = function(id) return id == 1 and { name = "Tanaris" } or nil end }
ns.worth.Marks = function(map) return map == 1 and { 1000, 4000, 20000 } or { math.huge, math.huge, math.huge } end
SlashCmdList.PYLOSFISHING("demo zones"); assert(#said == 3 and said[2]:find("map 2: " .. ns.Money(900) .. " (1 catches), too few", 1, true)
    and said[3] == "Tanaris: " .. ns.Money(200) .. " (3 catches), " .. ns.Money(1000) .. " / " .. ns.Money(4000) .. " / " .. ns.Money(20000), said[3])
SlashCmdList.PYLOSFISHING("journal"); assert(passed == "journal", "the other commands stay")
print("catchdemo tests ok")
]==]))(...)
