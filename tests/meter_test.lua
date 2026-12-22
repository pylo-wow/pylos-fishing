-- Offline check of the lure/meal meter (Meter.lua) with stub frames
local dir = arg[1]
local now, auras, casting = 100, {}, nil
GetTime = function() return now end
InCombatLockdown = function() return false end
local texts, dimmed, drawn, textured = {}, false, {}, {}
local yellow -- the stretch of the bar where the key casts again
local function Obj(name)
    local o = { shown = false }
    return setmetatable(o, { __index = function(t, k)
        if k == "SetTexture" then return function(self, v) if v then drawn[v] = true end rawset(self, "tex", v); textured[self] = true end end
        if k == "SetColorTexture" then return function(self, red, green) if red == 1 and green == 0.82 then yellow = self end end end
        if k == "SetShown" then return function(self, on) rawset(self, "visible", on) end end
        if k == "SetWidth" then return function(self, w) rawset(self, "wide", w) end end
        if k == "SetText" then return function(self, s) texts[self] = s end end
        if k == "Show" then return function(self) self.shown = true end end
        if k == "Hide" then return function(self) self.shown = false end end
        if k == "SetAlpha" then return function(_, a) if a < 1 then dimmed = true end end end
        if k == "IsShown" then return function(self) return self.shown end end
        if k == "GetStringHeight" then return function() return 12 end end
        if k == "CreateFontString" or k == "CreateTexture" then return function() return Obj() end end
        if k == "SetScript" then return function(self, ev, fn) if ev == "OnUpdate" then t._upd = fn end end end
        return function() end
    end })
