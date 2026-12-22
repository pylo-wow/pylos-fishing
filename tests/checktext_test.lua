-- Offline check of the texts at the top of the skill check (SkillCheck.lua) with the real plan (Supplies.lua) and items (Data.lua).
local dir = arg[1]
dofile(dir .. "/tests/frame_stub.lua")()
local H = dofile(dir .. "/tests/harness.lua")
local eq = H.eq
local fm = H.newFm()
assert(loadfile(dir .. "/Data.lua"))("PylosFishing", fm)
local BAUBLE, BRIGHT, ATTRACTOR, CAMPER, SECRET, DELIGHT, COD, REDGILL, LINE = 6529, 6532, 6533, 291005, 268880, 6316, 4594, 13930, 19971
local NAMES = { [BAUBLE] = "Bauble", [BRIGHT] = "Bright", [ATTRACTOR] = "Attractor", [REDGILL] = "Redgill", [COD] = "Cod", [6365] = "Strong", [19970] = "Arcanite", [LINE] = "Line" }
local bags, bank, skill, rank, need, talent, level = {}, {}, 300, 300, 425, 0, 60
local lureOn, mealOn = nil, nil
fm.ItemCount = function(id) return bags[id] or 0 end
fm.BankCount = function(id) return bank[id] or 0 end
fm.ItemName = function(id) return NAMES[id] or "Item" .. id end
fm.LegacyRank = function() return talent end
fm.Whereabouts = function() return 1430 end
fm.worth = { Cost = function() return 0 end }
fm.skill = { Measured = function() end, Rank = function() return rank end, Total = function() if skill then return skill, rank end end,
    ZoneNeeds = function() if need then return need - 95, need end end, NeedsOf = function() return 330, 425 end }
fm.WhenMode, fm.OnTick, fm.OnInit = function() end, function() end, function() end
local POLE = { id = 6256, slot = 16, total = 0, bonus = 0, worn = true, kind = "pole" }
local items = { POLE }
fm.rod = { Held = function() return true end, FishingItems = function() return items end,
    Plan = function() return 0, items[1] end }
UnitLevel = function() return level end
UnitFactionGroup = function() return "Alliance" end
C_Item = { GetItemInfo = function() return "n", "l", 1, 1, 1 end }
C_UnitAuras = { GetPlayerAuraBySpellID = function(id)
    if id == fm.data.FOOD_BUFF then return mealOn and { expirationTime = H.now + 500, points = { mealOn } } end
end }
GetWeaponEnchantInfo = function() if lureOn then return true, 500000, 0, lureOn end return false end
for _, file in ipairs({ "Supplies", "SkillCheck" }) do assert(loadfile(dir .. "/" .. file .. ".lua"))("PylosFishing", fm) end

