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
local skillDrawn = 0
ns.check = { Build = function() end, Draw = function() skillDrawn = skillDrawn + 1 end }
ns.OnLogin = ns.OnLogin or function() end
assert(loadfile(dir .. "/CatchMap.lua"))("PylosFishing", ns)
assert(loadfile(dir .. "/Waters.lua"))("PylosFishing", ns)
assert(loadfile(dir .. "/WaterMap.lua"))("PylosFishing", ns)
ns.DrawPoolPins = function() end -- PoolMap.lua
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
local function ZoneTotals(id) for _, z in ipairs(ns.JournalZones()) do if z.mapID == id then return z end end return { n = 0 } end
local t = ns.JournalTotals()
assert(t.n == 2 and t.seconds == 1800 and t.value == 1600 and math.abs(t.goldPerHour - 3200) < 1e-6, "total gold per hour: 1600 in 1800 s")
assert(math.abs(t.catchesPerHour - 24) < 1e-6, "catches per hour")
assert(ZoneTotals(100).n == 2 and ZoneTotals(999).n == 0, "per zone")
db.journal[1].seconds, db.journal[2].seconds = 100, 100

-- the running session counts in the averages and tops the list
ns.NewSession(); ns.session.casts, ns.session.catches, ns.session.value = 5, 2, 100
now = now + 400
assert(ZoneTotals(200).n == 1 and ns.JournalTotals().n == 3, "running session counts for its zone and for all")

