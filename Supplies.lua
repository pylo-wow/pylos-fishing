-- Which lure and food to use, what is active now, and chat hints about lures.
local _, fm = ...
local L, LF = fm.L, fm.LF
local supply = {}
fm.supply = supply
supply.ateAt = -100
supply.lureID = nil -- set by Steps; the lure is still on the pole after a /reload
supply.triedLure = nil -- the key was pressed for it last; it may not have stuck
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

-- survives errors and hidden results: data, known
local function lookup(name, ...)
    local fn = C_UnitAuras and C_UnitAuras[name]
    if not fn then return nil, false end
    local ok, data = pcall(fn, ...)
    if not ok or fm.IsHidden(data) then return nil, false end
    return data, true
end

local LUREMASTER = 1225455 -- legacy talent: a chance of an extra fish while a lure is on

-- anywhere: it need not be in the bags
local function usableLure(id, anywhere)
    local rank = fm.skill.Rank()
    return (anywhere or fm.ItemCount(id) > 0) and (not rank or rank >= (LURE_MIN[id] or 1))
end

local function usableFood(id, anywhere)
    if not anywhere and fm.ItemCount(id) == 0 then return false end
    local level = select(5, C_Item.GetItemInfo(id))
    return not level or UnitLevel("player") >= level
end

function supply.Luremaster() return fm.LegacyRank(LUREMASTER) > 0 end

-- copper, and 1 when the price is not known (0 else); only shown, the plan does not ask for it
function supply.PerMinute(id)
    local minutes = FOODS[id] and fm.data.FOOD_MINUTES or fm.data.LURE_MINUTES[id] or fm.data.LURE_MINUTES.other
    local cost = fm.worth.Cost(id)
    return cost / minutes, cost == 0 and not fm.data.FREE[id] and 1 or 0
end

-- of two with the same bonus: the lower number first
function supply.Rank(id) return (fm.data.SPARE[id] and 1e7 or 0) + (id or 0) end

-- { id, bonus } (bonus nil: not known, never replaced), nil when nothing is on or it runs out; then the bonus that is part of
-- the skill now.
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

-- the skill that comes from the lure and the meal that are on
function supply.Working()
    local _, lure = lureOn()
    local _, food = foodOn()
    if supply.lureSeconds and not LURES[supply.lureID] then lure = fm.data.UNKNOWN_LURE end
    return lure, food
end

-- What is on (or nothing), then each usable item that gives more. `from`: see supply.Plan.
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

-- Enough skill first, else the most; then what replaces less, the weaker one, a fixed order (supply.Rank).
local ORDER = { "swap", "bonus", "lureBonus", "lureRank", "foodRank" }
local function better(a, b)
    if a.enough ~= b.enough then return a.enough end
    if not a.enough and a.bonus ~= b.bonus then return a.bonus > b.bonus end
    for _, key in ipairs(ORDER) do
        if a[key] ~= b[key] then return a[key] < b[key] end
    end
    return false
end

-- The one rule for lure and food: the weakest pair from the bags with which no fish gets away, else the strongest. What is on
-- counts. With Luremaster there is always a lure.
-- how: place = { map, sub } of another zone (nothing is on there), extra = skill on top, all = also what is switched off, noPole =
-- there is none for a lure, fresh = as if nothing were on, from = function(id): items from elsewhere too, returns how much trouble
-- one is to get (the least comes first) or nil; none = the same for no lure or no meal (0 when not given).
-- Returns { lure, food = ids to be on (nil: none, or not known), lureBonus, foodBonus, newLure, newFood = ids the key has to use
-- for that, noLure, noFood = why there is none, enough = no fish gets away, hopeless = every fish does, whatever you use }.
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
    -- not even the strongest pair lands a fish (0 % is 100 under the safe skill)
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

-- a meal the key began: its bonus is not there yet
local MEAL_SECONDS = 15
function supply.EatingNow()
    local meal = FOODS[supply.foodID]
    if not meal or GetTime() - supply.ateAt > MEAL_SECONDS or not supply.Eating() then return false end
    if not supply.FoodOn() then return true end
    local left, points = supply.FoodTimer()
    return left ~= nil and left < supply.FOOD_LOW or points ~= nil and points < meal[1]
end

function supply.WaterWalk()
    local data, known = lookup("GetPlayerAuraBySpellID", WATER_WALKING)
    if known and not data and C_UnitAuras.GetAuraDataBySpellName then -- the one of a shaman: another id, the same name
        data, known = lookup("GetAuraDataBySpellName", "player", C_Spell.GetSpellName(WATER_WALKING) or "Water Walking")
    end
    if not known then return end
    if not data then return 0 end
    local ends = data.expirationTime
    if fm.IsHidden(ends) then return end
    if not ends or ends == 0 then return math.huge end
    return math.max(0, ends - GetTime())
end

-- once before it ends; later when the next press of the cast key drinks the draught anyway
local WARN, WARN_AUTO, warned = 30, 10, false
fm.OnTick(function()
    local left = fm.db.walkWarn ~= false and supply.WaterWalk()
    if not left then return end
    local auto = fm.db.autoWalk and fm.mode.on and fm.ItemCount(fm.steps.WALK_POTION) > 0
    if left == 0 or left > WARN then
        warned = false
    elseif not warned and left <= (auto and WARN_AUTO or WARN) then
        warned = true
        fm.Alert(LF("Water walking ends in %d seconds.", math.ceil(left)))
    end
end)

local ENCHANTS = fm.data.LURE_ENCHANTS
-- nil without a lure
local function listed(id)
    if not id then return nil end
    for _, item in pairs(ENCHANTS) do if LURES[item] == LURES[id] then return true end end
    return false
end

-- Each tick, and on the spot where a step asks: "apply a lure" flashed up for a pole put on a moment ago that has one.
function supply.RefreshLure()
    if not fm.rod.Held() then
        supply.lureSeconds = nil
        return
    end
    local ok, has, ms, _, enchant = pcall(GetWeaponEnchantInfo)
    if not ok or fm.IsHidden(has) or fm.IsHidden(ms) then return end
    supply.lureSeconds = has and ms and ms / 1000 or nil
    if not supply.lureSeconds or not enchant or fm.IsHidden(enchant) then return end
    -- what is really on: another one may not have stuck, or it was put on by hand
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
    local db = fm.db -- up to 1.1.0 a switch each: with one off nothing is used up unasked
    if db.autoLure == false or db.autoFood == false then db.autoSupplies = false end
    db.autoLure, db.autoFood = nil, nil
end)

local function hintsOn()
    return fm.db.autoSupplies ~= false
end

-- none, or only too demanding ones: said once until a usable one has been there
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
