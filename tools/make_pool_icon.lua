-- Draws Media/pool.blp: the round fish icon of the pool pins on the maps (large gold fish, night blue disc, thin bronze
-- rim), 128 x 128 with all smaller sizes (mipmaps) drawn on their own, so the fish stays clear down to 8 px. BLP2, plain
-- BGRA. Run: luajit tools/make_pool_icon.lua Media/pool.blp
-- With "rim" as second word only a white ring, to be coloured over its rim: luajit tools/make_pool_icon.lua Media/poolrim.blp rim
-- "hook": a fishing hook instead of the fish, for open water: luajit tools/make_pool_icon.lua Media/openwater.blp hook
-- "both": hook and fish, each on its half of the disc, which is golden behind the hook: luajit tools/make_pool_icon.lua Media/poolopen.blp both
-- "sword": a sword on a dark red disc, where you were attacked: luajit tools/make_pool_icon.lua Media/fight.blp sword
local out = arg[1] or "Media/pool.blp"
local WHAT = arg[2] or "fish"
local RIM = WHAT == "rim"
local N = RIM and 64 or 128

local function rgb(hex) return { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255 } end
local NIGHT, GOLD, BRONZE = rgb("1b1b24"), rgb("e8b923"), rgb("a8813a")
if WHAT == "sword" then NIGHT = rgb("5c1414") end

local function bezier(p0, p1, p2, p3, steps, into)
    for i = 0, steps - 1 do
        local t = i / steps
        local u = 1 - t
        into[#into + 1] = {
            u * u * u * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t * t * t * p3[1],
            u * u * u * p0[2] + 3 * u * u * t * p1[2] + 3 * u * t * t * p2[2] + t * t * t * p3[2] }
    end
end

-- the fish in the picture's units (disc radius 32), nose to the left
local body = {}
bezier({ -26, 0 }, { -20, -19 }, { 5, -19 }, { 11, 0 }, 32, body)
bezier({ 11, 0 }, { 5, 19 }, { -20, 19 }, { -26, 0 }, 32, body)
local tail = { { 6, 0 }, { 24, -15 }, { 19, 0 }, { 24, 15 } }

local function inside(poly, x, y)
    local c = false
    local j = #poly
    for i = 1, #poly do
        local a, b = poly[i], poly[j]
        if (a[2] > y) ~= (b[2] > y) and x < (b[1] - a[1]) * (y - a[2]) / (b[2] - a[2]) + a[1] then c = not c end
        j = i
    end
    return c
end

local function circle(cx, cy, r, x, y) return (x - cx) ^ 2 + (y - cy) ^ 2 <= r * r end

local function fish(x, y, eye)
    if eye and circle(-14, -4, 3.4, x, y) then return NIGHT end
    return (inside(body, x, y) or inside(tail, x, y)) and GOLD or nil
end

-- eye at the top right, round bend at the bottom, the point with its barb at the left
local barb = { { -18.5, -10 }, { -8, 2 }, { -11.5, 2 }, { -11.5, 8 }, { -18.5, 8 } }
local function hook(x, y)
    local d = math.sqrt((x + 3) ^ 2 + (y - 7) ^ 2) -- the bend: a half ring round -3, 7
    if y >= 7 and d >= 8.5 and d <= 15.5 or x >= 5.5 and x <= 12.5 and y >= -14 and y <= 7 then return GOLD end
    d = math.sqrt((x - 9) ^ 2 + (y + 17) ^ 2)
    if d <= 7.5 and d >= 3 or inside(barb, x, y) then return GOLD end
end

local SMALL = 0.6 -- the two pictures on one disc
-- the fish on its night blue half at the top right, the hook dark on a golden one: two colours tell it from the others where the
-- pictures are too small to make out
local function both(x, y, eye)
    if x > y then return fish((x - 9.5) / SMALL, (y + 11.5) / SMALL, eye) end
    return hook((x + 10) / SMALL, (y - 8.5) / SMALL) and NIGHT or x * x + y * y < 29.5 * 29.5 and GOLD or nil
end

-- its point at the top right; u runs along the blade, v across
local function sword(x, y)
    local u, v = (x - y) / math.sqrt(2), math.abs(x + y) / math.sqrt(2)
    local blade = u >= -8 and v <= math.min(4.2, (27 - u) * 0.6)
    local guard = u >= -11.5 and u <= -7 and v <= 11.5
    local grip = u >= -21 and u <= -8 and v <= 2.6
    if blade or guard or grip or circle(-16, 16, 4.4, x, y) then return GOLD end
end

local draws = ({ fish = fish, hook = hook, both = both, sword = sword })[WHAT]

-- colour (nil: clear) at a point of the picture
local function at(x, y, eye)
    local d2 = x * x + y * y
    if d2 > 32 * 32 then return nil end
    if RIM then return d2 >= 27 * 27 and { 1, 1, 1 } or nil end
    local color = draws(x, y, eye)
    if color then return color end
    if d2 >= 29.5 * 29.5 then return BRONZE end -- the rim
    return NIGHT
end

local function draw(size)
    local bytes = {}
    local samples = math.max(4, 64 / size)
    for py = 0, size - 1 do
        for px = 0, size - 1 do
            local r, g, b, a = 0, 0, 0, 0
            for sy = 0, samples - 1 do
                for sx = 0, samples - 1 do
                    local x = ((px + (sx + 0.5) / samples) / size) * 64 - 32
                    local y = ((py + (sy + 0.5) / samples) / size) * 64 - 32
                    local c = at(x, y, size > 8) -- at 8 px the eye would only be a smudge
                    if c then r, g, b, a = r + c[1], g + c[2], b + c[3], a + 1 end
                end
            end
            if a > 0 then r, g, b = r / a, g / a, b / a end
            bytes[#bytes + 1] = string.char(math.floor(b * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(r * 255 + 0.5),
                math.floor(a / (samples * samples) * 255 + 0.5))
        end
    end
    return table.concat(bytes)
end

local function le32(v) return string.char(v % 256, math.floor(v / 256) % 256, math.floor(v / 65536) % 256, 0) end
local HEAD = 148 + 1024 -- header and the unused palette
local pictures, offsets, sizes, offset, size = {}, {}, {}, HEAD, N
for level = 1, 16 do
    local picture = size >= 1 and draw(size) or ""
    pictures[level], sizes[level], offsets[level] = picture, le32(#picture), le32(#picture > 0 and offset or 0)
    offset, size = offset + #picture, size / 2
end
local f = assert(io.open(out, "wb"))
f:write("BLP2", le32(1), string.char(3, 8, 8, 1), le32(N), le32(N), table.concat(offsets), table.concat(sizes),
    string.rep("\0", 1024), table.concat(pictures))
f:close()
print("wrote " .. out)
