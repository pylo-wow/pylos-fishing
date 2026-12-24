-- Offline check: Options.lua: every option has what Settings.lua needs, the reset buttons, the options for other addons
local dir = arg[1]
local H = dofile(dir .. "/tests/harness.lua")
local fm = H.newFm()
local ns = fm
ns.settings = nil
loadfile(dir .. "/Defaults.lua")("PylosFishing", fm)
fm.worth = { SOURCES = { { "chain", "x" } }, Auctionator = function() return false end, Reset = function() end }
local calls = { place = 0, redraw = 0, retune = 0 }
fm.Redraw = function() calls.redraw = calls.redraw + 1 end
fm.PlaceWindows = function() calls.place = calls.place + 1 end
fm.tuning = { Reapply = function() calls.retune = calls.retune + 1 end, Volumes = function() end }
fm.keys = { Bind = function() end, Refresh = function() end }
fm.castBar = { Apply = function() end }
fm.poolMap = { Refresh = function() calls.pins = (calls.pins or 0) + 1 end }
fm.mapButton = { Refresh = function() end }
fm.boxes = { Update = function() end }
fm.UpdateQuickBar = function() end
fm.ShowWindow = function() end
fm.char = { windowPos = { 1 }, zenWindowPos = { 1 }, timerPos = { 1 }, zenTimerPos = { 1 } }
fm.db = {}
for k, v in pairs(fm.DEFAULTS.account) do fm.db[k] = v end
fm.news = { Lines = function() return { { note = "x" } } end }
fm.HELP = { "/pf" }
local asked
fm.Ask = function(spec) asked = spec end
loadfile(dir .. "/Options.lua")("PylosFishing", fm)
local pages = fm.settings.Pages()
local function option(field, label)
    for _, page in ipairs(pages) do for _, group in ipairs(page.groups) do for _, o in ipairs(group.options or {}) do
        if (field and o.field == field) or (label and o.label == label) then return o, group, page end
    end end end
end

-- the kinds Settings.lua builds, a label or a title and a tip for the tooltip
local kinds = { check = true, slider = true, choice = true, step = true, key = true, pad = true, buttons = true, text = true, toggles = true, numbers = true }
local VALUE = { check = true, slider = true, choice = true, step = true }
local count, fields = 0, {}
for _, page in ipairs(pages) do for _, group in ipairs(page.groups) do for _, o in ipairs(group.options or {}) do
    count = count + 1
    assert(kinds[o.kind], "known kind: " .. tostring(o.kind))
    assert(o.label or o.title, "named")
    if o.kind == "key" or o.kind == "pad" then assert(o.field, "a key needs its field: " .. (o.label or o.title)) end
    local tip = o.tip
    if not tip and o.buttons then tip = true; for _, spec in ipairs(o.buttons) do tip = tip and spec.tip end end -- tips on the buttons
    assert(tip, "tip: " .. tostring(o.label or o.title))
    if o.field then fields[o.field] = (fields[o.field] or 0) + 1 end
    for _, t in ipairs(o.toggles or {}) do assert(fm.DEFAULTS.account[t[1]] ~= nil and t[2], "a default for " .. t[1]) end
    for _, f in ipairs(o.fields or {}) do assert(type(fm.DEFAULTS.account[f]) == "number", "a default for " .. f) end
    if o.fields then local got; fm.flight = { PlayStep = function(i) got = i end }; o.play(3); assert(got == 3, "plays the step") end
    if o.field and VALUE[o.kind] then assert(fm.DEFAULTS.account[o.field] ~= nil or o.value, "a default for " .. o.field) end
    if o.dep then assert(option(o.dep), "the option it depends on is there: " .. o.dep) end
