-- CardReveal.lua: a new collector card (Cards.lua). It flies in face down above the screen middle,
-- trembles, flips with a flash, a sound and a burst of sparks in its tier colour, shows itself with rays behind it and
-- a light sweeping over it, then flies into the minimap button. Several wait for each other. It takes no clicks: it
-- stands where the bobber lands. A new star of a card only passes by: a line of icon, name and stars, the new one slams in.
-- It lives on the stage of Flight.lua, which runs it every frame and throws its sparks.
local _, fm = ...
local L, LF = fm.L, fm.LF
local Lerp, Clamp, BackOut = fm.motion.Lerp, fm.motion.Clamp, fm.motion.BackOut
local flight = fm.flight
local Smooth, ScaleOf, CenterOf, PlaceAt, ScreenFallback = flight.Smooth, flight.ScaleOf, flight.CenterOf, flight.PlaceAt, flight.ScreenFallback
local Round, Emit, IconOf, RAYS, DOT, WHITE = flight.Round, flight.Emit, flight.IconOf, flight.RAYS, flight.DOT, flight.WHITE
local cards = {}
fm.cardReveal = cards

local REVEAL_W, REVEAL_H, REVEAL_ICON = 150, 210, 72
local REVEAL_Y = 90              -- above the screen middle, clear of the catch lines over the cast bar
local REVEAL_DELAY = 0.5         -- after the catch, so its line shows first
local R_IN, R_CHARGE, R_FLIP = 0.45, 0.45, 0.34 -- flies in, trembles, flips
local R_TEXT, R_BANNER = 0.3, 0.4 -- then the texts fade in and the banner slams down
local R_OUT = 0.6                -- away into the minimap button
local SHINE_W = 34
-- per tier: seconds shown, sparks at the flip, ray size in card heights, sparks per second while shown, how often
-- the light sweeps (0 = once)
local REVEAL_TIER = {
    bronze = { hold = 2.6, burst = 50, rays = 2.0, shower = 0, sweep = 0, banner = "NEW CARD",
        sound = "UI_EPICLOOT_TOAST", soundID = 31578 },
    silver = { hold = 3.0, burst = 80, rays = 2.4, shower = 14, sweep = 0, banner = "SILVER CARD",
        sound = "UI_RAID_LOOT_TOAST_LESSER_ITEM_WON", soundID = 51402 },
    gold = { hold = 4.0, burst = 120, rays = 3.0, shower = 40, sweep = 1.6, banner = "GOLD CARD",
        sound = "UI_LEGENDARY_LOOT_TOAST", soundID = 63971 },
    -- the higher ones on top of that, each more than the one before: a longer, harder charge, a bigger card, white sparks between
    -- the coloured ones, rings of sparks after the flip, a wash of its colour over the whole screen, a bigger flash
    mithril = { hold = 4.4, burst = 150, rays = 3.3, shower = 60, sweep = 1.4, banner = "MITHRIL CARD",
        sound = "UI_LEGENDARY_LOOT_TOAST", soundID = 63971,
        charge = 0.6, shake = 1.3, size = 1.08, white = true, waves = 1, screen = 0.12, flashLen = 0.6, blast = 1.2 },
    thorium = { hold = 5.0, burst = 200, rays = 3.8, shower = 95, sweep = 1.1, banner = "THORIUM CARD",
        sound = "UI_LEGENDARY_LOOT_TOAST", soundID = 63971, waveSounds = { 54127 },
        charge = 0.75, shake = 1.7, size = 1.18, white = true, waves = 2, screen = 0.22, flashLen = 0.75, blast = 1.5 },
    arcanite = { hold = 6.0, burst = 260, rays = 4.4, shower = 140, sweep = 0.9, banner = "ARCANITE CARD",
        sound = "UI_LEGENDARY_LOOT_TOAST", soundID = 63971,
        boom = { 97301 }, waveSounds = { 54127, nil, 50111 }, -- sound kits layered on the flip and the rings (the ids of the game's SOUNDKIT; one the client lacks is silent)
        charge = 0.95, shake = 2.2, size = 1.3, white = true, waves = 3, screen = 0.35, flashLen = 0.9, blast = 1.8 },
}
local STAR, STAR_IN, STAR_SLAM, STAR_HOLD, STAR_OUT = 22, 0.25, 0.3, 1.5, 0.35 -- the size of a star; the line fades in, the new star slams in, it stands, leaves
local BACK_ICON = "Interface/Icons/Trade_Fishing"
local revealCard                 -- the card frame, made with the first one
local starLine                   -- the line of a new star
local reveal                     -- the one on screen: { id, tier, n, at, t0, flipped, landed, named }, a new star: { id, tier, star, at, t0, landed }
local reveals = {}               -- waiting ones

-- An atlas of the game where it has one, else a plain file.
local function Art(t, atlas, file)
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then t:SetAtlas(atlas) else t:SetTexture(file) end
end

-- Solid colour running from `a` to `b` (VERTICAL: bottom to top, HORIZONTAL: left to right); only `a` without gradients.
local function Gradient(t, dir, a, b)
    t:SetColorTexture(1, 1, 1, 1)
    if not (CreateColor and t.SetGradient and pcall(t.SetGradient, t, dir, CreateColor(unpack(a)), CreateColor(unpack(b)))) then
        t:SetColorTexture(unpack(a))
    end
end

local function MakeReveal()
    local stage = fm.FlightStage()
    local c = CreateFrame("Frame", nil, stage)
    c:SetSize(REVEAL_W, REVEAL_H)
    c:SetFrameLevel(stage:GetFrameLevel() + 20) -- under the sparks (above), over the catch lines
    c:Hide()
    local function Tex(layer, sub, file)
        local t = c:CreateTexture(nil, layer, nil, sub)
        if file then t:SetTexture(file) end
        return t
    end
    -- behind the card: a soft glow, two ray stars turning against each other, the starburst of the flip
    c.glow, c.rays, c.rays2, c.burst = Tex("BACKGROUND", -8), Tex("BACKGROUND", -7, RAYS), Tex("BACKGROUND", -6, RAYS), Tex("BACKGROUND", -5)
    Art(c.glow, "loottoast-glow", RAYS)
    Art(c.burst, "AftLevelup-WhiteStarBurst", RAYS)
    for _, t in ipairs({ c.glow, c.rays, c.rays2, c.burst }) do
        t:SetBlendMode("ADD")
        t:SetPoint("CENTER")
    end
    -- the card: edge in the tier colour, dark face, the icon in a frame of the tier colour
    c.edge = Tex("BACKGROUND", 0)
    c.edge:SetAllPoints()
    c.bg = Tex("BACKGROUND", 1)
    c.bg:SetPoint("TOPLEFT", 3, -3)
    c.bg:SetPoint("BOTTOMRIGHT", -3, 3)
    Gradient(c.bg, "VERTICAL", { 0.03, 0.03, 0.04, 0.97 }, { 0.17, 0.15, 0.13, 0.97 })
    c.line = Tex("BORDER", 0) -- a thin line between picture and text
    c.line:SetHeight(1)
    c.line:SetPoint("TOPLEFT", 14, -(REVEAL_ICON + 46))
    c.line:SetPoint("TOPRIGHT", -14, -(REVEAL_ICON + 46))
    c.plate = Tex("ARTWORK", 0)
    c.plate:SetSize(REVEAL_ICON + 6, REVEAL_ICON + 6)
    c.plate:SetPoint("TOP", 0, -24)
    c.icon = Tex("ARTWORK", 1)
    c.icon:SetPoint("TOPLEFT", c.plate, "TOPLEFT", 3, -3)
    c.icon:SetPoint("BOTTOMRIGHT", c.plate, "BOTTOMRIGHT", -3, 3)
    c.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    c.studs = {}
    for i, corner in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }) do
        local t = Tex("ARTWORK", 2, DOT)
        t:SetSize(7, 7)
        t:SetPoint("CENTER", c, corner, (i % 2 == 1) and 9 or -9, (i <= 2) and -9 or 9)
        c.studs[i] = Round(c, t)
    end
    c.tierText = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    c.tierText:SetPoint("TOP", 0, -(REVEAL_ICON + 32))
    c.name = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    c.name:SetPoint("TOP", 0, -(REVEAL_ICON + 56))
    c.name:SetSize(REVEAL_W - 20, 44)
    c.name:SetWordWrap(true)
    c.name:SetMaxLines(2)
    c.count = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.count:SetPoint("BOTTOM", 0, 14)
    c.front = { c.line, c.plate, c.icon, c.tierText, c.name, c.count }
    -- the back: darker, the fishing icon in the tier colour and a big question mark
    c.backBg = Tex("ARTWORK", 3)
    c.backBg:SetPoint("TOPLEFT", 3, -3)
    c.backBg:SetPoint("BOTTOMRIGHT", -3, 3)
    Gradient(c.backBg, "VERTICAL", { 0.02, 0.02, 0.03, 1 }, { 0.09, 0.08, 0.10, 1 })
    c.backIcon = Tex("ARTWORK", 4, BACK_ICON)
    c.backIcon:SetSize(64, 64)
    c.backIcon:SetPoint("CENTER", 0, 14)
    c.backIcon:SetDesaturated(true)
    c.mark = c:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    c.mark:SetPoint("CENTER", 0, -44)
    c.mark:SetText("?")
    c.back = { c.backBg, c.backIcon, c.mark }
    -- the light sweeping over the face, cut off at the edge (without clipping there is no sweep)
    c.clip = CreateFrame("Frame", nil, c)
    c.clip:SetPoint("TOPLEFT", 3, -3)
    c.clip:SetPoint("BOTTOMRIGHT", -3, 3)
    c.clip:SetFrameLevel(c:GetFrameLevel() + 1)
    if c.clip.SetClipsChildren then
        c.clip:SetClipsChildren(true)
        c.shineL, c.shineR = c.clip:CreateTexture(nil, "OVERLAY"), c.clip:CreateTexture(nil, "OVERLAY")
        for _, t in ipairs({ c.shineL, c.shineR }) do
            t:SetSize(SHINE_W / 2, REVEAL_H)
            t:SetBlendMode("ADD")
        end
        Gradient(c.shineL, "HORIZONTAL", { 1, 1, 1, 0 }, { 1, 1, 1, 0.55 })
        Gradient(c.shineR, "HORIZONTAL", { 1, 1, 1, 0.55 }, { 1, 1, 1, 0 })
    end
    -- the flash of the flip over everything, and the banner above the card
    c.screen = c:CreateTexture(nil, "BACKGROUND", nil, -8) -- over the whole screen, for the cards of the highest tier
    c.screen:SetPoint("TOPLEFT", UIParent, "TOPLEFT")
    c.screen:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT")
    c.screen:SetBlendMode("ADD")
    c.screen:SetAlpha(0)
    c.flash = c.clip:CreateTexture(nil, "OVERLAY", nil, 7)
    c.flash:SetAllPoints(c)
    c.flash:SetColorTexture(1, 1, 1, 1)
    c.flash:SetBlendMode("ADD")
    c.bannerF = CreateFrame("Frame", nil, c)
    c.bannerF:SetSize(1, 1)
    c.bannerF:SetFrameLevel(c:GetFrameLevel() + 2)
    c.banner = c.bannerF:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    c.banner:SetPoint("CENTER")
    c.banner:SetShadowOffset(2, -2)
    return c
