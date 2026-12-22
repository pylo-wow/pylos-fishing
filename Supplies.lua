-- Supplies.lua: which lure and food to use, what is active now, and chat hints about lures.
local _, fm = ...
local L, LF = fm.L, fm.LF
local supply = {}
fm.supply = supply
supply.ateAt = -100
supply.lureID = nil -- lure on the pole and last meal used, set by Steps; the lure is still on the pole after a /reload
supply.triedLure = nil -- the lure the key was pressed for last: while another one is on it may not have stuck
supply.foodID = nil
supply.lureSeconds = nil
supply.LURE_LOW = 25 -- with fewer seconds left it is renewed
supply.FOOD_LOW = 30

local LURES, LURE_MIN, FOODS = fm.data.LURES, fm.data.LURE_MIN_SKILL, fm.data.FOODS
local WATER_WALKING = 11319
local EATING_GRACE = 1.5
local FALLBACK_LURE = 6529
local toldNone, toldLocked = false, false

local function lureBonus(id) return LURES[id] end
local function foodBonus(id) return FOODS[id][1] end

-- aura lookup that survives errors and hidden results: data, known
local function lookup(name, ...)
    local fn = C_UnitAuras and C_UnitAuras[name]
    if not fn then return nil, false end
    local ok, data = pcall(fn, ...)
    if not ok or fm.IsHidden(data) then return nil, false end
    return data, true
end

local LUREMASTER = 1225455 -- legacy talent: a chance of an extra fish while a lure is active

-- anywhere: it need not be in the bags
local function usableLure(id, anywhere)
    local rank = fm.skill.Rank()
    return (anywhere or fm.ItemCount(id) > 0) and (not rank or rank >= (LURE_MIN[id] or 1))
end

local function usableFood(id, anywhere)
    if not anywhere and fm.ItemCount(id) == 0 then return false end
    local info = C_Item and C_Item.GetItemInfo or GetItemInfo
    local level = select(5, info(id))
    return not level or UnitLevel("player") >= level
end

supply.UsableLure, supply.UsableFood = usableLure, usableFood -- in the bags and allowed at this skill and level

function supply.Luremaster() return fm.LegacyRank(LUREMASTER) > 0 end

-- what a minute of a lure or meal costs, and 1 when its price is not known (0 else); only shown, the plan does not ask for it
function supply.PerMinute(id)
    local minutes = FOODS[id] and fm.data.FOOD_MINUTES or fm.data.LURE_MINUTES[id] or fm.data.LURE_MINUTES.other
    local cost = fm.worth.Cost(id)
    return cost / minutes, cost == 0 and not fm.data.FREE[id] and 1 or 0
end

-- of two with the same bonus: the lower number first
function supply.Rank(id) return (fm.data.SPARE[id] and 1e7 or 0) + (id or 0) end

-- What is on, for the plan: { id, bonus } (bonus nil: not known, it stays in the skill and is never replaced), nil when
-- nothing is or it runs out; then the bonus of it that is part of the skill now.
local function lureOn()
    if not supply.lureSeconds then return nil, 0 end
    local bonus = LURES[supply.lureID]
    return supply.lureSeconds >= supply.LURE_LOW and { id = supply.lureID, bonus = bonus } or nil, bonus or 0
end

local function foodOn()
    local on = supply.FoodOn()
    if on == nil then return {}, 0 end -- hidden: no meal is planned
    local left, points
    if on then left, points = supply.FoodTimer() end
    local meal = FOODS[supply.foodID]
    if on and not points and meal then points = meal[1] end
    if supply.EatingNow() then return { id = supply.foodID, bonus = meal[1] }, points or 0 end -- it may have been the last one in the bags
    if not on or left and left < supply.FOOD_LOW then return nil, points or 0 end
    return { id = meal and meal[1] == points and supply.foodID or nil, bonus = points }, points or 0
end

-- how much of the skill comes from the lure and the meal that are on
function supply.Working()
    local _, lure = lureOn()
    local _, food = foodOn()
    if supply.lureSeconds and not LURES[supply.lureID] then lure = fm.data.UNKNOWN_LURE end
    return lure, food
end

