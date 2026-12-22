-- The long-term records: when which fish bites, one line per cast and per caught item, what was caught under a buff.
-- The counting itself is in Tally.lua.

local _, fm = ...
local L, LF = fm.L, fm.LF
local data = fm.data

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
-- The cast log
--------------------------------------------------------------------

-- Every finished cast with where, when, with how much skill and how it ended, kept for later questions (when does
-- a fish bite, which skill makes a zone safe, where are the good spots). Two stores, both bounded:
--   db.outcomes[mapID][sub-zone][effective skill] = { catches, escapes, too early, missed }: how many casts ended
--     which way at that skill; from it the base skill of a zone shows (nothing escapes from base + 95 on)
--   db.castLog: the last MAX_LOG casts, one line each, fields as in LOG_FORMAT
local MAX_LOG, MAX_SKILL_LOG = 3000, 500
local LOG_FORMAT = "time|server hour|server minute|mapID|sub-zone|x 0-1000|y 0-1000|effective skill|rank|lure item|food bonus|result|seconds|items id:amount,...|buff spell ids|gear skill|lure seconds left|pole item|line seconds|level|character|session|group size|free bag slots|world latency ms|facing x1000 rad|server weekday (1 = Sunday)|server month|server day|server year|client build|value of the catch in copper|game object entry the loot came from|its spawn id|spell target|soft interact name before the cast|soft interact object entry|bobber x 0-1000|bobber y 0-1000 (guess, 15 yards in front; fields from gear skill on are missing in older lines)"
local RESULT_SLOT = { catch = 1, escape = 2, early = 3, missed = 4 }
local MAX_AURAS = 200 -- different buffs kept in db.auraCatches
local lastContext -- the latest cast: a catch that arrives belongs to it
local SETTLE = 5 -- seconds before a finished cast is written
local waiting = {} -- finished casts that may still get their items (a catch read from the chat comes a moment later)

local function Number(value)
    if type(value) == "number" and not fm.IsHidden(value) then return value end
end

local function Text(value)
    if type(value) == "string" and not fm.IsHidden(value) then return (value:gsub("[|\r\n]", " ")) end
end

