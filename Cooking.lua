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
function fm.MasterChef()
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

local function Attach(form)
    local panel = CreateFrame("Frame", nil, form)
    panel:SetPoint("BOTTOMLEFT", form, "BOTTOMLEFT", 36, 50) -- above "Track Recipe", grows upward
    panel:SetSize(300, 16)
    panel.rows = {}
    panel:Hide()

    -- Init(nil) returns early and leaves the old recipeSchematic behind
    hooksecurefunc(form, "Init", function(_, recipeInfo)
        local profession = recipeInfo and Profession()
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
    end)
end
