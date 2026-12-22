-- Zone block of the fish window: does a fish get away here right now, and what helps? A bar from red to green with a
-- float at your skill, the four things that make it up, the advice of the skill check (SkillCheck.lua), and until 300
-- how far the fishing skill is.

local _, fm = ...
local L, LF = fm.L, fm.LF

local GREY, GOLD, GREEN, ORANGE = "|cff999999", "|cffffd100", "|cff40ff40", "|cffff9933"
local SKILL_H = 6
local GAP, AIR = 6, 8 -- under a bar; around the line between the two parts
--------------------------------------------------------------------
-- Numbers and texts
--------------------------------------------------------------------

-- check.Look for where you stand, and: title, maxRank, next = what the next rank takes (skill.NextRank), per = catches for a skill point (nil at the cap), goldPerHour (nil
-- until enough is measured); live = your skill with the best gear and the lure and food that are on now (lureOn, foodOn),
-- percent = the chance with that, own = it comes from your own catches. No percent without a pole or numbers for the water.
function fm.ZoneInfo()
    local _, mapID, zoneName = fm.tally.Zone(true)
    local info = fm.check.Look()
    local sub, subs = GetSubZoneText(), fm.data.SUBZONE_BASE[mapID]
    info.title = subs and subs[sub] and sub or zoneName or "?" -- a sub-zone that asks for a skill of its own
    info.percent = nil
    if info.poleID and info.need then
        info.lureOn, info.foodOn = fm.supply.Working()
        info.live = info.rank + info.gear + info.lureOn + info.foodOn
        local percent, away = fm.skill.Percent(fm.Whereabouts(), info.need, info.live)
        info.percent, info.own = percent, away ~= nil
    end
    local rank, maxRank = fm.skill.Rank()
    if rank then
        info.maxRank, info.next = maxRank, fm.skill.NextRank(rank, maxRank)
        if rank < maxRank then info.per = fm.skill.CatchesFor(rank) end
    end
    if fm.JournalRate and mapID then info.goldPerHour = fm.JournalRate(mapID) end
    return info
end

-- the chance for the heading, "" when it is not known
function fm.ZonePercent(info)
    if not info.percent then return "" end
    local color = info.percent == 100 and GREEN or info.percent >= 50 and GOLD or ORANGE
    return color .. (info.own and "~" or "") .. info.percent .. "%|r"
end

-- the advice of the skill check, gold when there is something to do
function fm.ZoneAdvice(info)
    if info.percent == 100 and (info.state ~= "plain" or info.lureOn > 0) then return L("No fish gets away.") end -- it is on
    local text = fm.check.Hint(info)
    if info.poleID and not info.measured and (info.state == "plain" or info.state == "full") then return text end
    return GOLD .. text .. "|r"
end

