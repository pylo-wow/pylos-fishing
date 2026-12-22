local dir = arg[1]
dofile(dir .. "/tests/frame_stub.lua")()

local POLE_A, POLE_B, SWORD, SHIELD = 6256, 6365, 25, 1
local classes = { [POLE_A] = { 2, 20 }, [POLE_B] = { 2, 20 }, [SWORD] = { 2, 7 }, [SHIELD] = { 4, 6 } }
local worn, bags, stats = {}, {}, {}
local combat, ignore, throws = false, 0, false -- ignore: how many equip orders the "game" drops
local rank, level = 300, 60
UnitLevel = function() return level end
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
    data = { GEAR_NEEDS = {}, POLE_CLASS = 2, POLE_SUBCLASS = 20, LINE = { bonus = 5, enchant = 2603 }, GLOVE_ENCHANT = { bonus = 2, enchant = 846 } }, MAIN_HAND = 16, OFF_HAND = 17, char = {},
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
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
C_Item = {
    EquipItemByName = function(id, slot)
        if throws then error("busy") end
        orders[#orders + 1] = id .. "@" .. slot
        if ignore > 0 then ignore = ignore - 1 return end
        worn[slot] = id
        if slot == 16 and classes[id][2] == 20 then worn[17] = nil end -- a pole takes both hands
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

-- Owned: cached until an event
reset(); worn[16] = POLE_A; bags = { POLE_A, POLE_B, SWORD }
local list = rod.Owned()
is(#list, 2, "worn pole and bag pole, no duplicate, no sword")
local before = scans
rod.Owned(); rod.Owned(); is(scans, before, "no rescan without event")
bags = { POLE_B }; rod.Owned(); is(scans, before, "still cached")
handlers.PLAYER_EQUIPMENT_CHANGED(); is(#rod.Owned(), 2, "rescan after equipment change")
worn[16] = nil; handlers.BAG_UPDATE_DELAYED(); is(#rod.Owned(), 1, "rescan after bag update")

-- Favourite
reset(); bags = { POLE_A, POLE_B }; handlers.BAG_UPDATE_DELAYED()
local fav, l2 = rod.Favourite(); is(fav, nil, "two poles, no choice"); is(#l2, 2, "list returned anyway")
fm.char.poleID = POLE_B; is(rod.Favourite(), POLE_B, "chosen pole")
fm.char.poleID = 999; is(rod.Favourite(), nil, "chosen but not owned, two owned")
bags = { POLE_A }; handlers.BAG_UPDATE_DELAYED()
local f3, l3 = rod.Favourite(); is(f3, POLE_A, "only pole"); is(#l3, 1, "list with one")
fm.data.GEAR_NEEDS[POLE_A] = { skill = 100, level = 25 }; rank = 99
is(rod.Favourite(), nil, "it asks for more skill"); rank = 100; is(rod.Favourite(), POLE_A, "enough skill")
level = 24; is(rod.Favourite(), nil, "it asks for a higher level"); worn[16] = POLE_A; handlers.BAG_UPDATE_DELAYED(); is(rod.Favourite(), POLE_A, "worn already")
worn[16], level, fm.data.GEAR_NEEDS[POLE_A] = nil, 60, nil
bags = {}; handlers.BAG_UPDATE_DELAYED(); is(rod.Favourite(), nil, "none")

-- KeepWeapons
reset(); worn[16], worn[17] = SWORD, SHIELD; rod.KeepWeapons()
is(fm.char.usualGear[16], SWORD, "main noted"); is(fm.char.usualGear[17], SHIELD, "off noted")
worn[16], worn[17] = POLE_A, nil; rod.KeepWeapons(); is(fm.char.usualGear[17], SHIELD, "pole held: unchanged")
worn[16] = nil; rod.KeepWeapons(); is(fm.char.usualGear[16], SWORD, "empty main: unchanged")
worn[16], worn[17] = SWORD, nil; rod.KeepWeapons(); is(fm.char.usualGear[17], nil, "no off hand noted as nil")

-- TryWear
reset(); bags = { POLE_A }
is(rod.TryWear(POLE_A, 16), true, "order goes out"); is(#orders, 1, "one order"); is(worn[16], POLE_A, "worn")
is(rod.TryWear(POLE_A, 16), true, "worn already"); is(#orders, 1, "no second order")
is(rod.TryWear(POLE_B, 16), false, "item missing"); is(#orders, 1, "no order for missing item")
bags = { SWORD }; combat = true
is(rod.TryWear(SWORD, 5), false, "combat blocks other slots"); is(rod.TryWear(SWORD, 17), true, "combat allows hands")
combat = false; bags = { SWORD }; throws = true; is(rod.TryWear(SWORD, 5), false, "error is caught")
throws = false
local old = C_Item.EquipItemByName; local legacy = {}
C_Item.EquipItemByName = nil; EquipItemByName = function(id, slot) legacy[#legacy + 1] = id .. "@" .. slot end
is(rod.TryWear(SWORD, 5), true, "older client call"); is(legacy[1], SWORD .. "@5", "legacy order")
C_Item.EquipItemByName, EquipItemByName = old, nil

-- Wear
reset(); worn[16], worn[17] = SWORD, SHIELD; bags = { POLE_A, SWORD }; combat = true
rod.Wear(POLE_A); is(#orders, 0, "no swap in combat"); is(#printed, 1, "message in combat"); is(fm.char.poleID, nil, "not chosen")
combat = false; printed = {}
rod.Wear(POLE_A)
is(#orders, 1, "sent at once"); is(worn[16], POLE_A, "pole in hand"); is(fm.char.poleID, POLE_A, "pole remembered")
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
reset(); rod.SwapBack(); is(#printed, 1, "message with no weapons noted"); rod.SwapBack(true); is(#printed, 1, "quiet")
worn[16] = POLE_A; bags = { SWORD, SHIELD }; fm.char.usualGear = { [16] = SWORD, [17] = SHIELD }
rod.SwapBack(); is(orders[1], SWORD .. "@16", "main first"); is(orders[2], SHIELD .. "@17", "off hand second")
combat = true; worn[16], worn[17] = POLE_A, nil; orders = {}; rod.SwapBack(); is(#orders, 2, "hands change in combat")
reset(); worn[16] = POLE_A; bags = { SWORD }; fm.char.usualGear = { [16] = SWORD }; rod.SwapBack(); is(#orders, 1, "no off hand noted")

-- Offer
reset(); combat = true; bags = { POLE_A }; handlers.BAG_UPDATE_DELAYED(); rod.Offer(); is(#orders + #printed, 0, "combat: nothing")
combat = false; bags = {}; handlers.BAG_UPDATE_DELAYED(); rod.Offer(); is(#printed, 1, "no pole: message")
bags = { POLE_A }; handlers.BAG_UPDATE_DELAYED(); rod.Offer(); is(worn[16], POLE_A, "only pole worn")
reset(); bags = { POLE_A }; handlers.BAG_UPDATE_DELAYED(); rod.Offer(true); is(worn[16], POLE_A, "always with one pole: worn")
reset(); bags = { POLE_A, POLE_B }; fm.char.poleID = POLE_B; handlers.BAG_UPDATE_DELAYED()
rod.Offer(); is(worn[16], POLE_B, "favourite worn"); is(frame_PylosFishingRodChooser, nil, "no chooser needed")

-- chooser: best bonus first, "+n", gold border on the chosen, click wears
reset(); bags = { POLE_A, POLE_B }; fm.char.poleID = POLE_A; handlers.BAG_UPDATE_DELAYED()
stats["[" .. POLE_A .. "]"] = { ITEM_MOD_FISHING_SHORT = 5 }; stats["[" .. POLE_B .. "]"] = { ITEM_MOD_FISHING_SHORT = 20 }
rod.Offer(true)
local dlg = frame_PylosFishingRodChooser
assert(dlg and dlg.shown, "chooser open")
local btns = {}
for _, f in ipairs(ALL_FRAMES) do if f.id then btns[#btns + 1] = f end end
is(#btns, 2, "two buttons"); is(btns[1].id, POLE_B, "best bonus first"); is(btns[1].label.text, "+20", "bonus shown")
is(btns[2].label.text, "+5", "second bonus"); is(btns[1].border.shown, false, "no border on the other"); is(btns[2].border.shown, true, "chosen has border")
btns[1].scripts.OnEnter(btns[1]); is(tip.link, "item:" .. POLE_B, "tooltip of the item")
printed = {}; btns[1].scripts.OnClick(btns[1])
is(worn[16], POLE_B, "click wears"); is(fm.char.poleID, POLE_B, "and chooses"); is(dlg.shown, false, "chooser closed")
assert(printed[1] and printed[1]:find("/pf pole", 1, true), "chat hint about /pf pole")
combat = true; printed = {}; dlg:Show(); btns[2].scripts.OnClick(btns[2]); is(dlg.shown, true, "refused in combat: stays open")
combat = false; classes[7000] = { 2, 20 }; bags = { POLE_A, POLE_B, 7000 }; handlers.BAG_UPDATE_DELAYED(); rod.Offer(true)
local shown = 0
for _, f in ipairs(ALL_FRAMES) do if f.id and f.shown then shown = shown + 1 end end
is(shown, 3, "three buttons for three poles")
bags = { POLE_A, POLE_B }; handlers.BAG_UPDATE_DELAYED(); rod.Offer(true)
shown = 0
for _, f in ipairs(ALL_FRAMES) do if f.id and f.shown then shown = shown + 1 end end
is(shown, 2, "unused button hidden")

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
-- fishing stopped in the fight: the armor comes back when it ends, not while the pole is in hand again
fm.mode.on, combat = false, false
local hand = worn[16]; worn[16] = POLE_A; handlers.PLAYER_REGEN_ENABLED(); step(); is(worn[1], HAT, "pole in hand again: the armor waits")
worn[16] = hand; handlers.PLAYER_REGEN_ENABLED(); step(); is(worn[1], CAP, "after the fight: cap back"); is(next(fm.char.usualArmor), nil, "note cleared after the fight")
fm.mode.on = true; fm.char.usualArmor = { [1] = CAP }; worn[1] = HAT
combat = false; rod.SwapBack(); is(worn[1], CAP, "cap back"); is(worn[16], SWORD, "weapon back"); is(next(fm.char.usualArmor), nil, "note cleared")
reset(); worn[16] = POLE_A; bags = { HAT }; fm.db.autoGear = false; rod.WearGear(); is(worn[1], nil, "option off: nothing")
fm.db.autoGear = true; fm.mode.on = false; rod.WearGear(); is(worn[1], nil, "mode off: nothing")
fm.mode.on = true; rod.WearGear(); is(worn[1], HAT, "pole already held: gear only")
reset(); worn[1] = HAT; bags = { HAT2, POLE_A }; rod.Wear(POLE_A); is(#orders, 1, "worse piece stays in the bag")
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
reset(); bags = { POLE_A, POLE_B }; handlers.BAG_UPDATE_DELAYED(); is((rod.Favourite()), POLE_B, "best pole is the favourite")
fm.db.autoGear = false; fm.char.poleID = POLE_A; is((rod.Favourite()), POLE_A, "option off: own choice")
GetTime = GetTime or function() return 0 end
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
