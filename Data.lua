-- Game facts used by the addon (spell, item and zone numbers).
-- Zones, sub-zones, fishing spells and lures come from tools/gen_facts.lua (vmangos 1.12 server data and the Forever
-- client tables). Forever may differ, so the addon also learns from what it sees in game.

local _, fm = ...
fm.data = {}
local data = fm.data

local function Set(list)
    local set = {}
    for _, value in ipairs(list) do set[value] = true end
    return set
end

-- The spells that put out the bobber, one per rank. Line.lua also goes by the spell's name.
data.FISHING_SPELLS = Set({ 7620, 7731, 7732, 18248 })

-- Object entry of the fishing bobber (found in the GUID of the soft-interact target).
data.BOBBER_ENTRY = "35591"

-- Fishing poles: item class Weapon (2), subclass Fishing Pole (20).
data.POLE_CLASS = 2
data.POLE_SUBCLASS = 20

-- Names of the game's messages (client table GlobalStrings) for a lost fish and for reeling in too early.
data.ESCAPE_NAMES = Set({ "ERR_FISH_ESCAPED" })
data.EARLY_NAMES = Set({ "ERR_FISH_NOT_HOOKED" })

-- Lures: { item id, fishing skill bonus, fishing skill needed to apply it (below it the game refuses) }.
local LURE_LIST = {
    { 6529, 25, 1 },       -- Shiny Bauble
    { 6530, 50, 50 },      -- Nightcrawlers
    { 6811, 50, 50 },      -- Aquadynamic Fish Lens
    { 291005, 60, 50 },    -- Camper's Lure (Forever: 5 min)
    { 6532, 75, 100 },     -- Bright Baubles
    { 7307, 75, 100 },     -- Flesh Eating Worm
    { 6533, 100, 100 },    -- Aquadynamic Fish Attractor
    { 268880, 25, 1 },     -- "Secret" Bait (same spell as Shiny Bauble; Forever client data, build 1.60.1.71346)
}
data.LURES, data.LURE_MIN_SKILL = {}, {}
for _, lure in ipairs(LURE_LIST) do
    data.LURES[lure[1]] = lure[2]
    data.LURE_MIN_SKILL[lure[1]] = lure[3]
end

data.LURE_MINUTES = { [291005] = 5, [6533] = 5, other = 10 }
-- The enchant on the pole (4th value of GetWeaponEnchantInfo) -> an item that puts it on. The one of the Camper's Lure is not known.
data.LURE_ENCHANTS = { [263] = 6529, [264] = 6530, [265] = 6532, [266] = 6533 }
data.UNKNOWN_LURE = 60 -- so a lure with an enchant that is not in the list is taken for that one
-- What a vendor asks for one, in copper (client table ItemSparse, BuyPrice / VendorStackCount), of the lures and the food above that
-- vendors sell: TSM does not know all of these prices, and a single dear auction would count instead.
data.VENDOR_BUY = { [6529] = 50, [6530] = 100, [6532] = 250, [6533] = 250, [4593] = 100, [4594] = 200, [8957] = 800 }
data.FREE = { [291005] = true } -- costs nothing: not to be taken for "price not known"

-- Item spells shown on the cast bar while a lure is applied (used by the cast meter).
-- 1331725 Camper's Lure and 1265220 Fishing Hat Lure (the hat 259846 puts +25 on the pole itself) are from the Forever client data.
data.LURE_SPELLS = Set({ 8087, 8088, 8089, 8090, 8532, 9092, 1331725, 1265220 })

