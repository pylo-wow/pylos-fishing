-- Rates.lua: what open water and pools bring, kept apart, per zone and per kind of pool. A catch counts with the fishing and the way
-- since the one before it, so the way to a pool belongs to the pool; standing around counts for nothing. A container counts with what is in it on average: a lucky trunk changes nothing.
local _, fm = ...
local rates = {}
fm.rates = rates

local OPEN = "~open"            -- as a kind, beside the names of the pools
local BREAK = 600               -- more seconds between two catches are no way to a pool but a journey
local FIRST = 20                -- seconds a catch counts without one before it
local LEAST_SECS, LEAST_POOLS = 1200, 10 -- less says nothing: no number
local SURE_SECS = 3600          -- less than that is still mostly luck: shown grey
local RARE = 0.02               -- fewer pieces than one in 50 catches: a rare find

-- db.fishRates[map][kind] = { n = catches, secs, pools = how many were fished, items = { [id] = pieces } }
local function Record(map, kind)
    local zone = fm.db.fishRates[map] or {}
    fm.db.fishRates[map] = zone
    local r = zone[kind] or { n = 0, secs = 0, pools = 0, items = {} }
    zone[kind] = r
    return r
end

local function Add(map, pool, n, secs, items, new)
    local r = Record(map, pool or OPEN)
    r.n, r.secs, r.pools = r.n + n, r.secs + secs, r.pools + (new and 1 or 0)
    for id, qty in pairs(items) do r.items[id] = (r.items[id] or 0) + qty end
end

--------------------------------------------------------------------
-- Counting
--------------------------------------------------------------------

local last -- the catch before: { at, session, map, fished, moved }

-- Seconds since the catch before: the casts with the short gaps between them (the fishing time of the session) and the time on the move.
local function Took(ctx)
    local s, before = fm.RunningSession(), last
    last = { at = GetTime(), session = s, map = ctx.map, fished = s and fm.FishingTime(s) or 0, moved = fm.MovedSeconds() }
    local cast = ctx.seconds or FIRST
    if not before or before.session ~= s or before.map ~= ctx.map then return cast end
    -- a walk begins inside a gap that counts already: never more than the time that went by
    local took = math.min(last.at - before.at, math.max(s and 0 or cast, last.fished - before.fished) + last.moved - before.moved)
    return took <= BREAK and math.max(cast, took) or cast
end

-- The tournament counts nowhere, neither its schools nor anything else caught while it runs; its session is not rated either (Journal.lua).
local function Contest(map, pool, t, secs)
    return pool and fm.poolMap.Tournament(pool) or fm.extra.Running(map, t, secs)
end
local function InContest(ctx, pool)
    local s, off = fm.session, Contest(ctx.map, pool, time())
    if off and s and ctx.map == s.mapID then s.contest = true end
    return off
end

-- A catch out of `pool` (nil: open water); ctx.newPool: the first of that pool (Pools.lua).
function rates.Count(ctx, pool)
    local secs, items = Took(ctx), {}
    if InContest(ctx, pool) then return end
    for _, drop in ipairs(ctx.items or {}) do items[drop.id] = (items[drop.id] or 0) + (drop.qty or 1) end
    if ctx.map then Add(ctx.map, pool, 1, secs, items, pool and ctx.newPool) end
    local s = fm.session
    if s and ctx.map == s.mapID then
        local key = pool and "poolSecs" or "openSecs"
        s[key] = (s[key] or 0) + secs
    end
end

-- A catch nobody knows the origin of: its time belongs to nothing.
function rates.Skip(ctx) Took(ctx); InContest(ctx) end

--------------------------------------------------------------------
-- Once: what was fished before this was counted
--------------------------------------------------------------------

-- The catch log (up to 1.2.0 one line per item: 1 time, 8 map, 14 and 15 place, 17 item, 18 amount, 55 pool name). Second value: from when to when.
-- Each catch also tells the session it belongs to whether it came from a pool: the last one begun before it, its part in that zone.
local DAY = 86400
local function Mark(at, map, pool, contest)
    local id = at - DAY
    for _, e in ipairs(fm.db.journal or {}) do if (e.id or 0) <= at and (e.id or 0) > id then id = e.id end end
    for _, e in ipairs(fm.db.journal or {}) do
        if e.id == id and tonumber(e.mapID) == map then
            local key = pool and "poolCatches" or "openCatches"
            e[key], e.contest = (e[key] or 0) + 1, e.contest or contest or nil
            return
        end
    end
end