end

-- Paints the card for `r` and turns it face down.
local function DressReveal(r)
    local c, col = revealCard, r.tier.color
    local look = REVEAL_TIER[r.tier.key]
    c.edge:SetColorTexture(col[1], col[2], col[3], 1)
    c.plate:SetColorTexture(col[1], col[2], col[3], 1)
    c.line:SetColorTexture(col[1], col[2], col[3], 0.6)
    for _, t in ipairs(c.studs) do t:SetVertexColor(col[1], col[2], col[3]) end
    for _, t in ipairs({ c.glow, c.rays, c.rays2, c.burst, c.backIcon }) do t:SetVertexColor(col[1], col[2], col[3]) end
    c.mark:SetTextColor(col[1], col[2], col[3])
    c.icon:SetTexture(IconOf(r.id))
    c.tierText:SetText(LF("%s card", L(r.tier.name)))
    c.tierText:SetTextColor(col[1], col[2], col[3])
    local name = fm.ItemName(r.id)
    c.name:SetText(name or L("A new fish"))
    r.named = name ~= nil
    c.count:SetText(r.n == 1 and L("First catch!") or LF("%d caught", r.n))
    c.banner:SetText(L(look.banner))
    c.banner:SetTextColor(col[1], col[2], col[3])
    c.flash:SetAlpha(0)
    c.burst:SetAlpha(0)
    c.screen:SetColorTexture(col[1], col[2], col[3], 1)
    c.screen:SetAlpha(0)
    r.wave = {}
