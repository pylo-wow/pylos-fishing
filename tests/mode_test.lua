-- Offline check: Mode.lua with the real Rod.lua: what is worn when fishing mode starts, in and after a fight, and when it stops.
local dir = arg[1]
local H = dofile(dir .. "/tests/harness.lua")
local POLE, SWORD, HAT, CAP, AXE = 6256, 25, 33820, 1001, 26
local fm = H.newFm()
local worn, bags, dead, refuse = {}, {}, false, 0
local line, cast -- the line is out, something is being cast
UnitChannelInfo = function() return line end
UnitCastingInfo = function() return cast end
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
fm.keys = { Refresh = function() loadedWith = fm.mode.on end, Bound = function() return {} end, Bind = function() end, Names = function() end }
fm.tuning = { Apply = function() end, Restore = function() end }
for _, name in ipairs({ "ExpireSession", "NewSession", "StartReal", "StopClock", "StopReal", "ModeChanged" }) do fm[name] = function() end end
assert(loadfile(dir .. "/Rod.lua"))("PylosFishing", fm)
assert(loadfile(dir .. "/Mode.lua"))("PylosFishing", fm)
worn, bags = { [16] = SWORD, [1] = CAP }, { POLE, HAT }
H.runAll(fm.logins)
local function wears(hand, head, what) H.eq(worn[16], hand, what .. ", hand"); H.eq(worn[1], head, what .. ", head") end

fm.mode.Set(true); H.eq(loadedWith, true, "the key is loaded for the mode at once, not a tick later"); H.advance(3); wears(POLE, HAT, "fishing")
H.emit(fm, "PLAYER_REGEN_DISABLED"); H.combat = true; H.advance(1); wears(SWORD, HAT, "in the fight")
H.combat = false; H.emit(fm, "PLAYER_REGEN_ENABLED"); H.advance(1); wears(POLE, HAT, "after the fight")
fm.mode.Set(false); H.eq(worn[16], SWORD, "stopped: the weapon at once"); H.advance(3); wears(SWORD, CAP, "stopped"); H.eq(next(fm.char.usualArmor), nil, "nothing left to bring back")

