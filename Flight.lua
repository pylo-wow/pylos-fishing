-- Effects that fly between the windows. A catch stands above the cast bar like a receipt, a line per kind and the total, then its icons fly to
-- their rows in the caught list. A fish that got away wriggles there and dives. A skill-up sends a light around the cast bar into the skill bar. Start and target are read every frame, so the
-- windows can be moved while it runs.

local _, fm = ...
local L, LF = fm.L, fm.LF

-- in units of the cast bar (see Scale), as wide as it is inside its frame
local WIDTH = 224                -- of a line and the total
local ICON_SIZE = 18
local CARD_H, CARD_GAP = 20, 1
local SUM_H = 20
local NAME_X = ICON_SIZE + 6
local FONT, SUM_FONT = 11, 14
local LANDED_SIZE = 14           -- in the list
-- at most `max` lines, one every `appear` seconds, `hold` seconds above the bar, `fly` seconds each on the way, one every `stagger` seconds
local CATCH_FX = { max = 5, appear = 0.06, hold = 2.8, fly = 0.45, stagger = 0.06 }
local OPENED_FX = { max = 6, appear = 0.06, hold = 2.2, fly = 0.45, stagger = 0.06 } -- what came out of a container
local POP = 0.18
local SHAKE, BURST_OUT = 0.4, 0.25 -- a container shakes, then bursts
local BOX_SIZE = 40
local COUNT = 0.3                -- the total counts up, then
local PUNCH, PUNCH_SIZE = 0.16, 0.3 -- it jumps: seconds, how much bigger
local FADE = 0.2                 -- the texts fade once the icon has left
local RAYS = "Interface/Cooldown/star4"
-- How much more than usual a line is worth (worth.Marks) decides how loud it is: rays = size in icons, sparks at the start, slam = how much too
-- big the icon comes in, hold = seconds longer, flash, shower = sparks per second while it stands, sound (each louder and longer than the one
-- before, measured from the files; by the whole catch, ShowItems).
local TIERS = {
    { rays = 0, sparks = 4, slam = 0, hold = 0 },
    { rays = 2, sparks = 16, slam = 0.3, hold = 0, sound = 31578 },
    { rays = 2.8, sparks = 40, slam = 0.8, hold = 0.8, flash = 3.5, gold = true, sound = 118238 },
    { rays = 3.8, sparks = 80, slam = 1.6, hold = 1.8, flash = 6, gold = true, shower = 45, sound = 63971 },
}
local QUALITY_TIER = { [2] = 2, [3] = 3, [4] = 4, [5] = 4 }
local GOLD, WHITE = { 1, 0.8, 0.2 }, { 1, 1, 1 }
local COLORS = { [0] = { 0.62, 0.62, 0.62 }, [1] = { 0.9, 0.82, 0.6 }, [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 },
    [4] = { 0.64, 0.21, 0.93 }, [5] = { 1, 0.5, 0 } }
local MAX_BATCHES, MAX_CARDS = 4, 16 -- on screen; past either the oldest leaves at once
local BATCH_GAP = 6
local DIM_STEP, DIM_MIN = 0.18, 0.55 -- each older catch fainter than the one below it, down to this
-- the share of the way to where it should be, per second
local LIFT_SPEED, DIM_SPEED = 14, 8
local ARC = 40                   -- how far a flight bulges upwards
local LAP = 1.1                  -- the light runs once around the cast bar
local LIGHT_FLY = 0.8            -- from the bar to the skill bar
local GLOW = 0.7                 -- the skill bar takes the light in
local CLOSE_IN = 0.5             -- without a skill bar: on the middle of the cast bar
local DOT = "Interface/Buttons/WHITE8x8" -- solid, so the balls stay sharp at any size
local CIRCLE = "Interface/CharacterFrame/TempPortraitAlphaMask"
local MAX_SPARKS = 180           -- at once
local EMIT = 110                 -- per second from the light
local BURST = 45                 -- sparks when it lands
local GRAVITY = 140              -- units per second squared
local ABOVE_BAR = 18              -- of the catch display over the cast bar
local MISS = { hold = 1.7, dive = 0.6, icon = 24, rise = 76, fall = 104, aside = 30 } -- seconds, units; rise - fall: down to the bar's edge
local WATER, RED = { 0.35, 0.7, 1 }, { 1, 0.35, 0.3 }
local FALLBACK = { 0, -140 }     -- from the screen center, without a cast bar

local stage                      -- shown only while something moves
local catches                    -- on it: everything of the catch display but its sparks (db.catchOpacity)
local icons, pool = {}, {}
local batch                      -- the newest catch, the one more items are added to: { cards, total, more, fx, lift, ... }
local batches = {}               -- every catch on screen, the oldest first
local spareSums = {}
local spareBoxes = {}
local above                      -- a frame over the cards for sparks and light
local base                       -- { x, y }: where the catches stand: top middle of the cast bar or beside its arcs, kept while the bar is hidden
local miss                       -- { f, at, splashed }: the line of the fish that got away
local light                      -- { t0, lap, fx, fy }
local head, glow                 -- its core and halo, the glow on the skill bar
local sparks, spare = {}, {}
local madeSparks = 0
local lastStep

---------------- Helpers

local function Smooth(e) return e * e * (3 - 2 * e) end
local Lerp, Clamp, BackOut = fm.motion.Lerp, fm.motion.Clamp, fm.motion.BackOut