local function Tip(owner)
    local info = owner.info
    if not (info and info.rank) then return end
    local lines = { "Chance to land a fish here" }
    if info.live then
        lines[2] = { LF("Fishing %d, gear +%d, lure +%d, food +%d", info.rank, info.gear, info.lureOn, info.foodOn), 0.8, 0.8, 0.8 }
        lines[3] = { LF("Together %d, needed %d", info.live, info.need), 0.8, 0.8, 0.8 }
        if info.skill > info.live and info.live < info.need then lines[4] = { "Pale float: with lure and food from your bags.", 0.8, 0.8, 0.8, true } end
    end
    if info.own or info.measured then lines[#lines + 1] = { "By the table nothing gets away here. What you caught at about this skill says otherwise.", 0.8, 0.8, 0.8, true } end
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
-- The water: the chance now, what makes up your skill, and the bar with the float
--------------------------------------------------------------------

local ROUND = "Interface/CharacterFrame/TempPortraitAlphaMask"
local GLOSS = "Interface/TargetingFrame/UI-StatusBar"
local POND_H, BAR_Y, SLOT, SLOT_GAP, EDGE = 112, 80, 28, 8, 8
local SLIP, FLASH = 0.9, 0.7       -- seconds: the float drifts to a new skill, the green part lights up
local LURE_ICON, FOOD_ICON = 6532, 13930 -- shown grey while there is none: Bright Baubles, Filet of Redgill

-- A fishing float, red over white with a tip, round by a mask.
local function Float(parent, alpha)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(16, 16)
    f:SetAlpha(alpha)
    local function Disc(size, level, r, g, b, half)
        local tex, mask = Colour(f, "ARTWORK", level, r, g, b), f:CreateMaskTexture()
        tex:SetSize(size, half and size / 2 or size)
        tex:SetPoint(half and "TOP" or "CENTER", f, "CENTER")
        mask:SetTexture(ROUND, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetSize(size, size)
        mask:SetPoint("CENTER")
        tex:AddMaskTexture(mask)
    end
    local tip = Colour(f, "ARTWORK", 0, 0.95, 0.93, 0.88)
    tip:SetSize(2, 5)
    tip:SetPoint("BOTTOM", f, "TOP", 0, -1)
    Disc(16, 1, 0.04, 0.03, 0.03)
    Disc(14, 2, 0.86, 0.18, 0.13)
    Disc(14, 3, 0.95, 0.93, 0.88, true)
    return f
end

local function X(pond, value)
    return math.max(0, math.min(1, (value - pond.low) / (pond.high - pond.low))) * pond.bar.width
end

-- a number centred at x of the bar, kept inside it
local function Number(pond, fs, text, x, y)
    fs:SetText(text)
    local half = fs:GetStringWidth()
    half = type(half) == "number" and half / 2 or 0
    fs:ClearAllPoints()
    fs:SetPoint("BOTTOM", pond.bar, "TOPLEFT", math.max(half, math.min(pond.bar.width - half, x)), y)
end

-- the float, its number and the chance at skill `value`; on arrival the chance is the one of `info`
local function DrawFloat(pond, value)
    local info = pond.info
    pond.at, pond.x = value, X(pond, value)
    Number(pond, pond.value, math.floor(value + 0.5), pond.x, 17)
    local arrived = value == pond.to
    pond.percent:SetText(fm.ZonePercent(arrived and info or { percent = fm.skill.Percent(nil, info.need, math.floor(value + 0.5)) }))
end

-- Runs while the block can be seen: the float bobs and drifts, what is missing pulses.
local function Live(pond, dt)
    pond.t = pond.t + dt
    if pond.from then
        pond.slip = pond.slip + dt
        local p = math.min(1, pond.slip / SLIP)
        if p >= 1 then
            if pond.from < pond.info.need and pond.to >= pond.info.need then pond.flash = FLASH end
            pond.from = nil
            DrawFloat(pond, pond.to)
        else
            DrawFloat(pond, pond.from + (pond.to - pond.from) * (1 - (1 - p) ^ 3))
        end
    end
    pond.float:ClearAllPoints()
    pond.float:SetPoint("CENTER", pond.bar, "LEFT", pond.x, 1 + 1.5 * math.sin(pond.t * 2.8))
    if pond.flash then
        pond.flash = pond.flash - dt
        pond.light:SetAlpha(math.max(0, pond.flash / FLASH))
        if pond.flash <= 0 then pond.flash = nil end
    end
    for _, slot in ipairs(pond.slots) do
        if slot.want then slot.rim:SetAlpha(0.65 + 0.35 * math.sin(pond.t * 4)) end
    end
end

-- bonus on now, bonus of the plan; `need`: it is missing. Gold: put it on, grey: nothing there or not needed.
local function FillSlot(slot, icon, on, plan, missing)
    slot.want = missing and plan > on
    local dead = on == 0 and not slot.want
    slot.icon:SetTexture(icon)
    slot.icon:SetDesaturated(dead)
    slot.icon:SetAlpha(dead and 0.4 or 1)
    slot.rim:SetAlpha(1)
    if slot.want then slot.rim:SetColorTexture(1, 0.82, 0, 1) else slot.rim:SetColorTexture(0.40, 0.38, 0.34, 1) end
    slot.text:SetText(dead and GREY .. "-|r" or slot.want and GOLD .. "+" .. plan .. "|r" or "+" .. on)
end

local function FillPond(pond, info, animate)
    local need, live = info.need, info.live
    local short = live < need
    local plan = math.max(live, info.skill)
    local same = pond.info and pond.info.need == need and pond.info.title == info.title
    pond.info = info
    pond.low = math.max(0, need - 110) -- 15 under the skill at which the first fish is landed
    pond.high = math.max(need, plan) + 15
    local half, safe = X(pond, need - 50), X(pond, need)
    Band(pond.bands[1], 0, half)
    Band(pond.bands[2], half, safe)
    Band(pond.bands[3], safe, pond.bar.width)
    Number(pond, pond.need, LF("%d safe", need), safe, -26)
    pond.ghost:SetShown(plan > live and short)
    pond.ghost:ClearAllPoints()
    pond.ghost:SetPoint("CENTER", pond.bar, "LEFT", X(pond, plan), 1)

    local supply, slots = fm.supply, pond.slots
    FillSlot(slots[1], "Interface/Icons/Trade_Fishing", info.rank, 0)
    slots[1].text:SetText(info.rank)
    FillSlot(slots[2], fm.ItemIcon(info.poleID), info.gear, 0)
    FillSlot(slots[3], fm.ItemIcon(info.lureOn > 0 and supply.lureID or info.lureID or LURE_ICON), info.lureOn, info.lure,
        short or info.lureOn == 0 and supply.Luremaster())
    FillSlot(slots[4], fm.ItemIcon(info.foodOn > 0 and supply.foodID or info.foodID or FOOD_ICON), info.foodOn, info.food, short)

    if same and pond.from and pond.to == live then return end -- on its way there
    if animate and same and pond.to ~= live then
        pond.from, pond.to, pond.slip = pond.at, live, 0
        return
    end
    pond.from, pond.to = nil, live
    DrawFloat(pond, live)
end

local function Pond(parent, width)
    local pond = CreateFrame("Frame", nil, parent)
    pond:SetSize(width, POND_H)
    pond.t, pond.x, pond.slots, pond.bands = 0, 0, {}, {}
    local rim = Colour(pond, "BACKGROUND", 0, 0.17, 0.35, 0.44)
    rim:SetAllPoints()
    local water = Colour(pond, "BACKGROUND", 1, 0.06, 0.18, 0.25)
    water:SetPoint("TOPLEFT", 1, -1)
    water:SetPoint("BOTTOMRIGHT", -1, 1)
    if water.SetGradient and CreateColor then -- deeper, darker
        water:SetColorTexture(1, 1, 1, 1)
        water:SetGradient("VERTICAL", CreateColor(0.03, 0.10, 0.16, 1), CreateColor(0.09, 0.27, 0.36, 1))
    end
    pond.percent = pond:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge4")
    pond.percent:SetPoint("TOPLEFT", EDGE + 2, -EDGE)
    local caption = Text(pond, "LEFT")
    caption:SetPoint("TOPLEFT", EDGE + 3, -(EDGE + SLOT + 4))
    caption:SetTextColor(0.62, 0.72, 0.77)
    caption:SetText(L("catch chance"))
    for i = 1, 4 do
        local slot = CreateFrame("Frame", nil, pond)
        slot:SetSize(SLOT, SLOT)
        slot:SetPoint("TOPRIGHT", -(EDGE + 2 + (4 - i) * (SLOT + SLOT_GAP)), -EDGE)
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
        pond.slots[i] = slot
    end
    local bar = Bar(pond, width - 2 * (EDGE + 2), 12)
    bar:SetPoint("TOPLEFT", EDGE + 2, -BAR_Y)
    pond.bar = bar
    for i, c in ipairs({ { 0.80, 0.22, 0.16 }, { 0.95, 0.70, 0.12 }, { 0.25, 0.75, 0.25 } }) do
        pond.bands[i] = bar:CreateTexture(nil, "ARTWORK")
        pond.bands[i]:SetTexture(GLOSS)
        pond.bands[i]:SetVertexColor(c[1], c[2], c[3])
    end
    pond.light = Colour(bar, "ARTWORK", 2, 0.7, 1, 0.7) -- the green part lights up when you reach it
    pond.light:SetAllPoints(pond.bands[3])
    pond.light:SetBlendMode("ADD")
    pond.light:SetAlpha(0)
    pond.ghost, pond.float = Float(bar, 0.45), Float(bar, 1)
    pond.float:SetFrameLevel(pond.ghost:GetFrameLevel() + 1)
    pond.value, pond.need = Text(bar, "CENTER"), Text(bar, "CENTER")
    pond.need:SetTextColor(0.5, 0.88, 0.5)
    pond:SetScript("OnUpdate", Live)
    return pond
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
    block.pond:SetShown(info.live ~= nil)
    if info.live then
        FillPond(block.pond, info, animate)
        y = y + POND_H + AIR
    end
    local advice = fm.ZoneAdvice(info)
    block.advice:SetText(advice)
    y = y + Row(block, block.advice, block.more, y)
    block.click:SetHeight(y)
    local gold = info.goldPerHour
    block.goldLabel:SetShown(gold ~= nil)
    block.gold:SetShown(gold ~= nil)
    if gold then
        block.gold:SetText(fm.ShortMoney(gold, true) .. "/h")
        y = y + 4
        y = y + Row(block, block.goldLabel, block.gold, y)
    end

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
    block.pond = Pond(block, width)
    block.pond:SetPoint("TOPLEFT", 0, -2)
    block.advice, block.more = Text(block, "LEFT"), Text(block, "RIGHT")
    block.more:SetText(GREY .. ">|r") -- a click opens something
    block.goldLabel, block.gold = Text(block, "LEFT"), Text(block, "RIGHT")
    block.goldLabel:SetText(GREY .. L("Your average here") .. "|r")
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
