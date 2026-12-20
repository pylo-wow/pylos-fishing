-- Offline check of the zone block of the fish window: chance now / with buffs (Skill.lua), two column lines (Zone.lua)
local dir = arg[1]

local skill, mod, maxRank = 267, 0, 300
local lureLeft, foodBonus = nil, nil
local bestLure, bestFood = nil, nil -- bonuses of the best ones in the bags
local rate, rateSeconds -- gold per hour of the zone from the journal
local ns = { tally = { Zone = function() return nil, 1, "Tanaris" end },
    rod = { bonus = 0 }, skill = { CatchesFor = function() return 6.4, true end, Forecast = function() return 300, 288, 5160 end, Total = function() return skill + mod, skill, maxRank, mod end, ZoneNeeds = function(m) if m == 1 then return 205, 300 end end }, supply = { lureID = 1, Food = function() return bestFood and 2, bestFood end, FoodTimer = function() return foodBonus and 100, foodBonus end, Lure = function() return bestLure and 1, bestLure end, lureSeconds = nil },

    ShortMoney = function(c) return c .. "c" end,
    JournalRate = function() return rate, rateSeconds end,

    Duration = function(s) return math.floor(s / 60) .. "m" end,
}
local data = { LURES = { [1] = 25, [9] = 75 } }
local stubs = ns.skill
ns.data, ns.db = data, { pace = {} }
ns.OnInit, ns.On, ns.Listen, ns.OnLogin, ns.Fire = function() end, function() end, function() end, function() end, function() end
assert(loadfile(dir .. "/Locale.lua"))("PylosFishing", ns)
assert(loadfile(dir .. "/Skill.lua"))("PylosFishing", ns)
for k, v in pairs(stubs) do ns.skill[k] = v end -- the real readers are replaced by the test stubs

local c = ns.skill.Odds(1)
assert(math.abs(c - 0.67) < 1e-9, "chance now at skill 267, base 205")
local b, extra = ns.skill.OddsPrepared(1)
assert(b == c and extra == 0, "no lure and no food in the bags: same chance")
bestLure, bestFood = 75, 12
b, extra = ns.skill.OddsPrepared(1)
assert(extra == 87 and b == 1, "best lure 75 and food 12 on top: chance capped at 100%")
-- active buffs already count: only the difference is added
mod, ns.supply.lureSeconds, foodBonus = 25, 1, 8 -- skill shows +25 (active lure id 1) and +8 food... modelled as mod 33
mod = 33
b, extra = ns.skill.OddsPrepared(1)
assert(extra == (75 - 25) + (12 - 8), "extra = best minus active, per buff")
ns.supply.lureSeconds, foodBonus, mod, bestLure, bestFood = nil, nil, 0, nil, nil
assert(ns.skill.OddsPrepared(2) == nil, "unknown zone: nil")

