-- Offline check: Mode.lua with the real Rod.lua: what is worn when fishing mode starts, in and after a fight, and when it stops.
local dir = arg[1]
local H = dofile(dir .. "/tests/harness.lua")
local POLE, SWORD, HAT, CAP, AXE = 6256, 25, 33820, 1001, 26
local fm = H.newFm()
local worn, bags, dead, refuse = {}, {}, false, 0
GetInventoryItemID = function(_, slot) return worn[slot] end
GetInventoryItemLink = function(_, slot) return worn[slot] and "[" .. worn[slot] .. "]" or nil end
UnitIsDeadOrGhost = function() return dead end
UnitLevel = function() return 60 end
C_Item = {
    GetItemStats = function(link) return link == "[" .. HAT .. "]" and { ITEM_MOD_FISHING_SHORT = 5 } or {} end,
    GetItemInfoInstant = function(id) return id, "", "", (id == HAT or id == CAP) and "INVTYPE_HEAD" or "INVTYPE_WEAPON" end,
    EquipItemByName = function(id, slot)
        if refuse > 0 then refuse = refuse - 1 return end
        for i, b in ipairs(bags) do if b == id then table.remove(bags, i) break end end
        if worn[slot] then bags[#bags + 1] = worn[slot] end
        worn[slot] = id
        H.emit(fm, "PLAYER_EQUIPMENT_CHANGED", slot)
    end,
}
fm.ItemClass = function(id) if id == POLE then return 2, 20 end return 2, 7 end
fm.ItemCount = function(id) local n = 0 for _, b in ipairs(bags) do if b == id then n = n + 1 end end return n end
fm.ItemLink = function(id) return "[" .. id .. "]" end
fm.ItemName = function(id) return "item" .. id end
fm.EachBagItem = function(fn) for i, id in ipairs(bags) do fn(id, 0, i) end end
fm.data = { GEAR_NEEDS = {}, POLE_CLASS = 2, POLE_SUBCLASS = 20, LINE = { bonus = 5, enchant = 2603 }, GLOVE_ENCHANT = { bonus = 2, enchant = 846 } }
fm.db = { autoGear = true, fightSwap = true }
fm.char.usualGear, fm.char.usualArmor = {}, {}
local loadedWith -- was the mode on when the key was loaded last
fm.keys = { Refresh = function() loadedWith = fm.mode.on end, Bound = function() return {} end, Bind = function() end, ForCombat = function() end, Names = function() end }
fm.tuning = { Apply = function() end, Restore = function() end }
for _, name in ipairs({ "ExpireSession", "NewSession", "StartReal", "StopClock", "StopReal", "ModeChanged" }) do fm[name] = function() end end
assert(loadfile(dir .. "/Rod.lua"))("PylosFishing", fm)
assert(loadfile(dir .. "/Mode.lua"))("PylosFishing", fm)
worn, bags = { [16] = SWORD, [1] = CAP }, { POLE, HAT }
H.runAll(fm.logins)
local function wears(hand, head, what) H.eq(worn[16], hand, what .. ", hand"); H.eq(worn[1], head, what .. ", head") end

fm.mode.Set(true); H.eq(loadedWith, true, "the key is loaded for the mode at once, not a tick later"); H.advance(3); wears(POLE, HAT, "fishing")
H.combat = true; H.emit(fm, "PLAYER_REGEN_DISABLED"); H.advance(1); wears(SWORD, HAT, "in the fight")
H.combat = false; H.emit(fm, "PLAYER_REGEN_ENABLED"); H.advance(1); wears(POLE, HAT, "after the fight")
fm.mode.Set(false); H.eq(worn[16], SWORD, "stopped: the weapon at once"); H.advance(3); wears(SWORD, CAP, "stopped"); H.eq(next(fm.char.usualArmor), nil, "nothing left to bring back")

-- stopped while the pole is still on its way: it is taken off again when it arrives
refuse = 9; fm.mode.Set(true); H.eq(worn[16], SWORD, "not there yet"); refuse = 0
fm.mode.Set(false); H.advance(0.3); C_Item.EquipItemByName(POLE, 16); H.advance(3); wears(SWORD, CAP, "it came late")
-- the fight ended with death, or the option is off: no pole
fm.mode.Set(true); H.advance(3)
H.combat = true; H.emit(fm, "PLAYER_REGEN_DISABLED"); H.combat, dead = false, true; H.emit(fm, "PLAYER_REGEN_ENABLED"); H.advance(1)
H.eq(worn[16], SWORD, "dead: the weapon stays"); dead = false
fm.db.fightSwap = false; H.emit(fm, "PLAYER_REGEN_ENABLED"); H.advance(1); H.eq(worn[16], SWORD, "option off: the weapon stays")
-- stopped with the weapon in hand: the armor comes back at the end of the next fight
fm.mode.Set(false); H.advance(3); H.emit(fm, "PLAYER_REGEN_ENABLED"); H.advance(3); wears(SWORD, CAP, "stopped with the weapon in hand")
-- stopped with a weapon put on by hand: it stays, the armor comes back without a fight
fm.db.fightSwap = true; bags[#bags + 1] = AXE; fm.mode.Set(true); H.advance(3); wears(POLE, HAT, "fishing again")
C_Item.EquipItemByName(AXE, 16); fm.mode.Set(false); H.advance(3); wears(AXE, CAP, "own weapon in hand"); H.eq(next(fm.char.usualArmor), nil, "armor done")
-- the pole put on by hand: the axe was noted before, it comes back
H.advance(1); C_Item.EquipItemByName(POLE, 16); fm.mode.Set(true); H.advance(3); wears(POLE, HAT, "pole by hand")
H.combat = true; H.emit(fm, "PLAYER_REGEN_DISABLED"); H.advance(1); wears(AXE, HAT, "axe in the fight")
H.combat = false; H.emit(fm, "PLAYER_REGEN_ENABLED"); H.advance(1); fm.mode.Set(false); H.advance(3); wears(AXE, CAP, "axe back")
print("mode tests ok")
