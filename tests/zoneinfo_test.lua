-- Offline check of the zone block of the fish window (Zone.lua): the heading, the advice line, the two bars, what is left out.
local dir = arg[1]
local Frame = dofile(dir .. "/tests/frame_stub.lua")()

local lureOn, foodOn, luremaster = 0, 0, false
local nextRank = nil
local look, rank, maxRank, sub = nil, 300, 300, ""
GetSubZoneText = function() return sub end
local opened, tip, inBags = 0, nil, {}
local ns = {
    tally = { Zone = function() return nil, 1, "Tanaris" end },
    data = {},
    check = { Hint = function(i) return "Hint " .. i.state, "See Lure below." end, Look = function(place) assert(place == nil, "where you stand"); local t = {}; for k, v in pairs(look) do t[k] = v end; return t end },
    supply = { Working = function() return lureOn, foodOn end, Luremaster = function() return luremaster end, lureID = 1, foodID = 2 },
    Whereabouts = function() return 1, "Tanaris" end, ItemIcon = function(id) return "icon" .. id end,
    skill = { SubBase = function(map, name) return map == 1 and name == "Pond" and 330 or nil end, NextRank = function() return nextRank end, Percent = function(need, total)
            return math.max(0, math.min(100, 5 + total - need + 95))
        end, Rank = function() if rank then return rank, maxRank, 0 end end, CatchesFor = function() return 6.7, true end },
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

-- the sentence of the skill check without its lists
-- and the chance with what lies in the bags, as the key puts it on
Look(); Says("10%/Hint part", "fish get away");
Look({ state = "plain", need = 150 }); Says("100%/Hint plain", "enough");
Look({ state = "full", lure = 75, food = 18, skill = 428 }); Says("100%/Hint full", "lure and food are still in the bags: they have to go on");
lureOn = 75; Says("100%/Hint full", "only the lure is on"); foodOn = 18; Says("100%/No fish gets away.", "both are on"); lureOn, foodOn = 0, 0
Look({ state = "part", need = 353 }); foodOn = 18; Says("100%/No fish gets away.", "the last meal is on, none left in the bags"); foodOn = 0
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
local gauge = block.gauge
for i = 1, 3 do Width(gauge.bands[i].have); Width(gauge.bands[i].more); gauge.bands[i].label.GetStringWidth = function() return i == 2 and 44 or 32 end end
local function At(f) f.SetPoint = function(self, _, _, _, x) self.x = x end end
At(gauge.have); At(gauge.top); At(gauge.value); At(gauge.best)
gauge.value.GetStringWidth = function() return 24 end; gauge.best.GetStringWidth = gauge.value.GetStringWidth
-- how much of each part is filled: with what you carry, and with better things
local function Parts() local s = {}; for i, band in ipairs(gauge.bands) do for j, tex in ipairs({ band.have, band.more }) do s[#s + 1] = tex.shown and ("%.1f"):format(tex.w) or "-" end end; return table.concat(s, " ") end
local function Fill(animate) block.Fill(ns.ZoneInfo(), animate) end

look = { state = "unlearned" }; rank = nil; Fill()
assert(not gauge.shown and not block.skill.shown and not block.line.shown and not block.pace.shown, "not learned: one line"); eq(height, 14, "one line high")
block.click.scripts.OnEnter(block.click); assert(tip == nil, "no tooltip"); rank = 300
block.click.scripts.OnClick(); eq(opened, 1, "a click opens the skill check")

-- a water of 425, the bar 196 px wide: 5 % at 330, 50 % at 375, 100 % from 425 on, then slower and slower
local T = 196 / 3
local function Slots() local s = {}; for i, slot in ipairs(gauge.slots) do s[i] = Plain(tostring(slot.text.text)) .. (slot.want and "!" or "") end; return table.concat(s, " ") end
-- not enough in the bags: filled to what you carry, on to the most you could have
Look({ lure = 25, skill = 360, top = 428, lureID = 6529 }); Fill(true)
assert(gauge.shown and height > 90, "the gauge"); eq(Plain(gauge.percent.text), "35%", "the chance"); eq(gauge.value.text, 360, "with what you carry"); eq(gauge.best.text, 428, "the most"); eq(gauge.need.text, 425, "where nothing gets away"); eq(gauge.half.text, 375, "where half of them do")
eq(Parts(), "43.6 21.8 - 65.3 - 4.6", "filled to 360, on to 428"); near(gauge.have.x, T * 30 / 45, "white arrow"); near(gauge.top.x, T * (2 + 3 / 43), "gold arrow"); assert(gauge.top.shown and gauge.best.shown, "both shown")
eq(Slots(), "300 +35 +25! -", "the lure from the bags in gold")
block.advice.SetPoint = function(self, _, _, y) self.y = y end; Fill(); assert(block.advice.y < -100, "the advice stands under the bar"); assert(block.advice.text:find("^|cffffd100"), "in gold")
block.click.scripts.OnEnter(block.click); eq(tip[2][1], "Fishing 300, gear +35, lure +25, food +0", "tooltip: what you carry"); eq(tip[3][1], "Together 360, needed 425", "the sum")
eq(tip[4][1], "Right now, with what is on: 335, 10%", "without the lure"); eq(tip[5][1], "Gold: 428 with the best gear you own and the best lure and food you can use, 100%", "the gold arrow")
-- the lure goes on: only the icon and the tooltip change
lureOn = 25; Fill(); eq(gauge.value.text .. " " .. Slots(), "360 300 +35 +25 -", "it was counted already"); block.click.scripts.OnEnter(block.click); eq(tip[4][1]:sub(1, 5), "Gold:", "nothing else to say about now"); lureOn = 0
-- nothing better to be had: no gold
Look({ top = 335 }); Fill(); eq(Parts(), "7.3 - - - - -", "a bit"); assert(not gauge.top.shown and not gauge.best.shown, "no second arrow"); near(gauge.value.x, 12, "the number stays inside")
-- enough in the bags: one arrow in the green, all filled, however little is on
Look({ state = "full", lure = 75, food = 18, skill = 428, lureID = 6532, foodID = 13930 })
for _, on in ipairs({ { 0, 0, "300 +35 +75! +18!" }, { 75, 0, "300 +35 +75 +18!" }, { 75, 18, "300 +35 +75 +18" } }) do
    lureOn, foodOn = on[1], on[2]; Fill(true); eq(gauge.value.text .. " " .. Plain(gauge.percent.text), "428 100%", "enough"); eq(Slots(), on[3], "what has to go on, in gold")
    eq(Parts(), "42.0 - 54.0 - 100.0 -", "all filled, green takes what the texts leave"); near(gauge.have.x, 96 + 100 * 3 / 43, "just inside the green"); assert(not gauge.top.shown and not gauge.best.shown, "one arrow")
end
lureOn, foodOn = 0, 0
-- the last lure is on, food still in the bags
Look({ state = "part", food = 18, skill = 353, top = 380 }); lureOn = 75; Fill(); eq(gauge.value.text, 428, "both count"); assert(not gauge.top.shown, "enough: the most does not matter"); assert(block.advice.text:find("Hint full", 1, true), "nothing to buy"); lureOn = 0
-- two numbers close together move apart
Look({ state = "part", food = 10, skill = 385, gear = 75, top = 395 }); Fill(); near(gauge.top.x - gauge.have.x, T / 5, "13 px"); near(gauge.best.x - gauge.value.x, 28, "their numbers 28"); near(gauge.best.x + gauge.value.x, gauge.top.x + gauge.have.x, "to both sides")
-- far above it the arrow keeps off the end of the bar
Look({ state = "plain", need = 150 }); Fill(true); near(gauge.have.x, 96 + 100 * 185 / 225, "185 over: four fifths of the green"); eq(Parts(), "42.0 - 54.0 - 100.0 -", "all filled"); eq(Slots(), "300 +35 - -", "nothing needed")
luremaster, look.lure, look.skill = true, 25, 360; Fill(true); eq(Slots(), "300 +35 +25! -", "Luremaster: a lure is worth it"); assert(not gauge.top.shown, "but nothing in gold on the bar"); luremaster = false
Look({ state = "plain", need = 25 }); Fill(); eq(Parts(), "42.0 - 54.0 - 100.0 -", "a starter zone"); eq(gauge.half.text, "", "no skill for 50 % there")
Look({ need = 450 }); Fill(); eq(Parts(), "- - - - - -", "every fish gets away: empty"); eq(Plain(gauge.percent.text), "0%", "0 %")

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
