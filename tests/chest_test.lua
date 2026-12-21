-- Offline check: what comes out of an opened chest is tracked per session (Items.lua)
LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %s.", "You receive loot: %sx%d."
local now = 100
GetTime = function() return now end
local loot = { { link = "item:4000", qty = 3 }, { link = "item:13758", qty = 1 } }
GetNumLootItems = function() return #loot end
GetLootSlotLink = function(i) return loot[i].link end
GetLootSlotInfo = function(i) return nil, nil, loot[i].qty end
local handlers, timers = {}, {}
local count = 0
local fired = {} -- events the addon sent: { name, args... }
-- every container counts as caught 99 times in the test sessions
local function Caught() return setmetatable({}, { __index = function() return 99 end }) end
local ns = { Trace = function() end, Collecting = function() return true end, Whereabouts = function() return 1, "Zone" end,
    MAIN_HAND = 16, OFF_HAND = 17, IsHidden = function() end, BagSize = function() return 1 end, session = { items = Caught() }, ItemCount = function() return count end,
    LinkID = function(l) return l and tonumber(l:match("item:(%d+)")) end, OnLogin = function() end,
    EachBagItem = function(fn) local i = C_Container.GetContainerItemInfo(0, 1); if i then fn(i.itemID, 0, 1) end end,
    On = function(ev, fn) local before = handlers[ev]; handlers[ev] = before and function(...) before(...); fn(...) end or fn end, OnInit = function() end, OnTick = function() end, Listen = function() end,
    Fire = function(ev, ...) fired[#fired + 1] = { ev, ... } end,
    }
local db = { boxContents = {}, zoneStats = { ["1"] = { name = "Zone", mapID = 1, casts = 0, catches = 0, items = {} } } }
ns.db = db
ns.data = { CONTAINERS = { [8001] = true, [8002] = true, [9000] = true }, LOCKED_CHESTS = { [8000] = true } }
local locked    -- id of the container whose loot window is open (locked bag slot), or nil
local slotItem  -- the container in bag slot 1 (set by a click)
NUM_BAG_SLOTS = 0
local delays = {}
C_Timer = { After = function(d, f) timers[#timers + 1] = f; delays[#delays + 1] = d end }
local useHook
C_Container = {
    UseContainerItem = function() end,
    GetContainerNumSlots = function() return 1 end,
    GetContainerItemInfo = function()
        if locked then return { itemID = locked, hasLoot = true, isLocked = true } end
        return slotItem and { itemID = slotItem, hasLoot = true, isLocked = false } or nil
    end,
}
hooksecurefunc = function(_, _, fn) useHook = fn end
local on = ns.On
ns.On = function() end -- Tally: only its reading of chat lines is needed here
assert(loadfile(arg[1] .. "/Tally.lua"))("PylosFishing", ns)
ns.On = on
ns.WhenMode = ns.WhenMode or function() end
for _, f in ipairs({ "Boxes", "Items" }) do assert(loadfile(arg[1] .. "/" .. f .. ".lua"))("PylosFishing", ns) end
assert(useHook, "UseContainerItem hook installed")

-- a click on container v.id at time v.t (stale clicks: v.t older than now); v.n = how many we hold then
local function set(v)
    if not v then return end
    local savedNow, savedCount = now, count
    now, slotItem = v.t, v.id
    count = v.n or 1 -- by default the container leaves the bags after the click
    useHook(0, 1)
    now, count = savedNow, savedCount
end
-- the window closes after every opening; the bag recheck timer that closing starts is run at once
local function close()
    local n = #timers
    handlers.LOOT_CLOSED()
    if #timers > n then table.remove(timers)() end
end
local function record() handlers.LOOT_OPENED(); close() end

set({ id = 5000, t = 100 }); record()
assert(ns.session.opened[5000][4000] == 3 and ns.session.opened[5000][13758] == 1, "contents tracked in the session")
assert(db.boxContents[5000].opened == 1 and db.boxContents[5000][4000] == 3, "account log unchanged")
assert(ns.session.boxItems[4000] == 3 and db.zoneStats["1"].boxItems[4000] == 3, "what came out is kept apart in the session and the zone")
local ev = fired[#fired]
assert(ev[1] == "CONTAINER_OPENED" and ev[2] == 5000 and #ev[3] == 2 and ev[3][1].id == 4000 and ev[3][1].qty == 3, "event with the contents")
set({ id = 5000, t = 100 }); record()
assert(ns.session.opened[5000][4000] == 6 and db.boxContents[5000].opened == 2, "second chest adds up")
assert(db.containerHits[5000].opens == 2 and db.containerHits[5000][4000] == 2, "openings and the openings each item was in")
now = 200
set({ id = 5000, t = 100 }); record() -- too old: ignored
assert(ns.session.opened[5000][4000] == 6, "stale open ignored")
ns.session = { items = Caught() } -- new session starts empty
set({ id = 5001, t = 200 }); record()
assert(ns.session.opened[5000] == nil and ns.session.opened[5001][4000] == 3, "new session: only its own chests")
ns.session = nil
set({ id = 5001, t = 200 }); record() -- no session: no error
-- window open, no click memory (right click or other addon): the locked bag slot names the container
ns.session = { items = Caught() }
set(nil); locked = 6000; record(); locked = nil
assert(ns.session.opened[6000][4000] == 3, "locked slot names the container")
assert(ns.ContainerLootNow(), "just opened: contents are no fish catch")
now = 300
assert(not ns.ContainerLootNow(), "later again a fish window")
locked = 6000
assert(ns.ContainerLootNow(), "while the slot is locked")
locked = nil
-- two quick opens, each its own window
now = 400; locked = 6000; record(); now = 400.2; record(); locked = nil
assert(ns.session.opened[6000][4000] == 9 and ns.session.openedN[6000] == 3, "both quick opens counted")
-- loot window gave nothing (instant autoloot): chat lines fill the container
loot = {}
now = 500; set({ id = 6001, t = 500 }); record()
handlers.CHAT_MSG_LOOT("You receive loot: item:4000x2.")
handlers.CHAT_MSG_LOOT("You receive loot: item:13758.")
assert(ns.session.opened[6001][4000] == 2 and ns.session.opened[6001][13758] == 1, "chat fills an empty window")
assert(fired[#fired][2] ~= 6001, "chat lines are announced together, a moment later")
assert(math.abs(delays[#delays] - 1.5) < 1e-6, "the report waits until the lines are no longer taken: " .. tostring(delays[#delays]))
timers[#timers](); timers = {}
ev = fired[#fired]
assert(ev[1] == "CONTAINER_OPENED" and ev[2] == 6001 and #ev[3] == 2 and ev[3][1].qty == 2, "announced once with both items")
now = 505; handlers.CHAT_MSG_LOOT("You receive loot: item:4000.")
assert(ns.session.opened[6001][4000] == 2, "late loot line ignored")
-- no window at all, only the click and the chat lines
now = 600; set({ id = 6002, t = 600 })
assert(ns.ContainerLootNow(), "clicked, nothing read yet")
handlers.CHAT_MSG_LOOT("You receive loot: item:4000x4.")
assert(#timers > 0); timers[#timers](); timers = {}
assert(ns.session.opened[6002][4000] == 4 and ns.session.openedN[6002] == 1, "chat only: container recorded")
-- window came before the timer: nothing counted twice
loot = { { link = "item:4000", qty = 1 } }
now = 700; set({ id = 6003, t = 700 })
handlers.CHAT_MSG_LOOT("You receive loot: item:4000.")
record()
timers[#timers]()
assert(ns.session.opened[6003][4000] == 1 and ns.session.openedN[6003] == 1, "window wins over the buffered chat lines")
loot = { { link = "item:4000", qty = 3 }, { link = "item:13758", qty = 1 } }
-- container did not open (count unchanged): the chat lines are other loot, nothing recorded
count = 5
now = 800; set({ id = 6004, t = 800, n = 5 })
handlers.CHAT_MSG_LOOT("You receive loot: item:4000.")
timers[#timers]()
assert(ns.session.opened[6004] == nil, "not opened: no container recorded")
count = 4
now = 810; set({ id = 6004, t = 810, n = 5 })
handlers.CHAT_MSG_LOOT("You receive loot: item:4000.")
timers[#timers]()
assert(ns.session.opened[6004][4000] == 1, "count dropped: recorded")
-- the fish handler (Stats.lua OnFishLoot): a container window is no catch, a game-made fishing window is
local caught, containerNow, fishWin = 0, false, false
IsFishingLoot = function() return fishWin end
local fishHandlers = {}
local stats = {
    On = function(ev, fn) fishHandlers[ev] = fishHandlers[ev] or {}; table.insert(fishHandlers[ev], fn) end,
    OnLogin = function() end, Listen = function() end, IsHidden = function() end, data = { ESCAPE_NAMES = {}, EARLY_NAMES = {} },
    db = { zoneStats = {} }, Whereabouts = function() return 1, "Zone" end,
    RunningSession = function() return nil end, ItemQuality = function() return 1 end,
    LinkID = ns.LinkID, ContainerLootNow = function() return containerNow end, LootWindowKind = function() end, Trace = function() end, NoteLootSource = function() end, mode = {}, IsHidden = function() return false end, line = { IsOut = function() end },
    Fire = function(name) if name == "CATCH" then caught = caught + 1 end end,
}
assert(loadfile(arg[1] .. "/Tally.lua"))("PylosFishing", stats)
stats.tally.IsFishingLoot = function() return true end -- the timing rules are not under test here
local function OnFishLoot() fishHandlers.LOOT_OPENED[1]() end
loot = { { link = "item:4000", qty = 1 } }
now = 900; containerNow = true; OnFishLoot()
assert(caught == 0, "container window: no catch")
fishWin = true; OnFishLoot()
assert(caught == 1, "game says fishing window: catch even with a locked slot")
containerNow, fishWin = false, false; now = 905; OnFishLoot()
assert(caught == 2, "plain fish window: catch")
-- a window whose source is a bag item is never a catch, whatever the game says about fishing
stats.LootWindowKind = function() return "container" end
now = 910; fishWin = true; OnFishLoot(); fishWin = false
assert(caught == 2, "container window: no catch even if IsFishingLoot says so")
stats.LootWindowKind = nil
IsFishingLoot = nil
loot = { { link = "item:4000", qty = 3 }, { link = "item:13758", qty = 1 } }
-- every opening counts in the session, also of a container not caught in it (it came from fishing too)
ns.session = { items = { [7000] = 1 } }
now = 1000; set({ id = 7001, t = 1000 }); record()
assert(ns.session.opened[7001][4000] == 3 and db.boxContents[7001].opened == 1, "not caught here: counted in the session too")
set({ id = 7000, t = 1000 }); record(); now = 1005; set({ id = 7000, t = 1005 }); record()
assert(ns.session.openedN[7000] == 2 and ns.session.opened[7000][4000] == 6, "caught once, opened twice: both count")
ns.session = { items = Caught() }

-- only the listed containers are offered; a locked chest (Data.lua LOCKED_CHESTS) and anything else is not
locked, slotItem = nil, 8000
assert(#ns.boxes.Find() == 0, "locked chest: not listed")
assert(ns.boxes.Next() == nil, "locked chest: not offered to the key")
slotItem = 8003
assert(#ns.boxes.Find() == 0, "not on the list: not listed")
slotItem = 8001
assert(#ns.boxes.Find() == 1, "on the list: listed")
-- the slot is locked while the window is open; the bags are read again when the window closes
slotItem, locked = nil, 9000
handlers.BAG_UPDATE_DELAYED()
assert(ns.boxes.Next() == nil, "locked while the window is open: not offered")
locked, slotItem = nil, 9000 -- the window closed, the stack is still there, no bag event came
assert(ns.boxes.Next() == nil, "still the old reading")
handlers.LOOT_CLOSED(); for _, f in ipairs(timers) do f() end
assert(ns.boxes.Next() and ns.boxes.Next().id == 9000, "read again after the window closed")
slotItem = nil
-- the trace of the open events
db.openTrace = {}
now = 3000; locked, slotItem = nil, nil
set({ id = 5000, t = 3000 }); record()
local trace = table.concat(db.openTrace, "\n")
assert(trace:find("|click|") and trace:find("|opened|") and trace:find("container 5000 via click"), "trace has click and the opened window: " .. trace)
for _ = 1, 400 do db.openTrace[#db.openTrace + 1] = "x" end
set({ id = 5000, t = 3000 }); assert(#db.openTrace == 300, "trace capped")
db.openTrace = nil

-- The loot window names its own source: an item GUID is the container, exact however
-- fast the openings follow each other.
local source, guidItem = nil, { ["Item-1-0-A"] = 7100, ["Item-1-0-B"] = 7101 }
GetLootSourceInfo = function() return source end
C_Item = { GetItemIDByGUID = function(g) return guidItem[g] end }
local function ready() handlers.LOOT_READY(true) end
local function closed() handlers.LOOT_CLOSED() end
ns.session = { items = Caught() }
loot = { { link = "item:4000", qty = 3 } }
count = 99; slotItem, locked = nil, nil
now = 5000; source = "Item-1-0-A"; ready(); closed()
assert(ns.session.opened[7100][4000] == 3 and db.boxContents[7100].opened == 1, "source names the container: no click, no lock needed")
assert(ns.LootWindowKind() == nil, "closed: no window")
-- two quick openings of different containers; the clicks are in another order than the windows: the source decides
set({ id = 7101, t = 5000 }); set({ id = 7101, t = 5000.2 })
now = 5000.3; source = "Item-1-0-A"; ready(); closed()
now = 5000.5; source = "Item-1-0-B"; ready(); closed()
assert(ns.session.openedN[7100] == 2 and ns.session.openedN[7101] == 1, "each window to its own container")
-- LOOT_OPENED of a window LOOT_READY handled: one opening; a second READY with another content: another
now = 5001; source = "Item-1-0-A"; ready(); handlers.LOOT_OPENED(true, true)
assert(ns.session.openedN[7100] == 3, "ready and opened of one window count once")
closed()
now = 5002; ready(); now = 5002.05; ready(); now = 5002.25; handlers.LOOT_OPENED(true, true); now = 5002.3; ready()
assert(ns.session.openedN[7100] == 4, "the same window reported again before it closed counts once")
loot = { { link = "item:4000", qty = 3 }, { link = "item:13758", qty = 1 } }
now = 5002.1; ready()
assert(ns.session.openedN[7100] == 4 and ns.session.opened[7100][13758] == 1, "a later report of the same window with more items: no new opening, the item is added")
local before4000 = ns.session.opened[7100][4000]
now = 5002.2; ready()
assert(ns.session.opened[7100][13758] == 1 and ns.session.opened[7100][4000] == before4000, "nothing added twice")
closed()
now = 5002.5; ready()
assert(ns.session.openedN[7100] == 5, "after the close: a new window")
closed()
-- the first report is empty (items not loaded yet), the next one of the same window lists them: one opening, counted
-- once in the chances, announced
local opens = db.containerHits[7100].opens
loot = {}; locked = 7100; now = 5002.7; ready(); locked = nil
loot = { { link = "item:4000", qty = 3 } }; now = 5002.9; ready()
assert(db.containerHits[7100].opens == opens + 1, "the late items count as an opening for the chances")
assert(fired[#fired][1] == "CONTAINER_OPENED" and fired[#fired][3][1].id == 4000, "and are announced")
assert(ns.session.openedN[7100] == 6, "still one opening")
closed()
-- a window of the world (a bobber, a corpse) is no container, whatever was clicked a moment ago
loot = { { link = "item:6359", qty = 1 } }
set({ id = 7100, t = 5003 }); now = 5003.1; source = "GameObject-0-4621-1-6632-35591-00004BA25E"; ready()
assert(ns.LootWindowKind() == "other" and ns.session.openedN[7100] == 6, "object source: not a container")
closed()
-- no readable source: the game's own fishing window is no container either, even with a fresh click
source = nil; IsFishingLoot = function() return true end
set({ id = 7100, t = 5010 }); now = 5010.1; ready()
assert(ns.LootWindowKind() == "other" and ns.session.openedN[7100] == 6, "fishing window with a click: no container")
closed(); IsFishingLoot = nil
-- an item GUID the game cannot turn into an id: the click decides
loot = { { link = "item:4000", qty = 3 } }
source = "Item-1-0-UNKNOWN"; set({ id = 7102, t = 5020 }); now = 5020.1; ready(); closed()
assert(ns.session.openedN[7102] == 1, "unknown GUID falls back to the click")
-- the cast key and the button report one press twice: still one click, so the next window finds none left
source = nil; set({ id = 7103, t = 5030 }); set({ id = 7103, t = 5030 })
now = 5030.1; ready(); closed()
assert(ns.session.openedN[7103] == 1, "one press, one opening")
now = 5030.5; ready()
assert(ns.LootWindowKind() == "other" and ns.session.openedN[7103] == 1, "no click left: the next window is no container")
closed()
-- chat lines of a window that was read are not taken for a second opening, though another click waits
loot = { { link = "item:4000", qty = 3 } }
set({ id = 7104, t = 5040 }); now = 5040.05; set({ id = 7104, t = 5040.05 })
now = 5040.1; ready(); closed()
handlers.CHAT_MSG_LOOT("You receive loot: item:4000x3.")
timers = {}
assert(ns.session.openedN[7104] == 1 and ns.session.opened[7104][4000] == 3, "the window's own chat lines add nothing")
-- no window at all, three quick presses of one container: the bags say how many opened, the lines are summed
loot = {}
count = 2; now = 5100
set({ id = 7105, t = 5100, n = 5 }); set({ id = 7105, t = 5100.3, n = 5 }); set({ id = 7105, t = 5100.6, n = 5 })
now = 5100.7
handlers.CHAT_MSG_LOOT("You receive loot: item:4000x2.")
handlers.CHAT_MSG_LOOT("You receive loot: item:13758.")
timers[#timers]()
assert(ns.session.openedN[7105] == 3 and ns.session.opened[7105][4000] == 2, "three openings by the bag count, loot once: " .. tostring(ns.session.openedN[7105]))
-- clicks of two different containers and only chat lines: not attributed to either
count = 4; now = 5200
set({ id = 7106, t = 5200, n = 5 }); set({ id = 7107, t = 5200.3, n = 5 })
now = 5200.5; handlers.CHAT_MSG_LOOT("You receive loot: item:4000x2.")
timers[#timers]()
assert(ns.session.opened[7106] == nil and ns.session.opened[7107] == nil, "ambiguous: nothing attributed")
-- coins out of a container: the money change while its window is open (and just after), exact
Enum = { LootSlotType = { Money = 1, Item = 0 } }
local money = 1000
GetMoney = function() return money end
local slotKinds = { [1] = 1 }
GetLootSlotType = function(slot) return slotKinds[slot] or 0 end
loot = { { link = "item:4000", qty = 1 } }
count = 99
source = "Item-1-0-A"; now = 6000; ready()
money = 1750; handlers.PLAYER_MONEY()
closed()
money = 1800; now = 6000.2; handlers.PLAYER_MONEY() -- late money event of the same window
assert(db.boxContents[7100].copper == 800 and ns.session.openedCopper[7100] == 800, "coins counted: " .. tostring(db.boxContents[7100].copper))
-- money from something else after the grace time is nobody's
money = 5000; now = 6002; handlers.PLAYER_MONEY()
assert(db.boxContents[7100].copper == 800, "later money change: not counted")
-- quick openings: the coins of the first arrive after the second window began, none are lost
slotKinds = { [1] = 1 }
money = 6000; handlers.PLAYER_MONEY(); source = "Item-1-0-A"; now = 6005; ready(); closed()
now = 6005.1; ready()
money = 6100; handlers.PLAYER_MONEY() -- coins of window one, window two is open
closed()
money = 6250; now = 6005.3; handlers.PLAYER_MONEY()
assert(db.boxContents[7100].copper == 800 + 250, "coins of quick openings: " .. tostring(db.boxContents[7100].copper))
-- a window without a money slot never counts coins
slotKinds = {}
source = "Item-1-0-B"; now = 6010; ready(); money = 5100; handlers.PLAYER_MONEY(); closed()
assert(not db.boxContents[7101].copper, "no money slot: no coins")
GetLootSourceInfo, C_Item = nil, nil
print("chest tests ok")