end
local updater, frames = nil, {}
local hovers = {}
CreateFrame = function(_, name, parent) local f = Obj(name); if parent and not name then rawset(f, "SetScript", function(self, ev, fn) rawset(self, ev, fn) end); hovers[#hovers + 1] = f elseif not name then updater = f else frames[name] = f end; return f end
UIParent = Obj()
hooksecurefunc = function() end
C_Timer = { After = function() end }
UnitCastingInfo = function() if casting then return casting.name, nil, nil, casting.s * 1000, casting.e * 1000 end end
UnitChannelInfo = function() end
C_UnitAuras = { GetPlayerAuraBySpellID = function(id) return auras[id] end }
local handlers = {}
local ns = { boxes = {},
    supply = { Plan = function() return {} end, FoodOn = function() end },
    Root = function() return UIParent end, PosField = function(f) return f end, WindowScale = function() return 1 end, MAIN_HAND = 16, OFF_HAND = 17, IsHidden = function() end, D = function() end }
ns.On = function(ev, fn) handlers[ev] = handlers[ev] or {}; table.insert(handlers[ev], fn) end
local listens = {}
ns.Listen = function(ev, fn) listens[ev] = fn end; ns.Fire = function() end
ns.WhenMode = function(fn) ns.modeCb = fn end
ns.mode = { on = true }
ns.db, ns.char = { castTimer = true }, {}
ns.BorderAround, ns.MakeDraggable = function() end, function() end
ns.line = { BiteSpan = function() return 3, nil, 3 end, NEEDED = 10 }
ns.keys = { Names = function() end, Refresh = function() end }
ns.steps = { After = function() end }
local function fire(ev, ...) for _, fn in ipairs(handlers[ev] or {}) do fn(...) end end
assert(loadfile(dir .. "/Data.lua"))("PylosFishing", ns)
ns.supply.FoodTimer = function() local a = auras[1249521]; if a then return a.expirationTime - now, 12 end end
ns.supply.WaterWalk, ns.ItemIcon = function() end, function() end
ns.Duration = function(s) return math.floor(s) .. "s" end
assert(loadfile(dir .. "/Locale.lua"))("PylosFishing", ns)
assert(loadfile(dir .. "/Meter.lua"))("PylosFishing", ns)
ns.db.castTimer = true
local record
local function LineOut() record = { start = now, duration = 30 }; listens.LINE_OUT(record) end
local function Caught()
    record.result, record.seconds = "catch", now - record.start
    listens.CAST_RESULT("catch", record.seconds, nil, record)
end
local function tick() now = now + 0.1; updater._upd(nil, 1) end -- long enough to widen or narrow in one step
local function status() local last; for o, s in pairs(texts) do if type(s) == "string" and (s:find("Lure") or s:find("lure") or s:find("Eating") or s:find("Buff") or s:find("Applying") or s:find("Done") or s:find("Meal")) then last = (last and last .. " | " or "") .. s end end return last end
local function has(sub) for _, s in pairs(texts) do if type(s) == "string" and s:find(sub, 1, true) then return true end end end

-- buff icons under the bar: only active buffs, with their time left
local walkLeft = 300
ns.supply.lureSeconds, ns.supply.WaterWalk = 90, function() return walkLeft end
fire("UNIT_SPELLCAST_START", "player", nil, 0)
listens.CONTAINER_OPENED(1); tick()
assert(has("2 m") and has("5 m"), "lure and water walking times on the bar, rounded like the game's")
ns.supply.lureSeconds, walkLeft = nil, 0
now = now + 1 -- the camping buffs are read once a second
C_UnitAuras.GetAuraDataByIndex = function(_, i)
    return ({ { name = "Blessing of Kings", expirationTime = now + 7200.5, icon = 1 },
        { name = "Rare Fishing", expirationTime = now + 2900.5, icon = 2 } })[i]
end
tick()
assert(has("49 m") and not has("3 h"), "camping fishing buff on the bar, other buffs not")
C_UnitAuras.GetAuraDataByIndex = nil; now = now + 1
-- auto-apply on and the buff missing: its icon stands there with a "!"
ns.supply.FoodOn = function() return false end
tick(); tick() -- the buff row is drawn five times a second
assert(has("|cffff4040!|r") and type(hovers[1].tip) == "table", "missing lure and food are shown")
ns.supply.Plan = function() return { noLure = "none needed here", noFood = "none needed here" } end; tick(); tick()
assert(not hovers[1].shown and not hovers[2].shown, "none needed: nothing to miss"); ns.supply.Plan = function() return {} end
ns.db.autoLure, ns.db.autoFood = false, false
tick(); tick()
assert(not hovers[1].shown and not hovers[2].shown, "auto off: nothing to miss")
ns.db.autoLure, ns.db.autoFood, ns.supply.FoodOn = nil, nil, function() end
ns.supply.lureSeconds = 90; tick(); ns.supply.lureSeconds = nil
-- under 30 s the lure icon blinks, not before
local function blink(left) ns.supply.lureSeconds, dimmed = left, false; for _ = 1, 10 do tick() end; ns.supply.lureSeconds = nil; return dimmed end
assert(blink(20) and not blink(60), "lure blinks only when about to run out")
-- hovering an icon opens the addon's own tooltip
assert(hovers[1] and hovers[1].tip, "the first icon knows its buff")
hovers[1].OnEnter(hovers[1])
assert(frames.PylosFishingBuffTooltip and frames.PylosFishingBuffTooltip.shown, "tooltip on hover")

-- lure
casting = { name = "Shiny Bauble", s = now, e = now + 5 }
fire("UNIT_SPELLCAST_START", "player", "g", 8087); tick()
assert(has("Shiny Bauble"), "lure applying")
fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 8087); tick()
assert(has("Shiny Bauble"), "lure done")
now = now + 3; tick() -- hides, clears act
texts = {}

-- a mount cast shows on the bar, in fishing mode only
C_MountJournal = { GetMountFromSpell = function(spell) return spell == 1234 and 5 or nil end }
casting = { name = "Swift Horse", s = now, e = now + 1.5 }
fire("UNIT_SPELLCAST_START", "player", "g", 999); tick()
assert(not has("Swift Horse"), "a spell that is no mount stays off the bar")
ns.mode.on = false
fire("UNIT_SPELLCAST_START", "player", "g", 1234); tick()
assert(not has("Swift Horse"), "no fishing mode: nothing")
ns.mode.on = true
fire("UNIT_SPELLCAST_START", "player", "g", 1234); tick()
assert(has("Swift Horse") and has("1.2 s"), "mount cast with its time")
fire("UNIT_SPELLCAST_INTERRUPTED", "player", "g", 1234); tick()
assert(has("Mount interrupted"), "interrupted says so")
now = now + 3; tick(); texts = {}
fire("UNIT_SPELLCAST_START", "player", "g", 2645); tick()
assert(has("Swift Horse"), "Ghost Wolf counts as a mount cast")
fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 2645); tick()
now = now + 3; tick(); texts = {}
C_MountJournal = nil

