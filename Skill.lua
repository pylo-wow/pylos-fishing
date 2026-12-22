-- Skill.lua: reads the fishing skill, estimates catch odds and measures how many catches a skill point costs.
local _, fm = ...
local L, LF = fm.L, fm.LF
local skill = {}
fm.skill = skill

local BAND = 25
local SAFE_ABOVE_BASE = 95 -- skill points over a zone's base from which no hooked fish gets away
local lastRank             -- base rank at the last look, nil until known
local catches = 0          -- catches since the last rise
local measuring = false    -- the first rise after loading has an unknown number of catches behind it

local function plain(v)
    return not fm.IsHidden(v) and type(v) == "number"
end

-- rank, maximum, points on top from everything the game counts (worn gear and pole, lure, food, enchants); nil without the profession
function skill.Rank()
    local fishing = select(4, GetProfessions())
    if not fishing then return end
    local info = { GetProfessionInfo(fishing) }
    local rank, max, bonus = info[3], info[4], info[8] or 0
    if plain(rank) and plain(max) and plain(bonus) then return rank, max, bonus end
end

function skill.Total()
    local rank, max, bonus = skill.Rank()
    if not rank then return end
    return rank + bonus, rank, max, bonus
end

-- Skill of a zone (and a sub-zone of it by its English name): base, and the skill from which no hooked fish gets away.
function skill.NeedsOf(mapID, sub)
    local subs = fm.data.SUBZONE_BASE[mapID]
    local base = sub and subs and subs[sub] or fm.data.ZONE_BASE[mapID]
    if base then return base, base + SAFE_ABOVE_BASE end
end

function skill.ZoneNeeds(mapID) return skill.NeedsOf(mapID, GetSubZoneText()) end

local NEAR = 15               -- skill points around yours whose casts say how it goes at your skill
local DOUBT, ENOUGH = 3, 20   -- getaways and fish hooked before they say more than the table

-- Where the table says that nothing gets away with `total` skill, but fish did (db.outcomes, Stats.lua): the percent caught
-- at about that skill, getaways, fish hooked. Casts below `need` do not count, there the table expects getaways. nil while
-- the table holds.
function skill.Measured(mapID, need, total)
    local caught, away = 0, 0
    for sub, bySkill in pairs(fm.db.outcomes and fm.db.outcomes[mapID] or {}) do
        local _, own = skill.NeedsOf(mapID, sub)
        if own == need then
            for at, o in pairs(bySkill) do
                if type(at) == "number" and at >= need and math.abs(at - total) <= NEAR then caught, away = caught + (o[1] or 0), away + (o[2] or 0) end
            end
        end
    end
    if away < DOUBT or caught + away < ENOUGH then return nil end
    return math.min(99, math.floor(caught / (caught + away) * 100 + 0.5)), away, caught + away
end

-- Percent of the hooked fish landed with `total` skill where nothing gets away from `need` on; where your own catches say
-- less than that (skill.Measured) theirs, then also getaways and fish hooked.
function skill.Percent(mapID, need, total)
    local percent = math.max(0, math.min(100, 5 + total - (need - SAFE_ABOVE_BASE))) -- 5 % at the base, 1 % more per point
    if percent == 100 then
        local own, away, hooked = skill.Measured(mapID, need, total)
        if own then return own, away, hooked end
    end
    return percent
end

function skill.Odds(mapID)
    local base, need = skill.ZoneNeeds(mapID)
    local total = skill.Total()
    if base and total then return skill.Percent(mapID, need, total) / 100 end
end

-- The highest fishing skill your character level allows, from the cap of your rank on.
function skill.Reach(maxRank)
    local top = maxRank
    while fm.data.NEXT_RANK[top] and UnitLevel("player") >= fm.data.NEXT_RANK[top].level do top = top + 75 end
    return top
end

-- What it takes to learn the next rank: said at the cap, and before it as soon as you can learn it. nil else and at 300.
function skill.NextRank(rank, maxRank)
    local data = fm.data
    local needs = data.NEXT_RANK[maxRank]
    if not needs then return nil end
    if UnitLevel("player") < needs.level then
        return rank >= maxRank and LF("The next rank of Fishing needs character level %d.", needs.level) or nil
    end
    if rank < needs.skill then return nil end
    if maxRank == 75 then return L("A fishing trainer teaches you the next rank.") end
    if maxRank == 150 then
        local book = fm.ItemLink(data.EXPERT_BOOK)
        if fm.ItemCount(data.EXPERT_BOOK) > 0 then return LF("Read %s for the next rank.", book) end
        if fm.BankCount(data.EXPERT_BOOK) > 0 then return LF("Get %s from the bank for the next rank.", book) end
        return LF("Buy %s in Booty Bay for the next rank.", book)
    end
    local have = 0
    for _, id in ipairs(data.ARTISAN_FISH) do if fm.ItemCount(id) + fm.BankCount(id) > 0 then have = have + 1 end end
    return LF("Nat Pagle in Dustwallow Marsh teaches you the next rank, you have %d of his 4 fish.", have)
end

-- Pace of learning: fm.db.pace[band] = { gained = points, catches = n }, band = first rank of its 25 ranks.
local function look()
    local rank = skill.Rank()
    if not rank then return end
    local old = lastRank
    lastRank = rank
    if not old or rank <= old then return end
    if measuring then
        local band = math.floor(old / BAND) * BAND
        local entry = fm.db.pace[band] or { gained = 0, catches = 0 }
        fm.db.pace[band] = entry
        entry.gained = entry.gained + (rank - old)
        entry.catches = entry.catches + catches
    end
    measuring, catches = true, 0
    fm.Fire("SKILL_UP", rank, old)
end

fm.Listen("CATCH", function() catches = catches + 1 end)
fm.On("SKILL_LINES_CHANGED", look)
fm.On("CHAT_MSG_SKILL", look)
fm.OnLogin(look)

fm.OnInit(function()
    local db = fm.db
    db.pace = db.pace or {}
end)

function skill.CatchesFor(rank)
    local entry = fm.db.pace[math.floor(rank / BAND) * BAND]
    if entry and entry.gained >= 2 then return entry.catches / entry.gained, true end
    -- classic rule: a point per catch below 75, then a chance of 2500 / (rank - 50) percent per catch
    return rank < 75 and 1 or (rank - 50) / 25, false
end