local FULL, SAME = 56, 12 -- fields of a line that knows its pool; yards, the places in it are rounded
local function FromLog()
    local before, first, final
    for _, line in ipairs(fm.db.catchLog or {}) do
        local f = {}
        for piece in (line .. "|"):gmatch("([^|]*)|") do f[#f + 1] = piece end
        local at, map, x, y, id = tonumber(f[1]), tonumber(f[8]), tonumber(f[14]), tonumber(f[15]), tonumber(f[17])
        if #f == FULL and at and map and id then
            local pool, items = f[FULL - 1] ~= "" and f[FULL - 1] or nil, { [id] = tonumber(f[18]) or 1 }
            first, final = first or at, at
            if before and before.at == at then
                if not before.contest then Add(map, before.pool, 0, 0, items) end -- one more item of the same catch
            else
                local gap = before and before.map == map and at - before.at or BREAK + 1
                local same = pool and before and before.pool == pool and gap <= BREAK
                if same and x and y and before.x and before.y then
                    local w, h = fm.MapYards(map)
                    local dx, dy = (x - before.x) / 1000 * (w or 1000), (y - before.y) / 1000 * (h or 1000)
                    same = dx * dx + dy * dy <= SAME * SAME
                end
                local contest = Contest(map, pool, at)
                if not contest then Add(map, pool, 1, gap >= 0 and gap <= BREAK and gap or FIRST, items, pool and not same) end
                Mark(at, map, pool, contest)
                before = { at = at, map = map, x = x, y = y, pool = pool, contest = contest }
            end
        end
    end
    return first, final
end

-- The sessions outside of the log that were open water: most of what they caught came from there, or, when that was not kept yet, hardly
-- anything in their zone ever came from a pool.
local FEW = 0.05
local function FromSessions(first, final)
    local none = {} -- [map] = true: a zone without pools worth the name
    for _, z in pairs(fm.db.zoneStats) do
        local map, pools = tonumber(z.mapID), 0
        for _, spot in ipairs(map and fm.db.poolSpots[map] or {}) do pools = pools + (spot.n or 0) end
        if map and pools < FEW * (z.catches or 0) then none[map] = true end
    end
    for _, e in ipairs(fm.db.journal or {}) do
        local map, secs, share = tonumber(e.mapID), e.real or e.seconds or 0, fm.SessionPools(e)
        local logged = first and (e.id or 0) >= first - BREAK and (e.id or 0) <= final
        if map and secs > 0 and not logged and not Contest(map, nil, e.id or 0, secs) and (share and share <= 0.2 or not share and none[map]) then
            Add(map, nil, e.catches or 0, secs, e.items or {})
        end
    end
end

fm.OnLogin(function()
    local s = fm.session -- one from before the update goes on: its first catches have no time, so it is not split (Journal.lua)
    if s and (s.catches or 0) > 0 and not (s.poolSecs or s.openSecs) then s.unsplit = true end
    if fm.db.fishRatesFilled == 2 then return end
    fm.db.fishRates, fm.db.fishRatesFilled = {}, 2 -- 2: without the tournament
    FromSessions(FromLog())
end)

--------------------------------------------------------------------
-- Reading
--------------------------------------------------------------------

-- The records together: { n, secs, pools, perHour = copper, rarePerHour = of it from rare finds, perPool = copper, items, sure = false: still
-- mostly luck }; perHour and perPool are nil while there is too little. nil: nothing at all.
local function Rate(records)
    local out, items = { n = 0, secs = 0, pools = 0 }, {}
    for _, r in ipairs(records) do
        out.n, out.secs, out.pools = out.n + r.n, out.secs + r.secs, out.pools + r.pools
        for id, qty in pairs(r.items) do items[id] = (items[id] or 0) + qty end
    end
    if out.n == 0 then return nil end
    out.sure, out.items = out.secs >= SURE_SECS, items
    if out.pools > 0 and out.pools < LEAST_POOLS or out.pools == 0 and out.secs < LEAST_SECS then return out end
    local all, rare = 0, 0
    for id, qty in pairs(items) do
        local value = fm.worth.Each(id) * qty
        all = all + value
        if qty < RARE * out.n then rare = rare + value end
    end
    out.perHour, out.rarePerHour = all / out.secs * 3600, rare / out.secs * 3600
    if out.pools > 0 then out.perPool = all / out.pools end
    return out
end

-- Open water and all pools of a zone.
function rates.Zone(map)
    local open, pools = {}, {}
    for kind, r in pairs(fm.db.fishRates[map] or {}) do
        if kind == OPEN then open[1] = r else pools[#pools + 1] = r end
    end
    return Rate(open), Rate(pools)
end

-- One kind of pool, in one zone or in all.
function rates.Pool(name, map)
    local found = {}
    for id, zone in pairs(fm.db.fishRates) do
        if (not map or id == map) and zone[name] then found[#found + 1] = zone[name] end
    end
    return Rate(found)
end

-- From how many pools an hour they bring more than open water; nil when one of the two is not known.
function rates.Even(open, pools)
    if not (open and open.perHour and pools and pools.perPool and pools.perPool > 0) then return nil end
    return math.max(1, math.ceil(open.perHour / pools.perPool))
end
