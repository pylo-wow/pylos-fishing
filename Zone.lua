-- Zone block of the fish window: numbers about the zone and your skill, the text line under the bar, and the
-- skill bar itself (colour bands, markers, the slide when a skill point comes in).

local _, fm = ...
local L, LF = fm.L, fm.LF

local GREY = "|cff999999"
local BAR_H = 16
-- colour bands of the bar: dark red (no chance), orange (below 50%), yellow (up to no getaways), green;
-- catch chance inside each band: 5% at the base, +1% per point
local BAND_TEXT = { "<5%", "5-50%", "50-100%", "100%" }
local BAND_COLORS = { { 0.42, 0.17, 0.14 }, { 0.64, 0.38, 0.17 }, { 0.66, 0.60, 0.16 }, { 0.20, 0.47, 0.20 } }
local HALF_CHANCE = 45 -- points above the base where the chance reaches 50%
-- Nat Pagle's quest for Artisan Fishing: Feralas Ahi, Sar'theris Striker, Savage Coast Blue Sailfin, Misty Reed Mahi Mahi
local QUEST_FISH = { 16967, 16968, 16969, 16970 }
local EXPERT_BOOK = 16083 -- Expert Fishing - The Bass and You

-- At the cap of a rank: what raises it, the classic way (Forever may differ: not seen in game yet). nil at 300.
function fm.SkillCapHint(maxRank)
    if maxRank == 75 then return L("Skill cap: a fishing trainer teaches Journeyman Fishing (up to 150).") end
    if maxRank == 150 then
        return LF("Skill cap: the book %s (Booty Bay) teaches Expert Fishing (up to 225).", fm.ItemLink(EXPERT_BOOK))
    end
    if maxRank == 225 then
        local have = 0
        for _, id in ipairs(QUEST_FISH) do if fm.ItemCount(id) > 0 then have = have + 1 end end
        return LF("Skill cap: Nat Pagle's quest (Dustwallow Marsh) teaches Artisan Fishing (up to 300), %d of its 4 fish in the bags.", have)
    end
end

--------------------------------------------------------------------
-- Numbers and text
--------------------------------------------------------------------

-- Everything the block shows, for the zone you are in. Fields stay nil when unknown.
function fm.ZoneInfo()
    local _, mapID, zoneName = fm.tally.Zone(true)
    local info = { title = zoneName or "?" }
    if fm.JournalRate and mapID then info.goldPerHour, info.goldSeconds = fm.JournalRate(mapID) end -- from the journal
    info.bites = fm.bites and fm.bites.ForZone(mapID) -- fish of the night, the day or one season caught here
    local base, noMiss = fm.skill.ZoneNeeds(mapID)
    local skill, rank, maxRank, mod = fm.skill.Total()
    if rank then
        info.skill, info.rank, info.maxRank = skill, rank, maxRank
        info.bonus = (mod or 0) + (fm.rod.bonus or 0)
        info.per, info.own = fm.skill.CatchesFor(rank)
        info.target, info.catches, info.sec = fm.skill.Forecast()
    end
    if base then
        info.base, info.noMiss, info.half = base, noMiss, base + HALF_CHANCE
        info.chance = fm.skill.Odds(mapID)
        info.buffed, info.extra = fm.skill.OddsPrepared(mapID)
    end
    return info
end

