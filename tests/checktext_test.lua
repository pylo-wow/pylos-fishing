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
local cap = 300
fm.ItemCount = function(id) return bags[id] or 0 end
fm.BankCount = function(id) return bank[id] or 0 end
fm.ItemName = function(id) return NAMES[id] or "Item" .. id end
fm.LegacyRank = function() return talent end
fm.Whereabouts = function() return 1430 end
fm.worth = { Cost = function() return 0 end }
fm.skill = { Percent = function(need, total) return math.max(0, math.min(100, 5 + total - need + 95)) end, Rank = function() return rank end, Total = function() if skill then return skill, rank, cap end end,
    ZoneNeeds = function() if need then return need - 95, need end end, NeedsOf = function() return 330, 425 end }
fm.WhenMode, fm.OnTick, fm.OnInit = function() end, function() end, function() end
local POLE = { id = 6256, slot = 16, total = 0, bonus = 0, worn = true, kind = "pole" }
local items = { POLE }
fm.rod = { Held = function() return true end, FishingItems = function() return items end,
    Plan = function() return 0, items[1] end, Usable = function(id) local n = fm.data.GEAR_NEEDS[id]; return not (n and n.skill) or rank >= n.skill end }
UnitLevel = function() return level end
UnitFactionGroup = function() return "Alliance" end
C_Item = { GetItemInfo = function() return "n", "l", 1, 1, 1 end }
C_UnitAuras = { GetPlayerAuraBySpellID = function(id)
    if id == fm.data.FOOD_BUFF then return mealOn and { expirationTime = H.now + 500, points = { mealOn } } end
end }
GetWeaponEnchantInfo = function() if lureOn then return true, 500000, 0, lureOn end return false end
fm.ItemLink = fm.ItemName
for _, name in ipairs({ "Reach", "NextRank" }) do local own = fm.skill; assert(loadfile(dir .. "/Skill.lua"))("PylosFishing", fm); own[name] = fm.skill[name]; fm.skill = own end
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
need = nil; Says("?/Skill 300/No data for this water.", "not measured"); need = 425
-- enough
skill = 425; Says(FULL .. "Your skill is enough. Save your lures and food.", "enough without anything")
talent = 1; Says(FULL .. "No lure and no food needed here. Use the weakest lure anyway for Luremaster.", "Luremaster"); talent = 0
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
rank = 149; Says("95" .. PART .. "Buy food (+5) for 100%. Or gain 5 more skill points. See Food below.", "no line below 150"); rank = 300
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
skill = 300; Says("0%/Every fish gets away here./Buy a lure (+100) and food (+18) for 93%. For 100% you need better gear. See the lists below.", "125 short, no more skill to gain")
bags = { [BRIGHT] = 1 }; Says("50%/of the fish on the hook are yours./Buy a lure (+100) and food (+18) for 93%. For 100% you need better gear. See the lists below.", "a stronger lure than the one in the bags")
bags = { [ATTRACTOR] = 1, [REDGILL] = 1 }; Says("93" .. PART .. "Lure and food are not enough. You need better gear. See Gear below.", "the strongest are there"); bags = {}
skill = 256; Says("0%/Every fish gets away here./Lure and food are not enough. You need better gear. See Gear below.", "49 % with both: not worth it"); skill = 300
-- below 300: buying first, else levelling
rank, cap, need, skill = 241, 300, 300, 286
Says("86" .. PART .. "Buy food (+18) for 100%. Or gain 14 more skill points. See Food below.", "14 short")
bank = { [BAUBLE] = 1 }; Says("86" .. PART .. "Get Bauble from the bank for 100%.", "the bank costs nothing"); bank = {}
skill = 241; Says("41" .. PART .. "Buy a lure (+50) and food (+12) for 100%. Or gain 59 more skill points in an easier zone. See the lists below.", "most get away")
bank = { [REDGILL] = 1 }; Says("41" .. PART .. "Get Redgill from the bank and buy a lure (+50) for 100%. Or gain 59 more skill points in an easier zone. See Lure below.", "the bank is not kept quiet"); bank = {}
bags = { [BAUBLE] = 1 }; Says("66" .. PART .. "Buy a lure (+50) and food (+12) for 100%. Or gain 34 more skill points. See the lists below.", "with the lure from the bags"); bags = {}
rank, cap, skill = 225, 225, 270; Says("70" .. PART .. "Buy a lure (+25) and food (+5) for 100%. Or gain 30 more skill points. See the lists below. Nat Pagle in Dustwallow Marsh teaches you the next rank, you have 0 of his 4 fish.", "the rank is full")
rank, cap, need, skill = 200, 225, 425, 200; Says("0%/Every fish gets away here./Too hard for now. Raise your fishing skill first.", "300 would not be enough")
rank = 225; Says("0%/Every fish gets away here./Nat Pagle in Dustwallow Marsh teaches you the next rank, you have 0 of his 4 fish.", "the rank is full, 300 would not be enough")
level, need, skill = 34, 300, 225; Says("25" .. PART .. "Buy a lure (+75) for 100%. See Lure below. The next rank of Fishing needs character level 35.", "full, and too low a level for the next one: no more skill for now"); level = 60
rank, cap, need, skill = 140, 150, 225, 140; level = 19; Says("15" .. PART .. "Buy a lure (+75) and food (+12) for 100%. See the lists below.", "85 short, but 150 is the end below level 20"); level = 60
Says("15" .. PART .. "Buy a lure (+75) and food (+12) for 100%. Or gain 85 more skill points in an easier zone. See the lists below. Buy Item16083 in Booty Bay for the next rank.", "level 20 may go on with the book")
need = 275; Says("0%/Every fish gets away here./Buy a lure (+100) and food (+18) for 83%. With 17 more points nothing gets away. See the lists below. Buy Item16083 in Booty Bay for the next rank.", "not enough for 100 %: the rest is levelling")
rank, cap, need, skill = 60, 75, 225, 60; Says("0%/Every fish gets away here./Practice in calmer waters first. With 165 more points nothing gets away. A fishing trainer teaches you the next rank.", "nothing helps enough: levelling only")
rank, cap, need, skill = 140, 150, 325, 140; Says("0%/Every fish gets away here./Too hard for now. Raise your fishing skill first. Buy Item16083 in Booty Bay for the next rank.", "33 % with both, more than 300 needed")
level = 19; Says("0%/Every fish gets away here./Too hard for now. Above fishing skill 150 you need character level 20.", "the character level is what is missing"); level = 60
rank, need, skill = 150, 25, 150; Says(FULL .. "Your skill is enough. Save your lures and food. Buy Item16083 in Booty Bay for the next rank.", "enough here, but the rank is full")
bags = { [16083] = 1 }; Says(FULL .. "Your skill is enough. Save your lures and food. Read Item16083 for the next rank.", "the book is there"); bags = {}
cap = 300; bank = { [19970] = 1 }; rank, skill, need = 290, 390, 425; Says("65" .. PART .. "Buy a lure (+25) and food (+12) for 100%. See the lists below.", "a pole that asks for 300 does not help yet")
bank, cap, rank, need, skill = {}, 300, 300, 425, 200
bank = { [19970] = 1 }; rank = 200; items = {}; Says("0%/Every fish gets away here./You need a fishing pole first. See Gear below.", "the pole in the bank asks for more skill")
rank = 300; Says("0%/Every fish gets away here./Get your fishing pole from the bank.", "the pole is in the bank"); bank = {}
items = {}; Says("0%/Every fish gets away here./You need a fishing pole first. See Gear below.", "no pole")
-- the most you could have (check.Look: top): what you own, bank included, and the strongest lure and meal you may use
skill, rank, need, cap, level, talent, lureOn, mealOn, bags, bank, items = 300, 300, 425, 300, 60, 0, nil, nil, {}, {}, { POLE }
local function Top() return fm.check.Look().top end
local plain = Top(); assert(plain > 393 and plain < 430, "a shop is enough: " .. plain)
bank = { [LINE] = 1 }; eq(Top(), plain + 5, "the line from the bank")
bank = { [LINE] = 1, [6365] = 1, [19970] = 1 }; eq(Top(), plain + 40, "the best pole of the bank, once")
items = { { id = 19970, slot = 16, total = 40, bonus = 35, line = true, worn = true, kind = "pole" } }; bank = { [6365] = 1, [LINE] = 1 }; need = 600; eq(Top(), plain, "nothing better in the bank, the line is on")
items = { POLE }; rank, skill, cap = 60, 60, 75; bank = { [19970] = 1, [LINE] = 1 }; assert(Top() < 60 + 100, "not what the skill does not allow yet: " .. Top()); need, skill, rank = 100, 300, 300; eq(Top(), nil, "enough: not asked")

print("checktext_test ok")
