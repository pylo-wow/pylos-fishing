local dir = arg[1]
dofile(dir .. "/tests/frame_stub.lua")()

local POLE_A, POLE_B, SWORD, SHIELD = 6256, 6365, 25, 1
local classes = { [POLE_A] = { 2, 20 }, [POLE_B] = { 2, 20 }, [SWORD] = { 2, 7 }, [SHIELD] = { 4, 6 } }
local worn, bags, stats = {}, {}, {}
local combat, ignore, throws = false, 0, false -- ignore: how many equip orders the "game" drops
local rank, level = 300, 60
UnitLevel = function() return level end
GetTime = GetTime or function() return 0 end
local orders, timers, printed, handlers, scans = {}, {}, {}, {}, 0

local function count(id)
    local n = 0
    for _, b in ipairs(bags) do if b == id then n = n + 1 end end
    return n
end
local tip
tip = { SetOwner = function() end, SetHyperlink = function(_, l) tip.link = l end, Show = function() end }
local fm = {
    skill = { Rank = function() return rank end },
    data = { GEAR_NEEDS = {}, POLE_CLASS = 2, POLE_SUBCLASS = 20, LINE = { bonus = 5, enchant = 2603 }, GLOVE_ENCHANT = { bonus = 2, enchant = 846 } }, MAIN_HAND = 16, OFF_HAND = 17, char = {}, mode = { on = false },
    ItemClass = function(id) if classes[id] then return classes[id][1], classes[id][2] end end,
    ItemCount = count, ItemLink = function(id) return "[" .. id .. "]" end, ItemIcon = function(id) return id end,
    EachBagItem = function(fn) scans = scans + 1; for i, id in ipairs(bags) do fn(id, 0, i) end end,
    Print = function(t) printed[#printed + 1] = t end,
    On = function(ev, fn) handlers[ev] = fn end, OnLogin = function() end,
    NewDialog = function(name) local f = CreateFrame("Frame", name); f:Show(); return f end,
    Tooltip = function() return tip end, HideTooltip = function() end,
}
GetInventoryItemID = function(_, slot) return worn[slot] end
GetInventoryItemLink = function(_, slot) return worn[slot] and ("[" .. worn[slot] .. "]") or nil end
InCombatLockdown = function() return combat end
UnitCastingInfo, UnitChannelInfo = function() end, function() end
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
C_Item = {
    EquipItemByName = function(id, slot)
        if throws then error("busy") end
        orders[#orders + 1] = id .. "@" .. slot
        if ignore > 0 then ignore = ignore - 1 return end
        worn[slot] = id
        if slot == 16 and classes[id][2] == 20 then worn[17] = nil end -- a pole takes both hands
        handlers.PLAYER_EQUIPMENT_CHANGED(slot)
    end,
    GetItemStats = function(link) return stats[link] end,
}
assert(loadfile(dir .. "/Locale.lua"))("PylosFishing", fm)
assert(loadfile(dir .. "/Rod.lua"))("PylosFishing", fm)
local rod = fm.rod

local function step() local t = timers; timers = {}; for _, f in ipairs(t) do f() end end
local function reset()
    worn, bags, orders, timers, printed, combat, ignore, throws = {}, {}, {}, {}, {}, false, 0, false
    fm.char = {}
    fm.rod.Stop()
    handlers.BAG_UPDATE_DELAYED()
end
local function is(a, b, msg) assert(a == b, msg .. " (got " .. tostring(a) .. ", wanted " .. tostring(b) .. ")") end

-- Held
is(rod.bonus, 0, "bonus starts at 0")
is(rod.Held(), false, "empty hand holds no pole")
worn[16] = SWORD; is(rod.Held(), false, "sword is no pole")
worn[16] = POLE_A; is(rod.Held(), true, "pole held")

-- Best: the most skill, the one in hand before an equal one, only what can be worn
local function Best(...) bags = { ... }; handlers.BAG_UPDATE_DELAYED(); return rod.Best() end
reset(); is(Best(POLE_A, POLE_B), POLE_A, "equal: the first"); worn[16] = POLE_B; is(Best(POLE_A), POLE_B, "equal: the one in hand"); worn[16] = nil
stats["[" .. POLE_B .. "]"] = { ITEM_MOD_FISHING_SHORT = 20 }; is(Best(POLE_A, POLE_B), POLE_B, "more skill"); stats["[" .. POLE_B .. "]"] = nil
local before = scans; rod.Best(); is(scans, before, "no rescan without event"); handlers.PLAYER_EQUIPMENT_CHANGED(); rod.Best(); is(scans, before + 1, "rescan after a change")
fm.data.GEAR_NEEDS[POLE_A] = { skill = 100, level = 25 }; rank = 99
is(Best(POLE_A), nil, "it asks for more skill"); rank = 100; is(Best(POLE_A), POLE_A, "enough skill")
level = 24; is(Best(POLE_A), nil, "it asks for a higher level"); worn[16] = POLE_A; is(Best(), POLE_A, "worn already")
worn[16], level, fm.data.GEAR_NEEDS[POLE_A] = nil, 60, nil
is(Best(SWORD), nil, "none")

-- KeepWeapons
reset(); worn[16], worn[17] = SWORD, SHIELD; rod.KeepWeapons()
is(fm.char.usualGear[16], SWORD, "main noted"); is(fm.char.usualGear[17], SHIELD, "off noted")
worn[16], worn[17] = POLE_A, nil; rod.KeepWeapons(); is(fm.char.usualGear[17], SHIELD, "pole held: unchanged")
worn[16] = nil; rod.KeepWeapons(); is(fm.char.usualGear[16], SWORD, "empty main: unchanged")
worn[16], worn[17] = SWORD, nil; rod.KeepWeapons(); is(fm.char.usualGear[17], nil, "no off hand noted as nil")
-- put on by hand: weapons are noted as they come, and a pole does not take the off hand off the note
reset(); worn[16], worn[17] = SWORD, SHIELD; handlers.PLAYER_EQUIPMENT_CHANGED(17); step(); is(fm.char.usualGear[17], SHIELD, "noted by hand")
worn[17] = nil; handlers.PLAYER_EQUIPMENT_CHANGED(17); worn[16] = POLE_A; handlers.PLAYER_EQUIPMENT_CHANGED(16); step()
is(fm.char.usualGear[16], SWORD, "pole by hand: sword kept"); is(fm.char.usualGear[17], SHIELD, "and the shield")

-- TryWear
reset(); bags = { POLE_A }
is(rod.TryWear(POLE_A, 16), true, "order goes out"); is(#orders, 1, "one order"); is(worn[16], POLE_A, "worn")
is(rod.TryWear(POLE_A, 16), true, "worn already"); is(#orders, 1, "no second order")
is(rod.TryWear(POLE_B, 16), false, "item missing"); is(#orders, 1, "no order for missing item")
bags = { SWORD }; combat = true
is(rod.TryWear(SWORD, 5), false, "combat blocks other slots"); is(rod.TryWear(SWORD, 17), false, "and the hands")
combat = false; bags = { SWORD }; throws = true; is(rod.TryWear(SWORD, 5), false, "error is caught")
throws = false

-- Wear
reset(); worn[16], worn[17] = SWORD, SHIELD; bags = { POLE_A, SWORD }
rod.Wear(POLE_A)
is(#orders, 1, "sent at once"); is(worn[16], POLE_A, "pole in hand");
is(fm.char.usualGear[16], SWORD, "weapons noted before the swap"); is(fm.char.usualGear[17], SHIELD, "off hand noted")
step(); is(#orders, 1, "all worn: no resend"); is(#timers, 0, "stopped early"); is(#printed, 0, "no message")
rod.Wear(POLE_A); is(#orders, 1, "held already: nothing"); is(fm.char.usualGear[16], SWORD, "gear still the sword")

-- Wear: game ignores orders for a while
reset(); worn[16] = SWORD; bags = { POLE_A }; ignore = 2
rod.Wear(POLE_A); is(worn[16], SWORD, "first order dropped")
step(); is(#orders, 2, "resent after half a second"); step(); is(#orders, 3, "resent again"); is(worn[16], POLE_A, "now worn")
step(); is(#timers, 0, "no more looks"); is(#printed, 0, "no complaint")

-- Wear: never works, then only what is still owned is named
reset(); worn[16] = SWORD; bags = { POLE_A }; ignore = 99
rod.Wear(POLE_A)
for _ = 1, 3 do step(); is(#printed, 0, "silent while trying") end
step(); is(#printed, 1, "one message after two seconds"); assert(printed[1]:find("%[6256%]"), "pole named")
is(#orders, 4, "sent at once and at three looks"); step(); is(#orders, 4, "nothing after the end")
reset(); worn[16] = SWORD; bags = { POLE_A }; ignore = 99
rod.Wear(POLE_A); bags = {}; for _ = 1, 4 do step() end; is(#printed, 0, "item gone: no complaint")

-- a newer swap replaces the older, Stop forgets one
reset(); worn[16] = SWORD; bags = { POLE_A, POLE_B }; ignore = 1
rod.Wear(POLE_A); rod.Wear(POLE_B); step()
is(orders[#orders], POLE_B .. "@16", "newer swap resent, older retired"); is(worn[16], POLE_B, "newer pole worn")
is(#printed, 0, "no message")
reset(); worn[16] = SWORD; bags = { POLE_A }; ignore = 99
rod.Wear(POLE_A); rod.Stop(); for _ = 1, 4 do step() end; is(#orders, 1, "stopped: no retries"); is(#printed, 0, "stopped: no message")

-- SwapBack
reset(); rod.SwapBack(); is(#printed + #orders, 0, "no weapons noted: nothing")
worn[16] = POLE_A; bags = { SWORD, SHIELD }; fm.char.usualGear = { [16] = SWORD, [17] = SHIELD }
rod.SwapBack(); is(orders[1], SWORD .. "@16", "main first"); is(orders[2], SHIELD .. "@17", "off hand second")
combat = true; worn[16], worn[17] = POLE_A, nil; orders = {}; rod.SwapBack(); is(#orders, 0, "nothing in combat"); combat = false; handlers.PLAYER_REGEN_ENABLED(); is(#orders, 2, "after it")
reset(); worn[16] = POLE_A; bags = { SWORD }; fm.char.usualGear = { [16] = SWORD }; rod.SwapBack(); is(#orders, 1, "no off hand noted")

-- PutOn
reset(); combat = true; bags = { POLE_A }; handlers.BAG_UPDATE_DELAYED(); rod.PutOn(); is(#orders + #printed, 0, "combat: nothing")
combat = false; bags = {}; handlers.BAG_UPDATE_DELAYED(); rod.PutOn(); is(#printed, 1, "no pole: message")
bags = { POLE_A }; handlers.BAG_UPDATE_DELAYED(); is(rod.PutOn(), true, "on its way"); is(worn[16], POLE_A, "worn")

-- CountBonus
reset(); worn = { [1] = 101, [16] = POLE_A, [18] = 102, [19] = 103 }
stats["[101]"] = { ITEM_MOD_FISHING_SHORT = 3, ITEM_MOD_STAMINA_SHORT = 9 }; stats["[" .. POLE_A .. "]"] = { ITEM_MOD_FISHING_SHORT = 20 }
stats["[103]"] = { ITEM_MOD_FISHING_SHORT = 50 } -- slot 19 does not count
is(rod.CountBonus(), 23, "slots 1-18 summed (102 has no stats)"); is(rod.bonus, 23, "stored")
local get = C_Item.GetItemStats; C_Item.GetItemStats = function() error("nope") end
is(rod.CountBonus(), 0, "throwing stats count 0"); C_Item.GetItemStats = nil; GetItemStats = nil
is(rod.CountBonus(), 0, "missing API counts 0"); is(rod.bonus, 0, "stored 0")
C_Item.GetItemStats = get; worn = {}; is(rod.CountBonus(), 0, "nothing worn")

print("rod tests ok")

-- fishing gear: best piece per slot with the pole, usual piece back afterwards
local HAT, HAT2, CAP, BOOTS, RING = 33820, 19990, 1001, 1002, 1003
local equipLoc = { [HAT] = "INVTYPE_HEAD", [HAT2] = "INVTYPE_HEAD", [CAP] = "INVTYPE_HEAD", [BOOTS] = "INVTYPE_FEET", [RING] = "INVTYPE_FINGER" }
C_Item.GetItemInfoInstant = function(id) return id, "Armor", "Misc", equipLoc[id] end
local function bonus(id, n) stats["[" .. id .. "]"] = { ITEM_MOD_FISHING_SHORT = n } end
bonus(HAT, 5); bonus(HAT2, 3); bonus(BOOTS, 5); bonus(RING, 9)
fm.mode, fm.db = { on = true }, { autoGear = true }
fm.ItemName = function(id) return id == 19979 and "Angelhaken des Anglermeisters" or "Item" .. id end -- found by id, any language
reset(); worn[16], worn[1] = SWORD, CAP; bags = { POLE_A, HAT, HAT2, BOOTS, RING }
rod.Wear(POLE_A)
is(worn[1], HAT, "best hat on"); is(worn[8], BOOTS, "boots on, empty slot"); is(worn[16], POLE_A, "pole on"); is(worn[11], nil, "ring left alone")
is(fm.char.usualArmor[1], CAP, "cap noted"); is(fm.char.usualArmor[8], nil, "empty slot not noted")
rod.Wear(POLE_A); is(fm.char.usualArmor[1], CAP, "second call keeps the cap noted")
bags = { SWORD, CAP }; fm.char.usualGear = { [16] = SWORD }
combat = true; rod.SwapBack(); is(worn[1], HAT, "armor stays in combat"); is(fm.char.usualArmor[1], CAP, "note kept")
-- fishing stopped in the fight: weapon and armor come back when it ends, the armor not while the pole is in hand again
fm.mode.on, combat = false, false; handlers.PLAYER_REGEN_ENABLED(); is(worn[16], SWORD, "after the fight: sword back"); is(worn[1], CAP, "cap back"); step()
fm.char.usualArmor = { [1] = CAP }; worn[16], worn[1] = POLE_A, HAT; handlers.PLAYER_REGEN_ENABLED(); step(); is(worn[1], HAT, "pole in hand again: the armor waits")
worn[16] = SWORD; handlers.PLAYER_REGEN_ENABLED(); step(); is(worn[1], CAP, "sword in hand: cap back"); is(next(fm.char.usualArmor), nil, "note cleared after the fight")
fm.mode.on = true; fm.char.usualArmor = { [1] = CAP }; worn[1] = HAT
combat = false; rod.SwapBack(); is(worn[1], CAP, "cap back"); is(worn[16], SWORD, "weapon back"); is(next(fm.char.usualArmor), nil, "note cleared")
reset(); worn[16] = POLE_A; bags = { HAT }; fm.db.autoGear = false; rod.WearGear(); is(worn[1], nil, "option off: nothing")
fm.db.autoGear = true; fm.mode.on = false; rod.WearGear(); is(worn[1], nil, "mode off: nothing")
fm.mode.on = true; rod.WearGear(); is(worn[1], HAT, "pole already held: gear only")
reset(); worn[1] = HAT; bags = { HAT2, POLE_A }; rod.Wear(POLE_A); is(#orders, 1, "worse piece stays in the bag")
-- the order for the cap is refused and a fight begins: the cap is still known and comes back after it
reset(); worn[16], worn[1] = SWORD, HAT; bags = { CAP }; fm.char.usualArmor = { [1] = CAP }; fm.mode.on, ignore = false, 1
rod.SwapBack(); combat = true; for _ = 1, 4 do step() end
is(worn[1], HAT, "refused"); is(fm.char.usualArmor[1], CAP, "still noted")
combat = false; handlers.PLAYER_REGEN_ENABLED(); step(); is(worn[1], CAP, "back after the fight"); is(next(fm.char.usualArmor), nil, "note done")
-- a fishing piece that arrives late keeps the note, a piece of the player's own choice ends it, a sold one too
fm.char.usualArmor = { [1] = CAP }; worn[1] = HAT; handlers.PLAYER_EQUIPMENT_CHANGED(1); is(fm.char.usualArmor[1], CAP, "the hat came late: noted")
worn[1] = SHIELD; handlers.PLAYER_EQUIPMENT_CHANGED(1); is(next(fm.char.usualArmor), nil, "another piece by hand: done")
fm.char.usualArmor = { [1] = CAP }; worn[1] = HAT; bags = {}; orders = {}; rod.SwapBack(); is(next(fm.char.usualArmor), nil, "cap sold: done")
fm.mode.on = true
print("rod gear ok")

-- always-worn pieces, enchanted gloves, best pole
local HOOK, GLOVES, GLOVES_E = 19979, 2001, 2002
fm.ItemName = function(id) return id == HOOK and "Hook of the Master Angler" or "Item" .. id end
equipLoc[GLOVES], equipLoc[GLOVES_E] = "INVTYPE_HAND", "INVTYPE_HAND"
classes[HOOK] = { 4, 0 }
bonus(POLE_A, 5); bonus(POLE_B, 20)
local links = { ["0:4"] = "|Hitem:2002:846:0|h[Gloves]|h" }
C_Container = { GetContainerItemLink = function(bag, slot) return links[bag .. ":" .. slot] end }
fm.EachBagItem = function(fn) scans = scans + 1; for i, id in ipairs(bags) do fn(id, 0, i) end end
reset(); worn[16], worn[13], worn[14], worn[10] = POLE_A, 7, 8, GLOVES
bags = { 19972, 19969, HOOK, GLOVES_E, POLE_B }
fm.mode.on = true; rod.WearGear()
is(worn[1], 19972, "lucky hat"); is(worn[8], 19969, "boots"); is(worn[13] .. "/" .. worn[14], "7/8", "the hook stays in the bags, both trinkets stay on")
is(worn[10], GLOVES_E, "enchanted gloves"); is(fm.char.usualArmor[10], GLOVES, "plain gloves noted"); is(worn[16], POLE_B, "better pole")
orders = {}; bags = { POLE_A, HOOK }; rod.WearGear(); is(#orders, 0, "all on: nothing more")
reset(); bags = { HOOK }; rod.WearGear(); is(worn[14], nil, "not into an empty trinket slot either")
reset(); bags = { POLE_A, POLE_B }; handlers.BAG_UPDATE_DELAYED(); is(rod.Best(), POLE_B, "best pole")
fm.db.autoGear = false; is(rod.Best(), POLE_B, "option off: the best too"); fm.db.autoGear = true
-- every pole and piece of gear with fishing skill, worn and in the bags
local enchanted = links["0:4"]; links["0:4"] = nil
reset(); bonus(HAT, 5); bonus(CAP, 0); stats["[" .. POLE_A .. "]"] = { ITEM_MOD_FISHING_SHORT = 5 }; stats["[" .. POLE_B .. "]"] = { ITEM_MOD_FISHING_SHORT = 20 }
worn[16] = POLE_A; worn[10] = BOOTS; bonus(BOOTS, 3); bags = { POLE_B, HAT, SWORD, CAP, 19972 }
handlers.BAG_UPDATE_DELAYED()
local fi, byId = rod.FishingItems(), {}
for _, e in ipairs(fi) do byId[e.id] = e end
is(#fi, 5, "two poles, the boots, the hat, the lucky hat")
is(byId[POLE_A].worn and byId[POLE_A].kind, "pole", "the pole in the hand: worn")
is(byId[POLE_B].worn, false, "the other pole in the bags"); is(byId[POLE_B].bonus, 20, "its skill")
is(byId[BOOTS].worn, true, "boots worn"); is(byId[HAT].worn, false, "hat in the bags"); is(byId[HAT].kind, "gear", "gear")
is(byId[CAP], nil, "no fishing skill: not listed"); is(byId[19972].bonus, 0, "the lucky hat counts without skill from the game")
-- the best for every slot: pole 20 for 5, hat 5 for nothing
local sum, pole = rod.Plan()
is(sum, 20, "15 of the pole, 5 of the hat"); is(pole.id, POLE_B, "the better pole")
local scansBefore = scans; rod.FishingItems(); is(scans, scansBefore, "kept until a change")
bags = {}; handlers.BAG_UPDATE_DELAYED(); is(#rod.FishingItems(), 2, "looked up again after a change: pole in hand and boots")
-- the line on a pole counts with it, and gloves with the fishing enchant are a piece of gear
local slotLink = GetInventoryItemLink
GetInventoryItemLink = function(unit, slot) return slot == 16 and "|Hitem:1:2603:0|h[x]|h" or slotLink(unit, slot) end
stats["[" .. POLE_B .. "]"].ITEM_MOD_FISHING_SHORT = 9
links["0:4"] = enchanted
reset(); worn[16] = POLE_A; bags = { POLE_B, SWORD, HAT, GLOVES_E }; handlers.BAG_UPDATE_DELAYED() -- the enchanted gloves are in bag slot 4
sum, pole = rod.Plan()
is(pole.id, POLE_A, "5 with the line beats 9 without"); is(pole.line, true, "the line is on it"); is(sum, 7, "hat 5, gloves 2")
GetInventoryItemLink = slotLink
reset(); bags = {}; handlers.BAG_UPDATE_DELAYED(); sum, pole = rod.Plan(); is(sum, 0, "nothing carried"); is(pole, nil, "no pole")
print("rod gear 2 ok")
