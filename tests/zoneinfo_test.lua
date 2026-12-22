-- Offline check of the zone block of the fish window (Zone.lua): the heading, the advice line, the two bars, what is left out.
local dir = arg[1]
local Frame = dofile(dir .. "/tests/frame_stub.lua")()

local lureOn, foodOn, luremaster, measuredFrom = 0, 0, false, nil
local nextRank = nil
local look, rank, maxRank, sub = nil, 300, 300, ""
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
local gauge = block.gauge
for i = 1, 4 do Width(gauge.bands[i]); gauge.bands[i].label.GetStringWidth = function() return 40 end end
local function At(f) f.SetPoint = function(self, _, _, _, x) self.x = x end end
At(gauge.mark); At(gauge.ghost)
local function Fill(animate) block.Fill(ns.ZoneInfo(), animate) end

look = { state = "unlearned" }; rank = nil; Fill()
assert(not gauge.shown and not block.skill.shown and not block.line.shown and not block.pace.shown, "not learned: one line"); eq(height, 14, "one line high")
block.click.scripts.OnEnter(block.click); assert(tip == nil, "no tooltip"); rank = 300
block.click.scripts.OnClick(); eq(opened, 1, "a click opens the skill check")

-- a water of 425: the bar runs from 315 to 443 (3 over the 428 of the plan, 15 more), 196 px wide
Look({ state = "full", lure = 75, food = 18, skill = 428, lureID = 6532, foodID = 13930 }); Fill(true)
local function px(v) return (v - 315) / 128 * 196 end
assert(gauge.shown and height > 90, "the gauge"); eq(Plain(gauge.percent.text), "10%", "the chance"); eq(gauge.value.text, 335, "the number at the mark"); eq(gauge.need.text, 425, "where nothing gets away")
near(gauge.bands[1].w, px(330), "no chance"); near(gauge.bands[2].w, px(375) - px(330), "up to 50 %"); near(gauge.bands[3].w, px(425) - px(375), "up to 100 %"); near(gauge.bands[4].w, 196 - px(425), "green")
local function Labels() local s = {}; for _, band in ipairs(gauge.bands) do s[#s + 1] = band.label.shown and band.label.text or nil end; return table.concat(s, " ") end
eq(Labels(), "5-50% 50-100%", "the chances, where they fit")
near(gauge.mark.x, px(335), "the mark at your skill"); assert(gauge.ghost.shown, "the pale one"); near(gauge.ghost.x, px(428), "with lure and food")
local function Slots() local s = {}; for i, slot in ipairs(gauge.slots) do s[i] = Plain(tostring(slot.text.text)) .. (slot.want and "!" or "") end; return table.concat(s, " ") end
eq(Slots(), "300 +35 +75! +18!", "what makes up the skill, what is missing in gold")
block.click.scripts.OnEnter(block.click); eq(tip[2][1], "Fishing 300, gear +35, lure +0, food +0", "tooltip: what is on"); eq(tip[4][1], "Pale mark: with lure and food from your bags.", "and the pale mark")
-- they go on: the mark stands there
lureOn, foodOn = 75, 18; Fill(true); eq(gauge.value.text, 428, "with both"); eq(Plain(gauge.percent.text), "100%", "all of them"); near(gauge.mark.x, px(428), "mark"); assert(not gauge.ghost.shown, "no pale mark")
eq(Slots(), "300 +35 +75 +18", "nothing missing"); lureOn, foodOn = 0, 0
-- far above it the mark stands at the end of the bar
Look({ state = "plain", need = 150 }); Fill(true); near(gauge.mark.x, 196, "at the end"); eq(gauge.high, 260, "the green part takes half of it at most"); eq(Slots(), "300 +35 - -", "nothing needed")
luremaster, look.lure, look.skill = true, 25, 360; Fill(true); eq(Slots(), "300 +35 +25! -", "Luremaster: a lure is worth it"); assert(not gauge.ghost.shown, "but no pale mark"); luremaster = false
Look({ state = "plain", need = 25 }); Fill(); eq(gauge.low, 0, "a starter zone begins at 0"); assert(not gauge.bands[1].shown and not gauge.bands[2].shown and gauge.bands[3].shown, "no part below 0"); eq(Labels(), "100%", "and no label for it")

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