-- The choices for one side: what is on (or nothing), then each usable item that gives more. `from`: see supply.Plan.
local function choices(set, bonusOf, usable, on, may, from, none)
    local list = { { id = on and on.id, bonus = on and on.bonus or 0, swap = none or 0 } }
    if not may or on and not on.bonus then return list end
    for id in pairs(set) do
        local bonus = bonusOf(id)
        local swap = on and 1 or 0
        if from then swap = from(id) end
        if swap and bonus > list[1].bonus and usable(id, from ~= nil) then
            list[#list + 1] = { id = id, new = id, bonus = bonus, swap = swap }
        end
    end
    return list
end

-- Is pair a the better one? Enough skill first; when it is not to be had, the most. Then the one that replaces less of what
-- is on, then the weaker one, then a fixed order (supply.Rank).
local ORDER = { "swap", "bonus", "lureBonus", "lureRank", "foodRank" }
local function better(a, b)
    if a.enough ~= b.enough then return a.enough end
    if not a.enough and a.bonus ~= b.bonus then return a.bonus > b.bonus end
    for _, key in ipairs(ORDER) do
        if a[key] ~= b[key] then return a[key] < b[key] end
    end
    return false
end

-- The one rule for lure and food: the weakest pair from the bags with which no fish gets away, else the strongest.
-- What is on counts. With Luremaster there is always a lure.
-- how: place = { map, sub } of another zone (nothing is on there), extra = skill that comes on top, all = also what is switched
-- off, noPole = there is none for a lure, fresh = as if nothing were on, from = function(id): items from elsewhere too, it
-- returns how much trouble one is to get (the least comes first), nil when it is not to be had; none = the same for
-- no lure or no meal (0 when not given).
-- Returns { lure, food = the ids that are to be on (nil: none, or not known), lureBonus, foodBonus, newLure, newFood = the
-- ids the key has to use for that, noLure, noFood = why there is none, enough = no fish gets away, hopeless = every fish does, whatever you use }.
function supply.Plan(how)
    how = how or {}
    local db, place = fm.db, how.place
    local need, _
    if place then _, need = fm.skill.NeedsOf(place.map, place.sub)
    else _, need = fm.skill.ZoneNeeds((fm.Whereabouts())) end
    local total = fm.skill.Total()
    local lure, lureIn = lureOn()
    local food, foodIn = foodOn()
    if place or how.fresh then
        lure, food = nil, nil
        lureIn, foodIn = supply.Working()
    end
    local base = (total or 0) - lureIn - foodIn + (how.extra or 0)
    local lures = choices(LURES, lureBonus, usableLure, lure, not how.noPole and (how.all or db.autoSupplies ~= false), how.from, how.none)
    local foods = choices(FOODS, foodBonus, usableFood, food, how.all or db.autoSupplies ~= false, how.from, how.none)
    local master = supply.Luremaster()
    if master and not lure and #lures > 1 then table.remove(lures, 1) end
    local best
    for _, l in ipairs(lures) do
        for _, f in ipairs(foods) do
            local bonus = l.bonus + f.bonus
            local pair = { l = l, f = f, bonus = bonus, enough = need ~= nil and total ~= nil and base + bonus >= need, swap = l.swap + f.swap,
                lureBonus = l.bonus, lureRank = supply.Rank(l.id), foodRank = supply.Rank(f.id) }
            if not best or better(pair, best) then best = pair end
        end
    end
    local needless, empty = "none needed here", "nothing usable in the bag"
    -- even the strongest pair lands no fish (0 % is 100 under the safe skill): keep it
    local hopeless = need and total and not how.from and base + best.bonus <= need - 100
    if hopeless then
        best = { l = { id = lure and lure.id, bonus = lure and lure.bonus or 0 }, f = { id = food and food.id, bonus = food and food.bonus or 0 } }
        empty = "every fish gets away anyway"
    end
    local l, f = best.l, best.f
    return { lure = l.id, lureBonus = l.bonus, newLure = l.new, food = f.id, foodBonus = f.bonus, newFood = f.new, enough = best.enough, hopeless = hopeless,
        noLure = not lure and not l.new and (best.enough and not master and needless or empty) or nil,
        noFood = not food and not f.new and (best.enough and needless or empty) or nil }
end

function supply.FoodOn()
    local data, known = lookup("GetPlayerAuraBySpellID", fm.data.FOOD_BUFF)
    if known then return data ~= nil end
end

-- seconds left, bonus; nil without the buff and for a part that is hidden
function supply.FoodTimer()
    local data, known = lookup("GetPlayerAuraBySpellID", fm.data.FOOD_BUFF)
    if not (known and data) then return end
    local ends, points = data.expirationTime, data.points and data.points[1]
    local left = ends and not fm.IsHidden(ends) and ends > 0 and math.max(0, ends - GetTime()) or nil
    if fm.IsHidden(points) then points = nil end
    return left, points
end

function supply.Eating()
    if GetTime() - supply.ateAt <= EATING_GRACE then return true end
    for _, food in pairs(FOODS) do
        if lookup("GetPlayerAuraBySpellID", food[2]) then return true end
    end
    return false
end

-- a fishing meal the key began: its bonus is not there yet
local MEAL_SECONDS = 15
function supply.EatingNow()
    local meal = FOODS[supply.foodID]
    if not meal or GetTime() - supply.ateAt > MEAL_SECONDS or not supply.Eating() then return false end
    if not supply.FoodOn() then return true end
    local left, points = supply.FoodTimer()
    return left ~= nil and left < supply.FOOD_LOW or points ~= nil and points < meal[1] -- over one that runs out, or a weaker one
end

function supply.WaterWalk()
    local data, known = lookup("GetPlayerAuraBySpellID", WATER_WALKING)
    if known and not data and C_UnitAuras.GetAuraDataBySpellName then
        data, known = lookup("GetAuraDataBySpellName", "player", "Water Walking")
    end
    if not known then return end
    if not data then return 0 end
    local ends = data.expirationTime
    if fm.IsHidden(ends) then return end
    if not ends or ends == 0 then return math.huge end
    return math.max(0, ends - GetTime())
end

local ENCHANTS = fm.data.LURE_ENCHANTS
-- does this lure put on one of the enchants we know? nil without a lure
local function listed(id)
    if not id then return nil end
    for _, item in pairs(ENCHANTS) do if LURES[item] == LURES[id] then return true end end
    return false
end

-- Read from the game each tick, and on the spot where a step asks: a pole put on a moment ago would show no lure until
-- the next tick, and "apply a lure" flashed up for a pole that has one.
function supply.RefreshLure()
    if not fm.rod.Held() then
        supply.lureSeconds = nil
        return
    end
    local ok, has, ms, _, enchant = pcall(GetWeaponEnchantInfo)
    if not ok or fm.IsHidden(has) or fm.IsHidden(ms) then return end
    supply.lureSeconds = has and ms and ms / 1000 or nil
    if not supply.lureSeconds or not enchant or fm.IsHidden(enchant) then return end
    -- the game tells which one it is: the one the key was pressed for may not have stuck, or it was put on by hand
    local item = ENCHANTS[enchant]
    if not item then
        if listed(supply.lureID) ~= false then supply.lureID = listed(supply.triedLure) == false and supply.triedLure or nil end
    elseif LURES[supply.lureID] ~= LURES[item] then
        supply.lureID = LURES[supply.triedLure] == LURES[item] and supply.triedLure or item
    end
end
fm.OnTick(supply.RefreshLure)

fm.OnInit(function()
    supply.lureID, supply.foodID = fm.char.lureID, fm.char.foodID
    local db = fm.db -- up to 1.1.0 lure and food had a switch each: with one off nothing is used up unasked
    if db.autoLure == false or db.autoFood == false then db.autoSupplies = false end
    db.autoLure, db.autoFood = nil, nil
end)

local function hintsOn()
    return fm.db.keyPrepares and fm.db.autoSupplies ~= false
end

-- no lure at all, or only lures that are too demanding: say so once until a usable one has been there
local function lureHints()
    if not hintsOn() then return end
    local rank = fm.skill.Rank()
    local any, easiest
    for id in pairs(LURES) do
        if fm.ItemCount(id) > 0 then
            if not rank or rank >= (LURE_MIN[id] or 1) then
                toldNone, toldLocked = false, false
                return
            end
            any = true
            if not easiest or (LURE_MIN[id] or 1) < (LURE_MIN[easiest] or 1) then easiest = id end
        end
    end
    if not any and not toldNone then
        toldNone = true
        fm.Print(LF("You have no fishing lure. Fishing works without one; the cheapest, %s, is sold by fishing suppliers.", fm.ItemName(FALLBACK_LURE) or "Shiny Bauble"))
    elseif any and not toldLocked then
        toldLocked = true
        fm.Print(LF("Your lures need more skill: %s requires %s, you have %s.", fm.ItemLink(easiest), LURE_MIN[easiest] or 1, rank))
    end
end

fm.WhenMode(function(on)
    if on then lureHints() end
end)

fm.Listen("SKILL_UP", function(new, old)
    if fm.keys then fm.keys.Refresh() end
    if not (fm.mode.on and hintsOn()) then return end
    lureHints()
    local ids = {}
    for id in pairs(LURES) do
        local need = LURE_MIN[id] or 1
        if old < need and new >= need and fm.ItemCount(id) > 0 then ids[#ids + 1] = id end
    end
    if #ids == 0 then return end
    table.sort(ids)
    local links = {}
    for i, id in ipairs(ids) do links[i] = fm.ItemLink(id) end
    fm.Print(LF("%s can be used now.", table.concat(links, ", ")))
end)
