-- Offline check of the arcs (Arc.lua): their shape, and that only what changed is drawn again.
local dir = arg[1]
local calls = 0
local function Region()
    return setmetatable({}, { __index = function(_, k)
        if k == "CreateTexture" then return Region end
        if k == "GetFrameLevel" then return function() return 1 end end
        if k:find("^%u") then return function(self, ...) calls = calls + 1; self[k:lower()] = { ... } end end
    end })
end
CreateFrame = Region
local fm = {}
for _, file in ipairs({ "Motion", "Arc" }) do assert(loadfile(dir .. "/" .. file .. ".lua"))("PylosFishing", fm) end
local function New(right, drift) return fm.arc.New(nil, { tip = 128, height = 95, depth = 48, thick = 12, right = right, drift = drift or 0 }) end
local function Near(a, b) return math.abs(a - b) < 1e-6 end

local a, mirror = New(), New(true)
for s = 0, 1, 0.25 do
    local x, y = fm.arc.Point(a, s)
    local mx, my = fm.arc.Point(mirror, s)
    assert(Near(x, -mx) and Near(y, my) and x < 0, "the right one is the left one mirrored")
end
local x, y = fm.arc.Point(a, 1); assert(Near(x, -128) and Near(y, 95), "the upper tip")
x, y = fm.arc.Point(a, 0); assert(Near(x, -128) and Near(y, -95), "the lower tip")
x, y = fm.arc.Point(a, 0.5); assert(Near(x, -170) and Near(y, 0), "the middle of the band")
x = fm.arc.Point(a, 0.5, 10); assert(Near(x, -180), "outwards")

assert(a.pieces[16].body.pad < 0 and a.front.pad < 0 and a.crest.pad < 0 and a.layers[1][8].pad < 0 and a.pieces[16].track.pad > 0, "the liquid is inside of its glass, never wider")

-- calls it takes to draw it
local function Draw(change)
    if change then change() end
    calls = 0; fm.arc.Draw(a, 1); return calls