-- The one text line under the bar.
function fm.ZoneLines(info)
    local lines = {}
    if not info.base then lines[#lines + 1] = GREY .. L("Zone not in the table") .. "|r" end
    if not info.rank then
        lines[#lines + 1] = GREY .. L("You have not learned Fishing") .. "|r"
        return table.concat(lines, "\n")
    end
    local per = LF("%s~%.1f per point%s|r", GREY, info.per, info.own and "" or (" " .. L("est.")))
    if info.target then
        lines[#lines + 1] = LF("%sTo %d: ~%d catches, ~%s|r%s, |r%s", GREY, info.target, info.catches,
            fm.Duration(info.sec), GREY, per)
    elseif not (info.maxRank and info.rank >= info.maxRank) then
        lines[#lines + 1] = per
    else -- at the cap: what raises it
        local hint = fm.SkillCapHint(info.maxRank)
        if hint then lines[#lines + 1] = GREY .. hint .. "|r" end
    end
    if info.goldPerHour then
        lines[#lines + 1] = LF("%s~|r%s%s per hour here|r", GREY, fm.ShortMoney(info.goldPerHour, true), GREY)
    else
        lines[#lines + 1] = GREY .. L("Gold per hour here: measuring...") .. "|r"
    end
    for _, line in ipairs(info.bites or {}) do lines[#lines + 1] = line end
    return table.concat(lines, "\n")
end

--------------------------------------------------------------------
-- The bar
--------------------------------------------------------------------

local function Marker(bar, layer, r, g, b, a, w, h)
    local tex = bar:CreateTexture(nil, "OVERLAY", nil, layer)
    tex:SetColorTexture(r, g, b, a)
    tex:SetSize(w, h)
    return tex
end

local function Number(bar, r, g, b)
    local fs = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetTextColor(r, g, b)
    return fs
end

-- A bar `width` wide inside `parent`. Place it with SetPoint; fm.ShowZoneSkill fills it.
function fm.CreateZoneBar(parent, width)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetSize(width, BAR_H)
    bar.width = width
    -- light metal frame round a dark inner edge, like the skill-up bars of the crafting window
    local frame = bar:CreateTexture(nil, "BACKGROUND", nil, -3)
    frame:SetPoint("TOPLEFT", -2, 2)
    frame:SetPoint("BOTTOMRIGHT", 2, -2)
    frame:SetColorTexture(0.40, 0.38, 0.34, 1)
    local edge = bar:CreateTexture(nil, "BACKGROUND", nil, -2)
    edge:SetPoint("TOPLEFT", -1, 1)
    edge:SetPoint("BOTTOMRIGHT", 1, -1)
    edge:SetColorTexture(0.05, 0.05, 0.05, 1)
    local back = bar:CreateTexture(nil, "BACKGROUND", nil, -1)
    back:SetAllPoints()
    back:SetColorTexture(0.1, 0.1, 0.1, 1)

    bar.seg, bar.bandText, bar.ticks, bar.tickLines = {}, {}, {}, {}
    for i, c in ipairs(BAND_COLORS) do
        local seg = bar:CreateTexture(nil, "ARTWORK")
        seg:SetColorTexture(c[1], c[2], c[3], 1)
        if seg.SetGradient and CreateColor then -- lighter on top; skipped when the client lacks it
            pcall(seg.SetGradient, seg, "VERTICAL", CreateColor(c[1] * 0.75, c[2] * 0.75, c[3] * 0.75, 1),
                CreateColor(math.min(1, c[1] * 1.15), math.min(1, c[2] * 1.15), math.min(1, c[3] * 1.15), 1))
        end
        bar.seg[i] = seg
        local label = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        label:SetText(BAND_TEXT[i])
        label:SetTextColor(0.92, 0.92, 0.92)
        label:SetShadowColor(0, 0, 0, 1)
        label:SetShadowOffset(1, -1)
        bar.bandText[i] = label
    end
    -- the markers sit above the bar and reach 3 px into it, so they never cover the chance texts
    bar.markBuffOutline = Marker(bar, 5, 0, 0, 0, 0.9, 4, 10)
    bar.markBuff = Marker(bar, 6, 0.65, 0.82, 1, 1, 2, 8)
    bar.markOutline = Marker(bar, 5, 0, 0, 0, 0.9, 4, 10)
    bar.mark = Marker(bar, 7, 1, 1, 1, 1, 2, 8)
    bar.valNow = Number(bar, 1, 1, 1)
    bar.valBuff = Number(bar, 0.7, 0.85, 1)
    bar.gain = Number(bar, 0.3, 1, 0.3)
    bar.gain:Hide()
    for i = 1, 3 do
        local line = bar:CreateTexture(nil, "ARTWORK", nil, 4)
        line:SetColorTexture(0.6, 0.6, 0.6, 0.8)
        line:SetSize(1, 4)
        bar.tickLines[i] = line
        bar.ticks[i] = Number(bar, 0.6, 0.6, 0.6)
    end

    bar:EnableMouse(true)
    bar:SetScript("OnEnter", function(self)
        local i = self.info
        if not (i and i.base) then return end
        local GameTooltip = fm.Tooltip()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L("Skill range of this zone"), 1, 1, 1)
        GameTooltip:AddLine(LF("Red: below 50%% chance. Yellow: from %s (50%%) up. Green: from %s, nothing gets away.", i.half, i.noMiss), 1, 0.82, 0, true)
        GameTooltip:AddLine(LF("Min skill %s, your skill %s", i.base, i.skill or "?") ..
            ((i.extra or 0) > 0 and (", " .. LF("with buffs %s", i.skill + i.extra)) or ""), 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    bar:SetScript("OnLeave", function() fm.HideTooltip() end)
    return bar
end

-- Number `value` above the bar at x; `side` puts it left or right of x when two numbers are close together.
local function PlaceValue(bar, fs, value, x, side)
    fs:ClearAllPoints()
    fs:SetText(math.floor(value + 0.5))
    local w = fs.GetStringWidth and fs:GetStringWidth() or 0
    if side == "left" then fs:SetPoint("BOTTOMRIGHT", bar, "TOPLEFT", math.max(w, x + 3), 7)
    elseif side == "right" then
        if x - 3 + w > bar.width then fs:SetPoint("BOTTOMRIGHT", bar, "TOPLEFT", bar.width, 7) -- stays inside the window
        else fs:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", x - 3, 7) end
    elseif x + w / 2 > bar.width then fs:SetPoint("BOTTOMRIGHT", bar, "TOPLEFT", bar.width, 7)
    elseif x - w / 2 < 0 then fs:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, 7)
    else fs:SetPoint("BOTTOM", bar, "TOPLEFT", x, 7) end
end

local function PlaceMark(bar, mark, outline, x)
    mark:ClearAllPoints()
    mark:SetPoint("BOTTOM", bar, "TOPLEFT", x, -3)
    outline:ClearAllPoints()
    outline:SetPoint("BOTTOM", bar, "TOPLEFT", x, -4)
end

-- Draws the bar for `info` with `current` as your skill. The range runs from a little below the base to a
-- little above the point where nothing gets away or your skill with buffs, whichever is higher.
local function Draw(bar, info, current)
    local W = bar.width
    local withBuffs = current + (info.extra or 0)
    local lo = math.max(0, info.base - 15) -- no skill below 0, starter zones have a base under it
    local hi = math.max(info.noMiss + 15, withBuffs + 5, current + 5)
    local function X(v) return math.max(0, math.min(W, (v - lo) / (hi - lo) * W)) end
    local cuts = { lo, info.base, info.half, info.noMiss, hi }
    for i = 1, 4 do
        local seg, label = bar.seg[i], bar.bandText[i]
        local width = X(cuts[i + 1]) - X(cuts[i])
        seg:ClearAllPoints()
        seg:SetPoint("LEFT", bar, "LEFT", X(cuts[i]), 0)
        seg:SetSize(math.max(1, width), BAR_H)
        seg:SetShown(width >= 1) -- a band all below 0 is not there
        label:ClearAllPoints()
        label:SetPoint("CENTER", seg, "CENTER", 0, 0)
        local w = label:GetStringWidth()
        label:SetShown(width >= 1 and not (type(w) == "number" and w + 1 > width)) -- the chance only when it fits
    end
    local xNow, xBuff = X(current), X(withBuffs)
    bar.xNow = xNow
    local hasBuff = (info.extra or 0) > 0
    local close = hasBuff and math.abs(xBuff - xNow) < 30 -- close marks: the values stand side by side
    PlaceMark(bar, bar.mark, bar.markOutline, xNow)
    PlaceValue(bar, bar.valNow, current, xNow, close and (xNow <= xBuff and "left" or "right") or nil)
    bar.markBuff:SetShown(hasBuff)
    bar.markBuffOutline:SetShown(hasBuff)
    bar.valBuff:SetShown(hasBuff)
    if hasBuff then
        PlaceMark(bar, bar.markBuff, bar.markBuffOutline, xBuff)
        PlaceValue(bar, bar.valBuff, withBuffs, xBuff, close and (xNow <= xBuff and "right" or "left") or nil)
    end
    local marks = { info.base, info.half, info.noMiss }
    for i = 1, 3 do
        bar.ticks[i]:ClearAllPoints()
        bar.ticks[i]:SetPoint("TOP", bar, "BOTTOMLEFT", X(marks[i]), -7)
        bar.ticks[i]:SetText(marks[i])
        bar.tickLines[i]:ClearAllPoints()
        bar.tickLines[i]:SetPoint("TOP", bar, "BOTTOMLEFT", X(marks[i]), -2)
        bar.ticks[i]:SetShown(marks[i] >= lo)
        bar.tickLines[i]:SetShown(marks[i] >= lo)
    end
end

--------------------------------------------------------------------
-- A skill point comes in: the marker slides to the new value (ease-out), the number fades from gold to white,
-- a green "+N" rises beside it. The OnUpdate script only runs while something moves.
--------------------------------------------------------------------

local SLIDE, FLASH, GAIN = 0.45, 0.9, 1.1

local function Step(bar, dt)
    local a = bar.anim
    if a.to then
        a.t = a.t + dt
        local p = math.min(1, a.t / SLIDE)
        a.disp = a.from + (a.to - a.from) * (1 - (1 - p) ^ 3)
        if p >= 1 then a.disp, a.to = a.to, nil end
        Draw(bar, a.info, a.disp)
    end
    a.flash = a.flash + dt
    local k = math.min(1, a.flash / FLASH)
    bar.valNow:SetTextColor(1, 0.82 + 0.18 * k, 0.2 + 0.8 * k)
    a.gainT = a.gainT + dt
    local g = math.min(1, a.gainT / GAIN)
    bar.gain:SetAlpha(1 - g)
    bar.gain:ClearAllPoints()
    local x = bar.xNow or 0
    if x > bar.width - 34 then bar.gain:SetPoint("BOTTOMRIGHT", bar, "TOPLEFT", x - 10, 7 + 6 * g)
    else bar.gain:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", x + 10, 7 + 6 * g) end
    if not a.to and k >= 1 and g >= 1 then
        bar.gain:Hide()
        bar:SetScript("OnUpdate", nil)
    end
end

-- Draws `info` (needs base and skill). With `animate`, a rise of up to 10 points slides; the first draw, a new
-- zone, a hidden bar, a drop and bigger jumps snap to the value.
function fm.ShowZoneSkill(bar, info, animate)
    local a = bar.anim or {}
    bar.anim = a
    bar.info, a.info = info, info
    local target = info.skill
    if not animate or a.base ~= info.base or a.disp == nil or target < a.disp or target - (a.to or a.disp) > 10 then
        a.base, a.disp, a.to = info.base, target, nil
        bar:SetScript("OnUpdate", nil)
        bar.gain:Hide()
        bar.valNow:SetTextColor(1, 1, 1)
        Draw(bar, info, target)
        return
    end
    if target ~= (a.to or a.disp) then
        bar.gain:SetText("+" .. (target - a.disp))
        bar.gain:SetAlpha(1)
        bar.gain:Show()
        a.from, a.to, a.t, a.flash, a.gainT = a.disp, target, 0, 0, 0
        bar:SetScript("OnUpdate", Step)
    end
    Draw(bar, info, a.disp)
end
