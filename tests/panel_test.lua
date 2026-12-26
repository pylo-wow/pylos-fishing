-- Offline check: the fish window builds and refreshes, folding moves the blocks, nothing moves in combat;
-- slash commands reach their handlers.
local dir = arg[1]
local Frame = dofile(dir .. "/tests/frame_stub.lua")()
local combat, now = false, 100
InCombatLockdown = function() return combat end
GetTime = function() return now end
C_Timer = { After = function(_, fn) fn() end }
GameTooltip = Frame("tip")
local logins, modeChanges, ticks, events = {}, {}, {}, {}
local printed = {}
local shown = { open = false }
local rank, pole = 267, 1
GetSubZoneText = function() return "" end
C_Item = { GetItemIconByID = function() end }
local ns = { Whereabouts = function() return 1, "Tanaris" end, ItemIcon = function() return "icon" end, boxes = { Is = function() return false end, CreateButton = function() local b = Frame("open"); return b end, Update = function() end }, settings = {}, tally = { Zone = function() return nil, 1, "Tanaris" end },
    castBar = {}, keys = { Refresh = function() end, Clash = function() end }, mode = { Toggle = function() ns.mode.on = not ns.mode.on end, on = false }, steps = { WALK_POTION = 8827 },
    mapButton = {}, rod = { Held = function() return true end }, skill = { SubBase = function() end, NextRank = function() end, Percent = function() return 67 end, CatchesFor = function() return 6.4, true end, Rank = function() return rank, 300, 0 end }, check = { Hint = function() return "Hint" end, Look = function() return { state = "part", rank = rank, gear = 0, lure = 0, food = 0, skill = rank, need = 300, poleID = pole } end }, IsHidden = function() return false end, supply = { Working = function() return 0, 0 end, Luremaster = function() return false end, Plan = function() return {} end, RefreshLure = function() end, Eating = function() return false end, FoodTimer = function() end, WaterWalk = function() end }, worth = { Spent = function() return 0 end, Of = function() return 0 end, Each = function() return 0 end, PerHour = function() return 0, 0, 0 end },
    Root = function() return UIParent end, PosField = function(f) return f end, WindowScale = function() return 1 end, db = { showOnLogin = true, castKey = "F" }, char = {}, data = { LURES = {}, FOODS = {}, SUBZONE_BASE = {} }, 
    Print = function(msg) printed[#printed + 1] = msg end,
    OnLogin = function(fn) logins[#logins + 1] = fn end, OnTick = function(fn) ticks[#ticks + 1] = fn end,
    WhenMode = function(fn) modeChanges[#modeChanges + 1] = fn end,
    On = function(ev, fn) events[ev] = fn end,
    SkillsBackground = function() end, StretchArt = function() end, ProfessionName = function() return "Fishing" end,
    
    Duration = function(s) return s .. "s" end,
    ItemCount = function() return 0 end, 
    FishingTime = function() return 75 end, RealSeconds = function() return 90 end, CastSeconds = function() return 60 end,
    GetItemInfo = function() end, ItemLink = function() end,
    Shorten = function(s) return s end, 
}
assert(loadfile(dir .. "/Locale.lua"))("PylosFishing", ns)
do local look = {}; assert(loadfile(dir .. "/Look.lua"))("PylosFishing", look); ns.FoldCorners = look.FoldCorners end -- the shared corner cut under test
for _, f in ipairs({ "CatchList", "BuffIcons", "Zone", "Panel" }) do assert(loadfile(dir .. "/" .. f .. ".lua"))("PylosFishing", ns) end
for _, fn in ipairs(logins) do fn() end
local panel = frame_PylosFishingPanel
assert(panel and panel.shown, "window built and shown at login (setting on)")
ns.db.showOnLogin = false; for _, fn in ipairs(logins) do fn() end -- a second login builds the window again
panel = frame_PylosFishingPanel
assert(not panel.shown, "setting off: hidden at login")
panel:Show()
-- the window hangs by its top edge: saved as the top left corner
panel.GetLeft = function() return 120 end
panel.GetTop = function() return 700 end
ns.AnchorPanelTop()
local saved = ns.char.windowPos
assert(saved and saved[1] == "TOPLEFT" and saved[2] == "BOTTOMLEFT" and saved[3] == 120 and saved[4] == 700, "position saved at the top left corner")
panel.GetLeft, panel.GetTop = nil, nil

ns.session = { catches = 3, casts = 9, items = { [6291] = 2 }, segSince = 90 }
ns.Redraw()
panel.SetHeight = function(self, h) self.h = h end
ns.Redraw()
assert(panel.h and panel.h > 200, "layout sets a height: " .. tostring(panel.h))
-- folded: only the two buttons, the window short; unfolded: the full height again
local fullHeight = panel.h
ns.db.windowFolded = true; ns.Redraw()
assert(panel.h == 62 and ns.panelFolded == true, "folded window: short: " .. tostring(panel.h))
ns.db.windowFolded = false; ns.Redraw()
assert(panel.h == fullHeight and not ns.panelFolded, "unfolded: the full height again")
-- folded, the corner art (95 and 100 high) is cut to meet, the side edges hide;
-- unfolded, the whole art again. Coordinates count inside the atlas and are set before it, as NineSlice.lua does.
local function Corner(atlas, full)
    local t = { atlas = atlas, h = full, w = 30, shown = true, log = {} }
    function t:GetAtlas() return self.atlas end
    function t:SetAtlas(a, sized) self.atlas = a; self.log[#self.log + 1] = "atlas"; if sized then self.h = full end end
    function t:GetHeight() return self.h end
    function t:GetWidth() return self.w end
    function t:SetSize(w, h) self.w, self.h = w, h end
    function t:SetTexCoord(...) self.coords = { ... }; self.log[#self.log + 1] = "coords" end
    function t:SetShown(v) self.shown = v end
    function t:GetDrawLayer() return "OVERLAY", 0 end
    function t:SetDrawLayer(l, s) self.layer = { l, s } end
    return t
end
local nine = { TopLeftCorner = Corner("tl", 95), TopRightCorner = Corner("tr", 95), BottomLeftCorner = Corner("bl", 100),
    BottomRightCorner = Corner("br", 100), LeftEdge = Corner("le", 10), RightEdge = Corner("re", 10) }
panel.NineSlice = nine
ns.db.windowFolded = true; ns.Redraw()
local tl, br = nine.TopLeftCorner, nine.BottomRightCorner
assert(panel.h == 62 and tl.h == 71 and br.h == 40 and tl.w == 30, "folded: corners cut, overlapping: " .. panel.h .. " " .. tl.h)
assert(tl.layer[2] == 1 and br.layer == nil, "the top corners over the bottom ones")
assert(tl.coords[3] == 0 and math.abs(tl.coords[4] - 71 / 95) < 1e-9, "top corner keeps its top, inside the atlas")
assert(math.abs(br.coords[3] - (1 - 40 / 100)) < 1e-9 and br.coords[4] == 1, "bottom corner keeps its bottom")
assert(tl.log[#tl.log] == "atlas" and tl.log[#tl.log - 1] == "coords", "coordinates before the atlas")
assert(nine.LeftEdge.shown == false and nine.RightEdge.shown == false, "no side edges between them")
ns.Redraw()
assert(tl.h == 71, "the next layout cuts from the whole art again")
ns.db.windowFolded = false; ns.Redraw()
assert(tl.h == 95 and tl.coords[4] == 1 and nine.LeftEdge.shown and tl.layer[2] == 0, "unfolded: whole art, own layer")
panel.NineSlice = nil
-- a session with a catch list and the folded blocks change the height
local full = panel.h
ns.db.zoneCollapsed = true
ns.Redraw()
assert(panel.h < full, "folded blocks make the window shorter")
ns.db.zoneCollapsed = false
ns.Redraw(); assert(panel.h == full, "unfolded: same height again")
-- the zone block is as high as what it has to say; the light of a skill-up flies to its bar while there is one
assert(ns.SkillBarTarget(), "below 300: the skill bar")
pole = nil; ns.Redraw(); local safe = panel.h; assert(safe < full, "no pole: no bar with the float")
rank = 300; ns.Redraw(); assert(panel.h < safe and not ns.SkillBarTarget(), "at 300: no skill bar")
combat, pole = true, 1; ns.Redraw(); assert(panel.h < safe, "in combat the block and the window stay as they are")
combat, rank = false, 267; ns.Redraw(); assert(panel.h == full, "after it: all of it again")
-- no session: only the heading row of the session block
ns.session = nil; ns.Redraw(); assert(panel.h < full, "no session: shorter")
ns.session = { catches = 3, casts = 9, items = { [6291] = 2 }, segSince = 90 }
ns.Redraw(); assert(panel.h == full, "session back: full height")
-- session and caught fold each on their own
ns.db.sessionCollapsed = true; ns.Redraw(); local figures = full - panel.h
assert(figures > 0 and frame_PylosFishingCaughtList.shown, "session folded: the list stays")
ns.db.caughtCollapsed = true; ns.Redraw(); assert(panel.h < full - figures and not frame_PylosFishingCaughtList.shown and not ns.CaughtTarget(6291), "both folded")
ns.db.sessionCollapsed = false; ns.Redraw(); assert(panel.h < full and not frame_PylosFishingCaughtList.shown, "only the list folded")
ns.db.caughtCollapsed = false; ns.Redraw(); assert(panel.h == full, "both back")
-- combat: a refresh must not touch the layout
combat = true
ns.db.itemsCollapsed = true
ns.Redraw()
assert(panel.h == full, "no layout in combat")
combat = false
ns.db.itemsCollapsed = false

-- show / hide
assert(ns.ShowWindow(false) and not panel.shown, "hide")
combat = true
assert(ns.ShowWindow(true) == false and not panel.shown, "no change in combat")
combat = false
ns.SwitchWindow(); assert(panel.shown, "toggle shows")

-- fishing mode on opens the window
panel:Hide(); ns.mode.on = true
for _, fn in ipairs(modeChanges) do fn(true) end
assert(panel.shown, "mode on opens the window")
panel:Hide(); combat = true
for _, fn in ipairs(modeChanges) do fn(true) end
assert(not panel.shown, "in combat the window waits")
combat = false; events.PLAYER_REGEN_ENABLED(); assert(panel.shown, "opens after combat")
for _, fn in ipairs(ticks) do fn() end -- tick refresh does not fail

-- commands
local calls = {}
ns.settings.Toggle = function() calls.settings = true end
ns.NewSession = function() calls.session = true end
ns.keys.Valid = function(k) return k:match("^[%w%-]+$") ~= nil end
ns.keys.Taken = function() end
ns.keys.Bind = function() calls.bind = true end
ns.castBar.Toggle = function(a) calls.meter = a end
ns.mapButton.Refresh = function() end
ns.keys.Label = tostring
SlashCmdList = {}
wipe = function(t) for k in pairs(t) do t[k] = nil end end
ns.db.zoneStats, ns.db.pace = { a = { casts = 7 } }, { b = 1 }
assert(loadfile(dir .. "/Commands.lua"))("PylosFishing", ns)
local cmd = SlashCmdList.PYLOSFISHING
cmd("config"); assert(calls.settings)
cmd("reset"); assert(calls.session)
do -- the button at the top: a click starts or stops, with shift a new session and the mode stays
    local button, toggles, oldToggle, oldShift = nil, 0, ns.mode.Toggle, IsShiftKeyDown
    ns.mode.on = false; ns.Redraw()
    for _, f in ipairs(ALL_FRAMES) do if f.text == "Start fishing" then button = f end end
    ns.mode.Toggle = function() toggles = toggles + 1 end
    calls.session = nil; IsShiftKeyDown = function() return false end
    button.scripts.OnClick(button); assert(toggles == 1 and not calls.session, "click: the mode")
    IsShiftKeyDown = function() return true end
    button.scripts.OnClick(button); assert(toggles == 1 and calls.session, "shift: a new session only")
    ns.mode.Toggle, IsShiftKeyDown = oldToggle, oldShift
end
cmd("meter reset"); assert(calls.meter == "reset")
cmd("key shift-g"); assert(ns.db.castKey == "SHIFT-G" and calls.bind, "key set")
cmd("key bad key!"); assert(ns.db.castKey == "SHIFT-G", "invalid key refused")
cmd("key off"); assert(ns.db.castKey == nil)
combat = true; ns.db.castKey = "F"; cmd("key off"); assert(ns.db.castKey == "F", "key unchanged in combat"); combat = false
ns.db.extravaganza, ns.db.extraDone = { [1] = {} }, { [2] = true }
ns.db.boxContents, ns.db.containerHits = { [1] = { opened = 2 } }, { [1] = { opens = 2 } }
local ask; ns.Ask = function(spec) ask = spec end
cmd("wipe"); assert(next(ns.db.zoneStats) and ask.text:find("7 "), "a question first, with what is lost")
ask.run(); assert(not next(ns.db.zoneStats) and not next(ns.db.pace), "wiped")
assert(not next(ns.db.boxContents) and not next(ns.db.containerHits), "container statistics wiped too")
assert(not next(ns.db.extravaganza) and not next(ns.db.extraDone), "the Extravaganza too")
-- /pf pad: a name the game does not know is refused, a valid one is assigned
local assigned
ns.pad = ns.pad or {}
ns.pad.Assign = function(_, combo) assigned = combo end
cmd("pad pad 1"); assert(assigned == nil, "PAD 1 refused")
cmd("pad pad1"); assert(assigned == "PAD1", "PAD1 assigned")
printed = {}; cmd("nonsense"); assert(#printed >= 5, "help printed")

-- caught list: more rows than lines scroll with the mouse wheel, clamped at both ends
local list = frame_PylosFishingCaughtList
local over = true
list.IsMouseOver = function() return over end
local many = {}
for i = 1, 20 do many[6000 + i] = 21 - i end
ns.session = { catches = 3, casts = 9, items = many, segSince = 90 }
ns.Redraw()
local wheel = panel.scripts.OnMouseWheel
assert(wheel, "window takes the mouse wheel")
for _ = 1, 10 do wheel(panel, -1) end   -- down: 20 rows, 14 shown, at most 6 scrolled off
wheel(panel, 1); wheel(panel, 1)
ns.Redraw()
for _ = 1, 10 do wheel(panel, 1) end    -- up: back at the top
over = false
wheel(panel, -1)                         -- mouse outside the list: nothing happens
-- the number of lines follows the setting (5 to 20); every line is 18 high
ns.Redraw(); local h5 = panel.h
ns.db.catchLines = 12; ns.Redraw()
assert(panel.h - h5 == 7 * 18, "12 lines: seven more than 5: " .. tostring(panel.h - h5))
ns.db.catchLines = 99; ns.Redraw()
assert(panel.h - h5 == 15 * 18, "the setting is clamped to 20 lines")
ns.db.catchLines = 12; ns.Redraw(); ns.db.catchLines = 3; ns.Redraw()
assert(panel.h == h5, "below 5 counts as 5, the extra cells wait hidden")
ns.db.catchLines = nil
-- a folded window stays folded: the scroll bar of the long list does not come back on the next tick
local function Shown() local n = 0 for _, f in ipairs(ALL_FRAMES) do if f.shown then n = n + 1 end end return n end
ns.db.windowFolded = true; ns.Redraw()
local folded = Shown()
ns.Redraw()
assert(Shown() == folded, "folded: nothing reappears: " .. Shown() - folded)
ns.db.windowFolded = false; ns.Redraw()
-- fewer lines chosen while it is folded: the extra cells stay hidden when it opens
do
    local open5 = Shown(); ns.db.catchLines = 12; ns.Redraw(); ns.db.windowFolded = true; ns.Redraw()
    ns.db.catchLines = nil; ns.Redraw(); ns.db.windowFolded = false; ns.Redraw()
    assert(Shown() == open5, "no rows left over: " .. Shown() - open5)
end
ns.session = { catches = 3, casts = 9, items = { [6291] = 2 }, segSince = 90 }
ns.Redraw()

-- a new catch's row is invisible while its icon flies, then fades in; a lost flight releases it by itself
local function Texts(test) -- list texts ("..." = the uncached item) whose alpha passes `test`
    local n = 0
    for _, f in ipairs(ALL_FRAMES) do
        if type(f.text) == "string" and f.text:find("%.%.%.") and f.alpha and test(f.alpha) then n = n + 1 end
    end
    return n
end
local function Watcher()
    for _, f in ipairs(ALL_FRAMES) do if f.shown and f.scripts.OnUpdate and not f.name and not f.float then return f end end
end
ns.session = { catches = 1, casts = 1, items = { [6291] = 1 }, segSince = 90 }
local function All() return Texts(function() return true end) end
ns.Redraw()
local with = All()
ns.WaitCatchRow(6291, 1)
ns.Redraw()
assert(All() < with, "its icon stands above the cast bar: no row yet")
assert(ns.OpenCatchRow(6291, 1) and All() == with, "it sets off: a new kind gets its row")
assert(Texts(function(a) return a == 0 end) >= 1, "still invisible")
local watcher = Watcher()
assert(watcher, "watcher runs while a row is held")
ns.LandCatchRow(6291, 0)
now = now + 0.15; watcher.scripts.OnUpdate()
assert(Texts(function(a) return a > 0 and a < 1 end) >= 1, "landed: the row fades in")
now = now + 0.2; watcher.scripts.OnUpdate(); watcher.scripts.OnUpdate()
assert(Texts(function(a) return a < 1 end) == 0 and not watcher.shown, "faded in, watcher stops")
do -- a known kind: its count goes up when the icon lands, and the rows slide to their new order
    ns.db.catchSort = "count"
    local function Cell(id) for _, f in ipairs(ALL_FRAMES) do if f.shown and f.alpha and type(f.text) == "string" and f.text:find("item" .. id) then return f end end end
    local info = ns.GetItemInfo
    ns.GetItemInfo = function(id) return "item" .. id end
    ns.session.items = { [6291] = 3, [6292] = 1 }
    local each, perHour = ns.worth.Each, ns.worth.PerHour
    ns.worth.Each = function() return 10 end
    ns.worth.PerHour = function() local n = 0 for _, k in pairs(ns.session.items) do n = n + k end return n * 10, n * 100, 0 end
    local function Sum(text) for _, f in ipairs(ALL_FRAMES) do if type(f.text) == "string" and f.text:find("^" .. text .. "|.*/h%)$") then return true end end end
    ns.Redraw()
    assert(Sum(40))
    local tops, SetPoint = {}, nil
    local first, second = Cell(6291), Cell(6292)
    assert(first and second and first ~= second)
    for _, f in ipairs({ first, second }) do f.SetPoint = function(self, _, _, _, _, y) tops[self] = y end end
    ns.Redraw()
    local up, down = tops[first], tops[second]
    ns.session.items[6292] = 5; ns.WaitCatchRow(6292, 4); ns.Redraw()
    assert(Cell(6291) == first and Sum(40), "caught: the order and the sum stay")
    assert(not ns.OpenCatchRow(6292, 4), "it has its row")
    ns.LandCatchRow(6292, 4)
    assert(Cell(6292) == first and tops[first] == down and tops[second] == up, "landed: first now, but both still stand where they were")
    now = now + 0.15; watcher.scripts.OnUpdate()
    assert(tops[first] > down and tops[first] < up and Sum(60), "on the way, the sum counts up")
    now = now + 0.2; watcher.scripts.OnUpdate()
    assert(tops[first] == up and tops[second] == down and not watcher.shown and Sum(80), "at their places")
    ns.session.items[6293] = 2; ns.WaitCatchRow(6293, 2); ns.Redraw(); assert(Sum(80))
    assert(ns.OpenCatchRow(6293, 2)); now = now + 0.4; watcher.scripts.OnUpdate(); ns.Redraw()
    assert(Sum(80), "a new kind on its way: its row is open, the sum waits")
    ns.LandCatchRow(6293, 0); now = now + 0.4; watcher.scripts.OnUpdate(); watcher.scripts.OnUpdate(); ns.Redraw()
    assert(Sum(1), "landed: 1 silver")
    ns.session.items[6293] = nil; ns.WaitCatchRow(6293, 2); ns.Redraw(); assert(Sum(80), "a new session: nothing to wait for")
    ns.LandCatchRow(6293, 2); now = now + 0.4; watcher.scripts.OnUpdate()
    ns.worth.Each, ns.worth.PerHour = each, perHour
    first.SetPoint, second.SetPoint, ns.GetItemInfo = nil, nil, info
end
ns.session.items = { [6291] = 1 }
ns.WaitCatchRow(6291, 1); ns.Redraw(); assert(All() < with)
now = now + 11; ns.Redraw()
assert(All() == with, "a flight that never comes: the row comes by itself")
ns.session.items = {}; ns.Redraw()
ns.session.items = { [6291] = 1 }; ns.WaitCatchRow(6291, 1); ns.Redraw(); ns.OpenCatchRow(6291, 1)
now = now + 7; watcher.scripts.OnUpdate()
now = now + 0.4; watcher.scripts.OnUpdate(); watcher.scripts.OnUpdate()
assert(Texts(function(a) return a < 1 end) == 0 and not watcher.shown, "a flight that never ends: the row comes back by itself")

do -- the grouped list: heads, chips under the Open button, a click on a head folds it, tooltips do not break
    ns.db.catchGroups, ns.db.catchSort = true, "price"
    ns.data.IS_FISH = { [6291] = true }
    ns.worth.Of = function(id) return id == 6291 and 250 or 0, "vendor" end; ns.worth.Each = ns.worth.Of
    ns.session = { catches = 3, casts = 9, items = { [6291] = 2, [6292] = 1 }, segSince = 90 }
    ns.Redraw()
    local function Count(find) local n = 0 for _, f in ipairs(ALL_FRAMES) do if f.shown and type(f.text) == "string" and f.text:find(find) then n = n + 1 end end return n end
    assert(Count("Fish") >= 1 and Count("Other") >= 1, "group heads shown")
    local chips = 0
    for _, f in ipairs(ALL_FRAMES) do if f.shown and f.back and f.label then chips = chips + 1 end end
    assert(chips == 5, "five chips: " .. chips)
    local tip
    ns.ShowTip = function(_, _, lines) tip = lines end
    ns.CatchRowClick(1) -- the Fish head folds
    ns.Redraw()
    ns.CatchRowTip(frame_PylosFishingCaughtList, 1)
    assert(tip[1] == "Fish" and tostring(tip[3][1]):find("Click to show"), "tooltip of a folded head")
    ns.CatchRowClick(1) -- and opens again
    ns.Redraw()
    ns.CatchRowTip(frame_PylosFishingCaughtList, 2)
    assert(tip[2]:find("Each:") and tip[2]:find("vendor") and tostring(tip[4]):find("%%"), "tooltip of an item: price, source, share")
    ns.CookLines = function(id) if id == 6291 then return "Cooking", { { "Thing x2", "+5" } } end end
    ns.CatchRowTip(frame_PylosFishingCaughtList, 2)
    local cooked
    for _, l in ipairs(tip) do if type(l) == "table" and l[6] == "+5" then cooked = l end end
    assert(cooked and cooked[1] == "Thing x2", "cooking profit rows in the tooltip of a fish")
    ns.CookLines = nil
    tip = nil
    ns.CatchRowTip(frame_PylosFishingCaughtList, 9) -- no such row: nothing
    assert(tip == nil, "no row, no tooltip")
    ns.db.catchGroups = false; ns.Redraw()
    ns.session = { catches = 3, casts = 9, items = { [6291] = 2 }, segSince = 90 }
    ns.Redraw()
end
do -- the bars: gold per hour, effective time / total time (active): 75 of 90 s
    local bar, times
    for _, f in ipairs(ALL_FRAMES) do
        if type(f.text) == "string" then
            bar = bar or f.text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):match("^%d.* %(%d.*/h%)")
            times = times or f.text:find("1:15/1:30 (83%)", 1, true)
        end
    end
    ns.session.escapes, ns.session.early, ns.session.missed = 31, 50, 6; ns.Redraw()
    local misses, rate, pace, each
    local mean = ns.ShortMoney(ns.worth.PerHour() / 3, true)
    for _, f in ipairs(ALL_FRAMES) do misses = misses or tostring(f.text) == "37"; rate = rate or f.text == "93%"; pace = pace or tostring(f.text) == "144"; each = each or f.text == mean end
    assert(misses and rate, "misses: got away and no catch together, too early is none; 37 of 40 are 93%")
    assert(pace and each, "3 catches in 75 s: 144 per hour; the value of one catch " .. mean)
    ns.session.catches, ns.session.escapes, ns.session.early, ns.session.missed = 0, 0, 0, 0; ns.Redraw() -- nothing yet: no division by 0
    assert(bar and times, "gold per hour and the times: " .. tostring(bar))
end
do -- the gold per hour: in the first 10 minutes new with every new value, then once a minute
    local real, perHour = ns.RealSeconds, ns.worth.PerHour
    local value = 100
    ns.worth.PerHour = function() return value, value * 10, 0 end
    local function Shown(v) ns.Redraw(); for _, f in ipairs(ALL_FRAMES) do if f.text == ("%s (%s/h)"):format(ns.ShortMoney(value, true), ns.ShortMoney(v * 10, true)) then return true end end end
    ns.session = { catches = 1, casts = 1, items = {}, segSince = 90, lead = 60 }
    assert(Shown(100), "a new session: at once"); value = 200; assert(Shown(200), "early: with the catch")
    ns.RealSeconds = function() return 700 end -- 640 s since the first cast
    value = 300; assert(Shown(200), "later: the old figure for up to a minute")
    local function Pace(n) ns.Redraw(); for _, f in ipairs(ALL_FRAMES) do if tostring(f.text) == n then return true end end end
    ns.session.catches = 7; assert(Pace("48") and not Pace("336"), "catches per hour wait as well")
    ns.RealSeconds = real; assert(Pace("336"), "early: with the catch")
    ns.RealSeconds, ns.worth.PerHour = real, perHour
end
do -- the tooltip of the session bar: utilization = line in the water / fishing time
    local lines = ns.SessionTip({})
    local joined = {}
    for _, l in ipairs(lines) do joined[#joined + 1] = type(l) == "table" and l[1] or l end
    local all = table.concat(joined, "\n")
    assert(all:find("Line in the water: 60s of 75s", 1, true) and all:find("Utilization: 80%", 1, true), "utilization shown: " .. all)
    assert(#ns.SessionTip(nil) == 1, "no session: only the fold hint")
end
-- a fight begins while the window is dragged: let go before it is locked; in the fight nothing moves it
do
    local stopped = 0; ns.PlaceHung = function() end
    panel.StartMoving, panel.StopMovingOrSizing = function() stopped = stopped - 1 end, function() stopped = stopped + 1 end
    panel.scripts.OnDragStart(panel); assert(stopped == -1, "it moves"); events.PLAYER_REGEN_DISABLED(); assert(stopped == 0, "let go")
    combat = true; panel.scripts.OnDragStop(panel); panel.scripts.OnDragStart(panel); panel.scripts.OnDragStop(panel); assert(stopped == 0, "untouched in the fight"); combat = false
end
print("panel tests ok")
