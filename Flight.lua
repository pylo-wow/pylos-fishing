-- Effects that fly between the windows. A catch stands above the cast bar like a receipt, without a background: one line
-- per kind (icon, name, value) and under them the total, always at the same place, for a single fish too. Then the icons
-- fly to their rows in the caught list. A skill-up sends a light around the cast bar and into the skill bar. Start and
-- target are read again every frame, so the windows can sit anywhere and be moved while it runs.

local _, fm = ...
local L, LF = fm.L, fm.LF

-- Sizes of the catch display in units of the cast bar: it has the same scale (Scale) and is as wide as it is inside its frame.
local WIDTH = 224                -- of a line and the total: fixed, so names, values and total keep their places
local ICON_SIZE = 18
local CARD_H, CARD_GAP = 20, 1   -- one line per kind
local SUM_H = 20                 -- the total under them
local NAME_X = ICON_SIZE + 6     -- where the names start
local FONT, SUM_FONT = 11, 14
local LANDED_SIZE = 14           -- the icon size in the list
-- How cards behave: at most `max` of them, one appearing `appear` seconds after the other, `hold` seconds above the
-- bar, then each icon flies for `fly` seconds, the next one `stagger` seconds after the one before.
local CATCH_FX = { max = 5, appear = 0.06, hold = 2.8, fly = 0.45, stagger = 0.06 }
local OPENED_FX = { max = 6, appear = 0.06, hold = 2.2, fly = 0.45, stagger = 0.06 } -- what came out of a container
local POP = 0.18                 -- a card pops in
local SHAKE, BURST_OUT = 0.4, 0.25 -- a container: it shakes, then bursts and its content shoots out
local BOX_SIZE = 40
local COUNT = 0.3                -- the total counts up at once, then
local PUNCH, PUNCH_SIZE = 0.16, 0.3 -- it jumps: seconds, how much bigger
local FADE = 0.2                 -- the texts fade once the icon has left
local TO_BAR = { from = 0.2, giveUp = 1, fly = 0.35 } -- a caught container that is opened next: a copy of its icon flies to the big icon of the cast bar
local RAYS = "Interface/Cooldown/star4"
-- What a line is worth (copper, the whole stack) decides how loud it is: `rays` = their size in icons (0 = none),
-- `sparks` thrown at the start, `slam` = how much too big the icon comes in, `hold` = seconds longer on screen,
-- `flash` = a burst of light, `shower` = sparks per second while it stands.
local TIERS = {
    { from = 0, rays = 0, sparks = 4, slam = 0, hold = 0 },
    { from = 500, rays = 2, sparks = 16, slam = 0.3, hold = 0 },                                     -- 5 silver
    { from = 5000, rays = 2.8, sparks = 40, slam = 0.8, hold = 0.8, flash = 3.5, gold = true },      -- 50 silver
    { from = 50000, rays = 3.8, sparks = 80, slam = 1.6, hold = 1.8, flash = 6, gold = true, shower = 45 }, -- 5 gold
}
local QUALITY_TIER = { [2] = 2, [3] = 3, [4] = 4, [5] = 4 } -- a green or better item is never a quiet one
local GOLD, WHITE = { 1, 0.8, 0.2 }, { 1, 1, 1 }
local COLORS = { [0] = { 0.62, 0.62, 0.62 }, [1] = { 0.9, 0.82, 0.6 }, [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 },
    [4] = { 0.64, 0.21, 0.93 }, [5] = { 1, 0.5, 0 } }
local MAX_BATCHES, MAX_CARDS = 4, 16 -- catches, and lines with totals, that may stand above each other; past either the oldest leaves at once
local BATCH_GAP = 6              -- between two catches
local DIM_STEP, DIM_MIN = 0.18, 0.55 -- each older catch is this much fainter than the one below it, down to this
-- Everything below moves by easing: this share of the way to where it should be, per second.
local LIFT_SPEED, DIM_SPEED = 14, 8
local ARC = 40                   -- how far a flight bulges upwards
local LAP = 1.1                  -- the light runs once around the cast bar
local LIGHT_FLY = 0.8            -- from the bar to the skill bar
local GLOW = 0.7                 -- the skill bar takes the light in
local CLOSE_IN = 0.5             -- without a skill bar the light closes in on the middle of the cast bar
local DOT = "Interface/Buttons/WHITE8x8" -- solid, so the balls stay sharp at any size
local CIRCLE = "Interface/CharacterFrame/TempPortraitAlphaMask"
local MAX_SPARKS = 180           -- sparks alive at once
local EMIT = 110                 -- sparks per second thrown off by the light
local BURST = 45                 -- sparks when it lands
local GRAVITY = 140              -- units per second squared the sparks fall
local ABOVE_BAR = 18              -- the whole catch display stands this far above the cast bar
local FALLBACK = { 0, -140 }     -- offset from the screen center when there is no cast bar

