-- Offline check: the key bindings per state, the key helpers and the bobber state.
local dir = arg[1]
dofile(dir .. "/tests/frame_stub.lua")()
local now, combat, binds, cleared = 100, false, {}, 0
GetTime = function() return now end
InCombatLockdown = function() return combat end
ClearOverrideBindings = function() binds = {}; cleared = cleared + 1 end
SetOverrideBindingClick = function(_, _, key, button) binds[key] = "click:" .. button end
SetOverrideBinding = function(_, _, key, action) binds[key] = "bind:" .. action end
BINDING_NAME_INTERACTTARGET = "Interact"
local channel, guid = nil, nil
handlers, listens = {}, {}
UnitChannelInfo = function() if channel then return channel, nil, nil, nil, nil, nil, nil, 131474 end end
UnitExists = function() return false end
UnitCastingInfo = function() end
UnitGUID = function() return guid end
UnitName = function() return "Fishing Bobber" end
local ns = { pad = { Active = function() return false end , FreeCursorSoon = function() end },
    supply = {},
    MAIN_HAND = 16, OFF_HAND = 17, IsHidden = function() end, db = { castKey = "F", autoSupplies = false, rightClickCast = true, padCast = "PAD1" }, char = { usualGear = {} },
    data = { LURE_SPELLS = { [8087] = true }, FISHING_SPELLS = { [131474] = true }, BOBBER_ENTRY = "35591" }, skillName = "Fishing",
    On = function(e, f) if e == "BAG_UPDATE_DELAYED" and not handlers[e] then handlers.used = f end handlers[e] = f end, Listen = function(e, f) listens[e] = f end, OnInit = function() end, GetCVar = function() end, rod = { Held = function() return true end }, RememberContainer = function() end, OnLogin = function() end, OnTick = function() end, }
C_Timer = { After = function() end }
for _, f in ipairs({ "Steps", "Keys", "Line" }) do assert(loadfile(dir .. "/" .. f .. ".lua"))("PylosFishing", ns) end
ns.mode = { on = true }