-- info and text lines of the zone block
assert(loadfile(dir .. "/Zone.lua"))("PylosFishing", ns)
local Info, Lines = ns.ZoneInfo, ns.ZoneLines
local info = Info()
assert(info.title == "Tanaris" and info.base == 205 and info.noMiss == 300 and info.half == 250, "zone numbers and the 50% mark")
assert(info.skill == 267 and info.rank == 267 and info.maxRank == 300 and info.target == 300 and info.catches == 288, "skill numbers")
assert(math.abs(info.chance - 0.67) < 1e-9 and info.extra == 0, "chance now, no extra points")
local text = Lines(info)
assert(not text:find("Catch chance") and not text:find("Skill 267"), "chance and skill lines are gone (the bar shows them)")
assert(text:find("To 300: ~288 catches") and text:find("6.4 per point"), "to the cap line with the points per skill")
assert(text:find("^[^\n]*\n[^\n]*$"), "two lines: skill and gold")
assert(text:find("Gold per hour here: measuring"), "nothing measured yet")
rate, rateSeconds = 3000, 1800
text = Lines(Info())
assert(text:find("~|r3000c|cff999999 per hour here"), "gold per hour from the journal: " .. text)
rate = nil
bestLure = 75
info = Info()
text = Lines(info)
assert(info.extra == 75 and info.buffed == 1, "extra points and buffed chance")
ns.skill.ZoneNeeds = function() return nil end
text = Lines(Info())
assert(text:find("Zone not in the table"), "unknown zone")
skill = 300
ns.skill.Forecast = function() return nil end
ns.skill.ZoneNeeds = function(m) if m == 1 then return 205, 300 end end
text = Lines(Info())
assert(not text:find("per point") and not text:find("cap") and text:find("measuring"), "at the cap the skill line is gone, the gold line stays")
-- at the cap of a rank: what raises it
ns.ItemLink = function() return "[Book]" end
ns.ItemCount = function(id) return (id == 16967 or id == 16970) and 1 or 0 end
skill, maxRank = 75, 75; text = Lines(Info())
assert(text:find("fishing trainer teaches Journeyman"), "75: the trainer: " .. text)
skill, maxRank = 150, 150; text = Lines(Info())
assert(text:find("the book %[Book%] %(Booty Bay%)"), "150: the book")
skill, maxRank = 225, 225; text = Lines(Info())
assert(text:find("2 of its 4 fish in the bags"), "225: Nat Pagle and the fish in the bags")
skill, maxRank = 300, 300
-- the bar: marks at the right places for the range 190 .. 315 (base - 15 .. no getaways + 15) on 272 px
local function Obj()
    local o = { pts = {}, scripts = {} }
    setmetatable(o, { __index = function(t, k) return function(self, ...)
        if k == "SetPoint" then self.pts[#self.pts + 1] = { ... } elseif k == "SetSize" then self.size = { ... }
        elseif k == "SetText" then self.text = ... elseif k == "Show" then self.shown = true
        elseif k == "Hide" then self.shown = false elseif k == "SetShown" then self.shown = (...) and true or false
        elseif k == "SetScript" then self.scripts[...] = select(2, ...)
        elseif k == "CreateTexture" or k == "CreateFontString" then return Obj() end
    end end })
    return o
end
CreateFrame = function() return Obj() end
local bar = ns.CreateZoneBar(Obj(), 272)
bar.anim = false -- the stub object answers every unknown field with a function
local function drawBar(i) ns.ShowZoneSkill(bar, i, false) end
local bi = { base = 205, half = 250, noMiss = 300, skill = 267, extra = 0 }
drawBar(bi)
local function near(a, b) return math.abs(a - b) < 0.01 end
assert(near(bar.mark.pts[1][4], 77 / 125 * 272), "your skill marker")
assert(bar.markBuff.shown == false and bar.valBuff.shown == false, "no buff marker without extra points")
assert(bar.valNow.text == 267 and bar.valNow.pts[1][1] == "BOTTOM" and near(bar.valNow.pts[1][4], 77 / 125 * 272), "value above your marker")
assert(near(bar.ticks[1].pts[1][4], 15 / 125 * 272) and bar.ticks[1].text == 205 and bar.ticks[3].text == 300, "tick marks")
assert(near(bar.seg[1].size[1] + bar.seg[2].size[1] + bar.seg[3].size[1] + bar.seg[4].size[1], 272), "bands fill the bar")
assert(bar.bandText[3].pts[1][1] == "CENTER" and bar.bandText[3].pts[1][2] == bar.seg[3], "chance text centred in its band")
-- a starter zone (base -70) starts the bar at 0, the bands and marks under 0 are gone
drawBar({ base = -70, half = -25, noMiss = 25, skill = 36, extra = 0 })
assert(bar.seg[1].shown == false and bar.seg[2].shown == false and bar.seg[3].shown ~= false, "only bands above 0")
assert(bar.ticks[1].shown == false and bar.ticks[2].shown == false and bar.ticks[3].shown ~= false, "no negative marks")
assert(near(bar.ticks[3].pts[#bar.ticks[3].pts][4], 25 / 41 * 272), "the bar runs from 0")
drawBar(bi)
assert(bar.seg[1].shown and bar.ticks[1].shown, "back in a normal zone")
bi.extra = 87
drawBar(bi) -- with buffs: 354, the range grows to 359
assert(bar.markBuff.shown == true and near(bar.markBuff.pts[#bar.markBuff.pts][4], (354 - 190) / (359 - 190) * 272), "buff marker, range grows")
assert(bar.valBuff.text == 354 and bar.valBuff.shown == true and bar.valBuff.pts[#bar.valBuff.pts][1] == "BOTTOM", "value above the buff marker")
bi.extra = 5 -- 272: close to 267, the two values stand side by side
drawBar(bi)
assert(bar.valNow.pts[#bar.valNow.pts][1] == "BOTTOMRIGHT" and bar.valBuff.pts[#bar.valBuff.pts][1] == "BOTTOMLEFT", "close marks: values side by side")
-- animation: snap on the first draw, slide on a skill-up, snap on a jump downwards or in another zone
bar.SetScript = function(self, name, f) self.onupdate = f or false end
bar.anim = false
local function animate(i, anim) ns.ShowZoneSkill(bar, i, anim) end
local ai = { base = 205, half = 250, noMiss = 300, skill = 267, extra = 0 }
animate(ai, true)
assert(not bar.onupdate and bar.valNow.text == 267, "first draw: no animation")
ai.skill = 268
animate(ai, true)
assert(bar.onupdate and bar.gain.text == "+1" and bar.gain.shown == true, "skill-up starts the animation with +1")
assert(bar.valNow.text == 267, "still the old value at the start")
bar.onupdate(bar, 0.2)
assert(bar.valNow.text == 267 or bar.valNow.text == 268, "sliding")
bar.onupdate(bar, 0.5)
assert(bar.valNow.text == 268 and near(bar.mark.pts[#bar.mark.pts][4], 78 / 125 * 272), "slide done: marker at the new skill")
bar.onupdate(bar, 1.5)
assert(not bar.onupdate and bar.gain.shown == false, "animation over: script removed, +N hidden")
ai.skill = 260
animate(ai, true)
assert(not bar.onupdate and bar.valNow.text == 260, "downwards: snap")
ai.skill = 262
animate(ai, false)
assert(not bar.onupdate and bar.valNow.text == 262, "hidden bar: snap")
ai.base = 100
ai.skill = 263
animate(ai, true)
assert(not bar.onupdate, "other zone: snap")

print("zoneinfo tests ok")
