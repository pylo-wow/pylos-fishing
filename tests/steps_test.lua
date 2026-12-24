local dir = arg[0]:gsub("[^/\\]*$", "")
local H = dofile(dir .. "harness.lua")
local eq = H.eq

local fm = H.newFm()
local S -- what the fake neighbours report; reset per case
local used, refreshes = {}, 0
local casting, enchant = nil, { false, 0 }
local function reset()
    S = { held = true, pole = nil, lure = nil, lureSecs = nil, food = nil, foodOn = nil,
        foodTimer = nil, eating = false, container = nil, containers = {}, counts = {}, walk = nil, caught = {}, locked = {} }
    fm.db = {}
    fm.char = {}
    fm.mode = { on = true }
    fm.line = {}
    fm.supply = { ateAt = nil, lureID = nil, foodID = nil }
    used, refreshes, casting, enchant = {}, 0, nil, { false, 0 }
    H.combat = false
end
fm.rod = { Held = function() return S.held end, Best = function() return S.pole end }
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
fm.worth = { Spend = function(id) used[#used + 1] = id end }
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
S.held, S.pole, S.lure = false, 7, 3
fm.mode.on = false
expect("pole", 7, "the best pole, mode off")
S.pole = nil
expect(nil, nil, "no pole: nothing")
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

-- it failed at once: the next press is the lure again, not a cast; a slow start of the application counts anew
H.timers = {}; steps.Pressed(); H.advance(0.24); expect(nil, nil, "a moment"); H.advance(0.02); expect("lure", 3, "nothing began: again")
H.timers = {}; steps.Pressed(); H.advance(0.3); casting = "Lure"; H.emit(fm, "UNIT_SPELLCAST_START", "player", "x", 100); expect(nil, nil, "it began late: held"); casting = nil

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

-- ---- containers are no step of the key, they open by themselves (Boxes.lua)
reset()
S.container, S.counts[5] = { id = 5, bag = 1, slot = 2 }, 3
expect(nil, nil, "a container in the bags: the key casts")
eq(steps.After(nil), nil, "and none is announced")

-- ---- food counts
reset()
H.combat = true; steps.step, steps.item = "food", 5; steps.Pressed(); H.combat = false
eq(#used, 0, "nothing in combat")
steps.step, steps.item = nil, nil; steps.Pressed()
eq(#used, 0, "a cast counts nothing")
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
eq(used[1], 4, "food counted when the count went down within 15 s")
H.emit(fm, "BAG_UPDATE_DELAYED")
eq(#used, 1, "counted once")

-- ---- a meal that did not begin is tried once more, then the key casts
reset(); H.now, H.timers = 5000, {}; S.food, S.foodOn, S.counts[4] = 4, false, 5
local function Eat() steps.step, steps.item = "food", 4; steps.Pressed() end
Eat(); expect(nil, nil, "a moment"); H.advance(2.1); expect("food", 4, "not begun: again"); Eat(); H.advance(2.1); expect(nil, nil, "twice: cast for now"); H.advance(10); expect("food", 4, "later again")
Eat(); S.counts[4] = 4; H.advance(2.1); expect(nil, nil, "eaten: not again")
H.advance(20); casting, fm.supply.ateAt = "Lure", nil; Eat(); eq(fm.supply.ateAt, nil, "while the lure is put on it cannot be eaten: not tried"); casting = nil

-- ---- WhenUsed: window, replacement, several items
reset()
S.counts[1], S.counts[2] = 5, 5
steps.WhenUsed(1)
steps.WhenUsed(2)
H.advance(10)
S.counts[1] = 4
S.counts[2] = 4
H.emit(fm, "BAG_UPDATE_DELAYED")
eq(#used, 2, "several items wait")
used = {}
steps.WhenUsed(1); H.advance(15.1); S.counts[1] = 3
H.emit(fm, "BAG_UPDATE_DELAYED")
eq(#used, 0, "count went down too late")
steps.WhenUsed(1)
H.advance(1)
steps.WhenUsed(1) -- a repeated press replaces the entry (count 3 now)
S.counts[1] = 2
H.emit(fm, "BAG_UPDATE_DELAYED")
eq(#used, 1, "replaced entry counts once")
steps.WhenUsed(1); H.emit(fm, "BAG_UPDATE_DELAYED")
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
fm.mode.on = false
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

print("steps tests ok")