-- keys
assert(ns.keys.Valid("F") and ns.keys.Valid("SHIFT-F") and ns.keys.Valid("BUTTON4") and not ns.keys.Valid("f 1"), "key text")
assert(ns.keys.Names() == "F", "pad button not named while no controller is active")
ns.pad.Active = function() return true end
assert(ns.keys.Names() == "F / PAD1" and #ns.keys.Bound() == 2, "pad button joins the key")
ns.pad.Active = function() return false end

-- idle: the key casts
ns.keys.Bind()
assert(binds.F == "click:PylosFishingKey", "idle: cast button")
assert(binds.PAD1 == "click:PylosFishingKey", "bound without a controller too: it may wake up with this press")
ns.mode.on = false; ns.keys.Bind(); assert(next(binds) == nil, "mode off: nothing bound")
ns.mode.on = true

-- the cancel button is bound only while the line is out
ns.db.padStop = "PAD2"; ns.pad.Active = function() return true end
ns.keys.Bind(); assert(binds.PAD2 == nil, "idle: the cancel button is the game's")
channel = "Fishing"; ns.line.outSince = now
ns.keys.Bind(); assert(binds.PAD2 == "click:PylosFishingCancel", "line out: B cancels the cast")
channel = nil; ns.line.outSince = nil
ns.keys.Bind(); assert(binds.PAD2 == nil, "line in: free again")
ns.db.padStop = nil; ns.pad.Active = function() return false end

-- Y mounts, X drinks the draught only when it is due (no buff, or under 60 s left) and one is in the bags
ns.db.padMount, ns.db.padWalk = "PAD4", "PAD3"; ns.pad.Active = function() return true end
local walkLeft, potions = 0, 1
ns.supply.WaterWalk = function() return walkLeft end
ns.ItemCount = function(id) return id == 8827 and potions or 0 end
ns.keys.Bind()
assert(binds.PAD4 == "click:PylosFishingMount", "Y: mount")
assert(binds.PAD3 == "click:PylosFishingWalk", "no buff: X drinks the draught")
walkLeft = 59; ns.keys.Bind(); assert(binds.PAD3 == "click:PylosFishingWalk", "under 60 s left: X drinks")
walkLeft = 61; ns.keys.Bind(); assert(binds.PAD3 == nil, "61 s left: X stays the game's")
walkLeft = nil; ns.keys.Bind(); assert(binds.PAD3 == nil, "buff unknown: X stays the game's")
walkLeft = 0; potions = 0; ns.keys.Bind(); assert(binds.PAD3 == nil, "no draught in the bags: X stays the game's")
assert(binds.PADLSTICK == "bind:TOGGLEAUTORUN", "left stick pressed: autorun")
ns.db.padMount = "PADLSTICK"; ns.keys.Bind()
assert(binds.PADLSTICK == "click:PylosFishingMount", "a button set on the stick keeps it")
ns.db.padMount = "PAD4"
ns.db.padMount, ns.db.padWalk = nil, nil; ns.pad.Active = function() return false end
-- the same on keys of the keyboard: no controller needed
ns.db.keyMount, ns.db.keyWalk = "M", "N"; walkLeft = 0; potions = 1; ns.keys.Bind()
assert(binds.M == "click:PylosFishingMount" and binds.N == "click:PylosFishingWalk", "keyboard keys: mount and draught")
walkLeft = 61; ns.keys.Bind(); assert(binds.M and binds.N == nil, "draught not due: its key stays the game's")
ns.db.keyMount = "F"; ns.keys.Bind(); assert(binds.F ~= "click:PylosFishingMount", "the cast key is not taken for the mount")
ns.db.keyMount, ns.db.keyWalk = nil, nil
assert(ns.keys.Clash("keyMount", "F") == "cast key" and ns.keys.Clash("castKey", "F") == nil, "a key has one job")
-- a second cast key does the same; it is not taken for the mount, and the same key twice is one
ns.db.castKey2, ns.db.keyMount = "G", "G"; ns.keys.Bind(); assert(binds.F == "click:PylosFishingKey" and binds.G == binds.F and table.concat(ns.keys.Bound(), " ") == "F G PAD1", "both cast")
ns.db.keyMount = nil; assert(ns.keys.Clash("castKey", "G") == "second cast key" and ns.keys.Clash("castKey2", "F") == "cast key", "each its own")
ns.db.castKey = nil; ns.keys.Bind(); assert(binds.G == "click:PylosFishingKey" and not binds.F, "the second one alone")
ns.db.castKey, ns.db.castKey2 = "F", "F"; assert(table.concat(ns.keys.Bound(), " ") == "F PAD1", "twice the same"); ns.db.castKey2 = nil; ns.keys.Bind()

-- B also cancels the lure being applied
ns.db.padStop = "PAD2"; ns.pad.Active = function() return true end
handlers.UNIT_SPELLCAST_START("player", nil, 8087); assert(binds.PAD2 == "click:PylosFishingCancel", "lure cast: B cancels it")
handlers.UNIT_SPELLCAST_START("player", nil, 1); handlers.UNIT_SPELLCAST_SUCCEEDED("player", nil, 1)
assert(binds.PAD2 == "click:PylosFishingCancel", "another spell does not end it")
handlers.UNIT_SPELLCAST_SUCCEEDED("player", nil, 8087); assert(binds.PAD2 == nil, "lure done: B is free")
ns.db.padStop = nil; ns.pad.Active = function() return false end

-- line out and bobber known: the key hooks
channel = "Fishing"; ns.line.outSince = now; now = now + 4; guid = "GameObject-0-1-2-3-35591-00AB"
assert(ns.line.Look() == "reached", "own bobber")
ns.line.bobber = "reached"; ns.keys.Bind()
assert(binds.F == "bind:INTERACTTARGET", "line out: hook")
-- in the first 3 s the key casts again, then it hooks, from the first cast of a new player on
local was = now; now = now - 1.1
ns.keys.Bind(); assert(binds.F == "click:PylosFishingKey", "2.9 s: cast again")
ns.keys.Bind(); assert(binds.BUTTON2 == "bind:INTERACTTARGET", "right click reels in before the bite window too")
now = was - 0.9; ns.keys.Bind(); assert(binds.F == "bind:INTERACTTARGET", "3.1 s: hook")
now = was
ns.keys.Bind()
-- a click on the icon of the cast window: as the cast key, only while the mouse is on it
assert(binds.BUTTON1 == nil); ns.keys.Hover(true); assert(binds.BUTTON1 == binds.F and binds.F == "bind:INTERACTTARGET", "the mouse is on it: reels in")
do
    local bind = SetOverrideBinding; SetOverrideBinding = function(o, p, key, action) if action then bind(o, p, key, action) else binds[key] = nil end end
    local before = cleared; ns.keys.Hover(false); assert(binds.BUTTON1 == nil and binds.F and cleared == before, "left: the mouse button is the game's, the rest stays")
    combat = true; ns.keys.Hover(true); assert(binds.BUTTON1 == nil, "not in a fight"); ns.keys.Hover(false); combat = false
    SetOverrideBinding = bind
end
-- the soft interact target is not the bobber (a mob, an NPC, another object, nothing): the key never interacts
for _, state in ipairs({ "covered", "object", "far" }) do
    ns.line.bobber = state; ns.keys.Bind()
    assert(binds.F == "click:PylosFishingKey", state .. ": the key casts, no interact with a mob")
end
ns.line.bobber = "friend"; ns.keys.Bind()
assert(binds.F == "click:PylosFishingClear", "friendly target: the key only clears it, no new cast")
ns.line.bobber = "flying"; ns.keys.Bind(); assert(binds.F == "click:PylosFishingIdle", "landing: guard")
ns.line.bobber = "unknown"; ns.keys.Bind(); assert(binds.F == "bind:INTERACTTARGET", "state unreadable: hook as before")
ns.line.bobber = "reached"; ns.keys.Bind()
-- right after a cast the guard takes the key
listens.LINE_OUT(); assert(binds.F == "click:PylosFishingIdle", "guard after a cast")
now = now + 0.4
-- right mouse button hooks while the line is out
ns.keys.Bind(); assert(binds.BUTTON2 == "bind:INTERACTTARGET", "single right click hooks")
ns.line.bobber = "covered"; ns.keys.Bind(); assert(binds.BUTTON2 == nil, "a mob in the way: right click does not interact")
ns.line.bobber = "reached"
ns.keys.Bind(); assert(binds.BUTTON2 == "bind:INTERACTTARGET", "cast by key: right click reels in as well")
ns.db.rightClickCast = false; ns.keys.Bind(); assert(binds.BUTTON2 == nil, "option off: right button is the game's")
ns.db.rightClickCast = true
local line = ns.line.outSince; ns.line.outSince = nil; ns.keys.Bind(); assert(binds.BUTTON2 == nil, "no line out: right mouse button is free")
ns.line.outSince = line
-- states
guid = nil; assert(ns.line.Look() == "far", "no soft target after 1.2 s: bobber missing")
ns.GetCVar = function(name) if name == "SoftTargetInteract" then return "1" end end
assert(ns.line.Look() == "unknown", "soft targeting off for the keyboard: not far, unknown")
ns.GetCVar = function() end
now = now - 1.5; ns.line.outSince = now - 0.3; assert(ns.line.Look() == "flying", "just cast: landing")
ns.line.outSince = nil; assert(ns.line.Look() == "none", "no line: idle")
-- combat: bindings wait
combat = true; binds = {}; ns.keys.Bind(); assert(next(binds) == nil, "combat: nothing bound"); combat = false; handlers.PLAYER_REGEN_ENABLED(); assert(next(binds), "bound after combat")

-- macro text; the keys in a fight
combat = false; ns.mode.on = false
assert(ns.keys.Macro() == "/cleartarget [nocombat]\n/cast Fishing", "plain cast")
ns.ItemName = function(id) return "Sword" .. id end
ns.mode.on = true; ns.keys.Bind(); assert(binds.F, "before the fight"); handlers.PLAYER_REGEN_DISABLED(); assert(next(binds) == nil, "a fight: every key is the game's")
combat = true; ns.keys.Bind(); assert(next(binds) == nil, "and stays it"); combat = false; handlers.PLAYER_REGEN_ENABLED(); assert(binds.F, "after it the key is ours again"); ns.mode.on = false
-- a lure is due but the game has not loaded its name yet: the key does nothing, it does not cast without the lure
local realNow = ns.steps.Now
ns.steps.Now = function() return "lure", 5 end; local name = ns.ItemName; ns.ItemName = function() end
assert(not ns.keys.Macro():find("/cast") and ns.steps.step == nil, "no cast without the lure, asked again at the next tick")
ns.ItemName = name; assert(ns.keys.Macro():find("/use Sword5", 1, true) and ns.steps.step == "lure", "name there: the lure"); ns.steps.Now = realNow
-- a use counts when the item left the bags: once, not per press, not when cancelled
local have, used = 3, 0
ns.ItemCount = function() return have end
ns.worth = { Spend = function() used = used + 1 end }
local click = frame_PylosFishingKey.scripts.PostClick
ns.steps.step, ns.steps.item = "food", 1
ns.keys.Refresh = function() end
click(); click(); handlers.used()
assert(used == 0, "pressed, nothing gone")
have = 2; handlers.used(); handlers.used()
assert(used == 1, "counted once when it left the bags: " .. used)
click(); now = now + 60; have = 1; handlers.used()
assert(used == 1, "gone much later: not by this press")
local stock = { [1] = 2, [8827] = 2 }
ns.ItemCount = function(id) return stock[id] or 0 end
used = 0
click(); ns.steps.WhenUsed(8827)
stock[1] = 1; handlers.used()
assert(used == 1, "lure or meal still counted after a second button: " .. used)
stock[8827] = 1; handlers.used()
assert(used == 2, "the draught too: " .. used)
-- a reload during a cast: the line is out since the channel began
ns.CastContext = function() return {} end
ns.Fire = function(event, ...) if listens[event] then listens[event](...) end end
ns.line.outSince = nil
UnitChannelInfo = function() return "Fishing", nil, nil, (now - 5) * 1000, (now + 15) * 1000, nil, nil, 131474 end
handlers.PLAYER_ENTERING_WORLD(false, true)
assert(ns.line.outSince == now - 5 and ns.line.cast.start == now - 5, "reload mid-cast: out since the cast began")
ns.line.outSince = nil; handlers.PLAYER_ENTERING_WORLD(true, false)
assert(ns.line.outSince == nil, "a fresh login: no cast taken over")
print("cast tests ok")
