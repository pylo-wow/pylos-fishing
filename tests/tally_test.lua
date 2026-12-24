local dir = arg[1] or "."
local H = dofile(dir .. "/tests/harness.lua")

local fm = H.newFm()
fm.db = { zoneStats = {}, quickLoot = true }
function fm.Whereabouts() return 7, "Lake" end
function fm.LinkID(link) return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil end
local quality = { [2001] = 1, [2002] = 0, [2003] = 1 }
function fm.ItemQuality(id) return quality[id] end
local line = { out = true, notes = {} }
fm.line = { IsOut = function() return line.out end, Note = function(kind) line.notes[#line.notes + 1] = kind end }
local session
function fm.RunningSession() return session end
local kind, containerNow = "fishing", false
function fm.LootWindowKind() return kind end
function fm.ContainerLootNow() return containerNow end
local sources = {}
function fm.NoteLootSource(guid) sources[#sources + 1] = guid end
fm.mode = { on = true }
fm.data = { ESCAPE_NAMES = { ERR_FISH_ESCAPED = true }, EARLY_NAMES = { ERR_FISH_NOT_HOOKED = true } }
ERR_FISH_ESCAPED, ERR_FISH_NOT_HOOKED = "Your fish got away.", "Your cast was too early."
LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %s.", "You receive loot: %sx%d."
LOOT_ITEM_PUSHED_SELF, LOOT_ITEM_PUSHED_SELF_MULTIPLE = "You receive item: %s.", "You receive item: %sx%d."

local function link(id) return "|cff1eff00|Hitem:" .. id .. "::::|h[Item" .. id .. "]|h|r" end
local loot, lootSource, gameFishing, looted = {}, "GameObject-0-1-2-3-35591-4", false, {}
GetNumLootItems = function() return #loot end
GetLootSlotLink = function(slot) return loot[slot] and link(loot[slot].id) end
GetLootSlotInfo = function(slot) return nil, nil, loot[slot].qty end
GetLootSourceInfo = function() return lootSource end
IsFishingLoot = function() return gameFishing end
LootSlot = function(slot) looted[#looted + 1] = slot end
GetGameMessageInfo = function(code) if code == 1 then return "ERR_FISH_ESCAPED" end end

loadfile(dir .. "/Tally.lua")("PylosFishing", fm)
local tally = fm.tally
local function zone() return tally.Zone(true) end

local function cast()
    line.out = true
    H.emit(fm, "UNIT_SPELLCAST_CHANNEL_START", "player")
end
local function stopLine()
    line.out = false
    H.emit(fm, "UNIT_SPELLCAST_CHANNEL_STOP", "player")
end
local function window(event, arg)
    H.emit(fm, event or "LOOT_READY", arg)
end
local function count(event) return (H.fired(fm, event)) end

-- zone record
H.eq(tally.Zone(true), nil, "read only creates nothing")
local rec, mapID, name = tally.Zone()
H.eq(rec.name .. mapID .. name, "Lake7Lake", "zone created")
H.eq(fm.db.zoneStats["7"], rec, "keyed by map id")

-- casts: only when the line is out; session counts too
session = { items = {} }
line.out = false
H.emit(fm, "UNIT_SPELLCAST_CHANNEL_START", "player")
H.eq(zone().casts, 0, "line not out")
H.emit(fm, "UNIT_SPELLCAST_CHANNEL_START", "party1")
line.out = true
cast()
H.eq(zone().casts .. "/" .. session.casts, "1/1", "cast counted")

-- is it fishing loot?
H.eq(tally.IsFishingLoot(), true, "cast with line out")
H.advance(31)
H.eq(tally.IsFishingLoot(), false, "cast too long ago")
cast(); H.advance(10); stopLine()
H.eq(tally.IsFishingLoot(), true, "just stopped")
H.advance(3.1)
H.eq(tally.IsFishingLoot(), false, "stopped long ago")
gameFishing = true
H.eq(tally.IsFishingLoot(), true, "game says so")
gameFishing = false
IsFishingLoot = function() error("gone") end
H.eq(tally.IsFishingLoot(), false, "throwing game function")
IsFishingLoot = function() return gameFishing end

-- one window reported three times is one catch; later reports add only the surplus
cast(); stopLine()
loot = { { id = 2001, qty = 1 } }
window("LOOT_READY"); window("LOOT_OPENED"); window("LOOT_READY")
H.eq(count("CATCH"), 1, "one catch")
H.eq(zone().catches .. "/" .. zone().items[2001], "1/1", "zone")
H.eq(#sources, 1, "loot source noted once")
local _, first = H.fired(fm, "CATCH")
loot = { { id = 2001, qty = 1 }, { id = 2003, qty = 2 } }
window("LOOT_READY")
local more, last = H.fired(fm, "CATCH_MORE")
H.eq(more, 1, "more")
H.eq(#last[1] .. "/" .. last[1][1].id .. "/" .. last[1][1].qty, "1/2003/2", "only the surplus")
H.eq(zone().items[2003] .. "/" .. zone().catches, "2/1", "added, not a new catch")
H.eq(session.items[2003], 2, "session too")

-- a different window right after the last catch is ignored, a later one counts
H.emit(fm, "LOOT_CLOSED")
loot = { { id = 2002, qty = 1 } }
H.advance(0.5)
window("LOOT_READY")
H.eq(count("CATCH"), 1, "too soon")
H.advance(1)
H.emit(fm, "LOOT_CLOSED")
cast(); stopLine()
window("LOOT_READY")
H.eq(count("CATCH"), 2, "second catch")

-- ignored windows
local function ignored(why, setup, undo)
    H.advance(5); H.emit(fm, "LOOT_CLOSED")
    cast(); stopLine()
    local before = count("CATCH")
    setup()
    loot = { { id = 2001, qty = 1 } }
    window("LOOT_READY")
    H.eq(count("CATCH"), before, why)
    undo()
end
ignored("container window", function() kind = "container" end, function() kind = "fishing" end)
ignored("mob", function() lootSource = "Creature-0-1" end, function() lootSource = "GameObject-0-1-2-3-35591-4" end)
ignored("herb", function() lootSource = "GameObject-0-1-2-3-9999-4" end, function() lootSource = "GameObject-0-1-2-3-35591-4" end)
-- a hidden source is read as no source: the catch counts, nothing is noted
H.advance(5); H.emit(fm, "LOOT_CLOSED"); cast(); stopLine()
lootSource = H.SECRET; loot = { { id = 2001, qty = 1 } }
window("LOOT_READY")
lootSource = "GameObject-0-1-2-3-35591-4"
H.eq(count("CATCH"), 3, "hidden source read as no source")
H.eq(#sources, 2, "no source to note")
ignored("container loot without the game's word", function() containerNow = true end, function() containerNow = false end)
H.advance(40)
cast(); line.out = false
H.advance(40)
local before = count("CATCH")
window("LOOT_READY")
H.eq(count("CATCH"), before, "not fishing at all")
gameFishing = true; containerNow = true
loot = { { id = 2001, qty = 1 } }
window("LOOT_READY")
H.eq(count("CATCH"), before + 1, "game says fishing: container flag does not matter")
gameFishing = false; containerNow = false
loot = {}
H.advance(5); H.emit(fm, "LOOT_CLOSED"); cast(); stopLine()
window("LOOT_READY")
H.eq(count("CATCH"), before + 1, "empty window")

-- a paused session gets nothing, the zone still counts
local sessionCatches, zoneCatches = session.catches, zone().catches
local running = session
session = nil
H.advance(5); H.emit(fm, "LOOT_CLOSED"); cast(); stopLine()
loot = { { id = 2001, qty = 1 } }
window("LOOT_READY")
H.eq(running.catches, sessionCatches, "paused session")
H.eq(zone().catches, zoneCatches + 1, "zone counts")
local _, lastCatch = H.fired(fm, "CATCH")
H.eq(lastCatch[3], nil, "no session in the event")
session = running

-- own auto loot: last slot first, not when the game loots itself, not when off
H.advance(5); H.emit(fm, "LOOT_CLOSED"); cast(); stopLine()
loot = { { id = 2001, qty = 1 }, { id = 2003, qty = 1 } }
looted = {}
window("LOOT_READY", false)
H.eq(table.concat(looted, ","), "2,1", "auto loot order")
looted = {}
window("LOOT_OPENED", true)
H.eq(#looted, 0, "game loots by itself")
fm.db.quickLoot = false
window("LOOT_OPENED", false)
H.eq(#looted, 0, "auto loot off")
fm.db.quickLoot = true
LootSlot = function() error("x") end
window("LOOT_OPENED", false) -- must not throw
LootSlot = function(slot) looted[#looted + 1] = slot end

-- chat patterns
local id, amount = tally.ReadChat("You receive loot: " .. link(2001) .. "x3.")
H.eq(id .. "/" .. amount, "2001/3", "amount")
id, amount = tally.ReadChat("You receive item: " .. link(2001) .. ".")
H.eq(id .. "/" .. amount, "2001/1", "no amount")
H.eq(tally.ReadChat("You laugh."), nil, "no pattern")
H.eq(tally.ReadChat(H.SECRET), nil, "hidden text")
H.eq(tally.ReadChat(nil), nil, "nil text")

-- chat for loot taken before we could read it
H.advance(5); H.emit(fm, "LOOT_CLOSED"); cast(); stopLine()
before = count("CATCH")
H.emit(fm, "CHAT_MSG_LOOT", "You receive loot: " .. link(2003) .. ".")
H.emit(fm, "CHAT_MSG_LOOT", "You receive loot: " .. link(2003) .. "x2.")
H.emit(fm, "CHAT_MSG_LOOT", H.SECRET)
H.eq(count("CATCH"), before, "collecting")
H.advance(0.5)
H.eq(count("CATCH"), before + 1, "recorded as one catch")
local _, chatCatch = H.fired(fm, "CATCH")
H.eq(#chatCatch[1] .. "/" .. chatCatch[1][1].qty, "1/3", "added up")
H.emit(fm, "CHAT_MSG_LOOT", "You receive loot: " .. link(2003) .. ".")
H.advance(1)
H.eq(count("CATCH"), before + 1, "later line of the same catch")

-- a new cast before the lines were put together: they are the catch of the old one
H.advance(5); cast(); stopLine(); before = count("CATCH")
H.emit(fm, "CHAT_MSG_LOOT", "You receive loot: " .. link(2003) .. ".")
cast(); H.eq(count("CATCH"), before + 1, "recorded as the new cast begins"); H.advance(0.5); H.eq(count("CATCH"), before + 1, "once"); stopLine(); H.advance(5)

-- chat while a window was recorded: only the excess counts
H.advance(5); H.emit(fm, "LOOT_CLOSED"); cast(); stopLine()
loot = { { id = 2001, qty = 2 } }
window("LOOT_READY")
local moreBefore = count("CATCH_MORE")
H.emit(fm, "CHAT_MSG_LOOT", "You receive loot: " .. link(2001) .. "x2.")
H.eq(count("CATCH_MORE"), moreBefore, "already counted")
H.emit(fm, "CHAT_MSG_LOOT", "You receive loot: " .. link(2001) .. ".")
H.eq(count("CATCH_MORE"), moreBefore + 1, "one more")
_, last = H.fired(fm, "CATCH_MORE")
H.eq(last[1][1].qty, 1, "excess")

-- chat too late, or from a container
H.advance(5); H.emit(fm, "LOOT_CLOSED"); cast(); stopLine()
before = count("CATCH")
H.advance(4.1)
H.emit(fm, "CHAT_MSG_LOOT", "You receive loot: " .. link(2001) .. ".")
H.advance(1)
H.eq(count("CATCH"), before, "more than 4 s after the stop")
cast(); stopLine(); containerNow = true
H.emit(fm, "CHAT_MSG_LOOT", "You receive loot: " .. link(2001) .. ".")
H.advance(1)
H.eq(count("CATCH"), before, "container loot")
containerNow = false

-- a mob's window forgets the stop, so its chat lines are no catch
H.advance(5); cast(); stopLine()
lootSource = "Creature-0-1"; loot = { { id = 2001, qty = 1 } }
window("LOOT_READY")
lootSource = "GameObject-0-1-2-3-35591-4"
before = count("CATCH")
H.emit(fm, "CHAT_MSG_LOOT", "You receive loot: " .. link(2001) .. ".")
H.advance(1)
H.eq(count("CATCH"), before, "mob chat")

-- escapes: by game message name, by text, old clients, hidden
local e0 = zone().escapes
H.emit(fm, "UI_ERROR_MESSAGE", 1, "anything")
H.eq(zone().escapes, e0 + 1, "by name")
H.eq(line.notes[#line.notes], "escape", "line told")
H.listen(fm, "x")
for _, fn in ipairs(fm.logins) do fn() end
H.emit(fm, "UI_INFO_MESSAGE", 99, ERR_FISH_NOT_HOOKED)
H.eq(zone().early, 1, "early by text")
H.eq(line.notes[#line.notes], "early", "early noted")
H.emit(fm, "UI_ERROR_MESSAGE", 99, ERR_FISH_ESCAPED)
H.eq(zone().escapes, e0 + 2, "old client, text only")
H.emit(fm, "UI_ERROR_MESSAGE", 99, H.SECRET)
H.emit(fm, "UI_ERROR_MESSAGE", 99, "Something else")
GetGameMessageInfo = function() error("gone") end
H.emit(fm, "UI_ERROR_MESSAGE", 1, ERR_FISH_ESCAPED)
H.eq(zone().escapes, e0 + 3, "throwing GetGameMessageInfo falls back to the text")
GetGameMessageInfo = function() return H.SECRET end
H.emit(fm, "UI_ERROR_MESSAGE", 1, "nothing")
H.eq(zone().escapes, e0 + 3, "hidden name, unknown text")

-- a channel that is no fishing (first aid, a wand): loot right after it is no catch
H.advance(100)
gameFishing = false
H.emit(fm, "UNIT_SPELLCAST_CHANNEL_START", "player")
H.advance(2)
stopLine()
H.eq(tally.IsFishingLoot(), false, "another channel: no fishing loot")
line.out = true; cast(); stopLine(); H.advance(10)
H.emit(fm, "UNIT_SPELLCAST_CHANNEL_START", "player") -- line.out is false: another channel
H.advance(2)
stopLine()
H.eq(tally.IsFishingLoot(), false, "another channel shortly after fishing: no fishing loot")

print("tally tests ok")
