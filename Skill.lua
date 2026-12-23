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

-- The base of a sub-zone (by the name the game gives it) that has one of its own, else nil.
function skill.SubBase(mapID, sub)
    for area, base in pairs(sub and fm.data.SUBZONE_BASE[mapID] or {}) do
        if C_Map.GetAreaInfo(area) == sub then return base end
    end
end

-- Skill of a zone (and a sub-zone of it by its name): base, and the skill from which no hooked fish gets away.
function skill.NeedsOf(mapID, sub)
    local base = skill.SubBase(mapID, sub) or fm.data.ZONE_BASE[mapID]
    if base then return base, base + SAFE_ABOVE_BASE end
end

function skill.ZoneNeeds(mapID) return skill.NeedsOf(mapID, GetSubZoneText()) end

-- Percent of the hooked fish landed with `total` skill where nothing gets away from `need` on: 5 % at the base, 1 % more per point.
function skill.Percent(need, total) return math.max(0, math.min(100, 5 + total - (need - SAFE_ABOVE_BASE))) end

function skill.Odds(mapID)
    local base, need = skill.ZoneNeeds(mapID)
    local total = skill.Total()
    if base and total then return skill.Percent(need, total) / 100 end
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