end end end
for field, n in pairs(fields) do assert(n == 1, "one option per field: " .. field) end
assert(count > 30, "all pages there")
local names = {}
for _, page in ipairs(pages) do for _, group in ipairs(page.groups) do
    assert(group.lines or #group.options >= 2, "no group with one option: " .. group.name)
    assert(not names[group.name], "a group is found by its name: " .. group.name); names[group.name] = true
    if group.lines then assert(#group.lines() > 0, "a page of text: " .. group.name) end
end end

do -- behind the label: the usual catch of the zone
    local n = 9; fm.worth.CATCHES_MIN = 10; fm.worth.UsualCatch = function(map) assert(map == 5); return 700, n end
    fm.Whereabouts = function() return 5, "Azshara" end; fm.Money = function(c) return c .. "c" end
    local now = option(nil, "Steps for a catch").now
    assert(now() == "Azshara: 9 of 10 catches", now()); n = 10; assert(now() == "Azshara: 700c", now())
end

-- what the audit brought in: nothing is only a command or only a button of the fish window
for _, field in ipairs({ "loudSplash", "poolAsk", "poolKnown", "poolMapSize", "poolMapOpacity", "poolMiniSize", "poolMiniOpacity", "autoSupplies", "autoWalk", "keyMount", "keyWalk", "extraWindow", "cardReveal", "cardSound", "alertSound" }) do
    assert(option(field), "option: " .. field)
end
assert(not option("windowOpen") and not option("resumeMode") and not option("keyPrepares") and not option("keyReels") and not option("recastEarly"), "state and always-on things are no options")
assert(select(2, option("hideChat")).name == "Game UI" and select(3, option("hideQuests")).name == "Display", "what hides the game's own things is one group")
for _, field in ipairs({ "zenOwnPos", "zenFade" }) do assert(select(2, option(field)).name == "Game UI" and option(field).section == "Immersion mode", field) end
assert(select(3, option("noSoftEnemy")).name == "Controller", "the controller setting is on the controller page")

-- prices: only with an addon that has them
assert(option("tsmSource").visible() == false and option("ahMinOverVendor").visible() == false, "no TSM, no Auctionator: no price options")
fm.worth.Auctionator = function() return true end
assert(option("tsmSource").visible() == false and option("ahMinOverVendor").visible() == true, "Auctionator: the vendor margin only")
TSM_API = {}
assert(option("tsmSource").visible() == true, "TSM: its source too")
TSM_API = nil

-- what an option waits for: containers open only with auto loot
local loot = "0"; fm.GetCVar = function() return loot end
local open = option("autoOpen")
assert(open.idle() == nil, "loots without asking: fine")
fm.db.quickLoot = false; assert(open.idle() == "needs auto loot", "no auto loot at all"); loot = "1"; assert(open.idle() == nil, "the game's own auto loot will do")
loot = "0"; fm.db.autoOpen = false; assert(open.idle() == nil, "off: nothing to say"); fm.db.autoOpen, fm.db.quickLoot = true, true

-- the follow-ups of a shared function run once on reset
local runs = 0
fm.keys.Refresh = function() runs = runs + 1 end -- several options share this follow-up
fm.db.castTimer = false
-- reset: options back to the standard, keys and records stay, changed runs
fm.db.poolMapSize, fm.db.volumeMusic, fm.db.hideBar3, fm.db.catchStep3 = 40, 80, false, 7
fm.db.cardReveal, fm.db.windowScale, fm.db.castKey, fm.db.zoneStats = false, 130, "F", { a = 1 }
local reset = option(nil, "Options").buttons[1]
reset[3](); assert(asked.title and asked.text and fm.db.windowScale == 130, "a question first"); asked.run()
assert(fm.db.cardReveal == true and fm.db.windowScale == 100, "options back to the standard")
assert(fm.db.castKey == "F" and fm.db.zoneStats.a == 1, "key and records stay")
assert(fm.db.castTimer == true, "the cast timer is back on")
assert(fm.db.hideBar3 == true and fm.db.catchStep3 == 15, "the choice of bars and typed numbers too")
assert(fm.db.volumeMusic == nil, "the volume follows the player's own again")
assert(fm.db.poolMapSize == 24 and calls.pins == 1, "pool icons too, the pins once")
assert(runs == 1, "the shared follow-up runs once: " .. runs)
assert(calls.place >= 1 and calls.redraw >= 1, "the changed functions ran")

-- reset places: the saved places are gone and the windows are put again
local before = calls.place
InCombatLockdown = function() return true end
option(nil, "Addon windows").buttons[1][3]()
InCombatLockdown = function() return false end
option(nil, "Addon windows").buttons[1][3]()
assert(fm.char.windowPos == nil and fm.char.zenWindowPos == nil and fm.char.timerPos == nil and fm.char.zenTimerPos == nil, "places forgotten")
assert(calls.place == before + 2, "windows placed again (also in combat: it waits there)")
print("options tests ok")
