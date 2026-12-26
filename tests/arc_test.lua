-- Offline check of the arcs (Arc.lua): their shape, and that only what changed is drawn again.
local dir = arg[1]
local calls = 0
local function Region()
    return setmetatable({}, { __index = function(_, k)
        if k == "CreateTexture" then return Region end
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
assert(step > 0 and step <= 6, "a bit more: only the piece at its edge, " .. step)
assert(EdgeY() > before and edge.body.setalpha[1] == alpha, "it grows, as solid as the others")
assert(Draw(function() a.color = { 1, 0, 0 } end) > #a.pieces, "another color: all of it")
local body = a.pieces[1].body.setvertexcolor
assert(body[1] == 1 and body[2] == 0 and a.pieces[1].body.setalpha[1] > 0.8 and a.pieces[#a.pieces].body.setalpha[1] == 0, "full below, empty above")
Draw(function() a.fill = 1 end)
assert(a.pieces[#a.pieces].body.setvertexcolor[1] == 1, "what was empty while the color changed has it now")
Draw(function() a.zone, a.lit = 0.25, 1 end)
assert(Near(a.pieces[1].body.setvertexcolor[2], 0.82) and a.pieces[#a.pieces].body.setvertexcolor[2] == 0, "yellow where the key casts again")

local lively = New(false, 3)
lively.fill, lively.sparks = 0.5, 1
fm.arc.Draw(lively, 1.2)
assert(lively.motes[1].setalpha[1] > 0, "sparks")
lively.sparks = 0; fm.arc.Draw(lively, 1.3); calls = 0; fm.arc.Draw(lively, 1.4)
assert(lively.motes[1].setalpha[1] == 0 and calls == 0, "none, and they cost nothing")
print("arc tests ok")
