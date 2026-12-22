local dir = arg[0]:gsub("[^/\\]*$", "")
local H = dofile(dir .. "harness.lua")
local eq = H.eq

local fm = H.newFm()
local S -- what the fake neighbours report; reset per case
local used, refreshes = {}, 0
local casting, enchant = nil, { false, 0 }
local function reset()
    S = { held = true, favourite = nil, poles = {}, lure = nil, lureSecs = nil, food = nil, foodOn = nil,
        foodTimer = nil, eating = false, container = nil, containers = {}, counts = {}, walk = nil, caught = {}, locked = {} }
    fm.db = { keyPrepares = true }
    fm.char = {}
    fm.mode = { on = true }
    fm.line = {}
    fm.supply = { ateAt = nil, lureID = nil, foodID = nil }
    used, refreshes, casting, enchant = {}, 0, nil, { false, 0 }
    H.combat = false
end
fm.rod = { Held = function() return S.held end, Favourite = function() return S.favourite, S.poles end }
fm.supply = {}
local function wire()
    local s = fm.supply
    s.LURE_LOW, s.FOOD_LOW = 25, 30
    s.Plan = function()
        assert(fm.db.autoSupplies ~= false, "switched off: not asked")
        return { newLure = fm.db.autoSupplies ~= false and (S.swap or not (S.lureSecs and S.lureSecs >= 25)) and S.lure or nil,
            newFood = (S.swap or not (S.foodOn and not (type(S.foodTimer) == "number" and S.foodTimer < 30))) and S.food or nil }
    end
    s.EatingNow = function() return S.eating and not S.foodOn end
    s.RefreshLure = function() end
    s.FoodOn = function() return S.foodOn end
    s.FoodTimer = function() return S.foodTimer end
    s.Eating = function() return S.eating end
    s.WaterWalk = function() return S.walk end
    s.lureSeconds = S.lureSecs
