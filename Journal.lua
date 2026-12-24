-- Journal.lua: the numbers behind the journal: every finished session is kept (db.journal), and the averages of zones,
-- pools and containers come from there and from the counters. The pages that show them are the Book*.lua files.
local _, fm = ...
local L, LF = fm.L, fm.LF

local MAX_ENTRIES = 500        -- the oldest sessions go first
local MIN_POOLS = 10           -- fished of a kind before it has a value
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
    local opened = {} -- { [container] = { n = openings, copper, items = { [id] = n } } }
    for cid, inside in pairs(s.opened or {}) do
        local o = { n = (s.openedN or {})[cid] or 0, copper = (s.openedCopper or {})[cid] or 0, items = {} }
        for id, n in pairs(inside) do o.items[id] = n end
        opened[cid] = o
    end
    return {
        opened = opened, costs = costs, cost = fm.worth and fm.worth.Spent(s) or 0,
        id = s.id, date = s.date, zone = s.zone or ZoneName(s.mapID), mapID = s.mapID, seconds = fm.FishingTime(s), real = fm.RealSeconds(s),
        contest = s.contest, -- fished while the tournament ran: its pools say nothing about pools
        walked = s.walked, -- nil: older than this number
        poolSecs = not s.unsplit and s.poolSecs or nil, openSecs = not s.unsplit and s.openSecs or nil, -- the time its catches took, from pools and from open water (Rates.lua)
        casts = s.casts or 0, catches = s.catches or 0, escapes = s.escapes or 0,
        value = math.max(fm.worth and fm.worth.Session(s) or 0, s.savedValue or 0), items = items,
        places = s.places, -- no copy: the last catch may still come in after the zone changed or the session ended
    }
end

-- a session over several zones is one line per zone. What was fished since the last zone
-- change = the session's numbers minus the parts already closed.
local SUMS = { "seconds", "real", "walked", "casts", "catches", "escapes", "value", "cost", "poolSecs", "openSecs" }

