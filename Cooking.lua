-- Crafting costs in the Blizzard professions window: what one of each reagent costs (vendor or auction house,
-- whichever is cheaper) in its slot, and the sum for the recipe at the bottom.
-- Plan: docs/cooking-plan.md (steps 1 and 2 of 3).

local _, fm = ...
local L, LF = fm.L, fm.LF

local AH_CUT = 0.05
local BASIC = Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic or 1
local SOURCE_NAMES = { vendor = "vendor", ah = "AH" }
local COOKING = Enum and Enum.Profession and Enum.Profession.Cooking or 5

local FISHING = Enum and Enum.Profession and Enum.Profession.Fishing or 10
local ALCHEMY = Enum and Enum.Profession and Enum.Profession.Alchemy or 3
local KINDS = { [COOKING] = "cooking", [ALCHEMY] = "alchemy" } -- the windows whose known recipes are kept

-- the Cooking and the Fishing window (the user's choice), nil for every other profession
local function Profession()
    local info = C_TradeSkillUI.GetBaseProfessionInfo()
    local profession = info and info.profession
    return (profession == COOKING or profession == FISHING) and profession or nil
end

local function Tsm(source, id)
    if type(TSM_API) ~= "table" or type(TSM_API.GetCustomPriceValue) ~= "function" then return nil end
    local ok, price = pcall(TSM_API.GetCustomPriceValue, source, "i:" .. id)
    return ok and type(price) == "number" and price > 0 and price or nil
end

-- What buying one costs: price, "vendor" or "ah", then both prices (nil = unknown). Not fm.worth.Auction: that is
-- what an item sells for, here it is the cheapest listing. ItemSellPrice is what a vendor pays, so it is not used.
function fm.MatPrice(id)
    local vendor = Tsm("VendorBuy", id)
    local auction = Tsm("first(DBMinBuyout, DBMarket)", id)
    if not auction and fm.worth.Auctionator() then
        local ok, price = pcall(Auctionator.API.v1.GetAuctionPriceByItemID, "PylosFishing", id)
        auction = ok and type(price) == "number" and price > 0 and price or nil
    end
    if vendor and (not auction or vendor <= auction) then return vendor, "vendor", vendor, auction end
    if auction then return auction, "ah", vendor, auction end
    return nil
end

-- The Legacy talent Master Chef: each rank is a 10 % chance of an extra result. Found by its spell, the node IDs
-- are not known. Returns rank and max rank; nil when the tree cannot be read.
local MASTER_CHEF, CHANCE_PER_RANK = 1225457, 0.1
local function ReadMasterChef()
    if not (C_Traits and C_Traits.GetConfigIDByTreeID) then return nil end
    local tree = Constants and Constants.LegacyConsts and Constants.LegacyConsts.LEGACY_TREE_PROFESSIONS_ID or 1187
    local config = C_Traits.GetConfigIDByTreeID(tree)
    if not config then return nil end
    local rank, max
    for _, nodeID in ipairs(C_Traits.GetTreeNodes(tree) or {}) do
        local node = C_Traits.GetNodeInfo(config, nodeID)
        for _, entryID in ipairs(node and node.entryIDs or {}) do
            local entry = C_Traits.GetEntryInfo(config, entryID)
            local definition = entry and entry.definitionID and C_Traits.GetDefinitionInfo(entry.definitionID)
            if definition and definition.spellID == MASTER_CHEF then
                local points = node.activeRank or node.currentRank or 0
                if not rank or points > rank then rank, max = points, node.maxRanks end
            end
        end
    end
    return rank, max
end
-- the C_Traits calls can throw (as in Session.lua): a tooltip must not break over it. Kept for 30 s: every recipe of
-- every tooltip asks, and the walk reads the whole talent tree.
local chef, chefAt
function fm.MasterChef()
    local now = GetTime()
    if not chefAt or now - chefAt >= 30 then
        local ok, rank, max = pcall(ReadMasterChef)
        chef, chefAt = ok and { rank, max } or {}, now
    end
    return chef[1], chef[2]
end

-- The costs of a recipe schematic; nil without required reagents. A missing price leaves cost, perPiece and profit
-- nil. Sale and profit are for one craft, perPiece is the cost of one item. Recipes without an item (enchants) have
-- none of these.
function fm.CraftCost(schematic, noBonus) -- noBonus: Master Chef is for cooking only
    if not schematic then return nil end
    local b = { lines = {}, cost = 0 }
    for _, slot in ipairs(schematic.reagentSlotSchematics or {}) do
        local reagent = slot.reagents and slot.reagents[1]
        if slot.reagentType == BASIC and slot.required ~= false and reagent and reagent.itemID then
            local unit, source, vendor, auction = fm.MatPrice(reagent.itemID)
            local line = { id = reagent.itemID, qty = slot.quantityRequired, unit = unit, source = source,
                vendor = vendor, auction = auction }
            b.lines[#b.lines + 1] = line
            b.cost = b.cost and unit and b.cost + unit * line.qty or nil
        end
    end
    if #b.lines == 0 then return nil end
    if schematic.outputItemID then
        b.made = math.max(1, ((schematic.quantityMin or 1) + (schematic.quantityMax or 1)) / 2)
        b.chance = noBonus and 0 or (fm.MasterChef() or 0) * CHANCE_PER_RANK
        -- shortcut: an extra result is taken as a second copy of what was made; if the game test shows +1 item,
        -- the output is made + chance (the same for recipes that make one)
        b.output = b.made * (1 + b.chance)
        b.perPiece = b.cost and b.cost / b.output
        -- auction or vendor, whichever selling gets more (fm.worth.Of); only an auction sale pays the cut
        local value, from = fm.worth.Of(schematic.outputItemID)
        if from then
            b.from = from
            b.sale = value * b.output * (from == "AH" and 1 - AH_CUT or 1)
            b.profit = b.cost and b.sale - b.cost
        end
    end
    return b
end

--------------------------------------------------------------------
-- Known recipes with fish or clam meat (cooking) or three fish (alchemy), for the tooltips of those items. Kept in
-- the account data per character: fm.db.knownRecipes[name-realm] = { name, recipes = { [recipeID] = { prof, out, name,
-- min, max, reagents = { { item, quantity }, ... } } } }, so a tooltip also shows what the other characters can make.
--------------------------------------------------------------------

local function Relevant(id) return fm.data.IS_FISH[id] or fm.data.CLAM_MEAT[id] end

-- name-realm; the name alone where the realm is empty (Forever: GetRealmName() is "")
local function CharKey()
    local name, realm = UnitName("player"), GetRealmName()
    return (realm and realm ~= "") and (name .. "-" .. realm) or name
end

-- the record of this character
local function Mine()
    fm.db.knownRecipes = fm.db.knownRecipes or {}
    local key = CharKey()
    fm.db.knownRecipes[key] = fm.db.knownRecipes[key] or { name = UnitName("player"), recipes = {} }
    return fm.db.knownRecipes[key]
end

local function EachRecipe(fn)
    for key, c in pairs(fm.db and fm.db.knownRecipes or {}) do
        for recipeID, r in pairs(c.recipes) do fn(recipeID, r, key, c) end
    end
end

-- Asks the game for the items the kept recipes make (their names and prices are needed for the tooltips), at login and
-- after every reading.
function fm.PreloadCooking()
    EachRecipe(function(_, r)
        if not fm.GetItemInfo(r.out) then fm.ItemLink(r.out) end -- ItemLink asks for the data
    end)
end

-- Cooking recipes kept per character before the account data existed move over; records kept as "Name-" (empty
-- realm) move to the name.
function fm.MoveCookRecipes()
    for key, c in pairs(fm.db and fm.db.knownRecipes or {}) do
        local bare = key:match("^(.+)%-$")
        if bare and not fm.db.knownRecipes[bare] then
            fm.db.knownRecipes[bare], fm.db.knownRecipes[key] = c, nil
        end
    end
    local old = fm.char and fm.char.cookRecipes
    if not old then return end
    local mine = Mine()
    for recipeID, r in pairs(old) do
        r.prof = "cooking"
        mine.recipes[recipeID] = mine.recipes[recipeID] or r
    end
    fm.char.cookRecipes = nil
end
fm.OnLogin(function() fm.MoveCookRecipes(); fm.PreloadCooking() end)

-- Reads the Cooking or Alchemy window (it must be open): every recipe the character knows with a fish or clam meat
-- (cooking) or one of the three alchemy fish among its reagents. `kind` is "cooking" or "alchemy"; the other kind and
-- the other characters keep what they have.
local function Snapshot(kind)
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
                    local wanted = kind == "cooking" and Relevant(reagent.itemID) or kind == "alchemy" and fm.data.ALCHEMY_FISH[reagent.itemID]
                    hit = hit or wanted and true or false
                end
            end
            if hit then found[recipeID] = { prof = kind, out = s.outputItemID, name = info.name, min = s.quantityMin or 1, max = s.quantityMax or 1, reagents = reagents } end
        end
    end
    local mine = Mine()
    for recipeID, r in pairs(mine.recipes) do
        if r.prof == kind then mine.recipes[recipeID] = nil end
    end
    for recipeID, r in pairs(found) do mine.recipes[recipeID] = r end
    fm.PreloadCooking()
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

-- For a tooltip of a fish or clam meat: a heading and one { left, right } per known recipe of any character that uses
-- it (the result, profit per craft and per piece of this item, as in the Cooking window; the characters that know it
-- stand behind it when this one does not). nil for other items or without a recipe.
function fm.CookLines(itemID)
    if not (itemID and Relevant(itemID)) then return nil end
    local me = CharKey()
    local byRecipe, list = {}, {}
    EachRecipe(function(recipeID, r, key, c)
        for _, reagent in ipairs(r.reagents) do
            if reagent[1] == itemID then
                local e = byRecipe[recipeID]
                if not e then
                    -- the item may not be loaded yet: the name of the recipe stands in (kept at reading, else the
                    -- spell of that name, which the game always knows), and the game is asked for the item
                    local name = fm.GetItemInfo(r.out)
                    if not name then fm.ItemLink(r.out) end
                    local spell = not name and not r.name and C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(recipeID)
                    e = { r = r, qty = reagent[2], name = name or r.name or spell or "...", others = {} }
                    byRecipe[recipeID] = e
                    list[#list + 1] = e
                end
                if key == me then e.mine = true else e.others[#e.others + 1] = c.name end
            end
        end
    end)
    if #list == 0 then return nil end
    table.sort(list, function(a, b) return a.name < b.name end)
    local rows, kinds, kindCount = {}, {}, 0
    for i, e in ipairs(list) do
        local kind = e.r.prof or "cooking"
        if not kinds[kind] then kinds[kind], kindCount = kind, kindCount + 1 end
        local b = fm.CraftCost(Schematic(e.r), kind ~= "cooking")
        local right = L("no price")
        if b and b.profit then
            right = Gain(b.profit)
            if e.qty > 1 then right = right .. " |cff999999(" .. Gain(b.profit / e.qty) .. " " .. L("each") .. ")|r" end
        end
        table.sort(e.others)
        local who = not e.mine and #e.others > 0 and (" |cff999999(" .. table.concat(e.others, ", ") .. ")|r") or ""
        rows[i] = { e.name .. (e.qty > 1 and (" x" .. e.qty) or "") .. who, right }
    end
    local head = kindCount > 1 and "Crafting: profit per craft" or kinds.alchemy and "Alchemy: profit per craft" or "Cooking: profit per craft"
    return L(head), rows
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

local function Money(copper)
    return copper and fm.Money(copper) or ("|cff808080" .. L("no price") .. "|r")
end

local function SlotTooltip(owner)
    local line = owner.line
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine(L("Price for one"))
    GameTooltip:AddDoubleLine(L("Vendor"), Money(line.vendor), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine(L("Auction house"), Money(line.auction), 1, 1, 1, 1, 1, 1)
    GameTooltip:Show()
end

-- The price under the reagent name, inside its slot.
local function SetSlotPrices(form, b)
    local byId = {}
    for _, line in ipairs(b and b.lines or {}) do byId[line.id] = line end
    for slot in form.reagentSlotPool:EnumerateActive() do
        local s = slot.GetReagentSlotSchematic and slot:GetReagentSlotSchematic()
        local reagent = s and s.reagents and s.reagents[1]
        local line = reagent and byId[reagent.itemID]
        local tag = slot.PylosPrice
        if line and slot.Name then
            if not tag then
                tag = CreateFrame("Frame", nil, slot)
                tag.text = tag:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                tag.text:SetPoint("LEFT")
                tag:SetSize(130, 12)
                tag:SetScript("OnEnter", SlotTooltip)
                tag:SetScript("OnLeave", function() GameTooltip:Hide() end)
                slot.PylosPrice = tag
            end
            tag.line = line
            tag:ClearAllPoints()
            -- a two-line name pushes the price further down
            tag:SetPoint("LEFT", slot, "LEFT", 46, slot.Name:GetNumLines() > 1 and -22 or -13)
            tag.text:SetText(line.unit and (Money(line.unit) .. " " .. L(SOURCE_NAMES[line.source])) or Money(nil))
            tag:Show()
        elseif tag then
            tag:Hide()
        end
    end
end

-- Per craft, so it adds up from top to bottom: profit = sale - mats. The cost of one piece stands apart.
local function SummaryRows(b)
    local rows = { { L("Mats"), Money(b.cost) } }
    if b.output then
        local bonus = b.chance > 0 and ("  " .. LF("(Master Chef +%d%%)", math.floor(b.chance * 100 + 0.5))) or ""
        rows[#rows + 1] = { L("Output on average"), ("%g"):format(b.output) .. bonus }
        local where = b.from == "AH" and (" " .. L("(AH, -5%)")) or b.from and (" " .. L("(vendor)")) or ""
        rows[#rows + 1] = { L("Sale") .. where, Money(b.sale) }
        local profit = b.profit
        rows[#rows + 1] = { L("Profit per craft"), not profit and Money(nil)
            or (profit < 0 and "|cffff4040-|r" or "|cff40ff40+|r") .. fm.Money(math.abs(profit)) }
        rows[#rows + 1] = { "", "" }
        rows[#rows + 1] = { L("Cost per piece"), Money(b.perPiece) }
    end
    return rows
end

local scanned = {} -- the windows ("cooking", "alchemy") read since the profession window was opened
local function Attach(form)
    local panel = CreateFrame("Frame", nil, form)
    panel:SetPoint("BOTTOMLEFT", form, "BOTTOMLEFT", 36, 50) -- above "Track Recipe", grows upward
    panel:SetSize(300, 16)
    panel.rows = {}
    panel:Hide()

    -- Init(nil) returns early and leaves the old recipeSchematic behind
    hooksecurefunc(form, "Init", function(_, recipeInfo)
        local profession = recipeInfo and Profession()
        local base = recipeInfo and C_TradeSkillUI.GetBaseProfessionInfo()
        local kind = base and KINDS[base.profession]
        if kind and not scanned[kind] then scanned[kind] = true; pcall(Snapshot, kind) end -- once per opening
        local b = profession and fm.CraftCost(form.recipeSchematic, profession ~= COOKING)
        SetSlotPrices(form, b)
        if not b then panel:Hide() return end
        local rows = SummaryRows(b)
        for i, data in ipairs(rows) do
            local row = panel.rows[i]
            if not row then
                row = { left = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal"),
                    right = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight") }
                row.left:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -(i - 1) * 16)
                row.right:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, -(i - 1) * 16)
                panel.rows[i] = row
            end
            row.left:SetText(data[1])
            row.right:SetText(data[2])
            row.left:Show()
            row.right:Show()
        end
        for i = #rows + 1, #panel.rows do
            panel.rows[i].left:Hide()
            panel.rows[i].right:Hide()
        end
        panel:SetHeight(#rows * 16)
        panel:Show()
    end)
end

if EventUtil then
    EventUtil.ContinueOnAddOnLoaded("Blizzard_Professions", function()
        local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
        if page and page.SchematicForm then Attach(page.SchematicForm) end
        if ProfessionsFrame and ProfessionsFrame.HookScript then
            ProfessionsFrame:HookScript("OnHide", function() scanned = {} end)
        end
    end)
end
