-- Zone block of the fish window: does a fish get away here, and what helps? A bar from 5 to 100 % filled up to the skill
-- you reach with what you carry, the four things that make it up, the advice of the skill check (SkillCheck.lua), and until 300
-- how far the fishing skill is.

local _, fm = ...
local L, LF = fm.L, fm.LF

local GREY, GOLD, GREEN, ORANGE = "|cff999999", "|cffffd100", "|cff40ff40", "|cffff9933"
local SKILL_H = 6
local GAP, AIR = 6, 8 -- under a bar; around the line between the two parts
--------------------------------------------------------------------
-- Numbers and texts
--------------------------------------------------------------------

-- check.Look for where you stand, and: title, maxRank, next = what the next rank takes (skill.NextRank), per = catches for a skill point (nil at
-- the cap); live = your skill with the best gear and the lure and food that are on now (lureOn, foodOn), have = the same with
-- those from the bags where they are needed (haveLure, haveFood), percent = the chance with that: the key puts them on anyway.
-- top = the most you could have, only when `have` is not enough and it is more. No percent without a pole or numbers for the water.
function fm.ZoneInfo()
    local _, mapID, zoneName = fm.tally.Zone(true)
    local info = fm.check.Look()
    local sub, subs = GetSubZoneText(), fm.data.SUBZONE_BASE[mapID]
    info.title = subs and subs[sub] and sub or zoneName or "?" -- a sub-zone that asks for a skill of its own
    info.percent = nil
    if info.poleID and info.need then
        info.lureOn, info.foodOn = fm.supply.Working()
        info.live = info.rank + info.gear + info.lureOn + info.foodOn
        info.haveLure, info.haveFood = info.lureOn, info.foodOn
        if info.live < info.need then info.haveLure, info.haveFood = math.max(info.lure, info.lureOn), math.max(info.food, info.foodOn) end
        info.have = info.rank + info.gear + info.haveLure + info.haveFood
        info.percent = fm.skill.Percent(info.need, info.have)
        if info.have >= info.need or info.top and info.top <= info.have then info.top = nil end
    end
    local rank, maxRank = fm.skill.Rank()
    if rank then
        info.maxRank, info.next = maxRank, fm.skill.NextRank(rank, maxRank)
        if rank < maxRank then info.per = fm.skill.CatchesFor(rank) end
    end
    return info
end

-- the chance for the heading, "" when it is not known
function fm.ZonePercent(info)
    if not info.percent then return "" end
    local color = info.percent == 100 and GREEN or info.percent >= 50 and GOLD or ORANGE
    return color .. info.percent .. "%|r"
end

-- the advice of the skill check
function fm.ZoneAdvice(info)
    if info.live and info.live >= info.need and (info.state ~= "plain" or info.lureOn > 0) then return L("No fish gets away.") end -- it is on
    if info.state == "part" and info.have and info.have >= info.need then -- the last lure or meal is on: it counts here
        return (fm.check.Hint({ state = "full", poleID = info.poleID, lure = info.haveLure, food = info.haveFood }))
    end
    return (fm.check.Hint(info)) -- without the list that helps
end