-- stopped while the pole is still on its way: it is taken off again when it arrives
refuse = 9; fm.mode.Set(true); H.eq(worn[16], SWORD, "not there yet"); refuse = 0
fm.mode.Set(false); H.advance(0.3); C_Item.EquipItemByName(POLE, 16); H.advance(3); wears(SWORD, CAP, "it came late")
-- the fight ended with death, or the option is off: no pole
fm.mode.Set(true); H.advance(3)
H.emit(fm, "PLAYER_REGEN_DISABLED"); H.combat = true; H.combat, dead = false, true; H.emit(fm, "PLAYER_REGEN_ENABLED"); H.advance(1)
H.eq(worn[16], SWORD, "dead: the weapon stays"); dead = false
fm.db.fightSwap = false; H.emit(fm, "PLAYER_REGEN_ENABLED"); H.advance(1); H.eq(worn[16], SWORD, "option off: the weapon stays")
-- stopped with the weapon in hand: the armor comes back at the end of the next fight
fm.mode.Set(false); H.advance(3); H.emit(fm, "PLAYER_REGEN_ENABLED"); H.advance(3); wears(SWORD, CAP, "stopped with the weapon in hand")
-- stopped with a weapon put on by hand: it stays, the armor comes back without a fight
fm.db.fightSwap = true; bags[#bags + 1] = AXE; fm.mode.Set(true); H.advance(3); wears(POLE, HAT, "fishing again")
C_Item.EquipItemByName(AXE, 16); fm.mode.Set(false); H.advance(3); wears(AXE, CAP, "own weapon in hand"); H.eq(next(fm.char.usualArmor), nil, "armor done")
-- the pole put on by hand: the axe was noted before, it comes back
H.advance(1); C_Item.EquipItemByName(POLE, 16); fm.mode.Set(true); H.advance(3); wears(POLE, HAT, "pole by hand")
H.emit(fm, "PLAYER_REGEN_DISABLED"); H.combat = true; H.advance(1); wears(AXE, HAT, "axe in the fight")
H.combat = false; H.emit(fm, "PLAYER_REGEN_ENABLED"); H.advance(1); fm.mode.Set(false); H.advance(3); wears(AXE, CAP, "axe back")

-- a fight in the middle of a swap; in it the game blocks every order of an addon
local real, lag, block = C_Item.EquipItemByName, nil, nil
C_Item.EquipItemByName = function(id, slot)
    assert(not H.combat, "an order in a fight: blocked action")
    if id == block then return end
    if id == lag then C_Timer.After(0.3, function() real(id, slot) end) else real(id, slot) end
end
local function Fight(on)
    if on then fm.alerts = {}; H.emit(fm, "PLAYER_REGEN_DISABLED"); H.combat = true else H.combat = false; fm.texts = {}; H.emit(fm, "PLAYER_REGEN_ENABLED") end
end
local ALERT = "Take your weapon yourself."
block = HAT; fm.mode.Set(true); H.advance(0.7); H.eq(worn[16], POLE, "the pole is there, the hat not yet")
Fight(true); H.advance(4); H.eq(worn[16], AXE, "the axe"); H.eq(#fm.alerts, 1, "one message")
block = nil; Fight(false); H.advance(3); wears(POLE, HAT, "all of it after the fight"); H.eq(fm.texts[1], "Your fishing pole is back in your hand.", "told")
-- attacked again while the pole is on its way back
Fight(true); H.advance(1); lag = POLE; Fight(false); H.advance(0.6); H.eq(#fm.texts, 0, "not told before it is there")
Fight(true); H.eq(worn[16], AXE, "axe still in hand"); H.advance(1); H.eq(worn[16], POLE, "the pole came in the fight"); H.eq(fm.alerts[1], ALERT, "told"); H.eq(#fm.alerts, 1, "once")
lag = nil; Fight(false); H.advance(3); H.eq(worn[16], POLE, "fishing goes on")
-- refused at the start (a lure is being applied)
block = AXE; Fight(true); H.advance(1.9); H.eq(#fm.alerts, 1, "wait"); H.advance(5); H.eq(fm.alerts[2], ALERT, "told after 2 s"); H.eq(#fm.alerts, 2, "once")
block = nil; Fight(false); H.advance(3); H.eq(worn[16], POLE, "no weapon after the fight")
block = AXE; Fight(true); H.advance(1); Fight(false); H.advance(3); H.eq(#fm.alerts, 1, "a short fight: not told after it"); block = nil
-- the board for the off hand did not come; another weapon of the player's choice
local BOARD, MACE = 27, 28
fm.char.usualGear[17] = BOARD; bags = { AXE, CAP, BOARD, MACE }; block = BOARD
Fight(true); H.advance(3); H.eq(fm.alerts[2], ALERT, "no board"); Fight(false); H.advance(3)
Fight(true); real(MACE, 16); H.advance(3); H.eq(#fm.alerts, 1, "own choice: quiet"); block = nil; Fight(false); H.advance(3)
-- no weapon in the bags (bank): told at once
fm.char.usualGear = { [16] = 4711 }; Fight(true); H.eq(fm.alerts[1], ALERT, "none there"); H.eq(#fm.alerts, 1, "once"); Fight(false); H.advance(1)
-- stopped in the fight with the pole in hand: the weapon and the armor come after it
fm.char.usualGear, block = { [16] = MACE }, MACE; Fight(true); block = nil; fm.texts = {}; fm.mode.Set(false); H.advance(4); H.eq(worn[16], POLE, "not in the fight"); H.eq(#fm.texts, 0, "no complaint")
Fight(false); H.advance(3); wears(MACE, CAP, "after the fight")
real(POLE, 16); H.advance(1); Fight(true); Fight(false); H.advance(3); H.eq(worn[16], POLE, "a pole put on by hand without the mode stays")
-- left during a cast: weapon and armor wait for its end
local function Fish() line, cast = nil, nil; fm.mode.Set(true); H.advance(3); wears(POLE, HAT, "fishing once more") end
Fish(); line = "Fishing"; fm.mode.Set(false); H.advance(15); wears(POLE, HAT, "the line is out"); line = nil; H.advance(1); wears(MACE, CAP, "it is in")
Fish(); cast = "Lure"; fm.mode.Set(false); H.advance(4); wears(POLE, HAT, "the lure goes on"); cast = nil; H.advance(1); wears(MACE, CAP, "it is on")
-- on again before the end: the pole stays
Fish(); line = "Fishing"; fm.mode.Set(false); H.advance(0.2); fm.mode.Set(true); line = nil; H.advance(3); wears(POLE, HAT, "on again")
-- a fight before the end: the weapon at once, also with the swap in fights switched off, the armor after it
line, fm.db.fightSwap = "Fishing", false; fm.mode.Set(false); H.advance(2); Fight(true); line = nil; H.advance(3); wears(MACE, HAT, "attacked"); H.eq(fm.alerts[1], "Your weapon is on its way.", "told")
Fight(false); H.advance(3); wears(MACE, CAP, "after that fight")
print("mode tests ok")