local function Plain(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function Says(want, what, place)
    fm.supply.RefreshLure()
    local percent, text, hint = fm.check.Words(fm.check.Look(place))
    local info = fm.check.Look(place); local short = fm.check.Hint(info)
    assert(Plain(hint):sub(1, #short) == short and not short:find("below"), "the zone block says the same, without the lists: " .. short)
    eq(Plain(percent .. "/" .. text:match("^[^\n]*") .. "/" .. hint), want, what)
end
local FULL, PART = "100%/No fish gets away./", "%/of the fish on the hook are yours./"

-- no number
skill = nil; Says("/You have not learned Fishing./A fishing trainer teaches you.", "not learned"); skill = 300
need = nil; Says("?/Nobody has measured yet what this water asks for./Use the strongest lure and food you have.", "not measured"); need = 425
-- enough
skill = 425; Says(FULL .. "Your skill is enough. Save your lures and food.", "enough without anything")
talent = 1; Says(FULL .. "No lure and no food needed. Use the weakest lure anyway for Luremaster.", "Luremaster"); talent = 0
bags = { [BRIGHT] = 1, [REDGILL] = 1 }
skill = 350; Says(FULL .. "You need a lure (+75) here, no food.", "a lure"); skill = 407; Says(FULL .. "You need food (+18) here, no lure.", "food")
skill = 332; Says(FULL .. "You need a lure (+75) and food (+18) here.", "both")
-- what is on does not count, here or elsewhere
lureOn, mealOn, skill = 265, 18, 332 + 93; Says(FULL .. "You need a lure (+75) and food (+18) here.", "both are on: still the plan")
bags = {}; Says("7" .. PART .. "Buy a lure (+75) and food (+18) for 100%. See the lists below.", "both are on, none left: buy"); Says("7" .. PART .. "Buy a lure (+75) and food (+18) for 100%. See the lists below.", "the same for a chosen zone", { map = 2 })
lureOn, mealOn, skill = 999, nil, 425 + 60; Says(FULL .. "Your skill is enough. Save your lures and food.", "an unknown lure is taken for +60")
skill = 425; Says("40" .. PART .. "Buy a lure (+50) and food (+12) for 100%. See the lists below.", "and not for skill"); lureOn = nil
-- the bank
skill = 332; bank = { [BRIGHT] = 1, [REDGILL] = 1, [6365] = 1 }; Says("7" .. PART .. "Get Bright + Redgill from the bank for 100%.", "two things")
bags = { [BRIGHT] = 1 }; Says("82" .. PART .. "Get Redgill from the bank for 100%.", "only what is not in the bags")
bank = { [6365] = 1, [19970] = 1 }; skill = 345; Says("95" .. PART .. "Get Strong from the bank for 100%.", "gear: the smallest that is enough")
bank = { [LINE] = 1 }; Says("95" .. PART .. "Get Line from the bank for 100%.", "the line")
rank = 149; Says("95" .. PART .. "Buy food (+5) for 100%. See Food below.", "no line below 150"); rank = 300
bank, bags, skill = { [REDGILL] = 1 }, { [BRIGHT] = 1, [LINE] = 1 }, 345; Says("95" .. PART .. "Put the fishing line on your pole for 100%.", "the line from the bags: before the bank")
skill = 344; Says("94" .. PART .. "Get Redgill from the bank for 100%.", "the line is not enough"); skill = 345
POLE.line = true; Says("95" .. PART .. "Get Redgill from the bank for 100%.", "a line is on the pole"); POLE.line = nil
rank = 149; Says("95" .. PART .. "Get Redgill from the bank for 100%.", "not below 150"); rank = 300
-- buying: the weakest pair, what is there comes first
bank, bags, skill = {}, {}, 340; Says("15" .. PART .. "Buy a lure (+75) and food (+12) for 100%. See the lists below.", "85 short: the weakest pair, not +100")
bags = { [REDGILL] = 1 }; Says("33" .. PART .. "Buy a lure (+75) for 100%. See Lure below.", "with the meal from the bags"); bags = {}
skill = 412; Says("87" .. PART .. "Buy food (+18) for 100%. See Food below.", "13 short"); skill = 422; Says("97" .. PART .. "Buy food (+3) for 100%. See Food below.", "3 short")
skill = 310; Says("0%/Every fish gets away here./Buy a lure (+100) and food (+18) for 100%. See the lists below.", "115 short: both, at 0 %")
bags = { [BRIGHT] = 1 }; skill = 340; Says("90" .. PART .. "Buy food (+12) for 100%. See Food below.", "with the lure from the bags")
bank, bags, skill = { [ATTRACTOR] = 1 }, {}, 310
Says("0%/Every fish gets away here./Get Attractor from the bank and buy food (+18) for 100%. See Food below.", "lure in the bank, food to buy")
bank = { [REDGILL] = 1 }; Says("0%/Every fish gets away here./Get Redgill from the bank and buy a lure (+100) for 100%. See Lure below.", "food in the bank, lure to buy")
bank = {}; skill = 365; Says("40" .. PART .. "Buy a lure (+50) and food (+12) for 100%. See the lists below.", "60 short: Camper's Lure is not for sale")
bags = { [CAMPER] = 1 }; Says(FULL .. "You need a lure (+60) here, no food.", "but good when it is there"); bags = {}
-- more than lure and food
skill = 300; Says("0%/Every fish gets away here./Lure and food are not enough. You need better gear. See Gear below.", "125 short")
skill = 200; Says("0%/Every fish gets away here./Too hard for now. Raise your fishing skill first.", "225 short")
items = {}; Says("0%/Every fish gets away here./You need a fishing pole first. See Gear below.", "no pole")
print("checktext_test ok")