-- The ids and names of the player's buffs.
local function Buffs()
    local ids, names = {}, {}
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return ids, names end
    for index = 1, 60 do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", index, "HELPFUL")
        if not ok or not aura then break end
        local id = Number(aura.spellId)
        if id and not names[id] then ids[#ids + 1] = id; names[id] = Text(aura.name) or "?" end
    end
    return ids, names
end

-- The first result of a game function as a number: nil when it is missing, fails or the value is hidden.
local function Call(fn, ...)
    if not fn then return nil end
    local ok, value = pcall(fn, ...)
    if ok then return Number(value) end
end

-- 1 or 0 for a yes/no function of the game, nil when it does not exist or errs.
local function Flag(fn, ...)
    if not fn then return nil end
    local ok, value = pcall(fn, ...)
    if not ok or fm.IsHidden(value) then return nil end
    return value and 1 or 0
end

-- Item ids of every equipped slot (1-19), comma separated, empty for a free slot.
local function Equipment()
    local ids = {}
    for slot = 1, 19 do ids[slot] = Call(GetInventoryItemID, "player", slot) or "" end
    return table.concat(ids, ",")
end

-- Players with a name plate in range (the game's own limit, about 40 yards); nil when name plates are not there.
local function NearbyPlayers()
    if not (C_NamePlate and C_NamePlate.GetNamePlates and UnitIsPlayer) then return nil end
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    if not ok or type(plates) ~= "table" then return nil end
    local n = 0
    for _, plate in ipairs(plates) do
        local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
        local isPlayer = unit and pcall(UnitIsPlayer, unit) and UnitIsPlayer(unit)
        if isPlayer and not fm.IsHidden(isPlayer) and not (UnitIsUnit and UnitIsUnit(unit, "player")) then n = n + 1 end
    end
    return n
end

-- Free slots in the normal bags.
local function FreeSlots()
    if not (C_Container and C_Container.GetContainerNumFreeSlots) then return nil end
    local total = 0
    for bag = 0, 4 do total = total + (Call(C_Container.GetContainerNumFreeSlots, bag) or 0) end
    return total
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

-- What the last fishing cast order named: the spell target and the soft interact object at that moment (before
-- the bobber takes the soft slot). GatherLite reads the target the same way for pools. Stored in the log to learn
-- whether Forever fills them.
local sent
fm.On("UNIT_SPELLCAST_SENT", function(unit, target, _, spellID)
    if unit ~= "player" or not Number(spellID) then return end
    local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(spellID)
    if not fm.line.IsFishing(spellID, info and info.name) then return end
    sent = { time = GetTime(), target = Text(target) }
    if UnitGUID then
        local ok, guid = pcall(UnitGUID, "softinteract")
        if ok and type(guid) == "string" and not fm.IsHidden(guid) then
            sent.softEntry = guid:match("^GameObject%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
            sent.softName = UnitName and Text((UnitName("softinteract")))
        end
    end
end)

-- What is known when a cast starts; Line.lua keeps it with the cast and hands it back with the result.
function fm.CastContext()
    local mapID = fm.Whereabouts()
    local skill, rank = fm.skill.Total()
    local x, y = fm.MapPosition(mapID)
    local order = sent and GetTime() - sent.time < 15 and sent or {}
    local serverHour, serverMinute
    if GetGameTime then serverHour, serverMinute = Number((GetGameTime())), Number(select(2, GetGameTime())) end
    local _, food = nil, nil
    if fm.supply then _, food = fm.supply.FoodTimer() end
    local buffs, buffNames = Buffs()
    local calendar = C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime and C_DateAndTime.GetCurrentCalendarTime() or {}
    local session = fm.RunningSession and fm.RunningSession()
    local latency
    if GetNetStats then latency = Number(select(4, GetNetStats())) end
    local name = UnitName and Text((UnitName("player"))) or nil
    local realm = GetRealmName and Text(GetRealmName()) or nil
    lastContext = {
        gear = Number(fm.rod.bonus), lureLeft = Number(fm.supply.lureSeconds), pole = Call(GetInventoryItemID, "player", 16),
        level = Call(UnitLevel, "player"), char = name and (realm and realm ~= "" and (name .. "-" .. realm) or name) or nil,
        session = session and Number(session.id) or nil, group = Call(GetNumGroupMembers), free = FreeSlots(),
        latency = latency, facing = Call(GetPlayerFacing), weekday = Number(calendar.weekday), month = Number(calendar.month),
        monthDay = Number(calendar.monthDay), year = Number(calendar.year),
        build = GetBuildInfo and Number(tonumber((select(2, GetBuildInfo())))) or nil,
        -- more state for the catch log
        swimming = Flag(IsSwimming), mounted = Flag(IsMounted), indoors = Flag(IsIndoors), flying = Flag(IsFlying),
        speed = Call(function() return (GetUnitSpeed("player")) end),
        class = UnitClass and Text((select(2, UnitClass("player")))) or nil, race = UnitRace and Text((select(2, UnitRace("player")))) or nil,
        faction = UnitFactionGroup and Text((UnitFactionGroup("player"))) or nil,
        equipment = Equipment(), nearby = NearbyPlayers(),
        zoneText = GetZoneText and Text(GetZoneText()) or nil, miniZone = GetMinimapZoneText and Text(GetMinimapZoneText()) or nil,
        time = time and time() or nil, hour = serverHour, minute = serverMinute,
        map = Number(mapID), sub = GetSubZoneText and Text(GetSubZoneText()) or "",
        x = x, y = y, skill = Number(skill), rank = Number(rank),
        lure = fm.supply.lureSeconds and fm.supply.lureID or nil, food = Number(food), items = {},
        buffs = buffs, buffNames = buffNames, target = order.target, softName = order.softName, softEntry = order.softEntry,
    }
    if fm.LandingPoint then lastContext.bobberX, lastContext.bobberY = fm.LandingPoint(mapID, x, y, lastContext.facing) end
    return lastContext
end

local function Scaled(value) return value and tostring(math.floor(value * 1000 + 0.5)) or "" end

local function Line(ctx)
    local items = {}
    for _, drop in ipairs(ctx.items) do items[#items + 1] = drop.id .. ":" .. drop.qty end
    return table.concat({ ctx.time or "", ctx.hour or "", ctx.minute or "", ctx.map or "", ctx.sub or "", Scaled(ctx.x), Scaled(ctx.y),
        ctx.skill or "", ctx.rank or "", ctx.lure or "", ctx.food or "", ctx.result or "",
        ctx.seconds and ("%.1f"):format(ctx.seconds) or "", table.concat(items, ","), table.concat(ctx.buffs or {}, ","),
        ctx.gear or "", ctx.lureLeft and math.floor(ctx.lureLeft) or "", ctx.pole or "", ctx.duration and ("%.1f"):format(ctx.duration) or "",
        ctx.level or "", ctx.char or "", ctx.session or "", ctx.group or "", ctx.free or "", ctx.latency or "", Scaled(ctx.facing),
        ctx.weekday or "", ctx.month or "", ctx.monthDay or "", ctx.year or "", ctx.build or "", ctx.value or "",
        ctx.lootEntry or "", ctx.lootSpawn or "", ctx.target or "", ctx.softName or "", ctx.softEntry or "",
        Scaled(ctx.bobberX), Scaled(ctx.bobberY) }, "|")
end

-- db.catchLog: one line per item of a catch, to be read later (heat map of where which fish bites, when, at what
-- gear and state). The bobber position is a guess, 15 yards in front of the player (Pools.lua).
local MAX_CATCH_LOG = 20000
local CATCH_FORMAT = "time|server hour|server minute|weekday|month|day|year|mapID|zone|sub-zone|minimap zone|bobber x 0-1000|bobber y 0-1000|player x 0-1000|player y 0-1000|facing x1000 rad|item id|amount|quality|unit price used (copper)|price from (AH or vendor)|auction price|vendor price|seconds to bite|channel seconds|effective skill|rank|gear skill|pole|equipped item ids slots 1-19|lure|lure seconds left|food bonus|buff spell ids|level|character|class|race|faction|session|group size|players with a name plate nearby|free slots|latency ms|swimming|mounted|indoors|flying|speed|loot entry|loot spawn|in pool (1 yes, empty unknown: the loot source says bobber for pools too)|items in this catch|catch value (copper)|pool name from the hover (Pools.lua)|client build"
local function CatchLines(ctx)
    local lines = {}
    local bx, by = ctx.bobberX, ctx.bobberY -- CastContext worked it out
    local pool = ""
    if ctx.hoverPool or (ctx.lootEntry and tostring(ctx.lootEntry) ~= tostring(data.BOBBER_ENTRY)) then pool = 1 end
    for _, drop in ipairs(ctx.items) do
        lines[#lines + 1] = table.concat({ ctx.time or "", ctx.hour or "", ctx.minute or "", ctx.weekday or "", ctx.month or "",
            ctx.monthDay or "", ctx.year or "", ctx.map or "", ctx.zoneText or "", ctx.sub or "", ctx.miniZone or "",
            Scaled(bx), Scaled(by), Scaled(ctx.x), Scaled(ctx.y), Scaled(ctx.facing), drop.id, drop.qty,
            fm.ItemQuality and fm.ItemQuality(drop.id) or "", drop.price and math.floor(drop.price) or "", drop.source or "", drop.auction or "", drop.vendor or "",
            ctx.seconds and ("%.1f"):format(ctx.seconds) or "", ctx.duration and ("%.1f"):format(ctx.duration) or "",
            ctx.skill or "", ctx.rank or "", ctx.gear or "", ctx.pole or "", ctx.equipment or "",
            ctx.lure or "", ctx.lureLeft and math.floor(ctx.lureLeft) or "", ctx.food or "",
            table.concat(ctx.buffs or {}, ","), ctx.level or "", ctx.char or "", ctx.class or "", ctx.race or "",
            ctx.faction or "", ctx.session or "", ctx.group or "", ctx.nearby or "", ctx.free or "", ctx.latency or "", ctx.swimming or "",
            ctx.mounted or "", ctx.indoors or "", ctx.flying or "", ctx.speed and math.floor(ctx.speed * 100) or "",
            ctx.lootEntry or "", ctx.lootSpawn or "", pool, #ctx.items, ctx.value or "", ctx.hoverPool or "", ctx.build or "" }, "|")
    end
    return lines
end

-- Over the cap the oldest tenth goes at once: one shift of the list now and then instead of one per line (a full
-- catch log shifted 20000 lines for every item caught).
local function Append(list, line, cap)
    list[#list + 1] = line
    local n = #list
    if n <= cap then return end
    local drop = n - math.floor(cap * 0.9)
    for i = 1, n - drop do list[i] = list[i + drop] end
    for i = n - drop + 1, n do list[i] = nil end
end

-- Names and quality of what was caught (so the ids in the logs can be read) and the price now and then.
local PRICE_NUMBERS, PRICE_EVERY = 60, 20 * 3600
local function RememberItems(ctx)
    local db = fm.db
    local value = 0
    for _, drop in ipairs(ctx.items) do
        local id = drop.id
        local known = db.itemInfo and db.itemInfo[id]
        if db.itemInfo and not (known and known[1]) and fm.GetItemInfo then
            local ok, name, _, quality, _, _, _, _, _, _, _, vendor = pcall(fm.GetItemInfo, id)
            name = ok and Text(name) or nil
            if name then db.itemInfo[id] = { name, Number(quality), Number(vendor) } end
        end
        local price, source
        if fm.worth then price, source = fm.worth.Of(id); price = Number(price) end
        drop.price, drop.source = price, source -- for the catch log
        drop.auction = fm.worth and Number((fm.worth.Auction(id)))
        drop.vendor = fm.VendorPrice and Number(fm.VendorPrice(id))
        if price then
            value = value + price * drop.qty
            -- running average of the unit price at the time of every catch (Journal)
            if price > 0 and db.catchPrices then
                local avg = db.catchPrices[id]
                if not avg then avg = { n = 0, sum = 0 }; db.catchPrices[id] = avg end
                avg.n, avg.sum = avg.n + drop.qty, avg.sum + price * drop.qty
            end
            local log = db.priceLog and db.priceLog[id]
            if db.priceLog and ctx.time and (not log or #log < 2 or ctx.time - log[#log - 1] >= PRICE_EVERY) then
                if not log then log = {}; db.priceLog[id] = log end
                log[#log + 1], log[#log + 2] = ctx.time, price
                while #log > PRICE_NUMBERS do table.remove(log, 1); table.remove(log, 1) end
            end
        end
    end
    ctx.value = ctx.result == "catch" and #ctx.items > 0 and math.floor(value) or nil
end

-- What was caught while each buff was on: casts and catches with the buff, and the items.
local function CountBuffs(ctx)
    local stats = fm.db.auraCatches
    if not stats then return end
    for _, id in ipairs(ctx.buffs or {}) do
        local entry = stats[id]
        if not entry then
            local known = 0
            for _ in pairs(stats) do known = known + 1 end
            if known < MAX_AURAS then entry = { name = ctx.buffNames[id], casts = 0, catches = 0, items = {} }; stats[id] = entry end
        end
        if entry then
            entry.casts = entry.casts + 1
            if ctx.result == "catch" then entry.catches = entry.catches + 1 end
            for _, drop in ipairs(ctx.items) do entry.items[drop.id] = (entry.items[drop.id] or 0) + drop.qty end
        end
    end
end

-- Only casts that had their time: the pool and late items of a newer one are still to come. `all`: at logout.
local function FlushLog(all)
    local db = fm.db
    while waiting[1] and (all or GetTime() - waiting[1].endedAt >= SETTLE - 1) do
        local ctx = table.remove(waiting, 1)
        RememberItems(ctx)
        if fm.Collecting() then
            db.castLogFormat = LOG_FORMAT
            Append(db.castLog, Line(ctx), MAX_LOG)
        end
        if ctx.result == "catch" and db.catchLog and fm.Collecting() then
            db.catchLogFormat = CATCH_FORMAT
            for _, line in ipairs(CatchLines(ctx)) do Append(db.catchLog, line, MAX_CATCH_LOG) end
        end
        CountBuffs(ctx)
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
    if not ctx or result == "recast" or result == "cut" or not (fm.db.castLog and fm.db.outcomes) then return end
    ctx.result, ctx.seconds, ctx.endedAt = result, Number(seconds), GetTime()
    Outcome(ctx)
    waiting[#waiting + 1] = ctx
    C_Timer.After(SETTLE, function() FlushLog() end)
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

fm.Listen("SKILL_UP", function(rank, old)
    if not fm.db.skillLog then return end
    local mapID = fm.Whereabouts()
    Append(fm.db.skillLog, table.concat({ time and time() or "", Number(mapID) or "", GetSubZoneText and Text(GetSubZoneText()) or "",
        Number(rank) or "", Number(old) or "" }, "|"), MAX_SKILL_LOG)
end)

fm.On("PLAYER_LOGOUT", function() FlushLog(true) end)

-- /pf log: what is recorded, and what was caught while each buff was on.
function fm.PrintLogSummary()
    local db = fm.db
    fm.Print(LF("catch log: %d of %d items kept.", #(db.catchLog or {}), MAX_CATCH_LOG))
    fm.Print(LF("cast log: %d of %d casts kept, %d skill-ups, %d zones with outcome counts. Read it from the saved variables file.",
        #db.castLog, MAX_LOG, #db.skillLog, (function() local n = 0 for _ in pairs(db.outcomes) do n = n + 1 end return n end)()))
    local list = {}
    for id, entry in pairs(db.auraCatches) do list[#list + 1] = { id = id, entry = entry } end
    table.sort(list, function(a, b)
        if a.entry.casts ~= b.entry.casts then return a.entry.casts > b.entry.casts end
        return a.id < b.id
    end)
    for i = 1, math.min(10, #list) do
        local entry = list[i].entry
        local items = {}
        for id, amount in pairs(entry.items) do items[#items + 1] = { id = id, amount = amount } end
        table.sort(items, function(a, b) if a.amount ~= b.amount then return a.amount > b.amount end return a.id < b.id end)
        local top = {}
        for k = 1, math.min(3, #items) do top[k] = ("%s x%d"):format(fm.ItemName(items[k].id) or ("#" .. items[k].id), items[k].amount) end
        fm.Print(LF("%s: %d casts, %d catches%s", entry.name or ("#" .. list[i].id), entry.casts, entry.catches,
            #top > 0 and (" - " .. table.concat(top, ", ")) or ""))
    end
end

