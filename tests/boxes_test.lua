local dir = arg[1] or "."
local H = dofile(dir .. "/tests/harness.lua")
dofile(dir .. "/tests/frame_stub.lua")()

local fm = H.newFm()
fm.db = {}
fm.data = { CONTAINERS = { [100] = true, [102] = true, [104] = true, [900] = true, [901] = true, [902] = true }, LOCKED_CHESTS = { [103] = true } }
LOCKED = "Locked"

-- bags: bags[bag][slot] = item; tooltips[id] = lines
local bags = { [0] = {}, [1] = {} }
local tooltips, tooltipCalls = {}, 0
C_Container = {
    GetContainerItemInfo = function(bag, slot) return bags[bag][slot] end,
    UseContainerItem = function() end,
}
C_TooltipInfo = { GetBagItem = function(bag, slot)
    tooltipCalls = tooltipCalls + 1
    local lines = tooltips[bags[bag][slot].itemID]
    if lines == "error" then error("no tooltip") end
    return { lines = lines or { { leftText = "Item" } } }
end }
function fm.EachBagItem(fn)
    for bag = 0, 1 do
        for slot = 1, 4 do
            local item = bags[bag][slot]
            if item then fn(item.itemID, bag, slot) end
        end
    end
end
local hooks = {}
function hooksecurefunc(tbl, name, fn) hooks[name] = fn end
local remembered = {}
function fm.RememberContainer(id) remembered[#remembered + 1] = id end
local refreshed = 0
fm.keys = { Refresh = function() refreshed = refreshed + 1 end }
local tip = { SetOwner = function() end, AddLine = function() end, Show = function() end, SetHyperlink = function() error("x") end }
function fm.Tooltip() return tip end
function fm.HideTooltip() end

fm.WhenMode = function() end
-- what opens by themselves needs: auto loot, free slots, nothing else going on
local cvar, free, out, eating, channel = "1", 10, nil, false, nil
local uses, said = {}, {}
fm.GetCVar = function() return cvar end
fm.Print = function(text) said[#said + 1] = text end
fm.ItemCount = function(id) local n = 0; for bag = 0, 1 do for slot = 1, 4 do local item = bags[bag][slot]; if item and item.itemID == id then n = n + (item.n or 1) end end end return n end
fm.supply = { Eating = function() return eating end }
fm.steps = {}
fm.line = { FIRST = 3, IsOut = function() return out ~= nil end }
C_Container.GetContainerNumFreeSlots = function(bag) return bag == 0 and free or bag == 1 and 50 or 0, bag == 1 and 32 or 0 end -- bag 1 is a herb bag here
C_Container.UseContainerItem = function(bag, slot) uses[#uses + 1] = bag .. "/" .. slot end
UnitCastingInfo = function() end
UnitChannelInfo = function() return channel end
local boxes = (function() loadfile(dir .. "/Boxes.lua")("PylosFishing", fm) return fm.boxes end)()

bags[0][1] = { itemID = 100, hasLoot = true }
bags[0][2] = { itemID = 101, hasLoot = false }
bags[0][3] = { itemID = 102, hasLoot = true, isLocked = true } -- being looted
bags[1][1] = { itemID = 103, hasLoot = true }                  -- a locked chest: not on the open list
tooltips[103] = { { leftText = "Item" }, { leftText = "|cffff0000Locked|r" } }
tooltips[100] = { { leftText = "Item" } }
tooltips[104] = { { leftText = "Item" } }

-- reading
local id, loot, locked = boxes.ReadSlot(0, 3)
H.eq(id .. tostring(loot) .. tostring(locked), "102truetrue", "read slot")
H.eq(boxes.ReadSlot(0, 4), nil, "empty slot")

-- find: only the listed ones, no locked slot, no locked chest, whatever the item data says
local found = boxes.All()
H.eq(#found, 1, "one box")
H.eq(found[1].id, 100, "the open one")
H.eq(boxes.Is(900) and boxes.Is(100) and boxes.Is(103) and not boxes.Is(101), true, "Is: the open list and the locked chests")
H.eq(boxes.Open(), 102, "window open")

-- the list is read again only after Update
bags[0][4] = { itemID = 104, hasLoot = true }
H.eq(#boxes.All(), 1, "not read again")
boxes.Update()
H.eq(#boxes.All(), 2, "read again")
local first, count = boxes.Next()
H.eq(first.id .. "/" .. count, "100/2", "Next")

-- what is not on the list is never offered, with loot or without, and the tooltip is never asked
bags[0][4] = { itemID = 105, hasLoot = true }
tooltipCalls = 0
boxes.Update(); H.eq(#boxes.All(), 1, "not on the list: not offered")
H.eq(tooltipCalls, 0, "no tooltip read")
-- on the list, the item data does not matter: a box the game does not know to hold loot yet is offered
bags[0][4] = { itemID = 104, hasLoot = false }
boxes.Update(); H.eq(#boxes.All(), 2, "on the list without loot data: offered")

-- the button
local b = boxes.CreateButton(UIParent, 10, -20, 90)
H.eq(b.name, "PylosFishingOpenButton", "name")
H.eq(b:GetAttribute("useOnKeyDown"), false, "key down off")
function b:Enable() self.disabled = false end
function b:Disable() self.disabled = true end
bags[0][4] = nil
boxes.Update()
H.eq(b:GetAttribute("macrotext"), "/use 0 1", "macro")
H.eq(b.text, "Open (1)", "text")
H.eq(b.shown and not b.disabled, true, "shown, enabled")
H.eq(b.containerID, 100, "containerID")
b.scripts.PostClick(b)
H.eq(remembered[1], 100, "PostClick")

-- combat: nothing changes until it ends
H.combat = true
bags[0][1] = nil
boxes.Update()
H.eq(b:GetAttribute("macrotext"), "/use 0 1", "unchanged in combat")
H.combat = false
H.emit(fm, "PLAYER_REGEN_ENABLED")
H.eq(b.shown, false, "hidden once combat ended")
H.eq(b:GetAttribute("macrotext"), nil, "no macro")
H.eq(b.disabled, true, "disabled")

-- folded window hides the button
bags[0][1] = { itemID = 100, hasLoot = true }
boxes.Update(); H.eq(b.shown, true, "shown again")
fm.panelFolded = true
boxes.Update(); H.eq(b.shown, false, "folded")
fm.panelFolded = false
-- they open by themselves while fishing mode is on: no button then; mode or option off, no auto loot, bags too full: the button is back
fm.mode = { on = true }
boxes.Update(); H.eq(b.shown, false, "opens by itself in fishing mode: no button")
cvar = "0"; boxes.Update(); H.eq(b.shown, true, "no auto loot: button"); cvar = "1"
free = 4; boxes.Update(); H.eq(b.shown, true, "bags too full: button"); free = 10
fm.db.autoOpen = false
boxes.Update(); H.eq(b.shown, true, "auto open off: button")
fm.db.autoOpen = nil; fm.mode.on = false
boxes.Update(); H.eq(b.shown, true, "fishing mode off: button back")
fm.mode = nil; H.advance(1); uses, remembered = {}, { 100 }

-- a box used by hand
hooks.UseContainerItem(0, 1)
H.eq(remembered[2], 100, "hand use remembered")
hooks.UseContainerItem(0, 2) -- no loot
H.eq(#remembered, 2, "no loot, nothing remembered")

-- LOOT_CLOSED / ITEM_LOCK_CHANGED: one update 0.3 s later
H.emit(fm, "LOOT_CLOSED"); H.emit(fm, "ITEM_LOCK_CHANGED"); H.emit(fm, "LOOT_CLOSED")
H.eq(#H.timers, 1, "one reading for all of them")
H.advance(0.31); H.eq(#H.timers, 0, "done")
H.emit(fm, "ITEM_LOCK_CHANGED"); H.eq(#H.timers, 1, "again later"); H.advance(0.31)

-- a box caught but missed by every bag event: its slot is locked for a while, no event says when it is free
H.timers = {}
fm.mode = { on = true }
bags[0][1], bags[0][2], bags[0][3], bags[1][1] = nil, nil, nil, nil
boxes.Update()
H.eq(b.shown, false, "nothing to open")
bags[0][1] = { itemID = 900, hasLoot = true, isLocked = true }
refreshed = 0
H.listen(fm, "CATCH", { { id = 900, qty = 1 } })
H.eq(b.shown, false, "locked: not yet")
H.advance(1)
H.eq(b.shown, false, "still locked after 1 s")
bags[0][1].isLocked = false -- unlocked without an event
H.advance(0.3)
H.advance(0.05); H.eq(table.concat(uses, " "), "0/1", "found by the retries within 0.25 s and opened")
bags[0][1] = nil; H.advance(5); H.eq(#uses, 1, "once")
cvar = "0" -- from here the button shows what is found
-- not a known box: no retries
H.listen(fm, "CATCH", { { id = 12345, qty = 1 } })
H.eq(#H.timers, 0, "other items: no timers")
bags[0][1], bags[0][4] = nil, nil; boxes.Update()
bags[0][2] = { itemID = 777, hasLoot = true }
boxes.Update(); H.eq(b.shown, false, "loot but not on the list: not offered")
-- nothing arrives at all: the once-a-second read finds it
bags[0][2] = nil; boxes.Update()
bags[0][2] = nil
bags[0][3] = { itemID = 902, hasLoot = true }
H.runAll(fm.ticks)
H.eq(b.shown and b.containerID, 902, "tick read")
fm.mode.on = false
bags[0][3] = nil
H.runAll(fm.ticks); H.eq(b.shown, true, "mode off: no tick read")

-- opening by themselves, one after the other, and everything that must hold it back
do
    cvar, fm.mode.on = "1", true
    for bag = 0, 1 do for slot = 1, 4 do bags[bag][slot] = nil end end
    boxes.Update(); H.advance(40); uses, said = {}, {}
    local function Fill() bags[0][1], bags[0][2] = { itemID = 100, n = 2, hasLoot = true }, { itemID = 900, hasLoot = true } end
    local function Tick(what, want) uses = {}; boxes.Update(); H.advance(0.1); H.eq(table.concat(uses, " "), want, what) end
    Fill()
    Tick("the first one", "0/1"); H.eq(remembered[#remembered], 100, "remembered")
    Tick("not again while it opens", "")
    H.emit(fm, "LOOT_READY"); H.emit(fm, "LOOT_OPENED"); bags[0][1].n = 1; Tick("its loot window is open", "")
    H.emit(fm, "LOOT_CLOSED"); Tick("the next of the pile", "0/1")
    bags[0][1] = nil; Tick("the next kind", "0/2"); bags[0][2] = nil; Tick("all open", "")
    local function Held(what, on, off) Fill(); on(); Tick(what, ""); off(); Tick(what .. ": over", "0/1"); bags[0][1], bags[0][2] = nil, nil; Tick("", "") end
    Held("a fight", function() H.combat = true end, function() H.combat = false end)
    Held("eating", function() eating = true end, function() eating = false end)
    Held("a lure being applied", function() UnitCastingInfo = function() return "Lure" end end, function() UnitCastingInfo = function() end end)
    Held("another channel", function() channel = "First Aid" end, function() channel = nil end)
    MerchantFrame = { IsShown = function() return true end }
    Held("a merchant: it would be sold", function() end, function() MerchantFrame = nil end)
    Enum = { PlayerInteractionType = { Banker = 8 } }
    C_PlayerInteractionManager = { IsInteractingWithNpcOfType = function(kind) return kind == 8 end }
    Held("a bank under another addon's window: it would be stored", function() end, function() C_PlayerInteractionManager = nil end)
    Held("the option", function() fm.db.autoOpen = false end, function() fm.db.autoOpen = nil end)
    Held("no auto loot", function() cvar = "0" end, function() cvar = "1" end)
    Held("line out, a bite can come before it is done", function() out = true; channel = "Fishing"; fm.line.outSince = GetTime() - 4.3 end, function() fm.line.outSince = GetTime() - 4 end)
    Held("line out, the key casts again", function() out = true; channel = "Fishing"; fm.line.outSince = GetTime() - 2.8 end, function() fm.line.outSince = GetTime() - 3 end)
    -- a cast alone starts it, right after the time to cast again
    Fill(); uses = {}; out, fm.line.outSince = true, GetTime(); boxes.Update(); fm.Fire("LINE_OUT"); H.advance(2.9); H.eq(#uses, 0, "not yet"); H.advance(0.2); H.eq(table.concat(uses, " "), "0/1", "after 3 s")
    bags[0][1], bags[0][2] = nil, nil; Tick("", "")
    out, channel, fm.line.outSince = nil, nil, nil
    Held("reeled in, the loot window of the catch is still to come", function() fm.line.cast = {} end, function() fm.line.cast.result = "catch" end)
    Held("reeled in a second ago: the next cast is about to come", function() fm.line.cast = { result = "catch", stopped = GetTime() - 1 } end, function() fm.line.cast.stopped = GetTime() - 2 end)
    fm.line.cast = nil
    Held("Shift held: auto loot is off then", function() IsModifiedClick = function(name) return name == "AUTOLOOTTOGGLE" end end, function() IsModifiedClick = nil end)
    Held("bags too full", function() free = 4 end, function() free = 5 end); H.eq(#said, 1, "said once")
    -- one that stays in the bags rests, and the button is there for it
    Fill(); Tick("tried", "0/1"); H.advance(3); Tick("it stayed", ""); boxes.Update(); H.eq(b.shown, true, "button"); H.advance(30); Tick("30 s later", "0/1")
    -- sorted meanwhile: never use what is in its place now
    bags[0][1], bags[0][2] = nil, nil; Tick("", ""); H.advance(1); Fill(); boxes.Update(); bags[0][1] = { itemID = 555 }; uses = {}; H.advance(0.04)
    H.advance(0.02); assert(uses[1] ~= "0/1", "another item in the slot is left alone")
    fm.mode.on = false
end

-- the real lists: 26 to open, 4 locked chests, no id in both, the locked ones are never offered
local real = { OnLogin = function() end }
assert(loadfile(dir .. "/Data.lua"))("PylosFishing", real)
local open, shut = 0, 0
for id in pairs(real.data.CONTAINERS) do open = open + 1; assert(not real.data.LOCKED_CHESTS[id], id .. " is in both lists") end
for _ in pairs(real.data.LOCKED_CHESTS) do shut = shut + 1 end
H.eq(open .. "/" .. shut, "26/4", "the fixed lists")
assert(real.data.CONTAINERS[21228] and real.data.LOCKED_CHESTS[13875] and not real.data.CONTAINERS[15874], "known members")

print("boxes tests ok")
