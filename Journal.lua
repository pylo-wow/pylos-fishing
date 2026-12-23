-- Journal.lua: the numbers behind the journal: every finished session is kept (db.journal), and the averages of zones,
-- pools and containers come from there and from the counters. The pages that show them are the Book*.lua files.
local _, fm = ...
local L, LF = fm.L, fm.LF

local MAX_ENTRIES = 500        -- the oldest sessions go first
local MIN_RATE_SECONDS = 300   -- session time in a zone before its gold per hour is shown

--------------------------------------------------------------------
-- Saving sessions
--------------------------------------------------------------------

-- Name of a zone by its map id, for sessions that were started before they stored the name.
local function ZoneName(mapID)
    local info = mapID and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
    return info and info.name or nil
end

-- The numbers of a session as a journal entry (a copy: the session goes on without it).
local function Entry(s)
    local items = {}
    for id, count in pairs(s.items or {}) do items[id] = count end -- a copy, Current() takes the parts off it
    local costs = {}
    for id, c in pairs(s.costs or {}) do costs[id] = { n = c.n, spent = c.spent } end
    return {
        costs = costs, cost = fm.worth and fm.worth.Spent(s) or 0,
        id = s.id, date = s.date, zone = s.zone or ZoneName(s.mapID), mapID = s.mapID, seconds = fm.FishingTime(s), real = fm.RealSeconds(s),
        casts = s.casts or 0, catches = s.catches or 0, escapes = s.escapes or 0,
        value = math.max(fm.worth and fm.worth.Session(s) or 0, s.savedValue or 0), items = items,
    }
end

-- a session over several zones is one line per zone. What was fished since the last zone
-- change = the session's numbers minus the parts already closed.
local SUMS = { "seconds", "real", "casts", "catches", "escapes", "value", "cost" }

local function Current(s)
    local e = Entry(s)
    for _, p in ipairs(s.parts or {}) do
        for _, k in ipairs(SUMS) do e[k] = e[k] - p[k] end
        for id, n in pairs(p.items) do
            e.items[id] = (e.items[id] or 0) - n
            if e.items[id] <= 0 then e.items[id] = nil end
        end
        for id, c in pairs(p.costs) do
            local mine = e.costs[id]
            if mine then
                mine.n, mine.spent = mine.n - c.n, mine.spent - c.spent
                if mine.n <= 0 then e.costs[id] = nil end
            end
        end
    end
    -- the total is priced now, the closed parts at their close; prices that fell since
    -- must not make this part worth less than nothing
    e.value = math.max(0, e.value)
    return e
end

