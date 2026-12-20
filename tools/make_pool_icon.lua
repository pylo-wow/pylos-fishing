-- Draws Media/pool.tga: the round fish icon of the pool pins on the world map (gold fish, two bubbles, night blue
-- disc, gold rim), 128 x 128, 32 bit, antialiased by 4 x 4 samples. Run: luajit tools/make_pool_icon.lua Media/pool.tga
local out = arg[1] or "Media/pool.tga"
local N, SS = 128, 4

local function rgb(hex) return { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255 } end
local NIGHT, GOLD, WATER = rgb("1b1b24"), rgb("e8b923"), rgb("7fb4e6")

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
local SHIFT_X, SHIFT_Y = -3, 2
local body = {}
bezier({ -18, 0 }, { -12, -10 }, { 6, -10 }, { 12, 0 }, 32, body)
bezier({ 12, 0 }, { 6, 10 }, { -12, 10 }, { -18, 0 }, 32, body)
local tail = { { 10, 0 }, { 21, -9 }, { 18, 0 }, { 21, 9 } }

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

-- colour (nil: clear) at a point of the picture
local function at(x, y)
    local d2 = x * x + y * y
    if d2 > 32 * 32 then return nil end
    local fx, fy = x - SHIFT_X, y - SHIFT_Y
    if circle(-10, -2, 1.8, fx, fy) then return NIGHT end
    if inside(body, fx, fy) or inside(tail, fx, fy) then return GOLD end
    if circle(-18, -14, 2.6, x, y) or circle(-12, -20, 1.8, x, y) then return WATER end
    if d2 >= 28.5 * 28.5 then return GOLD end -- the rim
    return NIGHT
end

local bytes = {}
for py = 0, N - 1 do
    for px = 0, N - 1 do
        local r, g, b, a = 0, 0, 0, 0
        for sy = 0, SS - 1 do
            for sx = 0, SS - 1 do
                local x = ((px + (sx + 0.5) / SS) / N) * 64 - 32
                local y = ((py + (sy + 0.5) / SS) / N) * 64 - 32
                local c = at(x, y)
                if c then r, g, b, a = r + c[1], g + c[2], b + c[3], a + 1 end
            end
        end
        local total = SS * SS
        local alpha = a / total
        if a > 0 then r, g, b = r / a, g / a, b / a end
        bytes[#bytes + 1] = string.char(math.floor(b * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(r * 255 + 0.5),
            math.floor(alpha * 255 + 0.5))
    end
end

local function le16(v) return string.char(v % 256, math.floor(v / 256)) end
local header = string.char(0, 0, 2) .. string.rep("\0", 9) .. le16(N) .. le16(N) .. string.char(32, 0x28) -- top-left origin, 8 alpha bits
local f = assert(io.open(out, "wb"))
f:write(header, table.concat(bytes))
f:close()
print("wrote " .. out)