local stage                      -- frame holding everything; shown only while something moves
local icons, pool = {}, {}       -- catch cards, spare ones
local batch                      -- the newest catch: { cards, total, more, fx, lift, ... } (the one more items are added to)
local batches = {}               -- every catch on screen, the oldest first; an older one stands above the newer ones
local spareSums = {}             -- totals not in use
local spareBoxes = {}            -- container frames not in use
local above                      -- sparks and light: a frame over the cards, or they would be drawn behind them
local base                       -- { x, y }: top middle of the cast bar, kept while the bar is hidden
local light                      -- running skill-up effect: { t0, lap, fx, fy }
local head, glow                 -- the light's core and halo, the glow on the skill bar
local sparks, spare = {}, {}       -- flying sparks, spare ones
local madeSparks = 0
local lastStep                   -- GetTime() of the last frame
local refreshedAt                -- icons that leave together refresh the window once

--------------------------------------------------------------------
-- Helpers
--------------------------------------------------------------------

local function Smooth(e) return e * e * (3 - 2 * e) end
local function Lerp(a, b, e) return a + (b - a) * e end

-- How many UIParent units one unit of `frame` is.
local function ScaleOf(frame) return frame:GetEffectiveScale() / UIParent:GetEffectiveScale() end

-- Center of `frame` in UIParent coordinates; nil when it is not on screen (a hidden frame has no reliable position).
local function CenterOf(frame)
    if not frame:IsVisible() then return nil end
    local x, y = frame:GetCenter()
    if not x then return nil end
    local k = ScaleOf(frame)
    return x * k, y * k
end

local function Scale() return fm.WindowScale() end

-- `region.k`: the scale of a part of the catch display, its offsets count in it.
local function PlaceAt(region, x, y)
    local k = region.k or 1
    region:ClearAllPoints()
    region:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / k, y / k)
end

local function ScreenFallback(dx, dy)
    local ux, uy = UIParent:GetCenter()
    return ux + dx, uy + dy
end

--------------------------------------------------------------------
-- Skill-up light
--------------------------------------------------------------------

-- Point on the outline of `frame` (UIParent coordinates), p from 0 to 1 clockwise from the top left corner.
local function OnOutline(frame, p)
    local cx, cy = CenterOf(frame)
    if not cx then return nil end
    local k = ScaleOf(frame)
    local w, h = frame:GetWidth() * k, frame:GetHeight() * k
    local d = math.max(0, math.min(1, p)) * 2 * (w + h)
    if d < w then return cx - w / 2 + d, cy + h / 2 end
    d = d - w
    if d < h then return cx + w / 2, cy + h / 2 - d end
    d = d - h
    if d < w then return cx + w / 2 - d, cy - h / 2 end
    return cx - w / 2, cy - h / 2 + (d - w)
end

-- A round dot: a solid square cut to a circle by a mask, so it stays sharp at any size (the soft game glows
-- look blurry when scaled). Without mask support it stays a square.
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

-- One spark at x, y that starts with velocity vx, vy plus a random push of up to `spread` units per second.
local function Emit(x, y, vx, vy, spread, color)
    local s = table.remove(spare) or NewSpark()
    if not s then return end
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
            s.t:SetAlpha(f * f * 1.2)
            PlaceAt(s.t, s.x, s.y)
            s.t:Show()
        end
    end
end

--------------------------------------------------------------------
-- Catch cards (after the sparks: a card throws some)
--------------------------------------------------------------------

local function IconOf(id)
    local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    return instant and select(5, instant(id)) or "Interface/Icons/INV_Misc_QuestionMark"
end

local function Clamp(v) return v < 0 and 0 or v > 1 and 1 or v end
local function BackOut(e) e = e - 1 return 1 + 2.7 * e * e * e + 1.7 * e * e end -- overshoots, then settles

