-- Draws the pictures of the arcs, Media/arc*.tga (Arc.lua). Run: luajit tools/make_arcs.lua Media
-- Along the picture (u) is along the arc, from the lower tip up; across it (v) is from the outside in. White or grey, the arc
-- gives the color; the shape is in the alpha. 32 bit, not packed, sides are powers of two. They have no smaller copies (mipmaps), so
-- one must not be much finer than it is shown (about 1.3 pixels to a unit), or thin lines in it become steps.
local OUT = (arg[1] or "Media") .. "/"

local function Tga(name, w, h, f)
    local rows = { string.char(0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, w % 256, math.floor(w / 256), h % 256, math.floor(h / 256), 32, 0x28) }
    local function Byte(v) return math.max(0, math.min(255, math.floor(255 * v + 0.5))) end
    for y = 0, h - 1 do
        for x = 0, w - 1 do
            local alpha, grey = 0, 0
            for k = 0, 15 do -- the mean of 16 places in it
                local one, tone = f((x + (k % 4 + 0.5) / 4) / w, (y + (math.floor(k / 4) + 0.5) / 4) / h)
                alpha, grey = alpha + one / 16, grey + (tone or 1) / 16
            end
            local g = Byte(grey)
            rows[#rows + 1] = string.char(g, g, g, Byte(alpha))
        end
    end
    local file = assert(io.open(OUT .. name .. ".tga", "wb"))
    file:write(table.concat(rows))
    file:close()
end

local function Smooth(v) v = math.max(0, math.min(1, v)) return v * v * (3 - 2 * v) end
local function Bell(d, width) return math.exp(-(d / width) ^ 2) end
local function Rim(v, width) return Smooth(math.min(v, 1 - v) / width) end -- soft at both sides of the band

-- smooth noise from -1 to 1 that begins again after `period` along x
local function Noise(seed, period)
    local grid = {}
    math.randomseed(seed)
    for j = 0, 63 do
        grid[j] = {}
        for i = 0, period - 1 do local a = 2 * math.pi * math.random(); grid[j][i] = { math.cos(a), math.sin(a) } end
    end
    return function(x, y)
        local i, j = math.floor(x), math.floor(y)
        local fx, fy = x - i, y - j
        local function Dot(di, dj)
            local g = grid[(j + dj) % 64][(i + di) % period]
            return g[1] * (fx - di) + g[2] * (fy - dj)
        end
        local ex, ey = fx * fx * fx * (fx * (6 * fx - 15) + 10), fy * fy * fy * (fy * (6 * fy - 15) + 10)
        local low, high = Dot(0, 0) + (Dot(1, 0) - Dot(0, 0)) * ex, Dot(0, 1) + (Dot(1, 1) - Dot(0, 1)) * ex
        return 1.5 * (low + (high - low) * ey)
    end
end

Tga("arcband", 8, 64, function(_, v) return Rim(v, 0.12) end)
Tga("arcsoft", 8, 64, function(_, v) return Bell(v - 0.5, 0.19) * Rim(v, 0.1) end)
-- the end of that light, to stand before the last piece
Tga("arcsoftend", 64, 64, function(u, v) return Bell(v - 0.5, 0.19) * Rim(v, 0.1) * (1 - Smooth(u)) end)
Tga("arcglow", 64, 64, function(u, v)
    local r = math.sqrt((u - 0.5) ^ 2 + (v - 0.5) ^ 2)
    return Bell(r, 0.17) * Smooth((0.5 - r) / 0.15)
end)
-- the liquid, round like a pipe: dark at its sides, lightest a little outside of its middle
Tga("arcbody", 8, 32, function(_, v) return Rim(v, 0.12), 0.42 + 0.58 * Bell(v - 0.42, 0.34) end)
-- a thin line: the rims of the glass, or what is empty; from nothing on the left to all of it on the right, for its tips
Tga("arcline", 64, 8, function(u, v) return Bell(v - 0.5, 0.21) * Rim(v, 0.12) * Smooth(u) end)
-- fine threads that run along the arc and wind around each other
do
    local bend, one, two = Noise(11, 6), Noise(23, 5), Noise(37, 9)
    Tga("arcveins", 256, 32, function(u, v)
        local w = 0.55 * bend(6 * u, 2.2 * v)
        local a = (1 - math.abs(one(5 * u + 0.5 * w, 2.6 * v + w))) ^ 9
        local b = (1 - math.abs(two(9 * u + w, 3.4 * v + 7 + w))) ^ 11
        return (0.85 * a + 0.5 * b) * Rim(v, 0.3)
    end)
end
-- large dark clouds between them
do
    local bend, one, two = Noise(5, 4), Noise(41, 4), Noise(53, 9)
    Tga("arcclouds", 256, 32, function(u, v)
        local w = 0.6 * bend(4 * u, 1.5 * v)
        return Smooth(0.42 + 1.1 * one(4 * u + w, 1.8 * v + w) + 0.4 * two(9 * u, 3 * v + w)) * Rim(v, 0.1)
    end)
end
-- the surface of the liquid at its upper end, a little arched. It is as high everywhere on the arc: flat where that is wide, round
-- where it is narrow.
Tga("arcfront", 32, 32, function(u, v) return Smooth((0.94 - 0.1 * (2 * v - 1) ^ 2 - u) / 0.1) * Rim(v, 0.12) * Smooth(u / 0.48), 0.42 + 0.58 * Bell(v - 0.42, 0.34) end)
-- and the light on it: brightest right at the edge, fading downwards
Tga("arccrest", 32, 32, function(u, v)
    local d = 0.94 - 0.1 * (2 * v - 1) ^ 2 - u
    return (0.8 * Bell(d - 0.05, 0.06) + 0.35 * Smooth(1 - math.max(0, d) / 0.8) ^ 2 * Smooth((d + 0.03) / 0.08)) * Rim(v, 0.16) * Smooth(u / 0.2)
end)