-- UIParent units in one unit of `frame`
local function ScaleOf(frame) return frame:GetEffectiveScale() / UIParent:GetEffectiveScale() end

-- in UIParent coordinates; nil when hidden (no reliable position)
local function CenterOf(frame)
    if not frame:IsVisible() then return nil end
    local x, y = frame:GetCenter()
    if not x then return nil end
    local k = ScaleOf(frame)
    return x * k, y * k
end

local function Scale() return fm.CastScale() end

-- `region.k`: the scale its offsets count in
local function PlaceAt(region, x, y)
    local k = region.k or 1
    region:ClearAllPoints()
    region:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / k, y / k)
end

local function ScreenFallback(dx, dy)
    local ux, uy = UIParent:GetCenter()
    return ux + dx, uy + dy
end

---------------- Skill-up light

-- p from 0 to 1 clockwise from the top left corner
local function OnOutline(frame, p)
    local cx, cy = CenterOf(frame)
    if not cx then return nil end
    local k = ScaleOf(frame)
    local ax, ay = fm.castBar.Path(p) -- along the arcs
    if ax then return cx + ax * k, cy + ay * k end
    local w, h = frame:GetWidth() * k, frame:GetHeight() * k
    local d = math.max(0, math.min(1, p)) * 2 * (w + h)
    if d < w then return cx - w / 2 + d, cy + h / 2 end
    d = d - w
    if d < h then return cx + w / 2, cy + h / 2 - d end
    d = d - h
    if d < w then return cx + w / 2 - d, cy - h / 2 end
    return cx - w / 2, cy - h / 2 + (d - w)
end

-- a solid square cut by a mask: the game's soft glows look blurry when scaled
local function Round(parent, t)
    if parent.CreateMaskTexture then
        local m = parent:CreateMaskTexture()
        m:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        m:SetAllPoints(t)
        t:AddMaskTexture(m)
    end
    return t
end

local function Ball(sublayer)
    local t = above:CreateTexture(nil, "OVERLAY", nil, sublayer or 0)
    t:SetTexture(DOT)
    t:SetBlendMode("ADD")
    return Round(above, t)
end

local function NewSpark()
    if madeSparks >= MAX_SPARKS then return nil end
    madeSparks = madeSparks + 1
    return { t = Ball() }
end

local function Solid() return (fm.db.catchOpacity or 100) / 100 end