-- The session goes on in another zone: what was fished so far keeps the old one. The walk since the last cast
-- belongs to the new zone.
function fm.ClosePart(s)
    local e = Current(s)
    e.real = e.real - (fm.RealSeconds(s) - (s.realAtCast or 0))
    e.seconds = e.seconds - math.max(0, fm.FishingTime(s) - (s.fishAtCast or fm.FishingTime(s))) -- the gap belongs to the new zone
    s.parts = s.parts or {}
    s.parts[#s.parts + 1] = e
end

local function Fished(e) return e.casts > 0 or e.catches > 0 end

-- Called when a session ends. A session without a cast or catch is not worth a line.
function fm.ArchiveSession(s)
    if type(s) ~= "table" or type(s.items) ~= "table" then return end
    if (s.casts or 0) == 0 and (s.catches or 0) == 0 then return end
    local list = fm.db.journal
    if not list then list = {}; fm.db.journal = list end
    for _, p in ipairs(s.parts or {}) do list[#list + 1] = p end
    local e = Current(s)
    if Fished(e) then list[#list + 1] = e end
    while #list > MAX_ENTRIES do table.remove(list, 1) end
end

-- All sessions, newest first; the running one (if any) on top.
function fm.JournalEntries()
    local list, saved = {}, fm.db.journal or {}
    local s = fm.session
    if s and ((s.casts or 0) > 0 or (s.catches or 0) > 0) then
        local e = Current(s)
        if Fished(e) then e.running = true; list[1] = e end
        for i = #(s.parts or {}), 1, -1 do list[#list + 1] = s.parts[i] end
    end
    for i = #saved, 1, -1 do list[#list + 1] = saved[i] end
    return list
end

--------------------------------------------------------------------
-- Averages
--------------------------------------------------------------------

-- gold per hour is per real time; entries from before it was measured only count for
-- the rate per fishing time (and stand in while there is nothing else).
local function AddReal(t, e)
    if e.real then t.real, t.realValue = (t.real or 0) + e.real, (t.realValue or 0) + e.value end
end

local function GoldRates(t)
    t.fishGoldPerHour = t.value / t.seconds * 3600
    -- a few minutes of real time (a session just begun) must not replace hours of history
    t.goldPerHour = (t.real or 0) >= MIN_RATE_SECONDS and t.realValue / t.real * 3600 or t.fishGoldPerHour
end

-- Sums of all entries and the rates per hour.
function fm.JournalTotals()
    local t = { n = 0, seconds = 0, casts = 0, catches = 0, value = 0 }
    for _, e in ipairs(fm.JournalEntries()) do
        t.n, t.seconds, t.casts, t.catches, t.value = t.n + 1, t.seconds + e.seconds, t.casts + e.casts,
            t.catches + e.catches, t.value + e.value
        AddReal(t, e)
    end
    if t.seconds > 0 then
        GoldRates(t)
        t.catchesPerHour = t.catches / t.seconds * 3600
    end
    return t
end

--------------------------------------------------------------------
-- Zones: one entry for each zone there is data from
--------------------------------------------------------------------

-- { { name, mapID, n, seconds, casts, catches, value, goldPerHour, catchesPerHour }, ... }, the zone
-- fished longest first.
function fm.JournalZones()
    local by, list = {}, {}
    for _, e in ipairs(fm.JournalEntries()) do -- newest first: the newest name wins
        local key = e.mapID or e.zone or "?"
        local z = by[key]
        if not z then
            z = { key = key, mapID = e.mapID, name = e.zone or "?", n = 0, seconds = 0, casts = 0, catches = 0, value = 0 }
            by[key] = z
            list[#list + 1] = z
        end
        if e.zone and not z.named then z.name, z.named = e.zone, true end
        z.n, z.seconds, z.casts, z.catches, z.value = z.n + 1, z.seconds + e.seconds, z.casts + e.casts,
            z.catches + e.catches, z.value + e.value
        AddReal(z, e)
    end
    for _, z in ipairs(list) do
        if z.seconds > 0 then
            GoldRates(z)
            z.catchesPerHour = z.catches / z.seconds * 3600
        end
    end
    table.sort(list, function(a, b)
        if a.seconds ~= b.seconds then return a.seconds > b.seconds end
        return a.name < b.name
    end)
    return list
end

-- When item `id` was caught, as columns of a chart: { hours = 24 of the server clock, months = 12 or nil (only one
-- month recorded so far) }, a column = { label, tick, n = catches of it, total = all catches then }. nil before a
-- catch was recorded.
function fm.CatchTimes(id)
    local hours = fm.db.catchHours
    local mine, all = hours and hours[id], hours and hours[0]
    if not mine or not all then return nil end
    local out, months = {}, 0
    if next(mine.server or {}) then
        out.hours = {}
        for hour = 0, 23 do
            out.hours[hour + 1] = { label = ("%02d-%02d h"):format(hour, hour + 1), tick = hour % 6 == 0 and tostring(hour) or nil,
                n = mine.server[hour] or 0, total = (all.server or {})[hour] or 0 }
        end
    end
    for _ in pairs(all.months or {}) do months = months + 1 end
    if months > 1 then
        out.months = {}
        for month = 1, 12 do
            out.months[month] = { label = L("Month") .. " " .. month, tick = tostring(month), n = (mine.months or {})[month] or 0,
                total = all.months[month] or 0 }
        end
    end
    return out
end

-- What came out of container `cid` so far: { opens, list = { { id, text }, ... } }, the likeliest first. The chance is
-- the share of the openings the item was in (counted since the journal exists); containers opened before have only
-- the average amount per opening.
function fm.ContainerContents(cid)
    local hits = fm.db.containerHits and fm.db.containerHits[cid]
    local loot = fm.db.boxContents and fm.db.boxContents[cid]
    local opens = hits and hits.opens or 0
    local out, seen = { opens = opens, list = {} }, {}
    if loot and (loot.copper or 0) > 0 and (loot.opened or 0) > 0 then out.copper = loot.copper / loot.opened end -- coins per opening
    local function Add(id)
        if seen[id] then return end
        seen[id] = true
        local chance = opens > 0 and hits[id] and hits[id] / opens or nil
        local average = loot and loot[id] and (loot.opened or 0) > 0 and loot[id] / loot.opened or nil
        local text, key
        if chance then
            text, key = ("%.0f%%"):format(chance * 100), chance
            if average and average > chance + 0.05 then text = text .. LF(", about %.1f each time", average) end
        elseif average then
            text, key = LF("%.1f per opening", average), average
        end
        if text then out.list[#out.list + 1] = { id = id, text = text, key = key, exact = chance ~= nil } end
    end
    for id in pairs(hits or {}) do if type(id) == "number" then Add(id) end end
    for id in pairs(loot or {}) do if type(id) == "number" then Add(id) end end
    table.sort(out.list, function(a, b) -- the ones with a counted chance first, then those with only an average
        if a.exact ~= b.exact then return a.exact end
        if a.key ~= b.key then return a.key > b.key end
        return a.id < b.id
    end)
    return out
end

-- Every container with data (opened by the addon or seen in the catches): { id, opens, list }, most opened first.
function fm.JournalContainers()
    local ids, out = {}, {}
    for id in pairs(fm.db.containerHits or {}) do if fm.boxes.Is(id) then ids[id] = true end end
    for id in pairs(fm.db.boxContents or {}) do if fm.boxes.Is(id) then ids[id] = true end end
    for _, zone in pairs(fm.db.zoneStats or {}) do -- one caught but not opened yet has its card too
        for id in pairs(zone.items or {}) do if fm.boxes and fm.boxes.Is and fm.boxes.Is(id) then ids[id] = true end end
    end
    for id in pairs(ids) do
        local inside = fm.ContainerContents(id)
        local loot = fm.db.boxContents and fm.db.boxContents[id]
        out[#out + 1] = { id = id, opens = math.max(inside.opens, loot and loot.opened or 0), list = inside.list, copper = inside.copper }
    end
    table.sort(out, function(a, b)
        if a.opens ~= b.opens then return a.opens > b.opens end
        return a.id < b.id
    end)
    return out
end

-- Every pool with data: { name, catches, zones = { { name, n } }, loot = { { id, n, pct } }, total }, most caught first.
-- Catches and zones come from the saved spots (a spot carries the pool name and how often it was fished), the loot
-- from what answered and trusted pool catches gave (db.poolLoot).
function fm.JournalPools()
    local byName = {}
    local function Pool(name)
        local p = byName[name]
        if not p then p = { name = name, catches = 0, loot = {}, total = 0, visits = 0, visited = 0 }; byName[name] = p end
        return p
    end
    for _, spots in pairs(fm.db.poolSpots or {}) do
        for _, spot in ipairs(spots) do
            if spot.name and fm.IsPoolName(spot.name) then -- older spots may carry "Fishing Bobber"
                local p = Pool(spot.name)
                p.catches = p.catches + spot.n
                if (spot.visits or 0) > 0 then p.visits, p.visited = p.visits + spot.visits, p.visited + spot.n end -- spots from before visits were counted have none
            end
        end
    end
    for name, items in pairs(fm.db.poolLoot or {}) do
        local p = Pool(name)
        local amounts = fm.db.poolQty and fm.db.poolQty[name] or {}
        for id, n in pairs(items) do
            -- n catches had the item; amount items in all (older data has no amount: one per catch)
            p.loot[#p.loot + 1] = { id = id, n = n, amount = math.max(amounts[id] or 0, n) }
            p.total = p.total + n
        end
    end
    local out = {}
    for _, p in pairs(byName) do
        if p.visits > 0 then p.perPool = p.visited / p.visits end -- catches one pool gives on average
        local s = fm.db.poolStats and fm.db.poolStats[p.name]
        if s and s.secs >= MIN_RATE_SECONDS then p.perHour, p.goldPerHour = s.n / s.secs * 3600, s.value / s.secs * 3600 end
        for _, l in ipairs(p.loot) do l.pct = l.n / p.total * 100 end
        table.sort(p.loot, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.id < b.id end)
        out[#out + 1] = p
    end
    table.sort(out, function(a, b)
        if a.catches ~= b.catches then return a.catches > b.catches end
        return a.name < b.name
    end)
    local open = fm.db.poolStats and fm.db.poolStats["~open"] -- the same numbers for open water, to compare with
    if open and open.secs >= MIN_RATE_SECONDS then out.open = { perHour = open.n / open.secs * 3600, goldPerHour = open.value / open.secs * 3600 } end
    return out
end

--------------------------------------------------------------------
-- Camping buffs: what was fished while "Uncommon Fishing" (Fishing Rack) or "Rare
-- Fishing" (Fishing Hut) was on, per zone. db.campFishing[buff][mapID] = { casts, catches, items = { [id] = n } };
-- a cast with both buffs counts for both.
--------------------------------------------------------------------

local CAMP_BUFFS = { { 1280341, "Uncommon Fishing" }, { 1280342, "Rare Fishing" } }
local CAMP_IDS = { [1280341] = true, [1280342] = true }

-- One cast: its map, buff spell ids, whether it caught something, and { { id, qty }, ... }.
function fm.CountCamp(mapID, buffs, caught, items)
    local all = fm.db.campFishing
    if not (all and mapID) then return end
    for _, buff in ipairs(buffs or {}) do
        if CAMP_IDS[buff] then
            all[buff] = all[buff] or {}
            local z = all[buff][mapID] or { casts = 0, catches = 0, items = {} }
            all[buff][mapID] = z
            z.casts = z.casts + 1
            if caught then z.catches = z.catches + 1 end
            for _, drop in ipairs(items) do z.items[drop.id] = (z.items[drop.id] or 0) + drop.qty end
        end
    end
end

-- casts per sub-zone for the zones tab: db.subFishing[mapID][sub-zone] =
-- { casts, catches, escapes, early, missed, items = { [id] = n } }.
local RESULT_FIELD = { catch = "catches", escape = "escapes", early = "early", missed = "missed" }

function fm.CountSubZone(mapID, sub, result, items)
    local all = fm.db.subFishing
    if not (all and mapID) then return end
    all[mapID] = all[mapID] or {}
    local z = all[mapID][sub or ""] or { casts = 0, catches = 0, escapes = 0, early = 0, missed = 0, items = {} }
    all[mapID][sub or ""] = z
    z.casts = z.casts + 1
    local field = RESULT_FIELD[result]
    if field then z[field] = z[field] + 1 end
    for _, drop in ipairs(items) do z.items[drop.id] = (z.items[drop.id] or 0) + drop.qty end
end

--------------------------------------------------------------------
-- The skill a water asks for
--------------------------------------------------------------------

local RED, ORANGE, GREEN = "|cffff4040", "|cffff9933", "|cff40ff40"
local DOUBT_ESCAPES = 3 -- getaways at or above the safe skill before it is doubted (one could be a stray count)

-- Whether hooked fish got away here at the safe skill or more (db.outcomes, Stats.lua): then the classic "no getaways
-- from base + 95" does not hold for this water (seen in Deadwind Pass). A sub-zone with a base of its own
-- (data.SUBZONE_BASE) is measured against its own safe skill.
local function GotAwayAbove(mapID, sub, safe)
    local escapes = 0
    for name, bySkill in pairs(mapID and fm.db.outcomes and fm.db.outcomes[mapID] or {}) do
        if sub == nil or sub == name then
            local _, own = fm.skill.NeedsOf(mapID, name)
            for skill, o in pairs(bySkill) do
                if type(skill) == "number" and skill >= (own or safe) and type(o) == "table" then escapes = escapes + (o[2] or 0) end
            end
        end
    end
    return escapes >= DOUBT_ESCAPES
end

-- The tile of the fishing skill a water asks for: "130 / 225" (to catch / no getaways; data.ZONE_BASE, base + 95; a
-- base under 1 is 1), "225?" when a fish got away above it here. Its colour is your skill with pole and gear (not lure
-- or food: they run out): red under the base, orange while fish can get away, green from there.
local SKILL_LABEL = "skill: catch / safe"

local function SkillTile(mapID, sub)
    local base, safe
    if mapID and fm.skill and fm.skill.NeedsOf then base, safe = fm.skill.NeedsOf(mapID, sub) end
    if not base then return { "-", SKILL_LABEL } end
    local doubt = GotAwayAbove(mapID, sub, safe)
    local text = ("%d / %d%s"):format(math.max(1, base), safe, doubt and "?" or "")
    local rank = fm.skill.Rank and fm.skill.Rank()
    local color
    if rank then
        local mine = rank + (fm.rod and fm.rod.bonus or 0)
        color = mine < base and RED or (mine < safe or doubt) and ORANGE or GREEN
    end
    return { text, SKILL_LABEL, color }
end
fm.SkillTile = SkillTile -- a tile as in the pages, and for the waters of the map (WaterMap.lua)