end
Draw(function() a.fill = 0.5 end)
assert(Draw() == 0, "the same again costs nothing")
assert(Draw(function() a.fill = 0.5 + 1e-5 end) == 0, "less than one can see")
Draw(function() a.fill = 0.505 end)
local edge = a.pieces[math.floor(0.505 * #a.pieces) + 1]
local function EdgeY() return edge.body.setpoint[5] + edge.body.setvertexoffset[3] - 1 end -- its last corner
local before, alpha = EdgeY(), edge.body.setalpha[1]
local step = Draw(function() a.fill = 0.51 end)
assert(step > 0 and step <= 30, "a bit more: only the pieces at its edge and the surface, " .. step)
assert(EdgeY() > before and edge.body.setalpha[1] == alpha, "it grows, as solid as the others")
assert(Draw(function() a.color = { 1, 0, 0 } end) > #a.pieces, "another color: all of it")
local body = a.pieces[1].body.setvertexcolor
assert(body[1] == 1 and body[2] == 0 and a.pieces[1].body.setalpha[1] > 0.8 and a.pieces[#a.pieces].body.setalpha[1] == 0, "full below, empty above")
Draw(function() a.fill = 1 end)
assert(a.pieces[#a.pieces].body.setvertexcolor[1] == 1, "what was empty while the color changed has it now")
Draw(function() a.zone, a.lit = 0.25, 1 end)
assert(Near(a.pieces[1].body.setvertexcolor[2], 0.82) and a.pieces[#a.pieces].body.setvertexcolor[2] == 0, "yellow where the key casts again")
Draw(function() a.high = true end)
assert(a.pieces[1].body.setvertexcolor[2] == 0 and Near(a.pieces[#a.pieces].body.setvertexcolor[2], 0.82), "or at the other end"); Draw(function() a.high = nil end)
local track = a.pieces[1].track.setvertexcolor; assert(track[2] == 0 and track[1] > 0.3, "its ground is not")
Draw(function() a.ground = { 0, 0, 1 } end); track = a.pieces[1].track.setvertexcolor
assert(track[1] == 0 and track[3] > 0.3 and a.pieces[1].body.setvertexcolor[1] == 1, "a ground of another color"); a.ground = nil

local lively = New(false, 3)
lively.fill, lively.sparks = 0.5, 1
fm.arc.Draw(lively, 1.2)
assert(lively.motes[1].setalpha[1] > 0, "sparks")
lively.sparks, lively.fill = 0, 0; fm.arc.Draw(lively, 1.3); calls = 0; fm.arc.Draw(lively, 1.4)
assert(lively.motes[1].setalpha[1] == 0 and calls == 0, "none, and they cost nothing")

-- what drifts in it: no seam between two pieces, not squeezed where it is cut off, cut where the liquid ends
local clock = 10
local function Flow(seconds) for _ = 1, seconds * 60 do clock = clock + 1 / 60; fm.arc.Draw(a, clock) end end
a.zone, a.lit, a.fill = nil, 0, 0.53
Flow(3)
for _, layer in ipairs(a.layers) do
    local whole, n = nil, 0
    for i, t in ipairs(layer) do
        if t.level > 0 then
            n = n + 1
            local uv = t.settexcoord
            whole = whole or uv[2] - uv[1]
            assert(Near(uv[2] - uv[1], whole * t.level), "as large as on a whole piece")
            local after = layer[i + 1]
            if after and after.level > 0 then assert(math.abs(after.settexcoord[1] - uv[2]) < 1e-6, "goes on in the next piece") end
        else assert(not t.setshown or t.setshown[1] == false, "nothing above the liquid") end
    end
    assert(n == math.floor(0.53 * #layer) + 1)
end
assert(math.abs(a.sway) < 0.02 and a.energy < 0.1, "calm after a while: " .. a.sway .. " " .. a.energy)
a.fill = 0.6; Flow(0.1); assert(a.sway ~= 0 and a.energy > 0.1, "a change moves it")
local most = 0; for _ = 1, 300 do Flow(1 / 60); most = math.max(most, math.abs(a.sway)) end
assert(most <= 1 and math.abs(a.sway) < 0.02, "it settles")
a.sheen = 0; Flow(0.1); assert(a.energy == 1 and a.drops[1].setalpha[1] > 0, "worked: lively, drops fly"); a.sheen = nil
Flow(2); assert(a.drops[1].setalpha[1] == 0 and not a.thrown, "and are gone")
a.sheen = 0; Flow(0.3); a.sheen = nil; clock = clock + 5; fm.arc.Draw(a, clock)
for _, t in ipairs(a.drops) do assert(t.setalpha[1] == 0, "none stays when it was not drawn for a while") end
assert(not a.thrown)
-- the other styles: no ground, but red is seen; a thin line without glass
local function Style(empty) return fm.arc.New(nil, { tip = 128, height = 95, depth = 48, thick = 15, drift = 0, empty = empty }) end
local bare, line = Style("none"), Style("line")
fm.arc.Draw(bare, 1); assert(bare.pieces[9].track.setalpha[1] == 0, "nothing behind the glass")
bare.alarm = 1; fm.arc.Draw(bare, 1); assert(bare.pieces[9].track.setalpha[1] > 0.5, "low: red all the same")
line.alarm = 1; fm.arc.Draw(line, 1); 
local thin = line.pieces[1].track; assert(thin.along == 40.5 and thin.pad < 3 and thin.settexcoord[1] == 0, "thin, nothing at the tip")
for i = 2, #line.pieces do assert(line.pieces[i].track.settexcoord[1] == line.pieces[i - 1].track.settexcoord[2], "it fades without a step") end
assert(line.pieces[math.floor(#line.pieces / 2)].track.settexcoord[1] == 1 and line.pieces[#line.pieces].track.settexcoord[2] == 0, "clear in the middle, nothing at the other tip")
print("arc tests ok")
