local function patch(file, fn)
    local f = io.open(file, "rb"); local s = f:read("*a"); f:close()
    local function rep(old, new) local a, b = s:find(old, 1, true); assert(a, file .. ": " .. old); s = s:sub(1, a - 1) .. new .. s:sub(b + 1) end
    fn(rep, function() return s end)
    local o = io.open(file, "wb"); o:write(s); o:close()
end
patch("Data.lua", function(rep)
    rep([[data.IS_FISH = Set(data.FISH)
]], [[data.IS_FISH = Set(data.FISH)
-- the clam meat of the clams (cooking reagents, checked in the client data)
data.CLAM_MEAT = Set({ 4655, 5503, 5504, 7974, 15924 })
]])
end)
patch("Cooking.lua", function(rep)
    rep([[local function Money(copper)]], [[--------------------------------------------------------------------
-- Known recipes with fish or clam meat, for the tooltips of those items
--------------------------------------------------------------------

local function Relevant(id) return fm.data.IS_FISH[id] or fm.data.CLAM_MEAT[id] end

-- Reads the Cooking window (it must be open): every recipe the character knows with a fish or clam meat among its
-- reagents, kept per character as { out = item made, min, max, reagents = { { item, quantity }, ... } }.
local function Snapshot()
    local ids = C_TradeSkillUI.GetAllRecipeIDs and C_TradeSkillUI.GetAllRecipeIDs()
    if not ids or #ids == 0 then return end -- not loaded yet: keep what we have
    local found = {}
    for _, recipeID in ipairs(ids) do
        local info = C_TradeSkillUI.GetRecipeInfo(recipeID)
        local s = info and info.learned and C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
        if s and s.outputItemID then
            local reagents, hit = {}, false
            for _, slot in ipairs(s.reagentSlotSchematics or {}) do
                local reagent = slot.reagents and slot.reagents[1]
                if slot.reagentType == BASIC and slot.required ~= false and reagent and reagent.itemID then
                    reagents[#reagents + 1] = { reagent.itemID, slot.quantityRequired }
                    hit = hit or Relevant(reagent.itemID) and true or false
                end
            end
            if hit then found[recipeID] = { out = s.outputItemID, min = s.quantityMin or 1, max = s.quantityMax or 1, reagents = reagents } end
        end
    end
    fm.char.cookRecipes = found
end

-- The kept recipe as a schematic for fm.CraftCost.
local function Schematic(r)
    local slots = {}
    for _, reagent in ipairs(r.reagents) do
        slots[#slots + 1] = { reagentType = BASIC, required = true, quantityRequired = reagent[2], reagents = { { itemID = reagent[1] } } }
    end
    return { outputItemID = r.out, quantityMin = r.min, quantityMax = r.max, reagentSlotSchematics = slots }
end

local function Gain(copper)
    return (copper < 0 and "|cffff4040-|r" or "|cff40ff40+|r") .. fm.Money(math.abs(copper))
end

-- For a tooltip of a fish or clam meat: a heading and one { left, right } per known recipe that uses it (the result,
-- profit per craft and per piece of this item, as in the Cooking window). nil for other items or without a recipe.
function fm.CookLines(itemID)
    if not (itemID and Relevant(itemID)) then return nil end
    local list = {}
    for _, r in pairs(fm.char and fm.char.cookRecipes or {}) do
        for _, reagent in ipairs(r.reagents) do
            if reagent[1] == itemID then list[#list + 1] = { r = r, qty = reagent[2], name = fm.GetItemInfo(r.out) or "..." } end
        end
    end
    if #list == 0 then return nil end
    table.sort(list, function(a, b) return a.name < b.name end)
    local rows = {}
    for i, e in ipairs(list) do
        local b = fm.CraftCost(Schematic(e.r))
        local right = L("no price")
        if b and b.profit then
            right = Gain(b.profit)
            if e.qty > 1 then right = right .. " |cff999999(" .. Gain(b.profit / e.qty) .. " " .. L("each") .. ")|r" end
        end
        rows[i] = { e.name .. (e.qty > 1 and (" x" .. e.qty) or ""), right }
    end
    return L("Cooking: profit per craft"), rows
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
        pcall(function()
            local head, rows = fm.CookLines(data and data.id)
            if not head then return end
            tooltip:AddLine(" ")
            tooltip:AddLine(head, 1, 0.82, 0)
            for _, row in ipairs(rows) do tooltip:AddDoubleLine(row[1], row[2], 1, 1, 1, 1, 1, 1) end
        end)
    end)
end

local function Money(copper)]])
    rep([[        local profession = recipeInfo and Profession()
        local b = profession]], [[        local profession = recipeInfo and Profession()
        if profession == COOKING and not scanned then scanned = true; pcall(Snapshot) end -- once per opening
        local b = profession]])
    rep([[local function Attach(form)]], [[local scanned -- the Cooking window was read since it was opened
local function Attach(form)]])
    rep([[        if page and page.SchematicForm then Attach(page.SchematicForm) end]], [[        if page and page.SchematicForm then Attach(page.SchematicForm) end
        if ProfessionsFrame and ProfessionsFrame.HookScript then
            ProfessionsFrame:HookScript("OnHide", function() scanned = false end)
        end]])
end)
patch("Look.lua", function(rep)
    rep([[        GameTooltip:AddLine(fm.L(line[1]), line[2] or 1, line[3] or 1, line[4] or 1, line[5])
    end
    GameTooltip:Show()]], [[        if line[6] then -- a text at the right
            GameTooltip:AddDoubleLine(fm.L(line[1]), line[6], line[2] or 1, line[3] or 1, line[4] or 1, 1, 1, 1)
        else
            GameTooltip:AddLine(fm.L(line[1]), line[2] or 1, line[3] or 1, line[4] or 1, line[5])
        end
    end
    GameTooltip:Show()]])
    rep([[-- Shows a tooltip at `owner`: lines = { title, { text, r, g, b, wrap }, ... }; a string line is white.]], [[-- Shows a tooltip at `owner`: lines = { title, { text, r, g, b, wrap, right text }, ... }; a string line is white.]])
end)
patch("Panel.lua", function(rep)
    rep([[        lines[#lines + 1] = grey(L("Shift-click: link in the chat."))]], [[        lines[#lines + 1] = grey(L("Shift-click: link in the chat."))
        local head, cook = fm.CookLines and fm.CookLines(row.id)
        if head then -- what cooking it would bring
            lines[#lines + 1] = { head, 1, 0.82, 0, true }
            for _, c in ipairs(cook) do lines[#lines + 1] = { c[1], 1, 1, 1, false, c[2] } end
        end]])
end)
patch("Journal.lua", function(rep)
    rep([[        GameTooltip:AddLine(nextTier and LF("%s at %d", L(nextTier.name), nextTier.n) or L("Complete"), 0.8, 0.8, 0.8)
    end]], [[        GameTooltip:AddLine(nextTier and LF("%s at %d", L(nextTier.name), nextTier.n) or L("Complete"), 0.8, 0.8, 0.8)
        local head, cook = fm.CookLines and fm.CookLines(c.id)
        if head then -- what cooking it would bring
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(head, 1, 0.82, 0)
            for _, row in ipairs(cook) do GameTooltip:AddDoubleLine(row[1], row[2], 1, 1, 1, 1, 1, 1) end
        end
    end]])
end)
patch("Locales/deDE.lua", function(rep)
    rep([[de["Casts"] = "Würfe"
]], [[de["Casts"] = "Würfe"
de["Cooking: profit per craft"] = "Kochen: Gewinn je Herstellung"
de["each"] = "je Stück"
]])
end)
