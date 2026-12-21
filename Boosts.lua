-- Boosts.lua: a page of the extra window (Extras.lua) with every fishing skill boost: poles and gear (worn or in the bags),
-- lures and fishing food in the bags, each with its bonus and whether it is active now. A row is an icon and two lines of text.
local _, fm = ...
local L, LF = fm.L, fm.LF

local TOP, ROW_H, BOTTOM, PAD, ICON = 4, 34, 6, 12, 26
local GREEN, YELLOW, RED, GREY = "|cff40ff40", "|cffffd100", "|cffff6040", "|cff999999"
local UNKNOWN = "Interface/Icons/INV_Misc_QuestionMark"
local boosts = {}
fm.boostsPage = boosts

local page = { rows = {} }

local function SetRow(i, icon, title, state, faint)
    local row = page.rows[i]
    if not row then
        row = { icon = page.content:CreateTexture(nil, "ARTWORK"), text = page.content:CreateFontString(nil, "OVERLAY", "GameFontHighlight") }
        row.icon:SetSize(ICON, ICON)
        row.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
        row.text:SetJustifyH("LEFT")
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
    row.icon:SetAlpha(faint and 0.6 or 1)
    row.text:SetText(title .. "\n" .. state)
    row.icon:Show(); row.text:Show()
end

local KIND_ORDER = { pole = 1, gear = 2, lure = 3, food = 4 }

-- { { id, bonus, kind, state = "active" | "idle" | "locked", detail }, ... }: poles, gear, lures, food; the strongest first in each
function boosts.List()
    local list = {}
    for _, item in ipairs(fm.rod and fm.rod.FishingItems and fm.rod.FishingItems() or {}) do
        list[#list + 1] = { id = item.id, bonus = item.bonus, kind = item.kind, state = item.worn and "active" or "idle" }
    end
    local rank = fm.skill and fm.skill.Rank and fm.skill.Rank()
    local supply = fm.supply
    for id, bonus in pairs(fm.data.LURES) do
        if fm.ItemCount(id) > 0 then
            local need = fm.data.LURE_MIN_SKILL[id] or 1
            local state, detail = "idle", nil
            if rank and rank < need then
                state, detail = "locked", need
            elseif supply and supply.lureID == id and supply.lureSeconds then
                state, detail = "active", supply.lureSeconds
            end
            list[#list + 1] = { id = id, bonus = bonus, kind = "lure", state = state, detail = detail }
        end
    end
    local foodOn = supply and supply.FoodOn and supply.FoodOn()
    local left = supply and supply.FoodTimer and supply.FoodTimer()
    for id, food in pairs(fm.data.FOODS) do
        if fm.ItemCount(id) > 0 then
            local active = foodOn and (supply.foodID == id or supply.foodID == nil)
            list[#list + 1] = { id = id, bonus = food[1], kind = "food", state = active and "active" or "idle", detail = active and left or nil }
        end
    end
    table.sort(list, function(a, b)
        if a.kind ~= b.kind then return KIND_ORDER[a.kind] < KIND_ORDER[b.kind] end
        if a.bonus ~= b.bonus then return a.bonus > b.bonus end
        return a.id < b.id
    end)
    return list
end

local function Draw()
    local list = boosts.List()
    if #list == 0 then
        SetRow(1, "Interface/Icons/Trade_Fishing", GREY .. L("No fishing gear, lures or food") .. "|r", "", true)
        for i = 2, #page.rows do page.rows[i].icon:Hide(); page.rows[i].text:Hide() end
        return TOP + ROW_H + BOTTOM
    end
    for i, e in ipairs(list) do
        local gear = e.kind == "pole" or e.kind == "gear" -- worn or not, one piece
        local title = (fm.ItemName(e.id) or "...") .. " " .. GREY .. (gear and "" or ("x" .. fm.ItemCount(e.id) .. "  ")) .. (e.bonus > 0 and ("+" .. e.bonus) or "") .. "|r"
        local state
        if gear then
            state = e.state == "active" and (GREEN .. L("Worn") .. "|r") or (YELLOW .. L("In the bags") .. "|r")
        elseif e.state == "active" then
            state = GREEN .. L("Active") .. "|r" .. (type(e.detail) == "number" and (" " .. GREY .. "(" .. fm.Duration(e.detail) .. ")|r") or "")
        elseif e.state == "locked" then
            state = RED .. LF("Needs fishing skill %d", e.detail) .. "|r"
        else
            state = YELLOW .. L("Not active") .. "|r"
        end
        SetRow(i, fm.ItemIcon(e.id), title, state, e.state ~= "active")
    end
    for i = #list + 1, #page.rows do page.rows[i].icon:Hide(); page.rows[i].text:Hide() end
    return TOP + #list * ROW_H + BOTTOM
end

fm.extras.Add{ key = "boosts", name = "Fishing skill boosts", icon = "Interface/Icons/INV_Misc_Food_26",
    visible = function() return true end, Build = function(content) page.content = content end,
    Draw = Draw }
