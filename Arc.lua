-- A glowing crescent (MeterArcs.lua): two circles through the same two tips, the space between them filled with a strip of small
-- pictures. A place on it is told in parts, 0 is the lower tip, 1 the upper one. x and y are told from the character's middle.
-- What fills it is a liquid behind glass: clouds and threads of light drift up in it, its surface sways when it is moved, and
-- the more happens the livelier it is. A simple one is only a band of light. The pictures are drawn by tools/make_arcs.lua.

local _, fm = ...
local arc = {}
fm.arc = arc

local motion = fm.motion
local MEDIA = "Interface/AddOns/PylosFishing/Media/"
local HALO = 2                  -- so many pieces before the edge its light begins to fade
local N = 32                    -- pieces of a crescent
local FLOW = 16                 -- pieces of what drifts in it, they are set anew all the time
local DRIFT = {                 -- bottom to top; period: how long the picture is on the arc, speed: a second when all is calm
    { file = "arcclouds.tga", period = 170, speed = 5, blend = "BLEND" },
    { file = "arcveins.tga", period = 120, speed = 11, blend = "ADD" },
    { file = "arcveins.tga", period = 190, speed = 19, blend = "ADD", mirrored = true },
}
local LINE = 1.6                -- half the width of a thin line with its soft sides
local FADE = 0.3
local EMPTY = 0.34              -- how bright its ground is, to be seen at night too
local YELLOW = { 1, 0.82, 0.1 } -- where the key casts again

-- on the circle through both tips that reaches `depth` outwards from the line between them; `off` further out
local function Curve(a, depth, s, off)
    local radius = (a.height * a.height + depth * depth) / (2 * depth)
    local angle = (2 * s - 1) * math.asin(a.height / radius)
    local x = a.tip + depth - radius + (radius + off) * math.cos(angle)
    return a.right and x or -x, (radius + off) * math.sin(angle)
end

-- half the length of the band
function arc.Reach(a)
    local depth = a.depth - a.thick / 2
    local radius = (a.height * a.height + depth * depth) / (2 * depth)
    return radius * math.asin(a.height / radius)
end

-- on the line in the middle of the band, or `off` outwards from it
function arc.Point(a, s, off) return Curve(a, a.depth - a.thick / 2, s, off or 0) end

-- corner 1 and 2: where the piece begins, 3 and 4: where it ends, there at `s`; odd: the upper edge of the picture, outside
local function SetCorner(a, t, corner, s)
    local ends, outside = corner > 2, corner % 2 == 1
    local x, y
    if t.along then
        x, y = Curve(a, t.along, s, outside and t.pad or -t.pad)
    else
        local wide = t.pad * (1 - (a.simple and 0.75 or 1) * (2 * s - 1) ^ 2)
        x, y = Curve(a, outside and a.depth or a.depth - a.thick, s, outside and wide or -wide)
    end
    t:SetVertexOffset(corner, x - t.midX + (ends and -1 or 1), y - t.midY + (outside and -1 or 1))
end

-- `i` of `n` along the arc; `pad`: so much wider on both sides, less towards the tips. `along`: a line as wide as `pad` on both
-- sides everywhere, on the circle that reaches so far out.
local function Piece(a, parent, i, n, file, sublevel, blend, pad, along)
    local t = parent:CreateTexture(nil, "ARTWORK", nil, sublevel)
    t:SetTexture(MEDIA .. file, n > 1 and "REPEAT" or "CLAMP", "CLAMP")
    t:SetBlendMode(blend)
    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false); t:SetTexelSnappingBias(0) end
    t.pad, t.along, t.midX, t.midY = pad, along, arc.Point(a, (i - 0.5) / n)
    t:SetSize(2, 2)
    t:SetPoint("CENTER", a.f, "CENTER", t.midX, t.midY)
    for corner = 1, 4 do SetCorner(a, t, corner, (corner > 2 and i or i - 1) / n) end
    return t
end

