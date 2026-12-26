-- Offline check of Zen.lua: the game's own hide-the-interface, the root frame and everything that ends it.
local repo = arg and arg[1] or "."
dofile(repo .. "/tests/frame_stub.lua")()
UIParent.shown = true
UIParent.GetEffectiveScale = function() return 0.8 end
WorldFrame.GetEffectiveScale = function() return 1 end

local timers, events, logins, esc = {}, {}, {}, nil
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
local function RunTimers() local t = timers; timers = {}; for _, fn in ipairs(t) do fn() end end
local combat, refuse, over = false, false, false
InCombatLockdown = function() return combat end
securecall = function() end
hooksecurefunc = function() end
-- the game: SetUIVisibility(false) hides UIParent (OnHide), true shows it (OnShow)
local calls = {}
SetUIVisibility = function(on)
    calls[#calls + 1] = on
    if refuse then return end
    UIParent.shown = on
    local script = UIParent.scripts[on and "OnShow" or "OnHide"]
    if script then script() end
end
GameMenuEscPriority = { Menu = 2 }
-- registering a game menu Esc handler taints the game menu (blocked-action error): the addon must not do it
RegisterGameMenuEscHandler = function() error("Zen.lua must not register a game menu Esc handler") end

local escBind
SetOverrideBindingClick = function(_, _, key, button) escBind = key .. ":" .. button end
ClearOverrideBindings = function() escBind = nil end
local panel
local modeChanged, lineOut
local ns = { castBar = {},
    db = { zenFade = true }, char = {}, Print = function() end, Redraw = function() end,
    mode = { on = false }, WhenMode = function(fn) modeChanged = fn end, Listen = function(_, fn) lineOut = fn end,
    On = function(e, fn) events[e] = fn end, OnLogin = function(fn) logins[#logins + 1] = fn end,
    }
panel = CreateFrame("Frame", "p")
panel.shown = true
panel.IsMouseOver = function() return over end
ns.PanelFrame = function() return panel end
local meter = CreateFrame("Frame", "m")
meter.IsMouseOver = function() return over end
ns.castBar.Frame = function() return meter end
ns.castBar.IsOver = function() return meter.IsMouseOver() end
local quickWin -- the window sets its own alpha and that of its buttons (Meter.lua)
local veil = 1
ns.castBar.veil = { GetAlpha = function() return veil end, SetAlpha = function(_, a) veil = a; meter:SetAlpha(a); if quickWin then quickWin:SetAlpha(a) end end }
assert(loadfile(repo .. "/Zen.lua"))("PylosFishing", ns)

-- the root follows UIParent
local root = ns.Root()
assert(root == ns.Root() and root.name == "PylosFishingRoot", "one root")
local moved; rawset(root, "SetParent", function(_, p) moved = p end)
root.shown = true
UIParent.shown = false; UIParent.scripts.OnHide(); assert(root.shown == false, "UIParent hidden (Alt+Z): the root goes too")
UIParent.shown = true; UIParent.scripts.OnShow(); assert(root.shown == true, "and comes back")

-- on: the game's call, state, root stays
ns.Immerse(true)
assert(calls[#calls] == false and ns.zenActive and ns.char.zenOn and UIParent.shown == false, "zen hides the interface")
assert(root.shown == true, "the root stays in immersion mode")
assert(moved == WorldFrame, "immersion mode: the root leaves UIParent")
RunTimers(); assert(ns.zenActive, "the game agreed")

-- fade of the fish window follows the mouse
local fader
for _, f in ipairs(ALL_FRAMES) do if f.scripts.OnUpdate then fader = f end end
assert(fader, "fader running")
fader.scripts.OnUpdate(nil, 1); assert(panel.alpha == 0.35, "faded while the mouse is elsewhere")
assert(meter.alpha == 0.35, "the cast window fades too")
quickWin = CreateFrame("Frame", "q"); quickWin:SetAlpha(meter.alpha)
quickWin.IsMouseOver = function() return false end
ns.QuickFrame = function() return quickWin end
fader.scripts.OnUpdate(nil, 1); assert(quickWin.alpha == 0.35, "the quick buttons fade with it")
over = true; fader.scripts.OnUpdate(nil, 1); assert(meter.alpha == 1, "clear under the mouse"); over = false
quickWin.IsMouseOver = function() return true end
fader.scripts.OnUpdate(nil, 1); assert(meter.alpha == 1 and quickWin.alpha == 1, "the mouse on either clears both")
quickWin.IsMouseOver = function() return false end
ns.QuickFrame = nil
local extraWin = CreateFrame("Frame", "x"); extraWin.shown = true
local extraOver = false
extraWin.IsMouseOver = function() return extraOver end
local extraFrame = extraWin
ns.FadeTogether(function() return extraFrame end)
fader.scripts.OnUpdate(nil, 1); assert(extraWin.alpha == 0.35, "the Extravaganza window fades with the fish window")
extraOver = true; fader.scripts.OnUpdate(nil, 1); assert(extraWin.alpha == 1 and panel.alpha == 1, "the mouse on it clears both")
extraOver = false; fader.scripts.OnUpdate(nil, 1); extraFrame = nil
local stage = { SetAlpha = function(self, a) self.alpha = a end }
ns.FlightStage = function() return stage end
fader.scripts.OnUpdate(nil, 1); assert(stage.alpha == 0.6, "the catch display is slightly faded")
over = true; fader.scripts.OnUpdate(nil, 1); assert(panel.alpha == 1 and meter.alpha == 1, "clear under the mouse")
over = false

-- off by the game (Alt+Z, Esc, cinematic): state follows
UIParent.shown = true; UIParent.scripts.OnShow()
assert(ns.zenActive == false and ns.char.zenOn == nil and panel.alpha == 1 and meter.alpha == 1 and stage.alpha == 1 and not fader.scripts.OnUpdate, "state follows UIParent")
assert(moved == UIParent, "and goes back under it")

-- off by us
ns.Immerse(true); ns.Immerse(false)
assert(calls[#calls] == true and UIParent.shown and not ns.zenActive, "zen off shows the interface")

-- Esc ends zen first and takes the key; without zen it does nothing
local keys = frame_PylosFishingZenKeys
assert(keys, "the key frame exists once immersion mode ran")
local kb, prop = nil, nil
keys.EnableKeyboard = function(_, on) kb = on end
keys.SetPropagateKeyboardInput = function(_, p) prop = p end
ns.Immerse(true)
assert(kb == true and escBind == "ESCAPE:PylosFishingZenEsc", "listening, Esc bound to our button")
keys.scripts.OnKeyDown(keys, "W"); assert(ns.zenActive and prop == nil, "other keys go on to the game: nothing changed per key")
-- an open window of ours closes first, one for each press; the key frame is quiet while the binding works
local open = 2
ns.CloseTopWindow = function() if open > 0 then open = open - 1 return true end return false end
GetBindingAction = function(key, overrides) return key == "ESCAPE" and overrides and "CLICK PylosFishingZenEsc:LeftButton" or "" end
local function Press() keys.scripts.OnKeyDown(keys, "ESCAPE"); frame_PylosFishingZenEsc.scripts.OnClick(); RunTimers() end
Press(); assert(ns.zenActive and open == 1, "the first window"); Press(); assert(ns.zenActive and open == 0, "the second")
GetBindingAction = nil
frame_PylosFishingZenEsc.scripts.OnClick()
assert(not ns.zenActive and UIParent.shown and escBind == nil, "Esc ends immersion mode, binding gone")
assert(kb == false, "not listening any more")
-- a client that does not let ESCAPE be bound: the key frame ends it a moment later
ns.Immerse(true); keys.scripts.OnKeyDown(keys, "ESCAPE"); assert(ns.zenActive, "not at once")
RunTimers(); assert(not ns.zenActive and UIParent.shown, "a moment later")

-- not in combat; combat start ends it
combat = true; ns.Immerse(true); assert(not ns.zenActive, "no start in combat")
combat = false; ns.Immerse(true)
events.PLAYER_REGEN_DISABLED(); assert(not ns.zenActive and UIParent.shown, "combat ends zen")
-- fishing goes on after the fight: back with the first cast, not with the mode off, not when the player ended it
lineOut(); assert(not ns.zenActive, "was not fishing"); ns.mode.on = true
local names = 0; ns.tuning = { HideNames = function(on) if not on then names = names + 1 end end }
ns.Immerse(true); events.PLAYER_REGEN_DISABLED(); assert(not ns.zenActive and names == 1, "ended once"); ns.tuning = nil
combat = true; lineOut(); assert(not ns.zenActive, "a cast in the next fight"); combat = false; lineOut(); assert(ns.zenActive, "the first cast after it")
ns.Immerse(false); lineOut(); assert(not ns.zenActive, "ended by the player")
ns.Immerse(true); events.PLAYER_REGEN_DISABLED(); modeChanged(false); lineOut(); assert(not ns.zenActive, "fishing mode was off meanwhile"); ns.mode.on = false
-- ended in combat, the root goes back under UIParent only after it
ns.Immerse(true); combat = true
events.PLAYER_REGEN_DISABLED(); assert(not ns.zenActive and moved == WorldFrame, "in combat the root stays where it is")
combat = false; events.PLAYER_REGEN_ENABLED(); assert(moved == UIParent, "after combat it goes back under UIParent")
-- the game does not allow it in combat: still on, the message tells how out
ns.Immerse(true); refuse, combat = true, true
UIParent.Show = function() error("protected in combat") end
events.PLAYER_REGEN_DISABLED(); assert(ns.zenActive, "still on when the game refuses")
ns.Immerse(false); assert(ns.zenActive, "nor does leaving it forget the mode while the interface stays hidden")
refuse, combat, UIParent.Show = false, false, nil
 UIParent.shown = true; UIParent.scripts.OnShow(); assert(not ns.zenActive)

-- the game refuses to hide: no stuck state
refuse = true; ns.Immerse(true); RunTimers(); assert(not ns.zenActive, "refused: zen is not on")
refuse = false

-- a loot window nobody can see
ns.Immerse(true); LootFrame = { IsShown = function() return true end }
events.LOOT_OPENED(); RunTimers(); assert(not ns.zenActive, "loot window still open: zen ends")
LootFrame = nil; ns.Immerse(true); events.LOOT_OPENED(); RunTimers(); assert(ns.zenActive, "auto loot: stays"); ns.Immerse(false)

-- login: a state left by a reload is cleaned
ns.char.zenOn = true; calls = {}; for _, fn in ipairs(logins) do fn() end
assert(calls[#calls] == true and ns.char.zenOn == nil, "login undoes a left-over zen")

-- own window places in immersion mode
local placed = 0
ns.PlacePanel = function() placed = placed + 1 end
ns.castBar.Place = function() placed = placed + 1 end
assert(ns.PosField("windowPos") == "windowPos", "no zen: normal place")
ns.db.zenOwnPos = true
assert(ns.PosField("windowPos") == "windowPos", "option on, zen off: normal place")
placed = 0; ns.Immerse(true)
assert(placed == 2 and ns.PosField("windowPos") == "zenWindowPos" and ns.PosField("timerPos") == "zenTimerPos", "zen: windows go to their zen places")
placed = 0; ns.Immerse(false)
assert(placed == 2 and ns.PosField("windowPos") == "windowPos", "zen over: back to the normal places")
ns.db.zenOwnPos = false; ns.Immerse(true); placed = 0
assert(ns.PosField("windowPos") == "windowPos", "option off: zen uses the normal places")
ns.Immerse(false); assert(placed == 0, "option off: nothing is moved")
-- in combat the move waits
ns.db.zenOwnPos = true; ns.Immerse(true); combat = true; placed = 0
ns.PlaceWindows(); assert(placed == 0, "combat: wait")
combat = false; events.PLAYER_REGEN_ENABLED(); assert(placed == 2, "after combat: moved")
ns.Immerse(false)
-- immersion that ends in a fight gives Esc back after it
ns.Immerse(true); combat = true; ns.Immerse(false); assert(escBind, "combat: the binding stays")
combat = false; events.PLAYER_REGEN_ENABLED(); assert(escBind == nil, "after combat: Esc is free")

-- the root holds protected buttons: no showing, hiding or scaling in a fight, it catches up after
local r = frame_PylosFishingRoot
r.shown = true; combat = true
UIParent.shown = false; UIParent.scripts.OnHide(); assert(r.shown == true, "combat: the root is not hidden")
combat = false; events.PLAYER_REGEN_ENABLED(); assert(r.shown == false, "after the fight it follows UIParent")
UIParent.shown = true; UIParent.scripts.OnShow(); assert(r.shown == true, "shown again with UIParent")

print("zen tests ok")