local function Current(s)
    local e = Entry(s)
    for _, p in ipairs(s.parts or {}) do
        for _, k in ipairs(SUMS) do if e[k] then e[k] = e[k] - (p[k] or 0) end end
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
        for cid, before in pairs(p.opened or {}) do
            local o = e.opened[cid]
            if o then
                o.n, o.copper = o.n - before.n, o.copper - before.copper
                for id, n in pairs(before.items) do
                    o.items[id] = (o.items[id] or 0) - n
                    if o.items[id] <= 0 then o.items[id] = nil end
                end
                if o.n <= 0 then e.opened[cid] = nil end
            end
        end
    end
    if not next(e.opened) then e.opened = nil end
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
    if e.walked then e.walked = math.max(0, e.walked - (s.walked - (s.walkedAtCast or 0))) end
    e.seconds = e.seconds - math.max(0, fm.FishingTime(s) - (s.fishAtCast or fm.FishingTime(s))) -- the gap belongs to the new zone
    s.parts = s.parts or {}
    s.parts[#s.parts + 1] = e
    s.places, s.contest = nil, nil
end

--------------------------------------------------------------------
-- Where a session fished
--------------------------------------------------------------------

-- s.places, of the zone it is in: { { x, y = where you stood, casts, open = { [id] = n }, pools = { [name] = { [id] = n } }, items =
-- what is in neither, not known whether from a pool, poolCatches, openCatches = how many catches }, ... }. Older sessions have none.
local PLACE_YARDS = 15 -- casts this close are one place, as with the pools (PoolMap.lua)

fm.Listen("LINE_OUT", function(cast, again)
    local s, ctx = again and fm.session or fm.RunningSession(), cast.ctx
    local x, y = ctx and ctx.x, ctx and ctx.y
    if not (s and x and y) or x == 0 and y == 0 or ctx.map ~= s.mapID then return end
    local w, h = fm.MapYards(ctx.map)
    local place, near = nil, PLACE_YARDS * PLACE_YARDS
    for _, p in ipairs(s.places or {}) do
        local dx, dy = (p.x - x) * (w or 1000), (p.y - y) * (h or 1000)
        if dx * dx + dy * dy <= near then place, near = p, dx * dx + dy * dy end
    end
    if not place then
        if again then return end
        place = { x = math.floor(x * 10000 + 0.5) / 10000, y = math.floor(y * 10000 + 0.5) / 10000, casts = 0 }
        s.places = s.places or {}
        s.places[#s.places + 1] = place
    end
    if not again then place.casts = place.casts + 1 end
    ctx.place = place
end)

local function PutItems(place, from, items, sign) -- from: the name of a pool, false: open water, nil: not known
    local key = from and "pools" or from == false and "open" or "items"
    local list = place[key] or {}
    place[key] = list
    if from then list[from] = list[from] or {}; list = list[from] end
    for _, item in ipairs(items) do
        local n = (list[item.id] or 0) + sign * item.qty
        list[item.id] = n > 0 and n or nil
    end
end

-- A finished cast with all its items (Stats.lua, without from), and where its catch came from once that is decided (Pools.lua):
-- before or after.
function fm.CountPlace(ctx, from)
    if not ctx.place then return end
    if from == nil then
        ctx.placed = true
        PutItems(ctx.place, ctx.from, ctx.items, 1)
    else
        if ctx.placed then
            PutItems(ctx.place, ctx.from, ctx.items, -1)
            PutItems(ctx.place, from, ctx.items, 1)
        end
        ctx.from = from
    end
    if ctx.placed and ctx.from ~= nil and ctx.items[1] then
        local key = ctx.from and "poolCatches" or "openCatches"
        ctx.place[key] = (ctx.place[key] or 0) + 1
    end
end

-- The share of a session spent at pools, 0 to 1 (of its catches where the time was not kept yet), and its catches from pools and from open
-- water. nil: too few whose origin is known, or the tournament.
local KNOWN = 10
function fm.SessionPools(e)
    local pool, open = e.poolCatches or 0, e.openCatches or 0 -- of an old session, from the log it had then (Rates.lua)
    for _, p in ipairs(e.places or {}) do pool, open = pool + (p.poolCatches or 0), open + (p.openCatches or 0) end
    local known = pool + open
    if e.contest or known < KNOWN or known * 2 < e.catches then return nil, pool, open end
    local secs = (e.poolSecs or 0) + (e.openSecs or 0)
    return secs > 0 and (e.poolSecs or 0) / secs or pool / known, pool, open
end

-- What a session caught at pools and in open water: { n = catches, secs, perHour = copper }, twice; perHour is nil without enough time.
function fm.SessionSplit(e)
    local pool, open = { n = 0, secs = e.poolSecs or 0, value = 0 }, { n = 0, secs = e.openSecs or 0, value = 0 }
    for _, p in ipairs(e.places or {}) do
        pool.n, open.n = pool.n + (p.poolCatches or 0), open.n + (p.openCatches or 0)
        for _, items in pairs(p.pools or {}) do pool.value = pool.value + fm.worth.Sum(items) end
        open.value = open.value + fm.worth.Sum(p.open or {})
    end
    for _, side in ipairs({ pool, open }) do
        if side.secs >= MIN_RATE_SECONDS then side.perHour = side.value / side.secs * 3600 end
    end
    return pool, open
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

--------------------------------------------------------------------
-- Zones: one entry for each zone there is data from
--------------------------------------------------------------------

-- { { name, mapID, n, seconds, casts, catches, value, goldPerHour }, ... }, the zone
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
        end
    end
    table.sort(list, function(a, b)
        if a.seconds ~= b.seconds then return a.seconds > b.seconds end
        return a.name < b.name
    end)
    return list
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
        local chance = opens > 0 and hits[id] and math.min(1, hits[id] / opens) or nil
        local average = loot and loot[id] and (loot.opened or 0) > 0 and loot[id] / loot.opened or nil
        local text, key
        if chance then
            text, key = (chance < 0.001 and "%.2f%%" or "%.1f%%"):format(chance * 100), chance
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

-- Every pool with data but those of the tournament: { name, catches, visits, zones = { [map id] = how many were fished }, loot = { { id, n, amount } }, perPool =
-- catches of one, worth = copper of one, inside = { { id, n = pieces in one, worth } }, goldPerHour, sure (Rates.lua) }, most caught first.
-- Catches and zones come from the saved spots (a spot carries the pool name and how often it was fished), the loot
-- from what answered and trusted pool catches gave (db.poolLoot).
function fm.JournalPools()
    local byName = {}
    local function Pool(name)
        local p = byName[name]
        if not p then p = { name = name, catches = 0, loot = {}, visits = 0, visited = 0, zones = {} }; byName[name] = p end
        return p
    end
    for map, spots in pairs(fm.db.poolSpots or {}) do
        map = tonumber(map)
        for _, spot in ipairs(spots) do
            if spot.name and fm.IsPoolName(spot.name) then -- older spots may carry "Fishing Bobber"
                local p = Pool(spot.name)
                p.catches = p.catches + spot.n
                if map and spot.n > 0 then p.zones[map] = (p.zones[map] or 0) + (spot.visits or 0) end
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
        end
    end
    local out = {}
    for name, p in pairs(byName) do if not fm.poolMap.Tournament(name) then
        if p.visits > 0 then p.perPool = p.visited / p.visits end -- catches one pool gives on average
        local counted, pieces, share = fm.rates.Pool(p.name), {}, nil -- counted with their time; before there are enough: all there ever were
        if counted and counted.perPool then
            p.perPool, pieces, share = counted.n / counted.pools, counted.items, 1 / counted.pools
        elseif p.visits >= MIN_POOLS then
            for _, l in ipairs(p.loot) do pieces[l.id] = l.amount end
            share = p.perPool / p.catches
        end
        p.goldPerHour, p.sure = counted and counted.perHour, counted and counted.sure
        p.inside, p.worth = {}, share and 0 or nil
        for id, n in pairs(pieces) do
            local each = { id = id, n = n * share, worth = n * share * fm.worth.Each(id) }
            p.inside[#p.inside + 1], p.worth = each, p.worth + each.worth
        end
        table.sort(p.inside, function(a, b) if a.worth ~= b.worth then return a.worth > b.worth end if a.n ~= b.n then return a.n > b.n end return a.id < b.id end)
        table.sort(p.loot, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.id < b.id end)
        out[#out + 1] = p
    end end
    table.sort(out, function(a, b)
        if a.catches ~= b.catches then return a.catches > b.catches end
        return a.name < b.name
    end)
    return out
end

--------------------------------------------------------------------
-- Camping buffs: what was fished while "Uncommon Fishing" (Fishing Rack) or "Rare
-- Fishing" (Fishing Hut) was on, per zone. db.campFishing[buff][mapID] = { casts, catches, items = { [id] = n } };
-- a cast with both buffs counts for both.
--------------------------------------------------------------------

-- One cast: its map, buff spell ids, whether it caught something, and { { id, qty }, ... }.
function fm.CountCamp(mapID, buffs, caught, items)
    local all = fm.db.campFishing
    if not (all and mapID) then return end
    for _, buff in ipairs(buffs or {}) do
        if fm.data.CAMP_BUFF_IDS[buff] then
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
-- { casts, catches, escapes, early, missed, items = { [id] = n }, recent = text }.
local RESULT_FIELD = { catch = "catches", escape = "escapes", early = "early", missed = "missed" }

-- How the last 100 casts ended, of a zone (db.zoneStats) and of a sub-zone: `recent`, a letter for each, the newest last.
-- All casts ever would say how it was with the skill of back then. Cancelled casts do not count.
local RECENT = 100

local function NoteRecent(record, result)
    if record and RESULT_FIELD[result] then record.recent = ((record.recent or "") .. (result == "escape" and "x" or "o")):sub(-RECENT) end
end

-- How many of the last casts there lost a fish, and how many casts that are (up to 100).
function fm.RecentEscapes(record)
    local recent = record and record.recent or ""
    return select(2, recent:gsub("x", "")), #recent
end

function fm.CountSubZone(mapID, sub, result, items)
    local all = fm.db.subFishing
    if not (all and mapID) then return end
    all[mapID] = all[mapID] or {}
    local z = all[mapID][sub or ""] or { casts = 0, catches = 0, escapes = 0, early = 0, missed = 0, items = {} }
    all[mapID][sub or ""] = z
    z.casts = z.casts + 1
    local field = RESULT_FIELD[result]
    if field then z[field] = z[field] + 1 end
    NoteRecent(z, result)
    NoteRecent((fm.db.zoneStats or {})[tostring(mapID)], result)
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