-- A thin line fades towards the tips, over FADE of the arc on both sides: its picture gets clearer from left to right.
local function Line(a, parent, i, sublevel, blend, alpha, along)
    local t = Piece(a, parent, i, N, "arcline.tga", sublevel, blend, LINE, along)
    t:SetTexture(MEDIA .. "arcline.tga", "CLAMP", "CLAMP")
    local function Clear(s) return math.min(1, math.min(s, 1 - s) / FADE) end
    t:SetTexCoord(Clear((i - 1) / N), Clear(i / N), 0, 1)
    t:SetAlpha(alpha)
    return t
end

local function Glow(a, sublevel, size)
    local t = a.top:CreateTexture(nil, "OVERLAY", nil, sublevel)
    t:SetTexture(MEDIA .. "arcglow.tga")
    t:SetBlendMode("ADD")
    t:SetSize(size, size)
    t:SetAlpha(0)
    return t
end

-- what only the liquid has
local function Liquid(a, inset)
    a.length = 2 * arc.Reach(a)
    a.energy, a.sway, a.swing, a.rate = 0, 0, 0, 0
    for k, d in ipairs(DRIFT) do
        local layer = { at = math.random(), spec = d }
        for i = 1, FLOW do
            local t = Piece(a, d.blend == "ADD" and a.veins or a.f, i, FLOW, d.file, d.blend == "ADD" and k or 3, d.blend, inset)
            if d.blend == "BLEND" then t:SetAlpha((0.85 - 0.5 * i / FLOW) * (a.calm and 0.55 or 1)) end -- deeper below
            t:Hide()
            layer[i] = t
        end
        a.layers[k] = layer
    end
    if a.empty ~= "line" then
        for i = 1, N do
            Line(a, a.top, i, 2, "ADD", 0.36, a.depth - 0.5)
            Line(a, a.top, i, 2, "ADD", 0.18, a.depth - a.thick + 0.5)
        end
    end
    a.haloEnd = Piece(a, a.f, 1, 1, "arcsoftend.tga", 1, "ADD", 11)
    a.front, a.crest = Piece(a, a.top, 1, 1, "arcfront.tga", 0, "BLEND", inset), Piece(a, a.top, 1, 1, "arccrest.tga", 1, "ADD", inset)
    a.surface = { a.front, a.crest }
    for i = 1, 12 do a.drops[i] = Glow(a, 3, 5 + i % 3 * 2) end
end

-- spec: tip and height = where the upper tip is, depth = how far the outer edge reaches out from there, thick, right (else left),
-- drift = how many sparks (every other one inside of the liquid), simple: without the liquid;
-- empty = what the empty part is: "none" (only the glass), "line" (a thin one, no glass), else a band; calm: less goes on in the
-- liquid. The caller sets what Draw shows: fill, color, ground (color of the empty part, if another), zone (a part of what fills it
-- in yellow, the lower end or if high the upper one) with lit, flash, sheen (a place), alarm (how bright the empty part is), spark
-- (the light at its edge), sparks, all from 0 to 1.
function arc.New(parent, spec)
    local a, sparks = spec, spec.drift
    a.f = CreateFrame("Frame", nil, parent)
    a.f:SetSize(2, 2)
    a.fill, a.color, a.lit, a.flash, a.alarm, a.spark, a.sparks = 0, { 0.5, 0.5, 0.5 }, 0, 0, 0, 0, 0
    a.pieces, a.motes, a.drops, a.layers, a.drawn, a.flown = {}, {}, {}, {}, {}, {}
    a.top = a.f
    local inset = -0.07 * a.thick -- the liquid ends at the glass
    if not a.simple then
        a.veins, a.top = CreateFrame("Frame", nil, a.f), CreateFrame("Frame", nil, a.f) -- above it, one over the other
        a.veins:SetAllPoints(a.f)
        a.top:SetAllPoints(a.f)
        a.top:SetFrameLevel(a.f:GetFrameLevel() + 2)
    end
    for i = 1, N do
        a.pieces[i] = { track = a.empty == "line" and Line(a, a.f, i, 0, "BLEND", 0.85, a.depth - a.thick / 2)
            or Piece(a, a.f, i, N, "arcband.tga", 0, "BLEND", 1),
            halo = Piece(a, a.f, i, N, "arcsoft.tga", 1, "ADD", 11),
            body = Piece(a, a.f, i, N, a.simple and "arcband.tga" or "arcbody.tga", 2, "BLEND", a.simple and 1 or inset),
            core = Piece(a, a.f, i, N, "arcsoft.tga", 4, "ADD", a.simple and 0 or inset) }
        if a.empty ~= "line" then a.pieces[i].track:SetAlpha(a.empty == "none" and 0 or 0.72) end
        a.pieces[i].filled = { a.pieces[i].body, a.pieces[i].core }
    end
    if not a.simple then Liquid(a, inset) end
    a.edge, a.tipLight = Glow(a, 1, 44), Glow(a, 2, 16)
    a.tipLight:SetPoint("CENTER", a.edge, "CENTER", 0, 0)
    for i = 1, sparks do a.motes[i] = Glow(a, 0, (a.simple or i % 2 == 0) and 8 or 5) end
    return a
