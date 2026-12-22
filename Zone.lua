-- Zone block of the fish window: does a fish get away here, and what helps? How far is the fishing skill? Every row is
-- there only while it has something to say. The chance and the advice are those of the skill check (SkillCheck.lua).

local _, fm = ...
local L, LF = fm.L, fm.LF

local GREY, GOLD, GREEN, ORANGE = "|cff999999", "|cffffd100", "|cff40ff40", "|cffff9933"
local CHANCE_H, SKILL_H = 12, 6
local GAP, AIR = 6, 8 -- under a bar; around the line between the two parts
-- Nat Pagle's quest for Artisan Fishing: Feralas Ahi, Sar'theris Striker, Savage Coast Blue Sailfin, Misty Reed Mahi Mahi
local QUEST_FISH = { 16967, 16968, 16969, 16970 }
local EXPERT_BOOK = 16083 -- Expert Fishing - The Bass and You

-- At the cap of a rank: what raises it, the classic way (Forever may differ: not seen in game yet). nil at 300.
local function CapHint(maxRank)
    if maxRank == 75 then return L("Rank full: a fishing trainer teaches the next one") end
    if maxRank == 150 then return LF("Rank full: the book %s from Booty Bay", fm.ItemLink(EXPERT_BOOK)) end
    if maxRank == 225 then
        local have = 0
        for _, id in ipairs(QUEST_FISH) do if fm.ItemCount(id) > 0 then have = have + 1 end end
        return LF("Rank full: Nat Pagle's quest in Dustwallow Marsh, %d of 4 fish", have)
    end
end

--------------------------------------------------------------------
-- Numbers and texts
--------------------------------------------------------------------

-- check.Look for where you stand, and: title, maxRank, per = catches for a skill point (nil at the cap), goldPerHour (nil
-- until enough is measured)
function fm.ZoneInfo()
    local _, mapID, zoneName = fm.tally.Zone(true)
    local info = fm.check.Look()
    local sub, subs = GetSubZoneText(), fm.data.SUBZONE_BASE[mapID]
    info.title = subs and subs[sub] and sub or zoneName or "?" -- a sub-zone that asks for a skill of its own
    if not info.poleID then info.percent = nil end
    local rank, maxRank = fm.skill.Rank()
    if rank then
        info.maxRank = maxRank
        if rank < maxRank then info.per = fm.skill.CatchesFor(rank) end
    end
    if fm.JournalRate and mapID then info.goldPerHour = fm.JournalRate(mapID) end
    return info
end

-- the chance for the heading, "" when it is not known
function fm.ZonePercent(info)
    if not info.percent then return "" end
    local color = info.percent == 100 and GREEN or info.percent >= 50 and GOLD or ORANGE
    return color .. (info.measured and "~" or "") .. info.percent .. "%|r"
end

local function Missing(info)
    local way = info.way or {}
    if way.line then return L("put the fishing line on your pole") end
    if way.gear then return L("you need better gear") end
    if not way.bank then return L("raise your fishing skill first") end
    if #way.bank > 0 then return L("your bank has something") end
    if way.lure and way.food then return LF("buy a lure (+%d) and food (+%d)", way.lure, way.food) end
    return way.lure and LF("buy a lure (+%d)", way.lure) or LF("buy food (+%d)", way.food)
end

-- the one line: what helps against fish that get away, or what is enough here
function fm.ZoneAdvice(info)
    local s, lure, food = info.state, info.lure, info.food
    if s == "unlearned" then return GOLD .. L("A fishing trainer teaches you.") .. "|r" end
    if not info.poleID then return GOLD .. L("You need a fishing pole first.") .. "|r" end
    if s == "unknown" then return GREY .. L("Zone not in the table") .. "|r" end
    local m = info.measured
    if m then return GOLD .. LF("%d of %d fish got away at this skill", m.away, m.hooked) .. "|r" end
    if s == "part" then return GOLD .. LF("%d skill points missing: %s", info.need - info.skill, Missing(info)) .. "|r" end
    if s == "plain" then return L(fm.supply.Luremaster() and "Use any lure for extra fish" or "No lure needed") end -- the talent: a chance of an extra fish while a lure is on
    if food == 0 then return LF("You need a lure (+%d)", lure) end
    if lure == 0 then return LF("You need food (+%d)", food) end
    return LF("You need a lure (+%d) and food (+%d)", lure, food)
end

