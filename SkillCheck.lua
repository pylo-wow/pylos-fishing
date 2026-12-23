-- SkillCheck.lua: to plan with (the view "Gear" of a zone, BookZones.lua): what does the water of a zone ask for, what do
-- I wear and carry, and what is there that would be better? `place` is a zone, nil where you stand. Nothing here is used
-- by a click: the cast key and the fish window do that.
local _, fm = ...
local L, LF = fm.L, fm.LF
local check = {}
fm.check = check

local SECRET_BAIT = 268880 -- "Secret" Bait: only listed when it is there
local GREEN, ORANGE, GREY, GOLD = "|cff40ff40", "|cffff9933", "|cff999999", "|cffffd100"

local function FoodBonus(value) return value[1] end
local function LureBonus(value) return value end

-- The plan there as if no lure and no meal were on, also while those options are off. from, none: see supply.Plan.
local function PlanWith(place, gain, pole, from, none)
    return fm.supply.Plan({ place = place, fresh = true, extra = gain, all = true, noPole = not pole, from = from, none = none })
end

local function InBank(id) return fm.ItemCount(id) > 0 and 0 or fm.BankCount(id) > 0 and 1 or nil end
local BUY = 3 -- more trouble than two things from the bank; to go without weighs the same there, so the weakest pair wins over one strong item
local function InShop(id) return InBank(id) or id ~= SECRET_BAIT and not fm.data.FREE[id] and BUY or nil end

