-- A glowing crescent (MeterArcs.lua): two circles through the same two tips, the space between them filled with a strip of small
-- pictures. A place on it is told in parts, 0 is the lower tip, 1 the upper one. x and y are told from the character's middle.

local _, fm = ...
local arc = {}
fm.arc = arc

local motion = fm.motion
local MEDIA = "Interface/AddOns/PylosFishing/Media/"
local N = 32                    -- pieces of a crescent
local EMPTY = 0.34              -- how bright its ground is, to be seen at night too
local YELLOW = { 1, 0.82, 0.1 } -- where the key casts again

-- on the circle through both tips that reaches `depth` outwards from the line between them; `off` further out
local function Curve(a, depth, s, off)
    local radius = (a.height * a.height + depth * depth) / (2 * depth)
    local angle = (2 * s - 1) * math.asin(a.height / radius)
    local x = a.tip + depth - radius + (radius + off) * math.cos(angle)
    return a.right and x or -x, (radius + off) * math.sin(angle)
end

-- on the line in the middle of the band, or `off` outwards from it
function arc.Point(a, s, off) return Curve(a, a.depth - a.thick / 2, s, off or 0) end

-- corner 1 and 2: where the piece begins, 3 and 4: where it ends, there at `s`; odd: the upper edge of the picture, outside
local function SetCorner(a, t, corner, s)
    local ends, outside = corner > 2, corner % 2 == 1
    local wide = t.pad * (1 - 0.75 * (2 * s - 1) ^ 2)
    local x, y = Curve(a, outside and a.depth or a.depth - a.thick, s, outside and wide or -wide)
    t:SetVertexOffset(corner, x - t.midX + (ends and -1 or 1), y - t.midY + (outside and -1 or 1))
end

-- `pad`: so much wider on both sides, less towards the tips
local function Piece(a, i, file, sublevel, blend, pad)
    local t = a.f:CreateTexture(nil, "ARTWORK", nil, sublevel)
    t:SetTexture(MEDIA .. file)
    t:SetBlendMode(blend)
    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false); t:SetTexelSnappingBias(0) end
    t.pad, t.midX, t.midY = pad, arc.Point(a, (i - 0.5) / N)
    t:SetSize(2, 2)
    t:SetPoint("CENTER", a.f, "CENTER", t.midX, t.midY)
    for corner = 1, 4 do SetCorner(a, t, corner, (corner > 2 and i or i - 1) / N) end
    return t
end

local function Glow(a, sublevel, size)
    local t = a.f:CreateTexture(nil, "OVERLAY", nil, sublevel)
    t:SetTexture(MEDIA .. "arcglow.tga")
    t:SetBlendMode("ADD")
    t:SetSize(size, size)
    t:SetAlpha(0)
    return t
end

-- spec: tip and height = where the upper tip is, depth = how far the outer edge reaches out from there, thick, right (else left),
-- drift = how many sparks. The caller sets what Draw shows: fill, color, and zone (a part of the arc in yellow) with lit, flash,
-- sheen (a place), alarm (how bright the empty part is), spark (the light at its edge), sparks, all from 0 to 1.
function arc.New(parent, spec)
    local a = spec
    a.f = CreateFrame("Frame", nil, parent)
    a.f:SetSize(2, 2)
    a.fill, a.color, a.lit, a.flash, a.alarm, a.spark, a.sparks = 0, { 0.5, 0.5, 0.5 }, 0, 0, 0, 0, 0
    a.pieces, a.motes, a.drawn = {}, {}, {}
    for i = 1, N do
        a.pieces[i] = { track = Piece(a, i, "arcband.tga", 0, "BLEND", 1), halo = Piece(a, i, "arcsoft.tga", 1, "ADD", 11),
            body = Piece(a, i, "arcband.tga", 2, "BLEND", 1), core = Piece(a, i, "arcsoft.tga", 3, "ADD", 0) }
        a.pieces[i].track:SetAlpha(0.72)
        a.pieces[i].filled = { a.pieces[i].halo, a.pieces[i].body, a.pieces[i].core }
    end
    a.edge, a.tipLight = Glow(a, 1, 44), Glow(a, 2, 16)
    a.tipLight:SetPoint("CENTER", a.edge, "CENTER", 0, 0)
    for i = 1, a.drift do a.motes[i] = Glow(a, 0, 8) end
    return a