-- Where the cards stand: above the cast bar (screen middle without one).
local function Base()
    local meter = fm.castBar and fm.castBar.Frame()
    local cx, cy
    if meter then cx, cy = CenterOf(meter) end
    if cx then
        base = { cx, cy + meter:GetHeight() / 2 * ScaleOf(meter) }
    elseif not base then
        base = { ScreenFallback(FALLBACK[1], FALLBACK[2]) }
    end
    return base[1], base[2]
end

-- Where a catch stands: the cast bar, and the older ones above the newer. A catch and an opened container stand alike.
local function Origin(b)
    local x, y = Base()
    return x, y + ABOVE_BAR + (b.lift or 0)
end

-- Lines of a catch that have not left yet.
local function Standing(b)
    local n = 0
    for _, c in ipairs(b.cards) do if not c.t0 then n = n + 1 end end
    return n
end

-- Middle of card `c`: the first one on top (c.at = its height over the total, eased in Stack).
local function Home(c)
    local x, y = Origin(c.batch)
    return x, y + (SUM_H + c.at + CARD_H / 2) * Scale()
end

-- Outlined: it stands on the world, without a background.
local function Text(parent, font, size)
    local fs = parent:CreateFontString(nil, "OVERLAY", font)
    local file = fs.GetFont and fs:GetFont()
    if file then fs:SetFont(file, size, "OUTLINE") end
    fs:SetShadowOffset(1, -1)
    fs:SetWordWrap(false)
    return fs
end

local function NewCard()
    local f = CreateFrame("Frame", nil, stage)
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
    f.copy = CreateFrame("Frame", nil, stage)
    f.copy:SetFrameLevel(pic:GetFrameLevel() + 1)
    f.copy.tex = f.copy:CreateTexture(nil, "ARTWORK")
    f.copy.tex:SetAllPoints()
    f.copy.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.copy:Hide()
    return f
end

-- The list row of a new catch is hidden until its icon is nearly there.
local function Release(c)
    if c.toBar then c.toBar = nil; fm.flying[c.id] = nil; c.f.copy:Hide() end
    if c.hold then c.hold = false; if fm.ReleaseCatchRow then fm.ReleaseCatchRow(c.id) end end
end

-- Texts that change when more of the same kind arrives, or when the game has the name at last.
local function Describe(c)
    local f = c.f
    local name = fm.ItemName(c.id)
    c.named = name ~= nil
    f.name:SetText((c.qty > 1 and c.qty .. "x " or "") .. (name or ""))
    local value = c.price * c.qty
    if value >= 10000 then value = value - value % 100 end -- no copper from a gold on: room for the name; the total has it
    f.worth:SetText(c.container and L("open it") or c.price > 0 and fm.Money(value) or L("no price"))
    if c.price > 0 then f.worth:SetTextColor(1, 1, 1) else f.worth:SetTextColor(0.6, 0.6, 0.6) end
end

local function TierOf(quality, value)
    local tier = QUALITY_TIER[quality] or 1
    for i, t in ipairs(TIERS) do
        if i > tier and value >= t.from then tier = i end
    end
    return tier
end

-- The tier of a line. It can go up when more of the kind arrives: then it bursts again.
local function Rank(c)
    local tier = TierOf(c.quality, c.price * c.qty)
    if c.tier and tier > c.tier then c.sparked = false end
    c.tier = tier
    local color = TIERS[tier].gold and GOLD or COLORS[c.quality] or COLORS[1]
    c.f.rays:SetVertexColor(color[1], color[2], color[3])
    c.f.flash:SetVertexColor(color[1], color[2], color[3])
end

local function NewSum()
    local s = CreateFrame("Frame", nil, stage)
    s:SetSize(WIDTH, SUM_H)
    s.rule = s:CreateTexture(nil, "ARTWORK")
    s.rule:SetColorTexture(1, 0.82, 0.3, 0.6)
    s.rule:SetPoint("TOPLEFT", 0, 0)
    s.rule:SetSize(WIDTH, 1)
    s.text = Text(s, "GameFontNormal", FONT)
    s.text:SetPoint("LEFT", s, "LEFT", NAME_X, -1)
    s.big = CreateFrame("Frame", nil, s) -- grows from its right edge, which stays where it is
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
        box = CreateFrame("Frame", nil, stage)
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