-- two zones in one session: one line each, the walk belongs to the zone it led to
do
    local keep, running = db.journal, ns.session
    db.journal, ns.session = {}, nil
    map, mapName = 100, "Tanaris"; ns.mode.on = true; ns.NewSession()
    local z = ns.session
    z.casts, z.catches, z.value, z.items = 10, 4, 400, { [1] = 3 }
    z.elapsed, z.segSince = 250, nil; z.segSince, z.segKind = now, "gap" -- 250 s of fishing, then the last cast ended
    now = now + 300; z.realAtCast, z.fishAtCast = ns.RealSeconds(z), 250
    now = now + 100; ns.ClosePart(z) -- the gap since the last cast (8 s) is not part of the first zone
    z.mapID, z.zone = 200, "Feralas"
    z.casts, z.catches, z.value, z.items = 15, 6, 700, { [1] = 3, [2] = 2 }
    now = now + 200
    assert(ZoneTotals(100).value == 400 and ZoneTotals(200).value == 300, "running: split by zone")
    z.value = 300 -- prices fell: the whole session is now worth less than the closed part was
    assert(ZoneTotals(200).value == 0, "the part is worth nothing, not less")
    z.value = 700
    ns.NewSession()
    local a, b = db.journal[1], db.journal[2]
    assert(#db.journal == 2 and a.zone == "Tanaris" and a.real == 300 and a.seconds == 250 and a.casts == 10 and a.items[1] == 3, "first zone")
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
    assert(ZoneTotals(300).goldPerHour == 4100, "90 s of real time: still the fishing-time rate")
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
assert(#list.tops > #list.rows and #list.rows >= 10, "more zones than fit")
list.scripts.OnMouseWheel(list, -1); assert(list.offset == list.tops[4], "the wheel scrolls by three lines")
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
assert(#list.rows < 30 and #list.tops > 30, "the rest scrolls")
UIParent.GetHeight = function() return 500 end
panel.scripts.OnSizeChanged()
assert(ns.SideHeight(panel) == 450, "small screen: 90% of it")
UIParent.GetHeight = function() return 1080 end
-- the tabs: zones, collection, pools
panel.GetHeight = function() return 500 end
db.journal = {}
ns.session = nil
local function Entry(zone, map, seconds, items) return { id = 1, date = "01.01 10:00", zone = zone, mapID = map, seconds = seconds, casts = 10, catches = 5, escapes = 0, value = 100, items = items } end
db.journal = { Entry("Tanaris", 1, 3600, { [10] = 30, [11] = 6 }), Entry("Feralas", 2, 1800, { [10] = 30 }), Entry("Tanaris", 1, 3600, { [10] = 10 }) }
local zones = ns.JournalZones()
assert(#zones == 2 and zones[1].name == "Tanaris" and zones[1].n == 2 and zones[1].seconds == 7200, "zones: one entry each, longest fished first")
db.journal = { Entry("Tanaris", 1, 3600, { [10] = 30 }) }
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
for _, view in ipairs({ "zones", "skill", "collection", "pools", "extravaganza" }) do
    assert(Tab(view), "tab " .. view)
    Tab(view).scripts.OnClick()
    assert(db.journalView == view, "tab sets the view")
    local j = ns.JournalFrame()
    j.SetTitle = function(self, t) self.title = t end; Tab(view).scripts.OnClick()
    assert(j.title == "Journal - " .. ({ zones = "Zones", skill = "Skill check", collection = "Collection", pools = "Pools", extravaganza = "STV Fishing Extravaganza" })[view], "the title names the page")
    assert(j.skill.shown == (view == "skill") and j.panes[1].shown == (view ~= "skill"), "the skill check has the page to itself")
    assert((skillDrawn > 0) == (view ~= "zones"), "drawn only while its tab is open")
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
db.zoneStats = { ["1"] = { name = "Tanaris", mapID = 1, casts = 20, catches = 10, escapes = 2, items = { [10] = 8, [11] = 2 } } }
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
db.zoneStats["2"] = { name = "Dry Land", mapID = 2, casts = 5, catches = 3, escapes = 0, items = {} }
Tab("zones").scripts.OnClick()
assert(Shown("Dry Land") and Shown("^%-/h$"), "a zone without measured time: -/h, not the catch rate")
db.zoneStats["2"] = nil
Tab("zones").scripts.OnClick()
local keepSpots = db.poolSpots
db.poolSpots = { [1] = { { name = "Big Wreckage", n = 5 }, { name = "Big Wreckage", n = 2 }, { name = "Wreckage", n = 1 }, { n = 3 },
    { name = "Fishing Bobber", n = 6 } } }
db.zoneStats["1"].early = 4
-- the skill a water asks for: base -70 shows as 1, safe from 25; your skill (rank and gear, no lure) colours it
local rank = 20
ns.skill = { NeedsOf = function(m) if m == 1 then return -70, 25 end end, Rank = function() return rank end }
ns.rod = { bonus = 0 }
local function TileText(pattern) -- the raw text of a tile cell, colours kept
    for _, row in ipairs(list.rows) do
        for _, cell in ipairs(row.shown and row.cells or {}) do if cell.shown and Plain(cell.text):find(pattern) then return cell.text end end
    end
end
Tab("zones").scripts.OnClick()
Click("Tanaris")
-- on top: three tiles, what got away, the items caught most; the rest in sections that open
assert(Shown("^3600s$") and Shown("^fishing$") and Shown("^5%.0$") and Shown("^catches / h$"), "tiles: time fished, catches per hour (not the gold of the row again)")
assert(Shown("^1 / 25$") and Shown("^skill: catch / safe$") and TileText("^1 / 25$"):find("|cffff9933", 1, true), "skill: base under 1 is 1, orange below safe")
assert(Shown("^2 got away %(17%% of the fish hooked%)$") and not Shown("too early") and not Shown("^Worth "), "what got away; no too early, no worth line")
assert(Shown("^Most caught$").class == "sub" and Shown("^Item$") and Shown("item10") and Shown("^8 %(80%%%)$") and Shown("item11") and Shown("^2 %(20%%%)$"),
    "the items caught most: a section like the others, open from the start, its head names the columns")
assert(Shown("^All items %(10%)$") and Shown("^Camp buffs %(2%)$") and Shown("^Pools %(2%)$") and not Shown("^Sub%-zones"),
    "the sections, what they hold behind the name; no sub-zones while there is one alone (it repeats the zone)")
for _, name in ipairs({ "^All items", "^Camp buffs", "^Pools" }) do
    local row = Shown(name)
    assert(row.class == "sub" and not (row.bar and row.bar.shown), "a section line has no bar: " .. name)
end
Click("^Most caught$")
assert(not Shown("item11") and not Shown("^Item$"), "most caught closes")
Click("Tanaris"); Click("Tanaris")
assert(not Shown("item11"), "and stays closed")
Click("^Most caught$")
assert(Shown("item11"), "opens again")
Click("^Most caught$") -- closed: room for the sections below
assert(not Shown("^Fish$") and not Shown("^Uncommon Fishing$") and not Shown("Port") and not Shown("^Time of day"), "sections closed; no time of day without data")
Click("Tanaris"); rank = 30; Tab("zones").scripts.OnClick(); Click("Tanaris")
assert(TileText("^1 / 25$"):find("|cff40ff40", 1, true), "green from the safe skill on")
-- getaways at or above the safe skill: "?" and no green, from 3 on; below the safe skill or in a sub-zone with a base
-- of its own (measured against its own safe skill) they do not count
ns.skill.NeedsOf = function(m, sub) if m == 1 and sub == "Deep" then return 205, 300 end if m == 1 then return -70, 25 end end
db.outcomes = { [1] = { [""] = { [26] = { 5, 2, 0, 0 }, [20] = { 5, 9, 0, 0 } }, Deep = { [250] = { 1, 5, 0, 0 } } } }
Tab("zones").scripts.OnClick()
assert(TileText("^1 / 25$"), "two getaways above it, the rest below it or in a deeper sub-zone: no doubt yet")
assert(Shown("^at skill: 20 %(9%), 26 %(2%), 250 %(5%)$"), "under what got away: the skills fish got away at, how many, all sub-zones")
for k = 1, 6 do db.outcomes[1][""][300 + k] = { 0, 1, 0, 0 } end
Tab("zones").scripts.OnClick()
assert(Shown("^at skill: 20 %(9%), 26 %(2%), 250 %(5%), 301 %(1%), 302 %(1%), 303 %(1%), 304 %(1%)$") and Shown("^    305 %(1%), 306 %(1%)$"),
    "seven skills to a line, the rest on the next")
for k = 1, 6 do db.outcomes[1][""][300 + k] = nil end
db.outcomes[1][""][40] = { 3, 0, 0, 0 }
Tab("zones").scripts.OnClick()
assert(not Shown("40 %("), "a skill without a fish that got away is not listed")
db.outcomes[1][""][40] = nil
db.outcomes[1][""][27] = { 1, 1, 0, 0 }
Tab("zones").scripts.OnClick()
assert(TileText("^1 / 25%?$"):find("|cffff9933", 1, true), "three fish got away above the safe skill here: a ? and no green")
db.outcomes = nil
ns.skill.NeedsOf = function(m) if m == 1 then return -70, 25 end end
Click("^All items")
assert(Shown("^Fish$") and Shown("^Count %(share%)$") and Shown("^Containers$"), "all items under their heads")
Click("^All items")
Click("^Camp buffs")
assert(Shown("^Uncommon Fishing$") and Shown("^2 casts, 50%% caught$") and Shown("^Rare Fishing$") and Shown("^1 casts, 0%% caught$"),
    "both camp buffs in one section, each with its numbers")
Click("^Camp buffs")
Click("^Pools")
assert(Shown("^Pool$") and Shown("^Big Wreckage$") and Shown("^7$") and Shown("^Wreckage$") and not Shown("^3$") and not Shown("^Fishing Bobber$"),
    "pools by name, catches added; a spot without a pool name is left out")
Click("^Pools")
db.subFishing[1][""] = { casts = 1, catches = 0, items = {} }
Tab("zones").scripts.OnClick()
assert(Shown("^Sub%-zones %(2%)$") and not (Shown("^Sub%-zones").bar and Shown("^Sub%-zones").bar.shown), "from two sub-zones on")
Click("^Sub%-zones")
do -- the bar: the casts against the sub-zone of the most (Port 3, no sub-zone 1), not the catch rate
    local filled = {}
    for _, row in ipairs(list.rows) do if row.bar then row.bar.SetFillWidth = function(_, w) filled[Plain(row.name.text)] = w end end end
    Tab("zones").scripts.OnClick()
    assert(filled.Port and math.abs(filled["(no sub-zone)"] / filled.Port - 1 / 3) < 1e-6, "sub-zones: the bar is the casts")
    for _, row in ipairs(list.rows) do if row.bar then row.bar.SetFillWidth = nil end end
end
assert(Shown("^Sub%-zone$") and Shown("^Casts$") and not Shown("^3 %(67%%%)$") and Shown("^%(no sub%-zone%)$"), "a head over the sub-zones; casts outside any sub-zone have their own line")
Click("Port")
assert(Shown("^67%%$"), "a sub-zone opens to its own numbers, the catch rate among them")
list.scripts.OnMouseWheel(list, -1); list.scripts.OnMouseWheel(list, -1) -- the lines below
assert(Shown("^1 got away %(33%% of the fish hooked%)$") and Shown("^Count %(share%)$"), "a sub-zone: what got away, its items under heads")
list.scripts.OnMouseWheel(list, 1); list.scripts.OnMouseWheel(list, 1)
Click("Port")
Click("^Sub%-zones")
db.subFishing[1][""] = nil
Click("Tanaris")
assert(not Shown("^All items") and not Shown("Port"), "closed again")
db.poolSpots, db.zoneStats["1"].early = keepSpots, nil
-- old saved data: a zone with casts only and no time, a camp record without catches and items, a zone without map id
db.zoneStats["5"] = { name = "Old Pond", mapID = 5, casts = 3 }
db.zoneStats["Drowned"] = { name = "The Drowned City", casts = 2, catches = 1 }
db.campFishing[1280341] = db.campFishing[1280341] or {}
db.campFishing[1280341][5] = { casts = 1 }
Tab("zones").scripts.OnClick()
Click("Old Pond")
assert(Shown("^casts$") and Shown("^catch rate$") and Shown("^0%%$") and Shown("^%-$") and not Shown("got away"), "no time: casts and catch rate; unknown skill -")
assert(Shown("^Camp buffs %(1%)$") and not Shown("^Most caught$") and not Shown("^All items"), "no items: no list")
Click("^Camp buffs")
assert(Shown("^1 casts, 0%% caught$") and not Shown("^Count %(share%)$"), "camp buff without catches: its numbers, no empty list head")
Click("^Camp buffs")
Click("Old Pond")
Click("The Drowned City")
assert(Shown("^50%%$") and Shown("^%-$") and not Shown("^Camp buffs") and not Shown("^Sub%-zones"), "a zone without map id opens, no skill")
Click("The Drowned City")
db.zoneStats["5"], db.zoneStats["Drowned"], db.campFishing[1280341][5] = nil, nil, nil
-- a zone of base 130: red under it, the pole and gear count, lure and food do not; no fishing: no colour
db.zoneStats["6"] = { name = "High Lake", mapID = 6, casts = 4, catches = 2, items = {} }
db.zoneBites = { [6] = { casts = { [1] = 5 } } } -- old counter data without fish: no time of day
ns.skill.NeedsOf = function(m) if m == 6 then return 130, 225 end end
rank = 120
Tab("zones").scripts.OnClick()
Click("High Lake")
assert(TileText("^130 / 225$"):find("|cffff4040", 1, true) and not Shown("^Time of day"), "red under the base")
rank, ns.rod.bonus = 200, 30
Tab("zones").scripts.OnClick()
assert(TileText("^130 / 225$"):find("|cff40ff40", 1, true), "skill 200 and 30 from the pole: green")
ns.skill.Rank = function() end
Tab("zones").scripts.OnClick()
assert(TileText("^130 / 225$"):find("|cffffcc00", 1, true), "fishing not learned: the plain tile colour")
ns.skill.Rank, ns.rod.bonus = function() return rank end, 0
Click("High Lake")
db.zoneStats["6"], db.zoneBites = nil, nil
-- "Most caught": the three caught most, no junk (grey), even when it is the most; all items with their groups
db.zoneStats["3"] = { name = "Grey Lake", mapID = 3, casts = 30, catches = 20, items = { [10] = 5, [99] = 4, [11] = 3, [13] = 2, [12] = 6 },
    boxItems = { [15] = 4 } }
Tab("zones").scripts.OnClick()
Click("Grey Lake")
assert(Shown("^5 %(25%%%)$") and Shown("^4 %(20%%%)$") and Shown("^3 %(15%%%)$") and not Shown("item12") and not Shown("item13"),
    "the top three without junk, the share of all items caught")
assert(Shown("^All items %(20%)$"), "all items: the caught ones, not what came out of containers")
Click("^All items")
local function Seen(pattern) -- anywhere in the list, scrolled to; back on top after
    local found = false
    for _ = 1, 20 do
        if Shown(pattern) then found = true; break end
        list.scripts.OnMouseWheel(list, -1)
    end
    for _ = 1, 20 do list.scripts.OnMouseWheel(list, 1) end
    return found
end
assert(Seen("item12") and Seen("^Junk$") and not Seen("^From containers$") and not Seen("item15"), "junk under its head; what came out of containers is not listed")
Click("^All items")
Click("Grey Lake")
db.zoneStats["3"] = nil
-- Time of day: one chart per fish and clam caught here (no trophy or tournament fish): the catch chance per cast and
-- server hour; a fish of one half of the year by month, its share of the fish caught here
local keepData = ns.data
ns.data = { FISH = keepData.FISH, IS_FISH = { [10] = true, [99] = true, [77] = true, [88] = true },
    TIME_FISH = { [10] = true, [99] = true, [77] = true }, CLAMS = { [50] = true } }
db.zoneStats["4"] = { name = "Bite Bay", mapID = 4, casts = 100, catches = 10, escapes = 0, items = { [99] = 5 } }
db.zoneBites = { [4] = { casts = { [1] = 10, [2] = 40, [3] = 10, [8] = 10, [13] = 10, [14] = 40, [15] = 10, [19] = 10, [20] = 40, [21] = 10 },
    fish = { [10] = { [2] = 8, [8] = 1, [20] = 2 }, [99] = { [2] = 2, [14] = 3 }, [50] = { [8] = 4 }, [88] = { [2] = 1 },
        [77] = { [20] = 3 } },
    months = { [77] = { [12] = 3 }, [10] = { [12] = 7, [6] = 1 }, [50] = { [12] = 9 } } } }
Tab("zones").scripts.OnClick()
Click("Bite Bay")
Click("^Most caught$") -- closed: room for the charts
assert(Shown("^Time of day %(190 casts counted%)$"), "the section with the casts counted")
Click("^Time of day")
assert(not Shown("^Chance per cast") and Shown("^Fish$") and not Shown("^Catches$"), "a head over the fish, no line above it")
-- one line per fish that opens to its chart, all closed
local function Lines() -- the names of the lines that open, top to bottom
    local out = {}
    for _, row in ipairs(list.rows) do if row.shown and row.class == "sub" then out[#out + 1] = Plain(row.name.text) end end
    return table.concat(out, ",")
end
local function Fold(name) -- opens or closes the line of a fish (its item row under "Most caught" does not open)
    for _, row in ipairs(list.rows) do
        if row.shown and row.class == "sub" and Plain(row.name.text) == name then return row.scripts.OnClick(row) end
    end
    error("no line " .. name)
end
assert(Lines():find("Time of day %(190 casts counted%),item10,item99,item50,item77"), "the most caught first, the clam too, no trophy fish: " .. Lines())
assert(not Shown("^11$") and not (Shown("^item10$").bar and Shown("^item10$").bar.shown), "a fish line has no bar")
assert(not Shown("^By server hour$"), "closed: no chart")
for _, row in ipairs(list.rows) do assert(not (row.shown and row.class == "chart"), "no chart while closed") end
Fold("item77"); Fold("item50"); Fold("item99"); Fold("item10") -- from the bottom: an opened chart pushes the lines under it down
do -- the chart of item10 (the first one): a grey column behind says how much was measured
    local first
    for _, row in ipairs(list.rows) do if row.shown and row.class == "chart" then first = row; break end end
    local h0, h2, h14 = first.columns[1], first.columns[3], first.columns[15]
    assert(h0.back.shown and not h0.bar.shown and h0.tick.text ~= "", "no casts at 0 h: a line on the ground, its tick")
    assert(h2.back.shown and h2.bar.shown, "a catch: column and bar")
    assert(h14.back.shown and not h14.bar.shown, "40 casts, no catch: the column behind without a bar (rare, not never)")
    assert(first.top.text == "100%", "the scale is 100 %: the column behind is all casts")
    local said = {}
    ns.Tooltip, ns.HideTooltip = function() return GameTooltip end, function() end
    GameTooltip.AddLine = function(_, text) said[#said + 1] = text end
    h14.hit.scripts.OnEnter(h14.hit)
    assert(said[1] == "0 in 40 casts: under 8% per cast", "no catch: the most the chance can be: " .. tostring(said[1]))
    -- under 10 casts no bar (one of one is no 100 %), up to 29 a pale one, from 30 the full blue
    local casts, blue = db.zoneBites[4].casts, nil
    local was = casts[2]
    rawset(h2.bar, "SetColorTexture", function(_, _, _, _, alpha) blue = alpha end)
    for _, case in ipairs({ { 9, false }, { 10, true, 0.45 }, { 29, true, 0.45 }, { 30, true, 1 } }) do
        casts[2] = case[1]
        for _, mode in ipairs({ true, false }) do
            db.chartData = mode
            Tab("zones").scripts.OnClick()
            if mode or case[2] then assert(h2.bar.shown == case[2], case[1] .. " casts: the bar") end
            assert(blue == (case[3] or 0.15), case[1] .. " casts: how clear it is: " .. tostring(blue))
        end
    end
    casts[2], said = 9, {}
    db.chartData = nil; Tab("zones").scripts.OnClick(); h2.hit.scripts.OnEnter(h2.hit)
    assert(said[1] == "Catches: 8, casts: 9. Too few for a rate.", tostring(said[1]))
    casts[2] = was
    GameTooltip.AddLine, ns.Tooltip, ns.HideTooltip = nil, nil, nil
    db.chartData = false -- /pf chart: as before
    Tab("zones").scripts.OnClick()
    for _, row in ipairs(list.rows) do if row.shown and row.class == "chart" then first = row; break end end
    h0, h14 = first.columns[1], first.columns[15]
    assert(not h0.back.shown and h0.tick.text ~= "" and h14.bar.shown, "off: no column behind, every tick, a bar for each hour")
    assert(first.top.text == "20%", "off: the scale is the highest share (8 of 40)")
    db.chartData = nil
    Tab("zones").scripts.OnClick()
end
local charts, order, heads = {}, {}, {} -- head and name above a chart -> its columns, gathered while scrolling
for _ = 1, 30 do
    local last, head
    for _, row in ipairs(list.rows) do
        if row.shown and row.class ~= "chart" and row.name and row.name.shown and Plain(row.name.text):find("^By ") then
            head = Plain(row.name.text):match("^By %a+ ?%a*"):gsub(",.*", ""); heads[head] = true
        end
        if row.shown and row.class == "sub" then last, head = Plain(row.name.text), nil end
        local name = last and ((head == "By month" and "month " or "") .. last)
        if row.shown and row.class == "chart" and name and not charts[name] then
            last = name
            local cols = {}
            for i, col in ipairs(row.columns) do if col.hit.shown ~= false then cols[i] = col.hit.col end end
            charts[name], order[#order + 1] = { cols = cols, row = row }, name
            last = name:gsub("^month ", "")
        end
    end
    list.scripts.OnMouseWheel(list, -1)
end
assert(not heads["By month"], "no chart by month: no fixed seasons (months are counted, Stats.lua)")
assert(table.concat(order, ",") == "item10,item99,item50,item77", "by hour the most caught first, the clam too: " .. table.concat(order, ","))
assert(not charts.item88, "no chart for a trophy fish")
local c10, c50 = charts.item10.cols, charts.item50.cols
assert(#c10 == 24 and c10[3].n == 8 and c10[3].total == 40 and c50[9].n == 4 and c50[9].total == 10, "catches and casts per hour, clams too")
assert(#charts.item77.cols == 24 and charts.item77.cols[21].n == 3, "each fish by hour")
assert(charts.item10.row.top.text:find("^%d+%%$"), "the full height in white, not grey: " .. charts.item10.row.top.text)
local said = {}
ns.Tooltip, ns.HideTooltip = function() return GameTooltip end, function() end
GameTooltip.AddLine = function(_, text) said[#said + 1] = text end
local function Tip(col) said = {}; charts.item10.row.columns[1].hit.col = col; charts.item10.row.columns[1].hit.scripts.OnEnter(charts.item10.row.columns[1].hit) return said[1] end
assert(Tip(c10[3]) == "8 catches in 40 casts (20%)", "a column's tip: catches of the casts then")
assert(Tip(c10[1]) == "No casts then", "an hour without casts")
for _ = 1, 30 do list.scripts.OnMouseWheel(list, 1) end
GameTooltip.AddLine, ns.Tooltip, ns.HideTooltip = nil, nil, nil
Fold("item10"); Fold("item99"); Fold("item50"); Fold("item77")
Click("^Time of day")
db.zoneBites[4].fish = { [88] = { [2] = 1 } } -- only a trophy fish counted: no section
Tab("zones").scripts.OnClick()
assert(Shown("^Most caught$") and not Shown("^Time of day"), "no time of day without a fish to chart")
Click("Bite Bay")
ns.data = keepData
db.zoneStats["4"], db.zoneBites, ns.bites, ns.skill, ns.rod = nil, nil, nil, nil, nil
Tab("zones").scripts.OnClick()
-- the last sessions under the zones, a list of their own with its head, the running one in green
local recentHead = Shown("^Recent sessions$")
assert(recentHead and recentHead.class == "head", "recent sessions: a head like the zones'")
ns.session = running
Tab("zones").scripts.OnClick()
assert(Count("|cff33ff33") == 1, "running session in green")
ns.session = nil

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
-- where it bites: the zone in a dropdown, its map with a dot per field, the sub-zones
do
    local function RowOf(class) for _, row in ipairs(list.rows) do if row.class == class and row.shown then return row end end end
    local names, keep = { [7] = "Azshara", [8] = "Feralas" }, C_Map
    C_Map = setmetatable({ GetMapInfo = function(id) return { name = names[id] or "zone" .. id } end }, { __index = keep })
    db.catchSpots = { [7] = { [1010] = { sub = "Bay", items = { [10] = 20 } } } }
    card.scripts.OnClick(card)
    assert(Shown("^Where caught$") and Shown("^Azshara$") and not RowOf("zones"), "one zone: its name stands in the heading")
    assert(RowOf("map") and RowOf("map").dots[1].shown, "the map")
    local function Wheel(turns, delta) for _ = 1, turns do list.scripts.OnMouseWheel(list, delta) end end
    Wheel(1, -1); assert(list.offset == 40 and RowOf("map"), "a card is open: the wheel goes by pixels, not by lines")
    Wheel(5, -1); assert(RowOf("map") and Shown("^Bay$"), "the map is cut, not jumped over; the sub-zones under it")
    Wheel(99, -1); assert(list.offset == list.max and list.max > 0, "down to the last line")
    Wheel(99, 1); assert(list.offset == 0, "and up again")
    db.catchSpots[8] = { [5] = { sub = "Coast", items = { [10] = 4 } } }
    Tab("collection").scripts.OnClick()
    local radios = RowOf("zones").drop.radios
    assert(#radios == 2 and radios[1].text == "Azshara  20" and radios[1].selected and radios[2].text == "Feralas  4", "the zone with the most first")
    radios[2].pick()
    assert(RowOf("zones").drop.radios[2].selected, "the other zone")
    Wheel(6, -1)
    assert(Shown("^Coast$") and not Shown("^Bay$"), "with its own sub-zones")
    Wheel(99, 1)
    local menu = RowOf("zones").drop.radios
    Tab("collection").scripts.OnClick()
    assert(RowOf("zones").drop.radios == menu and menu[2].isSelected() and not menu[1].isSelected(), "drawn again: the open menu stays and is still right")
    local item = RowOf("zones").menu:match("^%d+")
    assert(item == "10", "a menu belongs to one fish")
    card.scripts.OnClick(card)
    db.catchSpots, C_Map = nil, keep
end
-- the waters of a zone: a section of the zone page with a button for the large map; a line and its water light up together
do
    local stats, keep, tip, noTip = db.zoneStats, C_Map, ns.Tooltip, ns.HideTooltip
    ns.Tooltip, ns.HideTooltip = function() return Frame() end, function() end
    C_Map = setmetatable({ GetAreaInfo = function(id) return "area" .. id end }, { __index = keep })
    db.zoneStats = { ["1413"] = { name = "Barrens", mapID = 1413, casts = 20, catches = 10, items = { [10] = 8 } },
        ["1"] = { name = "Tanaris", mapID = 1, casts = 20, catches = 10, items = { [10] = 8 } } }
    db.catchSpots, db.waterCatches = { [1413] = { [1077] = { sub = "Oasis", items = { [10] = 5 }, at = { 1, 5598, 4245 } }, [931] = { sub = "Coast", items = { [10] = 3 }, at = { 1, 6341, 3672 } } } }, {}
    Tab("zones").scripts.OnClick()
    Click("^Tanaris$"); assert(not Shown("^Waters"), "no shapes for this zone: no section"); Click("^Tanaris$")
    Click("^Barrens$"); assert(Shown("^Waters %(2 fished%)$"), "how many were fished")
    Click("^Waters")
    local button, opened
    for _, row in ipairs(list.rows) do
        assert(row.class ~= "map", "no small map in the list")
        if row.class == "button" and row.shown then button = row end
    end
    local switch = ns.spots.SwitchLarge
    ns.spots.SwitchLarge = function(m) opened = m end
    assert(button.text == "Open map"); button.scripts.OnClick(button)
    ns.spots.SwitchLarge = switch
    assert(opened.id == 1413 and opened.item == nil, "the button opens the map of the waters")
    local pond, coast = Shown("^area388$"), Shown("^area392$")
    assert(pond and coast and pond.water and not pond.marked, "the waters under the map")
    pond.scripts.OnEnter(pond)
    assert(ns.water.IsPointed(pond.water[1]) and pond.marked and not coast.marked, "the line under the mouse marks its water")
    pond.scripts.OnLeave(pond); assert(not pond.marked, "and lets go")
    ns.water.Point(coast.water[1]); assert(coast.marked, "pointed at on the map: its line lights up"); ns.water.Point(nil)
    for _ = 1, 20 do list.scripts.OnMouseWheel(list, 1) end
    Click("^Waters"); Click("^Barrens$")
    db.zoneStats, db.catchSpots, db.waterCatches, C_Map = stats, nil, nil, keep
    ns.Tooltip, ns.HideTooltip = tip, noTip
    Tab("collection").scripts.OnClick()
end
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
Click("part1")
local open = 0
for _, row in ipairs(list.rows) do if row.shown and row.open then open = open + 1 end end
assert(open == 1, "one part opened, not both: " .. open)

ns.ToggleJournal(); assert(not j.shown, "closes")
ns.check.place = { map = 7, name = "Here" }; ns.OpenSkillCheck()
assert(j.shown and ns.db.journalView == "skill" and ns.check.place == nil, "the zone block opens the skill check of where you stand")
ns.OpenSkillCheck(); assert(not j.shown, "a second click closes it")
ns.ToggleJournal(); ns.OpenSkillCheck(); assert(j.shown and ns.db.journalView == "skill", "another page open: it changes to the skill check")
ns.OpenSkillCheck()

-- open again after a reload as it was
do
    local fight, shows, options = false, 0, nil
    InCombatLockdown = function() return fight end
    ns.settings = { State = function() end, Reopen = function(state) options = state end }
    ns.ShowWindow = function(shown) shows, panel.shown = shows + 1, shown; return true end
    local function Reload(isReload) panel.shown, j.shown = false, false; handlers.PLAYER_ENTERING_WORLD(not isReload, isReload) end
    db.reopen = true
    ns.ToggleJournal(); Tab("zones").scripts.OnClick(); j.panes[1].offset = 0; ns.check.place = { map = 7, name = "Here" }
    handlers.PLAYER_LOGOUT(); assert(ns.char.reopen.journal.view == "zones", "the page is saved")
    db.journalView, ns.check.place = "pools", nil
    Reload(true); assert(panel.shown and j.shown and db.journalView == "zones" and ns.check.place.name == "Here" and not options, "both windows, on the page")
    assert(ns.char.reopen == nil, "only once")
    handlers.PLAYER_LOGOUT(); Reload(false); assert(not panel.shown and not j.shown, "not after a login")
    panel.shown, j.shown, j.free, j.side = true, true, true, "right"; j.GetLeft, j.GetTop = function() return 40 end, function() return 700 end
    handlers.PLAYER_LOGOUT(); j.free = nil; fight = true; Reload(true); assert(not panel.shown, "waits for the end of the fight")
    fight = false; handlers.PLAYER_REGEN_ENABLED(); assert(panel.shown and j.shown and j.free and j.side == "right", "then, pinned off as it was")
    j.shown = false; handlers.PLAYER_LOGOUT(); Reload(true); assert(panel.shown and not j.shown, "only the fish window")
    db.reopen = false; handlers.PLAYER_LOGOUT(); Reload(true); assert(not panel.shown, "switched off")
    db.reopen = true; handlers.PLAYER_LOGOUT(); shows = 0; Reload(true); assert(shows == 0, "nothing was open")
end
print("journal tests ok")
