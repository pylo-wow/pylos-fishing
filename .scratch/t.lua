local f = io.open("tests/cooking_test.lua", "rb"); local s = f:read("*a"); f:close()
local a = s:find('print("cooking tests ok")', 1, true); assert(a)
s = s:sub(1, a - 1) .. [==[
-- the known recipes with a fish are read once per opening and shown for the fish
local hide
ProfessionsFrame.HookScript = function(_, _, fn) hide = fn end
fm.data, fm.char = { IS_FISH = { [1] = true }, CLAM_MEAT = { [5] = true } }, {}
fm.GetItemInfo = function(id) return id == 9 and "Smoked Thing" or nil end
local known = { [100] = true, [102] = true }
local schematics = {
    [100] = { outputItemID = 9, quantityMin = 1, quantityMax = 1, reagentSlotSchematics = { Slot(1, 2), Slot(2, 1) } },
    [101] = { outputItemID = 9, reagentSlotSchematics = { Slot(1, 1) } },           -- not learned
    [102] = { outputItemID = 8, reagentSlotSchematics = { Slot(2, 1) } },           -- no fish
}
C_TradeSkillUI.GetAllRecipeIDs = function() return { 100, 101, 102 } end
C_TradeSkillUI.GetRecipeInfo = function(id) return { learned = known[id] or false } end
C_TradeSkillUI.GetRecipeSchematic = function(id) return schematics[id] end
attach(); profession = 5
hide()
hook(form, { recipeID = 1 })
local kept = fm.char.cookRecipes
assert(kept and kept[100] and not kept[101] and not kept[102], "only learned recipes with a fish are kept")
-- 1 craft: 1.2 pieces (Master Chef 2/5) x 1000, 5 % cut = 1140; mats 2 x 400 + 35 = 835
local head, rows = fm.CookLines(1)
assert(head == "Cooking: profit per craft" and #rows == 1 and rows[1][1] == "Smoked Thing x2", "heading and one row")
assert(rows[1][2]:find("+|r305", 1, true) and rows[1][2]:find("+|r153 each", 1, true), "profit per craft and per fish: " .. rows[1][2])
assert(fm.CookLines(2) == nil and fm.CookLines(5) == nil, "other items and clam meat without a recipe: nothing")
kept[100] = nil
assert(fm.CookLines(1) == nil, "no recipe: nothing")
]==] .. s:sub(a)
local o = io.open("tests/cooking_test.lua", "wb"); o:write(s); o:close()
