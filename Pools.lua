-- Pools: tells whether you fish in a pool right now and learns where pools are. Written for this addon
--.
--
-- The signal is the loot window: GetLootSourceInfo names the game object the loot came from. The bobber is
-- game object 35591; anything else is a pool (or a wreck, a school, a swarm). Whether Forever reports the pool
-- there is not known yet, so the raw signals (loot source, spell target, soft interact name) are also written
-- to the cast log (Stats.lua) and a missing one only means "unknown", never "no pool".
--
-- A saved pool is a possible spawn spot, not a pool that is there now: pools give a few catches and then move.
-- Spots are kept by position, not by the game's spawn id (it changes with every respawn): the bobber lands about
-- REACH_YARDS in front of the player, catches of one entry within MERGE_YARDS are one spot, positions averaged.

local _, fm = ...
local L, LF = fm.L, fm.LF
local data = fm.data

local REACH_YARDS = 15   -- the bobber lands about this far in front (the same guess GatherMate makes)
local MERGE_YARDS = 10   -- catches closer than this, of one entry, are one spot
local MOVE_YARDS = 8     -- moving further than this from the pool's cast spot ends "in a pool"
local TURN = 0.6         -- ... and so does turning more than this (radians)
local AHEAD_YARDS = 25   -- a saved spot this far in front, at most SIDE_YARDS off the line, is "known pool spot ahead"
local SIDE_YARDS = 12
local STALE = 300        -- seconds without a pool catch after which "in a pool" ends (pools go away)
local MAX_SPOTS = 1500   -- shortcut: new spots stop at this number, no pruning of old ones

local state -- the pool being fished: { entry, spawn, map, x, y, facing, count, time, name }

-- Size of a map in yards.
local function MapYards(mapID)
    if not (mapID and C_Map and C_Map.GetMapWorldSize) then return nil end
    local ok, w, h = pcall(C_Map.GetMapWorldSize, mapID)
    if ok and type(w) == "number" and type(h) == "number" and not fm.IsHidden(w) and w > 0 and h > 0 then return w, h end
end

local function Facing()
    if not GetPlayerFacing then return nil end
    local ok, facing = pcall(GetPlayerFacing)
    if ok and type(facing) == "number" and not fm.IsHidden(facing) then return facing end
end

fm.MapYards, fm.Facing = MapYards, Facing -- (PoolMap.lua)

-- Map position where a cast from (x, y) looking along facing lands. Without a facing the player's own spot.
local function Landing(x, y, facing, w, h)
    if not facing then return x, y end
    return x - math.sin(facing) * REACH_YARDS / w, y - math.cos(facing) * REACH_YARDS / h
end

-- Where the bobber landed (map position 0-1), a guess: REACH_YARDS in front of the player. nil without a map size.
function fm.LandingPoint(mapID, x, y, facing)
    if not (mapID and x and y) then return nil end
    local w, h = MapYards(mapID)
    if not w then return nil end
    return Landing(x, y, facing, w, h)
end

local function SpotCount()
    local n = 0
    for _, list in pairs(fm.db.poolSpots) do n = n + #list end
    return n
end

-- the name of a pool is the hovered one, or the soft interact target when that is a pool
-- (it is the bobber most of the time)
local PoolName
local function SpotName(ctx)
    if ctx.hoverPool then return ctx.hoverPool end
    if type(ctx.softName) == "string" and PoolName(ctx.softName) then return ctx.softName end
end