end

local function Light(v, much) return v + (1 - v) * (much or 0.7) end

local function Fade(t, alpha)
    if t.shown ~= alpha then t.shown = alpha; t:SetAlpha(alpha) end
end

-- how much of piece `i` of `n` is in the yellow part, 0 to 1
local function Early(a, i, n)
    if not a.zone or a.lit == 0 then return 0 end
    return a.lit * motion.Clamp(a.high and i - (1 - a.zone) * n or a.zone * n - i + 1)
end

-- Only what differs from the picture before is drawn. What is left of a lure changes a little all the time: it goes in fine steps.
local function DrawBand(a)
    local color, ground, was = a.color, a.ground or a.color, a.drawn
    local fill = math.floor(a.fill * N * 40 + 0.5) / 40 -- in pieces
    if was.fill == fill and was.r == color[1] and was.g == color[2] and was.b == color[3]
        and was.gr == ground[1] and was.gg == ground[2] and was.gb == ground[3] and was.zone == a.zone and was.high == a.high and was.lit == a.lit
        and was.flash == a.flash and was.alarm == a.alarm and was.sheen == a.sheen then return end
    was.fill, was.r, was.g, was.b = fill, color[1], color[2], color[3]
    was.gr, was.gg, was.gb = ground[1], ground[2], ground[3]
    was.zone, was.high, was.lit, was.flash, was.alarm, was.sheen = a.zone, a.high, a.lit, a.flash, a.alarm, a.sheen
    for i, p in ipairs(a.pieces) do
        local level = motion.Clamp(fill - i + 1)
        local early = Early(a, i, N)
        local sheen = a.sheen and math.max(0, 1 - math.abs(i / N - a.sheen) * 5) or 0
        local bright = level > 0 and math.min(1, a.flash + sheen) or 0
        local r, g, b = motion.Lerp(color[1], YELLOW[1], early), motion.Lerp(color[2], YELLOW[2], early), motion.Lerp(color[3], YELLOW[3], early)
        local tint = a.empty == "line" and 1 or EMPTY + 0.4 * a.alarm + 0.2 * a.flash * (1 - level) -- an almost empty arc still glows
        if p.tint ~= tint or p.gr ~= ground[1] or p.gg ~= ground[2] or p.gb ~= ground[3] then
            p.tint, p.gr, p.gg, p.gb = tint, ground[1], ground[2], ground[3]
            p.track:SetVertexColor(ground[1] * tint, ground[2] * tint, ground[3] * tint)
            if a.empty == "none" then p.track:SetAlpha(0.72 * a.alarm) end -- red has to be seen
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
        local glow = motion.Clamp(fill - (a.simple and 0 or HALO) - i + 1)
        if p.glow ~= glow and glow > 0 then
            SetCorner(a, p.halo, 3, (i - 1 + glow) / N)
            SetCorner(a, p.halo, 4, (i - 1 + glow) / N)
        end
        glow, p.glow = glow > 0 and 1 or 0, glow
        local here = level > 0 and 1 or 0
        if p.here ~= here or p.bright ~= bright or p.glows ~= glow then
            p.here, p.bright, p.glows = here, bright, glow
            p.halo:SetAlpha(glow * (0.4 + 0.5 * bright))
            p.body:SetAlpha(here * (a.simple and 0.88 or 0.92))
            p.core:SetAlpha(here * (a.simple and 0.3 + 0.6 * bright or 0.12 + 0.4 * bright))
        end
    end