-- A catch is over: its frames go back to the spares.
local function DropBatch(b)
    if b.sum then b.sum:Hide(); spareSums[#spareSums + 1] = b.sum; b.sum = nil end
    if b.boxF then b.boxF:Hide(); spareBoxes[#spareBoxes + 1] = b.boxF; b.boxF = nil end
    for i = #batches, 1, -1 do
        if batches[i] == b then table.remove(batches, i) end
    end
    if batch == b then batch = nil end
end

local function PriceOf(item)
    if fm.boxes and fm.boxes.Is(item.id) then return 0 end -- a container: its vendor price is no value
    return item.price or fm.worth and fm.worth.Of(item.id) or 0
end

local function QualityOf(id) return fm.ItemQuality and fm.ItemQuality(id) or 1 end

local function NewEntry(b, item, now, appear)
    local f = table.remove(pool) or NewCard()
    local container = fm.boxes and fm.boxes.Is(item.id) and true or false
    local c = { f = f, id = item.id, qty = item.qty, price = PriceOf(item), container = container,
        batch = b, demo = item.demo, born = now + appear }
    b.live = (b.live or 0) + 1
    -- a caught container flies to the big icon of the cast bar when opening it is next, else into the list
    if container and b.fx == CATCH_FX and fm.castBar then
        c.toBar = true
        fm.flying = fm.flying or {}
        fm.flying[item.id] = now
    end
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
    f.copy.tex:SetTexture(IconOf(item.id))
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

-- Where the container shakes: the middle of the lines it will leave.
local function BoxHome(b)
    local x, y = Origin(b)
    return x, y + (SUM_H + #b.cards * (CARD_H + CARD_GAP) / 2) * Scale()
end

-- The container of the batch: grows and rattles harder and harder, then goes off in a flash and sparks.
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
            for _ = 1, 70 do Emit(x, y, 0, 40, 220) end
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

-- Every catch and every opened container is a receipt of its own: its lines and under them their total, nothing else. The
-- newest total is always at the same place, an older receipt slides up as a whole. A total fades with its last line.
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

-- The copy of a container's icon on its way to the big icon of the cast bar; not opened next after all: none flies, and
-- the icon goes to the list with the others.
local function StepCopy(c, now, y)
    local copy = c.f.copy
    if not c.copyAt then
        if now < c.born + TO_BAR.from then return end
        if not fm.castBar.Target(c.id, c.demo) then
            if now > c.born + TO_BAR.giveUp then c.toBar = nil; fm.flying[c.id] = nil end
            return
        end
        c.copyAt, c.copyX, c.copyY, c.copied = now, c.iconX, y, true
    end
    local e = (now - c.copyAt) / TO_BAR.fly
    local tx, ty, size = fm.castBar.Target(c.id, c.demo)
    if e >= 1 or not tx then
        Release(c)
        if fm.castBar.Soon then fm.castBar.Soon() end -- the big icon takes over with the next picture
        return
    end
    local s = Smooth(e)
    PlaceAt(copy, Lerp(c.copyX, tx, s), Lerp(c.copyY, ty, s) + math.sin(math.pi * e) * ARC / 2)
    size = Lerp(ICON_SIZE * c.f.k, size, s)
    copy:SetSize(size, size)
    copy:Show()
end

-- Moves card `c` one frame on; false when it is done.
local function StepCard(c, now)
    local f = c.f
    if not c.t0 then
        if now < c.born then f:SetAlpha(0) return true end
        local age = now - c.born
        local e = Clamp(age / POP)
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
            for _ = 1, math.floor(c.emit) do Emit(c.iconX, y, 0, 50, 110) end
            c.emit, c.last = c.emit % 1, now
        end
        if not c.sparked then
            c.sparked = true
            for _ = 1, t.sparks do Emit(c.iconX, y, 0, 30, 60 + 30 * c.tier) end
        end
        if c.toBar then StepCopy(c, now, y) end
        if now < c.leaveAt then return true end
        c.t0 = now
        c.fromX, c.fromY = c.iconX, y
        c.batch.gone = true
        f:SetAlpha(1) -- it may leave before it was fully there
        f.rays:Hide()
        f.flash:SetAlpha(0)
        if refreshedAt ~= now then refreshedAt = now; fm.Redraw() end -- the list must hold the new rows first
    end
    f.body:SetAlpha(c.batch.dim * (1 - Clamp((now - c.t0) / FADE))) -- an older one does not light up first
    local e = (now - c.t0) / c.batch.fx.fly
    if e >= 0.75 or c.copied then Release(c) end -- the row fades in as the icon arrives
    if e >= 1 then return false end
    local tx, ty
    if fm.CaughtTarget and not c.copied then tx, ty = fm.CaughtTarget(c.id) end
    if not tx then -- no window to land in, or it flew to the cast bar already: the icon fades where it is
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

-- What matters on top: containers, then the rarest and most valuable. `list`: items or cards.
local function Sort(list)
    local rank = {}
    for i, item in ipairs(list) do
        local value = PriceOf(item) * item.qty
        rank[item] = { fm.boxes and fm.boxes.Is(item.id) and 9 or TierOf(QualityOf(item.id), value), value, -i }
    end
    table.sort(list, function(p, q)
        p, q = rank[p], rank[q]
        for i = 1, 3 do if p[i] ~= q[i] then return p[i] > q[i] end end
        return false
    end)
end

-- One entry per kind: the same item can sit in two loot slots.
local function Merge(items)
    local list, at = {}, {}
    for _, item in ipairs(items) do
        local i = at[item.id]
        if i then
            list[i].qty = list[i].qty + item.qty
        else
            list[#list + 1] = { id = item.id, qty = item.qty, price = item.price, demo = item.demo } -- price and demo: of /pf fx
            at[item.id] = #list
        end
    end
    Sort(list)
    return list
end

-- Too many catches on screen: the oldest ones leave now (they fly to the list as ever, only sooner).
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

-- items = { { id, qty }, ... }: shows their cards above the cast bar, with `fx` as the timing. `append`: they
-- belong to the catch still on screen and are added to it.
local function ShowItems(items, fx, session, append, boxID)
    if not fm.db.catchEffects then return end
    local now = GetTime()
    local b = batch
    if not (append and b and not b.gone and not b.box) then
        -- the older catches stay where they are and slide up to make room; they do not end when a new one comes
        b = { cards = {}, total = 0, more = 0, fx = fx, born = now, countAt = now, countFrom = 0, shown = 0, lift = 0, live = 0, dim = 1 }
        batch = b
        batches[#batches + 1] = b
        if boxID then -- the lines and the total wait until the container goes off
            b.box, b.boxBorn, b.born, b.countAt = boxID, now, now + SHAKE, now + SHAKE
            b.boxF = TakeBox()
            b.boxF.art:SetTexture(IconOf(boxID))
        end
    else
        b.countFrom, b.countAt = b.shown, now
    end
    local holding, added = false, 0
    for _, item in ipairs(Merge(items)) do
        local c
        for _, card in ipairs(b.cards) do if card.id == item.id then c = card end end
        if c then
            c.qty = c.qty + item.qty
            c.popAt = now
            Describe(c)
            Rank(c)
            b.total = b.total + c.price * item.qty
        elseif #b.cards < b.fx.max then
            c = NewEntry(b, item, now, (b.box and SHAKE or 0) + added * b.fx.appear)
            added = added + 1
            b.total = b.total + c.price * item.qty
            -- a fish the list does not hold yet: its row appears when the icon lands (only for the first row of the kind)
            if session and fm.HoldCatchRow and (session.items[item.id] or 0) <= item.qty then
                c.hold, holding = true, true
                fm.HoldCatchRow(item.id)
            end
        else -- no room for a card: it still counts in the total
            b.more = b.more + 1
            b.total = b.total + PriceOf(item) * item.qty
        end
    end
    Sort(b.cards) -- more of the same window may be worth more than what stands already
    for i, c in ipairs(b.cards) do c.at = c.at or (#b.cards - i) * (CARD_H + CARD_GAP) end
    local hold = b.fx.hold
    for _, c in ipairs(b.cards) do hold = math.max(hold, b.fx.hold + TIERS[c.tier].hold) end -- a treasure stays longer
    if b.box then hold = hold + SHAKE end
    for slot, c in ipairs(b.cards) do c.leaveAt = now + hold + (slot - 1) * b.fx.stagger end
    MakeRoom(now)
    if holding and fm.Redraw then fm.Redraw() end -- the new row is drawn invisible
    stage:Show()
end

-- The head of the light: a bright ball in a fainter, pulsing one.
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

-- The target of the light: the skill marker of the bar when there is one. Returns x, y and the bar.
local function LightTarget()
    local bar = fm.SkillBarTarget and fm.SkillBarTarget()
    if not bar then return nil end
    local mark = bar.mark
    local x, y = CenterOf((mark and mark:IsShown()) and mark or bar)
    if x then return x, y, bar end
end

-- Moves and draws the light `el` seconds into the effect; false when it is over. Sparks fly off it all the way
-- and burst out where it lands.
local function StepLight(el, dt)
    local meter = light.lap > 0 and fm.castBar and fm.castBar.Frame()
    local fx, fy
    if meter then fx, fy = OnOutline(meter, 1) end -- the flight starts where the lap ends
    if fx then light.fx, light.fy = fx, fy end
    local tx, ty, bar = LightTarget()
    local toSkillBar, flyTime = tx ~= nil, LIGHT_FLY
    if not toSkillBar then -- window hidden or zone folded: nothing to fly to, the light ends in the cast bar
        flyTime = CLOSE_IN
        if meter then tx, ty = CenterOf(meter) end
        if not tx then tx, ty = light.fx, light.fy end
        bar = meter or nil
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
    if bar and g > 0 then -- the bar takes it in: it lights up and calms down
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

--------------------------------------------------------------------
-- a new collector card (Cards.lua). It flies in face down above the screen middle,
-- trembles, flips with a flash, a sound and a burst of sparks in its tier colour, shows itself with rays behind it and
-- a light sweeping over it, then flies into the minimap button. Several wait for each other. It takes no clicks: it
-- stands where the bobber lands.
--------------------------------------------------------------------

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
    -- the diamond card on top of that: a longer, harder charge, a bigger card, white sparks between the coloured
    -- ones, three more rings of sparks after the flip, a wash of its colour over the whole screen, a bigger flash
    diamond = { hold = 6.0, burst = 260, rays = 4.4, shower = 140, sweep = 0.9, banner = "DIAMOND CARD",
        sound = "UI_LEGENDARY_LOOT_TOAST", soundID = 63971,
        boom = { 97301 }, waveSounds = { 54127, nil, 50111 }, -- sound kits layered on the flip and the rings (the ids of the game's SOUNDKIT; one the client lacks is silent)
        charge = 0.95, shake = 2.2, size = 1.3, white = true, waves = 3, screen = 0.35, flashLen = 0.9, blast = 1.8 },
}
local BACK_ICON = "Interface/Icons/Trade_Fishing"
local revealCard                 -- the card frame, made with the first one
local reveal                     -- the one on screen: { id, tier, n, at, t0, flipped, landed, named }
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

-- One frame of the running card; false once there is none left to show.
local function StepReveal(now, dt)
    if not reveal then
        reveal = table.remove(reveals, 1)
        if not reveal then return false end
        reveal.t0 = math.max(now, reveal.at)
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
    if not r.named then -- the game did not have the item yet (the /pf fx card samples)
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
    if not stage then return end
    reveals[#reveals + 1] = { id = id, tier = tier, n = n, at = GetTime() + REVEAL_DELAY }
    stage:Show()
end

-- /pf fx card: a bronze, a silver, a gold and a diamond card one after the other
function fm.PlayCards()
    local fish = fm.data.FISH
    fm.RevealCard(fish[1], fm.CardTier(1), 1)
    fm.RevealCard(fish[2], fm.CardTier(100), 100)
    fm.RevealCard(fish[3], fm.CardTier(1000), 1000)
    fm.RevealCard(fish[4], fm.CardTier(5000), 5000)
end

--------------------------------------------------------------------
-- The frame
--------------------------------------------------------------------

-- The catches stand above each other, each with its total, the newest at the bottom and the brightest; every older one slides to its place and
-- is a little fainter.
local function Stack(dt)
    local up, rank = 0, 0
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
    Stack(dt)
    lastStep = now
    if light and not StepLight(now - light.t0, dt) then EndLight() end
    local revealing = StepReveal(now, dt) -- before the sparks, its burst moves at once
    StepSparks(dt)
    if #icons == 0 and #batches == 0 and not light and #sparks == 0 and not revealing then stage:Hide() lastStep = nil end
end

-- for immersion mode's fade (Zen.lua); nil before the first catch
function fm.FlightStage() return stage end

local function Build()
    stage = CreateFrame("Frame", "PylosFishingFlight", fm.Root())
    stage:SetSize(1, 1)
    stage:SetPoint("BOTTOMLEFT")
    stage:SetFrameStrata("FULLSCREEN_DIALOG")
    stage:Hide()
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
            reveal = nil -- the collector cards too
            for i = #reveals, 1, -1 do reveals[i] = nil end
            if revealCard then revealCard:Hide() end
            EndLight()
            for i = #sparks, 1, -1 do
                sparks[i].t:Hide()
                spare[#spare + 1] = table.remove(sparks, i)
            end
            stage:Hide()
        end
    end)
end

-- /pf fx catch: one sample line of each tier and the longest there is, to see them without the luck of catching them
function fm.PlayCatch()
    ShowItems({ { id = 6291, qty = 3, price = 20 }, { id = 6308, qty = 1, price = 900 },
        { id = 13422, qty = 1, price = 8000 }, { id = 13907, qty = 1, price = 90000 }, { id = 4603, qty = 12, price = 10234 } }, CATCH_FX)
end

-- /pf fx open: a container goes off and its content comes out
function fm.PlayOpen()
    ShowItems({ { id = 6291, qty = 4, price = 20 }, { id = 13422, qty = 1, price = 8000 }, { id = 4603, qty = 2, price = 300 } },
        OPENED_FX, nil, false, 21228)
end

-- /pf fx stack: a catch, two containers right after each other, another catch: all of it at once on screen
function fm.PlayStack()
    local steps = {
        { 0, function() fm.PlayCatch() end },
        { 0.6, function() fm.PlayOpen() end },
        { 1.1, function() fm.PlayOpen() end },
        { 1.6, function() ShowItems({ { id = 13758, qty = 2, price = 1200 }, { id = 6308, qty = 1, price = 500 } }, CATCH_FX) end },
    }
    for _, step in ipairs(steps) do C_Timer.After(step[1], step[2]) end
end

-- /pf fx all: every effect, one after the other; the chat says which one runs. Best in fishing mode, with the cast bar up.
function fm.PlayAll()
    local function Catch(items, append) ShowItems(items, CATCH_FX, nil, append) end
    local steps = {
        { 0, "A cheap fish", function() Catch({ { id = 6291, qty = 1, price = 20 } }) end },
        { 4, "A treasure", function() Catch({ { id = 13907, qty = 1, price = 90000 } }) end },
        { 10, "Several kinds, every value", fm.PlayCatch },
        { 16.5, "More out of the same window, and one without a price", function() Catch({ { id = 6291, qty = 2, price = 20 }, { id = 6308, qty = 1, price = 0 } }) end },
        { 17.5, nil, function() Catch({ { id = 6291, qty = 1, price = 20 }, { id = 13422, qty = 1, price = 8000 } }, true) end },
        { 22.5, "A caught container", function() Catch({ { id = 21228, qty = 1, demo = true } }) end },
        { 26.5, "A container is opened", fm.PlayOpen },
        { 31, "Catches and containers on top of each other", fm.PlayStack },
        { 39, "A skill-up", function() fm.PlayLight() end },
        { 43, "A cast works", function() fm.castBar.Demo(1.5) end },
        { 47.5, "A cast is cut off", function() fm.castBar.Demo(1.5, 0.8) end },
        { 52, "Collector cards", fm.db.cardReveal and fm.PlayCards or nil },
    }
    for _, step in ipairs(steps) do
        if step[3] then
            C_Timer.After(step[1], function()
                if step[2] then fm.Print(step[2]) end
                step[3]()
            end)
        end
    end
end

-- /pf fx: plays the skill-up light and says where the cast bar and the skill bar are (for finding problems).
function fm.PlayLight()
    local meter = fm.castBar and fm.castBar.Frame()
    local mx, my
    if meter then mx, my = CenterOf(meter) end
    local tx, ty = LightTarget()
    fm.Print(("skill-up light: cast bar %s, skill bar %s."):format(
        mx and ("at %.0f/%.0f"):format(mx, my) or "not visible", tx and ("at %.0f/%.0f"):format(tx, ty) or "not visible"))
    StartLight()
end

fm.OnLogin(Build)
fm.Listen("CATCH", function(caught, _, session) ShowItems(caught, CATCH_FX, session) end)
fm.Listen("CATCH_MORE", function(extra, _, session) ShowItems(extra, CATCH_FX, session, true) end) -- items that came with the same window later
-- the opening animation only in fishing mode
fm.Listen("CONTAINER_OPENED", function(cid, items)
    if fm.flying then fm.flying[cid] = nil end
    if fm.mode.on and #items > 0 then ShowItems(items, OPENED_FX, nil, false, cid) end
end)
fm.Listen("SKILL_UP", StartLight)