-- What to get when the bags are not enough: { bank = { ids to get there }, lure, food = bonus of the one to buy }, or { line = true }
-- (the line from the bags is enough), or {} (nothing to get that helps enough). Not enough for 100 %: also bonus = lure and food together.
-- check.Look adds: percent = the chance with that, level = skill points still to gain for 100 %, when your character level allows that
-- many; without anything to get also cap = the next rank has to be learned for them, hard = most fish get away until then.
-- `best`: the piece planned for each slot, `gain`: see rod.Plan.
local function Way(place, best, gain, rank)
    local data, pole = fm.data, best[fm.MAIN_HAND]
    local line = pole and rank >= data.LINE.skill and data.LINE.bonus or 0
    if line > 0 and not pole.line and fm.ItemCount(data.LINE.id) > 0 and PlanWith(place, gain + line, pole).enough then return { line = true } end
    local function Found(plan, piece)
        local way = { bank = { piece } }
        for key, id in pairs({ lure = plan.newLure, food = plan.newFood }) do
            if fm.ItemCount(id) > 0 then -- it is there
            elseif fm.BankCount(id) > 0 then way.bank[#way.bank + 1] = id
            else way[key] = plan[key .. "Bonus"] end
        end
        table.sort(way.bank)
        return way
    end
    local plan = PlanWith(place, gain, pole, InBank)
    if plan.enough then return Found(plan) end
    -- one piece of gear from the bank, the smallest that is enough
    local piece, least
    local function Try(id, more)
        if more > 0 and fm.rod.Usable(id) and (not least or more < least) and fm.BankCount(id) > 0 then
            local with = PlanWith(place, gain + more, pole, InBank)
            if with.enough then piece, least, plan = id, more, with end
        end
    end
    for _, entry in ipairs(data.FISHING_GEAR) do
        local slot = entry[3]
        Try(entry[1], entry[2] - (best[slot] and best[slot].total or 0))
    end
    if pole and not pole.line and line > 0 then Try(data.LINE.id, line) end
    if piece then return Found(plan, piece) end
    plan = PlanWith(place, gain, pole, InShop, BUY)
    local way = Found(plan)
    if not plan.enough then way.bonus = plan.lureBonus + plan.foodBonus end
    return way
end

-- The most skill lure, food and gear could add to your best from the bags: the best pieces and the line you own, bank included, and the
-- strongest lure and meal you can use, wherever they come from.
local function Most(best, rank)
    local data, pole, more, gain = fm.data, best[fm.MAIN_HAND], {}, 0
    for _, entry in ipairs(data.FISHING_GEAR) do
        local id, slot = entry[1], entry[3]
        if fm.BankCount(id) > 0 and fm.rod.Usable(id) then more[slot] = math.max(more[slot] or 0, entry[2] - (best[slot] and best[slot].total or 0)) end
    end
    for _, bonus in pairs(more) do gain = gain + bonus end
    local line = data.LINE
    if not pole.line and rank >= line.skill and fm.ItemCount(line.id) + fm.BankCount(line.id) > 0 then gain = gain + line.bonus end
    local plan = PlanWith(nil, -1000, pole, InShop) -- so far from enough that it takes the strongest
    return gain + plan.lureBonus + plan.foodBonus
end

-- Fishing there with the best gear, lure and food from the bags (check.Auto). What is on right now does not count: this is
-- to plan with. { state, skill = rank + gear + lure + food, need, percent = of the fish hooked that are caught, poleID, lureID, foodID,
-- way = see Way, top = the skill with the most you could have (see Most; "part" with a pole only) }. `place`: { map, sub } of a chosen zone, nil = where you stand:
--   "unlearned", "unknown" (no numbers for this water), "plain" (enough without lure and food), "full" (enough with them),
--   "part" (some get away)
function check.Look(place)
    local now, rank, maxRank = fm.skill.Total()
    if not now then return { state = "unlearned" } end
    local lureIn, foodIn = fm.supply.Working()
    local best = {}
    for _, item in ipairs(fm.rod.FishingItems()) do
        local slot = item.slot
        if slot and (not best[slot] or item.total > best[slot].total) then best[slot] = item end
    end
    local gain = fm.rod.Plan()
    local gear = now - rank - lureIn - foodIn + gain
    local autoLure, autoFood = check.Auto(place)
    local lure, food = autoLure.bonus, autoFood.bonus
    local base, need
    if place then base, need = fm.skill.NeedsOf(place.map, place.sub)
    else base, need = fm.skill.ZoneNeeds((fm.Whereabouts())) end
    local pole = best[fm.MAIN_HAND]
    local info = { rank = rank, gear = gear, lure = lure, food = food, skill = rank + gear + lure + food, need = need, maxRank = maxRank, poleID = pole and pole.id,
        lureID = autoLure.id, foodID = autoFood.id }
    if not base then info.state = "unknown" return info end
    info.percent = fm.skill.Percent(need, info.skill)
    if rank + gear >= need then info.state = "plain"
    elseif info.skill >= need then info.state = "full"
    else
        info.state = "part"
        if pole then
            local way, points = Way(place, best, gain, rank), need - info.skill
            if way.bonus then
                way.percent = fm.skill.Percent(need, rank + gear + way.bonus)
                if way.percent < 50 or way.percent <= info.percent then way = {} -- most fish would still get away, or it is in the bags
                else points = need - rank - gear - way.bonus end
            end
            if rank + points <= fm.skill.Reach(maxRank) then way.level = points end
            way.cap, way.hard = rank == maxRank, info.percent < 50
            info.way, info.top = way, rank + gear + Most(best, rank)
        end
    end
    return info
end

-- The one thing to do next, and which list of the page helps (nil: none). The zone block says the same (Zone.lua).
function check.Hint(info)
    local s, lure, food, way = info.state, info.lure, info.food, info.way
    if s == "unlearned" then return L("A fishing trainer teaches you.") end
    if not info.poleID then
        for _, entry in ipairs(fm.data.FISHING_GEAR) do
            if entry[3] == fm.MAIN_HAND and fm.BankCount(entry[1]) > 0 and fm.rod.Usable(entry[1]) then return L("Get your fishing pole from the bank.") end
        end
    end
    if not info.poleID then return L("You need a fishing pole first."), L("See Gear below.") end
    if s == "unknown" then return L("No data for this water.") end
    if s == "plain" then
        return L(fm.supply.Luremaster() and "No lure and no food needed here. Use the weakest lure anyway for Luremaster."
            or "Your skill is enough. Save your lures and food.")
    end
    if s == "full" then
        if food == 0 then return LF("You need a lure (+%d) here, no food.", lure) end
        if lure == 0 then return LF("You need food (+%d) here, no lure.", food) end
        return LF("You need a lure (+%d) and food (+%d) here.", lure, food)
    end
    if way.line then return L("Put the fishing line on your pole for 100%.") end
    if not way.bank then -- nothing to buy: skill
        if way.level then
            return (way.cap and fm.skill.NextRank(info.rank, info.maxRank) or L(way.hard and "Level in an easier zone first." or "Just keep fishing."))
                .. " " .. LF("With %d more points nothing gets away.", way.level)
        end
        if way.cap and info.rank < 300 then return fm.skill.NextRank(info.rank, info.maxRank) end
        local reach = fm.skill.Reach(info.maxRank)
        if reach < 300 then return LF("Too hard for now. Above fishing skill %d you need character level %d.", reach, fm.data.NEXT_RANK[reach].level) end
        if info.rank < 300 then return L("Too hard for now. Raise your fishing skill first.") end
        return L("Lure and food are not enough. You need better gear."), L("See Gear below.")
    end
    -- buying comes before levelling, the bank before both
    local percent, names, text, see = way.percent or 100, {}, nil, nil
    for i, id in ipairs(way.bank) do names[i] = fm.ItemName(id) or "?" end
    names = table.concat(names, " + ")
    if way.lure and way.food then text, see = LF("Buy a lure (+%d) and food (+%d) for %d%%.", way.lure, way.food, percent), L("See the lists below.")
    elseif way.lure then
        text, see = names ~= "" and LF("Get %s from the bank and buy a lure (+%d) for %d%%.", names, way.lure, percent) or LF("Buy a lure (+%d) for %d%%.", way.lure, percent), L("See Lure below.")
    elseif way.food then
        text, see = names ~= "" and LF("Get %s from the bank and buy food (+%d) for %d%%.", names, way.food, percent) or LF("Buy food (+%d) for %d%%.", way.food, percent), L("See Food below.")
    else text = LF("Get %s from the bank for %d%%.", names, percent) end
    if percent < 100 then
        if way.level then text = text .. " " .. LF("With %d more points nothing gets away.", way.level)
        elseif info.rank == 300 then text = text .. " " .. L("For 100% you need better gear.") end
    elseif way.level and see then
        text = text .. " " .. LF(way.hard and "Or gain %d more skill points in an easier zone." or "Or gain %d more skill points.", way.level)
    end
    return text, see
end

-- the texts: the big number, what it means, and the hint under it
function check.Words(info)
    local s, hint, see = info.state, check.Hint(info)
    hint = hint .. (see and " " .. see or "")
    local next = info.maxRank and fm.skill.NextRank(info.rank, info.maxRank) -- the zone block has a row for it
    if next and not hint:find(next, 1, true) then hint = hint .. " " .. next end
    hint = GOLD .. hint .. "|r"
    if s == "unlearned" then return "", GREY .. L("You have not learned Fishing") .. ".|r", hint end
    if s == "unknown" then
        return GREY .. "?|r", GREY .. LF("Skill %d", info.skill) .. "|r", hint
    end
    local color = info.percent == 100 and GREEN or info.percent >= 50 and GOLD or ORANGE
    local text = s ~= "part" and "No fish gets away." or info.percent > 0 and "of the fish on the hook are yours." or "Every fish gets away here."
    local skill = s == "plain" and info.rank + info.gear or info.skill
    return color .. info.percent .. "%|r", L(text) .. "\n" .. GREY .. (skill > info.rank
        and LF("Skill %d + %d = %d, needed %d", info.rank, skill - info.rank, skill, info.need) or LF("Skill %d, needed %d", skill, info.need)) .. "|r", hint
end

-- The plan there (supply.Plan), for lure and food { id = item id, bonus, off = true when the option is off (it says what the
-- key would take if it were on), none = why it takes none }, with the gear from the bags on, as the key puts that on first.
function check.Auto(place)
    local db = fm.db
    local gain, pole = fm.rod.Plan()
    local plan = PlanWith(place, gain, pole)
    return { id = plan.lure, bonus = plan.lureBonus, none = plan.noLure, off = db.autoSupplies == false },
        { id = plan.food, bonus = plan.foodBonus, none = plan.noFood, off = db.autoSupplies == false }
end

-- The list: { { name, reach = what the sum at the top counts of it,
-- items = { { id, bonus, state = "on" | "bag" | "bank" | "missing", count = in the bags, bank = in
-- the bank, cost = of a minute, unknown = 1 without a price, auto = true for the one of the plan and those with the same bonus }, ... }, auto = the answer of
-- check.Auto (lure and food only) }, ... }, in a group the strongest first. Missing gear only when it beats what is there;
-- lures and food all but the "Secret" Bait.
function check.Groups(place)
    local data, supply = fm.data, fm.supply
    local groups = {}
    local function Group(name, items, reach)
        for _, item in ipairs(items) do
            item.bank = fm.BankCount(item.id)
            if item.state == "missing" and item.bank > 0 then item.state = "bank" end
        end
        table.sort(items, function(a, b)
            if a.order ~= b.order then return a.order < b.order end
            if a.bonus ~= b.bonus then return a.bonus > b.bonus end
            return supply.Rank(a.id) < supply.Rank(b.id)
        end)
        groups[#groups + 1] = { name = name, items = items, reach = reach }
    end

    -- pole, line and gear in one group, in this order
    local POLE, LINE, GEAR = 1, 2, 3
    local gear, best = {}, {}
    local held, anyLine
    local listed, tops, loose = {}, {}, 0 -- tops: the best piece for each slot, as rod.Plan takes them
    for _, item in ipairs(fm.rod.FishingItems()) do
        if item.kind == "pole" or item.bonus > 0 then
            gear[#gear + 1] = { order = item.kind == "pole" and POLE or GEAR, id = item.id, bonus = item.bonus, state = item.worn and "on" or "bag", count = item.worn and 0 or 1 }
            listed[item.id] = true
        end
        if item.slot then
            best[item.slot] = math.max(best[item.slot] or -1, item.bonus)
            if not tops[item.slot] or item.total > tops[item.slot].total then tops[item.slot] = item end
        elseif item.worn then loose = loose + item.bonus end -- a ring or trinket
        if item.worn and item.kind == "pole" then held = item end
        anyLine = anyLine or item.line
    end
    local side, stored = UnitFactionGroup("player"), {}
    for _, entry in ipairs(data.FISHING_GEAR) do
        local bonus, slot = entry[2], entry[3]
        if fm.BankCount(entry[1]) > 0 then stored[slot] = math.max(stored[slot] or -1, bonus) end
    end
    for _, entry in ipairs(data.FISHING_GEAR) do
        local id, bonus, slot = entry[1], entry[2], entry[3]
        local count = fm.ItemCount(id)
        local beat = best[slot] or (slot == fm.MAIN_HAND and -1 or 0)
        if count == 0 then beat = math.max(beat, stored[slot] or -1) end
        if not listed[id] and (fm.BankCount(id) > 0 or bonus > beat and (not entry.side or entry.side == side)) then
            gear[#gear + 1] = { order = slot == fm.MAIN_HAND and POLE or GEAR, id = id, bonus = bonus, state = count > 0 and "bag" or "missing", count = count }
        end
    end
    local line, lineOn = data.LINE, held and held.line
    local lines = fm.ItemCount(line.id)
    gear[#gear + 1] = { order = LINE, id = line.id, bonus = line.bonus, count = lines, -- it stays on the pole once it is put on
        state = lineOn and "on" or (anyLine or lines > 0) and "bag" or "missing" }
    local worth = loose
    for slot = 1, 18 do
        local item = tops[slot]
        if item then worth = worth + item.total end
    end
    Group("Gear", gear, worth)

    -- lures and food: all there are. `auto`: what the cast key would take (check.Auto)
    local function Used(name, set, bonusOf, auto, reach)
        local items = {}
        for id, value in pairs(set) do
            local bonus, count = bonusOf(value), fm.ItemCount(id)
            if id ~= SECRET_BAIT or count > 0 or fm.BankCount(id) > 0 then
                local cost, unknown = supply.PerMinute(id)
                items[#items + 1] = { order = 1, cost = cost, unknown = unknown, id = id, bonus = bonus, count = count, state = count > 0 and "bag" or "missing",
                    auto = bonus == auto.bonus }
            end
        end
        Group(name, items, reach)
        groups[#groups].auto = auto
    end
    local lure, food = check.Auto(place)
    local info = check.Look(place)
    Used("Lure", data.LURES, LureBonus, lure, info.lure)
    Used("Food", data.FOODS, FoodBonus, food, info.food)
    return groups
end

--------------------------------------------------------------------
-- The page
--------------------------------------------------------------------

local MOST = 4 -- lines of a group until all are wanted
local GREY_TEXT = { 0.6, 0.6, 0.6 }

local function Price(item)
    if item.unknown == 1 then return "" end
    if item.cost > 0 and item.cost < 9.95 then return ("%.1fc"):format(item.cost) end
    local price = fm.ShortMoney(item.cost, true):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") -- without the colors of the coins
    return (price:gsub(" (%d%a)", " 0%1")) -- "2s 05c": the coins stay below each other
end

local function ItemLine(item, priced)
    local missing = item.state == "missing"
    local bags = item.state == "bag" and math.max(1, item.count) or item.count -- a line on a pole in the bags
    local cells = { { text = "+" .. item.bonus, width = 40, left = true, color = not missing and fm.list.GOLD or nil } }
    if priced then
        local none = not missing and (bags > 0 or item.bank > 0) and "-" or "" -- only next to a number
        cells[2] = { text = not missing and bags > 0 and tostring(bags) or none, width = 60 }
        cells[3] = { text = not missing and item.bank > 0 and tostring(item.bank) or none, width = 60 }
        cells[4] = { text = Price(item), width = 90, color = GREY_TEXT }
    else -- gear: where it is, not how many
        local where = {}
        if bags > 0 then where[1] = L("bag") end
        if item.bank > 0 then where[#where + 1] = L("bank") end
        cells[2] = { text = missing and L("Not owned") or table.concat(where, ", "), width = 130 }
    end
    return { name = (fm.ItemName(item.id) or "...") .. (item.state == "on" and " (" .. L("in use") .. ")" or ""),
        icon = fm.ItemIcon(item.id) or "Interface/Icons/INV_Misc_QuestionMark", dim = missing, on = item.auto and not missing, cells = cells }
end

-- all: { [name of a group] = true } where every item is wanted; toggle(name) switches it. Of the lures and meals the
-- strongest and what the plan takes, of the gear all you own come first.
function check.Lines(place, all, toggle)
    local percent, text, hint = check.Words(check.Look(place))
    local lines = { { check = percent, text = text }, { advice = hint } }
    if not fm.skill.Total() then return lines end
    for _, group in ipairs(check.Groups(place)) do
        local auto, priced = group.auto or {}, group.auto ~= nil
        local name = group.name
        lines[#lines + 1] = { head = L(name) .. "  |cffffffff+" .. group.reach .. "|r", cells = priced and { { text = L("bag"), width = 60, color = GREY_TEXT },
            { text = L("bank"), width = 60, color = GREY_TEXT }, { text = L("price/min"), width = 90, color = GREY_TEXT } } or nil }
        local why = { auto.off and L("off") or nil }
        if auto.none then why[#why + 1] = L(auto.none) end
        if #why > 0 then lines[#lines + 1] = { note = L("Auto") .. ": " .. table.concat(why, ", ") } end
        local first, rest = {}, {}
        for i, item in ipairs(group.items) do
            local into = (priced and (i <= MOST or item.auto) or not priced and item.state ~= "missing") and first or rest
            into[#into + 1] = item
        end
        for _, item in ipairs(first) do lines[#lines + 1] = ItemLine(item, priced) end
        if all[name] then for _, item in ipairs(rest) do lines[#lines + 1] = ItemLine(item, priced) end end
        if #rest > 0 then
            lines[#lines + 1] = { name = all[name] and L("Show less") or LF("Show all %d", #group.items), color = fm.list.GOLD,
                click = function() toggle(name) end }
        end
        lines[#lines + 1] = { gap = 8 }
    end
    return lines
end