end

local function ShowFace(front)
    local c = revealCard
    for _, t in ipairs(c.front) do t:SetShown(front) end
    for _, t in ipairs(c.back) do t:SetShown(not front) end
    c.bannerF:SetShown(front)
end

-- Where the card flies to at the end: the minimap button, else straight up.
local function RevealTarget(cx, cy)
    local button = _G.PylosFishingMapButton
    local x, y
    if button then x, y = CenterOf(button) end
    if x then return x, y, true end
    return cx, cy + 160, false
end

local function MakeStarLine()
    local f = CreateFrame("Frame", nil, fm.FlightStage())
    f:SetSize(1, STAR)
    f:SetFrameLevel(fm.FlightStage():GetFrameLevel() + 20)
    f.icon = Round(f, f:CreateTexture(nil, "ARTWORK"))
    f.icon:SetSize(30, 30)
    f.icon:SetPoint("BOTTOM", f, "TOP", 0, 24)
    f.name = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.name:SetPoint("BOTTOM", f, "TOP", 0, 4)
    f.name:SetShadowOffset(1, -1)
    f.stars = {}
    for i = 1, 3 do f.stars[i] = f:CreateTexture(nil, "OVERLAY") end
    f:Hide()
    return f
end

-- One frame of a new star; false when it is over.
local function StepStar(r, now)
    local t, f, col = now - r.t0, starLine, r.tier.color
    if t < 0 then return true end
    local slam, outAt = Clamp((t - STAR_IN) / STAR_SLAM), STAR_IN + STAR_SLAM + STAR_HOLD
    if t >= outAt + STAR_OUT then f:Hide() return false end
    local x, y = ScreenFallback(0, REVEAL_Y)
    local out = Clamp((t - outAt) / STAR_OUT)
    y = y + 18 * Smooth(out)
    local k = ScaleOf(f)
    PlaceAt(f, x / k, y / k)
    f:SetAlpha(Clamp(t / STAR_IN) * (1 - out))
    f.name:SetText(fm.ItemName(r.id) or L("A new fish")) -- the game may have the item only later
    for i, s in ipairs(f.stars) do
        local new = i == r.star
        local big = new and slam > 0 and Lerp(3, 1, BackOut(slam)) or 1
        fm.parts.Star(s, i < r.star or new and slam > 0)
        s:SetSize(STAR * big, STAR * 0.9 * big)
        s:SetPoint("CENTER", f, "CENTER", (i - 2) * (STAR + 4), 0)
        s:SetAlpha(new and slam > 0 and math.min(1, slam * 3) or 1)
    end
    if slam >= 0.5 and not r.landed then
        r.landed = true
        for i = 1, 8 + 8 * r.star do
            local a = math.random() * 2 * math.pi
            Emit(x + (r.star - 2) * (STAR + 4) * k, y, math.cos(a) * 110, math.sin(a) * 110 + 40, 40, i % 3 == 0 and WHITE or col)
        end
    end
    f:Show()
    return true
