-- What the cast key does next: equip a pole, apply a lure, eat, or cast. (Containers open by themselves, Boxes.lua.)
local _, fm = ...
local steps = {}
fm.steps = steps
steps.WALK_POTION = 8827
steps.step = nil -- the step the buttons are loaded with and its item, set by Keys
steps.item = nil

local RETRY = 12     -- seconds before the same lure or meal is tried again
local SWAP_RETRY = 120 -- the same for a stronger lure over one that still works: the game may ask, and the player say no
local LOW = 30       -- the draught with less time left than this is renewed
local USE_WINDOW = 15 -- seconds in which the bag count must drop for a use to count

local lureAt         -- time of the last lure try
local walkAt         -- time of the last water walking draught
local waiting = {}   -- item id -> { kind, count, at }: uses that wait for the bag count to drop

-- id of the lure to apply, or nil
local function lureStep()
    if fm.db.autoSupplies == false then return nil end
    local supply = fm.supply
    supply.RefreshLure()
    local left = supply.lureSeconds
    if fm.IsHidden(left) then return nil end
    local works = left and left >= supply.LURE_LOW
    if lureAt and GetTime() - lureAt <= (works and SWAP_RETRY or RETRY) then return nil end
    return supply.Plan().newLure
end

-- "eating", or "food" and its id, or nil
local function foodStep()
    if fm.db.autoSupplies == false then return nil end
    local supply = fm.supply
    local on = supply.FoodOn()
    if on == nil then return nil end
    local left = on and supply.FoodTimer()
    if fm.IsHidden(left) then return nil end
    if supply.EatingNow() or (not on or left and left < supply.FOOD_LOW) and supply.Eating() then return "eating" end
    if supply.ateAt and GetTime() - supply.ateAt <= RETRY then return nil end
    local id = supply.Plan().newFood
    if id then return "food", id end
    return nil
end

-- id of the water walking draught when it is switched on (db.autoWalk) and due
local function walkStep()
    if fm.db.autoWalk ~= true or not steps.WalkDue(LOW) then return nil end
    if walkAt and GetTime() - walkAt <= RETRY then return nil end
    return steps.WALK_POTION
end

function steps.Now()
    if not fm.rod.Held() then
        local pole = fm.rod.Best()
        if pole then return "pole", pole end
        return nil
    end
    if not fm.mode.on then return nil end
    local walk = walkStep() -- the water walking draught comes first: it is the first press of all
    if walk then return "walk", walk end
    local lure = lureStep()
    if lure then return "lure", lure end
    local food, foodID = foodStep()
    if food then return food, foodID end
    return nil
end

-- step and item id of the press after `current`, for the preview (nil current = a cast)
function steps.After(current)
    if not fm.mode.on then return nil end
    if current ~= "walk" then
        local walk = walkStep()
        if walk then return "walk", walk end
    end
    local lure = current ~= "lure" and lureStep()
    if lure then return "lure", lure end
    if current ~= "food" and current ~= "eating" then
        local food, foodID = foodStep()
        if food == "food" then return food, foodID end
    end
    if current then return "cast" end
    return nil
end

local function forgetLure()
    if UnitCastingInfo("player") then return end -- the application is still running
    lureAt = nil
    fm.keys.Refresh()
end

-- a lure that did not stick must not block the step for the whole retry time
local function checkEnchant()
    local has, expires = GetWeaponEnchantInfo()
    if fm.IsHidden(has) or fm.IsHidden(expires) then return end
    if not has or (expires and expires / 1000 < fm.supply.LURE_LOW) then forgetLure() end
end

-- The same for a meal: walking still, or in the middle of something else. The second time in a row the key casts for now.
local MEAL_CHECK = 2 -- seconds; the first of them it always counts as eating (Supplies.lua)
local mealFailed = false
local function checkMeal(id)
    local failed = waiting[id] ~= nil and fm.ItemCount(id) >= waiting[id].count and not fm.supply.Eating()
    if failed and not mealFailed then
        waiting[id] = nil
        fm.supply.ateAt = -100
        fm.keys.Refresh()
    end
    mealFailed = failed and not mealFailed
end

function steps.Pressed()
    if InCombatLockdown() then return end
    local step, item, now = steps.step, steps.item, GetTime()
    if step == "lure" then
        lureAt = now
        fm.supply.lureID, fm.supply.triedLure, fm.char.lureID = item, item, item
        steps.WhenUsed(item)
        -- soon: it can fail before this runs (walking still), and the next press would cast without it; later for a slow connection
        C_Timer.After(0.25, checkEnchant)
        C_Timer.After(1, checkEnchant)
    elseif UnitCastingInfo("player") then return -- nothing else can be used while the lure is put on: not tried
    elseif step == "walk" then
        walkAt = now
        steps.WhenUsed(item)
    elseif step == "food" then
        fm.supply.ateAt = now
        fm.supply.foodID, fm.char.foodID = item, item
        steps.WhenUsed(item)
        C_Timer.After(MEAL_CHECK, function() checkMeal(item) end)
    end
end

-- what the session used up (a lure, food, a draught, a camp item): a use can be cancelled, so it only counts when the bags lose an item soon after
function steps.WhenUsed(id)
    waiting[id] = { count = fm.ItemCount(id), at = GetTime() }
end

fm.On("BAG_UPDATE_DELAYED", function()
    for id, use in pairs(waiting) do
        local late = GetTime() - use.at > USE_WINDOW
        if late or fm.ItemCount(id) < use.count then
            waiting[id] = nil
            if not late then fm.worth.Spend(id) end
        end
    end
end)

fm.On("UNIT_SPELLCAST_START", function(unit, _, spellID)
    if unit == "player" and not fm.IsHidden(spellID) and fm.data.LURE_SPELLS[spellID] then lureAt = GetTime() end -- the first check may have come too early
end)

for _, event in ipairs({ "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED" }) do
    fm.On(event, function(unit, _, spellID)
        if unit == "player" and not fm.IsHidden(spellID) and fm.data.LURE_SPELLS[spellID] then forgetLure() end
    end)
end

-- `limit`: seconds left below which it is due (the gamepad key looks 60 s ahead, the auto-use LOW like lure and meal)
function steps.WalkDue(limit)
    local left = fm.supply.WaterWalk()
    return left ~= nil and not fm.IsHidden(left) and left < (limit or 60) and fm.ItemCount(steps.WALK_POTION) > 0
end
