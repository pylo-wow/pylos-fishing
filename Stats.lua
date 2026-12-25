-- The long-term records: how the casts ended, what a catch was worth. Counted in Tally.lua.

local _, fm = ...

fm.OnLogin(function() fm.db.catchHours, fm.db.biteTimes = nil, nil end) -- of versions up to 1.3, read by nothing

---------------- How the casts ended

-- db.outcomes[mapID][sub-zone][effective skill] = { catches, escapes, too early, missed }; nothing escapes from the base skill of a
-- zone + 95 on, so it shows here
local RESULT_SLOT = { catch = 1, escape = 2, early = 3, missed = 4 }
local lastContext -- the latest cast: a catch that arrives belongs to it
local SETTLE = 5 -- seconds before a finished cast is counted
local waiting = {} -- a catch read from the chat comes a moment later

local function Number(value)
    if type(value) == "number" and not fm.IsHidden(value) then return value end
end

local function Buffs()
    local ids, seen = {}, {}
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return ids end
    for index = 1, 60 do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", index, "HELPFUL")
        if not ok or not aura then break end
        local id = Number(aura.spellId)
        if id and not seen[id] then ids[#ids + 1] = id; seen[id] = true end
    end
    return ids
end

function fm.LastCast() return lastContext end

-- 0 to 1, or nil
function fm.MapPosition(mapID)
    if not (mapID and C_Map and C_Map.GetPlayerMapPosition) then return nil end
    local ok, position = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
    if not (ok and position and position.GetXY) then return nil end
    local ok2, px, py = pcall(position.GetXY, position)
    if ok2 then return Number(px), Number(py) end
end

-- kept with the cast by Line.lua, which hands it back with the result
function fm.CastContext()
    local mapID = fm.Whereabouts()
    local x, y = fm.MapPosition(mapID)
    local sub = GetSubZoneText and GetSubZoneText()
    if type(sub) ~= "string" or fm.IsHidden(sub) then sub = "" end
    lastContext = { map = Number(mapID), sub = sub, x = x, y = y, facing = fm.Facing(), skill = Number((fm.skill.Total())),
        buffs = Buffs(), items = {} }
    return lastContext
end

local function NotePrices(ctx)
    local value = 0
    for _, drop in ipairs(ctx.items) do
        local price = Number((fm.worth.Of(drop.id)))
        if price and price > 0 then
            fm.worth.Note(drop.id, drop.qty, price)
            if not fm.boxes.Is(drop.id) then value = value + price * drop.qty end
        end
    end
    fm.worth.NoteCatch(ctx.map, value)
end

-- Only casts that had their time: the pool and late items of a newer one are still to come. `all`: at logout.
local function CountCasts(all)
    while waiting[1] and (all or GetTime() - waiting[1].endedAt >= SETTLE - 1) do
        local ctx = table.remove(waiting, 1)
        NotePrices(ctx)
        if fm.CountSubZone then fm.CountSubZone(ctx.map, ctx.sub, ctx.result, ctx.items) end
        if fm.spots then fm.spots.Count(ctx) end
        if fm.CountPlace then fm.CountPlace(ctx) end
        if fm.CountCamp then fm.CountCamp(ctx.map, ctx.buffs, ctx.result == "catch", ctx.items) end
    end
end

local function Outcome(ctx)
    local slot = RESULT_SLOT[ctx.result]
    if not (slot and ctx.map and ctx.skill) then return end
    local zone = fm.db.outcomes[ctx.map]
    if not zone then zone = {}; fm.db.outcomes[ctx.map] = zone end
    local sub = zone[ctx.sub or ""]
    if not sub then sub = {}; zone[ctx.sub or ""] = sub end
    local at = sub[ctx.skill]
    if not at then at = { 0, 0, 0, 0 }; sub[ctx.skill] = at end
    at[slot] = at[slot] + 1
end

-- Once: up to 1.1.0 the skill of worn gear counted twice. Puts right what the log still has, in it and in db.outcomes.
function fm.FixGearSkill()
    local db = fm.db
    if db.gearSkillFixed or not (db.castLog and db.outcomes) then return end
    db.gearSkillFixed = true
    for i, line in ipairs(db.castLog) do
        local f = {}
        for field in (line .. "|"):gmatch("(.-)|") do f[#f + 1] = field end
        local map, skill, rank, gear = tonumber(f[4]), tonumber(f[8]), tonumber(f[9]), tonumber(f[16])
        if map and skill and rank and gear and gear > 0 and skill >= rank + 2 * gear then
            f[8] = tostring(skill - gear)
            db.castLog[i] = table.concat(f, "|")
            local sub, slot = db.outcomes[map] and db.outcomes[map][f[5]], RESULT_SLOT[f[12]]
            local from = sub and sub[skill]
            if slot and from and (from[slot] or 0) > 0 then
                local to = sub[skill - gear] or { 0, 0, 0, 0 }
                sub[skill - gear] = to
                from[slot], to[slot] = from[slot] - 1, to[slot] + 1
                if from[1] + from[2] + from[3] + from[4] == 0 then sub[skill] = nil end
            end
        end
    end
end
fm.OnLogin(fm.FixGearSkill)

fm.Listen("CAST_RESULT", function(result, seconds, ctx)
    if not ctx or result == "recast" or result == "cut" then return end
    ctx.result, ctx.seconds, ctx.endedAt = result, Number(seconds), GetTime()
    Outcome(ctx)
    waiting[#waiting + 1] = ctx
    C_Timer.After(SETTLE, function() CountCasts() end)
end)

local function AddItems(caught)
    local ctx = lastContext
    if not ctx then return end
    for _, drop in ipairs(caught or {}) do ctx.items[#ctx.items + 1] = { id = drop.id, qty = drop.qty } end
end
fm.Listen("CATCH", AddItems)
fm.Listen("CATCH_MORE", AddItems) -- more items of the window that was counted already (Tally.lua): they belong to the same cast

-- Pools.lua decides what it means
function fm.NoteLootSource(guid)
    local ctx = lastContext
    local entry, spawn = guid:match("^GameObject%-%d+%-%d+%-%d+%-%d+%-(%d+)%-(%w+)")
    if not (ctx and entry) then return end
    ctx.lootEntry, ctx.lootSpawn = entry, spawn
    fm.Fire("LOOT_SOURCE", ctx)
end

fm.On("PLAYER_LOGOUT", function() CountCasts(true) end)