end
fm.boxes = {}
fm.boxes.Next = function() return S.container end
fm.boxes.All = function() return S.containers end
fm.boxes.Is = function(id) return S.caught[id] == true or S.locked[id] == true end
fm.RememberContainer = function(id) used[#used + 1] = "remember:" .. id end
fm.ItemCount = function(id) return S.counts[id] or 0 end
fm.CountItemUse = function(id, kind) used[#used + 1] = kind .. ":" .. id end
fm.keys = { Refresh = function() refreshes = refreshes + 1 end }
fm.data = { LURE_SPELLS = { [100] = true }, CONTAINERS = setmetatable({}, { __index = function(_, id) return S.caught[id] end }) }
UnitCastingInfo = function() return casting end
GetWeaponEnchantInfo = function() return enchant[1], enchant[2] end
assert(loadfile(arg[1] .. "/Steps.lua"))("PylosFishing", fm)
local steps = fm.steps
eq(steps.WALK_POTION, 8827, "potion id")

-- Now() with the supply state S; lureSeconds is a field that the supply module keeps current
local function now()
    wire()
    local step, id = steps.Now()
    return step, id
end
local function expect(want, wantID, what)
    local step, id = now()
    eq(step, want, what .. " (step)")
    eq(id, wantID, what .. " (id)")
end

-- ---- pole
reset()
fm.db.keyPrepares = false
S.held, S.favourite, S.lure = false, 7, 3
expect(nil, nil, "keyPrepares off: nothing at all")
fm.db.keyPrepares = true
fm.mode.on = false
expect("pole", 7, "favourite pole, mode off")
S.favourite, S.poles = nil, { 1, 2 }
expect("choose", nil, "several poles")
S.poles = { 1 }
expect(nil, nil, "one pole and no favourite: nothing")
S.held = true
S.lure = 3
expect(nil, nil, "pole held, mode off")
fm.mode.on = true
expect("lure", 3, "pole held, mode on")

-- ---- lure
reset()
S.lure = 3
S.lureSecs = nil; expect("lure", 3, "no lure on the pole")
S.lureSecs = 24.9; expect("lure", 3, "24.9 s left")
S.lureSecs = 25; expect(nil, nil, "25 s left")
S.lureSecs = 30; expect(nil, nil, "30 s left: not yet")
S.lureSecs = H.SECRET; expect(nil, nil, "hidden time left: unknown")
S.lureSecs = nil; S.lure = nil; expect(nil, nil, "no lure in the bags")
S.lure = 3; fm.db.autoSupplies = false; expect(nil, nil, "switched off")
fm.db.autoSupplies = nil; expect("lure", 3, "nil is on")

-- retry time of a lure and failed tries
steps.step, steps.item = "lure", 3
S.counts[3] = 5
H.now = 1000
enchant = { true, 31000 }
steps.Pressed()
eq(fm.supply.lureID, 3, "lure id noted"); eq(fm.char.lureID, 3, "and saved")
fm.supply.lureID = nil
H.advance(12); expect(nil, nil, "12 s after the try: still held")
H.advance(0.01); expect("lure", 3, "just over 12 s: again")
-- a failed try is forgotten
enchant = { false, 0 }
H.timers = {}
steps.step, steps.item = "lure", 3
steps.Pressed()
expect(nil, nil, "held after a press")
H.emit(fm, "UNIT_SPELLCAST_FAILED", "player", "x", 100)
expect("lure", 3, "failed lure spell forgets the try")
eq(refreshes, 1, "refresh after forgetting")
steps.Pressed()
H.emit(fm, "UNIT_SPELLCAST_INTERRUPTED", "target", "x", 100)
H.emit(fm, "UNIT_SPELLCAST_INTERRUPTED", "player", "x", 555)
H.emit(fm, "UNIT_SPELLCAST_INTERRUPTED", "player", "x", H.SECRET)
expect(nil, nil, "other unit, other spell or hidden id: kept")
casting = "Lure"
H.emit(fm, "UNIT_SPELLCAST_INTERRUPTED", "player", "x", 100)
expect(nil, nil, "still casting: kept")
casting = nil
H.emit(fm, "UNIT_SPELLCAST_INTERRUPTED", "player", "x", 100)
expect("lure", 3, "interrupted lure spell forgets")
-- enchant check one second after the press
H.timers = {}
steps.Pressed()
enchant = { true, 26000 }
H.advance(0.99); expect(nil, nil, "not checked before 1 s")
H.advance(0.02); expect(nil, nil, "enchant with 26 s: kept")
H.timers = {}; steps.Pressed(); enchant = { true, 24000 }; H.advance(1.01)
expect("lure", 3, "enchant under 25 s: forgotten")
H.timers = {}; steps.Pressed(); enchant = { false, 0 }; casting = "Lure"; H.advance(1.01)
expect(nil, nil, "no enchant but a cast is running: kept")
casting = nil
H.timers = {}; steps.Pressed(); enchant = { H.SECRET, 0 }; H.advance(1.01)
expect(nil, nil, "hidden enchant info: nothing")
H.timers = {}; steps.Pressed(); enchant = { false, 0 }; H.advance(1.01)
expect("lure", 3, "no enchant: forgotten")

-- ---- food
reset()
S.food = 4
S.foodOn = nil; expect(nil, nil, "food buff unknown")
S.foodOn = false; expect("food", 4, "buff absent")
S.foodOn, S.foodTimer = true, nil; expect(nil, nil, "buff on, timer unknown")
S.foodTimer = 29; expect("food", 4, "buff with 29 s")
S.foodTimer = 30; expect(nil, nil, "buff with 30 s")
S.foodTimer = H.SECRET; expect(nil, nil, "hidden timer")
S.foodOn, S.eating = false, true; expect("eating", nil, "eating now")
S.eating, S.food = false, nil; expect(nil, nil, "no food in the bags")
S.food = 4; fm.db.autoSupplies = false; expect(nil, nil, "switched off: no meal")
fm.db.autoSupplies = nil
H.now = 2000
fm.supply.ateAt = 1988; expect(nil, nil, "meal exactly 12 s ago: wait")
fm.supply.ateAt = 1987.9; expect("food", 4, "meal over 12 s ago")
S.lure = 3; expect("lure", 3, "lure comes before food")

-- ---- open and its guard
reset()
S.container, S.counts[5] = { id = 5, bag = 1, slot = 2 }, 3
expect("open", 5, "container")
fm.db.autoOpen = false; expect(nil, nil, "autoOpen false")
fm.db.autoOpen = nil
H.combat = true; expect(nil, nil, "no opening in combat"); H.combat = false
fm.line.cast = {}; expect(nil, nil, "cast not over"); fm.line.cast.result = "catch"
expect("open", 5, "cast over")
S.food, S.foodOn = 4, false; expect("food", 4, "food before open"); S.food = nil
H.now = 3000
steps.step, steps.item = "open", 5
steps.Pressed()
eq(used[#used], "remember:5", "container remembered, not counted at the press")
H.advance(11.9); expect(nil, nil, "same container 11.9 s after the press")
H.emit(fm, "BAG_UPDATE_DELAYED"); eq(used[#used], "remember:5", "still in the bags (full bags): not counted")
S.counts[5] = 2; expect("open", 5, "count went down: guard dropped")
H.emit(fm, "BAG_UPDATE_DELAYED"); eq(used[#used], "Container:5", "counted once it left the bags")
S.counts[5] = 3
steps.Pressed()
S.container = nil; S.counts[5] = 2
expect(nil, nil, "no container: nothing, and the guard is checked anyway")
S.container, S.counts[5] = { id = 5, bag = 1, slot = 2 }, 2
expect("open", 5, "a new piece was caught soon after")
S.counts[5] = 3; steps.Pressed()
S.container = { id = 6, bag = 1, slot = 3 }
expect("open", 6, "another container is not held back")
S.container = { id = 5, bag = 1, slot = 2 }
expect(nil, nil, "same one is held")
H.advance(12); expect("open", 5, "12 s after the press: tried again")

-- ---- pole counts, food counts
reset()
S.counts[9] = 1
steps.step, steps.item = "pole", 9
steps.Pressed()
eq(used[#used], "Fishing pole:9", "pole use counted at once")
used = {}
H.combat = true; steps.step, steps.item = "open", 5; steps.Pressed(); H.combat = false
eq(#used, 0, "nothing in combat")
steps.step, steps.item = "choose", nil; steps.Pressed()
steps.step, steps.item = nil, nil; steps.Pressed()
eq(#used, 0, "choose and cast count nothing")
steps.step, steps.item = "food", 4
H.now = 99500
S.counts[4] = 5
steps.Pressed()
eq(fm.supply.ateAt, 99500, "meal time noted")
eq(fm.supply.foodID, 4, "food id noted")
eq(#used, 0, "food not counted before the bags change")
S.counts[4] = 4
H.advance(14.9)
H.emit(fm, "BAG_UPDATE_DELAYED")
eq(used[1], "Fishing food:4", "food counted when the count went down within 15 s")
H.emit(fm, "BAG_UPDATE_DELAYED")
eq(#used, 1, "counted once")

-- ---- WhenUsed: window, replacement, several items
reset()
S.counts[1], S.counts[2] = 5, 5
steps.WhenUsed(1, "Lure")
steps.WhenUsed(2, "Potion")
H.advance(10)
S.counts[1] = 4
S.counts[2] = 4
H.emit(fm, "BAG_UPDATE_DELAYED")
eq(#used, 2, "several items wait")
used = {}
steps.WhenUsed(1, "Lure"); H.advance(15.1); S.counts[1] = 3
H.emit(fm, "BAG_UPDATE_DELAYED")
eq(#used, 0, "count went down too late")
steps.WhenUsed(1, "Lure")
H.advance(1)
steps.WhenUsed(1, "Lure") -- a repeated press replaces the entry (count 3 now)
S.counts[1] = 2
H.emit(fm, "BAG_UPDATE_DELAYED")
eq(#used, 1, "replaced entry counts once")
steps.WhenUsed(1, "Lure"); H.emit(fm, "BAG_UPDATE_DELAYED")
eq(#used, 1, "no change in the count: no count")

-- ---- WalkDue
reset()
S.counts[8827] = 1
S.walk = nil; wire(); eq(steps.WalkDue(), false, "unknown")
S.walk = 59.9; wire(); eq(steps.WalkDue(), true, "under 60")
S.walk = 60; wire(); eq(steps.WalkDue(), false, "60")
S.walk = 0; wire(); eq(steps.WalkDue(), true, "none active")
S.walk = H.SECRET; wire(); eq(steps.WalkDue(), false, "hidden")
S.walk = 10; S.counts[8827] = 0; wire(); eq(steps.WalkDue(), false, "no potion")

-- ---- the draught as a step of the key: only when switched on and due, then not again for a while
reset()
S.counts[8827] = 1; S.walk = 0; wire()
expect(nil, nil, "autoWalk off")
fm.db.autoWalk = true; expect("walk", 8827, "due and switched on")
S.walk = 300; wire(); expect(nil, nil, "effect running")
S.walk = 0; wire(); H.now = 1000
steps.step, steps.item = "walk", 8827; steps.Pressed()
expect(nil, nil, "tried a moment ago")
eq(steps.After(nil), nil, "After: not again either")
H.now = 1100; expect("walk", 8827, "retry after the wait")
eq(steps.After("lure"), "walk", "After: the draught is next")
-- the 30 s rule of lure and meal, and the draught before the lure
reset(); S.counts[8827] = 1; fm.db.autoWalk = true
S.walk = 31; wire(); expect(nil, nil, "31 s left: not yet")
S.walk = 29.9; wire(); expect("walk", 8827, "under 30 s left: renewed")
S.lure = 3; S.lureSecs = nil; wire(); expect("walk", 8827, "the draught goes before a missing lure")
eq(steps.After("walk"), "lure", "After the draught: the lure")
S.walk = 300; wire(); expect("lure", 3, "draught fine: the lure")

-- ---- After
reset()
fm.db.keyPrepares = false
eq(steps.After("pole"), nil, "After: keyPrepares off")
fm.db.keyPrepares = true; fm.mode.on = false
eq(steps.After("pole"), nil, "After: mode off")
fm.mode.on = true
wire()
eq(steps.After(nil), nil, "After: nothing, no current")
eq(steps.After("pole"), "cast", "After: nothing, a current")
S.lure = 3; S.food, S.foodOn = 4, false
eq(steps.After(nil), "lure", "After: lure first")
eq(steps.After("lure"), "food", "After lure: food")
eq(steps.After("food"), "lure", "After food: lure")
S.lure = nil
eq(steps.After("food"), "cast", "After food: no second meal")
eq(steps.After("eating"), "cast", "After eating: food is no answer")
S.eating = true
eq(steps.After(nil), nil, "After: eating is no answer")
S.eating = false
S.container, S.counts[5] = { id = 5, bag = 1, slot = 2 }, 2
eq(steps.After("food"), "open", "After food: container")
fm.db.autoOpen = false
eq(steps.After("food"), "cast", "After: autoOpen off")
fm.db.autoOpen = nil
fm.line.cast = {}
eq(steps.After("food"), "open", "After: the cast-not-over rule does not apply")
H.combat = true
eq(steps.After("food"), "open", "After: combat does not matter")
H.combat = false
-- current "open": the one being opened no longer counts
S.food = nil
steps.item = 5
S.counts[5] = 1; S.containers = { { id = 5 } }
eq(steps.After("open"), "cast", "After open: the last piece")
S.counts[5] = 2
eq(steps.After("open"), "open", "After open: another piece")
S.counts[5] = 1; S.containers = { { id = 5 }, { id = 6 } }
eq(steps.After("open"), "open", "After open: another container")
-- the guard applies to other currents
steps.step, steps.item = "open", 5
S.counts[5] = 2; steps.Pressed()
eq(steps.After("food"), "cast", "After: guarded container")
H.advance(12)
eq(steps.After("food"), "open", "After: guard over")
-- a container that was just caught
reset(); wire()
S.caught[9] = true
H.listen(fm, "CATCH", { { id = 8, qty = 1 } })
eq(steps.After("pole"), "cast", "After: caught thing is no container")
S.locked[7] = true
H.listen(fm, "CATCH", { { id = 7, qty = 1 } })
eq(steps.After("pole"), "cast", "After: a locked chest is never announced as the next thing to open")
H.listen(fm, "CATCH", { { id = 8, qty = 1 }, { id = 9, qty = 1 } })
eq(steps.After("pole"), "open", "After: container just caught")
eq(steps.After("open"), "cast", "After open: caught does not count")
H.advance(3)
eq(steps.After("pole"), "open", "After: caught 3 s ago still counts")
H.advance(0.1)
eq(steps.After("pole"), "cast", "After: caught more than 3 s ago is forgotten")
H.listen(fm, "CATCH", { { id = 9, qty = 1 } })
H.listen(fm, "CONTAINER_OPENED")
eq(steps.After("pole"), "cast", "After: forgotten on CONTAINER_OPENED")
H.listen(fm, "CATCH", { { id = 9, qty = 1 } })
S.container, S.counts[5] = { id = 5, bag = 1, slot = 1 }, 1
eq(steps.After("pole"), "open", "After: found in the bags")
S.container = nil
eq(steps.After("pole"), "cast", "After: caught one forgotten once it was found in the bags")
H.listen(fm, "CATCH", { { id = 9, qty = 1 } }); fm.db.autoOpen = false
eq(steps.After("pole"), "cast", "After: autoOpen off ignores caught")

print("steps tests ok")
