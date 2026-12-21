-- Offline check: Journal.lua (archiving sessions, averages, the docked window) and the hooks in Session.lua
local dir = arg[1]
local Frame = dofile(dir .. "/tests/frame_stub.lua")()
local now, wall, combat = 1000, 5000, false
GetTime = function() return now end
time = function() return wall end
date = function() return "09.12 14:00" end
InCombatLockdown = function() return combat end
GameTooltip = Frame("tip")
local map, mapName = 100, "Tanaris"
local handlers, ticks, inits = {}, {}, {}
local ns = { boxes = {},
    line = { IsOut = function() return true end }, mode = { on = false },
    worth = { Spend = function() end, Spent = function() return 0 end, Session = function(s) return s.value or 0 end, Sum = function(items) local t = 0 for _, n in pairs(items) do t = t + n end return t end },
    char = {}, db = { journal = {}, sessionGapMin = 15 },
    Whereabouts = function() return map, mapName end,
    On = function(ev, fn) handlers[ev] = fn end,
    OnTick = function(fn) ticks[#ticks + 1] = fn end,
    OnInit = function(fn) inits[#inits + 1] = fn end,
    Redraw = function() end, 
    SkillsBackground = function() end, StretchArt = function() end, ShortMoney = function(c) return c .. "c" end,
    Duration = function(sec) return math.floor(sec) .. "s" end,
    Listen = function() end, data = { FISH = { 10, 99 }, IS_FISH = { [10] = true, [99] = true } },
    ItemName = function(id) return "item" .. id end, ItemIcon = function(id) return "icon" .. id end, ItemCount = function() return 3 end,
}
assert(loadfile(dir .. "/Locale.lua"))("PylosFishing", ns)
assert(loadfile(dir .. "/Session.lua"))("PylosFishing", ns)
assert(loadfile(dir .. "/Cards.lua"))("PylosFishing", ns)
assert(loadfile(dir .. "/Flyout.lua"))("PylosFishing", ns)
assert(loadfile(dir .. "/Journal.lua"))("PylosFishing", ns)
local db = ns.db

-- sessions go into the journal when they end; an empty one does not
ns.mode.on = true; ns.NewSession()
local s = ns.session
assert(s.zone == "Tanaris" and s.mapID == 100, "session knows its zone name")
ns.NewSession()
assert(#db.journal == 0, "nothing cast or caught: not worth a line")
s = ns.session
s.casts, s.catches, s.value, s.items = 10, 4, 400, { [1] = 3 }
s.elapsed, s.segSince = 600, nil -- as if 600 s of casts had been measured
ns.NewSession() -- "new session": the old one is saved
assert(#db.journal == 1, "saved")
local e = db.journal[1]
assert(e.zone == "Tanaris" and e.seconds == 600 and e.casts == 10 and e.catches == 4 and e.value == 400 and e.items[1] == 3, "numbers kept")
s = ns.session
s.casts, s.catches, s.value, s.items = 20, 8, 1200, {}
s.elapsed, s.segSince = 1200, nil -- 1200 s of casts measured
mapName, map = "Feralas", 200
ns.StopClock(); ns.StopReal(); wall = wall + 31 * 60
assert(ns.ExpireSession() and ns.session == nil and #db.journal == 2, "expired by a long pause: saved")
assert(db.journal[2].zone == "Tanaris" and db.journal[2].seconds == 1200, "zone of the start, not of the end")

-- averages: per hour of session time
local t = ns.JournalTotals()
assert(t.n == 2 and t.seconds == 1800 and t.value == 1600 and math.abs(t.goldPerHour - 3200) < 1e-6, "total gold per hour: 1600 in 1800 s")
assert(math.abs(t.catchesPerHour - 24) < 1e-6 and t.avgSeconds == 900 and t.avgValue == 800, "catches per hour, averages per session")
assert(ns.JournalTotals(100).n == 2 and ns.JournalTotals(999).n == 0, "per zone")
local per, secs = ns.JournalRate(100)
assert(per == 3200 and secs == 1800, "rate of a zone")
assert(ns.JournalRate(999) == nil, "no time: no rate")
db.journal[1].seconds, db.journal[2].seconds = 100, 100
assert(ns.JournalRate(100) == nil, "under 5 minutes: no rate yet")

-- the running session counts in the averages and tops the list
ns.NewSession(); ns.session.casts, ns.session.catches, ns.session.value = 5, 2, 100
now = now + 400
assert(ns.JournalTotals(200).n == 1 and ns.JournalTotals().n == 3, "running session counts for its zone and for all")

-- two zones in one session: one line each, the walk belongs to the zone it led to
do
    local keep, running = db.journal, ns.session
    db.journal, ns.session = {}, nil
    map, mapName = 100, "Tanaris"; ns.mode.on = true; ns.NewSession()
    local z = ns.session
    z.casts, z.catches, z.value, z.items = 10, 4, 400, { [1] = 3 }
    z.boxItems = { [7] = 2 }
    z.elapsed, z.segSince = 250, nil; z.segSince, z.segKind = now, "gap" -- 250 s of fishing, then the last cast ended
    now = now + 300; z.realAtCast, z.fishAtCast = ns.RealSeconds(z), 250
    now = now + 100; ns.ClosePart(z) -- the gap since the last cast (8 s) is not part of the first zone
    z.mapID, z.zone = 200, "Feralas"
    z.casts, z.catches, z.value, z.items = 15, 6, 700, { [1] = 3, [2] = 2 }
    z.boxItems = { [7] = 5, [8] = 1 }
    now = now + 200
    assert(ns.JournalTotals(100).value == 400 and ns.JournalTotals(200).value == 300, "running: split by zone")
    z.value = 300 -- prices fell: the whole session is now worth less than the closed part was
    assert(ns.JournalTotals(200).value == 0, "the part is worth nothing, not less")
    z.value = 700
    ns.NewSession()
    local a, b = db.journal[1], db.journal[2]
    assert(#db.journal == 2 and a.zone == "Tanaris" and a.real == 300 and a.seconds == 250 and a.casts == 10 and a.items[1] == 3, "first zone")
    assert(a.boxItems[7] == 2 and b.boxItems[7] == 3 and b.boxItems[8] == 1, "what came out of containers is split by zone too")
    assert(b.zone == "Feralas" and b.real == 300 and b.casts == 5 and b.value == 300 and b.items[1] == nil and b.items[2] == 2,
        "second zone, with the walk there")
    db.journal, ns.session = keep, running
    map, mapName = 200, "Feralas"
end

-- a session just begun does not replace the rate of the history
do
    local keep, running = db.journal, ns.session
    db.journal = { { mapID = 300, seconds = 3600, casts = 1, catches = 1, value = 3600 } }
    ns.session = { mapID = 300, casts = 1, catches = 1, items = {}, value = 500, elapsed = 0, real = 90 }
    assert(ns.JournalTotals(300).goldPerHour == 4100, "90 s of real time: still the fishing-time rate")
    db.journal, ns.session = keep, running
end

-- a session from before the zone name was stored: the name comes from its map id
C_Map = { GetMapInfo = function(id) return { name = "Zone" .. id } end }
local before = #db.journal
ns.ArchiveSession({ id = 1, mapID = 77, casts = 1, catches = 0, items = {}, elapsed = 1 })
assert(db.journal[#db.journal].zone == "Zone77", "zone name from the map id")
C_Map = nil

-- the cap on saved sessions
for i = 1, 600 do ns.ArchiveSession({ id = i, casts = 1, catches = 0, items = {}, elapsed = 1 }) end
assert(#db.journal == 500, "oldest sessions dropped: " .. #db.journal)

-- the window: docked right of the fish window, left when there is no room; as wide as it
local panel = Frame("PylosFishingPanel")
panel.shown = true
local rightEdge, k = 400, 1
panel.GetRight = function() return rightEdge end
panel.GetWidth = function() return 300 end
panel.GetHeight = function() return 500 end
panel.GetEffectiveScale = function() return k end
UIParent.GetEffectiveScale = function() return 1 end
UIParent.GetWidth = function() return 1920 end
UIParent.GetHeight = function() return 1080 end
ns.PanelFrame = function() return panel end
ns.ToggleJournal()
local j = frame_PylosFishingJournal
assert(j and j.shown, "opens")
assert(ns.db.journalView == "collection", "it opens on the collection")
ns.db.journalView = "zones" -- the tests below start with the zones
local pts = {}
j.GetParent = function() return panel end
j.SetPoint = function(_, p, rel, rp) pts[#pts + 1] = p .. ">" .. rp end
j.ClearAllPoints = function() pts = {} end
ns.DockJournal()
assert(pts[1] == "TOPLEFT>TOPRIGHT" and #pts == 1, "room on the right: docked right, top fixed")
-- the left side first, with the tabs outside; the right side only without room on the left
rightEdge = 400
panel.GetLeft = function() return 600 end
ns.DockJournal()
assert(pts[1] == "TOPRIGHT>TOPLEFT" and j.side == "left", "room on the left: docked left first, tabs left")
panel.GetLeft = function() return 100 end
ns.DockJournal()
assert(pts[1] == "TOPLEFT>TOPRIGHT" and j.side == "right", "no room on the left: docked right, tabs right")
panel.GetLeft = function() return nil end
rightEdge = 1800
ns.DockJournal()
assert(pts[1] == "TOPRIGHT>TOPLEFT", "no room anywhere: left")
combat = true; pts = {}; ns.DockJournal(); assert(#pts == 0, "not in combat")
combat = false
-- filling the list: one line per session, the running one in green, lines as many as fit; the wheel scrolls
j.scripts.OnShow()
local function Count(pattern)
    local n = 0
    for _, fr in ipairs(ALL_FRAMES) do
        if type(fr.text) == "string" and fr.text:find(pattern) then n = n + 1 end
    end
    return n
end
local list = j.panes[1]
local running = ns.session
db.zoneStats = db.zoneStats or {}
for i = 1, 40 do db.zoneStats[tostring(i)] = { name = "Z" .. i, mapID = 100 + i, casts = i, catches = 1, items = {} } end
j.scripts.OnShow()
assert(list.count > list.fit and list.fit >= 10, "more zones than fit")
list.scripts.OnMouseWheel(list, -1); assert(list.offset == 3, "the wheel scrolls")
list.scripts.OnMouseWheel(list, 1); assert(list.offset == 0, "and back")
-- height: always the same fixed 500 (as the options window), less on a small screen
local height
j.SetHeight = function(_, h) height = h end
j.scripts.OnShow()
assert(height == 500, "many sessions: fixed height")
ns.session = nil
local keep = db.journal[#db.journal]
db.journal = { keep }
db.zoneStats = {}
j.scripts.OnShow()
assert(height == 500, "one session: same height: " .. height)
db.journal = {}
j.scripts.OnShow()
assert(height == 500, "empty: same height")
for i = 1, 30 do db.zoneStats[tostring(i)] = { name = "Z" .. i, mapID = 100 + i, casts = i, catches = 1, items = {} } end
panel.GetHeight = function() return 150 end
panel.scripts.OnSizeChanged() -- the fish window got smaller
assert(height == 500, "a short fish window: same height: " .. height)
assert(list.fit < 30 and list.count > 30, "the rest scrolls")
UIParent.GetHeight = function() return 500 end
panel.scripts.OnSizeChanged()
assert(ns.SideHeight(panel) == 450, "small screen: 90% of it")
UIParent.GetHeight = function() return 1080 end
-- the tabs: zones, collection, pools
panel.GetHeight = function() return 500 end
db.journal = {}
ns.session = nil
local function Entry(zone, map, seconds, items) return { id = 1, date = "01.01 10:00", zone = zone, mapID = map, seconds = seconds, casts = 10, catches = 5, escapes = 0, junk = 0, value = 100, items = items } end
db.journal = { Entry("Tanaris", 1, 3600, { [10] = 30, [11] = 6 }), Entry("Feralas", 2, 1800, { [10] = 30 }), Entry("Tanaris", 1, 3600, { [10] = 10 }) }
local zones = ns.JournalZones()
assert(#zones == 2 and zones[1].name == "Tanaris" and zones[1].n == 2 and zones[1].seconds == 7200, "zones: one entry each, longest fished first")
db.journal = { Entry("Tanaris", 1, 3600, { [10] = 30 }) }
ns.CountItemUse(500, "Lure"); ns.CountItemUse(500, "Lure"); ns.CountItemUse(600, "Container")
assert(db.itemUses[500].n == 2 and db.itemUses[500].kind == "Lure" and db.itemUses[600].n == 1, "used items are counted")
-- when a fish was caught
db.catchHours = { [0] = { server = { [2] = 8, [14] = 2 }, pc = { [3] = 10 }, months = { [4] = 10 } },
    [10] = { server = { [2] = 4 }, pc = { [3] = 4 }, months = { [4] = 4 } } }
local when = ns.CatchTimes(10)
assert(#when.hours == 24 and when.hours[3].n == 4 and when.hours[3].total == 8 and when.hours[15].n == 0, "per server hour: of it and of all")
assert(not when.months, "one month only: no month chart")
db.catchHours[0].months[5] = 2
assert(ns.CatchTimes(10).months[4].n == 4 and ns.CatchTimes(10).months[5].total == 2, "two months: a chart of them")
db.catchHours[0].months[5] = nil
assert(ns.CatchTimes(99) == nil, "a fish without records")
-- a container: what was in it and how likely
db.containerHits = { [11] = { opens = 4, [500] = 3, [501] = 1 } }
db.boxContents = { [11] = { opened = 6, [500] = 9, [501] = 1, [502] = 3 } }
ns.boxes.Is = function(id) return id == 11 end
local inside = ns.ContainerContents(11)
assert(inside.opens == 4 and #inside.list == 3, "three items seen in it")
assert(inside.list[1].id == 500 and inside.list[1].text:find("^75%%, about 1.5 each time"), "likeliest first: 3 of 4 openings, avg 1.5 per old opening: " .. inside.list[1].text)
assert(inside.list[2].id == 501 and inside.list[2].text == "25%", "chance only")
assert(inside.list[3].id == 502 and inside.list[3].text:find("per opening"), "from before the chances were counted: average only")
local function Tab(name)
    local n = 0
    for _, fr in ipairs(ALL_FRAMES) do if fr.scripts.OnClick and fr.key == name then return fr end end
end
ns.extra = { NEEDED = 40, TASTY = 19807, MACE = 19808,
    RARE = {},
    Rares = function() return { { fish = 19803, reward = 19969, caught = 2, bag = 0, done = true }, { fish = 19805, reward = 19972, caught = 0, bag = 1, done = false } } end,
    Weeks = function() return { { day = "2026-12-20", time = 1797771550, fish = 52, at40 = 1500, won = true, wonAt = 1800, started = 100, rares = { [19803] = 2 }, mace = 1, bought = { [19979] = 1 } },
        { day = "2026-12-13", time = 1797166750, fish = 12, rares = {}, mace = 0 },
        { day = "2026-12-06", time = 1796562000, fish = 0, rares = { [19803] = 1 }, mace = 0 } } end,
    Base = function(w) return w.started end,
    Spans = function(w) if not w.at40 then return nil, nil end return w.at40 - w.started, w.wonAt - w.started end }
for _, view in ipairs({ "zones", "collection", "pools", "extravaganza" }) do
    assert(Tab(view), "tab " .. view)
    Tab(view).scripts.OnClick()
    assert(db.journalView == view, "tab sets the view")
end
db.catchPrices = { [10] = { n = 2, sum = 300 }, [11] = { n = 1, sum = 500 } }
-- pools tab: catches, zones, learned loot with share
ns.IsPoolName = function(n) return n:find("Wreckage") ~= nil end
db.poolSpots = { [1] = { { name = "Fishing Bobber", n = 9, entry = "x" }, { name = "Floating Wreckage", n = 4, visits = 2, entry = "x" }, { name = "Floating Wreckage", n = 2, entry = "x" } }, [2] = { { name = "Floating Wreckage", n = 1, entry = "x" } } }
db.poolLoot = { ["Floating Wreckage"] = { [10] = 3, [11] = 1 } }
db.poolQty = { ["Floating Wreckage"] = { [10] = 9 } }
db.poolStats = { ["Floating Wreckage"] = { n = 10, secs = 3600, value = 3000 }, ["~open"] = { n = 20, secs = 3600, value = 1000 } }
local pl = ns.JournalPools()
assert(pl[1].perPool == 2 and pl[1].perHour == 10 and pl[1].goldPerHour == 3000 and pl.open.perHour == 20, "pool: catches per pool, per hour, open water")
assert(#pl == 1 and pl[1].catches == 7, "pool: the spots of one pool added up")
assert(pl[1].loot[1].amount == 9 and pl[1].loot[2].amount == 1, "pool: amount of items, one per catch without data")
assert(pl[1].loot[1].id == 10 and pl[1].loot[1].n == 3 and math.floor(pl[1].loot[1].pct) == 75, "pool: loot count and share")
-- every tab draws; a click on a line opens it
local function Plain(text) return (text:gsub("|T.-|t ", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function Shown(pattern)
    for _, pane in ipairs(j.panes) do
        for _, row in ipairs(pane.rows) do
            if row.shown then
                if row.name and row.name.shown and Plain(row.name.text):find(pattern) then return row end
                for _, cell in ipairs(row.cells or {}) do if cell.shown and Plain(cell.text):find(pattern) then return row end end
                if row.value and row.value.shown and Plain(row.value.text):find(pattern) then return row end
                if row.bar and row.bar.shown and Plain(row.bar.text):find(pattern) then return row end
            end
        end
    end
end
local function Click(pattern)
    local row = assert(Shown(pattern), "no line " .. pattern)
    row.scripts.OnClick(row)
end
db.journal = { Entry("Tanaris", 1, 3600, { [10] = 30, [11] = 6 }) }
db.zoneStats = { ["1"] = { name = "Tanaris", mapID = 1, casts = 20, catches = 10, escapes = 2, junk = 0, items = { [10] = 8, [11] = 2 } } }
ns.SECRETQ = {}; ns.IsHidden = function(v) return v == ns.SECRETQ end
ns.ItemQuality = function(id) if id == 12 then return 0 end if id == 14 then return ns.SECRETQ end return 1 end
db.subFishing, db.campFishing = {}, {}
db.castLog = { "1|10|24|1|Port|1|1|378|300||18|catch|20|10:2|2580,1280341", "2|10|24|1|Port|1|1|378|300||18|escape|9||1280341,1280342",
    "3|10|24|1|Port|1|1|378|300||18|catch|9|11:1|2580" }
for _, line in ipairs(db.castLog) do -- the counts the cast log lines stand for, as Stats.lua adds them cast by cast
    local f = {}
    for field in (line .. "|"):gmatch("([^|]*)|") do f[#f + 1] = field end
    local buffs, items = {}, {}
    for id in (f[15] or ""):gmatch("%d+") do buffs[#buffs + 1] = tonumber(id) end
    for id, qty in (f[14] or ""):gmatch("(%d+):(%d+)") do items[#items + 1] = { id = tonumber(id), qty = tonumber(qty) } end
    ns.CountCamp(tonumber(f[4]), buffs, f[12] == "catch", items)
    ns.CountSubZone(tonumber(f[4]), f[5], f[12], items)
end

do
    local keep, catches = db.journal, db.zoneStats
    db.journal = { Entry("Rich", 1, 3600, {}), Entry("Poor", 2, 3600, {}) }
    db.journal[1].value = 400
    db.zoneStats = { ["1"] = { name = "Rich", mapID = 1, casts = 10, catches = 1, items = {} }, ["2"] = { name = "Poor", mapID = 2, casts = 10, catches = 9, items = {} } }
    local filled = {}
    Tab("zones").scripts.OnClick()
    for _, row in ipairs(list.rows) do if row.bar then row.bar.SetFillWidth = function(_, w) filled[row.name.text] = w end end end
    Tab("zones").scripts.OnClick()
    assert(filled.Rich and math.abs(filled.Poor / filled.Rich - 0.25) < 1e-6, "zones: the bar is gold per hour, not the catch rate")
    db.journal, db.zoneStats = keep, catches
    for _, row in ipairs(list.rows) do if row.bar then row.bar.SetFillWidth = nil end end
end

Tab("zones").scripts.OnClick()
assert(Shown("Tanaris") and not Shown("item10") and not Shown("Port"), "table: closed zone, one line")
db.zoneStats["2"] = { name = "Dry Land", mapID = 2, casts = 5, catches = 3, escapes = 0, junk = 0, items = {} }
Tab("zones").scripts.OnClick()
assert(Shown("Dry Land") and Shown("^%-/h$"), "a zone without measured time: -/h, not the catch rate")
db.zoneStats["2"] = nil
Tab("zones").scripts.OnClick()
local keepSpots = db.poolSpots
db.poolSpots = { [1] = { { name = "Big Wreckage", n = 5 }, { name = "Big Wreckage", n = 2 }, { name = "Wreckage", n = 1 }, { n = 3 },
    { name = "Fishing Bobber", n = 6 } } }
db.zoneStats["1"].early = 4
Tab("zones").scripts.OnClick()
Click("Tanaris")
-- on top: tiles and three grey lines; the rest in sections that open
assert(Shown("^10 %(50%%%)$") and Shown("^20 casts, 2 got away, 4 too early$") and Shown("^Worth "), "opened: tiles and lines on top")
assert(Shown("^Fish$") and Shown("^8 %(80%%%)$") and Shown("^Containers$") and Shown("^2 %(20%%%)$") and not Shown("^Junk$"),
    "item groups as sections with count and share of the catches; no section without items")
assert(not Shown("item10") and not Shown("Port"), "items and sub-zones closed")
assert(Shown("^Uncommon Fishing$") and Shown("^2 casts$") and Shown("^Rare Fishing$") and Shown("^1 casts$"), "camp buffs: casts, the bar the catch rate")
assert(Shown("^Pools$") and Shown("^Sub%-zones$") and not Shown("^Time of day"), "pools and sub-zones; no time of day without data")
Click("^Fish$")
assert(Shown("item10") and Shown("^8 %(100%%%)$") and Shown("^Count %(share%)$"), "the fish section opens to its items, the share within the group under its head")
Click("^Fish$")
Click("^Uncommon Fishing$")
assert(Shown("^Uncommon Fishing: 2 casts, 50%% caught$"), "a camp buff opens to its numbers and items")
Click("^Uncommon Fishing$")
Click("^Pools$")
assert(Shown("^Big Wreckage$") and Shown("^7$") and Shown("^Wreckage$") and not Shown("^3$") and not Shown("^Fishing Bobber$"),
    "pools by name, catches added; a spot without a pool name is left out")
Click("^Pools$")
db.subFishing[1][""] = { casts = 1, catches = 0, items = {} }
Click("^Sub%-zones$")
assert(Shown("^%(no sub%-zone%)$"), "casts outside any sub-zone have their own line")
Click("Port")
assert(Shown("^3 %(67%%%)$") and Shown("^3 casts, 1 got away, 0 too early$"), "a sub-zone opens to its own numbers")
list.scripts.OnMouseWheel(list, -1); list.scripts.OnMouseWheel(list, -1) -- the lines below
assert(Shown("^Count %(share%)$"), "a sub-zone lists its items under heads")
list.scripts.OnMouseWheel(list, 1); list.scripts.OnMouseWheel(list, 1)
db.subFishing[1][""] = nil
Click("Port")
Click("^Sub%-zones$")
Click("Tanaris")
assert(not Shown("^Fish$") and not Shown("Port"), "closed again")
db.poolSpots, db.zoneStats["1"].early = keepSpots, nil
-- old saved data: a zone with casts only, a camp record without catches and items
db.zoneStats["5"] = { name = "Old Pond", mapID = 5, casts = 3 }
db.campFishing[1280341] = db.campFishing[1280341] or {}
db.campFishing[1280341][5] = { casts = 1 }
Tab("zones").scripts.OnClick()
Click("Old Pond")
assert(Shown("^3 casts, 0 got away, 0 too early$") and Shown("^Uncommon Fishing$") and Shown("^1 casts$"), "old data: zeros, no error")
Click("^Uncommon Fishing$"); assert(Shown("^Uncommon Fishing: 1 casts, 0%% caught$"), "camp buff without catches"); Click("^Uncommon Fishing$")
Click("Old Pond")
db.zoneStats["5"], db.campFishing[1280341][5] = nil, nil
-- items under Fish, Containers, From containers, Other and Junk (grey); hidden quality counts as Other
db.zoneStats["3"] = { name = "Grey Lake", mapID = 3, casts = 9, catches = 5, escapes = 0, junk = 3, items = { [12] = 3, [13] = 1, [14] = 1 }, boxItems = { [12] = 1, [15] = 4 } }
Tab("zones").scripts.OnClick()
Click("Grey Lake")
assert(Shown("^Other$") and Shown("^2 %(40%%%)$") and Shown("^Junk$") and Shown("^3 %(60%%%)$") and not Shown("^Fish$"), "only the sections with items")
assert(Shown("^From containers$") and Shown("^5$"), "what came out of containers: a count, no share of the catches")
Click("^Junk$"); assert(Shown("^3 %(100%%%)$"), "junk 3 of 3"); Click("^Junk$")
Click("^Other$"); assert(Shown("^1 %(50%%%)$"), "the two others 1 of 2 each"); Click("^Other$")
Click("^From containers$"); assert(Shown("^4 %(80%%%)$") and Shown("^1 %(20%%%)$"), "greys out of containers too"); Click("^From containers$")
Click("Grey Lake")
db.zoneStats["3"] = nil
Tab("zones").scripts.OnClick()
-- Time of day: casts per window and the share of each fish among the fish of the window; few casts: grey and "?"
db.zoneStats["4"] = { name = "Bite Bay", mapID = 4, casts = 100, catches = 10, escapes = 0, junk = 0, items = {} }
db.zoneBites = { [4] = { casts = { [2] = 40, [8] = 10, [14] = 40, [20] = 40 }, months = { [10] = { [6] = 8 } },
    fish = { [10] = { [2] = 8, [8] = 1, [20] = 2 }, [99] = { [2] = 2, [14] = 3 } } } }
ns.bites = { SEASON = { [10] = true } }
Tab("zones").scripts.OnClick()
Click("Bite Bay")
assert(Shown("^Time of day %(server clock%)$") and Shown("^130 casts$"), "the section with all casts")
Click("^Time of day")
assert(Shown("^Server hours$") and Shown("^Casts$") and Shown("^40  10  40  40$"), "the casts per window in one line (all four, a strip of tiles holds three)")
assert(Shown("^80%%  100%%%?  0%%  100%%$"), "fish 10: share per window, the thin window grey with ?")
assert(Shown("^20%%  0%%%?  100%%  0%%$"), "fish 99")
assert(Shown("^item10, by month: 6:8$"), "a seasonal fish: its months")
Click("^Time of day")
Click("Bite Bay")
db.zoneStats["4"], db.zoneBites, ns.bites = nil, nil, nil
Tab("zones").scripts.OnClick()
-- the last sessions under the zones, the running one in green
assert(Shown("^Recent sessions$") and not Shown("^01.01"), "recent sessions: closed")
ns.session = running
Click("Recent sessions")
assert(Count("|cff33ff33") == 1, "running session in green")
ns.session = nil
Click("Recent sessions")

Tab("collection").scripts.OnClick()
assert(not Shown("^Container$"), "no heading: the containers are cards in the grid of the fish")
Tab("extravaganza").scripts.OnClick()
local weekName = "09.12 14:00"
assert(Shown("^2$") and Shown("^attended$"), "attended counts the days with a Tastyfish: two of three records")
assert(not Shown("^Events$") and Shown("^" .. weekName .. "$") and Shown("Won in 1700s") and Shown("^No win$"), "extravaganza: the days listed without a heading, with the win time")
assert(not Shown("^Rare fish$") and not Shown("Hand in now"), "no rare fish section any more")
Click("^" .. weekName); assert(Shown("^52$") and Shown("^1400s$") and Shown("^1700s$"), "week: fish, time to 40 and to the win")
assert(Shown("^Reward$") and Shown("^item19979$"), "what the coin was spent on")
local strip
for _, pane in ipairs(j.panes) do for _, row in ipairs(pane.rows) do if row.class == "prizes" and row.shown then strip = row end end end
assert(strip and #strip.prizes == 2 and strip.prizes[1].name.text == "item19803" and strip.prizes[2].shown, "the rare fish as an icon strip on top")
Tab("pools").scripts.OnClick()
Click("Floating Wreckage")
assert(Shown("^7$") and Shown("^Loot$") and Shown("^9 %(75%%%)$"), "pool: catches, loot")
-- collector cards in a grid; a fish not caught is ???, a click shows the card's detail
local function Card(pattern)
    for _, pane in ipairs(j.panes) do
        for _, row in ipairs(pane.rows) do
            for _, card in ipairs(row.cards or {}) do
                if row.shown and card.shown and Plain(card.name.text):find(pattern) then return card end
            end
        end
    end
end
Tab("collection").scripts.OnClick()
local box = Card("^item11$")
assert(box and Plain(box.count.text) == "2/100" and Plain(box.tier.text) == "Bronze", "a container is a card with what was caught")
box.scripts.OnClick(box)
assert(Shown("^Inside$") and Shown("75%%"), "a container card shows what was in it")
box.scripts.OnClick(box)
assert(Card("^item10$") and Card("^%?%?%?$") and Shown("^1/2$"), "caught: its name; not caught: ???; one of two collected")
-- the search line of the collection: only fish whose name holds the text; not caught ones have no name to find
local search = j.search
assert(search and search:IsShown(), "the collection has a search line")
search.GetText = function(self) return self.text or "" end
local function Search(text) search.text = text; search.scripts.OnTextChanged(search) end
Search("ITEM10")
assert(Card("^item10$") and not Card("^item11$") and not Card("^%?%?%?$"), "search finds by name, ignoring case; no ??? cards")
Search("zzz")
assert(not Card("^item10$") and Plain(j.empty.text) == "Nothing found." and j.empty:IsShown(), "nothing found")
Search("")
assert(Card("^item10$") and Card("^item11$") and Card("^%?%?%?$"), "empty search shows all again")
Tab("pools").scripts.OnClick()
assert(not search:IsShown(), "no search line in the other tabs")
Tab("collection").scripts.OnClick()
assert(Plain(Card("^item10$").count.text) == "8/100" and Plain(Card("^item10$").tier.text) == "Bronze", "bronze, 8 of 100")
local card = Card("^item10$")
card.scripts.OnClick(card)
assert(Shown("^92$") and Shown("^to Silver$") and Shown("^Tanaris$") and Shown("^Worth"), "its detail under it: to the next tier, price, zones")
local chart
for _, row in ipairs(list.rows) do chart = chart or (row.class == "chart" and row.shown and row) end
assert(chart and #chart.columns == 24, "when it was caught: the hours of the day as columns")
card.scripts.OnClick(card)
assert(not Shown("^to Silver$"), "closed again")
-- sorted by what was caught: a fish with more catches moves to the front
ns.db.zoneStats["1"].items[99] = 50
Tab("collection").scripts.OnClick()
local first
for _, row in ipairs(list.rows) do if not first and row.class == "cards" and row.shown then first = row.cards[1] end end
assert(Plain(first.name.text) == "item99", "the most caught first: " .. Plain(first.name.text))
ns.db.zoneStats["1"].items[99] = nil

assert(j.width == 450, "always the wide view: 1.5 times the fish window")
-- camp buffs: counted cast by cast
ns.CountCamp(1, { 1280341 }, true, { { id = 11, qty = 1 } })
assert(db.campFishing[1280341][1].casts == 3 and db.campFishing[1280341][1].catches == 2, "uncommon: casts and catches")

-- a session archived at a later login keeps the value taken at logout
db.journal = {}
ns.ArchiveSession({ id = 9, date = "01.01", mapID = 1, casts = 1, catches = 1, items = {}, value = 0, savedValue = 700 })
assert(db.journal[1].value == 700, "value from the logout")
-- two parts of one session in one zone open one by one
local function Part(n) return { id = 9, date = "01.01 part" .. n, zone = "Port", mapID = 1, seconds = 60, casts = n, catches = n, escapes = 0, value = 0, items = {}, costs = {} } end
db.journal = { Part(1), Part(2) }
ns.session = nil
Tab("zones").scripts.OnClick()
Click("Recent sessions")
Click("part1")
local open = 0
for _, row in ipairs(list.rows) do if row.shown and row.open then open = open + 1 end end
assert(open == 2, "the heading and one part opened, not both: " .. open)

ns.ToggleJournal(); assert(not j.shown, "closes")
print("journal tests ok")
