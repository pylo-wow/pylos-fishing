-- Offline checks of two risky builders:
--  * Stats.lua LootFormats: turns the game's loot message formats into Lua patterns (chat fallback for catches)
--  * Keys.lua keys.Macro: the text the one key runs (pole, lure, food, cast, combat weapon swap)
-- Run: luajit.exe tests/macro_loot_test.lua .
local BS = string.char(92)
local dir = (arg[1] or "."):gsub(BS, "/"):gsub("/$", "")
local function read(f) local h = assert(io.open(dir .. "/" .. f, "rb")); local s = h:read("*a"); h:close(); return s end
local function cut(src, from, to)
    local a = assert(src:find(from, 1, true), "not found: " .. from)
    local b = assert(src:find(to, a, true), "not found: " .. to)
    return src:sub(a, b + #to - 1)
end

---------------------------------------------------------------------------
-- Loot lines in the chat
---------------------------------------------------------------------------
local function patterns(formats)
    for k, v in pairs(formats) do _G[k] = v end
    local ns = { boxes = {}, tally = {},
    MAIN_HAND = 16, OFF_HAND = 17, IsHidden = function() end, On = function() end, ItemQuality = function() end }
    ns.OnLogin = function() end
    assert(loadfile(dir .. "/Tally.lua"))("PylosFishing", setmetatable(ns, { __index = function() return function() end end }))
    ns.data = { ESCAPE_NAMES = {}, EARLY_NAMES = {} }
    local result = ns.tally.ChatPatterns() -- the patterns are built on the first call, while the globals exist
    for k in pairs(formats) do _G[k] = nil end
    return result
end
local function match(pats, msg)
    for _, p in ipairs(pats) do
        local link, qty = msg:match(p)
        if link then return link, qty end
    end
end

local link = "|cff1eff00|Hitem:6291::::::::::::|h[Brilliant Smallfish]|h|r"
local en = patterns({
    LOOT_ITEM_SELF = "You receive loot: %s.", LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d.",
    LOOT_ITEM_PUSHED_SELF = "You receive item: %s.", LOOT_ITEM_PUSHED_SELF_MULTIPLE = "You receive item: %sx%d.",
})
local got, qty = match(en, "You receive loot: " .. link .. ".")
assert(got == link and qty == nil, "single loot line")
got, qty = match(en, "You receive loot: " .. link .. "x3.")
assert(got == link and qty == "3", "stack line: " .. tostring(qty))
got, qty = match(en, "You receive item: " .. link .. "x2.")
assert(got == link and qty == "2", "pushed stack line")
assert(not match(en, "Someone else receives loot: " .. link .. "."), "other players do not match")

-- formats with characters that mean something in a Lua pattern
local odd = patterns({ LOOT_ITEM_SELF = "Loot (you): %s - done." })
got = match(odd, "Loot (you): " .. link .. " - done.")
assert(got == link, "pattern characters are escaped")

---------------------------------------------------------------------------
-- CastMacroText
---------------------------------------------------------------------------
dofile(dir .. "/tests/frame_stub.lua")()
local db = { fightSwap = false }
local char = { usualGear = { [16] = 100, [17] = 200 } }
local ns = { boxes = {}, tally = {}, steps = {}, mode = {}, line = {}, OnInit = function() end, WhenMode = function() end,
    MAIN_HAND = 16, OFF_HAND = 17, IsHidden = function() end, skillName = "Fishing", ItemName = function(id) return "Item" .. id end, db = db, char = char,
    On = function() end, Listen = function() end, OnLogin = function() end, OnTick = function() end, data = {} }
assert(loadfile(dir .. "/Keys.lua"))("PylosFishing", ns)
local step, stepID = nil, nil
ns.steps.Now = function() return step, stepID end -- the step logic is tested in food_test
local CastMacroText = ns.keys.Macro
local function lines(text) local t = {} for l in (text .. "\n"):gmatch("(.-)\n") do t[#t + 1] = l end return t end

step = nil
assert(CastMacroText() == "/cleartarget [nocombat]\n/cast Fishing", "plain cast:\n" .. CastMacroText())

db.fightSwap = true
local t = lines(CastMacroText())
assert(t[1] == "/equipslot [combat] 16 Item100" and t[2] == "/equipslot [combat] 17 Item200", "combat swap lines first")
assert(t[#t] == "/cast [nocombat] Fishing", "cast only out of combat: " .. t[#t])
db.fightSwap = false

step, stepID = "pole", 6256
assert(CastMacroText():find("/equip Item6256", 1, true), "pole step")
assert(not CastMacroText():find("/cast", 1, true), "pole step does not cast")

step, stepID = "lure", 6529
local m = CastMacroText()
assert(m:find("/use Item6529", 1, true) and m:find("/use 16", 1, true), "lure step uses item then slot 16")
assert(ns.steps.step == "lure" and ns.steps.item == 6529, "step remembered for the buttons")

step, stepID = "food", 4594
assert(CastMacroText():find("/use item:4594", 1, true), "food step")

step, stepID = "eating", nil
assert(not CastMacroText():find("/cast", 1, true), "eating: the key does nothing")

step, stepID = "choose", nil
assert(not CastMacroText():find("/equip", 1, true) and not CastMacroText():find("/cast", 1, true), "choose: no action")


-- open step: uses the bag slot of the next container, only out of combat when a weapon swap is on
ns.boxes.Next = function() return { id = 5523, bag = 2, slot = 7 }, 1 end
step, stepID = "open", 5523
assert(CastMacroText():find("/use 2 7", 1, true) and not CastMacroText():find("/cast", 1, true), "open step: bag slot, no cast")
db.fightSwap = true
assert(CastMacroText():find("/use [nocombat] 2 7", 1, true), "open step with combat swap")
db.fightSwap = false
print("macro and loot tests ok")