-- Fishing food from the Forever client data (build 1.60.1.70959):
-- item id -> { fishing bonus, item spell (10 s aura, then the FOOD_BUFF), "Food" aura of the whole meal }.
data.FOODS = {
    [6316] = { 3, 1249502, 433 },       -- Loch Frenzy Delight
    [5476] = { 5, 1249505, 434 },       -- Fillet of Frenzy
    [4593] = { 8, 1249508, 435 },       -- Bristle Whisker Catfish
    [4594] = { 12, 1249511, 1127 },     -- Rockscale Cod
    [8957] = { 18, 1249514, 1129 },     -- Spinefin Halibut
    [13930] = { 18, 1249514, 1129 },    -- Filet of Redgill
}
data.FOOD_BUFF = 1249521      -- the "Well Fed" buff that carries the bonus
data.FOOD_MINUTES = 15
data.SPARE = { [8957] = true } -- of two with the same bonus the other one first: Spinefin Halibut sells for far more than Redgill
data.FOOD_BUFF_AFTER = 10     -- seconds of eating before that buff appears
-- lure or food -> the main color of its icon, bright enough to glow (db.arcIconColors)
data.ICON_COLORS = {
    [6529] = { 0.85, 0.4, 1 }, [6530] = { 1, 0.72, 0.68 }, [7307] = { 1, 0.72, 0.68 }, [6811] = { 0.6, 0.93, 1 }, [291005] = { 0.95, 0.4, 0.65 },
    [6532] = { 0.5, 0.6, 1 }, [6533] = { 1, 0.3, 0.35 }, [268880] = { 0.5, 0.95, 0.35 },
    [6316] = { 0.3, 1, 0.82 }, [5476] = { 1, 0.6, 0.42 }, [4593] = { 0.45, 0.8, 0.85 }, [4594] = { 0.7, 0.9, 0.4 }, [8957] = { 1, 0.5, 0.33 },
    [13930] = { 1, 0.62, 0.66 },
}

-- Base fishing skill per zone (uiMapID, same as Classic), listed by base value. Catch chance is
-- (skill + bonuses - base) * 1% + 5%; no escapes from base + 95 on.
-- Zones new to Forever (Zephras Isle 2521/2665, Riverglades 2548, Mount Hyjal 2482) come from the Warcraft Tavern Forever
-- fishing guide, not checked in game. Undercity (1458) is missing in the server data and gets the value of the other
-- capitals. Shen'dralas and the Darkspear Islands are missing: for them only the escape statistics tell.
local ZONES_BY_BASE = {
    [-70] = { 1411, 1412, 1420, 1426, 1429, 1438, 2521, 2665 },
    [-20] = { 1413, 1421, 1432, 1436, 1439, 1453, 1454, 1455, 1456, 1457, 1458 },
    [55] = { 1424, 1431, 1433, 1437, 1440, 1442 },
    [130] = { 1416, 1417, 1434, 1435, 1441, 1443, 1445, 2548 },
    [205] = { 1422, 1425, 1444, 1446, 1447, 1448, 1449, 1450 },
    [330] = { 1423, 1428, 1430, 1451, 1452, 2482 },
}
data.ZONE_BASE = {}
for base, maps in pairs(ZONES_BY_BASE) do
    for _, mapID in ipairs(maps) do data.ZONE_BASE[mapID] = base end
end

-- Sub-zones with a base of their own (vmangos skill_fishing_base_level, 1.12 server data; Forever not checked):
-- uiMapID -> area id (the game has its name in every language: C_Map.GetAreaInfo) -> base.
data.CAMP_BUFFS = { { 1280341, "Uncommon Fishing" }, { 1280342, "Rare Fishing" } } -- Fishing Rack, Fishing Hut; other client languages name them differently
data.CAMP_BUFF_IDS = Set({ 1280341, 1280342 })
-- Travel forms count as mounts: Ghost Wolf, Travel Form.
data.TRAVEL_FORMS = { wolf = { spell = 2645, class = "SHAMAN" }, travel = { spell = 783, class = "DRUID" } }

data.SUBZONE_BASE = {
    [1434] = { [297] = 205 },  -- Stranglethorn Vale: Jaguero Isle
    [1443] = { [2100] = 205 }, -- Desolace: Maraudon, the caves before the dungeon
    [1444] = { [1112] = 330 }, -- Feralas: Jademir Lake
    [1447] = { [1222] = 330, [1227] = 330, [3140] = 330 }, -- Azshara: Hetaera's Clutch, Bay of Storms, Scalebeard's Cave
}

