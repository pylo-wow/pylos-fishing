-- Offline check of the zone block of the fish window (Zone.lua): the heading, the advice line, the two bars, what is left out.
local dir = arg[1]
local Frame = dofile(dir .. "/tests/frame_stub.lua")()

local look, rank, maxRank, sub, rate = nil, 300, 300, "", nil
GetSubZoneText = function() return sub end
local opened, tip, inBags = 0, nil, {}
local luremaster = false
local ns = {
    supply = { Luremaster = function() return luremaster end },
    tally = { Zone = function() return nil, 1, "Tanaris" end },
    data = { SUBZONE_BASE = { [1] = { Pond = 330 } } },
    check = { Look = function(place) assert(place == nil, "where you stand"); local t = {}; for k, v in pairs(look) do t[k] = v end; return t end },
    skill = { Rank = function() if rank then return rank, maxRank, 0 end end, CatchesFor = function() return 6.7, true end },
    JournalRate = function() return rate end,
    ShortMoney = function(c) return c .. "c" end,
    ItemLink = function() return "[Book]" end, ItemCount = function(id) return inBags[id] or 0 end,
    OpenSkillCheck = function() opened = opened + 1 end,
    ShowTip = function(_, _, lines) tip = lines end, HideTooltip = function() end,
}
assert(loadfile(dir .. "/Locale.lua"))("PylosFishing", ns)
assert(loadfile(dir .. "/Zone.lua"))("PylosFishing", ns)
local function eq(a, b, what) assert(a == b, what .. ": got " .. tostring(a) .. ", wanted " .. tostring(b)) end
local function near(a, b, what) assert(a and math.abs(a - b) < 0.01, what .. ": got " .. tostring(a) .. ", wanted " .. b) end
local function Plain(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

-- what the skill check says about the water: skill 300 with a pole, 425 needed, unless told otherwise
local function Look(more)
    look = { state = "part", rank = 300, gear = 0, lure = 0, food = 0, skill = 300, need = 425, percent = 0, poleID = 6256, way = {} }
    for k, v in pairs(more or {}) do look[k] = v end
end
local function Says(want, what) local i = ns.ZoneInfo(); eq(Plain(ns.ZonePercent(i) .. "/" .. ns.ZoneAdvice(i)), want, what) end

-- fish get away: the points and the one thing to do
Look({ percent = 66, skill = 391, way = { bank = {}, lure = 75, food = 18 } }); Says("66%/34 skill points missing: buy a lure (+75) and food (+18)", "both")
look.way = { bank = {}, lure = 75 }; Says("66%/34 skill points missing: buy a lure (+75)", "a lure")
look.way = { bank = {}, food = 18 }; Says("66%/34 skill points missing: buy food (+18)", "food")
look.way = { bank = { 6532 }, lure = 75 }; Says("66%/34 skill points missing: your bank has something", "the bank first")
look.way = { line = true }; Says("66%/34 skill points missing: put the fishing line on your pole", "the line")
look.way = { gear = true }; Says("66%/34 skill points missing: you need better gear", "gear")
look.way = { gear = false }; Says("66%/34 skill points missing: raise your fishing skill first", "nothing helps yet")
-- nothing gets away
Look({ state = "plain", percent = 100 }); Says("100%/No lure needed", "enough")
luremaster = true; Says("100%/Use any lure for extra fish", "the talent, also without a lure in the bags"); luremaster = false
Look({ state = "full", percent = 100, lure = 75 }); Says("100%/You need a lure (+75)", "with a lure")
look.food = 18; Says("100%/You need a lure (+75) and food (+18)", "with both"); look.lure = 0; Says("100%/You need food (+18)", "with food")
-- your own catches against the table
Look({ state = "plain", percent = 77, measured = { away = 14, hooked = 61 } }); Says("~77%/14 of 61 fish got away at this skill", "measured")
-- no number
Look({ poleID = false, percent = 40 }); Says("/You need a fishing pole first.", "no pole")
Look({ state = "unknown" }); look.percent = nil; Says("/Zone not in the table", "unknown water")
look = { state = "unlearned" }; rank = nil; Says("/A fishing trainer teaches you.", "not learned"); rank = 300
eq(ns.ZonePercent({ percent = 100 }):sub(1, 10), "|cff40ff40", "green"); eq(ns.ZonePercent({ percent = 50 }):sub(1, 10), "|cffffd100", "gold"); eq(ns.ZonePercent({ percent = 49 }):sub(1, 10), "|cffff9933", "orange")
-- the name: a sub-zone only when it asks for a skill of its own
Look(); eq(ns.ZoneInfo().title, "Tanaris", "zone"); sub = "Beach"; eq(ns.ZoneInfo().title, "Tanaris", "any sub-zone"); sub = "Pond"; eq(ns.ZoneInfo().title, "Pond", "its own skill"); sub = ""

-- the block
local block = ns.CreateZoneBlock(Frame(), 200)
local height
block.SetHeight = function(_, h) height = h end
local function Width(tex) tex.SetWidth = function(self, w) self.w = w end end
Width(block.chance.own); Width(block.chance.more); Width(block.skill.fill)
local function Fill(animate) block.Fill(ns.ZoneInfo(), animate) end

Look({ state = "plain", percent = 100 }); Fill()
assert(not block.chance.shown and not block.skill.shown and not block.line.shown and not block.pace.shown, "nothing to do and 300: one line")
eq(height, 14, "one line high"); assert(not block.gold.shown and not block.goldLabel.shown, "no gold until it is measured")
rate = 3000; Fill(); eq(block.gold.text, "3000c/h", "gold per hour"); assert(block.goldLabel.shown and height == 30, "in a row of its own")
block.water.scripts.OnClick(); eq(opened, 1, "a click opens the skill check")
Look({ percent = 80, lure = 25, food = 10, skill = 405, way = { bank = {}, food = 18 } }); Fill()
assert(block.chance.shown and block.chance.more.shown, "fish get away: the bar")
near(block.chance.own.w, 90, "45 % from your skill"); near(block.chance.more.w, 70, "35 % from lure and food")
assert(height > 14, "higher with the bar")
look.percent, look.lure, look.food = 20, 25, 10; Fill(); assert(not block.chance.own.shown, "without the lure nothing at all"); near(block.chance.more.w, 40, "all of it from the lure")
Look({ state = "plain", percent = 77, lure = 25, measured = { away = 14, hooked = 61 } }); Fill(); near(block.chance.own.w, 154, "measured: one piece"); assert(not block.chance.more.shown, "no second one")
block.water.scripts.OnEnter(block.water); assert(tip and tip[1] == "Chance to land a fish here", "tooltip")
look = { state = "unlearned" }; rank, tip = nil, nil; Fill(); block.water.scripts.OnEnter(block.water); assert(tip == nil and not block.skill.shown, "not learned: no tooltip, no bar")

-- the skill bar: 225 to 300 is its whole width; a rise slides, everything else snaps
rank, maxRank = 240, 300; Look({ state = "plain", percent = 100, rank = 240 }); Fill(true)
assert(block.skill.shown and block.line.shown, "below 300: the skill part"); near(block.skill.fill.w, 40, "15 of 75")
eq(block.rank.text, "Fishing 240 of 300", "rank"); eq(Plain(block.pace.text), "a point every ~7 catches", "pace")
assert(not block.skill.scripts.OnUpdate, "first draw: no animation")
rank, look.rank = 241, 241; Fill(true)
local step = block.skill.scripts.OnUpdate
assert(step and block.skill.gain.shown, "a point: it slides"); eq(block.skill.gain.text, "+1", "+1"); near(block.skill.fill.w, 40, "from the old place")
step(block.skill, 0.2); Fill(true); assert(block.skill.scripts.OnUpdate == step and block.skill.fill.w > 40 and block.skill.fill.w < 42.67, "a redraw does not cut it")
step(block.skill, 0.3); near(block.skill.fill.w, 16 / 75 * 200, "arrived"); step(block.skill, 1); assert(not block.skill.scripts.OnUpdate and not block.skill.gain.shown, "over")
rank, look.rank = 230, 230; Fill(true); assert(not block.skill.scripts.OnUpdate, "down: snaps")
rank, look.rank = 231, 231; Fill(false); assert(not block.skill.scripts.OnUpdate, "not seen: snaps"); near(block.skill.fill.w, 16, "6 of 75")
-- the cap of a rank: full, and what raises it
inBags = { [16967] = 1, [16970] = 1 }
for _, c in ipairs({ { 75, "Rank full: a fishing trainer teaches the next one" }, { 150, "Rank full: the book [Book] from Booty Bay" }, { 225, "Rank full: Nat Pagle's quest in Dustwallow Marsh, 2 of 4 fish" } }) do
    rank, maxRank, look.rank = c[1], c[1], c[1]; Fill(true)
    eq(Plain(block.rank.text), c[2], "cap"); near(block.skill.fill.w, 200, "full"); eq(Plain(block.pace.text), c[1] .. "/" .. c[1], "both numbers")
end

print("zoneinfo tests ok")