-- velocity vx, vy plus a random push of up to `spread`; solid: how clear, 1 without it
local function Emit(x, y, vx, vy, spread, color, solid)
    local s = table.remove(spare) or NewSpark()
    if not s then return end
    s.solid = solid or 1
    s.color = color -- a card's sparks cool to its tier colour instead of orange
    local a, v = math.random() * 2 * math.pi, spread * (0.3 + math.random() * 0.7)
    s.x, s.y = x, y
    s.vx, s.vy = vx + math.cos(a) * v, vy + math.sin(a) * v
    s.age, s.life = 0, 0.35 + math.random() * 0.55
    s.heat = math.random()
    s.size = 3 + math.random() * 4
    sparks[#sparks + 1] = s
end

local function StepSparks(dt)
    for i = #sparks, 1, -1 do
        local s = sparks[i]
        s.age = s.age + dt
        if s.age >= s.life then
            s.t:Hide()
            spare[#spare + 1] = table.remove(sparks, i)
        else
            s.vy = s.vy - GRAVITY * dt
            s.x, s.y = s.x + s.vx * dt, s.y + s.vy * dt
            local f = 1 - s.age / s.life -- 1 new .. 0 gone
            local size = s.size * (0.35 + 0.65 * f)
            s.t:SetSize(size, size)
            local c = s.color
            if c then
                s.t:SetVertexColor(Lerp(c[1], 1, f * f), Lerp(c[2], 1, f * f), Lerp(c[3], 1, f * f))
            else
                s.t:SetVertexColor(1, 0.55 + 0.45 * f, 0.15 + 0.6 * f * s.heat) -- white hot, then orange
            end
            s.t:SetAlpha(f * f * 1.2 * s.solid)
            PlaceAt(s.t, s.x, s.y)
            s.t:Show()
        end
    end
end

---------------- Catch cards (after the sparks: a card throws some)

local COINS = "coins" -- in place of an item id: the money out of a container, qty in copper
local function IconOf(id) return id == COINS and "Interface/Icons/INV_Misc_Coin_01" or fm.ItemIcon(id) or "Interface/Icons/INV_Misc_QuestionMark" end

-- above the cast bar, beside its arcs, without one the screen middle
local function Base()
    local meter = fm.castBar and fm.castBar.Frame()
    local cx, cy
    if meter then cx, cy = CenterOf(meter) end
    if cx then
        local k = ScaleOf(meter)
        local side, foot = fm.castBar.CatchSide()
        if side then
            local half = WIDTH / 2 * Scale()
            local x = cx + side * k + (side < 0 and -half or half)
            base = { math.min(UIParent:GetWidth() - half - 8, math.max(half + 8, x)), cy + foot * k } -- not past the edge of the screen
        else
            base = { cx, cy + meter:GetHeight() / 2 * k }
        end
    elseif not base then
        base = { ScreenFallback(FALLBACK[1], FALLBACK[2]) }
    end
    return base[1], base[2]
end

-- the older catches above the newer
local function Origin(b)
    local x, y = Base()
    return x, y + ABOVE_BAR + (b.lift or 0)
end

-- what the line of a lost fish takes under the catches
local function MissRoom() return miss and miss.at and (CARD_H + BATCH_GAP) * Scale() or 0 end

-- lines that have not left yet
local function Standing(b)
    local n = 0
    for _, c in ipairs(b.cards) do if not c.t0 then n = n + 1 end end
    return n
end

-- c.at: its height over the total, eased in Stack
local function Home(c)
    local x, y = Origin(c.batch)
    return x, y + (SUM_H + c.at + CARD_H / 2) * Scale()
end

-- outlined: it stands on the world
local function Text(parent, font, size)
    local fs = parent:CreateFontString(nil, "OVERLAY", font)
    local file = fs.GetFont and fs:GetFont()
    if file then fs:SetFont(file, size, "OUTLINE") end
    fs:SetShadowOffset(1, -1)
    fs:SetWordWrap(false)
    return fs
end

local function NewCard()
    local f = CreateFrame("Frame", nil, catches)
    f:SetSize(WIDTH, CARD_H)
    local body = CreateFrame("Frame", nil, f) -- the texts; they fade while the icon flies
    body:SetAllPoints()
    f.body = body

    local pic = CreateFrame("Frame", nil, f) -- the icon leaves the line and flies on its own
    pic:SetFrameLevel(body:GetFrameLevel() + 2)
    f.pic = pic
    f.rays = f:CreateTexture(nil, "BACKGROUND", nil, -1) -- of the line itself: under the texts of all lines
    f.rays:SetTexture(RAYS)
    f.rays:SetBlendMode("ADD")
    f.rays:SetPoint("CENTER", pic, "CENTER", 0, 0)
    f.flash = f:CreateTexture(nil, "BACKGROUND", nil, -2)
    f.flash:SetTexture(RAYS)
    f.flash:SetBlendMode("ADD")
    f.flash:SetPoint("CENTER", pic, "CENTER", 0, 0)
    f.rim = pic:CreateTexture(nil, "BORDER") -- a hair line in the quality color
    f.rim:SetColorTexture(1, 1, 1, 1)
    f.rim:SetPoint("TOPLEFT", pic, "TOPLEFT", -1, 1)
    f.rim:SetPoint("BOTTOMRIGHT", pic, "BOTTOMRIGHT", 1, -1)
    f.icon = pic:CreateTexture(nil, "ARTWORK")
    f.icon:SetAllPoints()
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.worth = Text(body, "GameFontHighlight", FONT)
    f.worth:SetPoint("RIGHT", body, "RIGHT", 0, 0)
    f.worth:SetJustifyH("RIGHT")
    f.name = Text(body, "GameFontHighlight", FONT)
    f.name:SetPoint("LEFT", body, "LEFT", NAME_X, 0)
    f.name:SetPoint("RIGHT", f.worth, "LEFT", -8, 0) -- a long one ends in dots, the value is always whole
    f.name:SetJustifyH("LEFT")
    return f
end

-- the list counts it from now on; c.waits = how many it does not yet, nil for what is not from a catch of the session
local function Release(c)
    if not c.waits then return end
    fm.LandCatchRow(c.id, c.opened and 0 or c.waits)
    c.waits = nil
end

-- again when more of the kind arrives, or the game has the name at last
local function Describe(c)
    local f = c.f
    local coins = c.id == COINS
    local name = coins and L("Coins") or fm.ItemName(c.id)
    c.named = name ~= nil
    f.name:SetText((c.qty > 1 and not coins and c.qty .. "x " or "") .. (name or ""))
    local value = coins and c.qty or c.price -- of one, the total adds up
    if value >= 10000 then value = value - value % 100 end -- no copper from a gold on: room for the name
    f.worth:SetText(c.price > 0 and fm.Money(value) or L("no price"))
    if c.price > 0 then f.worth:SetTextColor(1, 1, 1) else f.worth:SetTextColor(0.6, 0.6, 0.6) end
end

-- marks = where the second, third and fourth step begin
local function TierOf(quality, value, marks)
    local tier = QUALITY_TIER[quality] or 1
    for i, from in ipairs(marks) do
        if i + 1 > tier and value >= from then tier = i + 1 end
    end
    return tier
end

-- It can go up when more of the kind arrives: then it bursts again.
local function Rank(c)
    local tier = TierOf(c.quality, c.price * c.qty, c.batch.marks)
    if c.tier and tier > c.tier then c.sparked = false end
    c.tier = tier
    local color = TIERS[tier].gold and GOLD or COLORS[c.quality] or COLORS[1]
    c.f.rays:SetVertexColor(color[1], color[2], color[3])
    c.f.flash:SetVertexColor(color[1], color[2], color[3])
end

local function NewSum()
    local s = CreateFrame("Frame", nil, catches)
    s:SetSize(WIDTH, SUM_H)
    s.rule = s:CreateTexture(nil, "ARTWORK")
    s.rule:SetColorTexture(1, 0.82, 0.3, 0.6)
    s.rule:SetPoint("TOPLEFT", 0, 0)
    s.rule:SetSize(WIDTH, 1)
    s.text = Text(s, "GameFontNormal", FONT)
    s.text:SetPoint("LEFT", s, "LEFT", NAME_X, -1)
    s.big = CreateFrame("Frame", nil, s) -- from its right edge
    s.big:SetSize(1, SUM_H)
    s.big:SetPoint("RIGHT", s, "RIGHT", 0, 0)
    s.value = Text(s.big, "GameFontNormalLarge", SUM_FONT)
    s.value:SetPoint("RIGHT", s.big, "RIGHT", 0, -1)
    s.value:SetJustifyH("RIGHT")
    return s
end

local function TakeBox()
    local box = table.remove(spareBoxes)
    if not box then
        box = CreateFrame("Frame", nil, catches)
        box:SetSize(1, 1)
        box.rays = box:CreateTexture(nil, "BACKGROUND")
        box.flash = box:CreateTexture(nil, "OVERLAY")
        box.art = box:CreateTexture(nil, "ARTWORK")
        for _, t in ipairs({ box.rays, box.flash }) do
            t:SetTexture(RAYS)
            t:SetBlendMode("ADD")
            t:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
        end
        for _, t in ipairs({ box.rays, box.flash, box.art }) do t:SetPoint("CENTER", box, "CENTER", 0, 0) end
        box.art:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    return box
end

local function DropBatch(b)
    if b.sum then b.sum:Hide(); spareSums[#spareSums + 1] = b.sum; b.sum = nil end
    if b.boxF then b.boxF:Hide(); spareBoxes[#spareBoxes + 1] = b.boxF; b.boxF = nil end
    for i = #batches, 1, -1 do
        if batches[i] == b then table.remove(batches, i) end
    end
    if batch == b then batch = nil end
end

local function PriceOf(item)
    if item.id == COINS then return 1 end
    if fm.boxes.Is(item.id) then return fm.worth.PerOpening(item.id) or 0 end -- its vendor price is no value
    return fm.worth.Of(item.id) or 0
end

local function QualityOf(id) return id ~= COINS and fm.ItemQuality and fm.ItemQuality(id) or 1 end

local function NewEntry(b, item, now, appear)
    local f = table.remove(pool) or NewCard()
    local c = { f = f, id = item.id, qty = item.qty, price = PriceOf(item),
        batch = b, born = now + appear }
    b.live = (b.live or 0) + 1
    local quality = QualityOf(item.id)
    c.quality = quality
    local color = COLORS[quality] or COLORS[1]
    f.rim:SetVertexColor(color[1], color[2], color[3])
    local text = quality == 1 and WHITE or color
    f.k = Scale()
    f.pic.k = f.k
    f:SetScale(f.k)
    f.name:SetTextColor(text[1], text[2], text[3])
    f.icon:SetTexture(IconOf(item.id))
    f.body:SetAlpha(1)
    f.pic:ClearAllPoints()
    f.pic:SetPoint("CENTER", f, "LEFT", ICON_SIZE / 2, 0)
    f.pic:SetSize(ICON_SIZE, ICON_SIZE)
    f.pic:SetAlpha(1)
    f.rays:Show()
    f:SetAlpha(0)
    f:Show()
    Describe(c)
    Rank(c)
    b.cards[#b.cards + 1] = c
    icons[#icons + 1] = c
    return c
end

-- the middle of the lines it will leave
local function BoxHome(b)
    local x, y = Origin(b)
    return x, y + (SUM_H + #b.cards * (CARD_H + CARD_GAP) / 2) * Scale()
end

-- rattles harder and harder, then goes off
local function StepBox(b, now)
    local box = b.boxF
    local age = b.box and now - b.boxBorn
    if not box then return end
    if not age or age >= SHAKE + BURST_OUT then box:Hide() return end
    local x, y = BoxHome(b)
    if age < SHAKE then
        local e = age / SHAKE -- 0..1: how wound up it is
        local size = BOX_SIZE * (0.5 + 0.6 * BackOut(Clamp(e * 2.5)) + 0.25 * e * e)
        box.art:SetSize(size, size)
        box.art:SetRotation(math.sin(age * 55) * 0.35 * e)
        box.art:SetAlpha(1)
        box.rays:SetSize(size * (1.5 + 2 * e), size * (1.5 + 2 * e))
        box.rays:SetRotation(age * (2 + 6 * e))
        box.rays:SetAlpha(e)
        box.flash:SetAlpha(0)
        PlaceAt(box, x + math.sin(age * 90) * 3 * e, y)
    else
        local e = (age - SHAKE) / BURST_OUT
        if not b.burst then
            b.burst = true
            for _ = 1, 70 do Emit(x, y, 0, 40, 220, nil, Solid()) end
        end
        local size = BOX_SIZE * (1.35 + e)
        box.art:SetSize(size, size)
        box.art:SetRotation(0)
        box.art:SetAlpha(1 - e)
        box.rays:SetAlpha(1 - e)
        box.flash:SetSize(BOX_SIZE * (2 + 6 * e), BOX_SIZE * (2 + 6 * e))
        box.flash:SetRotation(-age * 4)
        box.flash:SetAlpha(1 - e)
        PlaceAt(box, x, y)
    end
    box:Show()
end

-- The newest total is always at the same place, an older receipt slides up as a whole. A total fades with its last line.
local function StepSum(b, now)
    if now < b.born then return end
    if Standing(b) == 0 then b.sumGone = b.sumGone or now end
    local left = b.sumGone and 1 - (now - b.sumGone) / FADE or 1
    if left <= 0 then
        if b.sum then b.sum:Hide(); spareSums[#spareSums + 1] = b.sum; b.sum = nil end
        return
    end
    b.sum = b.sum or table.remove(spareSums) or NewSum()
    local sum = b.sum
    local x, y = Origin(b)
    sum.k = Scale()
    sum:SetScale(sum.k)
    PlaceAt(sum, x, y + SUM_H / 2 * sum.k)
    local e = Clamp((now - b.countAt) / COUNT)
    b.shown = b.countFrom + (b.total - b.countFrom) * (1 - (1 - e) * (1 - e)) -- fast, then slower
    sum.text:SetText(L("Total") .. (b.more > 0 and " |cff999999" .. LF("+%d more", b.more) .. "|r" or ""))
    sum.value:SetText(b.total > 0 and fm.Money(b.shown) or "-")
    local punch = (now - b.countAt - COUNT) / PUNCH
    sum.big:SetScale(b.total > 0 and punch > 0 and punch < 1 and 1 + PUNCH_SIZE * (1 - punch) * (1 - punch) or 1)
    sum:SetAlpha(left * b.dim)
    sum:Show()
end

-- false when it is done
local function StepCard(c, now)
    local f = c.f
    if not c.t0 then
        if now < c.born then f:SetAlpha(0) return true end
        local age = now - c.born
        local e = Clamp(age / POP)
        if f.k ~= Scale() then f.k = Scale(); f.pic.k = f.k; f:SetScale(f.k) end
        local x, y = Home(c)
        c.iconX = x - (WIDTH - ICON_SIZE) / 2 * f.k
        if not c.named then Describe(c) end
        local px, py = x, y - 8 * (1 - e) * (1 - e)
        if c.batch.box then -- out of the container, a bit past its place and back
            local bx, by = BoxHome(c.batch)
            local s = BackOut(e)
            px, py = Lerp(bx, x, s), Lerp(by, y, s)
        end
        PlaceAt(f, px, py)
        f:SetAlpha(Clamp(age / (POP * 0.5)) * c.batch.dim)
        local t = TIERS[c.tier]
        local since = now - (c.popAt or c.born)
        local slam = 1 - Clamp(since / POP)
        local size = ICON_SIZE * (0.4 + 0.6 * BackOut(Clamp(since / POP))) * (1 + t.slam * slam * slam)
        if c.tier >= 3 then size = size * (1 + 0.08 * math.sin(age * 9)) end -- it keeps beating
        f.pic:SetSize(size, size)
        local rays = ICON_SIZE * t.rays
        f.rays:SetSize(rays, rays)
        f.rays:SetRotation(age * (c.tier >= 3 and 2 or 1.2))
        f.rays:SetAlpha(t.rays == 0 and 0 or c.tier >= 3 and 1 or 1 - 0.6 * Clamp(age / 1.2))
        local burst = Clamp(since / 0.45) -- the flash grows out and is gone
        local flash = ICON_SIZE * (1 + (t.flash or 0) * burst)
        f.flash:SetSize(flash, flash)
        f.flash:SetRotation(-age * 3)
        f.flash:SetAlpha(t.flash and 1 - burst or 0)
        if t.shower then
            c.emit = (c.emit or 0) + t.shower * math.min(now - (c.last or now), 0.05)
            for _ = 1, math.floor(c.emit) do Emit(c.iconX, y, 0, 50, 110, nil, Solid()) end
            c.emit, c.last = c.emit % 1, now
        end
        if not c.sparked then
            c.sparked = true
            for _ = 1, t.sparks do Emit(c.iconX, y, 0, 30, 60 + 30 * c.tier, nil, Solid()) end
        end
        local b = c.batch -- one sound per catch, again only when more joins and makes it a higher step
        if b.step > (b.rang or 1) then
            b.rang = b.step
            if fm.db.catchSound ~= false and PlaySound then pcall(PlaySound, TIERS[b.step].sound) end
        end
        if now < c.leaveAt then return true end
        c.t0 = now
        c.fromX, c.fromY = c.iconX, y
        c.batch.gone = true
        f:SetAlpha(1) -- it may leave before it was fully there
        f.rays:Hide()
        f.flash:SetAlpha(0)
        c.opened = c.waits and fm.OpenCatchRow(c.id, c.waits) -- a new kind needs its row to fly to
    end
    f.body:SetAlpha(c.batch.dim * (1 - Clamp((now - c.t0) / FADE))) -- an older one does not light up first
    local e = (now - c.t0) / c.batch.fx.fly
    if e >= 0.75 then Release(c) end -- the list takes it in as the icon arrives
    if e >= 1 then return false end
    local tx, ty
    if fm.CaughtTarget then tx, ty = fm.CaughtTarget(c.id) end
    if not tx then -- no window to land in: the icon fades where it is
        Release(c)
        PlaceAt(f.pic, c.fromX, c.fromY)
        f.pic:SetAlpha(1 - e)
        return true
    end
    local s = Smooth(e)
    PlaceAt(f.pic, Lerp(c.fromX, tx, s), Lerp(c.fromY, ty, s) + math.sin(math.pi * e) * ARC)
    local size = Lerp(ICON_SIZE, LANDED_SIZE, s)
    f.pic:SetSize(size, size)
    f.pic:SetAlpha(e > 0.85 and (1 - e) / 0.15 or 1)
    return true
end

-- containers, then the rarest and most valuable; `list`: items or cards
local function Sort(list, marks)
    local rank = {}
    for i, item in ipairs(list) do
        local value = PriceOf(item) * item.qty
        rank[item] = { fm.boxes and fm.boxes.Is(item.id) and 9 or TierOf(QualityOf(item.id), value, marks), value, -i }
    end
    table.sort(list, function(p, q)
        p, q = rank[p], rank[q]
        for i = 1, 3 do if p[i] ~= q[i] then return p[i] > q[i] end end
        return false
    end)
end

-- the same item can sit in two loot slots
local function Merge(items, marks)
    local list, at = {}, {}
    for _, item in ipairs(items) do
        local i = at[item.id]
        if i then
            list[i].qty = list[i].qty + item.qty
        else
            list[#list + 1] = { id = item.id, qty = item.qty }
            at[item.id] = #list
        end
    end
    Sort(list, marks)
    return list
end

-- the oldest catches leave sooner
local function MakeRoom(now)
    local live, cards = 0, 0
    for i = #batches, 1, -1 do
        local b = batches[i]
        if not b.forced then
            live, cards = live + 1, cards + #b.cards + 1 -- and its total
            if live > MAX_BATCHES or cards > MAX_CARDS then
                b.forced = true
                for _, c in ipairs(b.cards) do c.leaveAt = math.min(c.leaveAt, now); c.born = math.min(c.born, now) end
            end
        end
    end
end

-- items = { { id, qty }, ... }; fx: the timing; append: they belong to the catch still on screen
local function ShowItems(items, fx, session, append, boxID, opening)
    if not fm.db.catchEffects then return end
    local now = GetTime()
    local b = append and batch
    if b and (b.gone or b.box) then b = nil end
    for _, other in ipairs(opening and batches or {}) do -- its coins or items are there already
        if other.opening == opening and not other.gone then b = other end
    end
    if not b then
        -- older catches slide up; they do not end when a new one comes
        b = { cards = {}, total = 0, more = 0, fx = fx, marks = fx.marks or fm.worth.Marks((fm.Whereabouts()), boxID), rang = fx.rang, born = now, countAt = now, countFrom = 0, shown = 0, lift = MissRoom(), live = 0, dim = 1 }
        batch = b
        batches[#batches + 1] = b
        if boxID then -- the lines and the total wait until the container goes off
            b.box, b.boxBorn, b.born, b.countAt, b.opening = boxID, now, now + SHAKE, now + SHAKE, opening
            b.boxF = TakeBox()
            b.boxF.art:SetTexture(IconOf(boxID))
        end
    else
        b.countFrom, b.countAt = b.shown, math.max(now, b.born)
    end
    local added = 0
    for _, item in ipairs(Merge(items, b.marks)) do
        local c
        for _, card in ipairs(b.cards) do if card.id == item.id then c = card end end
        if c then
            c.qty = c.qty + item.qty
            c.popAt = now
            Describe(c)
            Rank(c)
            b.total = b.total + c.price * item.qty
        elseif #b.cards < b.fx.max then
            c = NewEntry(b, item, now, math.max(0, b.born - now) + added * b.fx.appear)
            added = added + 1
            b.total = b.total + c.price * item.qty
        else -- no room for a card: it still counts in the total
            b.more = b.more + 1
            b.total = b.total + PriceOf(item) * item.qty
        end
        if c and session then
            c.waits = (c.waits or 0) + item.qty
            fm.WaitCatchRow(item.id, item.qty)
        end
    end
    Sort(b.cards, b.marks) -- more of the same window may be worth more
    -- by the whole catch, of a container by its best line; never less than the best item
    b.step = TierOf(1, b.box and 0 or b.total, b.marks)
    for _, c in ipairs(b.cards) do b.step = math.max(b.step, c.tier) end
    for i, c in ipairs(b.cards) do c.at = c.at or (#b.cards - i) * (CARD_H + CARD_GAP) end
    local hold = b.fx.hold
    for _, c in ipairs(b.cards) do hold = math.max(hold, b.fx.hold + TIERS[c.tier].hold) end -- a treasure stays longer
    if b.box then hold = hold + SHAKE end
    for slot, c in ipairs(b.cards) do c.leaveAt = now + hold + (slot - 1) * b.fx.stagger end
    MakeRoom(now)
    stage:Show()
end

-- It wriggles in jerks, leaps and dives behind the cast bar.
local function StepMiss(now)
    if not (miss and miss.at) then return end
    local f, age = miss.f, now - miss.at
    local e = Clamp((age - MISS.hold) / MISS.dive)
    local x, y = Base()
    f.k = Scale()
    f.pic.k = f.k
    y = y + (ABOVE_BAR + CARD_H / 2) * f.k
    local fishX = x + (MISS.aside * e - (WIDTH - ICON_SIZE) / 2) * f.k
    if e >= 0.9 and not miss.splashed then
        miss.splashed = true
        for _ = 1, 30 do Emit(fishX, y - (ABOVE_BAR + CARD_H / 2) * f.k, 0, 70, 60, WATER, Solid()) end
    end
    if e >= 1 then miss.at = nil; f:Hide() return end
    f:SetScale(f.k)
    PlaceAt(f, x, y)
    f:SetAlpha(Clamp(age / POP))
    f.body:SetAlpha(1 - e)
    local size = MISS.icon * BackOut(Clamp(age / POP))
    f.pic:SetSize(size, size)
    f.pic:SetAlpha(Clamp((1 - e) / 0.15))
    f.icon:SetRotation(e > 0 and -2.2 * e or math.sin(age * 24) * 0.35 * math.abs(math.sin(age * 3)))
    PlaceAt(f.pic, fishX, y + (MISS.rise * e - MISS.fall * e * e) * f.k)
    f:Show()
end

local function ShowMiss(title, why)
    if not fm.db.catchEffects then return end
    if not miss then
        miss = { f = NewCard() }
        local f = miss.f
        f.rays:Hide(); f.flash:Hide(); f.rim:Hide()
        f.icon:SetTexture("Interface/Icons/INV_Misc_Fish_02")
        f.name:SetTextColor(RED[1], RED[2], RED[3])
        f.worth:SetTextColor(0.6, 0.6, 0.6)
    end
    miss.f.name:SetText(L(title))
    miss.f.worth:SetText(why and L(why) or "")
    miss.at, miss.splashed = GetTime(), nil
    stage:Show()
end

local function DrawHead(x, y, el, strength)
    local pulse = 1 + 0.2 * math.sin(el * 30)
    head.core:SetSize(9 * strength, 9 * strength)
    head.halo:SetSize(24 * strength * pulse, 24 * strength * pulse)
    head.halo:SetAlpha(0.3 * strength)
    PlaceAt(head.core, x, y)
    PlaceAt(head.halo, x, y)
    head.core:Show()
    head.halo:Show()
end

local function HideHead()
    head.core:Hide()
    head.halo:Hide()
    glow:Hide()
end

local function EndLight()
    light = nil
    HideHead()
end

-- the skill marker of the bar when there is one: x, y and the bar
local function LightTarget()
    local bar = fm.SkillBarTarget and fm.SkillBarTarget()
    if not bar then return nil end
    local mark = bar.mark
    local x, y = CenterOf((mark and mark:IsShown()) and mark or bar)
    if x then return x, y, bar end
end

-- `el` seconds into the effect; false when it is over
local function StepLight(el, dt)
    local meter = light.lap > 0 and fm.castBar and fm.castBar.Frame()
    local fx, fy
    if meter then fx, fy = OnOutline(meter, 1) end -- the flight starts where the lap ends
    if fx then light.fx, light.fy = fx, fy end
    local tx, ty, bar = LightTarget()
    local toSkillBar, flyTime = tx ~= nil, LIGHT_FLY
    if not toSkillBar then -- nothing to fly to: it ends in the cast bar
        flyTime = CLOSE_IN
        if meter then tx, ty = CenterOf(meter) end
        if not tx then tx, ty = light.fx, light.fy end
        bar = meter and not fm.castBar.Path(1) and meter or nil -- the arcs have no edge to glow
    end
    local landed = light.lap + flyTime
    local over = landed + GLOW
    if el >= over then return false end
    local g = math.max(0, (el - landed) / (over - landed)) -- 0..1 once the light has arrived
    local x, y
    if el < light.lap and meter then
        x, y = OnOutline(meter, el / light.lap)
    else
        local e = Smooth(math.min(1, math.max(0, (el - light.lap) / flyTime)))
        x, y = Lerp(light.fx, tx, e), Lerp(light.fy, ty, e) + (toSkillBar and math.sin(math.pi * e) * ARC or 0)
    end
    x, y = x or light.fx, y or light.fy
    local vx, vy = light.x and (x - light.x) / math.max(dt, 0.001) or 0, light.y and (y - light.y) / math.max(dt, 0.001) or 0
    light.x, light.y = x, y
    if el < landed then
        light.emit = light.emit + EMIT * dt
        for _ = 1, math.min(6, math.floor(light.emit)) do Emit(x, y, vx * 0.15, vy * 0.15, 55) end
        light.emit = light.emit % 1
    elseif not light.burst then
        light.burst = true
        for _ = 1, BURST do Emit(x, y, 0, 40, 190) end
    end
    DrawHead(x, y, el, 1 - g)
    if bar and g > 0 then
        glow:ClearAllPoints()
        glow:SetPoint("TOPLEFT", bar, "TOPLEFT", -3, 3)
        glow:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 3, -3)
        glow:SetAlpha(0.5 * (1 - g))
        glow:Show()
    else
        glow:Hide()
    end
    return true
end

local function StartLight()
    if not fm.db.catchEffects then return end
    local meter = fm.castBar and fm.castBar.Frame()
    local fx, fy
    if meter then fx, fy = OnOutline(meter, 1) end
    light = { t0 = GetTime(), lap = fx and LAP or 0, emit = 0 }
    if not fx then fx, fy = ScreenFallback(0, -160) end
    light.fx, light.fy = fx, fy
    stage:Show()
end

---------------- The frame

-- Every older catch slides to its place and is a little fainter.
local function Stack(dt)
    local up, rank = MissRoom(), 0
    for i = #batches, 1, -1 do
        local b = batches[i]
        b.lift = b.lift + (up - b.lift) * math.min(1, dt * LIFT_SPEED)
        b.dim = b.dim + (math.max(DIM_MIN, 1 - DIM_STEP * rank) - b.dim) * math.min(1, dt * DIM_SPEED)
        for k, c in ipairs(b.cards) do
            c.at = c.at + ((#b.cards - k) * (CARD_H + CARD_GAP) - c.at) * math.min(1, dt * LIFT_SPEED)
        end
        local n = Standing(b)
        if n > 0 then up = up + (SUM_H + n * (CARD_H + CARD_GAP) + BATCH_GAP) * Scale() end
        rank = rank + 1
    end
end

local function Step()
    local now = GetTime()
    local dt = math.min(now - (lastStep or now), 0.05)
    for i = #icons, 1, -1 do
        if not StepCard(icons[i], now) then
            local c = icons[i]
            Release(c)
            c.f:Hide()
            pool[#pool + 1] = c.f
            table.remove(icons, i)
            c.batch.live = c.batch.live - 1
        end
    end
    for i = #batches, 1, -1 do
        local b = batches[i]
        if b.live <= 0 and not (b.box and now - b.boxBorn < SHAKE + BURST_OUT) then
            DropBatch(b)
        else
            StepBox(b, now)
            StepSum(b, now)
        end
    end
    StepMiss(now)
    Stack(dt)
    lastStep = now
    if light and not StepLight(now - light.t0, dt) then EndLight() end
    local revealing = fm.cardReveal.Step(now, dt) -- before the sparks, its burst moves at once
    StepSparks(dt)
    if #icons == 0 and #batches == 0 and not (miss and miss.at) and not light and #sparks == 0 and not revealing then stage:Hide() lastStep = nil end
end

-- nil before the login
function fm.FlightStage() return stage end

-- for CardReveal.lua
fm.flight = { Smooth = Smooth, ScaleOf = ScaleOf, CenterOf = CenterOf, PlaceAt = PlaceAt, ScreenFallback = ScreenFallback,
    Round = Round, Emit = Emit, IconOf = IconOf, RAYS = RAYS, DOT = DOT, WHITE = WHITE }

-- a catch that stays, while the options stand beside the cast window (CastOptions.lua): no sound, nothing is counted
local DEMO_ITEMS = { { id = 21150, qty = 1 }, { id = 13422, qty = 1 }, { id = 6358, qty = 1 }, { id = 13759, qty = 2 } }
local DEMO_FX = { max = 5, appear = 0.06, hold = math.huge, fly = 0.001, stagger = 0, marks = {}, rang = #TIERS }
local demo
function fm.flight.Demo(on)
    on = on and fm.db.catchEffects
    if on and not demo then
        ShowItems(DEMO_ITEMS, DEMO_FX)
        demo = batch
    elseif demo and not on then
        for _, c in ipairs(demo.cards) do c.leaveAt = GetTime() end
        demo = nil
    end
end

local function Build()
    stage = CreateFrame("Frame", "PylosFishingFlight", fm.Root())
    stage:SetSize(1, 1)
    stage:SetPoint("BOTTOMLEFT")
    stage:SetFrameStrata("FULLSCREEN_DIALOG")
    stage:Hide()
    catches = CreateFrame("Frame", nil, stage)
    catches:SetAllPoints()
    above = CreateFrame("Frame", nil, stage)
    above:SetFrameLevel(stage:GetFrameLevel() + 50)
    head = { core = Ball(2), halo = Ball(1) }
    head.core:SetVertexColor(1, 1, 0.9)
    head.halo:SetVertexColor(1, 0.8, 0.3)
    head.core:Hide()
    head.halo:Hide()
    glow = above:CreateTexture(nil, "OVERLAY")
    glow:SetColorTexture(1, 0.85, 0.4, 1)
    glow:SetBlendMode("ADD")
    glow:Hide()
    local reported = false
    stage:SetScript("OnUpdate", function()
        catches:SetAlpha(Solid())
        local ok, err = pcall(Step)
        if not ok then -- never repeat an error every frame: drop what is running
            if not reported then reported = true; fm.Print("effect error: " .. tostring(err)) end
            for i = #icons, 1, -1 do
                Release(icons[i])
                icons[i].f:Hide()
                pool[#pool + 1] = table.remove(icons, i).f
            end
            for i = #batches, 1, -1 do DropBatch(batches[i]) end
            batch = nil
            if miss then miss.at = nil; miss.f:Hide() end
            fm.cardReveal.Reset()
            EndLight()
            for i = #sparks, 1, -1 do
                sparks[i].t:Hide()
                spare[#spare + 1] = table.remove(sparks, i)
            end
            stage:Hide()
        end
    end)
end

fm.OnLogin(Build)
fm.Listen("CATCH", function(caught, _, session) ShowItems(caught, CATCH_FX, session) end)
fm.Listen("CATCH_MORE", function(extra, _, session) ShowItems(extra, CATCH_FX, session, true) end) -- items that came with the same window later
-- the opening animation only in fishing mode
fm.Listen("CONTAINER_OPENED", function(cid, items, opening)
    if fm.mode.on and #items > 0 then ShowItems(items, OPENED_FX, nil, false, cid, opening) end
end)
fm.Listen("CONTAINER_COINS", function(cid, copper, opening)
    if fm.mode.on then ShowItems({ { id = COINS, qty = copper } }, OPENED_FX, nil, false, cid, opening) end
end)
fm.Listen("ESCAPE", function() ShowMiss("Got away", "Skill too low") end)
fm.Listen("CAST_RESULT", function(result) if result == "missed" then ShowMiss("No catch") end end)
fm.Listen("SKILL_UP", StartLight)