end

-- One frame of the running card; false once there is none left to show.
function cards.Step(now, dt)
    if not reveal then
        reveal = table.remove(reveals, 1)
        if not reveal then return false end
        reveal.t0 = math.max(now, reveal.at)
        if reveal.star then
            starLine = starLine or MakeStarLine()
            starLine.icon:SetTexture(IconOf(reveal.id))
            starLine.name:SetTextColor(unpack(reveal.tier.color))
        end
    end
    if reveal.star then
        if StepStar(reveal, now) then return true end
        reveal = nil
        if reveals[1] then reveals[1].at = math.max(reveals[1].at, now) end
        return #reveals > 0
    end
    if not reveal.wave then -- not dressed yet
        revealCard = revealCard or MakeReveal() -- here, so an error in it goes through the guard of the frame
        DressReveal(reveal)
        ShowFace(false)
    end
    local r, c = reveal, revealCard
    local look = REVEAL_TIER[r.tier.key]
    local col = r.tier.color
    local t = now - r.t0
    if t < 0 then c:Hide() return true end
    local charge = look.charge or R_CHARGE
    local flipAt = R_IN + charge
    local shownAt = flipAt + R_FLIP
    local outAt = shownAt + look.hold
    if t >= outAt + R_OUT then
        c:Hide()
        reveal = nil
        if reveals[1] then reveals[1].at = math.max(reveals[1].at, now) end
        return #reveals > 0
    end
    local cx, cy = ScreenFallback(0, REVEAL_Y)
    -- face up in the middle of the flip; outside the phases below, so a slow frame that jumps over it still turns it
    if t >= flipAt + R_FLIP / 2 and not r.flipped then
        r.flipped = true
        ShowFace(true)
        if PlaySound and fm.db.cardSound ~= false then
            pcall(PlaySound, (SOUNDKIT and SOUNDKIT[look.sound]) or look.soundID)
            for _, id in ipairs(look.boom or {}) do pcall(PlaySound, id) end
        end
        local k = ScaleOf(c)
        local hw, hh = REVEAL_W * k * 1.19 / 2, REVEAL_H * k * 1.19 / 2 -- its size in the middle of the flip
        for i = 1, look.burst do
            if i % 2 == 0 then -- from the middle, a fountain
                Emit(cx, cy, 0, 90, 420, look.white and i % 4 == 0 and WHITE or col)
            else -- from the edge, outwards
                local a = math.random() * 2 * math.pi
                local ex, ey = math.cos(a), math.sin(a)
                Emit(cx + ex * hw, cy + ey * hh, ex * 220, ey * 220 + 60, 120, look.white and i % 3 == 0 and WHITE or col)
            end
        end
    end
    for w = 1, look.waves or 0 do -- rings of sparks one after the other
        if t >= flipAt + R_FLIP / 2 + w * 0.22 and not r.wave[w] then
            r.wave[w] = true
            if PlaySound and fm.db.cardSound ~= false and look.waveSounds and look.waveSounds[w] then pcall(PlaySound, look.waveSounds[w]) end
            for i = 1, 70 do
                local a = i / 70 * 2 * math.pi
                Emit(cx, cy, math.cos(a) * (300 + w * 90), math.sin(a) * (300 + w * 90), 30, i % 2 == 0 and WHITE or col)
            end
        end
    end
    if not r.named then -- the game did not have the item yet
        local name = fm.ItemName(r.id)
        if name then c.name:SetText(name) r.named = true end
    end
    local x, y, s, alpha, width, text = cx, cy, 1, 1, 1, 0
    local rays, glow = 0, 0
    if t < R_IN then -- flies in from below, too big for a moment
        local e = t / R_IN
        s = Lerp(0.25, 1, BackOut(e))
        y = cy - 140 * (1 - Smooth(e))
        alpha = Clamp(e * 2.5)
        glow = 0.3 * e
    elseif t < flipAt then -- trembles harder and harder, the light behind it grows
        local e = (t - R_IN) / charge
        x = cx + math.sin(t * 75) * 3.5 * e * (look.shake or 1)
        y = cy + math.cos(t * 61) * 1.5 * e * (look.shake or 1)
        s = 1 + 0.07 * e
        rays, glow = 0.45 * e, 0.3 + 0.4 * e
    elseif t < shownAt then -- turns over: narrower, then wide again with the face up
        local e = (t - flipAt) / R_FLIP
        width = math.abs(math.cos(math.pi * e))
        s = 1.07 + 0.12 * math.sin(math.pi * e)
        rays, glow = 0.45 + 0.4 * e, 0.7 + 0.3 * e
    else -- shown: settles, floats, rays turn, texts and banner come in
        local e = t - shownAt
        s = Lerp(1.07, 1, Smooth(Clamp(e / 0.3)))
        y = cy + math.sin(e * 2.2) * 4
        text = Clamp(e / R_TEXT)
        rays = 0.85 + 0.15 * math.sin(e * 3)
        glow = 0.85 + 0.15 * math.sin(e * 2.3)
        if look.shower > 0 and math.random() < look.shower * dt then
            local k = ScaleOf(c)
            Emit(cx + (math.random() - 0.5) * REVEAL_W * k, y + (math.random() - 0.5) * REVEAL_H * k, 0, 50, 40, col)
        end
        if t >= outAt then -- shrinks into the minimap button
            local o = Smooth(Clamp((t - outAt) / R_OUT))
            local tx, ty, landed = RevealTarget(cx, cy)
            x, y = Lerp(cx, tx, o), Lerp(y, ty, o)
            s = Lerp(1, 0.12, o)
            alpha = landed and 1 - o * o * o or 1 - o
            text = text * (1 - o)
            rays, glow = rays * (1 - o), glow * (1 - o)
            if landed and o > 0.95 and not r.landed then
                r.landed = true
                for _ = 1, 14 do Emit(tx, ty, 0, 40, 110, col) end
            end
        end
    end
    -- the card itself
    c:SetScale(math.max(s * (look.size or 1), 0.05))
    local k = ScaleOf(c)
    PlaceAt(c, x / k, y / k)
    c:SetAlpha(alpha)
    c:SetWidth(REVEAL_W * math.max(width, 0.02))
    c.plate:SetWidth((REVEAL_ICON + 6) * width)
    c.backIcon:SetWidth(64 * width)
    local flipping = t >= flipAt and t < shownAt
    for _, f in ipairs({ c.line, c.tierText, c.name, c.count, c.mark }) do f:SetAlpha(flipping and 0 or (f == c.mark and 1 or text)) end
    -- the light behind it (it does not narrow with the flip)
    c.rays:SetSize(REVEAL_H * look.rays, REVEAL_H * look.rays)
    c.rays:SetRotation(t * 0.5)
    c.rays:SetAlpha(rays * 0.8)
    c.rays2:SetSize(REVEAL_H * look.rays * 0.8, REVEAL_H * look.rays * 0.8)
    c.rays2:SetRotation(-t * 0.8)
    c.rays2:SetAlpha(rays * 0.5)
    c.glow:SetSize(REVEAL_W * 2.2, REVEAL_H * 1.7)
    c.glow:SetAlpha(glow * 0.7)
    -- the flash of the flip, white over the card and a starburst behind it
    local f = t - (flipAt + R_FLIP / 2)
    local len = look.flashLen or 0.5
    if f >= 0 and f < len then
        local fade = 1 - f / len
        local size = REVEAL_H * (1 + 3 * f) * (look.blast or 1)
        c.flash:SetAlpha(fade * fade)
        c.burst:SetSize(size, size)
        c.burst:SetAlpha(fade)
        c.screen:SetAlpha((look.screen or 0) * fade * fade)
    else
        c.flash:SetAlpha(0)
        c.burst:SetAlpha(0)
        c.screen:SetAlpha(0)
    end
    -- the banner slams down from big
    if r.flipped then
        local e = Clamp((t - shownAt) / R_BANNER)
        local bs = Lerp(2.6, 1, BackOut(e))
        c.bannerF:SetScale(bs)
        c.bannerF:ClearAllPoints()
        c.bannerF:SetPoint("CENTER", c, "TOP", 0, 26 / bs)
        c.bannerF:SetAlpha(Clamp(e * 3) * (t >= outAt and text or 1))
    end
    -- the light sweeping over the face: once after the flip, at gold again and again
    if c.shineL then
        local e = t - shownAt - 0.15
        if look.sweep > 0 and e > 0 then e = e % look.sweep end
        local p = e / 0.7
        if p >= 0 and p <= 1 and t < outAt then
            local sx = Lerp(-SHINE_W, REVEAL_W + SHINE_W, Smooth(p))
            c.shineL:ClearAllPoints()
            c.shineL:SetPoint("TOPRIGHT", c.clip, "TOPLEFT", sx, 0)
            c.shineR:ClearAllPoints()
            c.shineR:SetPoint("TOPLEFT", c.clip, "TOPLEFT", sx, 0)
            c.shineL:Show()
            c.shineR:Show()
        else
            c.shineL:Hide()
            c.shineR:Hide()
        end
    end
    c:Show()
    return true
end

-- Shows the card of fish `id` reaching `tier` (an entry of fm.CARD_TIERS) with `n` caught.
function fm.RevealCard(id, tier, n)
    local stage = fm.FlightStage()
    if not stage then return end
    reveals[#reveals + 1] = { id = id, tier = tier, n = n, at = GetTime() + REVEAL_DELAY }
    stage:Show()
end

-- Shows that the card of fish `id` in `tier` got its star number `star`.
function fm.RevealStar(id, tier, star)
    local stage = fm.FlightStage()
    if not stage then return end
    reveals[#reveals + 1] = { id = id, tier = tier, star = star, at = GetTime() + REVEAL_DELAY }
    stage:Show()
end

-- after an error: nothing runs or waits any more
function cards.Reset()
    reveal, reveals = nil, {}
    if revealCard then revealCard:Hide() end
    if starLine then starLine:Hide() end
end
