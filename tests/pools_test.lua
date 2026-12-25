-- Offline check: Pools.lua (in a pool or not, saved spots, merging, clearing, the line under the zone bar).
local dir = arg[1]
local now = 1000
GetTime = function() return now end
time = function() return 1700000000 + now end
local handlers = {}
local printed = {}
local map, px, py, facing = 1, 0.5, 0.5, 0 -- player on map 1, in the middle, looking north
C_Map = { GetMapWorldSize = function() return 1000, 1000 end } -- 1 yard = 0.001
dofile(dir .. "/tests/frame_stub.lua")()
local timers = {}
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
local last, contest
local ns = { pad = { Active = function() return false end },
    keys = {},
    LastCast = function() return last end, NewDialog = function() return CreateFrame("Frame") end, On = function() end, IsHidden = function() end, Print = function(s) printed[#printed + 1] = s end,
    Listen = function(ev, fn) handlers[ev] = fn end, OnInit = function(fn) local before = handlers.INIT; handlers.INIT = function() if before then before() end; fn() end end,
    rates = { Skip = function() end }, extra = { Running = function() return contest end }, data = { BOBBER_ENTRY = "35591" }, db = { poolSpots = {}, poolAsk = true },
    Whereabouts = function() return map end,
    MapPosition = function() return px, py end,
}
GetPlayerFacing = function() return facing end
local fresh = {} -- [pool] = how many began
function ns.rates.Count(ctx, name)
    ns.db.poolStats = ns.db.poolStats or {}
    local s = ns.db.poolStats[name or "~open"] or { n = 0 }
    ns.db.poolStats[name or "~open"], s.n = s, s.n + 1
    if name and ctx.newPool then fresh[name] = (fresh[name] or 0) + 1 end
end
local hoverCall
GameTooltip = GameTooltip or {}
TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) hoverCall = fn end }
Enum = { TooltipDataType = { Object = 4 } }
assert(loadfile(dir .. "/Locale.lua"))("PylosFishing", ns)
ns.CloseButton = function(f, click) local b = CreateFrame("Button", nil, f); b:SetScript("OnClick", click); return b end
assert(loadfile(dir .. "/Notice.lua"))("PylosFishing", ns)
assert(loadfile(dir .. "/Pools.lua"))("PylosFishing", ns)
assert(hoverCall, "the object tooltip hook is registered")

local function Ctx(entry, spawn, x, y, f) return { map = 1, x = x, y = y, facing = f, lootEntry = entry, lootSpawn = spawn, softName = "Floating Debris" } end

-- no signal: not in a pool
assert(ns.CurrentPool() == nil, "nothing known yet")

-- a pool catch: in a pool, the spot is saved 15 yards ahead (north = smaller y)
handlers.LOOT_SOURCE(Ctx("180655", "A1", 0.5, 0.5, 0))
local pool = ns.CurrentPool()
assert(pool and pool.count == 1 and pool.entry == "180655", "in a pool after a pool catch")
local spot = ns.db.poolSpots[1][1]
assert(math.abs(spot.x - 0.5) < 1e-9 and math.abs(spot.y - 0.485) < 1e-9 and spot.n == 1 and spot.visits == 1, "spot 15 yd north of the player")

