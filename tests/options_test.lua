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
local function All(group) -- with those a button leads to
    local out = {}
    for _, o in ipairs(group.options or {}) do out[#out + 1] = o; for _, one in ipairs(o.more or {}) do out[#out + 1] = one end end
    return out
end
local function option(field, label)
    for _, page in ipairs(pages) do for _, group in ipairs(page.groups) do for _, o in ipairs(All(group)) do
        if (field and o.field == field) or (label and o.label == label) then return o, group, page end
    end end end
end

-- the kinds Settings.lua builds, a label or a title; a tip only where the name does not say it all
local kinds = { check = true, slider = true, choice = true, step = true, key = true, pad = true, buttons = true, text = true, toggles = true, color = true }
local VALUE = { check = true, slider = true, choice = true, step = true }
local count, fields = 0, {}
for _, page in ipairs(pages) do for _, group in ipairs(page.groups) do for _, o in ipairs(All(group)) do
    count = count + 1
    assert(kinds[o.kind], "known kind: " .. tostring(o.kind))
    assert(o.label or o.title, "named")
    if o.kind == "key" or o.kind == "pad" then assert(o.field, "a key needs its field: " .. (o.label or o.title)) end
    assert(#(o.label or o.title) <= 40 and (not o.tip or #o.tip <= 160), "short: " .. (o.label or o.title))
    if o.field then fields[o.field] = (fields[o.field] or 0) + 1 end
    for _, t in ipairs(o.toggles or {}) do assert(fm.DEFAULTS.account[t[1]] ~= nil and t[2], "a default for " .. t[1]) end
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

-- what the audit brought in: nothing is only a command or only a button of the fish window
for _, field in ipairs({ "loudSplash", "poolAsk", "poolKnown", "poolMapSize", "poolMapOpacity", "poolMiniSize", "poolMiniOpacity", "poolMiniFade", "autoSupplies", "walkWarn", "keyMount", "keyWalk", "extraWindow", "cardReveal", "cardSound", "alertSound" }) do
    assert(option(field), "option: " .. field)
end
assert(not option("windowOpen") and not option("resumeMode") and not option("keyPrepares") and not option("keyReels") and not option("recastEarly"), "state and always-on things are no options")
assert(select(2, option("hideChat")).name == "Game UI" and select(3, option("hideQuests")).name == "Display", "what hides the game's own things is one group")
for _, field in ipairs({ "zenOwnPos", "zenFade" }) do assert(select(2, option(field)).name == "Game UI" and option(field).section == "Immersion mode", field) end
assert(select(2, option("noSoftEnemy")).name == "Keybinds" and option("padCast").section == "Controller" and option("castKey").section == "Keyboard and mouse", "keys and controller buttons in one place")

-- everything of the cast window is one entry; each look shows only its own
for _, field in ipairs({ "castTimer", "castLook", "arcStyle", "themeCast", "castScale", "arcScale", "arcOpacity", "arcIconColors", "arcFadeButtons", "catchEffects" }) do assert(select(2, option(field)).name == "Cast window", field) end
assert(not option("arcScale").visible() and option("castScale").visible(), "the window is the standard")
assert(not option("arcStyle").visible()); fm.db.castLook = "arcs"; assert(option("arcStyle").visible() and option("arcFadeButtons").visible() and not option("themeCast").visible()); fm.db.castLook = "window"

assert(select(2, option(nil, "Failed, runs out")).name == "Cast window"); local lure = option(nil, "Lure"); assert(not lure.idle()); fm.db.arcIconColors = true; assert(lure.idle() == "", "dim: the icon decides"); fm.db.arcIconColors = false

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

-- all sounds in one place; one that comes with something switched off says so
for _, field in ipairs({ "alertSound", "catchSound", "cardSound", "loudSplash", "volumeMusic" }) do assert(select(2, option(field)).name == "Sound", field) end
assert(option("catchSound").idle() == nil); fm.db.catchEffects = false; assert(option("catchSound").idle() == "needs catch display")
fm.db.catchSound = false; assert(option("catchSound").idle() == nil, "off: nothing to say"); fm.db.catchEffects, fm.db.catchSound = true, true
local places = {}
for _, page in ipairs(pages) do for _, group in ipairs(page.groups) do
    places[#places + 1] = group.name
    local over, last = {}, nil
    for _, o in ipairs(group.options or {}) do
        assert(type(o) == "table", "only options are left")
        if o.section ~= last then assert(o.section and not over[o.section], "a section stands once: " .. group.name); over[o.section] = true; last = o.section end
    end
    for name in pairs(group.notes or {}) do assert(over[name], "a note has its section: " .. name) end
end end
assert(table.concat(places, ",") == "Keybinds,Automatic,Sound,Session and data,Fish window,Cast window,Journal,Pools,Game UI,New in this version,Chat commands,Reset", table.concat(places, ","))

-- the follow-ups of a shared function run once on reset
local runs = 0
fm.keys.Refresh = function() runs = runs + 1 end -- several options share this follow-up
fm.db.castTimer = false
-- reset: options back to the standard, keys and records stay, changed runs
fm.db.poolMapSize, fm.db.volumeMusic, fm.db.hideBar3 = 40, 80, false
fm.db.cardReveal, fm.db.windowScale, fm.db.castKey, fm.db.zoneStats = false, 130, "F", { a = 1 }
local reset = option(nil, "All options").buttons[1]
fm.db.barColors = { cast = { 1, 0, 0 } }
reset[3](); assert(asked.title and asked.text and fm.db.windowScale == 130, "a question first"); asked.run()
assert(fm.db.cardReveal == true and fm.db.windowScale == 100, "options back to the standard")
assert(fm.db.castKey == "F" and fm.db.zoneStats.a == 1, "key and records stay")
assert(fm.db.castTimer == true, "the cast window is back on")
assert(fm.db.hideBar3 == true, "the choice of bars too")
assert(fm.db.barColors == nil, "the bar colors too")
assert(fm.db.volumeMusic == nil, "the volume follows the player's own again")
assert(fm.db.poolMapSize == 24 and calls.pins == 1, "pool icons too, the pins once")
assert(runs == 1, "the shared follow-up runs once: " .. runs)
assert(calls.place >= 1 and calls.redraw >= 1, "the changed functions ran")

-- reset places: the saved places are gone and the windows are put again
local before = calls.place
InCombatLockdown = function() return true end
option(nil, "Window places").buttons[1][3]()
InCombatLockdown = function() return false end
option(nil, "Window places").buttons[1][3]()
assert(fm.char.windowPos == nil and fm.char.zenWindowPos == nil and fm.char.timerPos == nil and fm.char.zenTimerPos == nil, "places forgotten")
assert(calls.place == before + 2, "windows placed again (also in combat: it waits there)")
print("options tests ok")