-- What gives fishing skill besides lures and food (Forever client data, build 1.60.1.71346), the strongest first:
-- { item id, bonus, slot, side = only for this faction, skill, level = what it asks for (ItemSparse) }. The hat 259846 is not here: it puts a +25 lure on the pole.
data.FISHING_GEAR = {
    { 19970, 35, 16, skill = 300 },       -- Arcanite Fishing Pole
    { 19022, 25, 16, side = "Horde", skill = 100 }, -- Nat Pagle's Extreme Angler FC-5000
    { 6367, 20, 16, skill = 100, level = 25 }, -- Big Iron Fishing Pole
    { 6365, 5, 16, skill = 10, level = 5 }, -- Strong Fishing Pole
    { 12225, 3, 16, side = "Alliance" },  -- Blump Family Fishing Pole
    { 6256, 0, 16 },                      -- Fishing Pole
    { 19972, 5, 1 },                      -- Lucky Fishing Hat
    { 7996, 5, 1, level = 15 },           -- Worn Fishing Hat
    { 19969, 5, 8 },                      -- Nat Pagle's Extreme Anglin' Boots
    { 273495, 2, 10 },                    -- Enchant Gloves - Fishing (enchant 846)
}
-- The next rank at the cap of one: the fishing skill and character level it asks for. 75: any fishing trainer, 150: the book
-- (ItemSparse), 225: Nat Pagle's quest. The trainer and the quest come from fishing guides for Classic and Forever, not checked in game.
data.NEXT_RANK = { [75] = { skill = 50, level = 10 }, [150] = { skill = 125, level = 20 }, [225] = { skill = 225, level = 35 } }
data.EXPERT_BOOK = 16083 -- Expert Fishing - The Bass and You
data.ARTISAN_FISH = { 16967, 16968, 16969, 16970 } -- Feralas Ahi, Sar'theris Striker, Savage Coast Blue Sailfin, Misty Reed Mahi Mahi
data.GEAR_NEEDS = {}
for _, entry in ipairs(data.FISHING_GEAR) do data.GEAR_NEEDS[entry[1]] = entry end
data.LINE = { id = 19971, bonus = 5, skill = 150, enchant = 2603 } -- High Test Eternium Fishing Line, stays on the pole
data.GLOVE_ENCHANT = { bonus = 2, enchant = 846 }

-- the fish of the collector cards (Cards.lua), in the order they are shown: the common
-- fish by fishing skill, the special ones, the trophy fish by weight, the Stranglethorn tournament fish and
-- what Forever added. Item ids from the Forever client data (build 1.60.1.70450); containers (bloated fish, clams,
-- trunks) are not fish, and Raw Spinefin Halibut (8959) comes only from creatures. Whimsyfin is the only Forever fish seen caught so far.
data.FISH = {
    6291, 6303, 6289, 6317, 6308, 6358, 6359, 6522, 6361, 21071, 6362, 4603, 8365, 21153, 13422, 13758, 13754,
    13759, 13760, 13756, 13755, 13889, 13757, 13888, 13890, 13893,
    6292, 6294, 6295,                                     -- Mud Snapper, 10 to 15 pounds
    6309, 6310, 6311, 6363, 6364,                         -- Catfish, 17 to 32 pounds
    13901, 13902, 13903, 13904, 13905, 13906,             -- Salmon, 15 to 32 pounds
    13907, 13908, 13909, 13910, 13911, 13912, 13913,      -- Lobster, 7 to 22 pounds
    13885, 13886, 13882, 13883, 13884, 13887,             -- Redgill, 34 to 52 pounds
    13876, 13877, 13878, 13879, 13880,                    -- Yellowtail, 40 to 68 pounds
    13914, 13915, 13916, 13917,                           -- Mightfish, 70 to 103 pounds
    19807, 19803, 19805, 19806,                           -- Stranglethorn Fishing Extravaganza: Speckled Tastyfish, the three rare fish
    251524,                                               -- Whimsyfin (Forever)
}
data.IS_FISH = Set(data.FISH)
-- Fish the lists of ZoneFish.lua have no zone for: [id] = the zones the Warcraft Wiki and Almar's guide name (without dungeons and capitals)
do
    local AZSHARA, SALMON, YELLOWTAIL, STRANGLETHORN = { 1447 }, { 1422, 1423, 1428, 1430, 1444, 1451, 1452 }, { 1425, 1434, 1444, 1446, 1447 }, { 1434 }
    data.MORE_IN = {
        [6364] = { 1413, 1416, 1417, 1421, 1424, 1431, 1432, 1433, 1434, 1435, 1436, 1437, 1439, 1440, 1441, 1442, 1443, 1445 },
        [13904] = SALMON, [13905] = SALMON, [13906] = SALMON, [13887] = { 1422, 1425, 1444, 1447, 1448, 1449, 1450 },
        [13879] = YELLOWTAIL, [13880] = YELLOWTAIL,
        [13907] = AZSHARA, [13908] = AZSHARA, [13909] = AZSHARA, [13910] = AZSHARA, [13911] = AZSHARA, [13912] = AZSHARA, [13913] = AZSHARA,
        [13915] = AZSHARA, [13916] = AZSHARA, [13917] = AZSHARA,
        [19803] = STRANGLETHORN, [19805] = STRANGLETHORN, [19806] = STRANGLETHORN, [19807] = STRANGLETHORN,
    }