-- meal: Rockscale Cod, Food aura 1127, 27 s
auras[1127] = { expirationTime = now + 27, duration = 27 }
fire("UNIT_AURA", "player"); tick()
assert(has("10 s"), "the value counts down to the buff, not to the end of the meal")
now = now + 10; auras[1249521] = { expirationTime = now + 900 }
fire("UNIT_AURA", "player"); tick()
assert(has("No cast key set"), "buff there: the meal bar goes, idle again")
-- fishing starts: meter switches to fishing
UnitChannelInfo = function() return "Fishing", nil, nil, now * 1000, (now + 30) * 1000 end
ns.line.IsOut = function() return true end
LineOut(); texts = {}; tick()
assert(not has("fish now"), "fishing owns meter")
assert(yellow.visible and math.abs(yellow.wide - 16.3) < 0.01, "the first 3 of 30 s are marked yellow")
ns.db.recastEarly = false; tick(); assert(not yellow.visible, "option off: no yellow stretch"); ns.db.recastEarly = nil
auras[1127] = nil; fire("UNIT_AURA", "player") -- meal cancelled while fishing: ignored
-- fishing mode off: the meter goes away and does not come back for a meal
assert(frames.PylosFishingCastBar.shown, "meter was up")
ns.mode.on = false; ns.modeCb(false)
assert(not frames.PylosFishingCastBar.shown, "meter hidden when the mode ends")
ns.line.IsOut = function() return false end
UnitChannelInfo = function() end
auras[1127] = { expirationTime = now + 27, duration = 27 }
fire("UNIT_AURA", "player"); tick()
assert(not frames.PylosFishingCastBar.shown, "no meter for a meal outside fishing mode")
-- a container was opened: the bar says so for a few seconds
ns.mode.on = true; ns.ItemName = function() return "Big-mouth Clam" end
Caught() -- the earlier cast ends with a catch: the bar is free
listens.CONTAINER_OPENED(5000, { { id = 4000, qty = 1 } }); tick()
assert(frames.PylosFishingCastBar.shown and has("Big-mouth Clam"), "container opened: tells you to cast again")
now = now + 5; tick()
assert(frames.PylosFishingCastBar.shown and has("double right-click: cast") == nil, "the bar stays")
assert(has("No cast key set"), "idle: says so without a key")
ns.db.rightClickCast, ns.keys.Names, ns.steps.step, ns.steps.item = true, function() return "F" end, "food", 1
ns.ItemName = function() return "Rockscale Cod" end; tick()
assert(has("Eat Rockscale Cod"), "idle: what the key does next")
-- a clam waits: during the cast the button shows it, and the bar counts as busy until the catch is gone
local rebuilt = 0; ns.steps.step, ns.steps.item = nil, nil
ns.keys.Refresh = function() rebuilt = rebuilt + 1 end
ns.steps.After = function(current) if current == nil then return "open", 5523 end return "cast" end
ns.ItemIcon = function(id) return id == 5523 and "clam" or nil end
ns.ItemName = function() return "Small Barnacled Clam" end
ns.line.IsOut = function() return true end
UnitChannelInfo = function() return "Fishing", nil, nil, now * 1000, (now + 30) * 1000 end
LineOut(); tick()
assert(drawn.clam, "hint during the cast")
Caught(); tick()
now = now + 5; tick()
assert(rebuilt == 1, "idle again: the macro is rebuilt, the key opens it")
-- a clam that waited through the cast is next right after reeling in, not only once the bar is idle
ns.boxes.Next = function() return { id = 5523 } end
LineOut(); tick()
Caught(); tick()
-- the small clam moves up to the big icon once it is what the key does
drawn = {}
ns.steps.step, ns.steps.item = "open", 5523
local real = pcall; pcall = function(f, ...) return true, f(...) end -- an error in the animation fails the test
for _ = 1, 8 do now = now + 0.1; updater._upd(nil, 0.1) end
pcall = real
local moving, arrived = 0, 0
for o in pairs(textured) do if o.tex == "clam" then if o.shown then moving = moving + 1 else arrived = arrived + 1 end end end
assert(arrived >= 1, "the grow has finished and the clam stays on an icon")
assert(drawn.clam, "the clam is on the icons")
ns.steps.step, ns.steps.item = nil, nil
-- a lure applied while the catch is still shown is not cut off by the catch's timer
ns.line.IsOut = function() return false end
casting = { name = "Shiny Bauble", s = now, e = now + 8 }
fire("UNIT_SPELLCAST_START", "player", "g", 8087)
now = now + 5; tick()
assert(has("Shiny Bauble"), "the lure stays on the bar")
assert(drawn["Interface/Icons/Trade_Fishing"], "a plain cast has the fishing icon")
print("meter tests ok")