local function Tip(owner)
    local info = owner.info
    if not (info and info.rank) then return end
    local lines = { "Chance to land a fish here" }
    if info.live then
        lines[2] = { LF("Fishing %d, gear +%d, lure +%d, food +%d", info.rank, info.gear, info.haveLure, info.haveFood), 0.8, 0.8, 0.8 }
        lines[3] = { LF("Together %d, needed %d", info.have, info.need), 0.8, 0.8, 0.8 }
        if info.live < info.have then lines[#lines + 1] = { LF("Right now, with what is on: %d, %d%%", info.live, fm.skill.Percent(info.need, info.live)), 0.8, 0.8, 0.8 } end
        if info.top then lines[#lines + 1] = { LF("Gold: %d with the best gear you own and the best lure and food you can use, %d%%", info.top, fm.skill.Percent(info.need, info.top)), 1, 0.82, 0, true } end
    end
    lines[#lines + 1] = { "Click: skill check", 0.25, 1, 0.25 }
    fm.ShowTip(owner, "ANCHOR_RIGHT", lines)
end

--------------------------------------------------------------------
-- The block
--------------------------------------------------------------------

local function Colour(parent, layer, level, r, g, b)
    local tex = parent:CreateTexture(nil, layer, nil, level)
    tex:SetColorTexture(r, g, b, 1)
    return tex
end

-- An empty bar with a light metal frame round a dark inner edge, like the skill-up bars of the crafting window.
local function Bar(parent, width, height)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetSize(width, height)
    bar.width = width
    for i, c in ipairs({ { 2, 0.40, 0.38, 0.34 }, { 1, 0.05, 0.05, 0.05 }, { 0, 0.1, 0.1, 0.1 } }) do
        local tex = Colour(bar, "BACKGROUND", i - 4, c[2], c[3], c[4])
        tex:SetPoint("TOPLEFT", -c[1], c[1])
        tex:SetPoint("BOTTOMRIGHT", c[1], -c[1])
    end
    return bar
end

-- a coloured piece of `bar` from x to x
local function Band(tex, from, to)
    tex:SetPoint("TOPLEFT", from, 0)
    tex:SetPoint("BOTTOMLEFT", from, 0)
    tex:SetWidth(math.max(1, to - from))
    tex:SetShown(to > from)
end

local function Text(parent, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetJustifyH(justify)
    fs:SetJustifyV("TOP")
    fs:SetSpacing(2)
    return fs
end

local function Height(fs)
    local h = fs:GetStringHeight()
    return type(h) == "number" and h > 0 and h or 12
end

-- `left` and `right` in one row `y` down; the left text wraps before the right one. Returns the row's height.
local function Row(block, left, right, y)
    left:ClearAllPoints()
    left:SetPoint("TOPLEFT", block, "TOPLEFT", 0, -y)
    right:ClearAllPoints()
    right:SetPoint("TOPRIGHT", block, "TOPRIGHT", 0, -y)
    local taken = right:GetStringWidth()
    left:SetWidth(block.width - (type(taken) == "number" and taken > 0 and taken + 10 or 0))
    return Height(left)
end

--------------------------------------------------------------------
-- The gauge: the chance with what you carry, what makes up your skill, and the bar filled up to it
--------------------------------------------------------------------

local GLOSS = "Interface/TargetingFrame/UI-StatusBar"
local GAUGE_H, BAR_Y, BAR_H = 102, 71, 16
local SLOT, SLOT_GAP, EDGE = 28, 8, 2 -- EDGE: room for the frames of icons and bar
local LURE_ICON, FOOD_ICON = 6532, 13930 -- shown grey while there is none: Bright Baubles, Filet of Redgill

-- The parts of the bar: the chance to land a fish, and the colour. A third of the bar each; where nothing gets away the first
-- two are only as wide as their text.
local BANDS = { { "5-50%", 0.80, 0.34, 0.17 }, { "50-100%", 0.86, 0.66, 0.12 }, { "100%", 0.25, 0.64, 0.25 } }
local MORE, MISSING = 0.55, 0.22 -- how bright a part is that better things would fill, and one out of reach

-- An arrow pointing down at the bar, drawn row by row: no art needed.
local function Arrow(bar, r, g, b)
    local arrow = CreateFrame("Frame", nil, bar)
    arrow:SetSize(9, 5)
    for i = 0, 4 do
        local row = Colour(arrow, "ARTWORK", 1, r, g, b)
        row:SetSize(9 - 2 * i, 1)
        row:SetPoint("TOP", 0, -i)
    end
    return arrow
end

-- Where skill `value` stands on the bar in a water that asks for `need`: 5 % at 95 points under it, 50 % at 50 under it. In
-- the green part 40 points over it are half way, 120 three quarters: far above it the arrow still keeps off the end.
local function X(gauge, need, value)
    local over = value - need
    local i, share = 1, (over + 95) / 45
    if over >= 0 then i, share = 3, over / (over + 40) elseif over >= -50 then i, share = 2, (over + 50) / 50 end
    local from, to = gauge.edges[i], gauge.edges[i + 1]
    return from + math.max(0, share) * (to - from)
end

local function Half(fs)
    local w = fs:GetStringWidth()
    return type(w) == "number" and w / 2 or 0
end

-- divides the bar into its three parts
local function Divide(gauge, short)
    local width, bands = gauge.bar.width, gauge.bands
    local red, yellow = width / 3, width / 3
    if not short then red, yellow = 2 * Half(bands[1].label) + 10, 2 * Half(bands[2].label) + 10 end
    gauge.edges = { 0, red, red + yellow, width }
    for i, band in ipairs(bands) do
        local from, to = gauge.edges[i], gauge.edges[i + 1]
        Band(band.missing, from, to)
        band.label:SetPoint("CENTER", gauge.bar, "LEFT", (from + to) / 2, 0)
        if band.line then band.line:SetPoint("CENTER", gauge.bar, "LEFT", from, 0) end
    end
    gauge.half:SetPoint("TOP", gauge.bar, "BOTTOMLEFT", red, -4)
    gauge.need:SetPoint("TOP", gauge.bar, "BOTTOMLEFT", red + yellow, -4)
end

-- the arrows and the numbers over them; two numbers that would overlap move apart, both stay inside the bar
local function Point(gauge, have, top)
    local bar, value, best = gauge.bar, gauge.value, gauge.best
    local half, bestHalf = Half(value), Half(best)
    local x, bestX = math.max(half, math.min(bar.width - half, have)), top and math.max(bestHalf, math.min(bar.width - bestHalf, top))
    local gap = half + bestHalf + 4
    if top and bestX - x < gap then
        x = math.max(half, math.min(bar.width - bestHalf - gap, (x + bestX - gap) / 2))
        bestX = x + gap
    end
    value:SetPoint("BOTTOM", bar, "TOPLEFT", x, 9)
    gauge.have:SetPoint("BOTTOM", bar, "TOPLEFT", have, 3)
    best:SetShown(top ~= nil)
    gauge.top:SetShown(top ~= nil)
    if top then
        best:SetPoint("BOTTOM", bar, "TOPLEFT", bestX, 9)
        gauge.top:SetPoint("BOTTOM", bar, "TOPLEFT", top, 3)
    end
end

-- bonus on now, bonus of the plan; `need`: it is missing. Gold: put it on, grey: nothing there or not needed.
local function FillSlot(slot, icon, on, plan, missing)
    slot.want = missing and plan > on
    local dead = on == 0 and not slot.want
    slot.icon:SetTexture(icon)
    slot.icon:SetDesaturated(dead)
    slot.icon:SetAlpha(dead and 0.4 or 1)
    if slot.want then slot.rim:SetColorTexture(1, 0.82, 0, 1) else slot.rim:SetColorTexture(0.40, 0.38, 0.34, 1) end
    slot.text:SetText(dead and GREY .. "-|r" or slot.want and GOLD .. "+" .. plan .. "|r" or "+" .. on)
end

local function FillGauge(gauge, info)
    local need, short = info.need, info.have < info.need
    Divide(gauge, short)
    local have, top = X(gauge, need, info.have), info.top and X(gauge, need, info.top)
    local filled = short and have or gauge.bar.width -- nothing is missing: all of it
    local reach = top or filled
    for i, band in ipairs(gauge.bands) do
        local from, to = gauge.edges[i], gauge.edges[i + 1]
        Band(band.have, from, math.min(to, filled))
        Band(band.more, math.max(from, filled), math.min(to, reach))
        local shade = (from + to) / 2 <= reach and 1 or 0.55
        band.label:SetTextColor(shade, shade, shade)
    end
    gauge.need:SetText(need)
    gauge.half:SetText(need > 50 and need - 50 or "") -- a starter zone has no such skill
    gauge.value:SetText(info.have)
    gauge.best:SetText(info.top or "")
    Point(gauge, have, top)
    gauge.percent:SetText(fm.ZonePercent(info))

    local supply, slots = fm.supply, gauge.slots
    local lacking = info.live < need -- lure and food have to go on
    FillSlot(slots[1], "Interface/Icons/Trade_Fishing", info.rank, 0)
    slots[1].text:SetText(info.rank)
    FillSlot(slots[2], fm.ItemIcon(info.poleID), info.gear, 0)
    FillSlot(slots[3], fm.ItemIcon(info.lureOn > 0 and supply.lureID or info.lureID or LURE_ICON), info.lureOn, info.lure,
        lacking or info.lureOn == 0 and supply.Luremaster())
    FillSlot(slots[4], fm.ItemIcon(info.foodOn > 0 and supply.foodID or info.foodID or FOOD_ICON), info.foodOn, info.food, lacking)
end

local function Gauge(parent, width)
    local gauge = CreateFrame("Frame", nil, parent)
    gauge:SetSize(width, GAUGE_H)
    gauge.slots, gauge.bands = {}, {}
    gauge.percent = gauge:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge4")
    gauge.percent:SetPoint("TOPLEFT", 0, -EDGE)
    local caption = Text(gauge, "LEFT")
    caption:SetPoint("TOPLEFT", 0, -(EDGE + SLOT + 4))
    caption:SetText(GREY .. L("with your items") .. "|r")
    for i = 1, 4 do
        local slot = CreateFrame("Frame", nil, gauge)
        slot:SetSize(SLOT, SLOT)
        slot:SetPoint("TOPRIGHT", -(EDGE + (4 - i) * (SLOT + SLOT_GAP)), -EDGE)
        slot.rim = Colour(slot, "BACKGROUND", 0, 0.40, 0.38, 0.34)
        slot.rim:SetPoint("TOPLEFT", -2, 2)
        slot.rim:SetPoint("BOTTOMRIGHT", 2, -2)
        Colour(slot, "BACKGROUND", 1, 0.05, 0.05, 0.05):SetAllPoints()
        slot.icon = slot:CreateTexture(nil, "ARTWORK")
        slot.icon:SetPoint("TOPLEFT", 1, -1)
        slot.icon:SetPoint("BOTTOMRIGHT", -1, 1)
        slot.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        slot.text = Text(slot, "CENTER")
        slot.text:SetPoint("TOP", slot, "BOTTOM", 0, -4)
        gauge.slots[i] = slot
    end
    local bar = Bar(gauge, width - 2 * EDGE, BAR_H)
    bar:SetPoint("TOPLEFT", EDGE, -BAR_Y)
    gauge.bar = bar
    for i, c in ipairs(BANDS) do
        local band = {}
        for level, part in ipairs({ { "missing", MISSING }, { "more", MORE }, { "have", 1 } }) do
            local tex, k = bar:CreateTexture(nil, "ARTWORK", nil, level), part[2]
            tex:SetTexture(GLOSS)
            tex:SetVertexColor(c[2] * k, c[3] * k, c[4] * k)
            band[part[1]] = tex
        end
        band.label = Text(bar, "CENTER")
        band.label:SetText(c[1])
        if i > 1 then
            band.line = Colour(bar, "OVERLAY", 1, 0.05, 0.05, 0.05)
            band.line:SetSize(1, BAR_H)
        end
        gauge.bands[i] = band
    end
    gauge.have, gauge.top = Arrow(bar, 1, 1, 1), Arrow(bar, 1, 0.82, 0)
    gauge.value, gauge.best, gauge.need = Text(bar, "CENTER"), Text(bar, "CENTER"), Text(bar, "CENTER")
    gauge.value:SetFontObject("GameFontHighlight")
    gauge.best:SetFontObject("GameFontHighlight")
    gauge.best:SetTextColor(1, 0.82, 0)
    gauge.half = Text(bar, "CENTER")
    gauge.half:SetFontObject("GameFontHighlight")
    gauge.half:SetTextColor(1, 0.82, 0.35)
    gauge.need:SetFontObject("GameFontHighlight")
    gauge.need:SetTextColor(0.5, 0.88, 0.5)
    return gauge
end

--------------------------------------------------------------------
-- The fishing skill
--------------------------------------------------------------------

-- A skill point comes in: the bar slides to it and a green "+1" rises. The OnUpdate script only runs while it moves.
local SLIDE, RISE = 0.45, 1.1

local function DrawSkill(block, rank, maxRank)
    local bar, low = block.skill, maxRank - 75 -- a rank of the profession is 75 points
    local share = (rank - low) / (maxRank - low)
    bar.x = math.max(0, math.min(1, share)) * bar.width
    Band(bar.fill, 0, bar.x)
    bar.mark:ClearAllPoints()
    bar.mark:SetPoint("CENTER", bar, "LEFT", bar.x, 0)
end

local function Step(bar, dt)
    local a = bar.anim
    a.t = a.t + dt
    local p = math.min(1, a.t / SLIDE)
    a.shown = a.from + (a.to - a.from) * (1 - (1 - p) ^ 3)
    DrawSkill(a.block, a.shown, a.max)
    local g = math.min(1, a.t / RISE)
    bar.gain:SetAlpha(1 - g)
    bar.gain:ClearAllPoints()
    bar.gain:SetPoint("BOTTOM", bar, "TOPLEFT", math.max(10, math.min(bar.width - 10, bar.x)), 2 + 8 * g)
    if g >= 1 then
        bar.gain:Hide()
        bar:SetScript("OnUpdate", nil)
        a.from = nil
    end
end

-- With `animate`, a rise of up to 10 points slides; the first draw, a new rank, a fall and bigger jumps snap.
local function ShowSkill(block, rank, maxRank, animate)
    local bar = block.skill
    local a = bar.anim
    if a.from and a.to == rank and a.max == maxRank then return end -- on its way there
    local rise = animate and a.max == maxRank and a.to and rank - a.to or 0
    if rise > 0 and rise <= 10 then
        a.from, a.to, a.t = a.shown, rank, 0
        bar.gain:SetText("+" .. rise)
        bar.gain:SetAlpha(1)
        bar.gain:Show()
        bar:SetScript("OnUpdate", Step)
        return
    end
    a.from, a.shown, a.to, a.max = nil, rank, rank, maxRank
    bar:SetScript("OnUpdate", nil)
    bar.gain:Hide()
    DrawSkill(block, rank, maxRank)
end

-- Draws `info` (fm.ZoneInfo) and sets the height of the block.
local function Fill(block, info, animate)
    block.click.info = info
    local y = 2
    local advice = fm.ZoneAdvice(info)
    block.advice:SetText(GOLD .. advice .. "|r")
    block.gauge:SetShown(info.live ~= nil)
    if info.live then
        FillGauge(block.gauge, info)
        y = y + GAUGE_H + AIR
    end
    block.advice:SetPoint("TOPLEFT", 0, -y)
    y = y + Height(block.advice)
    block.click:SetHeight(y)

    local learning = info.maxRank ~= nil and info.maxRank < 300 or info.per ~= nil
    local cap = not info.per
    local next = learning and info.next and not advice:find(info.next, 1, true) and info.next
    block.next:SetShown(next and true or false)
    for _, f in ipairs({ block.line, block.skill, block.rank, block.pace }) do f:SetShown(learning) end
    if learning then
        block.line:ClearAllPoints()
        block.line:SetPoint("TOPLEFT", 0, -(y + AIR))
        block.line:SetPoint("TOPRIGHT", 0, -(y + AIR))
        y = y + 2 * AIR + 2
        block.skill:SetPoint("TOPLEFT", 0, -y)
        y = y + SKILL_H + GAP
        ShowSkill(block, info.rank, info.maxRank, animate)
        block.skill.fill:SetColorTexture(unpack(cap and { 0.72, 0.56, 0.17 } or { 0.48, 0.42, 0.82 }))
        block.rank:SetText(LF("Fishing %d of %d", info.rank, info.maxRank))
        block.pace:SetText(GREY .. (cap and L("rank full") or LF("a point every ~%d catches", math.max(1, math.floor(info.per + 0.5)))) .. "|r")
        y = y + Row(block, block.rank, block.pace, y)
        if next then
            block.next:SetText(GOLD .. next .. "|r")
            block.next:SetPoint("TOPLEFT", 0, -(y + 4))
            y = y + 4 + Height(block.next)
        end
    end
    block:SetHeight(y)
    block.height = y
end

-- The block, `width` wide, in `parent`; block.Fill(info, animate) fills it, block.height is its height then.
function fm.CreateZoneBlock(parent, width)
    local block = CreateFrame("Frame", nil, parent)
    block:SetSize(width, 1)
    block.width = width
    local click = CreateFrame("Button", nil, block)
    click:SetPoint("TOPLEFT")
    click:SetPoint("TOPRIGHT")
    click:SetScript("OnClick", function() fm.OpenSkillCheck() end)
    click:RegisterForDrag("LeftButton") -- the window can be moved here too
    for _, name in ipairs({ "OnDragStart", "OnDragStop" }) do
        click:SetScript(name, function() parent:GetScript(name)(parent) end)
    end
    click:SetScript("OnEnter", Tip)
    click:SetScript("OnLeave", function() fm.HideTooltip() end)
    block.click = click
    block.gauge = Gauge(block, width)
    block.gauge:SetPoint("TOPLEFT", 0, -2)
    block.advice = Text(block, "LEFT")
    block.advice:SetWidth(width)
    block.line = Colour(block, "ARTWORK", 0, 0.30, 0.28, 0.24)
    block.line:SetHeight(1)
    local bar = Bar(block, width, SKILL_H)
    bar.anim = {}
    bar.anim.block = block
    bar.fill = Colour(bar, "ARTWORK", 0, 0.48, 0.42, 0.82)
    bar.mark = Colour(bar, "OVERLAY", 1, 0.85, 0.82, 1) -- the light of a skill-up lands here (Flight.lua)
    bar.mark:SetSize(2, SKILL_H)
    bar.gain = Text(bar, "CENTER")
    bar.gain:SetTextColor(0.3, 1, 0.3)
    bar.gain:Hide()
    block.skill = bar
    block.rank, block.pace = Text(block, "LEFT"), Text(block, "RIGHT")
    block.next = Text(block, "LEFT")
    block.next:SetWidth(width)
    block.Fill = function(info, animate) Fill(block, info, animate) end
    return block
end
