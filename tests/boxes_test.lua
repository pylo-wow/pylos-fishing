local dir = arg[1] or "."
local H = dofile(dir .. "/tests/harness.lua")
dofile(dir .. "/tests/frame_stub.lua")()

local fm = H.newFm()
fm.db = { boxContents = { [900] = true } }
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
    return lines and { lines = lines }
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

local boxes = (function() loadfile(dir .. "/Boxes.lua")("PylosFishing", fm) return fm.boxes end)()

bags[0][1] = { itemID = 100, hasLoot = true }
bags[0][2] = { itemID = 101, hasLoot = false }
bags[0][3] = { itemID = 102, hasLoot = true, isLocked = true } -- being looted
bags[1][1] = { itemID = 103, hasLoot = true }                  -- needs a key
tooltips[103] = { { leftText = "Item" }, { leftText = "|cffff0000Locked|r" } }
tooltips[100] = { { leftText = "Item" } }
tooltips[104] = { { leftText = "Item" } }

-- reading
local id, loot, locked = boxes.ReadSlot(0, 3)
H.eq(id .. tostring(loot) .. tostring(locked), "102truetrue", "read slot")
H.eq(boxes.ReadSlot(0, 4), nil, "empty slot")

-- find: no locked slot, no box that needs a key
local found = boxes.All()
H.eq(#found, 1, "one box")
H.eq(found[1].id, 100, "the open one")
H.eq(boxes.known[103] and boxes.known[102] and not boxes.known[101], true, "known")
H.eq(boxes.Is(900) and boxes.Is(100) and not boxes.Is(101), true, "Is")
H.eq(boxes.Open(), 102, "window open")

-- the list is read again only after Stale
bags[0][4] = { itemID = 104, hasLoot = true }
H.eq(#boxes.All(), 1, "not read again")
boxes.Stale()
H.eq(#boxes.All(), 2, "read again")
local first, count = boxes.Next()
H.eq(first.id .. "/" .. count, "100/2", "Next")

-- showLocked skips the tooltip; the answer is kept per item id; a broken tooltip is not kept
fm.db.showLocked = true
boxes.Stale()
H.eq(#boxes.All(), 3, "showLocked")
fm.db.showLocked = false
tooltipCalls = 0
boxes.Stale(); boxes.All(); boxes.Stale(); boxes.All()
H.eq(tooltipCalls, 0, "answers kept per item id")
bags[0][4] = { itemID = 105, hasLoot = true }
tooltips[105] = "error"
tooltipCalls = 0
boxes.Stale(); H.eq(#boxes.All(), 2, "unreadable counts as not locked")
boxes.Stale(); boxes.All()
H.eq(tooltipCalls, 2, "unreadable asked again")
tooltips[105] = { { leftText = H.SECRET }, { leftText = "Locked" } }
issecretvalue = function(v) return v == H.SECRET end
fm.IsHidden = function(v) return v == H.SECRET end
boxes.Stale()
H.eq(#boxes.All(), 1 + 0, "key box dropped after hidden line was skipped")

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

-- a box used by hand
hooks.UseContainerItem(0, 1)
H.eq(remembered[2], 100, "hand use remembered")
hooks.UseContainerItem(0, 2) -- no loot
H.eq(#remembered, 2, "no loot, nothing remembered")

-- LOOT_CLOSED / ITEM_LOCK_CHANGED: one update 0.3 s later
H.emit(fm, "LOOT_CLOSED"); H.emit(fm, "ITEM_LOCK_CHANGED"); H.emit(fm, "LOOT_CLOSED")
H.eq(refreshed, 0, "not yet")
H.advance(0.31)
H.eq(refreshed, 1, "once")
H.emit(fm, "ITEM_LOCK_CHANGED"); H.advance(0.31)
H.eq(refreshed, 2, "again later")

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
H.eq(b.shown and b.containerID, 900, "found by the retries within 0.25 s")
H.eq(refreshed, 1, "the cast key is refreshed")
H.advance(5)
H.eq(refreshed, 1, "and the retries stop")
-- not a known box: no retries
H.listen(fm, "CATCH", { { id = 12345, qty = 1 } })
H.eq(#H.timers, 0, "other items: no timers")
-- the game learns that an item holds loot only later: item data arrives
bags[0][1] = nil; boxes.Update()
bags[0][2] = { itemID = 901, hasLoot = false }
boxes.Update(); H.eq(b.shown, false, "no loot known yet")
bags[0][2].hasLoot = true
H.emit(fm, "GET_ITEM_INFO_RECEIVED"); H.advance(0.31)
H.eq(b.shown and b.containerID, 901, "item data arrived: listed")
-- nothing arrives at all: the once-a-second read finds it
bags[0][2] = nil; boxes.Update()
bags[0][3] = { itemID = 902, hasLoot = true }
H.runAll(fm.ticks)
H.eq(b.shown and b.containerID, 902, "tick read")
fm.mode.on = false
bags[0][3] = nil
H.runAll(fm.ticks); H.eq(b.shown, true, "mode off: no tick read")

print("boxes tests ok")
