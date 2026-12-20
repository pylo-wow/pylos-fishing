-- Offline check of Cooking.lua: cheapest buy price, recipe sum, missing price, enchants, the window hook.
local repo = arg[1]
local clock = 0 -- Master Chef is read again after 30 s
GetTime = function() return clock end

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
    OnLogin = function(fn) fm_login = fn end,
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
clock = clock + 30
assert(fm.MasterChef() == 2, "rank of the Master Chef node only")
local nodes = C_Traits.GetNodeInfo
C_Traits.GetNodeInfo = function() error("trait tree not ready") end
assert(fm.MasterChef() == 2, "kept for 30 s")
clock = clock + 30
assert(fm.MasterChef() == nil, "a throwing trait call gives no rank, no error")
C_Traits.GetNodeInfo = nodes
clock = clock + 30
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
-- the known recipes with a fish are read once per opening and shown for the fish
local hide
ProfessionsFrame.HookScript = function(_, _, fn) hide = fn end
UnitName = function() return "Pylo" end
GetRealmName = function() return "Realm" end
fm.data, fm.char, fm.db = { IS_FISH = { [1] = true, [3] = true }, CLAM_MEAT = { [5] = true }, ALCHEMY_FISH = { [3] = true } }, {}, {}
fm.GetItemInfo, fm.ItemLink = function() return "x" end, function() end
fm.char.cookRecipes = { [700] = { out = 9, min = 1, max = 1, reagents = { { 1, 1 } } } } -- kept the old way
fm_login()
assert(fm.char.cookRecipes == nil and fm.db.knownRecipes["Pylo-Realm"].recipes[700].prof == "cooking", "old recipes move to the account data")
fm.db.knownRecipes["Pylo-Realm"].recipes[700] = nil
fm.GetItemInfo = function(id) return id == 9 and "Smoked Thing" or nil end
local known = { [100] = true, [102] = true }
local schematics = {
    [100] = { outputItemID = 9, quantityMin = 1, quantityMax = 1, reagentSlotSchematics = { Slot(1, 2), Slot(2, 1) } },
    [101] = { outputItemID = 9, reagentSlotSchematics = { Slot(1, 1) } },           -- not learned
    [102] = { outputItemID = 8, reagentSlotSchematics = { Slot(2, 1) } },           -- no fish
}
C_TradeSkillUI.GetAllRecipeIDs = function() return { 100, 101, 102 } end
C_TradeSkillUI.GetRecipeInfo = function(id) return { learned = known[id] or false, name = "Recipe " .. id } end
C_TradeSkillUI.GetRecipeSchematic = function(id) return schematics[id] end
attach(); profession = 5
hide()
hook(form, { recipeID = 1 })
local kept = fm.db.knownRecipes["Pylo-Realm"].recipes
assert(kept and kept[100] and not kept[101] and not kept[102], "only learned recipes with a fish are kept")
-- 1 craft: 1.2 pieces (Master Chef 2/5) x 1000, 5 % cut = 1140; mats 2 x 400 + 35 = 835
local head, rows = fm.CookLines(1)
assert(head == "Cooking: profit per craft" and #rows == 1 and rows[1][1] == "Smoked Thing x2", "heading and one row")
assert(rows[1][2]:find("+|r305", 1, true) and rows[1][2]:find("+|r153 each", 1, true), "profit per craft and per fish: " .. rows[1][2])
assert(fm.CookLines(2) == nil and fm.CookLines(5) == nil, "other items and clam meat without a recipe: nothing")
fm.GetItemInfo = function() end
local asked = {}
fm.ItemLink = function(id) asked[#asked + 1] = id end
fm.PreloadCooking()
assert(asked[1] == 9 and #asked == 1, "preload asks for the items the kept recipes make")
local _, unloaded = fm.CookLines(1)
assert(unloaded[1][1] == "Recipe 100 x2", "item not loaded: the recipe name stands in, not ...: " .. unloaded[1][1])
kept[100].name = nil
C_Spell = { GetSpellName = function(id) return "Spell " .. id end }
_, unloaded = fm.CookLines(1)
assert(unloaded[1][1] == "Spell 100 x2", "recipes kept without a name: the spell name stands in: " .. unloaded[1][1])
-- another character knows a recipe too: shown with its name while this one does not
fm.db.knownRecipes["Alt-Realm"] = { name = "Alt", recipes = { [100] = kept[100], [105] = { prof = "cooking", out = 9, name = "Only Alt", min = 1, max = 1, reagents = { { 1, 1 } } } } }
kept[100] = nil
_, rows = fm.CookLines(1)
assert(#rows == 2 and rows[1][1]:find("(Alt)", 1, true) and rows[2][1]:find("(Alt)", 1, true), "others are named: " .. rows[1][1])
kept[100] = fm.db.knownRecipes["Alt-Realm"].recipes[100]
_, rows = fm.CookLines(1)
assert(#rows == 2 and rows[1][1]:find("(Alt)", 1, true) and not rows[2][1]:find("(Alt)", 1, true), "known by this one too: no names, one row per recipe")
fm.db.knownRecipes["Alt-Realm"] = nil
-- alchemy: read once per opening too, its own recipes only replace the alchemy ones; no Master Chef
profession = 3
schematics[200] = { outputItemID = 8, quantityMin = 1, quantityMax = 1, reagentSlotSchematics = { Slot(3, 2), Slot(2, 1) } }
schematics[201] = { outputItemID = 8, reagentSlotSchematics = { Slot(1, 1) } } -- cooking fish, not an alchemy fish
known[200], known[201] = true, true
C_TradeSkillUI.GetAllRecipeIDs = function() return { 200, 201 } end
hide()
hook(form, { recipeID = 1 })
assert(kept[200] and kept[200].prof == "alchemy" and not kept[201] and kept[100], "alchemy: only the three fish, cooking stays")
local head3, rows3 = fm.CookLines(3)
assert(head3 == "Alchemy: profit per craft" and #rows3 == 1 and rows3[1][1] == "Recipe 200 x2", "alchemy heading and row: " .. tostring(head3))
profession = 5
kept[300] = { prof = "alchemy", out = 8, name = "Oil", min = 1, max = 1, reagents = { { 1, 1 } } }
head3 = fm.CookLines(1)
assert(head3 == "Crafting: profit per craft", "cooking and alchemy mixed: " .. head3)
kept[300] = nil
kept[100] = nil
assert(fm.CookLines(1) == nil, "no recipe: nothing")
-- Forever has no realm name: the key is the name, records kept as "Name-" move over
GetRealmName = function() return "" end
fm.db.knownRecipes = { ["Theo-"] = { name = "Theo", recipes = {} } }
fm.char.cookRecipes = nil
fm.MoveCookRecipes()
assert(fm.db.knownRecipes.Theo and fm.db.knownRecipes["Theo-"] == nil, "Theo- becomes Theo")
print("cooking tests ok")