end

-- How lively it is and how its surface sways, a spring that every change of its speed pushes.
local function Stir(a, dt)
    local moved = a.fill - (a.last or a.fill)
    a.last = a.fill
    if dt <= 0 then return end
    local rate = moved / dt
    a.swing = a.swing + (rate - a.rate) * 16
    a.rate = rate
    a.swing = math.max(-9, math.min(9, a.swing - (90 * a.sway + 4 * a.swing) * dt))
    a.sway = math.max(-1, math.min(1, a.sway + a.swing * dt))
    a.energy = a.energy * math.exp(-0.9 * dt) + math.min(0.3, 2.5 * math.abs(moved))
    if a.sheen then a.energy = 1 end
    a.energy = math.min(1, math.max(a.energy, 0.45 * a.spark))
end

-- What drifts in it. The picture stands still on the arc while the pieces are cut to the fill, so nothing is squeezed at the edge.
local function DrawFlow(a, dt)
    local fill, r, g, b = a.drawn.fill / N * FLOW, a.color[1], a.color[2], a.color[3]
    local was = a.flown
    local newColor = was.r ~= r or was.g ~= g or was.b ~= b or was.zone ~= a.zone or was.high ~= a.high or was.lit ~= a.lit
    was.r, was.g, was.b, was.zone, was.high, was.lit = r, g, b, a.zone, a.high, a.lit
    for _, layer in ipairs(a.layers) do
        local d = layer.spec
        layer.at = (layer.at + dt * d.speed * (1 + 3 * a.energy) / d.period) % 1
        local moved = math.abs(layer.at - (layer.drawn or 9)) * d.period >= 0.15 -- less than one can see
        if moved then layer.drawn = layer.at end
        local part = a.length / FLOW / d.period
        for i, t in ipairs(layer) do
            local level = motion.Clamp(fill - i + 1)
            local changed = t.level ~= level
            if changed then
                if level == 0 or not t.level or t.level == 0 then t:SetShown(level > 0) end
                t.level = level
                if level > 0 then
                    SetCorner(a, t, 3, (i - 1 + level) / FLOW)
                    SetCorner(a, t, 4, (i - 1 + level) / FLOW)
                end
            end
            if level > 0 and (changed or moved) then
                local u = (i - 1) * part - layer.drawn
                t:SetTexCoord(u, u + level * part, d.mirrored and 1 or 0, d.mirrored and 0 or 1)
            end
            if newColor then
                local early = Early(a, i, FLOW)
                local tr, tg, tb = motion.Lerp(r, YELLOW[1], early), motion.Lerp(g, YELLOW[2], early), motion.Lerp(b, YELLOW[3], early)
                if d.blend == "BLEND" then
                    t:SetVertexColor(tr * 0.12, tg * 0.12, tb * 0.12)
                else
                    t:SetVertexColor(Light(tr, 0.12), Light(tg, 0.12), Light(tb, 0.12))
                end
            end
        end
    end
    Fade(a.veins, a.fill > 0 and (0.38 + 0.27 * a.energy) * (a.calm and 0.6 or 1) or 0)
end

