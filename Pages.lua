-- Pages.lua: two small pages of the extra window (Extras.lua), made of rows with an icon and a line of text:
-- "Biting now" (the fish that bite only at some hours or in one season, Bites.lua) and "Skill path" (what raises the
-- fishing skill at each cap: trainer, book, Nat Pagle's quest with its four fish).
local _, fm = ...
local L, LF = fm.L, fm.LF

local TOP, ROW_H, BOTTOM, PAD, ICON = 4, 30, 6, 12, 20
local UNKNOWN = "Interface/Icons/INV_Misc_QuestionMark"
local FISHING = "Interface/Icons/Trade_Fishing"
local GREEN, YELLOW, GREY = "|cff40ff40", "|cffffd100", "|cff999999"

-- a page made of rows: SetRow(page, i, icon, text) shows row i, Finish(page, n) hides the rest and gives the height
local function SetRow(page, i, icon, text, faint)
    local row = page.rows[i]
    if not row then
        row = { icon = page.content:CreateTexture(nil, "ARTWORK"), text = page.content:CreateFontString(nil, "OVERLAY", "GameFontHighlight") }
        row.icon:SetSize(ICON, ICON)
        row.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
        row.text:SetJustifyH("LEFT")
        row.text:SetPoint("RIGHT", page.content, "RIGHT", -PAD, 0)
        page.rows[i] = row
    end
    local y = -(TOP + (i - 1) * ROW_H)
    row.icon:ClearAllPoints()
    row.icon:SetPoint("TOPLEFT", page.content, "TOPLEFT", PAD, y - 3)
    row.text:ClearAllPoints()
    row.text:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
    row.text:SetPoint("RIGHT", page.content, "RIGHT", -PAD, 0)
    row.icon:SetTexture(icon or UNKNOWN)
    if row.icon.SetDesaturated then row.icon:SetDesaturated(faint and true or false) end
    row.icon:SetAlpha(faint and 0.5 or 1)
    row.text:SetText(text)
    row.icon:Show(); row.text:Show()
end

local function Finish(page, n)
    for i = n + 1, #page.rows do page.rows[i].icon:Hide(); page.rows[i].text:Hide() end
    return TOP + n * ROW_H + BOTTOM
end

local function NewPage() return { rows = {} } end

---------------------------------------------------------------- biting now

local biting = NewPage()

local function Clock()
    if not GetGameTime then return nil end
    local hour, minute = GetGameTime() -- (an "and" would keep only the first value)
    if type(hour) ~= "number" or fm.IsHidden(hour) then return nil end
    return ("%02d:%02d"):format(hour, type(minute) == "number" and minute or 0)
end

local function DrawBiting()
    local list = fm.bites.ORDER
    local n = 1
    local clock = Clock()
    SetRow(biting, 1, "Interface/Icons/INV_Misc_PocketWatch_01", GREY .. (clock and LF("Server time %s", clock) or L("Server time unknown")) .. "|r")
    for _, id in ipairs(list) do
        n = n + 1
        local on = fm.bites.Now(id)
        SetRow(biting, n, fm.ItemIcon(id), (fm.ItemName(id) or "...") .. "\n" .. (fm.bites.Line(id) or GREY .. L("Time unknown") .. "|r"), on == false)
    end
    return Finish(biting, n)
end

---------------------------------------------------------------- skill path

local path = NewPage()
local BOOK = 16083 -- Expert Fishing - The Bass and You
local QUEST_FISH = { 16967, 16968, 16969, 16970 }
-- cap: the rank limit this step lifts, up: the new limit
local STEPS = {
    { cap = 75, up = 150, text = "A fishing trainer: Journeyman Fishing", icon = FISHING },
    { cap = 150, up = 225, text = "The book Expert Fishing (Booty Bay)", item = BOOK },
    { cap = 225, up = 300, text = "Nat Pagle in Dustwallow Marsh: Artisan Fishing", icon = FISHING },
}
fm.skillPath = { STEPS = STEPS, QUEST_FISH = QUEST_FISH }

local function DrawPath()
    local _, rank, maxRank = fm.skill.Total()
    local n = 1
    if not rank then
        SetRow(path, 1, FISHING, GREY .. L("You have not learned Fishing") .. "|r")
        return Finish(path, 1)
    end
    SetRow(path, 1, FISHING, LF("Fishing %d of %d", rank, maxRank or rank))
    for _, step in ipairs(STEPS) do
        local done, now = (maxRank or 0) >= step.up, maxRank == step.cap
        n = n + 1
        local mark = done and (GREEN .. "OK|r ") or now and (YELLOW .. ">|r ") or (GREY .. "-|r ")
        local text = L(step.text) .. " " .. GREY .. LF("(to %d)", step.up) .. "|r"
        SetRow(path, n, step.item and fm.ItemIcon(step.item) or step.icon, mark .. (done and (GREY .. text .. "|r") or text), not now and not done)
        if now and step.up == 300 then -- the four fish of the quest
            for _, id in ipairs(QUEST_FISH) do
                n = n + 1
                local have = fm.ItemCount(id) > 0
                SetRow(path, n, fm.ItemIcon(id), "    " .. (have and GREEN or GREY) .. (fm.ItemName(id) or "...") .. (have and "  OK" or "") .. "|r", not have)
            end
        end
    end
    if (maxRank or 0) >= 300 then
        n = n + 1
        SetRow(path, n, FISHING, GREEN .. L("Artisan Fishing learned") .. "|r")
    end
    return Finish(path, n)
end

---------------------------------------------------------------- registration


fm.extras.Add{ key = "bites", name = "Biting now", icon = "Interface/Icons/INV_Misc_PocketWatch_01",
    visible = function() return fm.bites ~= nil end, Build = function(content) biting.content = content end,
    Draw = function() return DrawBiting() end }
fm.extras.Add{ key = "skillpath", name = "Skill path", icon = FISHING,
    visible = function() return fm.skill ~= nil end, Build = function(content) path.content = content end,
    Draw = function() return DrawPath() end }
