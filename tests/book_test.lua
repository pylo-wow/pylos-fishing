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
fm.boxes = { Is = function(id) return id == 50 end }
fm.DrawPoolPins = function() end
fm.InCombat = false
local maps = { [1] = "Tanaris", [2] = "Feralas", [3] = "Azshara", [4] = "Winterspring", [1413] = "The Barrens" }
local areas = { [1227] = "Bay of Storms" }
C_Map = { GetMapInfo = function(id) return maps[id] and { name = maps[id] } end, GetAreaInfo = function(id) return areas[id] or "area" .. id end }
local whereID, whereName, subText = 3, "Azshara", "Bay of Storms"
fm.Whereabouts = function() return whereID, whereName end
GetSubZoneText = function() return subText end
date = function() return "20.12." end
time = function() return 5000 end
fm.data = { TROPHY = {}, FISH = { 10, 99, 88 }, IS_FISH = { [10] = true, [99] = true, [88] = true }, BITES = { [10] = "6:00 - 24:00" }, CLAMS = {},
    ZONE_BASE = { [1] = 130, [2] = 205, [3] = 205, [4] = 330, [1413] = -20 }, SUBZONE_BASE = { [3] = { [1227] = 330 } }, NEXT_RANK = {},
    CAMP_BUFFS = { { 1280341, "Uncommon Fishing" }, { 1280342, "Rare Fishing" } } }
