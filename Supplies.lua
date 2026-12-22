-- Supplies.lua: which lure and food to use, what is active now, and chat hints about lures.
local _, fm = ...
local L, LF = fm.L, fm.LF
local supply = {}
fm.supply = supply
supply.ateAt = -100
supply.lureID = nil -- last lure and meal used, set by Steps; the lure is still on the pole after a /reload
supply.foodID = nil
supply.lureSeconds = nil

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

local CAMPER = 291005 -- Camper's Lure (free from camping)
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

-- usable ids of set, weakest first
local function ranked(set, bonus, usable)
    local list = {}
    for id in pairs(set) do
        if usable(id) then list[#list + 1] = id end
    end
    table.sort(list, function(a, b)
        if bonus(a) ~= bonus(b) then return bonus(a) < bonus(b) end
        return a < b
    end)
    return list
end

-- the player's pick, if it still counts; a pick with nothing left in the bags is forgotten
local function picked(key, set, usable, strongest)
    local id = fm.db[key]
    if not id or strongest then return end
    if fm.ItemCount(id) == 0 then
        fm.db[key] = nil
    elseif set[id] and usable(id) then
        return id
    end
end

-- skill still missing for a certain catch, nil when it cannot be told. `place`: { map, sub } of a zone, nil = here;
-- `extra`: skill that would come on top of the present one
local function lureGap(place, extra)
    local _, certain
    if place then _, certain = fm.skill.NeedsOf(place.map, place.sub)
    else _, certain = fm.skill.ZoneNeeds((fm.Whereabouts())) end
    local total = fm.skill.Total()
    if not (certain and total) then return end
    local active = 0
    if supply.lureSeconds then
        active = LURES[fm.supply.lureID]
        if not active then return end
    end
    return certain - (total - active) - (extra or 0)
end

-- The skill is enough here without a lure, and without Luremaster a lure does nothing else: the cast key leaves it out.
-- Not with a pick of the player, and not when the need is unknown.
function supply.Luremaster() return fm.LegacyRank(LUREMASTER) > 0 end
function supply.SkipLure(place, extra)
    if picked("lureChoice", LURES, usableLure) or supply.Luremaster() then return false end
    local gap = lureGap(place, extra)
    return gap ~= nil and gap <= 0
end

-- the cheapest to buy of list (weakest first); the weakest when its price is not known
local function cheapest(list)
    local best, price = list[1], fm.MatPrice(list[1])
    for i = 2, price and #list or 1 do
        local other = fm.MatPrice(list[i])
        if other and other < price then best, price = list[i], other end
    end
    return best
end

function supply.Lure(strongest, place, extra)
    local id = picked("lureChoice", LURES, usableLure, strongest)
    if id then return id, LURES[id] end
    local list = ranked(LURES, lureBonus, usableLure)
    if #list == 0 then return end
    local gap = not strongest and lureGap(place, extra)
    -- the Camper's Lure costs nothing: when it is enough, it comes before the cheapest of the paid ones
    if gap and LURES[CAMPER] and usableLure(CAMPER) and LURES[CAMPER] >= gap then return CAMPER, LURES[CAMPER] end
    if gap and gap <= 0 then -- any will do
        id = cheapest(list)
        return id, LURES[id]
    end
    for _, candidate in ipairs(list) do
        if gap and LURES[candidate] >= gap then return candidate, LURES[candidate] end
    end
    local best = list[#list]
    return best, LURES[best]
end

function supply.Food(strongest)
    local id = picked("foodChoice", FOODS, usableFood, strongest)
    if not id then
        local list = ranked(FOODS, foodBonus, usableFood)
        id = list[#list]
    end
    if id then return id, FOODS[id][1] end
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

-- Read from the game each tick, and on the spot where a step asks: a pole put on a moment ago would show no lure until
-- the next tick, and "apply a lure" flashed up for a pole that has one.
function supply.RefreshLure()
    if not fm.rod.Held() then
        supply.lureSeconds = nil
        return
    end
    local ok, has, ms = pcall(GetWeaponEnchantInfo)
    if not ok or fm.IsHidden(has) or fm.IsHidden(ms) then return end
    supply.lureSeconds = has and ms and ms / 1000 or nil
end
fm.OnTick(supply.RefreshLure)

fm.OnInit(function() supply.lureID = fm.char.lureID end)

local function hintsOn()
    return fm.db.keyPrepares and fm.db.autoLure ~= false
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