-- the surface: it leans as it sways
local function DrawFront(a, now)
    local fill = a.drawn.fill / N
    local on = fill > 0 and 1 or 0
    Fade(a.front, on)
    Fade(a.crest, on * (0.6 + 0.4 * a.energy))
    Fade(a.haloEnd, on * (0.4 + 0.5 * a.flash))
    if on == 0 then return end
    local early = Early(a, fill * N + 0.5, N)
    local r, g, b = motion.Lerp(a.color[1], YELLOW[1], early), motion.Lerp(a.color[2], YELLOW[2], early), motion.Lerp(a.color[3], YELLOW[3], early)
    if a.front.r ~= r or a.front.g ~= g or a.front.b ~= b then
        a.front.r, a.front.g, a.front.b = r, g, b
        a.front:SetVertexColor(r, g, b)
        a.crest:SetVertexColor(Light(r, 0.5), Light(g, 0.5), Light(b, 0.5))
        a.haloEnd:SetVertexColor(r, g, b)
    end
    local lean = a.thick * (0.15 * a.sway + 0.025 * math.sin(now * 2.3) + 0.015 * math.sin(now * 3.7))
    local below, above = fill - 0.65 * a.thick / a.length, 0.35 * a.thick / a.length
    if a.front.at == fill and math.abs(a.front.lean - lean) < 0.05 then return end
    if a.front.at ~= fill then
        for corner = 1, 4 do SetCorner(a, a.haloEnd, corner, motion.Clamp(fill + (corner > 2 and HALO or -HALO) / N)) end
    end
    a.front.at, a.front.lean = fill, lean
    for _, t in ipairs(a.surface) do
        SetCorner(a, t, 1, math.max(0, below))
        SetCorner(a, t, 2, math.max(0, below))
        SetCorner(a, t, 3, motion.Clamp(fill + above + lean / a.length))
        SetCorner(a, t, 4, motion.Clamp(fill + above - lean / a.length))
    end
end

-- something worked: drops fly off its upper end
local function DrawDrops(a, now)
    if a.sheen and not a.thrown then
        a.thrown = now
        for _, t in ipairs(a.drops) do
            t.x, t.y = arc.Point(a, a.fill * (1 - 0.35 * math.random() ^ 2), 0)
            t.goX, t.goY = (a.right and 1 or -1) * (10 + 45 * math.random()), 15 + 45 * math.random()
            t.life = 0.5 + 0.7 * math.random()
        end
    end
    if not a.thrown then return end
    for _, t in ipairs(a.drops) do
        local p = math.min(1, (now - a.thrown) / t.life)
        if p < 1 then t:SetPoint("CENTER", a.f, "CENTER", t.x + t.goX * motion.Out(p), t.y + t.goY * motion.Out(p) - 14 * p * p) end
        t:SetVertexColor(Light(a.color[1], 0.3), Light(a.color[2], 0.3), Light(a.color[3], 0.3))
        Fade(t, 1 - p)
    end
    if not a.sheen and now - a.thrown > 1.3 then a.thrown = nil end -- all have faded by now
end

-- each drifts outwards and up, or up inside, then begins at another place in the color the arc has by then
local function DrawSparks(a, now)
    local strength = a.fill > 0 and a.sparks or 0
    for i, t in ipairs(a.motes) do
        if strength > 0 then
            local turn = now * 0.55 + i * 0.37
            local life = turn % 1
            if t.turn ~= turn - life then
                t.turn, t.place = turn - life, 0.03 + 0.94 * math.random()
                local much = a.simple and 0.7 or 0.4
                t:SetVertexColor(Light(a.color[1], much), Light(a.color[2], much), Light(a.color[3], much))
            end
            if a.simple or i % 2 == 0 then
                local x, y = arc.Point(a, t.place * a.fill, 4 + 14 * life)
                t:SetPoint("CENTER", a.f, "CENTER", x, y + 8 * life)
            else
                t:SetPoint("CENTER", a.f, "CENTER", arc.Point(a, a.fill * (t.place + (1 - t.place) * 0.4 * life), a.thick * 0.25 * math.sin(7 * t.place + 3 * life)))
            end
            Fade(t, strength * (a.calm and 0.25 or 0.7) * math.sin(math.pi * life))
        else
            t.turn = nil
            Fade(t, 0)
        end
    end
end

function arc.Draw(a, now)
    DrawBand(a)
    if not a.simple then
        local dt = math.max(0, math.min(0.1, now - (a.now or now)))
        a.now = now
        Stir(a, dt)
        DrawFlow(a, dt)
        DrawFront(a, now)
        DrawDrops(a, now)
    end
    if a.spark > 0 then
        local x, y = arc.Point(a, a.fill)
        a.edge:SetPoint("CENTER", a.f, "CENTER", x, y)
        a.edge:SetVertexColor(Light(a.color[1]), Light(a.color[2]), Light(a.color[3]))
    end
    Fade(a.edge, a.spark * (a.simple and 0.8 or 0.5))
    Fade(a.tipLight, a.spark * (a.simple and 1 or 0.15))
    DrawSparks(a, now)
end
