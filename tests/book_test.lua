-- Offline check of the journal window: Window.lua (Escape), List.lua, Pick.lua, Book.lua and its pages, with the real
-- numbers behind them (Journal.lua, Skill.lua, WaterMap.lua).
local dir = arg[1]
local Frame = dofile(dir .. "/tests/frame_stub.lua")()
LIVE_FRAMES = LiveFrames()
local H = dofile(dir .. "/tests/harness.lua")
local eq = H.eq
CreateFrame = (function(make) return function(...) local f = make(...); f.shown = true; return f end end)(CreateFrame) -- as in the game
local root = CreateFrame("Frame"); root.w, root.h = 1820, 1024
root.GetCenter = function() return 910, 512 end
local fm = H.newFm()
fm.AddWindow, fm.FadeTogether = nil, nil
fm.Root = function() return root end
UISpecialFrames = {}
GameTooltip = CreateFrame("Frame")
local tip = {}
GameTooltip.SetText = function(_, text) tip = { text } end
GameTooltip.AddLine = function(_, text) tip[#tip + 1] = text end
fm.Tooltip, fm.HideTooltip = function() return GameTooltip end, function() end
fm.ShowTip = function() end
fm.CloseButton = function(f, click) local b = CreateFrame("Button", nil, f); b:SetScript("OnClick", click); return b end
fm.SkillsBackground, fm.ApplyWindowStyle = function() end, function() end
fm.ShortMoney = function(c) return c .. "c" end
fm.Duration = function(s) return math.floor(s) .. "s" end
fm.Distance = function(y) return y .. "yd" end
fm.ItemName, fm.ItemIcon = function(id) return "item" .. id end, function(id) return "icon" .. id end
fm.ItemQuality = function(id) return id == 12 and 0 or 1 end
fm.IsPoolName = function(name) return name ~= "Fishing Bobber" end
fm.PosField = function(field) return field end
fm.boxes = { Is = function(id) return id == 50 or id == 51 end }
fm.DrawPoolPins = function() end
local shift, linked = false, {}
fm.ClickLink = function(id) if shift then linked[#linked + 1] = id end return shift end
fm.InCombat = false
local maps = { [1] = "Tanaris", [2] = "Feralas", [3] = "Azshara", [4] = "Winterspring", [1413] = "The Barrens" }
local areas = { [1227] = "Bay of Storms" }
C_Map = { GetMapInfo = function(id) return maps[id] and { name = maps[id] } end, GetAreaInfo = function(id) return areas[id] or "area" .. id end }
local whereID, whereName, subText = 3, "Azshara", "Bay of Storms"
fm.Whereabouts = function() return whereID, whereName end
GetSubZoneText = function() return subText end
date = function() return "20.12." end
time = function() return 5000 end
fm.data = { TROPHY = {}, RARE = { [203] = true }, MORE_IN = { [99] = { 4 } }, FISH = { 10, 99, 88 }, IS_FISH = { [10] = true, [99] = true, [88] = true }, BITES = { [10] = "6:00 - 24:00" }, CLAMS = {},
    ZONE_BASE = { [1] = 130, [2] = 205, [3] = 205, [4] = 330, [1413] = -20 }, SUBZONE_BASE = { [3] = { [1227] = 330 } }, NEXT_RANK = {},
    CAMP_BUFFS = { { 1280341, "Uncommon Fishing" }, { 1280342, "Rare Fishing" } } }
assert(loadfile(dir .. "/Worth.lua"))("PylosFishing", fm)
fm.worth.Spent, fm.worth.Session, fm.worth.Of = function() return 0 end, function(s) return s.value or 0 end, function() return 7 end
fm.rod = { bonus = 0 }
fm.FishingTime, fm.RealSeconds = function(s) return s.elapsed or 0 end, function(s) return s.real or 0 end
fm.db = { reopen = true, firstCatch = { [10] = { 5, 1 } }, zoneStats = {
        ["1"] = { name = "Tanaris", mapID = 1, casts = 100, catches = 60, escapes = 5, recent = ("o"):rep(92) .. ("x"):rep(8), items = { [10] = 40, [12] = 15, [50] = 5 } },
        ["2"] = { name = "Feralas", mapID = "2", casts = 10, catches = 9, items = { [10] = 9 } },
        Drowned = { name = "The Drowned City", casts = 2, catches = 1, items = {} },
        ["1413"] = { name = "The Barrens", mapID = 1413, casts = 8, catches = 8, items = { [10] = 8 } } },
    journal = {
        { id = 1, date = "01.12 10:00", zone = "Tanaris", mapID = 1, seconds = 3600, casts = 50, catches = 30, escapes = 2, value = 3600, items = { [10] = 30 }, costs = {} },
        { id = 2, date = "02.12 10:00", zone = "Feralas", mapID = 2, seconds = 1800, walked = 250, casts = 10, catches = 9, escapes = 0, value = 3600, items = { [10] = 9 }, cost = 500, costs = { [70] = { n = 2, spent = 500 } } },
        { id = 2, date = "02.12 11:00", zone = "Feralas", mapID = 2, seconds = 600, casts = 5, catches = 4, escapes = 0, value = 10, items = {}, costs = {} } },
    subFishing = { [1] = { Port = { casts = 60, catches = 40, escapes = 3, recent = ("ooox"):rep(10), items = { [10] = 40 } }, [""] = { casts = 40, catches = 20, escapes = 2, items = {} } } },
    campFishing = { [1280341] = { [1] = { casts = 4, catches = 2, items = { [99] = 2 } } } },
    outcomes = { [1] = { [""] = { [200] = { 5, 2, 0, 0 }, [180] = { 5, 1, 0, 0 } } } },
    poolSpots = { [1] = { { name = "Big Wreckage", n = 5, visits = 1 }, { name = "Big Wreckage", n = 2, visits = 1 }, { name = "Fishing Bobber", n = 9 } } },
    poolLoot = { ["Big Wreckage"] = { [10] = 6, [12] = 2 } }, fishRates = { [1] = { ["~open"] = { n = 60, secs = 3600, pools = 0, items = { [10] = 60, [12] = 1 } }, ["Big Wreckage"] = { n = 40, secs = 1800, pools = 20, items = { [10] = 80, [12] = 4 } } }, [2] = { ["~open"] = { n = 5, secs = 600, pools = 0, items = {} } } }, fishRatesFilled = true,
    catchSpots = { [1] = { [5] = { sub = "Port", items = { [10] = 30 } }, [9] = { sub = "", items = { [10] = 10 } } }, [2] = { [5] = { sub = "Coast", items = { [10] = 9 } } } },
    waterCatches = {},
    zoneBites = { [1] = { casts = { [2] = 40 }, fish = { [10] = { [2] = 8 } } } }, containerHits = { [50] = { opens = 4, [500] = 3 }, [51] = { opens = 2, [500] = 2 } } } -- 51: opened, never fished, no card
local rank = 200
GetProfessions = function() return nil, nil, nil, 1 end
GetProfessionInfo = function() return "Fishing", nil, rank, 300, nil, nil, nil, 0 end
UnitLevel = function() return 60 end
fm.check = { Hint = function() return "Get a lure." end, Look = function(place) return place end, Lines = function(place, all, toggle)
    fm.asked = place or "here"; return { { note = "gear" }, { name = "Show all 9", click = function() toggle("Lure") end }, { note = all.Lure and "every lure" or "four" } }
end }
fm.zoneFish, fm.areaFish = { [1] = { 10, 99, 88 }, [4] = { 10 } }, {} -- Tanaris, Winterspring
fm.poolMap = { Fish = function(map) return map == 1 and { [10] = 3 } or map == 4 and { [10] = 1, [88] = 2 } or map == 2 and { [10] = 6 } or {}, map == 2 end }
fm.poolMap.Tournament = function(name) return name == "School of Tastyfish" end
fm.poolMap.Held = function(map, out) for id in pairs(fm.poolMap.Fish(map)) do out[id] = true end; if map == 1 then out[50] = true end end
for _, name in ipairs({ "Window", "List", "Pick", "Skill", "Cards", "CatchMap", "Waters", "WaterMap", "Book", "BookParts", "Journal", "Rates", "BookPools", "BookZones", "BookCollection", "BookHistory" }) do
    if name == "Window" then fm.FadeTogether = function() end; fm.NewDialog = function(n, r) local f = CreateFrame("Frame", n); f:Hide(); fm.AddWindow(f, r); return f end end
    assert(loadfile(dir .. "/" .. name .. ".lua"))("PylosFishing", fm)
end
local weeks = { { day = "2026-12-20", time = 1, fish = 52, won = true, rares = { [88] = 2 }, mace = 1, bought = { [60] = 1 } }, { day = "2026-12-13", time = 1, fish = 12, rares = {} }, { day = "2026-12-06", fish = 0, rares = {} } }
fm.extra = { Day = function(_, format) return format and "server date" or "server day" end, NEEDED = 40, TASTY = 90, MACE = 91, RARE = { { fish = 88 } }, Weeks = function() return weeks end, Spans = function(w) if w.won then return 1400, 1700 end end,
    Rares = function() return { { fish = 88, reward = 60, caught = 2, bag = 0 } } end }
fm.settings = { State = function() return nil end, Reopen = function() end }
local book, db = fm.book, fm.db
-- what is seen: the texts of all lines on screen, a click on one
local function Plain(text) return (tostring(text or ""):gsub("|T.-|t ", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local j
local function Panes() local all = { j.full }; for _, p in ipairs(j.full.shown and j.full.inner or {}) do all[#all + 1] = p end; all[#all + 1] = j.box; for _, p in ipairs(j.box.shown and j.box.inner or {}) do all[#all + 1] = p end; all[#all + 1] = j.list; all[#all + 1] = j.detail; return all end
local function Rest() for _, p in ipairs(Panes()) do while p.shown and p.glide do p.scripts.OnUpdate(p, 0.05) end end end -- what folds has stopped
local function RowText(f)
    local out = {}
    if f.name and f.name.text then out[1] = Plain(f.name.text) end
    for _, c in ipairs(f.cells or {}) do if c.shown and c.text.shown then out[#out + 1] = Plain(c.text.text) end end
    for _, t in ipairs(f.tiles or f.stats and f.stats.shown and f.stats.tiles or {}) do if t.shown then out[#out + 1] = Plain(t.value.text) .. " " .. Plain(t.label.text) end end
    if f.title then out[#out + 1] = Plain(f.title.text) .. "/" .. Plain(f.sub.text) end
    if f.text and not f.cells then out[#out + 1] = Plain(f.text.text) end
    for _, b in ipairs(f.buttons or {}) do if b.shown then out[#out + 1] = (b.on and "<" or "[") .. b.label.text .. (b.on and ">" or "]") end end
    for _, card in ipairs(f.cards or {}) do if card.shown then out[#out + 1] = Plain(card.name and card.name.text or card.card.name) .. "=" .. Plain(card.count.text) end end
    return table.concat(out, " | ")
end
local function Page()
    Rest()
    local out = {}
    for _, pane in ipairs(Panes()) do
        if pane.shown then for _, f in ipairs(pane.shownLines) do assert(f.shown, "a drawn line is seen"); out[#out + 1] = RowText(f) end end
    end
    return "\n" .. table.concat(out, "\n") .. "\n"
end
local function Has(text, what) assert(Page():find(text, 1, true), (what or "") .. ": no '" .. text .. "' in" .. Page()) end
local function HasNot(text, what) assert(not Page():find(text, 1, true), (what or "") .. ": '" .. text .. "' in" .. Page()) end
local function Row(text, pane)
    Rest()
    for _, p in ipairs(pane and { pane } or Panes()) do
        if p.shown then for _, f in ipairs(p.shownLines) do if RowText(f):find(text, 1, true) then return f end end end
    end
    error("no line '" .. text .. "' in" .. Page())
end
local function Click(text, pane) local f = Row(text, pane); f.scripts.OnClick(f) end
local function Cell(line, text) for _, c in ipairs(Row(line).cells) do if c.shown and Plain(c.text.text) == text then return c.scripts.OnClick(c) end end error("no cell " .. text) end
local function View(name) for _, b in ipairs(j.views) do if b.shown and b.label.text:find(name, 1, true) == 1 then return b.scripts.OnClick(b) end end error("no view " .. name) end
local function Views() local out = {} for _, b in ipairs(j.views) do if b.shown and not b.label.text:find("^Layout") then out[#out + 1] = b.on and "<" .. b.label.text .. ">" or b.label.text end end return table.concat(out, " ") end
-- the box under a table, and its buttons
local function Box() return j.box.shown and j.box.shownLines[1] or nil end
local function Parts() local out = {} for _, b in ipairs(Box().buttons) do if b.shown then out[#out + 1] = b.on and "<" .. b.label.text .. ">" or b.label.text end end return table.concat(out, " ") end
local function Part(name) for _, b in ipairs(Box().buttons) do if b.shown and b.label.text == name then return b.scripts.OnClick(b) end end error("no part " .. name) end
local function Shut() book.Toggle(book.Route().entry) end -- as a click on its line
local function Map() for _, p in ipairs(j.box.inner) do for _, f in ipairs(p.shown and p.shownLines or {}) do if f.open then return f end end end end
local function Full(what) -- the map is as large as its side of the box
    local side, map = j.box.inner[2], Map(); eq(side.wide - 14, map.box.w, what .. ": as wide as its side"); eq(side.max, 0, what .. ": not too high"); assert(side.high - side.total <= 1, what .. ": nothing empty under it: " .. side.high - side.total)
end
local function Tab(key) for _, t in ipairs(j.tabs) do if t.key == key then return t.scripts.OnClick() end end end
local function Search(text) j.search:SetText(text); j.search.scripts.OnTextChanged(j.search) end
local title

-- opening: without the fish window, in a fight, in the middle of the screen
H.combat = true
fm.ToggleJournal()
j = book.Frame(); j.SetTitle = function(_, text) title = text end; book.Refresh()
eq(j.shown, true, "opens in a fight, without the fish window"); H.combat = false
eq(j.w .. "x" .. j.h, "840x600", "size"); eq(title, "Journal - Collection", "the first tab, the title says it"); eq(j.tabs[1].key .. " " .. j.tabs[2].key, "collection zones", "their order"); Tab("zones")
eq(#j.tabs, 3, "tabs")

-- the table of the zones: open water first, one line each, the others folded; heads sort
local function Order(...) local at, page = 0, Page(); for _, name in ipairs({ ... }) do local i = page:find("\n" .. name, 1, true); assert(i and i > at, name .. " out of order in" .. page); at = i end end
Order("Tanaris", "Feralas", "The", "Not fished yet"); HasNot("All zones", "no sum")
Has("Tanaris | 427c | 1176c | 3600s | 1 | 225", "open water, pools, time, sessions, safe skill"); Has("Feralas | - | - | 2400s | 2 | 300", "ten minutes say nothing"); local cells = Row("Tanaris").line.cells(); eq(cells[2].color, fm.list.GREY, "half an hour of pools: grey"); eq(cells[1].color, nil, "an hour of open water")
Has("Not fished yet (2)"); HasNot("Azshara", "folded")
Click("Not fished yet"); Has("Azshara | - | - | - | - | 300"); Has("Winterspring"); HasNot("Bay of Storms", "no sub-zones"); Click("Not fished yet"); HasNot("Azshara", "folded again")
Row("Zone | Open").scripts.OnClick(Row("Zone | Open")); Order("Feralas", "Tanaris", "The Barrens", "The Drowned City")
Cell("Zone | Open", "Safe from"); Order("Feralas", "Tanaris", "The Barrens", "The Drowned City") -- no number: last
Cell("Zone | Open", "Safe from"); Order("The Barrens", "Tanaris", "Feralas", "The Drowned City") -- the other way round, still last
Cell("Zone | Open", "Pools"); Order("Tanaris", "Feralas")
Search("  TAN "); Has("Tanaris"); HasNot("Feralas", "the search"); Search("azsh"); Has("Azshara", "found among the ones not fished"); Search("")

-- a zone: the table keeps the top with seven lines, the box under it fills the rest
eq(j.full.high .. " " .. tostring(j.box.shown), "522 false", "the table alone")
Click("Tanaris")
eq(title, "Journal - Tanaris", "title"); eq(Views(), "<Zones 4> Pools 1", "the tables"); eq(Parts(), "<Overview> Catches Places Gear", "its parts")
eq(j.full.shown and j.box.shown, true, "both"); eq(j.full.high .. " " .. j.box.high, "206 308", "how high"); eq(book.TABLE + 8 + book.BOX, book.HEIGHT, "to the end")
Has("Tanaris | 427c | 1176c | 3600s | 1 | 225", "with all its columns"); eq(Row("Tanaris", j.full).line.on, true, "marked")
Has("120c value per catch | 8% got away | 130 / 225 skill: catch / safe"); Has("Get a lure."); Has("Water | Gold/h | rare finds | counted\nOpen water | 427c | 7c | 3600s\nPools | 1176c | - | 20 pools"); Has("One pool gives 29c, you find 40 an hour. Pools pay off here from 15 an hour."); Has("item10 | 40 | 67%"); HasNot("item12", "no junk among the most caught"); do local side = j.box.inner[1]; side.offset = 400; book.Refresh(); end; Has("Port | 60 | 67%"); Has("(no sub-zone) | 40 | 50%")
eq(Map().map.id, 1, "its map"); eq(Map().map.item, nil, "with all its waters"); Full("zone"); Map().open.scripts.OnClick(); eq(j.map.shown, true, "the big one"); j.map.cross.scripts.OnClick(); eq(j.box.shown, true, "and back in the box")
Click("Feralas"); eq(title, "Journal - Feralas", "another line takes its place"); eq(Map().map.id, 2, "with its map")
Click("Feralas"); eq(title, "Journal - Zones", "clicked again: closed"); eq(j.box.shown, false, "no box"); eq(j.full.high, 522, "the whole table")
Click("Drowned"); eq(Parts(), "<Overview> Catches Places", "a zone without a map: no gear"); eq(j.box.inner[2].shown, false, "one side"); eq(j.box.inner[1].wide, 802 - 12, "over the whole width"); Shut()
-- all tables do the same: the tournaments, the sessions, the pools
do
    local function Opens(route, id, item, what)
        book.Go(route); local x = j.full.offset; Click(id, j.full); eq(j.box.shown and j.full.high, 206, what); Full(what); eq(Map().map.item, item, what .. ": what its map shows")
        for _, at in ipairs(j.full.places) do if at.line.on then assert(at.y >= j.full.offset and at.y + at.h <= j.full.offset + j.full.high, what .. ": its line is seen") end end
        Click(id, j.full); eq(j.box.shown, false, what .. ": closed")
    end
    fm.extra.MAP = 1
    Opens({ tab = "history" }, "Tanaris", nil, "session"); Opens({ tab = "history", view = "events" }, "server date", nil, "tournament"); Opens({ tab = "zones", view = "pools" }, "Big Wreckage", 10, "pool")
    Click("Big Wreckage"); View("Zones"); eq(j.box.shown, false, "another table")
end
-- the chosen line is there when the zones not fished yet are folded; the order goes on under the box
Click("Not fished yet"); Click("Tanaris"); Cell("Zone | Open", "Safe from"); Cell("Zone | Open", "Safe from"); Order("The Barrens", "Tanaris", "Feralas"); eq(j.box.shown, true, "sorted with the box open"); Cell("Zone | Open", "Time"); Shut(); Click("Not fished yet"); HasNot("Azshara")
book.Go({ tab = "zones", entry = 3 }); Has("Azshara |", "folded out for it"); Shut(); Click("Not fished yet")

-- catches: groups with sums, folded by a click; the camp buff
-- what the zone is known for and was not caught there: one without a card is not named
Click("Tanaris"); Part("Catches"); Has("Not caught here yet (2) | Each"); Has("???"); HasNot("item99", "a fish without a card")
Click("Not caught here yet"); HasNot("???", "folded"); Click("Not caught here yet"); Has("???")
book.Go({ tab = "zones", entry = 4, part = "loot" }); Has("Not caught here yet (3)"); Has("item10 | 7c", "a zone never fished: the fish with a card by name"); linked = {}; shift = true; Click("item10 | 7c"); shift = false; eq(table.concat(linked, ","), "10", "shift on a row: a link in the chat"); linked = {}
book.Go({ tab = "zones" })
Click("Tanaris"); Part("Catches")
Has("Fish (1) | 40 | 67% |  | 280c"); Has("Junk (1) | 15 | 25%"); Has("Containers (1)"); Has("item10 | 40 | 67% | 7c | 280c")
Click("Junk"); HasNot("item12", "folded"); Click("Junk"); Has("item12")
Has("<All catches> | [Uncommon Fishing]")
Row("All catches").buttons[2].scripts.OnClick(Row("All catches").buttons[2]); HasNot("casts, 50% caught", "no line over the table"); Has("item99 | 2"); HasNot("item10")
Row("All catches").buttons[1].scripts.OnClick(Row("All catches").buttons[1]); Has("item10")
eq(tip[1], nil, "no tooltip yet"); local r = Row("item10"); r.scripts.OnEnter(r); eq(tip[1], "item10", "tooltip")

-- places: three counters, one at a time, a line opens
do local at = book.Route(); book.Go({ tab = "zones", view = "zones", entry = at.entry }); Part("Places"); eq(book.Route().view, "zones", "a part leaves the table as it is"); book.Go(at) end
Part("Places"); Has("[Waters 0] | <Sub-zones 2> | [Pools 1]", "the first with something in it")
Has("Port | 60 | 67% | 225"); Click("Port"); Has("25% got away in the last 40 casts"); Has("item10 | 40 | 100%"); Click("Port"); HasNot("got away")
Row("Waters 0").buttons[3].scripts.OnClick(Row("Waters 0").buttons[3]); Has("Big Wreckage | 7 | 100%"); HasNot("Bobber")
Click("The Barrens"); eq(Parts():match("<(.-)>"), "Places", "the part stays")

-- gear: a zone, a sub-zone of its own, here
Part("Gear"); eq(fm.asked.map, 1413, "asked for that zone"); Has("four"); Click("Show all 9"); Has("every lure"); Click("Show all 9")
Has("four"); HasNot("<The Barrens>", "no sub-zone of its own: no buttons"); j.full:ScrollBy(1e6)
Click("Azshara"); Has("<Azshara> | [Bay of Storms]", "the zone and its sub-zone"); HasNot("Bay of Storms | ", "not in the list")
do local s = Row("[Bay of Storms]").buttons[2]; s.scripts.OnClick(s) end; Has("[Azshara] | <Bay of Storms>"); eq(fm.asked.sub, "Bay of Storms", "asked for the sub-zone"); eq(title, "Journal - Azshara: Bay of Storms", "title"); eq(Row("Azshara", j.full).line.on, true, "its zone is the chosen one")
Part("Overview"); eq(title, "Journal - Azshara", "the others are about the whole zone"); Part("Gear"); Has("<Bay of Storms>", "and back")
local b = Row("<Bay of Storms>").buttons[1]; b.scripts.OnClick(b); Has("<Azshara>"); eq(fm.asked.sub, nil, "the zone"); Click("Azshara", j.full); eq(title, "Journal - Zones", "closed")
-- folding glides: the lines come out from under theirs, cut by a slot, and the ones below make room; back the same way
do
    book.Go({ tab = "zones", entry = 1, part = "loot" })
    local pane = j.box.inner[1]
    local function Slots() local n = 0; for _, at in ipairs(pane.blend or {}) do if at.slot then n = n + 1 end end return n end
    local function Top(text) for _, at in ipairs(pane.blend or pane.places) do if at.line.head == text then return at.y - pane.offset end end end
    local low, all, n = Top("Junk"), pane.total, #pane.places
    Click("Fish (1)", pane); assert(pane.glide, "it closes slowly"); eq(#pane.places, n - 1, "the new layout"); eq(Slots(), 1, "one line on its way"); eq(Top("Junk"), low, "it begins where it was")
    local before = low
    for _ = 1, 4 do pane.scripts.OnUpdate(pane, 0.05); assert(Top("Junk") < before, "up"); before = Top("Junk") end
    local cut = 0; for _, f in ipairs(pane.shownLines) do if f.holder ~= pane.canvas then cut = cut + 1 end end; assert(cut <= 1, "cut by its slot")
    j.scripts.OnUpdate(j, 5); assert(pane.glide, "the drawing of every second waits")
    pane.scripts.OnUpdate(pane, 0.05); eq(pane.glide, nil, "done"); eq(pane.scripts.OnUpdate, nil, "nothing runs on"); eq(Top("Junk"), low - 26, "one line higher"); eq(pane.total, all - 26, "shorter")
    Click("Fish (1)", pane); eq(Top("Junk"), low - 26, "open: from there"); pane.scripts.OnUpdate(pane, 0.05); cut = 0; for _, f in ipairs(pane.shownLines) do if f.holder ~= pane.canvas then cut = cut + 1 end end; eq(cut, 1, "cut by its slot")
    Rest(); eq(Top("Junk"), low, "down again"); for _, f in ipairs(pane.shownLines) do eq(f.holder, pane.canvas, "all in the canvas again") end
end
-- hidden while it still glides: the drawing of every second goes on
book.Go({ tab = "zones" }); Click("Not fished yet"); assert(j.full.glide, "glides"); book.Go({ tab = "collection" }); book.Go({ tab = "zones" }); Rest(); book.Go({ tab = "zones", entry = 1 }); j.list.glide = {}
do local lines = j.full.lines; j.scripts.OnUpdate(j, 1.1); assert(j.full.lines ~= lines, "drawn again"); j.list.glide = nil end
book.Go({ tab = "zones", entry = "3:1227", part = "gear" }); eq(title, "Journal - Azshara: Bay of Storms", "title")
Click("Azshara", j.full); eq(title, "Journal - Zones", "its zone closes it")
fm.ToggleJournal(); eq(j.shown, false, "closed")
fm.OpenSkillCheck(); eq(fm.asked, "here", "the zone block: where you stand"); eq(title, "Journal - Azshara: Bay of Storms", "title"); eq(Parts():match("<(.-)>"), "Gear", "gear")
whereID, whereName, subText = 1, "Tanaris", ""; book.Refresh(); eq(title, "Journal - Tanaris", "it goes with you"); eq(Row("Tanaris", j.full).line.on, true, "marked in the table")
Part("Overview"); Has("120c value per catch", "and has the numbers of the zone"); Part("Gear")
fm.OpenSkillCheck(); eq(j.shown, false, "a second click closes"); fm.OpenSkillCheck(); Click("Tanaris", j.full); eq(title, "Journal - Zones", "its line closes the box")

-- the map lies over the page: as high as the body, a choice of zones in place of the search; its cross or Escape takes it off
local function Cross() j.map.cross.scripts.OnClick() end
local function Big() Part("Overview"); Map().open.scripts.OnClick() end
Click("The Barrens"); Big()
eq(j.map.shown, true, "map"); eq(j.map.width .. "x" .. j.map.h, "783x522", "as high as the body"); eq(j.w .. "x" .. j.h, "840x600", "the window stays as it is"); eq(j.search.shown, false, "no search"); eq(j.box.shown or j.full.shown, false, "no table")
eq(j.choose.text, "The Barrens", "the choice"); assert(j.map.map.waters, "its waters")
j.choose:GenerateMenu(); eq(#j.choose.radios .. "/" .. j.choose.columns, "5/1", "list of the zones")
for _, r in ipairs(j.choose.radios) do eq(r.selected, r.text == "The Barrens", "the shown one is marked: " .. r.text) end
j.choose:Choose("Winterspring"); eq(title, "Journal - Winterspring", "another zone"); eq(j.map.map.waters ~= nil, fm.water.Of(4) ~= nil, "a zone without shapes has a map too")
Cross(); eq(title, "Journal - The Barrens", "closed: all is as it was"); eq(j.box.shown, true, "with its box")
book.OpenMap(1413); eq(fm.CloseTopWindow() and j.shown, true, "Escape takes off the map"); eq(j.map.shown, false, "only that"); eq(j.box.shown, true, "the box is there")
Big(); Tab("zones"); eq(j.map.shown, false, "its own tab closes it too"); eq(title, "Journal - The Barrens", "on the same page")
Big(); j:Hide(); book.Open(); eq(j.map.shown, false, "not there when the journal opens again"); book.OpenMap(9999); eq(j.map.shown, false, "no such zone"); eq(fm.JournalState().over, nil, "nothing to close")
book.Go({ tab = "zones", entry = 4 }); Has("- value per catch | - got away"); HasNot("Most caught", "nothing counted")
-- the fish to look for: those with a card; it stays with another zone that has it
Big(); eq(j.map.filter.shown, true, "the choice"); eq(j.map.filter.text, "All fish", "all of them first"); eq(j.map.map.item, nil, "nothing stands out")
local function Names() j.map.filter:GenerateMenu(); local names = {}; for i, r in ipairs(j.map.filter.radios) do names[i] = Plain(r.text) end return table.concat(names, ", ") end
eq(Names(), "All fish, item10", "one without a card is not named"); j.map.filter:Choose("item10")
eq(j.map.map.item, 10, "chosen"); eq(Plain(j.map.filter.text), "item10", "it says so"); eq(j.map.map.id, 4, "the same zone")
j.choose:Choose("Tanaris"); eq(j.map.map.id .. "/" .. j.map.map.item, "1/10", "goes along")
eq(Names(), "All fish, item10  40 caught, item50  5 caught", "the most caught first, containers too")
j.map.filter:Choose("All fish"); eq(j.map.map.item, nil, "all again"); Cross(); eq(title, "Journal - Winterspring", "closed: the zone it was opened from")
book.Go({ tab = "zones", entry = 4 })

-- the collection
Tab("collection"); eq(title, "Journal - Collection", "another tab"); eq(j.box.shown, false, "without a box")
eq(Views(), "<Fish 3> Trophies 0 Containers 1", "views"); Has("1/3 collected | 1 Bronze | 0 Silver | 0 Gold | 0 Mithril | 0 Thorium | 0 Arcanite"); Has("item10=57/75 | ???= | ???=")
Search("item10"); HasNot("???", "one not caught has no name to find"); Search("zzz"); Has("Nothing found."); Search("")
do -- a tile over the cards: only those of its level, a second click all again
    local function Tile(i) return Row("1/3 collected").tiles[i] end
    Tile(2).scripts.OnClick(Tile(2)); Has("item10=57/75"); HasNot("???=", "only the bronze ones"); eq(Tile(3).click, nil, "none of silver: nothing to choose")
    Tile(1).scripts.OnClick(Tile(1)); HasNot("???=", "all that were caught"); Tile(1).scripts.OnClick(Tile(1)); Has("item10=57/75 | ???= | ???=")
    Tile(2).scripts.OnClick(Tile(2)); Tab("zones"); Tab("collection"); HasNot("???=", "back: still chosen"); Tile(2).scripts.OnClick(Tile(2))
end
local cards = Row("item10=57"); cards.cards[1].scripts.OnClick(cards.cards[1])
Has("7c average price | 6:00 - 24:00 bites | 20.12. first in Tanaris", "the numbers"); shift = true; cards = Row("item10=57"); cards.cards[1].scripts.OnClick(cards.cards[1]); eq(table.concat(linked, ","), "10", "shift: a link in the chat"); shift = false; Has("Zones 3/4", "still open"); Has("Zones 3/4 | Caught | Pools\n"); Has("Tanaris | 40 | 3 places\n"); Has("Feralas | 9 | 6 own\n"); Has("The Barrens | 8 | -\n", "not to be shown there: no map")
Has("Winterspring | - | 1 place\n", "not caught there yet")
local function Fills() local side, map = j.full.inner[2]; for _, f in ipairs(side.shownLines) do map = f.open and f or map end; eq(side.wide - 14, map.box.w, "the map as wide as its side"); eq(side.max, 0, "not too high"); for _, f in ipairs(side.shownLines) do if f.tiles then local n = 0; for _, t in ipairs(f.tiles) do if t.shown then n = n + 1 end end; eq(math.floor(n * (f.tiles[1].w + 8) - 8 + 0.5), map.box.w, "the tiles as wide as the map") end end; assert(side.high - side.total <= 1, "nothing empty under it: " .. side.high - side.total) end
local function Small() for _, f in ipairs(j.full.inner[2].shownLines) do if f.open then return f end end end
eq(Small().map.id .. " " .. Small().map.item, "1 10", "the map of the first zone, with the fish"); eq(Row("Tanaris | 40").back.shown, true, "its line is marked"); Fills(); do GetCursorPosition = function() return 0, 0 end; local clicked, Was = nil, fm.water.Click; fm.water.Click = function(row) clicked = row end; local b = Small().box; b.scripts.OnMouseDown(b, "LeftButton"); b.scripts.OnMouseUp(b, "LeftButton"); eq(clicked, Small(), "a click opens the tooltip of what is there"); eq(j.map.shown, false, "not the large map"); fm.water.Click = Was end
Click("The Barrens | 8"); eq(Small().map.id, 1, "nothing to show there")
Click("Feralas | 9"); eq(Small().map.id, 2, "a click on another zone"); eq(Row("Tanaris | 40").back.shown, false, "no more"); eq(j.full.shown, true, "still the box")
eq(title .. Views(), "Journal - Collection<Fish 3> Trophies 0 Containers 1", "the same page"); Has("item10=57/75 | ???= | ???=", "with its cards"); eq(j.list.shown or j.detail.shown or j.box.shown, false, "nothing beside it")
local function Sign() local f = Row("Tanaris | 40").folder; f.scripts.OnClick(f) end
Click("Tanaris | 40"); HasNot("Port", "a click on the line does not fold"); Sign(); Has("Port | 30"); Has("(no sub-zone) | 10"); eq(Row("Port").folder == nil or not Row("Port").folder.shown, true, "nothing to fold there"); Sign(); HasNot("Port")
Click("Winterspring"); Small().open.scripts.OnClick(); eq(title, "Journal - Winterspring", "the map of the zone"); eq(book.Route().tab, "collection", "over the collection"); eq(j.map.map.item, 10, "with the fish chosen"); Cross(); Has("Zones 3/4")
Click("Feralas | 9"); Small().open.scripts.OnClick(); eq(j.map.map.item, 10, "the fish is chosen"); eq(j.map.map.id, 2, "in that zone");
Cross(); Has("Zones 3/4", nil);
cards = Row("item10=57").cards; cards[2].scripts.OnClick(cards[2]); Has("Zones 0/2 | Caught | Pools\n", "one not caught: the same box"); Has("Tanaris | - | -\n"); Has("Winterspring | - | -\n"); Has("- average price | any time bites | - first caught", "only the time"); HasNot("item99", "no name"); HasNot("Catch this fish once")
Click("Tanaris"); eq(Small().map.id, 1, "the zone"); eq(Small().waterShows, nil, "without its waters"); eq(Small().open.shown, false, "not to be enlarged"); Fills()
eq(#Small().map.places, 0, "nor its pools"); eq(not Small().note or not Small().note.shown, true, "and no note")
Click("Winterspring"); eq(Small().map.id, 4, "another zone")
cards = Row("item10=57").cards; cards[1].scripts.OnClick(cards[1]); eq(Small().open.shown, true, "a caught one: to be enlarged again"); cards = Row("item10=57").cards; cards[2].scripts.OnClick(cards[2])
do local real = fm.zoneFish; fm.zoneFish = {}; book.Refresh(); Has("Catch this fish once to unlock its card.", "no zone known"); fm.zoneFish = real; book.Refresh() end
cards = Row("item10=57").cards
cards[2].scripts.OnClick(cards[2]); HasNot("Catch this fish once", "a second click closes it"); View("Containers"); Has("item50=5/25"); local box = Row("item50="); box.cards[1].scripts.OnClick(box.cards[1]); Has("Inside | 4 opened"); Has("item500 | 75.0%"); Has("- value per opening", "no amounts known"); db.boxContents = { [50] = { opened = 4, copper = 20, [500] = 6 } }; book.Refresh(); Has("15c value per opening", "coins and items, not its own price"); db.boxContents = nil; book.Refresh()
Cell("Tanaris | 5", "Map"); eq(j.map.map.item, 50, "a container is chosen too"); Cross(); Has("Inside | 4 opened")
eq(Views(), "Fish 3 Trophies 0 <Containers 1>", "among the containers")
do -- the box has two sides, each scrolls for itself, the head of the left one stays
    local real, hold = fm.ContainerContents, { opens = 4, list = {} }
    fm.ContainerContents = function() return hold end
    for i = 1, 40 do hold.list[i] = { id = 700 + i, text = i .. "%" } end
    book.Refresh(); local left, right, top = unpack(j.full.inner)
    eq(#left.places, 40, "all of them"); eq(left.max > 0, true, "it scrolls"); eq(right.max, 0, "the other has room")
    left:ScrollBy(200); eq(left.offset, 200, "scrolled"); Has("Inside | 4 opened", "its head stays"); Has("Zones 1 | Caught", "the zones beside it"); Has("Tanaris | 5 | Map"); eq(j.full.offset, j.full.locked, "not the cards")
    book.Refresh(); eq(left.offset, 200, "stays"); eq(top.shown, true, "a head"); eq(left.high + 24, top.high + left.high, "under it")
    hold.list = {}; book.Refresh(); HasNot("Inside"); Has("Zones 1 | Caught"); fm.ContainerContents = real; book.Refresh()
end
do -- 14 cards in three rows, the details under the row
    local real, many = fm.Cards, {}
    for i = 1, 14 do many[i] = { id = i == 1 and 10 or 100 + i, n = 60 - i } end
    fm.Cards = function() return many end
    local function Card(id) for _, f in ipairs(j.full.shownLines) do for _, c in ipairs(f.cards or {}) do if c.shown and c.card.id == id then return c end end end error("no card " .. id) end
    local function Press(id) if not pcall(Card, id) then j.full:ScrollBy(-1e6) end if not pcall(Card, id) then j.full:ScrollBy(1e6) end Card(id).scripts.OnClick(Card(id)) end
    local function At() local out = {}; for i, at in ipairs(j.full.places) do if at.class == "cards" then out[#out + 1] = "row" elseif at.class == "panel" then out[#out + 1] = "panel" end end return table.concat(out, " ") end
    local function Panel() for i, at in ipairs(j.full.places) do if at.class == "panel" then return at, j.full.places[i - 1] end end end
    for i = 15, 60 do many[i] = { id = 100 + i, n = 100 - i } end; for i = 1, 14 do many[i].n = 120 - i end; many[1].n = 120
    Tab("zones"); book.Go({ tab = "collection" }); Rest(); local rows = "row row row row row row row row row row"; eq(At(), rows, "ten rows")
    j.full:ScrollBy(130); Press(114); assert(j.full.glide, "it folds out"); Rest(); eq(At(), "row row row panel row row row row row row row", "after the whole row")
    local panel, row = Panel(); eq(j.full.offset, row.y, "its row at the top"); eq(panel.y + panel.h, row.y + j.full.high, "the box fills the rest"); eq(Card(114).stem.shown, true, "marked"); eq(Card(113).stem.shown, false, "the only one")
    j.full:ScrollBy(500); eq(j.full.offset, row.y, "the wheel does not move the cards"); eq(j.full.bar.shown, false, "no bar"); book.Refresh(); eq(j.full.offset, row.y, "stays")
    Press(113); eq(j.full.glide, nil, "another one of the row takes its place at once"); eq(Panel().line.of, 113, "its details"); eq(j.full.offset, row.y, "the row stays")
    Press(113); assert(j.full.glide, "the card itself closes it"); Rest(); eq(At(), rows, "closed"); eq(j.full.offset, 130, "where it was before")
    j.full:ScrollBy(1e6); local at = j.full.offset; Press(160); Rest(); eq(j.full.offset, select(2, Panel()).y, "the last row too"); Press(160); Rest(); eq(j.full.offset, at, "the card itself closes it too")
    j.full:ScrollBy(-1e6); j.full:ScrollBy(30); Press(10); Rest(); local high = panel.h; panel, row = Panel(); eq(j.full.offset, row.y, "the first row goes to the top too"); eq(panel.h, high, "the same box")
    eq(j.full.inner[1].high, panel.h - 44, "its own room to scroll")
    Small().open.scripts.OnClick(); eq(j.full.shown, false, "the map"); Cross(); eq(j.full.offset .. " " .. Panel().line.of, "58 10", "closed: the box is still open")
    fm.ReopenJournal(fm.JournalState()); eq(Panel().line.of, 10, "after a reload too"); Press(10); Rest(); eq(j.full.offset, 30, "and closed as it was before")
    Tab("zones"); Tab("collection"); eq(j.full.offset, 30, "another tab between")
    for i = #many, 15, -1 do many[i] = nil end; for i = 1, 14 do many[i].n = 60 - i end; book.Refresh(); Press(10); Rest()
    -- from gold up rays behind the icon, brighter with the metal; the frame of a card that has none does not
    Press(10); Rest(); many[1].n, many[2].n = 500, 499; book.Refresh(); local gold = Card(10); eq(gold.rays[1].shown and gold.rays[2].shown, true, "gold"); eq(Card(102).rays, nil, "silver"); eq(Card(102).scripts.OnUpdate, nil, "rests")
    local was = H.now; H.now = 5 * 9 - 3.7; gold.scripts.OnUpdate(gold); assert(math.abs(gold.rays[1].alpha - 0.12) < 0.001, "faint"); H.now = H.now + 2.5; gold.scripts.OnUpdate(gold); assert(math.abs(gold.rays[1].alpha - 0.30) < 0.001, "brightest")
    many[1].n = 1000; book.Refresh(); assert(gold.rays[1].alpha > 0.35, "mithril: brighter"); H.now = was
    many[1].n = 50; many[2].n = 500; book.Refresh(); eq(gold.rays[1].shown, gold.card.id == 102, "they go with the card"); eq(gold.scripts.OnUpdate ~= nil, gold.card.id == 102, "and stop")
    -- the stars: how many of three, and what is next
    local star = fm.parts.Star; fm.parts.Star = function(t, on) t.lit = on end
    local function Stars(id) local n = 0; for _, t in ipairs(Card(id).stars) do if t.shown and t.lit then n = n + 1 end end return n .. " " .. Card(id).count.text end
    for _, at in ipairs({ { 24, "0 24/25" }, { 60, "2 60/75" }, { 75, "3 75/100" }, { 640, "1 640/750" }, { 5000, "0 5000/7500" }, { 15000, "3 15000" } }) do many[1].n = at[1]; book.Refresh(); eq(Stars(10), at[2], "stars") end
    many[2].n = 0; many[2].tier = nil; book.Refresh(); eq(Card(102).stars[1].shown, false, "locked: no stars"); fm.parts.Star = star
    many[15] = { id = 203, n = 3 }; book.Refresh(); eq(pcall(Card, 203), false, "a rare fish: not among the others"); View("Trophies"); eq(Views(), "Fish 14 <Trophies 1> Containers 1", "a table of its own"); Has("1/1 collected | 0 Bronze | 0 Silver | 1 Gold")
    eq(tostring(Card(203).stars[1].shown) .. tostring(Card(203).holes[1].shown) .. Card(203).count.text, "falsefalse3/5", "its own steps, no stars"); Press(203); Rest(); eq(Panel().line.of, 203, "its box"); Press(203); Rest(); View("Fish"); many[15] = nil
    many[1].n = 45; book.Refresh(); if Panel() then Shut(); Rest() end
    Press(10); Rest(); eq(j.full.offset > 0, true, "in a later row"); Fills()
    eq(Small().map.item, 10, "with the fish"); local on = fm.spots.OnMap; fm.spots.OnMap = function() return {} end; book.Refresh()
    eq(Small().map.item, nil, "no map knows it (a trophy fish): the zone with all its waters"); Fills(); fm.spots.OnMap = on
    fm.Cards = real; Tab("collection"); View("Containers")
end
Tab("zones"); View("Pools"); Has("Pool | per pool | Catches/pool | Gold/h | Pools\nBig Wreckage | 29c | 2.0 | 1176c | 2"); Click("Big Wreckage"); eq(title, "Journal - Big Wreckage", "title"); Has("Zones 1 | per pool | Pools\nTanaris | 29c | 2"); Has("In one pool | Value | on average\nitem10 | 28c | 4.0\nitem12 | 1c | 0.2")
do -- not counted with its time yet: what there ever was, from ten pools on
    local rates, spots = fm.db.fishRates, fm.db.poolSpots; fm.db.fishRates = {}; book.Refresh(); Has("Big Wreckage | - | 3.5 | - | 2"); Has("Tanaris | - | 2"); Has("Too few of them fished yet.")
    fm.db.poolSpots = { [1] = { { name = "Big Wreckage", n = 40, visits = 10 } } }; book.Refresh(); Has("Big Wreckage | 5c | 4.0 | - | 10"); Has("item10 | 4c | 0.6"); fm.db.fishRates, fm.db.poolSpots = rates, spots
end

-- the choice over the history: what is ticked holds together, pools or open water
do
    Tab("history"); Tab("history"); local J, C = fm.db.journal, j.choose; eq(C.shown and C.text, "All sessions", "nothing ticked"); eq(j.search.shown, true, "beside the search")
    J[1].poolCatches, J[1].openCatches, J[3].openCatches = 20, 10, 12; C:GenerateMenu(); eq(C.radios[1].kind .. #C.radios, "check3", "to tick")
    C:Choose("Over 20"); eq(C.text, "Over 20 minutes", "its name"); Has("Tanaris | 01.12"); Has("Feralas | 02.12 10:00"); HasNot("Feralas | 02.12 11:00", "ten minutes")
    C:Choose("Mainly pools"); eq(C.text, "Over 20 minutes, Mainly pools", "both"); Has("Tanaris | 01.12"); HasNot("Feralas |", "not known"); C:Choose("Mainly open"); eq(C.text, "Over 20 minutes, Mainly open water", "not both"); Has("No session fits.")
    Has("not known for every older session"); C:Choose("Over 20"); Has("Feralas | 02.12 11:00"); HasNot("Tanaris |"); C:GenerateMenu(); eq(C.radios[3].selected and not C.radios[1].selected and not C.radios[2].selected, true, "marked")
    View("Tournaments"); eq(C.shown, false, "not for these"); View("Sessions"); C:Choose("Mainly open"); eq(C.text, "All sessions", "none again"); Has("Tanaris | 01.12"); J[1].poolCatches, J[1].openCatches, J[3].openCatches = nil, nil, nil; Tab("zones")
end

-- the history: every session, its page; the tournaments
Tab("history"); Tab("history"); eq(Views(), "<Sessions 3> Tournaments 2", "views")
for _, field in ipairs({ "at", "key", "took", "perHour" }) do eq(fm.db.journal[1][field], nil, "not written into the saved entry: " .. field) end
Order("Feralas | 02.12 11:00", "Feralas | 02.12 10:00", "Tanaris")
Has("Feralas | 02.12 10:00 | 1800s | 250yd | 3600c | 7200c | - | 9 | 500c"); Has("Tanaris | 01.12 10:00 | 3600s | - | 3600c | 3600c | - | 30 | -")
fm.db.journal[2].places = { { x = 0.5, y = 0.5, casts = 9, poolCatches = 11, openCatches = 1 } }; book.Refresh(); Has("7200c | 92% | 9 |"); eq(table.concat(Row("Feralas | 02.12 10:00").line.tip, ", "), "11 from a pool, 1 from open water", "the numbers in its tooltip"); fm.db.journal[2].places = nil; book.Refresh()
do -- at pools and in open water apart, beside what is usual there
    local e = fm.db.journal[1]; e.poolSecs, e.openSecs, e.places = 900, 2700, { { poolCatches = 5, openCatches = 25, pools = { ["Big Wreckage"] = { [10] = 50 } }, open = { [10] = 30 } } }
    book.Refresh(); Click("Tanaris"); Has("3600c | 25% | 30 |"); Has("This session | Time | Catches | Gold/h | usual here\nPools | 900s | 5 | 1400c | 1176c\nOpen water | 2700s | 25 | 280c | 427c")
    e.poolSecs, e.places = nil, nil; book.Refresh(); HasNot("Pools | "); Shut(); e.openSecs = nil; book.Refresh()
end
Cell("Zone | Date", "Used up"); Order("Feralas | 02.12 10:00", "Feralas | 02.12 11:00", "Tanaris"); Cell("Zone | Date", "Date"); Order("Feralas | 02.12 11:00", "Feralas | 02.12 10:00", "Tanaris")
Click("Feralas | 02.12 10:00"); Has("3100c left over | 0 got away | 18 catches per hour"); Has("item10 | 9 | 100%"); Has("Used up | 500c"); Has("item70 | 2 |  | 500c"); eq(Map().map.id, 2, "the map of its zone")
eq(Map().map.waters, nil, "empty"); eq(Map().note.shown, true, "an old one: no places known"); fm.db.journal[2].places = { { x = 0.5, y = 0.5, casts = 10 } }; book.Refresh()
eq(#Map().map.places, 1, "where you fished"); eq(Map().note.shown, false, "no note"); Map().open.scripts.OnClick(); eq(j.map.shown and #j.map.map.places, 1, "the same large"); eq(j.map.map.waters, nil, "empty too"); eq(j.map.filter.shown or j.choose.shown, false, "nothing to choose")
eq(title, "Journal - Feralas, 02.12 10:00", "its title"); book.Refresh(); eq(j.map.shown, true, "it stays"); Cross(); eq(j.box.shown, true, "back to the box"); fm.db.journal[2].places = nil; book.Refresh()
fm.db.journal[2].items[50], fm.db.journal[2].opened = 3, { [50] = { n = 2, copper = 30, items = { [500] = 4, [501] = 1 } }, [51] = { n = 1, copper = 0, items = { [502] = 2 } } }; book.Refresh()
Has("item50 (2 opened) | 3 | 25% | 72c"); HasNot("Coins |", "what came out is folded in"); Click("item50 "); Has("Coins |  |  | 30c"); Has("item500 | 4 |  | 28c"); HasNot("item502", "each for itself"); Has("item51 (1 opened) | 0 | 0% | 14c")
Click("item50 "); HasNot("item500 |", "and in again"); fm.db.journal[2].items = {}; book.Refresh(); Has("item50 (2 opened) | 0 | 0%", "nothing caught, but opened"); fm.db.journal[2].items, fm.db.journal[2].opened = { [10] = 9 }, nil; book.Refresh()
fm.session = { id = 3, date = "03.12", zone = "Tanaris", mapID = 1, casts = 1, catches = 0, items = {}, elapsed = 10, real = 10 }
book.Refresh(); eq(title, "Journal - Feralas, 02.12 10:00", "a new session does not move the box"); fm.session = nil
View("Tournaments"); Has("2 attended | 1 won | 1700s fastest win"); Has("Won in 1700s | 52 | 1400s | 1700s"); Has("No win | 12"); eq(#j.full.shownLines[2].prizes, 1, "the rare fish")
-- the days are the server's: the name of a week, and which one is today's (still on)
weeks[4] = { day = "server day", time = 1, fish = 7, rares = {} }; fm.extraWindow = { END = 200, ServerNow = function() return nil, 100 end }
book.Refresh(); Has("server date"); Has("7/40 fish"); weeks[4], fm.extraWindow = nil, nil; book.Refresh()
Click("Won in"); Has("item88 | 2"); Has("item60 | 1"); Has("item91 | 1"); Has("52 Tastyfish | 1400s to 40 fish | 1700s to the win"); eq(Views(), "Sessions 3 <Tournaments 2>", "over the table"); Shut()

-- a tab comes back to its box; a click on the open one closes it
Tab("zones"); eq(title, "Journal - Big Wreckage", "where it was left"); eq(j.box.shown, true, "with its box"); Tab("zones"); eq(title, "Journal - Zones", "its table"); if Views() ~= "<Zones 4> Pools 1" then View("Zones") end
-- the last page of all is there at the next opening
Tab("zones"); Tab("zones"); Click("Tanaris"); fm.ToggleJournal(); fm.ToggleJournal(); eq(title, "Journal - Tanaris", "the last page")
-- never the settings: the collection, also while they are open
book.Add{ key = "settings", name = "Settings", order = 6, Page = function() return { full = {} } end }
book.OpenTab("settings"); eq(title, "Journal - Settings", "open"); fm.ToggleJournal(); eq(j.shown, true, "not closed"); eq(title, "Journal - Collection", "the journal instead")
book.OpenTab("settings"); book.Close(); fm.ToggleJournal(); eq(title, "Journal - Collection", "closed with the settings open"); fm.ToggleJournal(); eq(j.shown, false, "the next click closes")
book.Open({ tab = "zones", entry = 1 })

-- the wheel goes by pixels, the place stays while the page is drawn again, the bar only where it is needed
for i = 1, 40 do db.zoneStats["x" .. i] = { name = "X" .. i, casts = 1, catches = 0, items = {} } end
Tab("zones"); Rest(); eq(j.full.bar.shown, true, "more than fit"); j.full.scripts.OnMouseWheel(j.full, -1); eq(j.full.offset, 52, "two lines"); book.Refresh(); eq(j.full.offset, 52, "stays")
assert(#j.full.shownLines <= math.ceil(book.HEIGHT / 24) + 1, "only what is seen has frames: " .. #j.full.shownLines)
j.full:ScrollBy(1e6); eq(j.full.offset, j.full.total - j.full.high, "to the end"); Click("X9"); eq(j.box.shown and j.full.offset <= j.full.total - 206, true, "its line under the head or over the box"); Shut(); eq(j.full.offset, j.full.total - j.full.high, "closed: where it was")
do -- a line further down: seen over the box, another one does not move the table, closed it is where it was
    local function Seen() for _, at in ipairs(j.full.places) do if at.line.on then return at.y >= j.full.offset and at.y + at.h <= j.full.offset + j.full.high end end end
    j.full:ScrollBy(-1e6); local low = {}; for _, at in ipairs(j.full.places) do if at.y > 300 then low[#low + 1] = at.line end end
    low[1].click(); eq(Seen(), true, "seen"); local at = j.full.offset; assert(at > 0, "scrolled"); j.full:ScrollBy(-26); at = j.full.offset
    for _, p in ipairs(j.full.places) do if p.y >= at + 26 then p.line.click() break end end; eq(j.full.offset, at, "stays")
    fm.ReopenJournal(fm.JournalState()); eq(Seen(), true, "after a reload too"); Shut(); eq(j.full.offset, 0, "closed: where it was")
end
j.full:ScrollBy(-1e6); for i = 1, 40 do db.zoneStats["x" .. i] = nil end; book.Refresh(); eq(j.full.bar.shown, false, "no bar")

-- Escape: one window for one press, the topmost first
eq(#UISpecialFrames, 1, "one frame for the game to hide")
local standIn = _G["frame_" .. UISpecialFrames[1]]
local function Escape() standIn:Hide(); H.advance(0) end
local ask = fm.NewDialog("AskTest", fm.RANK_ASK); ask:Show()
fm.Pick({ title = "T", items = { { key = 1, name = "one" } }, pick = function() end })
local pick = frame_PylosFishingPick
local function PickRow(text) for _, f in ipairs(pick.list.shownLines) do if RowText(f):find(text, 1, true) then return f end end end
eq(standIn.shown, true, "listening")
Escape(); eq(pick.shown, false, "the choice first"); eq(ask.shown and j.shown, true, "nothing else")
Escape(); eq(ask.shown, false, "then the question"); eq(j.shown, true, "not the journal")
Escape(); eq(j.shown, false, "then the journal"); eq(standIn.shown, false, "nothing left: Escape is the game's again")
-- hidden and shown again within the same press: no second window goes
fm.ToggleJournal(); ask:Show(); standIn:Hide(); eq(standIn.shown, false, "not back in the same press"); H.advance(0); eq(standIn.shown, true, "but after it"); eq(j.shown, true, "journal open")
-- the start of immersion mode closes the game's windows, not ours
fm.keepWindows = true; standIn:Hide(); fm.keepWindows = false; H.advance(0); eq(j.shown and standIn.shown, true, "still open, still listening")
eq(fm.CloseTopWindow(), true, "in immersion mode the button asks here"); eq(fm.CloseTopWindow(), false, "nothing open: it ends")

-- the choice: a search from twelve on, Enter takes the first; a confirmation runs only on yes
local many, got = {}, nil
for i = 1, 14 do many[i] = { key = i, name = "Mount " .. i } end
fm.Pick({ title = "Mount", items = many, chosen = 3, pick = function(item) got = item.key end })
eq(pick.search.shown, true, "search"); eq(PickRow("Mount 3").line.on, true, "the chosen one"); pick.search:SetText("t 14"); pick.search.scripts.OnTextChanged(pick.search); pick.search.scripts.OnEnterPressed(); eq(got, 14, "Enter"); eq(pick.shown, false, "closed")
-- the game's dropdown: a long list stands in columns, with icon and note
do
    local long, took = {}, nil; for i = 1, 43 do long[i] = { key = i, name = "Zone " .. i, icon = i == 2 and "fish" or nil, note = i == 2 and "9 caught" or nil } end
    local d = fm.list.Dropdown(j); d.Write("Zone 3", function() return long, 3, function(item) took = item.key end end); d:GenerateMenu()
    eq(d.columns, 3, "43 in three columns"); eq(d.radios[3].selected and not d.radios[4].selected, true, "marked"); eq(d.radios[2].text, "|Tfish:16:16|t Zone 2  |cff9999999 caught|r", "icon and note")
    d:Choose("Zone 43"); eq(took, 43, "taken")
end
local runs = 0
fm.Ask({ title = "Erase", text = "All?", yes = "Erase", run = function() runs = runs + 1 end }); eq(pick.text.shown and not pick.list.shown, true, "a question"); pick.no.scripts.OnClick(pick.no); eq(runs, 0, "no")
fm.Ask({ title = "Erase", text = "All?", yes = "Erase", run = function() runs = runs + 1 end }); pick.yes.scripts.OnClick(pick.yes); eq(runs .. tostring(pick.shown), "1false", "yes")

-- size and place: the middle stays, never larger than the screen
local point; j.SetPoint = function(_, p, _, _, x, y) point = p .. " " .. x .. " " .. y end
db.journalScale = 130; book.Place(); eq(j.scale, 1.3, "the option"); root.w, root.h = 1024, 768; book.Place(); assert(j.scale < 1.16, "a small screen: " .. j.scale); root.w, root.h, db.journalScale = 1820, 1024, 80
book.Place(); j.GetCenter = function() return 1000, 500 end; j.scripts.OnDragStop(); eq(fm.char.journalPos[1] .. " " .. fm.char.journalPos[2], "-110 -112", "saved: the middle, in units of the screen"); eq(point, "CENTER -137.5 -140", "in its own units")
fm.char.journalPos = nil; book.Place(); eq(point, "CENTER 0 0", "forgotten: the middle"); db.journalScale = nil; book.Place()

-- the option journalDock: the game places the journal, in a fight and in immersion mode it stands on its own
do
    local log, room = {}, true
    ShowUIPanel = function(f) assert(not H.combat, "blocked"); log[#log + 1] = "show"; if room then f:Show() end end
    HideUIPanel = function(f) assert(not H.combat, "blocked"); log[#log + 1] = "hide"; f:Hide() end
    UpdateUIPanelPositions = function() log[#log + 1] = "update" end
    local function Log() local s = table.concat(log, " "); log = {}; return s end
    book.Close(); eq(Log(), "", "option off: not the game's"); book.Open()
    db.journalDock = true; book.Dock(); eq(Log(), "show", "option on: joins"); eq(j.shown, true, "still open"); eq(j.attrs["UIPanelLayout-area"], "left", "at the left"); eq(j.attrs["UIPanelLayout-width"], 840, "its own width counts")
    book.Place(); eq(Log(), "update", "a new size: the game places it"); j.scripts.OnDragStop(); eq(fm.char.journalPos, nil, "not dragged")
    fm.ToggleJournal(); eq(Log(), "hide", "closed by the game"); fm.ToggleJournal(); eq(Log(), "show", "and opened")
    H.combat = true; fm.ToggleJournal(); eq(j.shown, false, "closed in a fight"); fm.ToggleJournal(); eq(j.shown, true, "opened in a fight"); eq(Log(), "", "without the game"); eq(point, "TOPLEFT 16 -116", "at the same place")
    H.combat = false; H.emit(fm, "PLAYER_REGEN_ENABLED"); eq(Log(), "show", "joins after it")
    j:Hide(); fm.zenActive = true; book.Open(); eq(Log() .. point, "CENTER 0 0", "immersion: on its own"); fm.zenActive = false; book.Dock(); eq(Log(), "show", "back")
    book.Close(); room = false; Log(); book.Open(); eq(j.shown, true, "the game refuses: on its own"); room = true; book.Dock(); Log()
    db.journalDock = nil; book.Dock(); eq(Log() .. " " .. point, "hide CENTER 0 0", "option off: leaves"); eq(j.shown, true, "still open")
    ShowUIPanel, HideUIPanel, UpdateUIPanelPositions = nil, nil, nil
end

-- open again after a reload: also in a fight, also without the fish window
local panel, shows = CreateFrame("Frame"), 0
panel.shown = false; fm.PanelFrame = function() return panel end; fm.ShowWindow = function() shows = shows + 1; panel.shown = true; return true end
local function Reload(isReload) j:Hide(); H.emit(fm, "PLAYER_ENTERING_WORLD", not isReload, isReload) end
book.Open({ tab = "zones", entry = 1, part = "places" }); H.emit(fm, "PLAYER_LOGOUT"); book.Open({ tab = "history" })
H.combat = true; Reload(true); eq(j.shown, true, "in a fight"); eq(title, "Journal - Tanaris", "the page"); eq(Parts():match("<(.-)>"), "Places", "its part"); eq(shows, 0, "the fish window was closed"); eq(fm.char.reopen, nil, "once"); H.combat = false
book.OpenMap(4, 10); H.emit(fm, "PLAYER_LOGOUT"); Reload(true); eq(j.map.shown and j.map.map.id, 4, "the map over it too"); Cross(); eq(title, "Journal - Tanaris", "and the page under it")
panel.shown, shows = true, 0; H.emit(fm, "PLAYER_LOGOUT"); panel.shown = false; H.combat = true; Reload(true); eq(shows, 0, "the fish window waits for the end of the fight"); H.combat = false; H.emit(fm, "PLAYER_REGEN_ENABLED"); eq(shows, 1, "then it comes")
H.emit(fm, "PLAYER_LOGOUT"); eq(db.journalView ~= nil, true, "a page is kept"); H.emit(fm, "PLAYER_ENTERING_WORLD", false, false); eq(db.journalView ~= nil, true, "a loading screen changes nothing"); Reload(false); eq(j.shown, false, "not after a login"); eq(db.journalView, nil, "which begins with the first tab")
fm.char.reopen = { journal = { view = "zones", offset = 3 } }; Reload(true); eq(j.shown, false, "a page saved by an older version is dropped")
db.reopen = false; book.Open(); H.emit(fm, "PLAYER_LOGOUT"); eq(fm.char.reopen, nil, "switched off")
-- a saved page of an older version, or one that is gone
db.journalView = "collection"; book.Open("extravaganza"); eq(title, "Journal - Collection", "unknown: the first tab")
book.Open({ tab = "zones", entry = 777 }); eq(Views(), "<Zones 4> Pools 1", "a zone that is not known: the table")
print("book tests ok")
