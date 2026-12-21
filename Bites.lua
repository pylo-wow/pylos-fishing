-- Bites.lua: fish that bite only at some hours of the server day or in one half of the year. The cycles are the
-- classic ones as vmangos has them (docs row 137); whether Forever keeps them is not seen yet (the catch hours are
-- recorded, Stats.lua). Shown in the zone block for the timed fish caught in that zone, and in the tooltips of them.
local _, fm = ...
local L, LF = fm.L, fm.LF
local bites = {}
fm.bites = bites

-- hours of the server clock the fish bites, from (inclusive) to (exclusive); to < from runs over midnight
local HOURS = {
    [13760] = { 6, 24 }, -- Raw Sunscale Salmon
    [13757] = { 6, 24 }, -- Lightning Eel
    [13759] = { 18, 12 }, -- Raw Nightfin Snapper
    [13890] = { 18, 12 }, -- Raw Plated Armorfish
}
-- the half of the year: from month, day to month, day (exclusive)
local SEASON = {
    [13756] = { 3, 20, 9, 20 }, -- Raw Summer Bass
    [13755] = { 9, 20, 3, 20 }, -- Raw Winter Squid
}
bites.HOURS, bites.SEASON = HOURS, SEASON
bites.ORDER = { 13759, 13890, 13760, 13757, 13756, 13755 } -- night, day, summer, winter: the order of the page

local function Within(now, from, to)
    if from < to then return now >= from and now < to end
    return now >= from or now < to
end

local function Day(day, month)
    local names = CALENDAR_FULLDATE_MONTH_NAMES
    return LF("%d %s", day, names and names[month] or tostring(month))
end

-- Whether fish `id` bites now and the time that ends it or starts it ("until 12:00", "from 20 March"); nil for a fish
-- without a time, or when the clock cannot be read.
function bites.Now(id)
    local span = HOURS[id]
    if span then
        local hour = GetGameTime and GetGameTime()
        if not hour or fm.IsHidden(hour) then return nil end
        if Within(hour, span[1], span[2]) then return true, LF("until %d:00", span[2] % 24) end
        return false, LF("from %d:00", span[1])
    end
    local season = SEASON[id]
    if season then
        local cal = C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime and C_DateAndTime.GetCurrentCalendarTime()
        if not (cal and cal.month and cal.monthDay) then return nil end
        local today = cal.month * 100 + cal.monthDay
        if Within(today, season[1] * 100 + season[2], season[3] * 100 + season[4]) then
            return true, L("until") .. " " .. Day(season[4], season[3])
        end
        return false, L("from") .. " " .. Day(season[2], season[1])
    end
end

-- One line for a tooltip: "Bites now (until 12:00)" in green or "Not biting now (from 18:00)" in orange; nil without a time.
function bites.Line(id)
    local on, when = bites.Now(id)
    if on == nil then return nil end
    local head = on and ("|cff40ff40" .. L("Bites now") .. "|r") or ("|cffff9933" .. L("Not biting now") .. "|r")
    return head .. " |cff999999(" .. when .. ")|r"
end

-- The timed fish caught in zone `mapID` (the journal), one line each "Name: Bites now (until 12:00)"; nil without.
function bites.ForZone(mapID)
    if not (mapID and fm.JournalZoneItems) then return nil end
    local out = {}
    for id in pairs(fm.JournalZoneItems(mapID)) do
        local line = bites.Line(id)
        if line then out[#out + 1] = (fm.ItemName(id) or "...") .. ": " .. line end
    end
    table.sort(out)
    return #out > 0 and out or nil
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
        pcall(function()
            local line = data and bites.Line(data.id)
            if line then tooltip:AddLine(line) end
        end)
    end)
end
