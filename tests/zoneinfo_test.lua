-- Offline check of the zone block of the fish window (Zone.lua): the heading, the advice line, the two bars, what is left out.
local dir = arg[1]
local Frame = dofile(dir .. "/tests/frame_stub.lua")()

local lureOn, foodOn, luremaster, measuredFrom = 0, 0, false, nil
local nextRank = nil
local look, rank, maxRank, sub, rate = nil, 300, 300, "", nil
GetSubZoneText = function() return sub end
local opened, tip, inBags = 0, nil, {}
local ns = {
    tally = { Zone = function() return nil, 1, "Tanaris" end },
    data = { SUBZONE_BASE = { [1] = { Pond = 330 } } },
    check = { Hint = function(i) return "Hint " .. i.state, "See Lure below." end, Look = function(place) assert(place == nil, "where you stand"); local t = {}; for k, v in pairs(look) do t[k] = v end; return t end },
    supply = { Working = function() return lureOn, foodOn end, Luremaster = function() return luremaster end, lureID = 1, foodID = 2 },
    Whereabouts = function() return 1, "Tanaris" end, ItemIcon = function(id) return "icon" .. id end,
    skill = { NextRank = function() return nextRank end, Percent = function(map, need, total)
            if map and measuredFrom and total >= measuredFrom then return 77, 14, 61 end
            return math.max(0, math.min(100, 5 + total - need + 95))
        end, Rank = function() if rank then return rank, maxRank, 0 end end, CatchesFor = function() return 6.7, true end },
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

-- what the skill check says about the water: skill 300 with a pole, gear +35, 425 needed, unless told otherwise
local function Look(more)
    look = { state = "part", rank = 300, gear = 35, lure = 0, food = 0, skill = 335, need = 425, percent = 1, poleID = 6256, way = {} }
    for k, v in pairs(more or {}) do look[k] = v end
end
local function Says(want, what) local i = ns.ZoneInfo(); eq(Plain(ns.ZonePercent(i) .. "/" .. ns.ZoneAdvice(i)), want, what) end

-- the sentence of the skill check without its lists, gold when there is something to do
local function Gold() return ns.ZoneAdvice(ns.ZoneInfo()):sub(1, 10) == "|cffffd100" end
-- and the chance with what is on now, not with what is in the bags
Look(); Says("10%/Hint part", "fish get away"); assert(Gold(), "something to do")
Look({ state = "plain", need = 150 }); Says("100%/Hint plain", "enough"); assert(not Gold(), "nothing to do")
Look({ state = "full", lure = 75, food = 18, skill = 428 }); Says("10%/Hint full", "lure and food are still in the bags"); assert(not Gold(), "the key does it")
lureOn = 75; Says("85%/Hint full", "the lure is on"); foodOn = 18; Says("100%/No fish gets away.", "both are on"); lureOn, foodOn = 0, 0
Look({ state = "part", need = 353 }); foodOn = 18; Says("100%/No fish gets away.", "the last meal is on, none left in the bags"); foodOn = 0
measuredFrom = 330; Look({ state = "plain", need = 150, measured = { away = 14, hooked = 61 } }); Says("~77%/Hint plain", "measured"); assert(Gold(), "worth a look"); measuredFrom = nil
Look({ poleID = false }); Says("/Hint part", "no pole: no number")
look = { state = "unknown", rank = 300, gear = 35, lure = 0, food = 0, skill = 335, poleID = 6256 }; Says("/Hint unknown", "unknown water")
look = { state = "unlearned" }; rank = nil; Says("/Hint unlearned", "not learned"); rank = 300
eq(ns.ZonePercent({ percent = 100 }):sub(1, 10), "|cff40ff40", "green"); eq(ns.ZonePercent({ percent = 50 }):sub(1, 10), "|cffffd100", "gold"); eq(ns.ZonePercent({ percent = 49 }):sub(1, 10), "|cffff9933", "orange")
-- the name: a sub-zone only when it asks for a skill of its own
Look(); eq(ns.ZoneInfo().title, "Tanaris", "zone"); sub = "Beach"; eq(ns.ZoneInfo().title, "Tanaris", "any sub-zone"); sub = "Pond"; eq(ns.ZoneInfo().title, "Pond", "its own skill"); sub = ""

-- the block
local block = ns.CreateZoneBlock(Frame(), 200)
local height
block.SetHeight = function(_, h) height = h end
local function Width(tex) tex.SetWidth = function(self, w) self.w = w end end
Width(block.skill.fill)
local pond = block.pond
for i = 1, 3 do Width(pond.bands[i]) end
local function At(f) f.SetPoint = function(self, _, _, _, x) self.x = x end end
At(pond.float); At(pond.ghost)
local function Fill(animate) block.Fill(ns.ZoneInfo(), animate) end
local function Live(dt) pond.scripts.OnUpdate(pond, dt) end

look = { state = "unlearned" }; rank = nil; Fill()
assert(not pond.shown and not block.skill.shown and not block.line.shown and not block.pace.shown, "not learned: one line"); eq(height, 14, "one line high")
block.click.scripts.OnEnter(block.click); assert(tip == nil, "no tooltip"); rank = 300
assert(not block.gold.shown and not block.goldLabel.shown, "no gold until it is measured")
rate = 3000; Fill(); eq(block.gold.text, "3000c/h", "gold per hour"); assert(block.goldLabel.shown and height == 30, "in a row of its own")
block.click.scripts.OnClick(); eq(opened, 1, "a click opens the skill check")

-- the water of 425: the bar runs from 315 to 443 (3 over the 428 of the plan, 15 more), 180 px wide
Look({ state = "full", lure = 75, food = 18, skill = 428, lureID = 6532, foodID = 13930 }); Fill(true); Live(0)
local function px(v) return (v - 315) / 128 * 180 end
assert(pond.shown and height > 100, "the water"); eq(Plain(pond.percent.text), "10%", "the chance"); eq(pond.value.text, 335, "the number at the float"); eq(pond.need.text, "425 safe", "where nothing gets away")
near(pond.bands[1].w, px(375), "red up to 50 %"); near(pond.bands[2].w, px(425) - px(375), "yellow"); near(pond.bands[3].w, 180 - px(425), "green")
near(pond.float.x, px(335), "the float at your skill"); assert(pond.ghost.shown, "the pale one"); near(pond.ghost.x, px(428), "with lure and food")
local function Slots() local s = {}; for i, slot in ipairs(pond.slots) do s[i] = Plain(tostring(slot.text.text)) .. (slot.want and "!" or "") end; return table.concat(s, " ") end
eq(Slots(), "300 +35 +75! +18!", "what makes up the skill, what is missing in gold")
block.click.scripts.OnEnter(block.click); eq(tip[2][1], "Fishing 300, gear +35, lure +0, food +0", "tooltip: what is on"); eq(tip[4][1], "Pale float: with lure and food from your bags.", "and the pale float")
-- they go on: the float drifts there, the green part lights up
lureOn, foodOn = 75, 18; Fill(true); Live(0.3)
assert(pond.value.text > 335 and pond.value.text < 428, "on its way: " .. pond.value.text); Fill(true); assert(pond.from, "a redraw does not stop it")
Live(0.61); eq(pond.value.text, 428, "arrived"); eq(Plain(pond.percent.text), "100%", "all of them"); near(pond.float.x, px(428), "float"); assert(pond.flash and not pond.ghost.shown, "green reached, no pale float")
Live(1); assert(not pond.flash, "the light is gone"); eq(Slots(), "300 +35 +75 +18", "nothing missing")
lureOn = 0; Fill(false); eq(pond.value.text, 353, "not seen: snaps"); foodOn = 0
-- another water: no drifting; far above it the bar reaches up to you
Look({ state = "plain", need = 150 }); Fill(true); Live(0); assert(not pond.from, "another water: snaps"); near(pond.float.x, (335 - 40) / 310 * 180, "far in the green"); eq(Slots(), "300 +35 - -", "nothing needed")
luremaster, look.lure, look.skill = true, 25, 360; Fill(true); eq(Slots(), "300 +35 +25! -", "Luremaster: a lure is worth it"); assert(not pond.ghost.shown, "but no pale float"); luremaster = false
Look({ state = "plain", need = 25 }); Fill(); eq(pond.low, 0, "a starter zone begins at 0")

-- the skill bar: 225 to 300 is its whole width; a rise slides, everything else snaps
rank, maxRank = 240, 300; Look({ state = "plain", need = 150, rank = 240, skill = 275 }); Fill(true)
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
-- the next rank: said when it can be learned or is needed, not twice
local height0 = height; nextRank = "Buy the book."; Fill(true); eq(Plain(block.next.text), "Buy the book.", "it can be learned"); assert(block.next.shown and height == height0 + 16, "a row more")
rank, maxRank, look.rank = 150, 150, 150; Fill(true); near(block.skill.fill.w, 200, "full"); eq(Plain(block.pace.text), "rank full", "at the cap"); eq(block.rank.text, "Fishing 150 of 150", "rank")
nextRank = "Hint plain"; Fill(true); assert(not block.next.shown, "the advice says it already"); nextRank = nil

print("zoneinfo tests ok")