end
-- the trophy fish of the list above ("32 Pound Catfish"): too rare to look for, so the map leaves them out
data.TROPHY = Set({ 6292, 6294, 6295, 6309, 6310, 6311, 6363, 6364, 13901, 13902, 13903, 13904, 13905, 13906, 13907, 13908, 13909, 13910,
    13911, 13912, 13913, 13885, 13886, 13882, 13883, 13884, 13887, 13876, 13877, 13878, 13879, 13880, 13914, 13915, 13916, 13917 })
-- the trophies: too rare for the usual counts of the cards (Cards.lua), and sold to the vendor only (Worth.lua): the trophy fish and the three rare ones of the tournament
data.RARE = Set({ 19803, 19805, 19806 })
for id in pairs(data.TROPHY) do data.RARE[id] = true end
-- When a fish bites, hours of the server clock (vmangos, game events 45 to 48; the catches seen so far fit); what is not here
-- bites at any time. false = not known: the hours of vmangos for Raw Plated Armorfish (18 to 12) are wrong in Forever, it bit
-- at 17 too.
data.BITES = {
    [13759] = "18:00 - 12:00", [13760] = "6:00 - 24:00", [13757] = "6:00 - 24:00", [13756] = "Mar - Sep", [13755] = "Sep - Mar",
    [19803] = "Tournament", [19805] = "Tournament", [19806] = "Tournament", [19807] = "Tournament", [13890] = false,
}
-- the clam meat of the clams (cooking reagents, checked in the client data)
data.CLAM_MEAT = Set({ 4655, 5503, 5504, 7974, 15924, 8959 }) -- and Raw Spinefin Halibut: cooked, but never fished
-- the fish an alchemy recipe is read for (Oily Blackmouth, Firefin Snapper, Stonescale Eel): oils
data.ALCHEMY_FISH = Set({ 6358, 13754, 13422 })

-- What can be fished up and opened (checked in the client data, build 1.60.1.70790, and on the web; none of these has
-- a lock): clams, crates, chests and trunks, bloated fish. The cast key and the Open button take only these.
-- 6644 and 6646 are in the client data but not confirmed as catches.
data.CONTAINERS = Set({
    5523, 5524, 7973,                                                       -- Small Barnacled, Thick-shelled, Big-mouth Clam
    6307, 6351, 6352, 6357, 13874,                                          -- Message in a Bottle, Dented, Waterlogged, Sealed, Heavy Crate
    6356, 6353, 20708, 21113, 21150, 21228,                                 -- Battered Chest, Small Chest, four trunks
    6643, 6644, 6645, 6646, 6647, 8366, 13881, 13891, 21162, 21163, 21164, 21243, -- the bloated fish
})
-- Chests with a lock (Lockpicking 1, 70, 175, 250): they are containers in the catch lists, but are never opened.
data.LOCKED_CHESTS = Set({ 6354, 6355, 13875, 13918 })
