-- Offline check: Stats.lua (zones, casts, escapes, chat fallback) and Skill.lua (points per catch, skill-ups).
local dir = arg[1]
local now = 1000
GetTime = function() return now end
local handlers, timers, fired, logins = {}, {}, {}, {}
C_Timer = { After = function(_, f) timers[#timers + 1] = f end }
local session
local ns = { Facing = function() return 1.5 end, line = { IsOut = function() return true end, Note = function(kind) fired[#fired + 1] = { "MARK", kind } end },
    LootWindowKind = function() end, ContainerLootNow = function() end, NoteLootSource = function() end, mode = {},
    rod = {}, skill = {}, supply = {}, worth = { Auction = function() end },
    MAIN_HAND = 16, OFF_HAND = 17, IsHidden = function() end,
    On = function(ev, fn) handlers[ev] = handlers[ev] or {}; table.insert(handlers[ev], fn) end,
    Listen = function(ev, fn) local prev = handlers["bus:" .. ev]; handlers["bus:" .. ev] = prev and function(...) prev(...); fn(...) end or fn end,
    OnLogin = function(fn) logins[#logins + 1] = fn end, OnInit = function() end,
    Fire = function(name, ...) fired[#fired + 1] = { name, ... } end,
    data = { ESCAPE_NAMES = { ERR_FISH_ESCAPED = true }, EARLY_NAMES = { ERR_FISH_NOT_HOOKED = true }, ZONE_BASE = { [1434] = 130 }, SUBZONE_BASE = { [1434] = { ["Jaguero Isle"] = 205 } } },
    db = { zoneStats = {}, pace = {}, outcomes = {}, catchPrices = {} }, Whereabouts = function() return 1, "Tanaris" end,
    RunningSession = function() return session end, ItemQuality = function(id) return id == 99 and 0 or 1 end,
    LinkID = function(l) return l and tonumber(l:match("item:(%d+)")) end,
}
UnitName = nil
GetProfessions = function() end -- fishing not learned yet
ERR_FISH_ESCAPED = "Your fish got away."
LOOT_ITEM_SELF = "You receive loot: %s."
for _, f in ipairs({ "Tally", "Stats" }) do assert(loadfile(dir .. "/" .. f .. ".lua"))("PylosFishing", ns) end
assert(loadfile(dir .. "/Skill.lua"))("PylosFishing", ns)
for _, fn in ipairs(logins) do fn() end

-- casts
session = { casts = 0, catches = 0, escapes = 0, junk = 0, items = {} }
handlers.UNIT_SPELLCAST_CHANNEL_START[1]("player")
handlers.UNIT_SPELLCAST_CHANNEL_START[1]("pet")
assert(ns.db.zoneStats["1"].casts == 1 and session.casts == 1, "one cast counted, pet ignored")

-- escapes: by code and by text
GetGameMessageInfo = function(code) return code == 7 and "ERR_FISH_ESCAPED" or nil end
handlers.UI_ERROR_MESSAGE[1](7, "whatever")
handlers.UI_INFO_MESSAGE[1]("Your fish got away.")
handlers.UI_ERROR_MESSAGE[1](8, "Unrelated.")
assert(ns.db.zoneStats["1"].escapes == 2 and session.escapes == 2, "two escapes, unrelated ignored")
assert(fired[#fired][1] == "MARK" and fired[#fired][2] == "escape", "cast marked")

-- a catch from the loot window: junk and "new for this zone"
local loot = { { link = "item:99", qty = 1 } }
GetNumLootItems = function() return #loot end
GetLootSlotLink = function(i) return loot[i].link end
GetLootSlotInfo = function(i) return nil, nil, loot[i].qty end
IsFishingLoot = function() return true end
now = 1100; handlers.LOOT_OPENED[1]()
local z = ns.db.zoneStats["1"]
assert(z.catches == 1 and z.junk == 1 and z.items[99] == 1 and session.catches == 1, "catch recorded as junk")
local ev = fired[#fired]; assert(ev[1] == "CATCH" and ev[2][1].isNew == false, "first catch of a zone is not 'new'")
now = 1105; loot = { { link = "item:5", qty = 2 } }; handlers.LOOT_OPENED[1]()
ev = fired[#fired]; assert(ev[2][1].isNew == true and z.items[5] == 2 and z.catches == 2, "second catch: new item flagged")
now = 1105.5; handlers.LOOT_OPENED[1](); assert(z.catches == 2, "same window within a second counts once")
-- the slots fill up between the reports of one window (two fish at once)
now = 1110; loot = { { link = "item:5", qty = 1 } }; handlers.LOOT_READY[1]()
assert(z.items[5] == 3 and z.catches == 3, "first report: one fish")
now = 1110.1; loot = { { link = "item:5", qty = 1 }, { link = "item:5", qty = 1 } }; handlers.LOOT_OPENED[1]()
assert(z.items[5] == 4 and z.catches == 3, "later report of the same window: the second fish is added, no new catch")
assert(fired[#fired][1] == "CATCH_MORE" and fired[#fired][2][1].qty == 1, "the extra items are announced")
now = 1110.2; handlers.LOOT_OPENED[1](); assert(z.items[5] == 4, "the same report again adds nothing")
if handlers.LOOT_CLOSED then handlers.LOOT_CLOSED[1]() end
-- a fast-loot addon took one slot before the window was read: the chat lines of the window add the missing fish
handlers.UNIT_SPELLCAST_CHANNEL_START[1]("player"); now = 1120; handlers.UNIT_SPELLCAST_CHANNEL_STOP[1]("player")
now = 1121; loot = { { link = "item:8", qty = 1 } }; handlers.LOOT_READY[1]()
local before8 = z.catches
now = 1121.05; handlers.CHAT_MSG_LOOT[1]("You receive loot: |Hitem:8::|h[x]|h.")
assert(z.items[8] == 1, "the first chat line is the slot already counted")
now = 1121.1; handlers.CHAT_MSG_LOOT[1]("You receive loot: |Hitem:8::|h[x]|h.")
assert(z.items[8] == 2 and z.catches == before8, "the second chat line adds the fish the window did not hold, no new catch")
if handlers.LOOT_CLOSED then handlers.LOOT_CLOSED[1]() end
now = 1125
-- no window read, the chat line counts it
IsFishingLoot = nil; loot = {}
now = 1200; handlers.UNIT_SPELLCAST_CHANNEL_START[1]("player"); now = 1210
handlers.UNIT_SPELLCAST_CHANNEL_STOP[1]("player")
now = now + 1; handlers.CHAT_MSG_LOOT[1]("You receive loot: |Hitem:7::|h[x]|h.")
assert(#timers == 1, "line gathered, timer started"); timers[1]()
assert(z.catches == 5 and z.items[7] == 1, "chat fallback recorded the catch")

-- skill: measured points per catch replace the estimate
assert(select(2, ns.skill.CatchesFor(100)) == false and ns.skill.CatchesFor(50) == 1 and ns.skill.CatchesFor(100) == 2)
local rank = 100
GetProfessions = function() return nil, nil, nil, 1 end
GetProfessionInfo = function() return nil, nil, rank, 300, nil, nil, nil, 0 end
logins[#logins]() -- remembers rank 100
handlers["bus:CATCH"]({}) -- catches before it (also before a /reload) are not known
rank = 101; handlers.SKILL_LINES_CHANGED[1]()
assert(select(2, ns.skill.CatchesFor(110)) == false, "the first skill-up after loading is not measured")
handlers["bus:CATCH"]({}); handlers["bus:CATCH"]({}); handlers["bus:CATCH"]({}) -- 3 catches
rank = 103; handlers.SKILL_LINES_CHANGED[1]()
local per, own = ns.skill.CatchesFor(110)
assert(own == true and per == 1.5, "3 catches for 2 points: 1.5 per point, measured")
assert(fired[#fired][1] == "SKILL_UP" and fired[#fired][2] == 103 and fired[#fired][3] == 101, "SKILL_UP fired")
-- the hour of every catch: server clock, computer clock, month; id 0 counts all catches
GetGameTime = function() return 14, 30 end
date = function(fmt) assert(fmt == "*t"); return { hour = 9, month = 3 } end
C_DateAndTime = { GetCurrentCalendarTime = function() return { month = 4 } end }
IsFishingLoot = function() return true end
now = 1300; loot = { { link = "item:5", qty = 1 }, { link = "item:6", qty = 1 } }; handlers.LOOT_OPENED[1](); handlers["bus:CATCH"](fired[#fired][2])
local hrs = ns.db.catchHours
assert(hrs[0].server[14] == 1 and hrs[0].pc[9] == 1 and hrs[0].months[4] == 1, "every catch counted once under id 0")
assert(hrs[5].server[14] == 1 and hrs[6].server[14] == 1 and hrs[5].pc[9] == 1, "each item of the window counted")
GetGameTime, date, C_DateAndTime = nil, nil, nil
IsFishingLoot = function() return true end
now = 1400; loot = { { link = "item:5", qty = 1 } }; handlers.LOOT_OPENED[1](); handlers["bus:CATCH"](fired[#fired][2])
assert(ns.db.catchHours[5].server[14] == 1 and ns.db.catchHours[0].server[14] == 1, "no clock functions: nothing recorded, no error")
GetGameTime = function() return 14, 30 end
C_DateAndTime = { GetCurrentCalendarTime = function() return { month = 4 } end }
-- per zone: casts and fish by server hour, fish by month (Journal "Time of day")
ns.data.IS_FISH = { [5] = true }
ns.NoteBiteCast(); ns.NoteBiteCast()
handlers["bus:CATCH"](fired[#fired][2], { mapID = 1 })
local zb = ns.db.zoneBites[1]
assert(zb.casts[14] == 2 and zb.fish[5][14] == 1 and zb.months[5][4] == 1, "casts and the fish of the zone by hour and month")
assert(zb.fish[6] == nil, "an item that is no fish is not counted")
ns.data.CLAMS = { [6] = true }
handlers["bus:CATCH"]({ { id = 6, qty = 1 } }, { mapID = 1 })
assert(zb.fish[6][14] == 1 and zb.months[6][4] == 1 and zb.casts[14] == 2, "a clam is counted like a fish")
ns.data.CLAMS = nil; zb.fish[6], zb.months[6] = nil, nil
GetGameTime = function() return (function() end)() end -- hidden clock: nothing counted
handlers["bus:CATCH"](fired[#fired][2], { mapID = 1 }); ns.NoteBiteCast()
assert(zb.casts[14] == 2 and zb.fish[5][14] == 1, "no clock: nothing counted")
GetGameTime, C_DateAndTime = nil, nil
-- the cast log counts into zoneBites once, at login
ns.db.zoneBites, ns.db.zoneBitesFromLog = {}, false
ns.db.castLog = { "1|3|10|9|Pond|0|0|1|2||0|catch|5.0|5:1,6:2|1", "1|3|10|9|Pond|0|0|1|2||0|missed|5.0||1",
    (function() local t = {}; for i = 1, 30 do t[i] = "" end; t[2], t[4], t[12], t[14], t[28] = 15, 9, "catch", "5:1", 7; return table.concat(t, "|") end)() }
ns.FillBitesFromLog()
local from = ns.db.zoneBites[9]
assert(from.casts[3] == 2 and from.casts[15] == 1 and from.fish[5][3] == 1 and from.fish[5][15] == 1 and from.fish[6] == nil, "casts and fish of the log lines")
assert(from.months[5][7] == 1 and from.months[5][4] == nil, "the month of the newer lines")
ns.FillBitesFromLog(); assert(from.casts[3] == 2, "only once")
-- the clams came later: one more pass over the log adds them, without counting the casts again
ns.db.zoneBitesClams, ns.data.CLAMS = false, { [6] = true }
ns.FillBitesFromLog()
assert(from.fish[6][3] == 1 and from.casts[3] == 2 and from.fish[5][3] == 1 and ns.db.zoneBitesClams, "clams of the log, casts and fish not twice")
ns.FillBitesFromLog(); assert(from.fish[6][3] == 1, "the clams only once")
ns.data.CLAMS = nil
ns.db.zoneBites = {}; ns.db.castLog = nil

-- the outcome counts
GetSubZoneText = function() return "Jaguero Isle" end
C_Map = { GetPlayerMapPosition = function() return { GetXY = function() return 0.4567, 0.1234 end } end }
local auras = { { spellId = 1249521, name = "Well Fed" }, { spellId = 77, name = "Uncommon Fishing" } }
C_UnitAuras = { GetAuraDataByIndex = function(_, i) return auras[i] end }
ns.worth.Of = function(id) return id == 5 and 100 or 50, "AH" end
local ctx = ns.CastContext()
assert(ctx.map == 1 and ctx.sub == "Jaguero Isle" and #ctx.buffs == 2 and ctx.buffs[2] == 77 and ctx.x == 0.4567 and ctx.facing == 1.5, "context: zone, sub-zone, place, buffs")
local counted = {}; ns.CountCamp = function(_, buffs, caught, items) counted[#counted + 1] = { #buffs, caught, #items } end
handlers["bus:CATCH"]({ { id = 5, qty = 2 }, { id = 6, qty = 1 } }) -- the loot comes before the result
handlers["bus:CAST_RESULT"]("catch", 12.34, ctx)
local at = ns.db.outcomes[1]["Jaguero Isle"][ctx.skill]
assert(at and at[1] == 1 and at[2] == 0, "outcome counted at the skill of the cast start")
handlers["bus:CAST_RESULT"]("recast", 3, ns.CastContext())
handlers["bus:CAST_RESULT"]("cut", 3, ns.CastContext())
local ctx2 = ns.CastContext(); handlers["bus:CAST_RESULT"]("escape", 15, ctx2)
assert(ns.db.outcomes[1]["Jaguero Isle"][ctx2.skill][2] >= 1, "escape counted")
assert(#counted == 0 and not ns.db.catchPrices[5], "counted after a moment")
now = now + 4.9
local late = ns.CastContext(); handlers["bus:CAST_RESULT"]("missed", 2, late)
local lateTimer = table.remove(timers)
now = now + 0.1; timers[#timers]()
assert(#counted == 2 and #late.items == 0, "a cast that just ended waits for its own time")
now = now + 4.9; lateTimer()
assert(#counted == 3, "then it is counted too; a recast and a cast cut off are no result")
assert(counted[1][1] == 2 and counted[1][2] == true and counted[1][3] == 2 and counted[2][2] == false, "buffs, catch, items")
assert(ns.db.catchPrices[5].n == 2 and ns.db.catchPrices[5].sum == 200 and ns.db.catchPrices[6].n == 1 and ns.db.catchPrices[6].sum == 50, "catch price averages: pieces and sum of unit prices")

-- the game object the loot came from
GetLootSourceInfo = function() return "GameObject-0-3726-0-6-180655-0000A5D1B3", 1 end
IsFishingLoot = function() return true end
loot = { { link = "item:5", qty = 1 } }
handlers.LOOT_OPENED[1]()
local src = fired[#fired]
assert(src[1] == "LOOT_SOURCE" and src[2].lootEntry == "180655" and src[2].lootSpawn == "0000A5D1B3", "loot source named: entry and spawn")
handlers["bus:CAST_RESULT"]("catch", 9, src[2]); handlers.PLAYER_LOGOUT[1](); assert(#counted == 4, "at logout nothing waits")
GetLootSourceInfo = function() error("not there") end -- a client without the function result: unknown, no error
now = now + 10; fired = {}; handlers.LOOT_OPENED[1]()
for _, e in ipairs(fired) do assert(e[1] ~= "LOOT_SOURCE", "no source, no signal") end
GetLootSourceInfo, IsFishingLoot = nil, nil

-- a mob broke the cast and died: its loot is no catch
local had = session.catches
GetLootSourceInfo = function() return "Creature-0-1-2-3-4-5", 1 end
now = now + 10
handlers.UNIT_SPELLCAST_CHANNEL_STOP[1]("player"); fired = {}; handlers.LOOT_OPENED[1]()
handlers.CHAT_MSG_LOOT[1]("You receive loot: |Hitem:5|h.")
assert(session.catches == had and #fired == 0, "corpse loot is not counted")
GetLootSourceInfo = nil

-- zone base: a sub-zone with a base of its own wins, otherwise the zone's
GetSubZoneText = function() return "Jaguero Isle" end
assert(ns.skill.ZoneNeeds(1434) == 205, "sub-zone base")
GetSubZoneText = function() return "Booty Bay" end
assert(ns.skill.ZoneNeeds(1434) == 130, "zone base outside the sub-zone")
assert(ns.skill.ZoneNeeds(9999) == nil, "unknown zone")

-- worn gear counted twice up to 1.1.0: the kept casts and their counts are put right, once, the rest stays
local keepDb = ns.db
local function Cast(skill, rank, gear, result) return "1|2|3|1430|Pond|0|0|" .. skill .. "|" .. rank .. "|||" .. result .. "|9|5:1||" .. gear .. "|9|19970" end
ns.db = { castLog = { Cast(443, 300, 35, "escape"), Cast(443, 300, 35, "catch"), Cast(300, 300, 0, "catch"), "old line" },
    outcomes = { [1430] = { Pond = { [443] = { 1, 1, 0, 0 }, [300] = { 1, 0, 0, 0 }, [450] = { 3, 0, 0, 0 } } } } }
ns.FixGearSkill(); ns.FixGearSkill()
local pond = ns.db.outcomes[1430].Pond
assert(pond[443] == nil and pond[408][1] == 1 and pond[408][2] == 1, "moved to the real skill, once")
assert(pond[300][1] == 1 and pond[450][1] == 3, "no gear, or not in the log: untouched")
assert(ns.db.castLog[1] == Cast(408, 300, 35, "escape") and ns.db.castLog[4] == "old line", "the log line too")
ns.db = keepDb
print("stats tests ok")
