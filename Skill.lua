-- Skill.lua: reads the fishing skill, estimates catch odds and measures how many catches a skill point costs.
local _, fm = ...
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

function skill.Odds(mapID, extra)
    local base = skill.ZoneNeeds(mapID)
    local total = skill.Total()
    if not (base and total) then return end
    local percent = 5 + total + (extra or 0) - base
    return math.max(0, math.min(100, percent)) / 100
end

function skill.OddsPrepared(mapID)
    local _, lure = fm.supply.Lure(true)
    local _, food = fm.supply.Food(true)
    -- a lure of unknown strength on the pole adds nothing: better too low than counted twice
    local activeLure = fm.supply.lureSeconds and (fm.data.LURES[fm.supply.lureID] or lure) or 0
    local _, activeFood = fm.supply.FoodTimer()
    local added = math.max(0, (lure or 0) - activeLure) + math.max(0, (food or 0) - (activeFood or 0))
    local odds = skill.Odds(mapID, added)
    if odds then return odds, added end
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

function skill.Forecast()
    local rank, max = skill.Rank()
    if not rank or rank >= max then return end
    local needed = 0
    for r = rank, max - 1 do needed = needed + skill.CatchesFor(r) end
    needed = math.ceil(needed - 1e-9)
    local s = fm.session
    local perCatch = 20
    if s and (s.catches or 0) >= 10 then perCatch = fm.FishingTime(s) / s.catches end
    return max, needed, needed * perCatch
end