-- Adds a catch from a pool to the saved spots.
local function Learn(ctx, entry)
    if not (ctx.map and ctx.x and ctx.y) then return end
    local w, h = MapYards(ctx.map)
    if not w then return end
    local x, y = Landing(ctx.x, ctx.y, ctx.facing, w, h)
    local list = fm.db.poolSpots[ctx.map]
    if not list then list = {}; fm.db.poolSpots[ctx.map] = list end
    local now = time and time() or 0
    for _, spot in ipairs(list) do
        local dx, dy = (spot.x - x) * w, (spot.y - y) * h
        if spot.entry == entry and dx * dx + dy * dy <= MERGE_YARDS * MERGE_YARDS then
            spot.x, spot.y = (spot.x * spot.n + x) / (spot.n + 1), (spot.y * spot.n + y) / (spot.n + 1)
            spot.n, spot.last = spot.n + 1, now
            spot.name = spot.name or SpotName(ctx)
            return spot, list, x, y
        end
    end
    if SpotCount() >= MAX_SPOTS then return end
    local spot = { entry = entry, x = x, y = y, n = 1, visits = 0, last = now, name = SpotName(ctx) }
    list[#list + 1] = spot
    return spot, list, x, y
end

-- A catch from a pool: the pool is being fished, the spot is saved.
local function Enter(ctx, entry, hover)
    -- a hover pool has no spawn id of its own (the bobber's changes with every cast): same name and place is the same pool
    local same = state and state.map == ctx.map and (hover and state.hover and state.entry == entry or (not hover and state.spawn == ctx.lootSpawn))
    state = { entry = entry, spawn = ctx.lootSpawn, map = ctx.map, x = ctx.x, y = ctx.y, facing = ctx.facing,
        count = same and state.count + 1 or 1, time = GetTime(), name = SpotName(ctx), hover = hover }
    local spot, list, x, y = Learn(ctx, entry)
    if not spot then return end
    local visit = state.count == 1 and 1 or 0
    spot.visits = spot.visits + visit
    ctx.learned = { spot = spot, list = list, x = x, y = y, visit = visit }
end

-- The player said it was not that pool: its spot loses this catch, and goes away when it was the only one.
local function Unlearn(ctx)
    local l = ctx.learned
    if not l then return end
    ctx.learned = nil
    local spot, left = l.spot, l.spot.n - 1
    if left > 0 then
        spot.x, spot.y = (spot.x * spot.n - l.x) / left, (spot.y * spot.n - l.y) / left
        spot.n, spot.visits = left, spot.visits - l.visit
        return
    end
    for i, other in ipairs(l.list) do
        if other == spot then table.remove(l.list, i) break end
    end
end

--------------------------------------------------------------------
-- Pool detection by hover (beta,)
--------------------------------------------------------------------
-- Forever names the bobber as the loot source for pool catches too and soft interact never targets a pool, so the
-- one sign is the tooltip of the pool while the mouse was over it (what Fishing Buddy and GatherMate2 read). Every
-- object tooltip is kept for a moment with where the player stood; a catch near that spot shortly after counts as
-- a pool catch. The player is asked only when hover and loot leave it open (Ask).

local HOVER_AGE, HOVER_YARDS, MAX_HOVERS = 90, 10, 20
local LOOT_KNOWN = 5     -- items seen from a pool (answers the player confirmed) before its loot may rule it out
local POOL_WORDS = { "school", "swarm", "wreckage", "debris", "oil spill", "elemental water", "pure water",
    "churning water", "flotsam", "pool of fire", "tastyfish" }
-- shortcut: guessed from the German pool names, not seen in game; "lfleck" is Ölfleck (lower() leaves the umlaut)
local POOL_WORDS_DE = { "schwarm", "wrack", "treibgut", "lfleck", "elementarwasser", "reines wasser", "aufgewühltes wasser" }
local hovers = {} -- { name, time (last seen), first, n (times seen), map, x, y, facing, pool }, oldest first

function PoolName(text)
    local low = text:lower()
    for _, word in ipairs(POOL_WORDS) do
        if low:find("%f[%a]" .. word .. "%f[%A]") then return true end
    end
    for _, word in ipairs(POOL_WORDS_DE) do -- German names are compounds: no word borders
        if low:find(word, 1, true) then return true end
    end
    return false
end

fm.IsPoolName = PoolName

local function Hovered(text)
    if type(text) ~= "string" or text == "" or fm.IsHidden(text) then return end
    local now = GetTime()
    local last = hovers[#hovers]
    if last and last.name == text and now - last.time < 3 then last.time, last.n = now, last.n + 1; return end
    local map = fm.Whereabouts()
    local x, y
    if map then x, y = fm.MapPosition(map) end
    hovers[#hovers + 1] = { name = text, time = now, first = now, n = 1, map = map, x = x, y = y, facing = Facing(), pool = PoolName(text) }
    if #hovers > MAX_HOVERS then table.remove(hovers, 1) end
end

local function Hook()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Object, function(tooltip, data)
            if tooltip ~= GameTooltip then return end
            pcall(function()
                if TooltipUtil and TooltipUtil.SurfaceArgs and data then TooltipUtil.SurfaceArgs(data) end
                local line = data and data.lines and data.lines[1]
                Hovered(type(line) == "table" and (line.leftText or line.text) or nil)
            end)
        end)
    elseif GameTooltip and GameTooltip.HookScript then
        GameTooltip:HookScript("OnShow", function(tooltip)
            pcall(function()
                local owner = tooltip:GetOwner()
                if owner == WorldFrame or owner == UIParent then Hovered(GameTooltipTextLeft1 and GameTooltipTextLeft1:GetText()) end
            end)
        end)
    end
end
Hook()

-- How often the items of this catch came out of pool `name` in answers the player confirmed, and how many items
-- were seen from it in all.
local function LootHits(name, ctx)
    local known = fm.db.poolLoot and fm.db.poolLoot[name]
    if not known then return 0, 0 end
    local hit, total = 0, 0
    for _, n in pairs(known) do total = total + n end
    for _, drop in ipairs(ctx.items or {}) do hit = hit + (known[drop.id] or 0) end
    return hit, total
end

-- The pool tooltips seen near here shortly before, one per name, best first: { hv, age (s), dist (yards), hit, total }.
-- Two pools side by side were taken for one (the wreck hovered last, the school fished). Now the loot decides first:
-- a pool whose confirmed loot holds an item of this catch beats one that does not, a pool whose loot is known (at
-- least LOOT_KNOWN items) and holds none of it comes last, then the newest hover.
local function Candidates(ctx)
    local now = GetTime()
    local w, h = MapYards(ctx.map)
    local out, seen = {}, {}
    for i = #hovers, 1, -1 do
        local hv = hovers[i]
        if now - hv.time > HOVER_AGE then break end
        if hv.pool and hv.map == ctx.map and not seen[hv.name] then
            local dist
            if w and hv.x and hv.y and ctx.x and ctx.y then
                local dx, dy = (hv.x - ctx.x) * w, (hv.y - ctx.y) * h
                dist = math.sqrt(dx * dx + dy * dy)
            end
            if not dist or dist <= HOVER_YARDS then
                seen[hv.name] = true
                local hit, total = LootHits(hv.name, ctx)
                out[#out + 1] = { hv = hv, age = now - hv.time, dist = dist, hit = hit, total = total, order = #out }
            end
        end
    end
    for _, c in ipairs(out) do
        c.rank = c.hit > 0 and 2 or (c.total >= LOOT_KNOWN and 0 or 1)
        c.share = c.hit / math.max(c.total, 1)
    end
    table.sort(out, function(p, q)
        if p.rank ~= q.rank then return p.rank > q.rank end
        if p.share ~= q.share then return p.share > q.share end
        return p.order < q.order
    end)
    return out
end

-- the pool this catch's loot points to although no pool was seen: an item the pool gave at
-- least GUESS_MIN times and in at least GUESS_SHARE of its catches, and a saved spot of that pool on this map.
local GUESS_MIN, GUESS_SHARE = 3, 0.25
local function LootGuess(ctx)
    local best, bestN
    for name, known in pairs(fm.db.poolLoot or {}) do
        local total = 0
        for _, n in pairs(known) do total = total + n end
        local here = false
        for _, spot in ipairs(fm.db.poolSpots and fm.db.poolSpots[ctx.map] or {}) do
            if spot.name == name then here = true; break end
        end
        if here and total >= LOOT_KNOWN then
            for _, drop in ipairs(ctx.items or {}) do
                local n = known[drop.id] or 0
                if n >= GUESS_MIN and n / total >= GUESS_SHARE and (not bestN or n > bestN) then best, bestN = name, n end
            end
        end
    end
    return best
end

-- what open water gives: db.openFish[mapID][item id] = catches. An open-water fish was caught there
-- OPEN_MIN times, OPEN_RATIO times as often as in any pool, and is not what a pool mainly gives (Firefin Snapper bites
-- in both). A catch with such a fish did not come from a pool that is not known for it: no need to ask.
local OPEN_MIN, OPEN_RATIO = 3, 10
local function OpenCount(id, map) -- without a map: everywhere
    local n = 0
    for at, counts in pairs(fm.db.openFish or {}) do
        if not map or at == map then n = n + (counts[id] or 0) end
    end
    return n
end

local function HasOpenFish(ctx)
    for _, drop in ipairs(ctx.items or {}) do
        local open, most, main = OpenCount(drop.id), 0, false
        for _, known in pairs(fm.db.poolLoot or {}) do
            local n, total = known[drop.id] or 0, 0
            for _, k in pairs(known) do total = total + k end
            most = math.max(most, n)
            main = main or (n >= GUESS_MIN and n / total >= GUESS_SHARE)
        end
        if open >= OPEN_MIN and open >= OPEN_RATIO * most and not main then return true end
    end
    return false
end

local function CountOpen(map, id)
    if not map then return end
    local counts = fm.db.openFish[map]
    if not counts then counts = {}; fm.db.openFish[map] = counts end
    counts[id] = (counts[id] or 0) + 1
end

-- The loot of this catch points to a pool nobody hovered: taken, unless an open-water fish bit around here a moment ago (a
-- single Firefin Snapper is nothing special then; two such catches in a row are a pool). Second value: true when it may as
-- well be open water (the first such catch here, of something that bites in open water on this map too).
local lastOpen, lastFit -- { map, x, y, time }: the last catch with an open-water fish, the last that fitted a pool
local function TakeGuess(ctx)
    local w, h = MapYards(ctx.map)
    local function Near(spot, yards, seconds)
        if not (spot and w and ctx.x and ctx.y and spot.x and spot.map == ctx.map) or GetTime() - spot.time > seconds then return false end
        local dx, dy = (spot.x - ctx.x) * w, (spot.y - ctx.y) * h
        return dx * dx + dy * dy <= yards * yards
    end
    local here = { map = ctx.map, x = ctx.x, y = ctx.y, time = GetTime() }
    if HasOpenFish(ctx) then lastOpen, lastFit = here, nil; return false end
    if not ctx.lootGuess then return false end
    local again = Near(lastFit, 12, 120)
    lastFit = here
    if again then return true, false end
    local both = true
    for _, drop in ipairs(ctx.items) do both = both and OpenCount(drop.id, ctx.map) >= OPEN_MIN end
    return not Near(lastOpen, 30, 600), both
end

-- A pool was named but its known loot holds nothing of this catch.
local function Mismatch(ctx)
    if not (ctx.hoverPool and ctx.items and #ctx.items > 0) then return false end
    local hit, total = LootHits(ctx.hoverPool, ctx)
    return total >= LOOT_KNOWN and hit == 0
end

-- name@age/distance/times seen/loot hits of each candidate, for the answer log.
local function Describe(list)
    local out = {}
    for _, c in ipairs(list) do
        out[#out + 1] = ("%s@%d/%d/%d/%d"):format(c.hv.name, c.age, c.dist or -1, c.hv.n, c.hit)
    end
    return table.concat(out, ",")
end

-- The other object names seen in the last minute (to find pool names the list does not know yet).
local function RecentHovers()
    local now, seen, out = GetTime(), {}, {}
    for i = #hovers, 1, -1 do
        local hv = hovers[i]
        if now - hv.time > 60 or #out >= 5 then break end
        if not seen[hv.name] then seen[hv.name] = true; out[#out + 1] = hv.name end
    end
    return table.concat(out, ",")
end

-- places where the player said "no pool" (fishing open water next to a pool): for
-- OPEN_SECONDS no pool is assumed within OPEN_YARDS of them and nothing is asked there, unless the loot of a hovered pool
-- fits the catch. Each catch there keeps the place alive.
local OPEN_YARDS, OPEN_SECONDS, openSpots = 30, 600, {}
local function InOpenSpot(ctx)
    if not (ctx.map and ctx.x and ctx.y) then return false end
    local w, h = MapYards(ctx.map)
    if not w then return false end
    local now = GetTime()
    for i = #openSpots, 1, -1 do
        local spot = openSpots[i]
        if now - spot.time > OPEN_SECONDS then
            table.remove(openSpots, i)
        elseif spot.map == ctx.map then
            local dx, dy = (spot.x - ctx.x) * w, (spot.y - ctx.y) * h
            if dx * dx + dy * dy <= OPEN_YARDS * OPEN_YARDS then spot.time = now; return true end
        end
    end
    return false
end

local function NoteOpenSpot(ctx)
    if not (ctx.map and ctx.x and ctx.y) then return end
    openSpots[#openSpots + 1] = { map = ctx.map, x = ctx.x, y = ctx.y, time = GetTime() }
    if #openSpots > 8 then table.remove(openSpots, 1) end
end

-- Decides once per catch whether it came from a pool and sets the pool state.
local function Decide(ctx)
    if not fm.db.poolSpots or ctx.decided then return end
    ctx.decided = true
    if ctx.lootEntry and ctx.lootEntry ~= data.BOBBER_ENTRY then Enter(ctx, ctx.lootEntry); return end
    local list = Candidates(ctx)
    if InOpenSpot(ctx) and not (list[1] and list[1].hit > 0) then ctx.openSpot = true; state = nil; return end
    ctx.hoverCandidates, ctx.hoverList = list, Describe(list)
    ctx.recentHovers = RecentHovers()
    local best = list[1]
    local name = best and best.hv.name
    if best and best.hit == 0 and best.total >= LOOT_KNOWN then
        -- none of it is known from the hovered pool: open water next to it, or another pool
        if HasOpenFish(ctx) then state = nil; return end
        name = LootGuess(ctx) or name
    end
    if best then
        ctx.hoverPool, ctx.hoverAge, ctx.hoverDist = name, best.age, best.dist
        Enter(ctx, name, true)
    elseif fm.CurrentPool() and fm.CurrentPool().hover then
        -- the pool goes on without a new hover, unless what it is known to give does not fit this catch
        local hit, total = LootHits(state.entry, ctx)
        if (hit == 0 and total >= LOOT_KNOWN) or HasOpenFish(ctx) then state = nil; return end
        ctx.hoverPool = state.entry -- the pool of the last catches is still where the player stands
        Enter(ctx, state.entry, true)
    elseif ctx.lootEntry then
        state = nil -- an open-water catch: no pool here
    end
end

fm.Listen("LOOT_SOURCE", Decide)

-- A cast from somewhere else (other place, other direction) is not the same pool any more.
fm.Listen("CAST_RESULT", function(result, _, ctx)
    if not (state and ctx and result ~= "recast") then return end
    if ctx.map ~= state.map then state = nil; return end
    if not (ctx.x and ctx.y and state.x and state.y) then return end
    local w, h = MapYards(ctx.map)
    if not w then return end
    local dx, dy = (ctx.x - state.x) * w, (ctx.y - state.y) * h
    local turned = ctx.facing and state.facing and math.abs((ctx.facing - state.facing + math.pi) % (2 * math.pi) - math.pi) > TURN
    if dx * dx + dy * dy > MOVE_YARDS * MOVE_YARDS or turned then state = nil end
end)

-- The pool you fish in now (confirmed by the loot window), or nil.
function fm.CurrentPool()
    if state and (GetTime() - state.time > STALE or state.map ~= fm.Whereabouts()) then state = nil end
    return state
end

-- The saved spots of this map nearest to you: { { spot, dist (yards), ahead }, ... }; ahead means in front of you.
function fm.PoolsNear(limit)
    local out = {}
    local mapID = fm.Whereabouts()
    local list = mapID and fm.db.poolSpots and fm.db.poolSpots[mapID]
    local x, y = fm.MapPosition(mapID)
    local w, h = MapYards(mapID)
    if not (list and x and w) then return out end
    local facing = Facing()
    for _, spot in ipairs(list) do
        local dx, dy = (spot.x - x) * w, (spot.y - y) * h
        local ahead
        if facing then
            local fx, fy = -math.sin(facing), -math.cos(facing)
            local along, side = dx * fx + dy * fy, math.abs(dx * fy - dy * fx)
            ahead = along > 0 and along <= AHEAD_YARDS and side <= SIDE_YARDS
        end
        out[#out + 1] = { spot = spot, dist = math.sqrt(dx * dx + dy * dy), ahead = ahead }
    end
    table.sort(out, function(a, b) return a.dist < b.dist end)
    for i = #out, (limit or 8) + 1, -1 do out[i] = nil end
    return out
end

--------------------------------------------------------------------
-- The question after a catch that may have come from a pool
--------------------------------------------------------------------

-- Forever names the bobber as the loot source for pool catches too (seen 2026-12-10), so the only sign left is
-- the pattern: the same item caught three or more times in a row from one spot.
local STREAK = 3
local recent = {} -- the last catches with an item: { map, x, y, item }
local function Streak(ctx)
    local item = ctx.items and ctx.items[1] and ctx.items[1].id
    if not (item and ctx.x and ctx.y and ctx.map) then return 0 end
    local w, h = MapYards(ctx.map)
    local n = 1
    for i = #recent, 1, -1 do
        local r = recent[i]
        local dx, dy = w and (r.x - ctx.x) * w or math.huge, w and (r.y - ctx.y) * h or math.huge
        if r.map == ctx.map and r.item == item and dx * dx + dy * dy <= MOVE_YARDS * MOVE_YARDS then n = n + 1 else break end
    end
    recent[#recent + 1] = { map = ctx.map, x = ctx.x, y = ctx.y, item = item }
    if #recent > 10 then table.remove(recent, 1) end
    return n
end

-- Why the catch looks like a pool catch; empty means it does not. For the log, with the answer (yes / no / none / skipped).
local function Reasons(ctx)
    local why = {}
    if ctx.hoverPool then why[#why + 1] = "hover" end
    if ctx.lootEntry and ctx.lootEntry ~= data.BOBBER_ENTRY then why[#why + 1] = "source" end
    if ctx.target and ctx.target ~= "" then why[#why + 1] = "target" end
    if ctx.softEntry and ctx.softEntry ~= data.BOBBER_ENTRY then why[#why + 1] = "soft" end
    for _, near in ipairs(fm.PoolsNear(8)) do
        if near.ahead then why[#why + 1] = "spot"; break end
    end
    local streak = Streak(ctx)
    if streak >= STREAK then why[#why + 1] = "streak" .. streak end
    if ctx.lootGuess then why[#why + 1] = "loot" end
    return why
end

local MAX_ANSWERS, ASK_SECONDS = 1000, 25
local ANSWER_FORMAT = "time|answer (yes, no, none = not answered, skipped = not asked)|reasons|mapID|sub-zone|x 0-1000|y 0-1000|facing x1000 rad|loot source entry|spawn id|spell target|soft interact name|soft interact entry|items id:amount,...|seconds|catch number in the pool|distance to the nearest known spot (yards)|character|client build|hover pool name|hover age (seconds)|hover distance (yards)|object names hovered in the last minute|decided by hover (1 yes)|hover candidates name@age s/distance yd/times seen/loot hits (best first)|pool the player picked"

local function Write(ctx, why, answer)
    local db = fm.db
    if not db.poolAnswers or not fm.Collecting() then return end
    local items = {}
    for _, drop in ipairs(ctx.items or {}) do items[#items + 1] = drop.id .. ":" .. drop.qty end
    local near = fm.PoolsNear(1)[1]
    local pool = fm.CurrentPool()
    local function Scaled(v) return v and tostring(math.floor(v * 1000 + 0.5)) or "" end
    local list = db.poolAnswers
    list[#list + 1] = table.concat({ time and time() or "", answer, table.concat(why, ","), ctx.map or "", ctx.sub or "",
        Scaled(ctx.x), Scaled(ctx.y), Scaled(ctx.facing), ctx.lootEntry or "", ctx.lootSpawn or "", ctx.target or "",
        ctx.softName or "", ctx.softEntry or "", table.concat(items, ","), ctx.seconds and ("%.1f"):format(ctx.seconds) or "",
        pool and pool.count or "", near and math.floor(near.dist + 0.5) or "", ctx.char or "", ctx.build or "",
        ctx.hoverPool or "", ctx.hoverAge and math.floor(ctx.hoverAge) or "", ctx.hoverDist and math.floor(ctx.hoverDist + 0.5) or "",
        ctx.recentHovers or "", ctx.hoverPool and 1 or "", ctx.hoverList or "", ctx.picked or "" }, "|")
    db.poolAnswersFormat = ANSWER_FORMAT
    while #list > MAX_ANSWERS do table.remove(list, 1) end
end

local popup

-- The items of a confirmed pool catch are what that pool gives: kept per pool name, so two pools side by side
-- can be told apart by the loot next time.
local function LearnLoot(name, ctx)
    if not name then return end
    local all = fm.db.poolLoot
    if not all then all = {}; fm.db.poolLoot = all end
    local known = all[name]
    if not known then known = {}; all[name] = known end
    -- known[id] counts the catches that had the item, poolQty the items in them (stacks)
    local qty = fm.db.poolQty
    if not qty then qty = {}; fm.db.poolQty = qty end
    local amounts = qty[name]
    if not amounts then amounts = {}; qty[name] = amounts end
    for _, drop in ipairs(ctx.items or {}) do
        known[drop.id] = (known[drop.id] or 0) + 1
        amounts[drop.id] = (amounts[drop.id] or 0) + (drop.qty or 1)
    end
end

-- what a catch took and gave, per pool name (nil = open water, kept under OPEN): catches,
-- seconds (time since the catch before, at most TRACK_MAX; the cast time when it was the first) and copper value.
-- shortcut: the time between two catches is the fishing time, a pause counts up to TRACK_MAX seconds.
local OPEN, TRACK_MAX, lastTrack = "~open", 90, nil
local function Track(ctx, name)
    if ctx.tracked then return end
    ctx.tracked = true
    if fm.spots then fm.spots.Water(ctx, name ~= nil) end
    local now = GetTime()
    local secs = lastTrack and math.min(now - lastTrack, TRACK_MAX) or math.min(ctx.seconds or 20, TRACK_MAX)
    lastTrack = now
    local value = 0
    if fm.worth then
        for _, drop in ipairs(ctx.items or {}) do value = value + (fm.worth.Of(drop.id) or 0) * (drop.qty or 1) end
    end
    local all = fm.db.poolStats
    if not all then all = {}; fm.db.poolStats = all end
    local key = name or OPEN
    local s = all[key]
    if not s then s = { n = 0, secs = 0, value = 0 }; all[key] = s end
    s.n, s.secs, s.value = s.n + 1, s.secs + secs, s.value + value
    if not name and fm.db.openFish then for _, drop in ipairs(ctx.items or {}) do CountOpen(ctx.map, drop.id) end end
end

-- answer: "yes", "no" or "none"; pick: the name of the pool the player chose among several candidates.
local function Answer(answer, pick)
    local ctx, why = popup.ctx, popup.why
    if not ctx then return end
    if answer == "none" then lastTrack = GetTime() end -- no answer: the next catch must not count this one's time too
    popup.ctx = nil
    popup:Hide()
    local detected = ctx.hoverPool
    local guess = not detected and ctx.lootGuess -- no pool seen, the loot pointed to one
    local unsure = pick == "?" -- pools lie in each other: in a pool, which one cannot be told
    if pick then
        ctx.picked = pick
        answer = (unsure or pick == detected) and "yes" or "no"
    end
    Write(ctx, why, answer) -- first: the pool state and spots in the line are those from before the answer
    if answer == "yes" then
        if detected then
            if not unsure then LearnLoot(detected, ctx) end -- the loot of two pools in one is no pool's loot
            Track(ctx, detected)
        elseif guess then
            LearnLoot(guess, ctx)
            ctx.hoverPool = guess
            Enter(ctx, guess, true)
            Track(ctx, guess)
        end
    elseif answer == "no" then
        Unlearn(ctx)
        if not pick then NoteOpenSpot(ctx) end
        if pick then
            -- another of the hovered pools was it: that one is the pool now
            ctx.hoverPool = pick
            LearnLoot(pick, ctx)
            Enter(ctx, pick, true)
            Track(ctx, pick)
            return
        end
        Track(ctx, nil)
        if detected then
            for _, hv in ipairs(hovers) do if hv.name == detected then hv.pool = false end end -- said no: that hover is no pool
        end
        state = nil
    end
end

local MAX_BUTTONS = 6

-- with a controller the D-pad answers while the question is on screen. Three answers
-- side by side: left, down, right. A list of pools: up and down choose, right answers.
local PAD_ROW = { "PADDLEFT", "PADDDOWN", "PADDRIGHT" }
local helpers = {}

local function PadClear()
    if not popup then return end
    for _, button in ipairs(popup.buttons) do if button.UnlockHighlight then button:UnlockHighlight() end end
    if ClearOverrideBindings and not InCombatLockdown() then ClearOverrideBindings(popup) end
end

local function Select(index)
    popup.selected = (index - 1) % popup.count + 1
    for i, button in ipairs(popup.buttons) do
        if i == popup.selected then button:LockHighlight() else button:UnlockHighlight() end
    end
end

local function Helper(name, onClick)
    if not helpers[name] then
        helpers[name] = CreateFrame("Button", name, popup)
        helpers[name]:SetScript("OnClick", onClick)
    end
    return name
end

local function PadBind(specs, vertical)
    PadClear()
    if not (fm.pad and fm.pad.Active()) or InCombatLockdown() or not popup:IsVisible() then return end
    local function Bind(key, name) SetOverrideBindingClick(popup, true, key, name) end
    if vertical then
        popup.count = #specs
        Select(1)
        Bind("PADDUP", Helper("PylosFishingPoolUp", function() Select(popup.selected - 1) end))
        Bind("PADDDOWN", Helper("PylosFishingPoolDown", function() Select(popup.selected + 1) end))
        Bind("PADDRIGHT", Helper("PylosFishingPoolPick", function()
            local button = popup.buttons[popup.selected]
            Answer(button.answer, button.pick)
        end))
    else
        for i, key in ipairs(PAD_ROW) do
            Bind(key, "PylosFishingPoolAnswer" .. i)
            popup.buttons[i]:SetText(specs[i][1] .. " " .. fm.keys.Label(key))
        end
    end
end

local function BuildPopup()
    popup = fm.NewDialog("PylosFishingPoolAsk")
    popup:SetPoint("TOP", UIParent, "TOP", 0, -140)
    local text = popup:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    text:SetPoint("TOP", 0, -12)
    text:SetWidth(264) -- the question wraps inside the frame instead of running out of it
    text:SetJustifyH("CENTER")
    popup.text = text
    popup.buttons = {}
    for index = 1, MAX_BUTTONS do
        local button = CreateFrame("Button", "PylosFishingPoolAnswer" .. index, popup, "UIPanelButtonTemplate")
        button:SetNormalFontObject("GameFontNormalSmall")
        button:SetScript("OnClick", function(self) Answer(self.answer, self.pick) end)
        popup.buttons[index] = button
    end
    popup:SetScript("OnHide", function(self) PadClear(); if self.ctx then Answer("none") end end) -- Esc closes it too
    -- before the interface locks: the D-pad must not stay ours through a fight
    fm.On("PLAYER_REGEN_DISABLED", PadClear)
end

-- Shows the question: specs = { { label, answer, pick }, ... }. Yes / No / Don't know sit side by side, a list of
-- pools one under the other. Small buttons, the frame grows with the text.
local function Layout(question, specs, vertical)
    popup.text:SetText(question)
    local textHeight = popup.text:GetStringHeight() or 14
    local rows = vertical and #specs or 1
    popup:SetSize(300, 12 + textHeight + 10 + 22 * rows + 8)
    for index, button in ipairs(popup.buttons) do
        local spec = specs[index]
        if spec then
            button.answer, button.pick = spec[2], spec[3]
            button:SetText(spec[1])
            button:ClearAllPoints()
            if vertical then
                button:SetSize(240, 20)
                button:SetPoint("TOP", 0, -(12 + textHeight + 10) - 22 * (index - 1))
            else
                button:SetSize(92, 20)
                button:SetPoint("TOP", (index - 2) * 94, -(12 + textHeight + 10))
            end
            button:Show()
        else
            button:Hide()
        end
    end
end

-- The pool of this catch is certain enough to learn its loot: what it is known for, and no other hovered pool is as likely.
local CLEAR = 5 -- times as large a share of its loot as of the next candidate's
local function Sure(ctx)
    local list = ctx.hoverCandidates or {}
    local tie = #list > 1 and (list[1].rank == list[2].rank and list[1].share < CLEAR * list[2].share or list[1].hit == 0)
    return ctx.hoverPool and not Mismatch(ctx) and not tie
end

-- A short moment after a catch (the loot source and the items have arrived by then): hover and loot decide; asked is only
-- what they leave open, once per pool (the answer holds while it is fished).
local function Ask(ctx)
    if not (ctx and not ctx.asked and fm.db.poolAnswers) then return end
    ctx.asked = true
    Decide(ctx)
    if ctx.openSpot then -- said "no pool" here a moment ago: open water, nothing to ask
        Track(ctx, nil)
        Write(ctx, { "openspot" }, "skipped")
        return
    end
    if not ctx.hoverPool and not (ctx.lootEntry and ctx.lootEntry ~= data.BOBBER_ENTRY) then ctx.lootGuess = LootGuess(ctx) end
    local take, doubt = TakeGuess(ctx)
    local ask = take and doubt and fm.db.poolAsk
    if take and not ask then
        ctx.hoverPool = ctx.lootGuess
        Enter(ctx, ctx.lootGuess, true)
    elseif ctx.hoverPool and not Sure(ctx) then
        ask = fm.db.poolAsk and (not state or state.count == 1)
    end
    local why = Reasons(ctx)
    if #why == 0 then Track(ctx, nil); return end
    if not ask then
        -- a sure catch is a pool catch, so its loot counts for the pool too
        if Sure(ctx) then LearnLoot(ctx.hoverPool, ctx) end
        if ctx.hoverPool or not fm.CurrentPool() or (state and not state.hover) then Track(ctx, ctx.hoverPool or (state and state.name)) end
        Write(ctx, why, "skipped")
        return
    end
    if not popup then BuildPopup() end
    if popup.ctx then Answer("none") end -- the older question was never answered
    popup.ctx, popup.why = ctx, why
    local list = ctx.hoverCandidates or {}
    local vertical, row
    if #list >= 2 then
        local specs = {}
        for index = 1, math.min(#list, MAX_BUTTONS - 3) do specs[index] = { list[index].hv.name, "pick", list[index].hv.name } end
        specs[#specs + 1] = { L("Can't tell (in a pool)"), "pick", "?" }
        specs[#specs + 1] = { L("No pool"), "no" }
        specs[#specs + 1] = { L("Don't know"), "none" } -- logged, counts for nothing
        local pad = fm.pad and fm.pad.Active()
        Layout(L("Which pool did you fish?") .. (pad and ("\n" .. LF("%s %s choose, %s answer", fm.keys.Label("PADDUP"), fm.keys.Label("PADDDOWN"), fm.keys.Label("PADDRIGHT"))) or ""), specs, true)
        vertical = specs
    else
        local question
        if ctx.hoverPool then
            question = Mismatch(ctx) and LF("This catch is not what %s usually gives. Were you fishing in it?", ctx.hoverPool)
                or LF("Were you fishing in %s?", ctx.hoverPool)
        else
            question = LF("The loot looks like %s. Did you fish in it?", ctx.lootGuess)
        end
        row = { { L("Yes"), "yes" }, { L("No"), "no" }, { L("Don't know"), "none" } }
        Layout(question, row)
    end
    popup.token = (popup.token or 0) + 1
    local token = popup.token
    popup:Show()
    PadBind(vertical or row, vertical ~= nil)
    C_Timer.After(ASK_SECONDS, function() if popup.token == token and popup.ctx then Answer("none") end end)
end

-- the cast is taken at the catch: 0.3 s later the next one may be out already
fm.Listen("CATCH", function()
    local ctx = fm.LastCast and fm.LastCast()
    C_Timer.After(0.3, function() Ask(ctx) end)
end)

-- /pf pools
function fm.PrintPools()
    local pool = fm.CurrentPool()
    fm.Print(pool and LF("in a pool (entry %s), catch %d.", pool.entry, pool.count)
        or L("not in a pool (the loot window has not named one)."))
    local near = fm.PoolsNear(8)
    local here = fm.db.poolSpots[fm.Whereabouts() or 0]
    fm.Print(LF("%d saved pool spots, %d on this map.", SpotCount(), here and #here or 0))
    for _, item in ipairs(near) do
        fm.Print(LF("%s%s: %d yd, %d catches, %d visits", item.spot.name or (L("entry") .. " " .. item.spot.entry),
            item.ahead and (" " .. L("(ahead)")) or "", math.floor(item.dist + 0.5), item.spot.n, item.spot.visits or 0))
    end
end