-- more catches of the same pool: counted, one spot (the position is averaged)
handlers.LOOT_SOURCE(Ctx("180655", "A1", 0.5, 0.5, 0.05))
assert(ns.CurrentPool().count == 2 and #ns.db.poolSpots[1] == 1 and ns.db.poolSpots[1][1].n == 2 and ns.db.poolSpots[1][1].visits == 1, "same pool: one spot, two catches")

-- facing west (pi/2): the bobber lands to the west (smaller x)
ns.db.poolSpots = {}
handlers.LOOT_SOURCE(Ctx("180656", "B1", 0.5, 0.5, math.pi / 2))
local west = ns.db.poolSpots[1][1]
assert(math.abs(west.x - 0.485) < 1e-9 and math.abs(west.y - 0.5) < 1e-9, "west")

-- a pool of another entry nearby is its own spot; the same entry far away too
handlers.LOOT_SOURCE(Ctx("180657", "C1", 0.5, 0.5, math.pi / 2))
handlers.LOOT_SOURCE(Ctx("180656", "B2", 0.6, 0.5, math.pi / 2))
assert(#ns.db.poolSpots[1] == 3, "different entry and far away are separate spots: " .. #ns.db.poolSpots[1])

-- a new spawn id at the same place: counting starts again, the spot gains a visit
handlers.LOOT_SOURCE(Ctx("180656", "B9", 0.5, 0.5, math.pi / 2))
assert(ns.CurrentPool().count == 1 and #ns.db.poolSpots[1] == 3 and ns.db.poolSpots[1][1].visits == 2, "respawn: same spot, new visit")

-- an open-water catch ends it
handlers.LOOT_SOURCE(Ctx("35591", "D1", 0.5, 0.5, 0))
assert(ns.CurrentPool() == nil, "bobber source: no pool")

-- walking away ends it, standing still does not
handlers.LOOT_SOURCE(Ctx("180656", "B9", 0.5, 0.5, 0))
handlers.CAST_RESULT("catch", 10, { map = 1, x = 0.5, y = 0.5, facing = 0.1 })
assert(ns.CurrentPool(), "same place, a little turn: still there")
handlers.CAST_RESULT("recast", 1, { map = 1, x = 0.9, y = 0.9, facing = 0 })
assert(ns.CurrentPool(), "a recast says nothing")
handlers.CAST_RESULT("escape", 10, { map = 1, x = 0.5, y = 0.5, facing = 2 })
assert(ns.CurrentPool() == nil, "turned around: not the same pool")
handlers.LOOT_SOURCE(Ctx("180656", "B9", 0.5, 0.5, 0))
handlers.CAST_RESULT("escape", 10, { map = 1, x = 0.52, y = 0.5, facing = 0 }) -- 20 yards east
assert(ns.CurrentPool() == nil, "moved away")

-- time and zone end it too
handlers.LOOT_SOURCE(Ctx("180656", "B9", 0.5, 0.5, 0))
now = now + 301
assert(ns.CurrentPool() == nil, "no pool catch for five minutes")
handlers.LOOT_SOURCE(Ctx("180656", "B9", 0.5, 0.5, 0))
map = 2
assert(ns.CurrentPool() == nil, "other zone")
map = 1

-- no position or no map size: the catch still counts as "in a pool", nothing is saved
ns.db.poolSpots = {}
handlers.LOOT_SOURCE({ map = 1, lootEntry = "180656", lootSpawn = "Z", softName = nil })
assert(ns.CurrentPool() and not ns.db.poolSpots[1], "no position: in a pool, no spot")

facing, py = 0, 0.5
now = now + 1000 -- (the state is stale)

-- the cap on saved spots
ns.db.poolSpots = { [1] = {} }
for i = 1, 1500 do ns.db.poolSpots[1][i] = { entry = "1", x = 0.01, y = 0.01, n = 1, visits = 1, last = 1 } end
handlers.LOOT_SOURCE(Ctx("180656", "Q", 0.9, 0.9, 0))
assert(#ns.db.poolSpots[1] == 1500, "no new spot beyond the cap")

-- the question: asked only when a signal says pool, answered by the buttons, always logged
ns.db.poolSpots = {}
handlers.LOOT_SOURCE({ map = 1, lootEntry = "35591" }) -- open water: no pool state left over
-- the buttons of the question while it is open (the popup is the frame with an OnHide script)
local function Buttons()
    local b, open = {}, false
    for _, fr in ipairs(ALL_FRAMES) do
        if fr.scripts.OnHide and fr.shown then open = true end
        if fr.scripts.OnClick and fr.shown ~= false and fr.text then b[#b + 1] = fr end
    end
    return open and b or {}
end
local function Catch(ctx) last = ctx; ctx.items = ctx.items or { { id = 5, qty = 1 } }; ctx.seconds = 12.3; handlers.CATCH({}); timers[#timers]() end
local function Hover(name) hoverCall(GameTooltip, { lines = { { leftText = name } } }) end
local function Bobber(x, y, items, extra)
    local c = { map = 1, x = x, y = y, facing = 0, lootEntry = "35591", lootSpawn = "T" .. tostring(math.random(1e6)), sub = "Port", items = {} }
    for n, id in ipairs(items or { 6358 }) do c.items[n] = { id = id, qty = 1 } end
    for k, v in pairs(extra or {}) do c[k] = v end
    return c
end
-- a catch 20 seconds later; returns its pool and the open question's buttons
local function Fish(x, ...) now = now + 20; px = x; local c = Bobber(x, 0.5, { ... }); Catch(c); return c.hoverPool, Buttons(), c end
local function Press(buttons, text)
    for _, b in ipairs(buttons) do if b.text == text then b.scripts.OnClick(b) return end end
    error("no button " .. text)
end


-- nothing known, nothing hovered: open water, no question, however often it bites
ns.db.poolLoot = {}
for _ = 1, 5 do local p, b = Fish(0.5, 777); assert(not p and not b[1], "no signal: no question") end
-- a hovered pool: taken without asking, its loot learned, the spot saved
now = now + 700
hoverCall({}, { lines = { { leftText = "Oily Blackmouth School" } } }) -- not the world tooltip: ignored
Hover("Auberdine Sentinel"); Hover("Schoolteacher Rob")
assert(not (Fish(0.5, 6358)), "a person is no pool")
Hover("Oily Blackmouth School")
local p1, b1 = Fish(0.5, 6358)
assert(p1 == "Oily Blackmouth School" and not b1[1] and ns.CurrentPool().entry == p1 and ns.db.poolLoot[p1][6358] == 1, "hover makes the pool, not asked")
assert(ns.db.poolStats[p1].n == 1, "counted once")
now = now + 100
local p2, b2 = Fish(0.5, 6358)
assert(p2 == p1 and not b2[1] and ns.CurrentPool().count == 2, "without a new hover the same pool goes on")
assert(ns.db.poolStats[p1].n == 2 and fresh[p1] == 1, "two catches, one pool")
-- a hover from far away or long ago does not count
now = now + 700; Hover("Oil Spill"); now = now + 100
assert(not (Fish(0.5, 778)), "hover older than 90 seconds")
px = 0.5; Hover("Oil Spill")
assert(not (Fish(0.7, 778)), "hovered 200 yards from the catch")

-- open-water fish known from earlier "no" answers
ns.db.openFish = { [1] = { [4603] = 3, [6359] = 3 } }
local of = ns.db.openFish[1]
ns.db.poolSpots = { [1] = { { entry = "Floating Wreckage", name = "Floating Wreckage", x = 0.9, y = 0.9, n = 6, visits = 2 }, { entry = "?", x = 0.9, y = 0.9, n = 1, visits = 1 },
    { entry = "Firefin Snapper School", name = "Firefin Snapper School", x = 0.9, y = 0.9, n = 6, visits = 2 }, { entry = "Oily Blackmouth School", name = "Oily Blackmouth School", x = 0.9, y = 0.9, n = 6, visits = 2 } } }
-- the loot decides when nothing was hovered
ns.db.poolLoot = { ["Firefin Snapper School"] = { [6359] = 40, [21228] = 8 }, ["Floating Wreckage"] = { [21228] = 20, [3820] = 8 }, ["Oily Blackmouth School"] = { [6358] = 30, [3820] = 5 } }
now = now + 700
local g1, gb1 = Fish(0.5, 6358)
assert(g1 == "Oily Blackmouth School" and not gb1[1] and ns.db.poolLoot[g1][6358] == 31, "this fish does not bite in open water here: a pool, not asked")
local n0 = ns.db.poolStats["~open"].n
assert(not (Fish(0.5, 4603)) and ns.CurrentPool() == nil and ns.db.poolStats["~open"].n == n0 + 1 and of[4603] == 4, "an open-water fish ends it")
local g2, gb2 = Fish(0.5, 6359)
assert(not g2 and not gb2[1], "one snapper where open-water fish bite: open water, not asked")
assert(Fish(0.5, 6359) == "Firefin Snapper School", "two in a row: a pool")
assert(not (Fish(0.5, 6359, 4603)), "with an open-water fish beside it: open water")
-- asked: this fish bites in open water here too and nothing else tells
now = now + 700
local g3, gb3, gc3 = Fish(0.3, 6359)
assert(not g3 and #gb3 == 3 and gb3[3].text == "Don't know", "the one open case is asked")
Press(gb3, "Yes")
assert(gc3.hoverPool == "Firefin Snapper School" and ns.CurrentPool().entry == gc3.hoverPool, "yes: in the pool")
timers[#timers - 1]() -- the question's job once more
assert(not Buttons()[1], "one question per cast")
for _ = 1, 4 do local p, b = Fish(0.3, 6359); assert(p == "Firefin Snapper School" and not b[1], "asked once per pool") end
now = now + 700
local _, gb4 = Fish(0.7, 6359); Press(gb4, "No")
assert(ns.CurrentPool() == nil, "no: open water")
local _, gb5, gc5 = Fish(0.7, 6359)
assert(not gb5[1] and gc5.openSpot, "same place after a no: not asked")
now = now + 700
local _, gb6 = Fish(0.1, 6359); assert(gb6[1], "asked"); timers[#timers]() -- 25 seconds without an answer
assert(not Buttons()[1], "unanswered: the question goes")
ns.db.poolAsk = false
now = now + 700
local g7, gb7 = Fish(0.5, 6359)
assert(g7 == "Firefin Snapper School" and not gb7[1], "question off: decided without it")
ns.db.poolAsk = true

-- a hovered pool whose known loot does not fit
now = now + 700; px = 0.2; Hover("Firefin Snapper School")
local h1, hb1 = Fish(0.2, 4603)
assert(not h1 and not hb1[1], "an open-water fish: fished next to it, not asked")
now = now + 700; px = 0.3; Hover("Floating Wreckage")
local h2, hb2 = Fish(0.3, 6358)
assert(h2 == "Oily Blackmouth School" and not hb2[1], "the fish is another pool's: that one, not asked")
now = now + 700; px = 0.4; Hover("Floating Wreckage")
local h3, hb3 = Fish(0.4, 9999)
assert(h3 == "Floating Wreckage" and hb3[1], "nothing known about this item: asked")
Press(hb3, "Yes")
local _, hb4 = Fish(0.4, 21228); assert(not hb4[1], "and not again for this pool")

-- "No" takes the catch back from the spot of the hovered pool: a new spot goes, an older one is as before
local function SpotAt(name, x)
    for _, s in ipairs(ns.db.poolSpots[1]) do if s.name == name and math.abs(s.x - x) < 0.004 then return s end end
end
now = now + 700; ns.CurrentPool(); px = 0.15; Hover("Floating Wreckage")
local _, nb1 = Fish(0.15, 9998)
assert(nb1[1] and SpotAt("Floating Wreckage", 0.15), "asked, the spot is there until the answer")
Press(nb1, "No")
assert(not SpotAt("Floating Wreckage", 0.15), "no: the spot is gone")
now = now + 700
table.insert(ns.db.poolSpots[1], { entry = "Floating Wreckage", name = "Floating Wreckage", x = 0.252, y = 0.485, n = 3, visits = 1, last = 1 })
px = 0.25; Hover("Floating Wreckage")
local _, nb2 = Fish(0.25, 9998)
assert(nb2[1] and SpotAt("Floating Wreckage", 0.25).n == 4, "asked, counted until the answer")
Press(nb2, "No")
local kept = SpotAt("Floating Wreckage", 0.25)
assert(kept.n == 3 and kept.visits == 1 and math.abs(kept.x - 0.252) < 1e-9 and math.abs(kept.y - 0.485) < 1e-9, "no: the spot is as before")
-- several pools hovered: the loot tells them apart, asked only when it does not
now = now + 700; px = 0.6; Hover("Oily Blackmouth School"); now = now + 2; Hover("Floating Wreckage")
local t1, tb1 = Fish(0.6, 6358)
assert(t1 == "Oily Blackmouth School" and not tb1[1], "the fish is the school's")
now = now + 700; px = 0.8; Hover("Oily Blackmouth School"); now = now + 2; Hover("Floating Wreckage")
local t2, tb2, tc2 = Fish(0.8, 3820)
assert(#tb2 == 5 and tb2[3].text:find("Can't tell") and tb2[4].text == "No pool" and #tc2.hoverCandidates == 2, "both give it: which one?")
local other = t2 == "Floating Wreckage" and "Oily Blackmouth School" or "Floating Wreckage"
local learned = ns.db.poolLoot[other][3820]
assert(SpotAt(t2, 0.8) and not SpotAt(other, 0.8), "the named pool has the spot until the answer")
Press(tb2, other)
assert(SpotAt(other, 0.8) and not SpotAt(t2, 0.8), "the spot goes over to the picked pool")
assert(ns.CurrentPool().entry == other and ns.db.poolLoot[other][3820] == learned + 1, "the picked pool is the pool, its loot is kept")
now = now + 700; px = 0.9; Hover("Oily Blackmouth School"); now = now + 2; Hover("Floating Wreckage")
local before = ns.db.poolLoot["Floating Wreckage"][3820] + ns.db.poolLoot["Oily Blackmouth School"][3820]
local t3, tb3 = Fish(0.9, 3820); Press(tb3, "Can't tell (in a pool)")
assert(t3 and before == ns.db.poolLoot["Floating Wreckage"][3820] + ns.db.poolLoot["Oily Blackmouth School"][3820], "can't tell: a pool, no loot learned")
-- the trunk a pool holds is kept with its spot, taken back by "No" and when it cannot be told which pool it was
now = now + 700; px = 0.33; Hover("Floating Wreckage"); Fish(0.33, 21150); Fish(0.33, 3820)
local box = SpotAt("Floating Wreckage", 0.33); assert(box.trunks[21150] == 1 and box.n == 2, "remembered, another catch after it changes nothing")
Fish(0.33, 21228, 3820); assert(box.trunks[21228] == 1 and box.trunks[21150] == 1, "each counted")
now = now + 700; ns.CurrentPool(); px = 0.33; Hover("Floating Wreckage"); local _, no = Fish(0.33, 9998, 20708)
assert(no[1] and box.trunks[20708] == 1, "asked"); local n = box.n; Press(no, "No")
local left = 0; for _, k in pairs(box.trunks) do left = left + k end; assert(box.n == n - 1 and left == 2, "no: only those of the catch it was asked about")
now = now + 700; px = 0.8; Hover("Oily Blackmouth School"); now = now + 2; Hover("Floating Wreckage"); ns.db.poolLoot[t2][21150], ns.db.poolLoot[other][21150] = 5, 5
local t3, tb3 = Fish(0.8, 21150); assert(#tb3 == 5 and SpotAt(t3, 0.8).trunks[21150] == 1, "which one?"); Press(tb3, tb3[3].text); assert(not next(SpotAt(t3, 0.8).trunks), "cannot be told: nobody's trunk")

-- the next cast is out before the job runs: the catch keeps its own cast, the new one stays untouched
now = now + 700; px = 0.5; Hover("Oily Blackmouth School")
local r1, r2 = Bobber(0.5, 0.5), Bobber(0.5, 0.5, {})
last = r1; handlers.CATCH({}); last = r2; timers[#timers]()
assert(r1.asked and not r2.asked and not r2.decided, "the catch belongs to its own cast")
-- while the tournament runs a pool is recognized, but neither its spot nor its loot is kept; "no" takes nothing back
do
    local function Kept() local n = 0
        for _, spot in ipairs(ns.db.poolSpots[1]) do n = n + spot.n + spot.visits end
        for _, items in pairs(ns.db.poolLoot) do for _, c in pairs(items) do n = n + c end end
        return n
    end
    local kept = Kept()
    contest = true; ns.db.poolAsk = false; now = now + 700; px = 0.5; Hover("Oily Blackmouth School"); Catch(Bobber(0.5, 0.5))
    assert(ns.CurrentPool().entry == "Oily Blackmouth School" and Kept() == kept, "tournament: " .. Kept() - kept .. " counted")
    contest = nil; Catch(Bobber(0.5, 0.5)); assert(Kept() > kept, "counted again after it"); ns.db.poolAsk = true
end
assert(ns.IsPoolName("Schwimmende Trümmer"), "the German name of Floating Debris")
-- with a controller the D-pad is bound while the question is up, and given back with it
local bound = {}
InCombatLockdown = function() return false end
SetOverrideBindingClick = function(_, _, key, name) bound[key] = name end
ClearOverrideBindings = function() bound = {} end
ns.CloseButton = function(f, click) local b = CreateFrame("Button", nil, f); b:SetScript("OnClick", click); return b end
ns.NewDialog = function() local fr = CreateFrame("Frame"); fr.shown = false; fr.IsVisible = function() return true end; return fr end
ns.pad.Active, ns.keys.Label = function() return true end, function(k) return "<" .. k .. ">" end
ns.db.poolAsk = true
assert(loadfile(dir .. "/Locale.lua"))("PylosFishing", ns)
assert(loadfile(dir .. "/Pools.lua"))("PylosFishing", ns) -- fresh popup
now = now + 700
Catch(Bobber(0.3, 0.2, { 6359 }))
assert(bound.PADDLEFT == "PylosFishingPoolAnswer1" and bound.PADDRIGHT == "PylosFishingPoolAnswer3", "D-pad answers")
local pb = {}; for _, fr in ipairs(ALL_FRAMES) do if fr.text == "Yes <PADDLEFT>" then pb[1] = fr end end; assert(pb[1], "the key stands on the button")
pb[1].scripts.OnClick(pb[1])
for _, fr in ipairs(ALL_FRAMES) do if fr.scripts.OnHide then fr.scripts.OnHide(fr) end end
assert(not bound.PADDLEFT, "D-pad given back")
print("pools tests ok")