end

local function Light(v) return v + (1 - v) * 0.7 end

local function Fade(t, alpha)
    if t.shown ~= alpha then t.shown = alpha; t:SetAlpha(alpha) end
end

-- Only what differs from the picture before is drawn. What is left of a lure changes a little all the time: it goes in fine steps.
local function DrawBand(a)
    local color, was = a.color, a.drawn
    local fill = math.floor(a.fill * N * 40 + 0.5) / 40 -- in pieces
    if was.fill == fill and was.r == color[1] and was.g == color[2] and was.b == color[3] and was.zone == a.zone and was.lit == a.lit
        and was.flash == a.flash and was.alarm == a.alarm and was.sheen == a.sheen then return end
    was.fill, was.r, was.g, was.b = fill, color[1], color[2], color[3]
    was.zone, was.lit, was.flash, was.alarm, was.sheen = a.zone, a.lit, a.flash, a.alarm, a.sheen
    for i, p in ipairs(a.pieces) do
        local level = motion.Clamp(fill - i + 1)
        local early = a.zone and a.lit * motion.Clamp(a.zone * N - i + 1) or 0
        local sheen = a.sheen and math.max(0, 1 - math.abs(i / N - a.sheen) * 5) or 0
        local bright = level > 0 and math.min(1, a.flash + sheen) or 0
        local r, g, b = motion.Lerp(color[1], YELLOW[1], early), motion.Lerp(color[2], YELLOW[2], early), motion.Lerp(color[3], YELLOW[3], early)
        local tint = EMPTY + 0.4 * a.alarm + 0.2 * early + 0.2 * a.flash * (1 - level) -- an almost empty arc still glows
        if p.tint ~= tint or p.r ~= r or p.g ~= g or p.b ~= b then
            p.tint = tint
            p.track:SetVertexColor(r * tint, g * tint, b * tint)
        end
        if p.r ~= r or p.g ~= g or p.b ~= b then
            p.r, p.g, p.b = r, g, b
            p.stale = true
        end
        if p.stale and level > 0 then
            p.stale = nil
            p.halo:SetVertexColor(r, g, b)
            p.body:SetVertexColor(r, g, b)
            p.core:SetVertexColor(Light(r), Light(g), Light(b))
        end
        if p.level ~= level and level > 0 then -- the last one grows, so the edge glides
            for _, t in ipairs(p.filled) do
                SetCorner(a, t, 3, (i - 1 + level) / N)
                SetCorner(a, t, 4, (i - 1 + level) / N)
            end
        end
        p.level = level
        local here = level > 0 and 1 or 0
        if p.here ~= here or p.bright ~= bright then
            p.here, p.bright = here, bright
            p.halo:SetAlpha(here * (0.4 + 0.5 * bright))
            p.body:SetAlpha(here * 0.88)
            p.core:SetAlpha(here * (0.3 + 0.6 * bright))
        end
    end
end

-- each drifts outwards and up, then begins at another place in the color the arc has by then
local function DrawSparks(a, now)
    local strength = a.fill > 0 and a.sparks or 0
    for i, t in ipairs(a.motes) do
        if strength > 0 then
            local turn = now * 0.55 + i * 0.37
            local life = turn % 1
            if t.turn ~= turn - life then
                t.turn, t.place = turn - life, 0.03 + 0.94 * math.random()
                t:SetVertexColor(Light(a.color[1]), Light(a.color[2]), Light(a.color[3]))
            end
            local x, y = arc.Point(a, t.place * a.fill, 4 + 14 * life)
            t:SetPoint("CENTER", a.f, "CENTER", x, y + 8 * life)
            Fade(t, strength * 0.7 * math.sin(math.pi * life))
        else
            t.turn = nil
            Fade(t, 0)
        end
    end
end

function arc.Draw(a, now)
    DrawBand(a)
    if a.spark > 0 then
        local x, y = arc.Point(a, a.fill)
        a.edge:SetPoint("CENTER", a.f, "CENTER", x, y)
        a.edge:SetVertexColor(Light(a.color[1]), Light(a.color[2]), Light(a.color[3]))
    end
    Fade(a.edge, a.spark * 0.8)
    Fade(a.tipLight, a.spark)
    DrawSparks(a, now)
end