fm.worth = { Spent = function() return 0 end, Session = function(s) return s.value or 0 end, Of = function() return 7 end }
fm.rod = { bonus = 0 }
fm.FishingTime, fm.RealSeconds = function(s) return s.elapsed or 0 end, function(s) return s.real or 0 end
fm.db = { reopen = true, zoneStats = {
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
    poolLoot = { ["Big Wreckage"] = { [10] = 6, [12] = 2 } }, poolStats = { ["Big Wreckage"] = { n = 7, secs = 3600, value = 900 }, ["~open"] = { n = 60, secs = 3600, value = 300 } },
    catchSpots = { [1] = { [5] = { sub = "Port", items = { [10] = 30 } }, [9] = { sub = "", items = { [10] = 10 } } }, [2] = { [5] = { sub = "Coast", items = { [10] = 9 } } } },
    waterCatches = {}, catchHours = { [0] = { server = { [2] = 20 }, months = { [12] = 20 } }, [10] = { server = { [2] = 15 }, months = { [12] = 15 } } },
    zoneBites = { [1] = { casts = { [2] = 40 }, fish = { [10] = { [2] = 8 } } } }, containerHits = { [50] = { opens = 4, [500] = 3 } } }
local rank = 200
GetProfessions = function() return nil, nil, nil, 1 end
GetProfessionInfo = function() return "Fishing", nil, rank, 300, nil, nil, nil, 0 end
UnitLevel = function() return 60 end
fm.check = { Hint = function() return "Get a lure." end, Look = function(place) return place end, Lines = function(place, all, toggle)
    fm.asked = place or "here"; return { { note = "gear" }, { name = "Show all 9", click = function() toggle("Lure") end }, { note = all.Lure and "every lure" or "four" } }
end }
fm.zoneFish, fm.areaFish = { [1] = { 10, 99, 88 }, [4] = { 10 } }, {} -- Tanaris, Winterspring
fm.poolMap = { Fish = function(map) return map == 1 and { [10] = 3 } or map == 4 and { [10] = 1, [88] = 2 } or map == 2 and { [10] = 6 } or {}, map == 2 end }
fm.poolMap.Held = function(map, out) for id in pairs(fm.poolMap.Fish(map)) do out[id] = true end; if map == 1 then out[50] = true end end
for _, name in ipairs({ "Window", "List", "Pick", "Skill", "Cards", "CatchMap", "Waters", "WaterMap", "Book", "BookParts", "Journal", "BookZones", "BookCollection", "BookHistory" }) do
    if name == "Window" then fm.FadeTogether = function() end; fm.NewDialog = function(n, r) local f = CreateFrame("Frame", n); f:Hide(); fm.AddWindow(f, r); return f end end
    assert(loadfile(dir .. "/" .. name .. ".lua"))("PylosFishing", fm)
end
local weeks = { { day = "2026-12-20", time = 1, fish = 52, won = true, rares = { [88] = 2 }, mace = 1, bought = { [60] = 1 } }, { day = "2026-12-13", time = 1, fish = 12, rares = {} }, { day = "2026-12-06", fish = 0, rares = {} } }
fm.extra = { Day = function(_, format) return format and "server date" or "server day" end, NEEDED = 40, TASTY = 90, MACE = 91, RARE = { { fish = 88 } }, Weeks = function() return weeks end, Spans = function(w) if w.won then return 1400, 1700 end end,
    Rares = function() return { { fish = 88, reward = 60, caught = 2, bag = 0 } } end }
fm.settings = { State = function() return nil end, Reopen = function() end }
local book, db = fm.book, fm.db
-- a page that slides in is there at once, but for the test of the sliding (raw)
local raw = { Go = book.Go, Back = book.Back }
local function Settle() local f = book.Frame(); for _ = 1, 8 do if f and f.shown and f.full.shown and f.detail.shown then f.scripts.OnUpdate(f, 0.05) end end end
book.Go = function(...) raw.Go(...); Settle() end
book.Back = function() raw.Back(); Settle() end

-- what is seen: the texts of all lines on screen, a click on one
local function Plain(text) return (tostring(text or ""):gsub("|T.-|t ", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local j
local function Panes() local all = { j.full }; for _, p in ipairs(j.full.shown and j.full.inner or {}) do all[#all + 1] = p end; all[#all + 1] = j.list; all[#all + 1] = j.detail; return all end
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

-- the table of the zones: gold per hour first, one line each, the others folded; heads sort
local function Order(...) local at, page = 0, Page(); for _, name in ipairs({ ... }) do local i = page:find("\n" .. name, 1, true); assert(i and i > at, name .. " out of order in" .. page); at = i end end
Order("Feralas", "Tanaris", "The", "Not fished yet"); HasNot("All zones", "no sum")
Has("Tanaris | 3600c | 3600s | 30 | 1 | 225", "gold, time, catches per hour, sessions, safe skill"); Has("Feralas | 5415c | 2400s | 20 | 2 | 300", "two sessions")
Has("Not fished yet (2)"); HasNot("Azshara", "folded")
Click("Not fished yet"); Has("Azshara | - | - | - | - | 300"); Has("Winterspring"); HasNot("Bay of Storms", "no sub-zones"); Click("Not fished yet"); HasNot("Azshara", "folded again")
Row("Zone | Gold/h").scripts.OnClick(Row("Zone | Gold/h")); Order("Feralas", "Tanaris", "The Barrens", "The Drowned City")
Cell("Zone | Gold/h", "Safe from"); Order("Feralas", "Tanaris", "The Barrens", "The Drowned City") -- no number: last
Cell("Zone | Gold/h", "Safe from"); Order("The Barrens", "Tanaris", "Feralas", "The Drowned City") -- the other way round, still last
Cell("Zone | Gold/h", "Gold/h"); Order("Feralas", "Tanaris")
Search("  TAN "); Has("Tanaris"); HasNot("Feralas", "the search"); Search("azsh"); Has("Azshara", "found among the ones not fished"); Search("")

-- a zone
eq(j.back.shown, false, "no way back from the table")
Click("Tanaris")
eq(title, "Journal - Tanaris", "title"); eq(j.back.shown, true, "back"); eq(Views(), "<Overview> Catches Places Map Gear", "views")
Has("\nTanaris/\n", "the name alone"); Has("3600c gold per hour | 3600s fished | 30 catches per hour | 120c value per catch")
Has("From all 100 casts"); Has("60 catches | 8% got away, last 100 casts | 130 / 225 skill: catch / safe"); HasNot("chance now")
Has("Get a lure."); Has("item10 | 40 | 67%"); HasNot("item12", "no junk among the most caught"); Has("Port | 60 | 67%"); Has("(no sub-zone) | 40 | 50%"); HasNot("180 (1)", "not at which skill they got away")
eq(RowText(j.list.shownLines[1]), "Zone | Gold/h", "the list begins as the table"); Has("Not fished yet (2)")
Click("Feralas", j.list); eq(title, "Journal - Feralas", "the next one of the list"); eq(j.detail.offset, 0, "from its top")
j.back.scripts.OnClick(); eq(title, "Journal - Zones", "back to the table, not through the list")
Click("Drowned"); eq(Views(), "<Overview> Catches Places", "a zone without a map: neither map nor gear"); j.back.scripts.OnClick()

-- between the table and a page: the page comes from the right edge and pushes the first column into its place
local function At(cell) return cell.point[2] end
local function Gold() return Row("Feralas", j.full).cells[1], Row("Feralas", j.full).cells[2] end
Row("Feralas"); for _, f in ipairs(j.full.shownLines) do for _, c in ipairs(f.cells or {}) do c.SetPoint = function(self, ...) self.point = { ... } end end end
book.Refresh(); local gold, time = Gold(); local start, timeAt = At(gold), At(time)
raw.Go({ tab = "zones", entry = 2 }); eq(j.full.shown and j.detail.shown and not j.list.shown, true, "both while it slides"); eq(j.full.wide .. " " .. j.full.squeeze, "816 0", "it begins at the edge")
eq(Row("Feralas", j.full).line.on, true, "the chosen one is marked"); eq(j.back.alpha, 0, "the buttons fade in")
local wide, reached = 816, nil
for _ = 1, 5 do
    j.scripts.OnUpdate(j, 0.05); assert(j.full.wide < wide, "narrower"); wide = j.full.wide
    eq(At(time), timeAt + j.full.squeeze, "a covered column stays in its place"); eq(At(gold), math.min(-6, start + j.full.squeeze), "the first one is pushed at the edge")
    reached = reached or At(gold) == -6
end
assert(reached, "pushed"); j.scripts.OnUpdate(j, 0.05); eq(j.full.shown, false, "the table is gone"); eq(j.list.shown and j.detail.shown, true, "the page stands"); eq(j.back.alpha, 1, "clear")
raw.Back(); eq(j.full.shown and j.detail.shown, true, "back: it slides out"); j.scripts.OnUpdate(j, 0.05); assert(j.full.wide > 244 and j.full.wide < 816, "on its way")
raw.Go({ tab = "history" }, true); eq(j.full.wide .. " " .. j.full.squeeze, "816 0", "another page ends it"); eq(j.detail.shown, false, "at once"); -- the sessions: all but date and zone is covered; the tournaments change at once
Row("Tanaris", j.full).scripts.OnClick(Row("Tanaris", j.full)); raw.Back(); Settle()
for _, f in ipairs(j.full.shownLines) do for _, c in ipairs(f.cells or {}) do c.SetPoint = function(self, ...) self.point = { ... } end end end
book.Refresh(); local row = Row("Tanaris", j.full); local first = At(row.cells[2]); raw.Go({ tab = "history", entry = row.line.id }); for _ = 1, 4 do j.scripts.OnUpdate(j, 0.05) end
eq(row.line.on or Row("Tanaris", j.full).line.on, true, "marked"); eq(At(row.cells[2]), first + j.full.squeeze, "no column goes along"); assert(j.full.squeeze > 500, "nearly there"); Settle()
local function Same(what) -- the heads and lines of the list are those of the table, at the same distances
    local a, b = {}, {}
    for _, at in ipairs(j.full.places) do if at.line.id or at.line.head then a[#a + 1] = (at.line.head or at.line.name) .. at.h end end
    for _, at in ipairs(j.list.places) do if at.line.id or at.line.head then b[#b + 1] = (at.line.head or at.line.name) .. at.h end end
    eq(table.concat(b, "\n"), table.concat(a, "\n"), what)
end
Same("sessions"); eq(RowText(j.list.shownLines[1]), "Zone | Date", "the list begins as the table"); raw.Back(); local clear = j.views[1].alpha; eq(clear, 0, "back: the buttons of the table begin unseen"); j.scripts.OnUpdate(j, 0.05); assert(j.views[1].alpha > clear, "and fade in"); Settle(); eq(j.views[1].alpha, 1, "clear"); raw.Go({ tab = "history", view = "events" }); raw.Go({ tab = "history", entry = "2026-12-20" }); eq(j.full.shown and not j.list.shown, true, "a tournament slides too")
local function Y(pane, id) for _, at in ipairs(pane.blend or pane.places) do if at.line.id == id then return at.y - pane.offset - pane.shift end end end
local from, to = Y(j.full, "2026-12-20"), Y(j.list, "2026-12-20"); assert(from > to + 100, "its table begins under tiles and fish"); for _ = 1, 5 do j.scripts.OnUpdate(j, 0.05) end
assert(math.abs(Y(j.full, "2026-12-20") - to) < 2, "it goes to its height in the list"); Settle(); eq(j.full.shift, 0, "and the table is as it was"); Same("tournaments")
-- a page whose line is not in the table: it fades into the list; the pools take their first column along
raw.Go({ tab = "zones" }, true); raw.Go({ tab = "zones", entry = "here" }); j.scripts.OnUpdate(j, 0.05); eq(j.full.shown and j.list.shown, true, "both"); eq(j.full.alpha + j.list.alpha, 1, "one fades into the other")
Settle(); eq(j.list.alpha .. " " .. j.full.alpha, "1 1", "clear again"); raw.Go({ tab = "collection", view = "pools" }, true); raw.Go({ tab = "collection", entry = "Big Wreckage" }); eq(j.full.push, true, "Catches is in both"); Settle(); Same("pools")
-- the chosen line clicked again closes the page, in every tab
Row("Big Wreckage", j.list).scripts.OnClick(Row("Big Wreckage", j.list)); Settle(); eq(Views():match("<(.-)>"), "Pools 1", "back in the table of the pools"); eq(j.back.shown, false, "nothing to go back to"); raw.Go({ tab = "collection" }, true)
-- the list stands in the order of the table
raw.Go({ tab = "zones" }, true); Row("Zone | Gold/h").scripts.OnClick(Row("Zone | Gold/h")); eq(Row("Zone | Gold/h").line.sorted, "up", "the head of the names shows it"); Cell("Zone | Gold/h", "Safe from"); Cell("Zone | Gold/h", "Safe from")
Click("Not fished yet"); raw.Go({ tab = "zones", entry = 1 }); Settle(); Same("zones, the ones not fished too"); Click("Not fished yet", j.list); local a, b = Y(j.list, 1), Y(j.list, 2); assert(a < b, "Tanaris (225) before Feralas (300)"); Click("Tanaris", j.list); Settle(); eq(title, "Journal - Zones", "clicked again: closed"); Cell("Zone | Gold/h", "Gold/h")
raw.Go({ tab = "history" }, true); raw.Go({ tab = "zones" }, true); Has("Zone | Gold/h")

-- catches: groups with sums, folded by a click; the camp buff
-- what the zone is known for and was not caught there: one without a card is not named
Click("Tanaris"); View("Catches"); Has("Not caught here yet (2) | Each"); Has("???"); HasNot("item99", "a fish without a card")
Click("Not caught here yet"); HasNot("???", "folded"); Click("Not caught here yet"); Has("???")
raw.Go({ tab = "zones", entry = 4, view = "loot" }); Settle(); Has("Not caught here yet (2)"); Has("item10 | 7c", "a zone never fished: the fish with a card by name")
raw.Go({ tab = "zones" }); Settle()
Click("Tanaris"); View("Catches")
Has("Fish (1) | 40 | 67% |  | 280c"); Has("Junk (1) | 15 | 25%"); Has("Containers (1)"); Has("item10 | 40 | 67% | 7c | 280c")
Click("Junk"); HasNot("item12", "folded"); Click("Junk"); Has("item12")
Has("<All catches> | [Uncommon Fishing]")
Row("All catches").buttons[2].scripts.OnClick(Row("All catches").buttons[2]); HasNot("casts, 50% caught", "no line over the table"); Has("item99 | 2"); HasNot("item10")
Row("All catches").buttons[1].scripts.OnClick(Row("All catches").buttons[1]); Has("item10")
eq(tip[1], nil, "no tooltip yet"); local r = Row("item10"); r.scripts.OnEnter(r); eq(tip[1], "item10", "tooltip")

-- places: three counters, one at a time, a line opens
View("Places"); Has("[Waters 0] | <Sub-zones 2> | [Pools 1]", "the first with something in it")
Has("Port | 60 | 67% | 225"); Click("Port"); Has("25% got away in the last 40 casts"); Has("item10 | 40 | 100%"); Click("Port"); HasNot("got away")
Row("Waters 0").buttons[3].scripts.OnClick(Row("Waters 0").buttons[3]); Has("Big Wreckage | 7 | 100%"); HasNot("Bobber")
Click("The Barrens", j.list); eq(Views():match("<(.-)>"), "Places", "the view stays in the list")

-- gear: a zone, a sub-zone of its own, here
View("Gear"); eq(fm.asked.map, 1413, "asked for that zone"); Has("four"); Click("Show all 9"); Has("every lure"); Click("Show all 9")
Has("four"); HasNot("<The Barrens>", "no sub-zone of its own: no buttons"); if not pcall(Row, "Azshara", j.list) then Click("Not fished yet", j.list) end
Click("Azshara", j.list); Has("<Azshara> | [Bay of Storms]", "the zone and its sub-zone"); HasNot("Bay of Storms | ", "not in the list")
do local s = Row("[Bay of Storms]", j.detail).buttons[2]; s.scripts.OnClick(s) end; Has("[Azshara] | <Bay of Storms>"); eq(fm.asked.sub, "Bay of Storms", "asked for the sub-zone"); eq(title, "Journal - Azshara: Bay of Storms", "title"); eq(Row("Azshara", j.list).line.on, true, "its zone is the chosen one")
View("Overview"); eq(title, "Journal - Azshara", "the others are about the whole zone"); View("Gear"); Has("<Bay of Storms>", "and back")
local b = Row("<Bay of Storms>", j.detail).buttons[1]; b.scripts.OnClick(b); Has("<Azshara>"); eq(fm.asked.sub, nil, "the zone"); Click("Azshara", j.list); eq(title, "Journal - Zones", "closed")
-- folding glides: the lines come out from under theirs, cut by a slot, and the ones below make room; back the same way
do
    book.Go({ tab = "zones", entry = 1, view = "loot" }, true)
    local pane = j.detail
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
raw.Go({ tab = "zones" }, true); Click("Not fished yet"); assert(j.full.glide, "glides"); raw.Go({ tab = "zones", entry = 1 }, true); Settle(); eq(j.full.shown, false, "hidden on its way"); j.full.glide = {}
do local lines = j.list.lines; j.scripts.OnUpdate(j, 1.1); assert(j.list.lines ~= lines, "drawn again") end
book.Go({ tab = "zones", entry = "3:1227", view = "gear" }, true); eq(title, "Journal - Azshara: Bay of Storms", "title")
j.back.scripts.OnClick(); eq(title, "Journal - Zones", "back")
fm.ToggleJournal(); eq(j.shown, false, "closed")
fm.OpenSkillCheck(); eq(fm.asked, "here", "the zone block: where you stand"); eq(title, "Journal - Azshara: Bay of Storms", "title"); eq(Views():match("<(.-)>"), "Gear", "gear")
whereID, whereName, subText = 1, "Tanaris", ""; book.Refresh(); eq(title, "Journal - Tanaris", "it goes with you"); eq(Row("Tanaris", j.list).line.on, true, "marked in the list")
View("Overview"); Has("From all 100 casts", "and has the numbers of the zone"); View("Gear")
fm.OpenSkillCheck(); eq(j.shown, false, "a second click closes"); fm.OpenSkillCheck(); j.back.scripts.OnClick(); eq(title, "Journal - Zones", "back leads to the table")

-- the map lies over the page: as high as the body, a choice of zones in place of the search; its cross or Escape takes it off
local function Cross() j.map.cross.scripts.OnClick() end
Click("The Barrens"); View("Map")
eq(j.map.shown, true, "map"); eq(j.map.width .. "x" .. j.map.h, "783x522", "as high as the body"); eq(j.w .. "x" .. j.h, "840x600", "the window stays as it is"); eq(j.search.shown, false, "no search"); eq(j.back.shown, false, "no way back, a cross"); eq(j.list.shown or j.detail.shown or j.full.shown, false, "no lists")
eq(j.choose.text, "The Barrens", "the choice"); assert(j.map.map.waters, "its waters")
j.choose:GenerateMenu(); eq(#j.choose.radios .. "/" .. j.choose.columns, "5/1", "list of the zones")
for _, r in ipairs(j.choose.radios) do eq(r.selected, r.text == "The Barrens", "the shown one is marked: " .. r.text) end
j.choose:Choose("Winterspring"); eq(title, "Journal - Winterspring", "another zone"); eq(j.map.map.waters ~= nil, fm.water.Of(4) ~= nil, "a zone without shapes has a map too")
Cross(); eq(title, "Journal - The Barrens", "closed: the page is as it was"); eq(j.back.shown, true, "with its way back")
View("Catches"); View("Map"); eq(fm.CloseTopWindow() and j.shown, true, "Escape takes off the map"); eq(j.map.shown, false, "only that"); eq(Views():match("<(.-)>"), "Catches", "the same view")
View("Map"); Tab("zones"); eq(j.map.shown, false, "its own tab closes it too"); eq(title, "Journal - The Barrens", "on the same page")
View("Map"); j:Hide(); book.Open(); eq(j.map.shown, false, "not there when the journal opens again")
book.Go({ tab = "zones", entry = 4 }, true); Has("Winterspring/"); HasNot("casts", "nothing counted")
-- the fish to look for: those with a card; it stays with another zone that has it
View("Map"); eq(j.map.filter.shown, true, "the choice"); eq(j.map.filter.text, "All fish", "all of them first"); eq(j.map.map.item, nil, "nothing stands out")
local function Names() j.map.filter:GenerateMenu(); local names = {}; for i, r in ipairs(j.map.filter.radios) do names[i] = Plain(r.text) end return table.concat(names, ", ") end
eq(Names(), "All fish, item10", "one without a card is not named"); j.map.filter:Choose("item10")
eq(j.map.map.item, 10, "chosen"); eq(Plain(j.map.filter.text), "item10", "it says so"); eq(j.map.map.id, 4, "the same zone")
j.choose:Choose("Tanaris"); eq(j.map.map.id .. "/" .. j.map.map.item, "1/10", "goes along")
eq(Names(), "All fish, item10  40 caught, item50  5 caught", "the most caught first, containers too")
j.map.filter:Choose("All fish"); eq(j.map.map.item, nil, "all again"); Cross(); eq(title .. " " .. Views():match("<(.-)>"), "Journal - Winterspring Overview", "closed: the zone it was opened from")
book.Go({ tab = "zones", entry = 4 }, true)

-- the collection
Tab("collection"); eq(title, "Journal - Collection", "another tab"); eq(j.back.shown, false, "a tab begins anew")
eq(Views(), "<Fish 3> Containers 1 Pools 1", "views"); Has("1/3 collected | 1 Bronze | 0 Silver | 0 Gold | 0 Mithril | 0 Thorium | 0 Arcanite"); Has("item10=57/75 | ???= | ???=")
Search("item10"); HasNot("???", "one not caught has no name to find"); Search("zzz"); Has("Nothing found."); Search("")
do -- a tile over the cards: only those of its level, a second click all again
    local function Tile(i) return Row("1/3 collected").tiles[i] end
    Tile(2).scripts.OnClick(Tile(2)); Has("item10=57/75"); HasNot("???=", "only the bronze ones"); eq(Tile(3).click, nil, "none of silver: nothing to choose")
    Tile(1).scripts.OnClick(Tile(1)); HasNot("???=", "all that were caught"); Tile(1).scripts.OnClick(Tile(1)); Has("item10=57/75 | ???= | ???=")
    Tile(2).scripts.OnClick(Tile(2)); Tab("zones"); Tab("collection"); HasNot("???=", "back: still chosen"); Tile(2).scripts.OnClick(Tile(2))
end
local cards = Row("item10=57"); cards.cards[1].scripts.OnClick(cards.cards[1])
Has("7c average price | 6:00 - 24:00 bites", "the numbers"); Has("Zones 3/4 | Caught | Pools\n"); Has("Tanaris | 40 | 3 places\n"); Has("Feralas | 9 | 6 own\n"); Has("The Barrens | 8 | -\n", "not to be shown there: no map")
Has("Winterspring | - | 1 place\n", "not caught there yet")
local function Fills() local side, map = j.full.inner[2]; for _, f in ipairs(side.shownLines) do map = f.cover and f or map end; eq(side.wide - 14, map.box.w, "the map as wide as its side"); eq(side.max, 0, "not too high"); assert(side.high - side.total <= 1, "nothing empty under it: " .. side.high - side.total) end
local function Small() for _, f in ipairs(j.full.inner[2].shownLines) do if f.cover then return f end end end
eq(Small().map.id .. " " .. Small().map.item, "1 10", "the map of the first zone, with the fish"); eq(Row("Tanaris | 40").back.shown, true, "its line is marked"); Fills(); eq(Small().box.scripts.OnMouseUp or Small().cover.scripts.OnClick, nil, "a click on the map does nothing")
Click("The Barrens | 8"); eq(Small().map.id, 1, "nothing to show there")
Click("Feralas | 9"); eq(Small().map.id, 2, "a click on another zone"); eq(Row("Tanaris | 40").back.shown, false, "no more"); eq(j.full.shown, true, "still the box")
eq(title .. Views(), "Journal - Collection<Fish 3> Containers 1 Pools 1", "the same page"); Has("item10=57/75 | ???= | ???=", "with its cards"); eq(j.list.shown or j.detail.shown, false, "nothing beside it"); eq(j.back.shown, false, "nothing to go back to")
local function Sign() local f = Row("Tanaris | 40").folder; f.scripts.OnClick(f) end
Click("Tanaris | 40"); HasNot("Port", "a click on the line does not fold"); Sign(); Has("Port | 30"); Has("(no sub-zone) | 10"); eq(Row("Port").folder == nil or not Row("Port").folder.shown, true, "nothing to fold there"); Sign(); HasNot("Port")
Click("Winterspring"); Small().open.scripts.OnClick(); eq(title, "Journal - Winterspring", "the map of the zone"); eq(book.Route().tab, "collection", "over the collection"); eq(j.map.map.item, 10, "with the fish chosen"); Cross(); Has("Zones 3/4")
Click("Feralas | 9"); Small().open.scripts.OnClick(); eq(j.map.map.item, 10, "the fish is chosen"); eq(j.map.map.id, 2, "in that zone");
Cross(); Has("Zones 3/4", nil);
cards = Row("item10=57").cards; cards[2].scripts.OnClick(cards[2]); Has("Catch this fish once to unlock its card."); HasNot("Map", "nothing else to see")
cards[2].scripts.OnClick(cards[2]); HasNot("Catch this fish once", "a second click closes it"); View("Containers"); Has("item50=5/25"); local box = Row("item50="); box.cards[1].scripts.OnClick(box.cards[1]); Has("Inside | 4 opened"); Has("item500 | 75%")
Cell("Tanaris | 5", "Map"); eq(j.map.map.item, 50, "a container is chosen too"); Cross(); Has("Inside | 4 opened")
eq(Views(), "Fish 3 <Containers 1> Pools 1", "among the containers")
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
    Tab("zones"); raw.Go({ tab = "collection" }, true); Rest(); local rows = "row row row row row row row row row row"; eq(At(), rows, "ten rows")
    j.full:ScrollBy(130); Press(114); assert(j.full.glide, "it folds out"); Rest(); eq(At(), "row row row panel row row row row row row row", "after the whole row")
    local panel, row = Panel(); eq(j.full.offset, row.y, "its row at the top"); eq(panel.y + panel.h, row.y + j.full.high, "the box fills the rest"); eq(Card(114).stem.shown, true, "marked"); eq(Card(113).stem.shown, false, "the only one")
    j.full:ScrollBy(500); eq(j.full.offset, row.y, "the wheel does not move the cards"); eq(j.full.bar.shown, false, "no bar"); book.Refresh(); eq(j.full.offset, row.y, "stays")
    Press(113); eq(j.full.glide, nil, "another one of the row takes its place at once"); eq(Panel().line.of, 113, "its details"); eq(j.full.offset, row.y, "the row stays")
    for _, f in ipairs(j.full.shownLines) do if f.cross then f.cross.scripts.OnClick() break end end
    assert(j.full.glide, "the cross closes it"); Rest(); eq(At(), rows, "closed"); eq(j.full.offset, 130, "where it was before")
    j.full:ScrollBy(1e6); local at = j.full.offset; Press(160); Rest(); eq(j.full.offset, select(2, Panel()).y, "the last row too"); Press(160); Rest(); eq(j.full.offset, at, "the card itself closes it too")
    j.full:ScrollBy(-1e6); j.full:ScrollBy(30); Press(10); Rest(); panel, row = Panel(); eq(j.full.offset, 0, "the first row: the tiles stay"); eq(panel.y + panel.h, j.full.high, "less room under it")
    eq(j.full.inner[1].high, panel.h - 44, "its own room to scroll")
    Small().open.scripts.OnClick(); eq(j.full.shown, false, "the map"); Cross(); eq(j.full.offset .. " " .. Panel().line.of, "0 10", "closed: the box is still open")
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
    many[1].n = 45; book.Refresh(); if Panel() then Panel().line.close(); Rest() end
    Press(10); Rest(); eq(j.full.offset > 0, true, "in a later row"); Fills() -- the box is higher there, so is the map
    eq(Small().map.item, 10, "with the fish"); local on = fm.spots.OnMap; fm.spots.OnMap = function() return {} end; book.Refresh()
    eq(Small().map.item, nil, "no map knows it (a trophy fish): the zone with all its waters"); Fills(); fm.spots.OnMap = on
    fm.Cards = real; Tab("collection"); View("Containers")
end
View("Pools"); Has("Big Wreckage | 7 | 900c | 7 | 3.5"); Has("Open water, to compare |  | 300c | 60"); Click("Big Wreckage"); Has("Big Wreckage/Open water brings 300c per hour"); Has("item10 | 6 | 75%")

-- the history: every session, its page; the tournaments
Tab("history"); eq(Views(), "<Sessions 3> Tournaments 2", "views")
for _, field in ipairs({ "at", "key", "took", "perHour" }) do eq(fm.db.journal[1][field], nil, "not written into the saved entry: " .. field) end
Order("Feralas | 02.12 11:00", "Feralas | 02.12 10:00", "Tanaris")
Has("Feralas | 02.12 10:00 | 1800s | 250yd | 3600c | 7200c | 10 | 9 | 500c"); Has("Tanaris | 01.12 10:00 | 3600s | - | 3600c | 3600c | 50 | 30 | -")
Cell("Zone | Date", "Used up"); Order("Feralas | 02.12 10:00", "Feralas | 02.12 11:00", "Tanaris"); Cell("Zone | Date", "Date"); Order("Feralas | 02.12 11:00", "Feralas | 02.12 10:00", "Tanaris")
Click("Feralas | 02.12 10:00"); Has("7200c gold per hour | 3600c value of the catches | 3100c left over"); Has("18 catches per hour | 1800s fishing | 250yd distance covered"); Has("Used up | 500c"); Has("item70 | 2 | 500c"); Has("Left over | 3100c"); View("Catches"); Has("item10 | 9 | 100%")
fm.session = { id = 3, date = "03.12", zone = "Tanaris", mapID = 1, casts = 1, catches = 0, items = {}, elapsed = 10, real = 10 }
book.Refresh(); eq(title, "Journal - Feralas, 02.12 10:00", "a new session does not move the page"); fm.session = nil
j.back.scripts.OnClick(); View("Tournaments"); Has("2 attended | 1 won | 1700s fastest win"); Has("Won in 1700s | 52 | 1400s | 1700s"); Has("No win | 12"); eq(#j.full.shownLines[2].prizes, 1, "the rare fish")
-- the days are the server's: the name of a week, and which one is today's (still on)
weeks[4] = { day = "server day", time = 1, fish = 7, rares = {} }; fm.extraWindow = { END = 200, ServerNow = function() return nil, 100 end }
book.Refresh(); Has("server date"); Has("7/40 fish"); weeks[4], fm.extraWindow = nil, nil; book.Refresh()
Click("Won in"); Has("item88 | 2"); Has("item60 | 1"); Has("item91 | 1"); j.back.scripts.OnClick(); eq(Views(), "Sessions 3 <Tournaments 2>", "back to them")

-- a tab comes back to its page; a click on the open one leads to its table
Tab("collection"); eq(title, "Journal - Big Wreckage", "where it was left"); eq(j.back.shown, true, "with a way back"); Tab("collection"); eq(title, "Journal - Collection", "its table")
-- the last page of all is there at the next opening
Tab("zones"); Tab("zones"); Click("Tanaris"); fm.ToggleJournal(); fm.ToggleJournal(); eq(title, "Journal - Tanaris", "the last page")
-- never the settings: the collection, also while they are open
book.Add{ key = "settings", name = "Settings", order = 6, Page = function() return { full = {} } end }
book.OpenTab("settings"); eq(title, "Journal - Settings", "open"); fm.ToggleJournal(); eq(j.shown, true, "not closed"); eq(title, "Journal - Collection", "the journal instead")
book.OpenTab("settings"); book.Close(); fm.ToggleJournal(); eq(title, "Journal - Collection", "closed with the settings open"); fm.ToggleJournal(); eq(j.shown, false, "the next click closes")
book.Open({ tab = "zones", entry = 1 })

-- the wheel goes by pixels, the place stays while the page is drawn again, the bar only where it is needed
for i = 1, 40 do db.zoneStats["x" .. i] = { name = "X" .. i, casts = 1, catches = 0, items = {} } end
Tab("zones"); eq(j.full.bar.shown, true, "more than fit"); j.full.scripts.OnMouseWheel(j.full, -1); eq(j.full.offset, 52, "two lines"); book.Refresh(); eq(j.full.offset, 52, "stays")
assert(#j.full.shownLines <= math.ceil(book.HEIGHT / 24) + 1, "only what is seen has frames: " .. #j.full.shownLines)
j.full:ScrollBy(1e6); eq(j.full.offset, j.full.total - j.full.high, "to the end"); Click("X9"); j.back.scripts.OnClick(); eq(j.full.offset, j.full.total - j.full.high, "back: where it was")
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
book.Open({ tab = "zones", entry = 1, view = "places" }); H.emit(fm, "PLAYER_LOGOUT"); book.Open({ tab = "history" })
H.combat = true; Reload(true); eq(j.shown, true, "in a fight"); eq(title, "Journal - Tanaris", "the page"); eq(j.back.shown, true, "with its way back"); eq(shows, 0, "the fish window was closed"); eq(fm.char.reopen, nil, "once"); H.combat = false
book.OpenMap(4, 10); H.emit(fm, "PLAYER_LOGOUT"); Reload(true); eq(j.map.shown and j.map.map.id, 4, "the map over it too"); Cross(); eq(title, "Journal - Tanaris", "and the page under it")
panel.shown, shows = true, 0; H.emit(fm, "PLAYER_LOGOUT"); panel.shown = false; H.combat = true; Reload(true); eq(shows, 0, "the fish window waits for the end of the fight"); H.combat = false; H.emit(fm, "PLAYER_REGEN_ENABLED"); eq(shows, 1, "then it comes")
H.emit(fm, "PLAYER_LOGOUT"); eq(db.journalView ~= nil, true, "a page is kept"); H.emit(fm, "PLAYER_ENTERING_WORLD", false, false); eq(db.journalView ~= nil, true, "a loading screen changes nothing"); Reload(false); eq(j.shown, false, "not after a login"); eq(db.journalView, nil, "which begins with the first tab")
fm.char.reopen = { journal = { view = "zones", offset = 3 } }; Reload(true); eq(j.shown, false, "a page saved by an older version is dropped")
db.reopen = false; book.Open(); H.emit(fm, "PLAYER_LOGOUT"); eq(fm.char.reopen, nil, "switched off")
-- a saved page of an older version, or one that is gone
db.journalView = "collection"; book.Open("extravaganza"); eq(title, "Journal - Collection", "unknown: the first tab")
book.Open({ tab = "zones", entry = 777 }); eq(Views(), "", "a zone that is not known: the table")
print("book tests ok")
