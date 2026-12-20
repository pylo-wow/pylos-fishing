-- Offline check of Cooking.lua: cheapest buy price, recipe sum, missing price, enchants, the window hook.
local repo = arg[1]

local prices = { -- [source][item id]
    VendorBuy = { [1] = 400, [2] = 50 },
    ["first(DBMinBuyout, DBMarket)"] = { [1] = 900, [2] = 35, [3] = 1200 },
}
TSM_API = { GetCustomPriceValue = function(source, item) return (prices[source] or {})[tonumber(item:sub(3))] end }

-- any frame or font string: every method returns another one, texts are kept
local texts = {}
local function Widget()
    return setmetatable({}, { __index = function(self, key)
        if key == "SetText" then return function(_, text) texts[#texts + 1] = text end end
        if key == "GetNumLines" then return function() return 1 end end
        if key == "line" or key == "PylosPrice" then return nil end
        return function() return Widget() end
    end })
end
CreateFrame = function() local w = Widget(); w.text = Widget(); return w end

local attach, hook
EventUtil = { ContinueOnAddOnLoaded = function(_, fn) attach = fn end }
hooksecurefunc = function(_, _, fn) hook = fn end

local fm = {
    OnLogin = function() end,
    Money = function(c) return tostring(math.floor(c + 0.5)) end,
    worth = { Auctionator = function() return false end, Of = function(id) if id == 9 then return 1000, "AH" elseif id == 8 then return 500, "vendor" end return 0 end },
    
}
assert(loadfile(repo .. "/Locale.lua"))("PylosFishing", fm)
assert(loadfile(repo .. "/Cooking.lua"))("PylosFishing", fm)

local price, source = fm.MatPrice(1); assert(price == 400 and source == "vendor", "vendor cheaper")
price, source = fm.MatPrice(2); assert(price == 35 and source == "ah", "auction cheaper")
price, source = fm.MatPrice(3); assert(price == 1200 and source == "ah", "auction only")
assert(fm.MatPrice(4) == nil, "unknown")

local function Slot(id, qty, kind)
    return { reagentType = kind or 1, quantityRequired = qty, reagents = { { itemID = id } } }
end
local recipe = { outputItemID = 9, quantityMin = 2, quantityMax = 2,
    reagentSlotSchematics = { Slot(1, 1), Slot(2, 2), Slot(4, 1, 0) } } -- the last one is optional
local b = fm.CraftCost(recipe)
assert(b.cost == 470 and b.perPiece == 235 and b.sale == 1900 and b.profit == 1430, "sum, per piece, sale after cut")
b = fm.CraftCost({ outputItemID = 9, reagentSlotSchematics = { Slot(1, 1), Slot(4, 1) } })
assert(b.cost == nil and b.perPiece == nil and b.profit == nil and b.sale == 950, "a missing price is not 0")
b = fm.CraftCost({ outputItemID = 8, reagentSlotSchematics = { Slot(1, 1) } })
assert(b.sale == 500 and b.profit == 100, "vendor value, no AH cut")
b = fm.CraftCost({ reagentSlotSchematics = { Slot(1, 2) } })
assert(b.cost == 800 and b.perPiece == nil and b.sale == nil, "enchant: sum only")
assert(fm.CraftCost({ outputItemID = 9 }) == nil, "no reagents")

C_Traits = {
    GetConfigIDByTreeID = function() return 1 end,
    GetTreeNodes = function() return { 10, 20 } end,
    GetNodeInfo = function(_, id) return { entryIDs = { id + 1 }, activeRank = id == 20 and 2 or 5, maxRanks = 5 } end,
    GetEntryInfo = function(_, id) return { definitionID = id } end,
    GetDefinitionInfo = function(id) return { spellID = id == 21 and 1225457 or 1 } end,
}
assert(fm.MasterChef() == 2, "rank of the Master Chef node only")
b = fm.CraftCost({ outputItemID = 9, reagentSlotSchematics = { Slot(1, 3) } })
assert(math.abs(b.perPiece - 1000) < 0.001 and b.output == 1.2 and math.abs(b.sale - 1140) < 0.001, "20 % more output")
local slot = Widget()
slot.Name = Widget()
slot.GetReagentSlotSchematic = function() return recipe.reagentSlotSchematics[2] end
local form = Widget()
form.recipeSchematic = recipe
form.reagentSlotPool = { EnumerateActive = function() return pairs({ [slot] = true }) end }
ProfessionsFrame = { CraftingPage = { SchematicForm = form } }
local profession = 5
C_TradeSkillUI = { GetBaseProfessionInfo = function() return { profession = profession } end }
attach()
hook(form, { recipeID = 1 })
local shown = table.concat(texts, "|")
assert(shown:find("35 AH", 1, true) and shown:find("Output on average|2.4  (Master Chef +20%)|Sale (AH, -5%)|2280|Profit per craft", 1, true), shown)
hook(form, nil)
profession, texts = 10, {} -- fishing: shown, without Master Chef
hook(form, { recipeID = 1 })
local fishing = table.concat(texts, "|")
assert(fishing:find("Output on average|2|", 1, true) and not fishing:find("Master Chef", 1, true), fishing)
profession, texts = 1, {}
hook(form, { recipeID = 1 })
assert(#texts == 0, "other professions: nothing shown")
print("cooking tests ok")