local function Tip(owner)
    local info = owner.info
    if not (info and info.rank) then return end
    local lines = { "Chance to land a fish here", { LF("Fishing %d, gear +%d, lure +%d, food +%d", info.rank, info.gear, info.lure, info.food), 0.8, 0.8, 0.8 } }
    if info.need then lines[#lines + 1] = { LF("Together %d, needed %d", info.skill, info.need), 0.8, 0.8, 0.8 } end
    if (info.percent or 100) < 100 and not info.measured then lines[#lines + 1] = { "Gold: your skill with gear. Blue: what lure and food from your bags add.", 0.8, 0.8, 0.8, true } end
    if info.measured then lines[#lines + 1] = { "By the table nothing gets away here. What you caught at about this skill says otherwise.", 0.8, 0.8, 0.8, true } end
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

-- a coloured piece of `bar` from share `from` to share `to`
local function Piece(bar, tex, from, to)
    from, to = math.max(0, math.min(1, from)), math.max(0, math.min(1, to))
    tex:ClearAllPoints()
    tex:SetPoint("TOPLEFT", from * bar.width, 0)
    tex:SetPoint("BOTTOMLEFT", from * bar.width, 0)
    tex:SetWidth(math.max(1, (to - from) * bar.width))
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

-- A skill point comes in: the bar slides to it and a green "+1" rises. The OnUpdate script only runs while it moves.
local SLIDE, RISE = 0.45, 1.1

local function DrawSkill(block, rank, maxRank)
    local bar, low = block.skill, maxRank - 75 -- a rank of the profession is 75 points
    local share = (rank - low) / (maxRank - low)
    Piece(bar, bar.fill, 0, share)
    bar.x = math.max(1, math.min(1, share) * bar.width)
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
    local water, percent = block.water, info.percent
    water.info = info
    local y = 2
    local open = percent ~= nil and percent < 100 -- fish get away
    block.chance:SetShown(open)
    if open then
        local own = info.measured and percent or math.max(0, percent - info.lure - info.food)
        Piece(block.chance, block.chance.own, 0, own / 100)
        Piece(block.chance, block.chance.more, own / 100, percent / 100)
        y = y + CHANCE_H + GAP
    end
    block.advice:SetText(fm.ZoneAdvice(info))
    y = y + Row(block, block.advice, block.more, y)
    local gold = info.goldPerHour
    block.goldLabel:SetShown(gold ~= nil)
    block.gold:SetShown(gold ~= nil)
    if gold then
        block.gold:SetText(fm.ShortMoney(gold, true) .. "/h")
        y = y + 4
        y = y + Row(block, block.goldLabel, block.gold, y)
    end
    water:SetHeight(y)

    local cap = info.maxRank and not info.per and CapHint(info.maxRank)
    local learning = (info.per or cap) and true or false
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
        block.rank:SetText(cap and GOLD .. cap .. "|r" or LF("Fishing %d of %d", info.rank, info.maxRank))
        block.pace:SetText(cap and GREY .. info.rank .. "/" .. info.maxRank .. "|r" or GREY .. LF("a point every ~%d catches", math.max(1, math.floor(info.per + 0.5))) .. "|r")
        y = y + Row(block, block.rank, block.pace, y)
    end
    block:SetHeight(y)
    block.height = y
end

-- The block, `width` wide, in `parent`; block.Fill(info, animate) fills it, block.height is its height then.
function fm.CreateZoneBlock(parent, width)
    local block = CreateFrame("Frame", nil, parent)
    block:SetSize(width, 1)
    block.width = width
    local water = CreateFrame("Button", nil, block)
    water:SetPoint("TOPLEFT")
    water:SetPoint("TOPRIGHT")
    water:SetScript("OnClick", function() fm.OpenSkillCheck() end)
    water:RegisterForDrag("LeftButton") -- the window can be moved here too
    for _, name in ipairs({ "OnDragStart", "OnDragStop" }) do
        water:SetScript(name, function() parent:GetScript(name)(parent) end)
    end
    water:SetScript("OnEnter", Tip)
    water:SetScript("OnLeave", function() fm.HideTooltip() end)
    block.water = water
    block.chance = Bar(block, width, CHANCE_H)
    block.chance:SetPoint("TOPLEFT", 0, -2)
    block.chance.own = Colour(block.chance, "ARTWORK", 0, 0.72, 0.56, 0.17)
    block.chance.more = Colour(block.chance, "ARTWORK", 0, 0.31, 0.50, 0.72)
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
    block.Fill = function(info, animate) Fill(block, info, animate) end
    return block
end
