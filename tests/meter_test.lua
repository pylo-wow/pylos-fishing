-- Offline check of the lure/meal meter (Meter.lua) with stub frames
local dir = arg[1]
local now, auras, casting = 100, {}, nil
GetTime = function() return now end
InCombatLockdown = function() return false end
local texts, dimmed, drawn, textured = {}, false, {}, {}
local flights = 0 -- frames in which an icon flies into the big one, which darkens
local yellow -- the stretch of the bar where the key casts again
local function Obj(name)
    local o = { shown = false }
    return setmetatable(o, { __index = function(t, k)
        if k == "SetTexture" then return function(self, v) if v then drawn[v] = true end rawset(self, "tex", v); textured[self] = true end end
        if k == "SetColorTexture" then return function(self, red, green, _, alpha) if red == 1 and green == 0.82 and alpha < 1 then yellow = self end end end
        if k == "SetVertexColor" then return function(_, shade) if shade < 1 then flights = flights + 1 end end end
        if k == "GetCenter" then return function() return 126, 80 end end
        if k == "GetWidth" then return function() return 20 end end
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
    supply = { Plan = function() return { noLure = "none needed here", noFood = "none needed here" } end, FoodOn = function() return false end, RefreshLure = function() end, Eating = function() end },
    Root = function() return UIParent end, PosField = function(f) return f end, WindowScale = function() return 1 end, MAIN_HAND = 16, OFF_HAND = 17, IsHidden = function() end, D = function() end }
ns.On = function(ev, fn) handlers[ev] = handlers[ev] or {}; table.insert(handlers[ev], fn) end
local listens = {}
ns.Listen = function(ev, fn) listens[ev] = fn end; ns.Fire = function() end
ns.WhenMode = function(fn) ns.modeCb = fn end
ns.mode = { on = true }
ns.db, ns.char = { castTimer = true }, {}
ns.NoneMark = function() return Obj() end
ns.ApplyPanelStyle, ns.MakeDraggable = function() end, function() end
ns.line = { FIRST = 3 }
local chance = 1
ns.rod, ns.skill, ns.Whereabouts = { Held = function() return true end }, { Odds = function() return chance end }, function() return 1 end
ns.worth = { Of = function(id) return id end }
ns.Print = error
ns.keys = { Names = function() end, Refresh = function() end }
ns.steps = { After = function() end }
local function fire(ev, ...) for _, fn in ipairs(handlers[ev] or {}) do fn(...) end end
assert(loadfile(dir .. "/Data.lua"))("PylosFishing", ns)
ns.supply.FoodTimer = function() local a = auras[1249521]; if a then return a.expirationTime - now, 12 end end
ns.supply.WaterWalk, ns.ItemIcon = function() end, function() end
ns.Duration = function(s) return math.floor(s) .. "s" end
assert(loadfile(dir .. "/Locale.lua"))("PylosFishing", ns)
assert(loadfile(dir .. "/Motion.lua"))("PylosFishing", ns)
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

-- the camping buffs under the bar, with their time left
C_UnitAuras.GetAuraDataByIndex = function(_, i)
    return ({ { name = "Blessing of Kings", expirationTime = now + 7200.5, icon = 1 },
        { name = "Rare Fishing", expirationTime = now + 2900.5, icon = 2, spellId = 77 } })[i]
end
listens.CONTAINER_OPENED(1); tick()
assert(has("49 m") and not has("3 h"), "camping fishing buff on the bar, other buffs not")
local short = ns.castBar.ShortTime
assert(short(89.9) == "|cffffffff89 s|r" and short(90) == "2 m" and short(5400) == "2 h", "times rounded like the game's")
-- hovering an icon opens the addon's own tooltip
local hover; for _, f in ipairs(hovers) do hover = hover or rawget(f, "tip") and f end
assert(hover, "the first icon knows its buff")
hover.OnEnter(hover)
assert(frames.PylosFishingBuffTooltip and frames.PylosFishingBuffTooltip.shown, "tooltip on hover")

C_UnitAuras.GetAuraDataByIndex = nil; now = now + 1
-- lure, food and draught beside them: what works; what is missing only when it is needed and the automatic is on
do
    local s, was, bag, held, fed, walk = ns.supply, {}, {}, true, false, 0
    for k, v in pairs(s) do was[k] = v end
    local icon, plan = ns.ItemIcon, { lure = 5, food = 6 }
    ns.ItemCount, ns.ItemIcon, ns.rod.Held = function(id) return bag[id] or 0 end, function(id) return "i" .. id end, function() return held end
    s.Plan, s.FoodOn, s.WaterWalk = function() return plan end, function() return fed end, function() return walk end
    ns.steps.WALK_POTION = 8827
    local function shows()
        local out = {}
        for _, e in ipairs(ns.castBar.Supplies()) do
            out[#out + 1] = e.step .. ":" .. e.texture .. (e.missing and ":missing" or "") .. (e.none and ":none" or "") .. (e.left and ":" .. e.left or "") .. "x" .. e.count
        end
        return table.concat(out, " ")
    end
    local function eq(want, what) local got = shows(); assert(got == want, what .. ": got " .. got) end
    bag[5] = 3; eq("lure:i5:missingx3 food:i6:missing:nonex0", "both needed, no food in the bags")
    s.Eating = function() return true end; eq("lure:i5:missingx3 food:i6:missingx0", "eating the last one: not crossed out"); s.Eating = was.Eating
    held = false; eq("food:i6:missing:nonex0", "no pole: no lure asked for"); held = true
    fed = nil; eq("lure:i5:missingx3", "not known if fed: nothing said"); fed = false
    ns.db.autoSupplies = false; eq("", "switched off: nothing missing")
    s.lureSeconds, s.lureID, fed, s.foodID, walk = 200, 7, true, 8, 90; eq("lure:i7:200x0 food:i8x0 walk:i8827:90x0", "switched off: what works still shows"); ns.db.autoSupplies = nil
    walk = math.huge; eq("lure:i7:200x0 food:i8x0 walk:i8827x0", "water walking without an end")
    s.lureSeconds, fed, walk, plan = nil, false, 0, { noLure = "none needed here", noFood = "nothing usable in the bag" }
    s.foodID = nil; assert(#ns.castBar.Supplies() == 1 and ns.castBar.Supplies()[1].none, "no lure needed; no meal to be had: crossed out")
    for k in pairs(s) do s[k] = was[k] end
    ns.ItemIcon, ns.rod.Held = icon, function() return true end
end
-- lure
casting = { name = "Shiny Bauble", s = now, e = now + 5 }
fire("UNIT_SPELLCAST_START", "player", "g", 8087); tick()
assert(has("Shiny Bauble") and has("Next: Cast"), "lure applying, and what comes then")
fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 8087); tick()
assert(has("Shiny Bauble") and has("No cast key set"), "lure done: the line says what the key does")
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
assert(has("Swift Horse") and has("1.2 s") and has("Next: Cast"), "mount cast with its time")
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
assert(has("10 s") and has("Next: Cast"), "the value counts down to the buff, not to the end of the meal")
now = now + 10; auras[1249521] = { expirationTime = now + 900 }
fire("UNIT_AURA", "player"); tick()
assert(has("No cast key set"), "buff there: the meal bar goes, idle again")
-- fishing starts: meter switches to fishing
UnitChannelInfo = function() return "Fishing", nil, nil, now * 1000, (now + 30) * 1000 end
ns.line.IsOut = function() return true end
LineOut(); texts = {}; tick()
assert(has("Too early for a bite") and has("Press to cast again") and has("|cff40ff40100%|r"), "the first seconds: the key casts again; the chance here")
assert(yellow.visible and math.abs(yellow.wide - 16.3) < 0.01, "the first 3 of 30 s are marked yellow")
ns.db.recastEarly = false; tick(); assert(not yellow.visible and has("Line is out") and has("Wait for the bite"), "option off: no yellow stretch"); ns.db.recastEarly = nil
now = now + 3; chance = 0.254; tick(); tick(); assert(has("Line is out") and has("Wait for the bite") and has("|cffff993325%|r"), "after 3 s: wait")
ns.steps.After = function() return "lure", 5 end; ns.ItemName = function(id) return "Item" .. id end; tick()
assert(has("Next: Item5") and ns.castBar.Due("lure") and not ns.castBar.Due("food"), "a lure is due"); ns.steps.After = function() end; tick(); assert(not ns.castBar.Due("lure"), "no more")
auras[1127] = nil; fire("UNIT_AURA", "player") -- meal cancelled while fishing: ignored
-- fishing mode off: the meter goes away and does not come back for a meal
assert(frames.PylosFishingCastBar.shown, "meter was up")
ns.mode.on = false; ns.modeCb(false); for _ = 1, 3 do tick() end -- fades out
assert(not frames.PylosFishingCastBar.shown, "meter hidden when the mode ends")
ns.line.IsOut = function() return false end
UnitChannelInfo = function() end
auras[1127] = { expirationTime = now + 27, duration = 27 }
fire("UNIT_AURA", "player"); tick()
assert(not frames.PylosFishingCastBar.shown, "no meter for a meal outside fishing mode")
-- a container was opened: the bar says so for a few seconds
ns.mode.on = true; ns.ItemName = function() return "Big-mouth Clam" end
local names = ns.ItemName; ns.ItemName = function(id) return "Item" .. id end
ns.castBar.Apply(); Caught(); texts = {}; tick(); assert(has("Catch") and has("No cast key set") and not has("Item"), "a catch: no name here, it stands above the window (Flight.lua)"); ns.ItemName = names
listens.CONTAINER_OPENED(5000, { { id = 4000, qty = 1 } }); tick()
assert(frames.PylosFishingCastBar.shown and has("Big-mouth Clam") and has("No cast key set"), "container opened: and what the key does")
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
ns.QuickFrame = function() end
ns.ItemIcon = function(id) return id == 5523 and "clam" or nil end
ns.ItemName = function() return "Small Barnacled Clam" end
ns.line.IsOut = function() return true end
UnitChannelInfo = function() return "Fishing", nil, nil, now * 1000, (now + 30) * 1000 end
LineOut(); now = now + 4; tick()
assert(has("Next: Small Barnacled Clam"), "hint during the cast")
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
assert(drawn.clam, "the clam is on the big icon")
local bar = frames.PylosFishingCastBar
rawset(bar, "GetLeft", function() return 100 end); rawset(bar, "GetTop", function() return 200 end); rawset(bar, "GetEffectiveScale", function() return 1 end); rawset(UIParent, "GetEffectiveScale", function() return 1 end)
local x, y, size = ns.castBar.Target(5523); assert(x == 126 and y == 174 and size == 36, "its card flies there"); assert(ns.castBar.Target(1) == nil, "another one into the list")
ns.flying = { [5523] = now }; drawn = {}; tick(); assert(not drawn.clam, "a card on its way: the icon waits"); ns.flying = nil; tick(); assert(drawn.clam, "arrived")
-- a due lure flies from its icon under the window into the big one
ns.supply.Plan = function() return { lure = 5, noFood = "none needed here" } end; now = now + 1; tick(); flights = 0
ns.ItemIcon = function(id) return id == 5 and "lureicon" or nil end; drawn = {}; assert(has("Missing"), "a missing lure says so under its icon")
ns.steps.step, ns.steps.item = "lure", 5; for _ = 1, 8 do now = now + 0.1; updater._upd(nil, 0.1) end; assert(drawn.lureicon and flights > 0, "the lure flies from under the window into the big icon"); ns.supply.Plan = function() return { noLure = "none needed here", noFood = "none needed here" } end
ns.steps.step, ns.steps.item = nil, nil
-- a lure applied while the catch is still shown is not cut off by the catch's timer
ns.line.IsOut = function() return false end
casting = { name = "Shiny Bauble", s = now, e = now + 8 }
fire("UNIT_SPELLCAST_START", "player", "g", 8087)
now = now + 5; tick()
assert(has("Shiny Bauble"), "the lure stays on the bar")
assert(drawn["Interface/Icons/Trade_Fishing"], "a plain cast has the fishing icon")
print("meter tests ok")
-- a line that ran out has no catch; one that was cut off says so
for _, case in ipairs({ { 30, "No catch", "Cast interrupted", "missed" }, { 4, "Cast interrupted", "No catch", "cut" } }) do
    ns.castBar.Apply(); LineOut(); now = now + case[1]
    record.result, record.seconds = case[4], case[1]; listens.CAST_RESULT(case[4], case[1], nil, record)
    tick(); tick(); texts = {}; tick(); assert(has(case[2]) and not has(case[3]), "after " .. case[1] .. " s: " .. case[2])
end
