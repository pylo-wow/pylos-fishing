-- What the cast key does next: equip a pole, apply a lure, eat, open a container, or cast.
local _, fm = ...
local steps = {}
fm.steps = steps
steps.WALK_POTION = 8827
steps.step = nil -- the step the buttons are loaded with and its item, set by Keys
steps.item = nil

local RETRY = 12     -- seconds before the same lure, meal or container is tried again
local SWAP_RETRY = 120 -- the same for a stronger lure over one that still works: the game may ask, and the player say no
local LOW = 30       -- the draught with less time left than this is renewed
local USE_WINDOW = 15 -- seconds in which the bag count must drop for a use to count
local CAUGHT_FOR = 3 -- seconds a just caught container is announced before it shows up in the bags

local lureAt         -- time of the last lure try
local walkAt         -- time of the last water walking draught
local opened         -- { id, at, count } of the container tried last
local caught         -- { id, at } of a caught container that is not in the bags yet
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

-- id of the next container worth trying; a container that stayed after a press (bags full) waits
local function openStep()
    local c = fm.boxes.Next()
    if opened and fm.ItemCount(opened.id) < opened.count then opened = nil end
    if c then caught = nil end
    if c and not (opened and opened.id == c.id and GetTime() - opened.at < RETRY) then return c.id end
    return nil
end

-- id of what can be opened after the container being opened now, or nil
local function openAfter()
    local item = steps.item
    if item and fm.ItemCount(item) > 1 then return item end
    for _, c in ipairs(fm.boxes.All()) do
        if c.id ~= item then return c.id end
    end
    return nil
end

function steps.Now()
    local db = fm.db
    if not db.keyPrepares then return nil end
    if not fm.rod.Held() then
        local favourite, poles = fm.rod.Favourite()
        if favourite then return "pole", favourite end
        if poles and #poles > 1 then return "choose" end
        return nil
    end
    if not fm.mode.on then return nil end
    local walk = walkStep() -- the water walking draught comes first: it is the first press of all
    if walk then return "walk", walk end
    local lure = lureStep()
    if lure then return "lure", lure end
    local food, foodID = foodStep()
    if food then return food, foodID end
    local cast = fm.line.cast
    if db.autoOpen == false or InCombatLockdown() or (cast and not cast.result) then return nil end
    local id = openStep()
    if id then return "open", id end
    return nil
end

-- step and item id of the press after `current`, for the preview (nil current = a cast)
function steps.After(current)
    if not fm.db.keyPrepares or not fm.mode.on then return nil end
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
    if fm.db.autoOpen ~= false then
        local id
        if current == "open" then
            id = openAfter()
            if id then caught = nil end -- it is in the bags, so it is not announced again later
        else
            id = openStep() or (caught and GetTime() - caught.at <= CAUGHT_FOR and caught.id)
        end
        if id then return "open", id end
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

function steps.Pressed()
    if InCombatLockdown() then return end
    local step, item, now = steps.step, steps.item, GetTime()
    if step == "pole" then
        fm.CountItemUse(item, "Fishing pole")
    elseif step == "open" then
        opened = { id = item, at = now, count = fm.ItemCount(item) }
        fm.RememberContainer(item)
        steps.WhenUsed(item, "Container") -- counted when it left the bags: full bags keep it, every retry would count
    elseif step == "lure" then
        lureAt = now
        fm.supply.lureID, fm.supply.triedLure, fm.char.lureID = item, item, item
        steps.WhenUsed(item, "Lure")
        C_Timer.After(1, checkEnchant)
    elseif step == "walk" then
        walkAt = now
        steps.WhenUsed(item, "Potion")
    elseif step == "food" then
        fm.supply.ateAt = now
        fm.supply.foodID, fm.char.foodID = item, item
        steps.WhenUsed(item, "Fishing food")
    end
end

-- a use can be cancelled, so it only counts when the bags lose an item soon after
function steps.WhenUsed(id, kind)
    waiting[id] = { kind = kind, count = fm.ItemCount(id), at = GetTime() }
end

fm.On("BAG_UPDATE_DELAYED", function()
    for id, use in pairs(waiting) do
        local late = GetTime() - use.at > USE_WINDOW
        if late or fm.ItemCount(id) < use.count then
            waiting[id] = nil
            if not late then fm.CountItemUse(id, use.kind) end
        end
    end
end)

for _, event in ipairs({ "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED" }) do
    fm.On(event, function(unit, _, spellID)
        if unit == "player" and not fm.IsHidden(spellID) and fm.data.LURE_SPELLS[spellID] then forgetLure() end
    end)
end

fm.Listen("CATCH", function(items)
    for _, item in ipairs(items or {}) do
        if fm.data.CONTAINERS[item.id] then -- a locked chest is on no list of boxes to open: never announced
            caught = { id = item.id, at = GetTime() }
            return
        end
    end
end)

fm.Listen("CONTAINER_OPENED", function() caught = nil end)

-- `limit`: seconds left below which it is due (the gamepad key looks 60 s ahead, the auto-use LOW like lure and meal)
function steps.WalkDue(limit)
    local left = fm.supply.WaterWalk()
    return left ~= nil and not fm.IsHidden(left) and left < (limit or 60) and fm.ItemCount(steps.WALK_POTION) > 0
end
