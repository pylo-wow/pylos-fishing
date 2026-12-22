-- The long-term records: when which fish bites, how the casts ended, what a catch was worth.
-- The counting itself is in Tally.lua.

local _, fm = ...

--------------------------------------------------------------------
-- The hour of a catch
--------------------------------------------------------------------

-- The hour of every catch, to find out when which fish bites (some only bite by day, by night or in one season) and
-- whether the game goes by the server clock or the computer's: db.catchHours[item id] = { server, pc, months }.
-- Id 0 counts every catch, so the Journal can show the share of a fish among all catches of that hour.
local function Bump(tbl, key) tbl[key] = (tbl[key] or 0) + 1 end

local function NoteHour(caught)
    local hours = fm.db.catchHours
    if not hours then hours = {}; fm.db.catchHours = hours end
    local serverHour = GetGameTime and GetGameTime()
    if fm.IsHidden(serverHour) then serverHour = nil end
    local now = date and date("*t")
    local calendar = C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime and C_DateAndTime.GetCurrentCalendarTime()
    local month = calendar and calendar.month or now and now.month
    local seen = { [0] = true }
    local ids = { 0 }
    for _, c in ipairs(caught) do
        if not seen[c.id] then seen[c.id] = true; ids[#ids + 1] = c.id end
    end
    for _, id in ipairs(ids) do
        local entry = hours[id]
        if not entry then entry = { server = {}, pc = {}, months = {} }; hours[id] = entry end
        if serverHour then Bump(entry.server, serverHour) end
        if now then Bump(entry.pc, now.hour) end
        if month then Bump(entry.months, month) end
    end
end
fm.Listen("CATCH", NoteHour)

-- Per zone: the casts and the fish and clams caught by server hour (and by month), the numbers behind the Journal's
-- "Time of day" block. Small by design: zones times fish times 24 hours, no log.
local function ZoneBites(mapID)
    if not mapID or fm.IsHidden(mapID) then return nil end
    local all = fm.db.zoneBites
    if not all then all = {}; fm.db.zoneBites = all end
    local zb = all[mapID]
    if not zb then zb = { casts = {}, fish = {}, months = {} }; all[mapID] = zb end
    return zb
end

local function ServerHourNow()
    local hour = GetGameTime and GetGameTime()
    if hour == nil or fm.IsHidden(hour) then return nil end
    return hour
end

-- a cast begins (Tally.lua)
function fm.NoteBiteCast()
    local hour = ServerHourNow()
    local zb = hour and ZoneBites((fm.Whereabouts()))
    if zb then Bump(zb.casts, hour) end
end

local function Counted(id) return fm.data.IS_FISH[id] or (fm.data.CLAMS or {})[id] end

-- Once: the casts the cast log already holds (written before the logs were switched off) count into zoneBites, so the
-- Journal block has numbers from the start. A line: time|server hour|minute|mapID|sub-zone|x|y|skill|rank|lure|food|
-- result|seconds|items id:amount,...|...; the server month is field 28 (older lines lack it). `counts`: the items to
-- count; `withCasts`: the casts too (not on the second pass, which only adds the clams).
local function FillFromLog(db, counts, withCasts)
    for _, line in ipairs(db.castLog or {}) do
        local parts, n = {}, 0
        for piece in (line .. "|"):gmatch("([^|]*)|") do n = n + 1; parts[n] = piece end
        local hour, map = tonumber(parts[2]), tonumber(parts[4])
        local zb = hour and hour >= 0 and hour <= 23 and ZoneBites(map)
        if zb then
            if withCasts then Bump(zb.casts, hour) end
            local month = tonumber(parts[28])
            local seen = {}
            for id in (parts[14] or ""):gmatch("(%d+):%d+") do
                id = tonumber(id)
                if counts[id] and not seen[id] then
                    seen[id] = true
                    zb.fish[id] = zb.fish[id] or {}
                    Bump(zb.fish[id], hour)
                    if month and month >= 1 and month <= 12 then
                        zb.months[id] = zb.months[id] or {}
                        Bump(zb.months[id], month)
                    end
                end
            end
        end
    end
end

function fm.FillBitesFromLog()
    local db, data = fm.db, fm.data or {}
    if not db then return end
    if not db.zoneBitesFromLog then db.zoneBitesFromLog = true; FillFromLog(db, data.IS_FISH or {}, true) end
    if not db.zoneBitesClams then db.zoneBitesClams = true; FillFromLog(db, data.CLAMS or {}, false) end -- added later
end
fm.OnLogin(fm.FillBitesFromLog)

fm.Listen("CATCH", function(caught, record)
    local hour = ServerHourNow()
    local zb = hour and record and ZoneBites(record.mapID)
    if not zb then return end
    local calendar = C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime and C_DateAndTime.GetCurrentCalendarTime()
    local month = calendar and calendar.month or (date and date("*t").month)
    local seen = {}
    for _, c in ipairs(caught) do
        if Counted(c.id) and not seen[c.id] then
            seen[c.id] = true
            zb.fish[c.id] = zb.fish[c.id] or {}
            Bump(zb.fish[c.id], hour)
            if month then
                zb.months[c.id] = zb.months[c.id] or {}
                Bump(zb.months[c.id], month)
            end
        end
    end
end)

--------------------------------------------------------------------
-- How the casts ended
--------------------------------------------------------------------

-- db.outcomes[mapID][sub-zone][effective skill] = { catches, escapes, too early, missed }: how many casts ended which way
-- at that skill; from it the base skill of a zone shows (nothing escapes from base + 95 on)
local RESULT_SLOT = { catch = 1, escape = 2, early = 3, missed = 4 }
local lastContext -- the latest cast: a catch that arrives belongs to it
local SETTLE = 5 -- seconds before a finished cast is counted
local waiting = {} -- finished casts that may still get their items (a catch read from the chat comes a moment later)

local function Number(value)
    if type(value) == "number" and not fm.IsHidden(value) then return value end
end

-- The ids of the player's buffs.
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

-- The latest cast's context (Pools.lua asks about it after a catch).
function fm.LastCast() return lastContext end

-- Where the player stands on a map, 0 to 1, or nil.
function fm.MapPosition(mapID)
    if not (mapID and C_Map and C_Map.GetPlayerMapPosition) then return nil end
    local ok, position = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
    if not (ok and position and position.GetXY) then return nil end
    local ok2, px, py = pcall(position.GetXY, position)
    if ok2 then return Number(px), Number(py) end
end

-- What is known when a cast starts; Line.lua keeps it with the cast and hands it back with the result.
function fm.CastContext()
    local mapID = fm.Whereabouts()
    local x, y = fm.MapPosition(mapID)
    local sub = GetSubZoneText and GetSubZoneText()
    if type(sub) ~= "string" or fm.IsHidden(sub) then sub = "" end
    lastContext = { map = Number(mapID), sub = sub, x = x, y = y, facing = fm.Facing(), skill = Number((fm.skill.Total())),
        buffs = Buffs(), items = {} }
    return lastContext
end

-- Running average of the unit price at the time of every catch (Journal).
local function NotePrices(ctx)
    for _, drop in ipairs(ctx.items) do
        local price = Number((fm.worth.Of(drop.id)))
        if price and price > 0 then
            local avg = fm.db.catchPrices[drop.id]
            if not avg then avg = { n = 0, sum = 0 }; fm.db.catchPrices[drop.id] = avg end
            avg.n, avg.sum = avg.n + drop.qty, avg.sum + price * drop.qty
        end
    end
end

-- Only casts that had their time: the pool and late items of a newer one are still to come. `all`: at logout.
local function CountCasts(all)
    while waiting[1] and (all or GetTime() - waiting[1].endedAt >= SETTLE - 1) do
        local ctx = table.remove(waiting, 1)
        NotePrices(ctx)
        if fm.CountSubZone then fm.CountSubZone(ctx.map, ctx.sub, ctx.result, ctx.items) end
        if fm.spots then fm.spots.Count(ctx) end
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

-- Up to 1.1.0 the skill of worn gear counted twice (the game's bonus has it already). Puts the casts right that the log
-- still has, in the log and in db.outcomes; without this a zone showed getaways above its safe skill. Once.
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

fm.Listen("CATCH", function(caught)
    local ctx = lastContext
    if not ctx then return end
    for _, drop in ipairs(caught or {}) do ctx.items[#ctx.items + 1] = { id = drop.id, qty = drop.qty } end
end)

-- more items of the window that was counted already (Tally.lua): they belong to the same cast
fm.Listen("CATCH_MORE", function(extra)
    local ctx = lastContext
    if not ctx then return end
    for _, drop in ipairs(extra) do ctx.items[#ctx.items + 1] = { id = drop.id, qty = drop.qty } end
end)

-- The loot window named what the loot came from: kept with the cast; Pools.lua decides what it means.
function fm.NoteLootSource(guid)
    local ctx = lastContext
    local entry, spawn = guid:match("^GameObject%-%d+%-%d+%-%d+%-%d+%-(%d+)%-(%w+)")
    if not (ctx and entry) then return end
    ctx.lootEntry, ctx.lootSpawn = entry, spawn
    fm.Fire("LOOT_SOURCE", ctx)
end

fm.On("PLAYER_LOGOUT", function() CountCasts(true) end)
