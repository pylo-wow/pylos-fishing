-- Offline check: Flight.lua (catch icons flying to the list, skill-up light into the skill bar)
local repo = arg and arg[1] or "."
local now = 100
GetTime = function() return now end
TEXS = {}
local function Region()
    local r = { alpha = 1, shown = true, w = 0, h = 0 }
    function r:SetSize(w, h) self.w, self.h = w, h end
    function r:SetWidth(w) self.w = w end
    function r:GetWidth() return self.w end
    function r:GetHeight() return self.h end
    function r:SetPoint(_, _, _, x, y) self.x, self.y = x, y end
    function r:ClearAllPoints() self.x, self.y = nil, nil end
    function r:SetAlpha(a) self.alpha = a end
    function r:Show() self.shown = true end
    function r:Hide() self.shown = false end
    function r:IsShown() return self.shown end
    function r:IsVisible() return self.shown end
    function r:SetTexture(t) self.tex = t end
    function r:SetText(t) self.text = t end
    function r:GetEffectiveScale() return 1 end
    function r:SetScript(ev, fn) self[ev] = fn end
    function r:CreateTexture() local t = Region(); TEXS[#TEXS + 1] = t; return t end
    function r:CreateFontString() return Region() end
    function r:GetStringWidth() return 5 * #(self.text or "") end
    function r:SetAllPoints() end
    function r:SetRotation(a) self.rot = a end
    function r:SetColorTexture() end function r:CreateMaskTexture() return Region() end function r:AddMaskTexture() end function r:SetBlendMode() end function r:SetVertexColor() end
    function r:SetFrameStrata() end function r:SetShadowOffset() end
    function r:SetTexCoord() end function r:SetJustifyH() end function r:SetWordWrap() end function r:SetTextColor() end function r:SetFontObject() end
    function r:SetFrameLevel() end function r:GetFrameLevel() return 1 end
    function r:SetScale(s) self.scale = s end function r:GetScale() return self.scale or 1 end function r:EnableMouse() end function r:SetClipsChildren() end
    function r:SetShown(v) self.shown = v and true or false end function r:SetDesaturated() end function r:SetMaxLines() end
    function r:SetHeight(h) self.h = h end function r:SetAtlas() end
    return r
end
local stage, made = nil, {}
CreateFrame = function(_, _, parent) local f = Region(); f.parent = parent; stage = stage or f; made[#made + 1] = f; return f end
UIParent = Region(); UIParent.w, UIParent.h = 1000, 800
function UIParent:GetCenter() return 500, 400 end

local listeners, login = {}, nil
local meter = Region(); meter.w, meter.h = 270, 52
function meter:GetCenter() return 500, 100 end
local panelOpen = true
local bar = Region(); bar.w, bar.h = 270, 12; bar.mark = Region()
function bar:GetCenter() return 800, 600 end
function bar.mark:GetCenter() return 820, 600 end
local refreshed = 0
local asked -- the zone and container the steps were asked for
local perBox = {} -- [container] = what one opening gave on average
local waits, known = {}, { [1] = true } -- what the list does not count yet; the kinds it has a row for
local ns = { Whereabouts = function() return 1446, "Tanaris" end, boxes = { Is = function(id) return id == 3 or id == 21228 end },
    castBar = { Frame = function() return meter end, Path = function() end, CatchSide = function() end }, mode = {},
    worth = { Of = function(id) return id == 1 and 0 or 100 * id end, PerOpening = function(id) return perBox[id] end, Marks = function(map, box) asked = { map, box }; return { 500, 5000, 50000 } end },
    Root = function() return UIParent end, PosField = function(f) return f end, CastScale = function() return 1 end, db = { catchEffects = true }, OnLogin = function(fn) login = fn end,
    Listen = function(ev, fn) listeners[ev] = fn end,
    CaughtTarget = function() if panelOpen then return 700, 300 end end,
    SkillBarTarget = function() if panelOpen then return bar end end,
    Redraw = function() refreshed = refreshed + 1 end,
    WaitCatchRow = function(id, n) waits[id] = (waits[id] or 0) + n end,
    OpenCatchRow = function(id, n) if known[id] then return false end known[id] = true; waits[id] = waits[id] - n; return true end,
    LandCatchRow = function(id, n) waits[id] = waits[id] - n end,
    Money = function(c) return math.floor(c + 0.5) .. "c" end, ItemName = function(id) return "item" .. id end,
    ShortMoney = function(c) return c > 0 and (c .. "c") or "" end }
ns.ItemIcon = function(id) return "icon" .. id end
ns.data = { RARE = { [77] = true } }
assert(loadfile(repo .. "/Locale.lua"))("PylosFishing", ns)
assert(loadfile(repo .. "/Motion.lua"))("PylosFishing", ns)
assert(loadfile(repo .. "/Flight.lua"))("PylosFishing", ns)
assert(loadfile(repo .. "/CardReveal.lua"))("PylosFishing", ns)
login()
local FADE_AND_SPARKS = 1.5
local function Frame() stage.OnUpdate() end
local function Run(seconds) for _ = 1, math.ceil(seconds / 0.05) do now = now + 0.05; Frame() end end

-- the catch beside the options: stays, no sound, nothing is counted; follows the size, gone with the options
do
    local rang = 0; PlaySound = function() rang = rang + 1 end
    local function Card(id) for _, fr in ipairs(made) do if fr.icon and fr.icon.tex == "icon" .. id and fr.shown then return fr end end end
    ns.db.catchEffects = false; ns.flight.Demo(true); assert(not stage.shown, "not when the catches are off")
    ns.db.catchEffects = true; ns.flight.Demo(true); ns.flight.Demo(true); Run(30)
    assert(Card(13759) and Card(13759).name.text == "2x item13759" and Card(21150) and rang == 0 and not next(waits), "it stays")
    ns.CastScale = function() return 1.5 end; Run(0.1); assert(Card(13759).scale == 1.5, "another size at once"); ns.CastScale = function() return 1 end
    ns.flight.Demo(false); Run(2); assert(not Card(13759) and not stage.shown and not next(waits), "gone"); PlaySound = nil
end

-- catch: one card per kind above the cast bar (top at 100 + 26), with a total under them
local function Card(tex) for _, fr in ipairs(made) do if fr.icon and fr.icon.tex == tex and fr.shown then return fr end end end
local function Sums() -- the totals on screen, the newest (lowest) first
    local list = {}
    for _, fr in ipairs(made) do if fr.big and fr.shown then list[#list + 1] = fr end end
    table.sort(list, function(p, q) return p.y < q.y end)
    return list
end
local function Sum() return Sums()[1] end
local function Total() local s = Sum(); return s and s.shown and s.value.text or nil end
listeners.CATCH({ { id = 1, qty = 1 }, { id = 2, qty = 3 }, { id = 2, qty = 2 } }, nil, { items = { [1] = 4, [2] = 5 } })
assert(waits[1] == 1 and waits[2] == 5, "the list waits for the icons, for a known kind too")
assert(stage.shown, "stage shown")
Run(1.0)
local a, b, total = Card("icon1"), Card("icon2"), Sum()
local function Left(fr) return fr.x - fr.w / 2 end
assert(a.w == b.w and Left(a) == Left(b) and Left(a) == 500 - a.w / 2 and b.y > a.y and a.y > total.y and total.y > 126, "stacked above the cast bar, the most valuable on top, the total at the bottom")
assert(b.name.text == "5x item2" and b.worth.text == "200c", "two slots of one kind count together, with the price of one")
assert(a.name.text == "item1" and a.worth.text == "no price", "a worthless one")
assert(Total() == "1000c" and total.text.text == "Total", Total())
ns.db.catchOpacity = 40; Frame()
assert(a.parent == total.parent and a.parent ~= stage and a.parent.alpha == 0.4 and stage.alpha == 1, "fainter when chosen, card reveals are not")
ns.db.catchOpacity = nil; Frame(); assert(a.parent.alpha == 1)
local PLACE = { total.x, total.y, total.w }
meter.GetCenter = function() return 300, 100 end
Frame(); assert(Left(a) == 300 - a.w / 2 and total.x == 300, "follows the cast bar when it moves")
meter.GetCenter = function() return 500, 100 end
ns.castBar.CatchSide = function() return -200, 0 end -- the arc look
Frame(); assert(math.abs(Left(total) + total.w - 300) < 1e-6 and total.y > 100 and total.y < 140, "left of the arcs, not over the middle: " .. total.x)
meter.GetCenter = function() return 250, 100 end
Frame(); assert(Left(total) == 8, "stays on the screen")
ns.castBar.CatchSide = function() return 200, 0 end; meter.GetCenter = function() return 500, 100 end
Frame(); assert(math.abs(Left(total) - 700) < 1e-6, "or right of them: " .. Left(total))
meter.GetCenter = function() return UIParent:GetWidth() - 250, 100 end
Frame(); assert(math.abs(Left(total) + total.w - UIParent:GetWidth() + 8) < 1e-6, "on the screen there too")
meter.GetCenter = function() return 500, 100 end; ns.castBar.CatchSide = function() end; Frame()

-- more from the same window: added to the cards on screen
listeners.CATCH_MORE({ { id = 2, qty = 1 }, { id = 4, qty = 1 } }, nil, { items = { [2] = 6, [4] = 1 } })
Run(1.0)
assert(b.name.text == "6x item2" and b.worth.text == "200c" and Card("icon4"), "the same kind goes up, a new one gets a card")
assert(Total() == "1600c", Total())

Run(2.2) -- past the hold: the icons fly, the cards fade
assert(not total.shown and b.body.alpha == 0, "cards and total gone")
assert(waits[1] == 1 and waits[2] == 0 and b.pic.x > 300 and b.pic.x < 700, "icon on the way to the list")
Run(1.0)
assert(waits[1] == 0 and waits[2] == 0 and waits[4] == 0, "landed: the list counts everything, once")
Run(FADE_AND_SPARKS); assert(not stage.shown, "everything landed: stage hidden")

-- a second catch while the first still shows: the first stays and slides up above the new one; a container has no value
listeners.CATCH({ { id = 1, qty = 1 } })
Run(0.5); listeners.CATCH({ { id = 3, qty = 1 } }); Run(0.5)
assert(Card("icon3").name.text == "item3" and Card("icon3").worth.text == "no price", "never opened: nothing known")
assert(Total() == "-" and Sum().x == PLACE[1] and Sum().y == PLACE[2], "a single kind: the total all the same, in the same place")
assert(#Sums() == 2 and Sums()[2].value.text == "-" and Sums()[2].y > Card("icon3").y and Sums()[2].y < Card("icon1").y, "the older one took its own total up with it")
Run(5); assert(not stage.shown)
listeners.CATCH({ { id = 21, qty = 1 } })
Run(0.5); listeners.CATCH({ { id = 22, qty = 1 } }); Run(0.8)
local older, newer = Card("icon21"), Card("icon22")
assert(older and newer and older.body.alpha == 1 and older.alpha > 0.7, "the first one stays when a second comes, a little fainter")
assert(older.alpha < newer.alpha, "the older one is the fainter")
assert(older.y > newer.y + 20, "and slides up above the new one")
Run(1.6) -- the first one has its time (2.8 s) and leaves; the second is still there and takes the place at the cast bar
assert(older.body.alpha < 1 and Card("icon22").body.alpha == 1, "each one ends on its own time")
Run(5); assert(not stage.shown)
-- too many at once: the oldest leaves early, the newer ones stay
for id = 31, 35 do listeners.CATCH({ { id = id, qty = 1 } }); Run(0.1) end
Run(0.4)
local first = Card("icon31")
assert(not first or first.body.alpha < 1, "the fifth catch pushes the oldest out")
assert(Card("icon32") and Card("icon32").body.alpha == 1 and Card("icon35"), "the others stand")
local top = Card("icon32").y
for id = 33, 35 do assert(Card("icon" .. id).y < top, "newest nearest the cast bar") end
Run(8); assert(not stage.shown, "all gone")

-- a fish that got away: its line right above the bar, the catches make room, it dives and is gone
listeners.CATCH({ { id = 21, qty = 1 } }); Run(0.5)
local before = Card("icon21").y
listeners.ESCAPE(); Run(0.8)
local lost = Card("Interface/Icons/INV_Misc_Fish_02")
assert(lost.name.text == "Got away" and lost.worth.text == "Skill too low" and lost.y > 126 and lost.y < Sum().y and Card("icon21").y > before, "under the catch")
Run(0.95); assert(lost.pic.y > lost.y and lost.body.alpha < 1, "it leaps")
Run(0.5); assert(lost.pic.y < lost.y, "and dives"); Run(0.4); assert(not lost.shown, "gone")
Run(3); assert(not stage.shown)
listeners.CAST_RESULT("early"); listeners.CAST_RESULT("cut"); listeners.CAST_RESULT("escape"); assert(not stage.shown, "no fish missed, or shown already")
listeners.CAST_RESULT("missed"); Run(0.5); assert(lost.shown and lost.name.text == "No catch" and lost.worth.text == "", "nothing on the hook")
Run(4); assert(not stage.shown)
ns.db.catchEffects = false; listeners.ESCAPE(); assert(not stage.shown, "switched off"); ns.db.catchEffects = true

-- more kinds than cards: the rest still counts in the total
local many = {}
for id = 10, 16 do many[#many + 1] = { id = id, qty = 1 } end
listeners.CATCH(many)
Run(1.5)
assert(Total() == "9100c" and Sum().text.text:find("+2 more", 1, true) and not Card("icon10") and not Card("icon11"), "the cheapest have no line")
Run(5); assert(not stage.shown)

-- the value decides how loud a line is, and how long it stays
listeners.CATCH({ { id = 2, qty = 1 } }); Run(1.0)
local cheap = Card("icon2").rays.alpha
Run(5); listeners.CATCH({ { id = 600, qty = 1 } }); Run(1.0)
local rich = Card("icon600")
assert(cheap == 0 and rich.rays.alpha == 1 and rich.rays.w > 60, "cheap: no rays; treasure: big ones")
Run(2.8); assert(rich.body.alpha == 1, "a treasure stays longer")
Run(5); assert(not stage.shown)
-- a catch, two containers right after each other, another catch: all of it on top of each other
listeners.CATCH({ { id = 2, qty = 3 } }); Run(0.6); listeners.CONTAINER_OPENED(21228, { { id = 5, qty = 4 } }); Run(0.5)
listeners.CONTAINER_OPENED(21228, { { id = 5, qty = 4 } }); Run(0.5); listeners.CATCH({ { id = 600, qty = 1 } }); assert(asked[1] == 1446 and not asked[2], "measured by the zone")
Run(1.0); assert(stage.shown); Run(10); assert(not stage.shown, "all of it ends")

-- a container shakes first, then its content shoots out of it
local function Box() local any; for _, fr in ipairs(made) do if fr.art then any = any or fr; if fr.shown then return fr end end end return any end
listeners.CONTAINER_OPENED(5000, { { id = 4, qty = 1 }, { id = 5, qty = 2 } })
Run(0.3); assert(not stage.shown, "not in fishing mode: no animation")
ns.mode.on = true
listeners.CONTAINER_OPENED(5000, { { id = 4, qty = 1 }, { id = 5, qty = 2 } }); assert(asked[2] == 5000, "measured by the container")
Run(0.25)
assert(Box().shown and Box().art.tex == "icon5000" and Card("icon4").alpha == 0, "shaking, nothing out yet")
Run(0.25); assert(Box().art.alpha < 1, "it goes off")
Run(0.8); assert(not Box().shown and Card("icon4").alpha == 1, "box gone, content there")
Run(6); assert(not stage.shown)
-- a second container opened right after the first: both shake and burst, the second does not cut the first off
listeners.CONTAINER_OPENED(5001, { { id = 4, qty = 1 } })
Run(0.2); listeners.CONTAINER_OPENED(5002, { { id = 5, qty = 1 } })
Run(0.2)
local shaking = 0
for _, fr in ipairs(made) do if fr.art and fr.shown then shaking = shaking + 1 end end
assert(shaking == 2, "two containers on screen at once: " .. shaking)
Run(1.0)
assert(Card("icon4") and Card("icon4").alpha > 0.7 and Card("icon5") and Card("icon5").alpha > 0.7, "both contents out")
assert(Card("icon4").y > Card("icon5").y, "the older one above")
Run(8); assert(not stage.shown)
-- an opened container stands exactly as high above the cast bar as a catch: same place for the lines, same for the total
listeners.CATCH({ { id = 2, qty = 1 } }); Run(1.0)
local catchY = Card("icon2").y
Run(5)
listeners.CONTAINER_OPENED(5003, { { id = 4, qty = 1 } }); Run(1.6)
assert(math.abs(Card("icon4").y - catchY) < 0.01, "opened: the same height as a catch: " .. Card("icon4").y - catchY)
-- the total line stands at the same height for a catch and for an opened container
listeners.CATCH({ { id = 1, qty = 1 }, { id = 2, qty = 2 } }); Run(1.0)
local function ShownSum() return Total() and Sum() end
local catchSum = ShownSum().y
Run(8)
listeners.CONTAINER_OPENED(5004, { { id = 4, qty = 1 }, { id = 5, qty = 2 } }); Run(1.6)
assert(ShownSum() and math.abs(ShownSum().y - catchSum) < 0.01, "total: the same height for catch and opening")
Run(8); assert(not stage.shown)

-- coins: a line of their own, alone or with the items of the same opening, whichever comes first
local COIN = "Interface/Icons/INV_Misc_Coin_01"
local function Boxes() local n = 0; for _, fr in ipairs(made) do if fr.art and fr.shown then n = n + 1 end end return n end
listeners.CONTAINER_COINS(5020, 345, {}); Run(0.2); assert(Boxes() == 1 and Card(COIN).alpha == 0, "it shakes")
Run(1.4); assert(Card(COIN).name.text == "Coins" and Card(COIN).worth.text == "345c" and Total() == "345c", "only coins: " .. Card(COIN).name.text .. " " .. Total())
Run(8); assert(not stage.shown)
for _, coinsFirst in ipairs({ true, false }) do
    local one = {}
    local function Coins() listeners.CONTAINER_COINS(5021, 50, one) end
    if coinsFirst then Coins(); Run(0.2) end
    listeners.CONTAINER_OPENED(5021, { { id = 4, qty = 1 } }, one)
    if not coinsFirst then Run(0.2); Coins() end
    Run(0.1); assert(Boxes() == 1, "one container")
    Run(1.5); assert(#Sums() == 1 and Card("icon4") and Card(COIN) and Total() == (tonumber((Card("icon4").worth.text:gsub("c", ""))) + 50) .. "c", "together: " .. Total())
    Run(8); assert(not stage.shown)
end

-- layout simulation: whatever follows what, all lines stand in ONE column (same left edge), none on top of another,
-- the total in its place; set FLIGHT_DUMP=1 to see the positions
local function Standing()
    local list = {}
    for _, fr in ipairs(made) do
        if fr.icon and fr.worth and fr.shown and fr.x and fr.body.alpha == 1 and fr.alpha > 0.4 then list[#list + 1] = fr end
    end
    table.sort(list, function(p, q) return p.y > q.y end)
    return list
end
local function Dump(what)
    if not os.getenv("FLIGHT_DUMP") then return end
    print("-- " .. what)
    for _, fr in ipairs(Standing()) do
        print(("  %-8s left %7.2f  y %7.2f  w %5.1f  alpha %.2f"):format(fr.icon.tex, fr.x - fr.w / 2, fr.y, fr.w, fr.alpha))
    end
end
local function CheckColumn(what, want, barX)
    local list = Standing()
    Dump(what)
    assert(#list == want, what .. ": " .. #list .. " lines standing, wanted " .. want)
    local left = list[1].x - list[1].w / 2
    for i, fr in ipairs(list) do
        assert(math.abs(fr.x - fr.w / 2 - left) < 0.5, what .. ": line " .. i .. " is off the common left edge")
        if i > 1 then assert(list[i - 1].y - fr.y >= 20 - 0.01, what .. ": lines " .. (i - 1) .. " and " .. i .. " overlap") end
    end
    assert(Total() and Sum().x == (barX or 500), what .. ": the total is off its place")
    return list
end
ns.mode.on = true
-- a catch, then a container opened under its eyes
listeners.CATCH({ { id = 1, qty = 1 }, { id = 2, qty = 3 } })
Run(0.6); listeners.CONTAINER_OPENED(5010, { { id = 4, qty = 2 }, { id = 5, qty = 1 } })
Run(1.6); local list = CheckColumn("catch, then a container", 4)
assert(list[1].alpha < list[#list].alpha, "the older catch is the fainter")
Run(8); assert(not stage.shown)
-- a container, then another, then a catch, each one right on the heels of the one before
listeners.CONTAINER_OPENED(5011, { { id = 4, qty = 1 } })
Run(0.3); listeners.CONTAINER_OPENED(5012, { { id = 5, qty = 1 }, { id = 2, qty = 4 } })
Run(0.3); listeners.CATCH({ { id = 600, qty = 1 } })
Run(1.4); CheckColumn("container, container, catch", 4)
Run(8); assert(not stage.shown)
-- a treasure and a cheap one
listeners.CATCH({ { id = 600, qty = 1 } })
Run(0.5); listeners.CATCH({ { id = 1, qty = 1 } })
Run(1.0); CheckColumn("treasure, then cheap", 2); assert(Total() == "-", "the total is that of the newest")
Run(2.0); CheckColumn("the cheap one gone, the treasure stays", 1); assert(Total() == "60000c", "its total again")
Run(8); assert(not stage.shown)
-- more catches than room: the oldest goes, the rest stay lined up
for id = 41, 46 do listeners.CATCH({ { id = id, qty = 1 } }); Run(0.1) end
Run(0.8); CheckColumn("six catches quickly", 4)
Run(8); assert(not stage.shown)
-- an older catch slides up smoothly when a newer one arrives: no frame moves it more than a part of the way
listeners.CATCH({ { id = 1, qty = 1 }, { id = 2, qty = 2 } }); Run(0.6)
local line = Card("icon1")
local from, prev, jump = line.y, line.y, 0
listeners.CATCH({ { id = 21, qty = 1 } })
for _ = 1, 24 do Run(0.05); jump = math.max(jump, math.abs(line.y - prev)); prev = line.y end
assert(line.y > from + 25, "the older catch made room: " .. (line.y - from))
assert(jump < 0.75 * (line.y - from), "it slid, it did not jump: " .. jump)
Run(8); assert(not stage.shown)
-- the cast bar moves while it all stands: the column follows
listeners.CATCH({ { id = 1, qty = 1 }, { id = 2, qty = 2 } }); Run(0.5)
listeners.CONTAINER_OPENED(5013, { { id = 4, qty = 1 } }); Run(1.2)
meter.GetCenter = function() return 300, 140 end
Run(0.5); CheckColumn("cast bar moved", 3, 300)
meter.GetCenter = function() return 500, 100 end
Run(8); assert(not stage.shown)
-- frame by frame: the total never leaves its place, counts up without going back and is there after 0.3 s
do
    local FrameStep = 1 / 60
    local function Go(seconds, each) for _ = 1, math.floor(seconds / FrameStep + 0.5) do now = now + FrameStep; Frame(); each() end end
    for _, case in ipairs({ { { id = 5, qty = 1 } }, { { id = 5, qty = 1 }, { id = 600, qty = 2 }, { id = 1, qty = 1 } }, { { id = 7, qty = 9 } } }) do
        local last, t, want = -1, 0, 0
        for _, item in ipairs(case) do want = want + ns.worth.Of(item.id) * item.qty end
        listeners.CATCH(case)
        Go(2.7, function()
            t = t + FrameStep
            local s, v = Sum(), tonumber((Total():gsub("c", "")))
            assert(s.x == PLACE[1] and s.y == PLACE[2] and s.alpha == 1, "in its place from the first frame")
            assert(v >= last, "counts up"); last = v
            if t > 0.32 then assert(v == want, "all of it after 0.3 s: " .. v .. " of " .. want) end
            assert((s.big.scale or 1) >= 1 and (t < 0.5 or s.big.scale == 1), "one jump")
        end)
        Run(6); assert(not stage.shown and not Total(), "gone with the last line")
    end
end
listeners.CATCH({ { id = 123, qty = 1 } }); Run(0.5); assert(Card("icon123").worth.text == "12300c")
listeners.CATCH_MORE({ { id = 4, qty = 1 } }); ns.worth.Of, KEEP = function() return 12345 end, ns.worth.Of
Run(8); listeners.CATCH({ { id = 9, qty = 1 } }); Run(0.5); assert(Card("icon9").worth.text == "12300c" and Total() == "12345c", "from a gold on: no copper in the line, all of it in the total")
ns.worth.Of = KEEP; Run(8)
-- every catch and every opened container has a total of its own, that of its lines and of nothing else, whatever comes in between
do
    local keepMode = ns.mode.on; ns.mode.on = true
    local function Check(what, want) -- want: the totals from the bottom up
        local got = {}
        for _, s in ipairs(Sums()) do got[#got + 1] = s.value.text end
        assert(table.concat(got, " ") == want, what .. ": " .. table.concat(got, " "))
        assert(Sum().x == PLACE[1] and Sum().y == PLACE[2], what .. ": the newest total is in its place")
        local lines, sums = {}, Sums()
        for _, fr in ipairs(made) do if fr.icon and fr.worth and fr.shown then lines[#lines + 1] = fr end end
        for i, s in ipairs(sums) do -- what stands between two totals belongs to the lower one
            local value = 0
            for _, l in ipairs(lines) do
                if l.y > s.y and (not sums[i + 1] or l.y < sums[i + 1].y) then value = value + (tonumber((l.worth.text:gsub("c", ""))) or 0) * (tonumber(l.name.text:match("^(%d+)x ")) or 1) end
            end
            assert(value .. "c" == s.value.text or value == 0 and s.value.text == "-", what .. ": the lines over it make " .. value .. ", it says " .. s.value.text)
        end
    end
    listeners.CATCH({ { id = 5, qty = 1 }, { id = 4, qty = 1 } }); Run(0.6); Check("a catch", "900c")
    listeners.CATCH_MORE({ { id = 2, qty = 1 } }); Run(0.6); Check("more of it", "1100c")
    listeners.CONTAINER_OPENED(3, { { id = 6, qty = 2 } }); Run(1.1); Check("a container opened", "1200c 1100c")
    listeners.CATCH_MORE({ { id = 9, qty = 1 } }); Run(0.2)
    listeners.CATCH({ { id = 7, qty = 1 } }); local y = Sum().y
    for _ = 1, 12 do now = now + 1 / 60; Frame() end
    Run(0.5); Check("and the next catch", "700c 900c 1200c 1100c")
    Run(8); assert(not stage.shown and #Sums() == 0, "all gone")
    ns.mode.on = keepMode
end
-- the display has the scale of the cast bar: smaller offsets, the same middle
do
    local keep = ns.CastScale
    ns.CastScale = function() return 0.5 end
    listeners.CATCH({ { id = 5, qty = 1 }, { id = 4, qty = 1 } }); Run(1.0)
    local up, low, total = Card("icon5"), Card("icon4"), Sum()
    assert(up.scale == 0.5 and up.x * 0.5 == 500 and total.x * 0.5 == 500, "in the middle of the cast bar")
    assert(math.abs((up.y - low.y) * 0.5 - 10.5) < 0.01 and math.abs(total.y * 0.5 - (100 + 26 + 18 + 5)) < 0.01, "half as high")
    ns.CastScale = keep; Run(8); assert(not stage.shown)
end
-- a more valuable kind out of the same window later: it takes the top, the others slide
do
    listeners.CATCH({ { id = 5, qty = 1 }, { id = 4, qty = 1 } }); Run(0.5)
    local five, four = Card("icon5"), Card("icon4")
    local y5, y4, prev = five.y, four.y, four.y
    listeners.CATCH_MORE({ { id = 600, qty = 1 }, { id = 2, qty = 1 } })
    for _ = 1, 40 do
        now = now + 1 / 60; Frame()
        assert(math.abs(four.y - prev) < 14, "slides: " .. four.y - prev); prev = four.y
    end
    assert(Card("icon600").y > five.y and five.y > four.y and four.y > Card("icon2").y and four.y > y4 + 20, "in the order of their value")
    Run(8); assert(not stage.shown)
end
-- a caught container shows what one gave on average; one sound per catch, by the worth of all of it, a container by what it gives on average
do
    local played = {}
    PlaySound = function(id) played[#played + 1] = id end
    perBox[3] = 7000
    listeners.CATCH({ { id = 3, qty = 2 } }); Run(0.5); assert(Card("icon3").worth.text == ns.Money(7000) and Total() == ns.Money(14000), "two of them: " .. tostring(Card("icon3").worth.text)); Run(8); assert(not stage.shown and table.concat(played) == "118238", "a container like a fish"); played = {}; perBox[3] = nil
    listeners.CATCH({ { id = 4, qty = 1 } }); Run(8); assert(#played == 0, "a common fish is silent")
    listeners.CATCH({ { id = 1, qty = 1 } }); Run(8); assert(#played == 0, "without a price: silent")
    listeners.CATCH({ { id = 5, qty = 1 }, { id = 600, qty = 1 }, { id = 60, qty = 1 } }); Run(8); assert(table.concat(played, ",") == "63971", "only the best: " .. table.concat(played, ","))
    played = {}; listeners.CATCH({ { id = 5, qty = 1 } }); Run(0.5); listeners.CATCH_MORE({ { id = 60, qty = 1 } }); Run(8); assert(table.concat(played, ",") == "31578,118238", "a better one joins: " .. table.concat(played, ","))
    played = {}; listeners.CATCH({ { id = 4, qty = 1 }, { id = 2, qty = 1 } }); Run(8); assert(table.concat(played, ",") == "31578", "none of its lines, but all of it: " .. table.concat(played, ","))
    played = {}; listeners.CATCH({ { id = 4, qty = 1 } }); Run(0.5); listeners.CATCH_MORE({ { id = 4, qty = 1 } }); Run(8); assert(table.concat(played, ",") == "31578", "more of the same joins")
    played = {}; listeners.CONTAINER_OPENED(5000, { { id = 4, qty = 1 }, { id = 2, qty = 1 } }); Run(9); assert(table.concat(played, ",") == "31578", "out of a container: all of it too")
    played = {}; local one = {}; listeners.CONTAINER_OPENED(5000, { { id = 4, qty = 1 } }, one); Run(0.2); listeners.CONTAINER_COINS(5000, 200, one); Run(9); assert(table.concat(played, ",") == "31578", "with its coins, one sound: " .. table.concat(played, ","))
    played = {}; ns.db.catchSound = false; listeners.CATCH({ { id = 600, qty = 1 } }); Run(8); assert(#played == 0 and not stage.shown, "switched off"); ns.db.catchSound = nil; PlaySound = nil
end
ns.mode.on = nil

-- no window to land in: the icon fades, no error
panelOpen = false
listeners.CATCH({ { id = 1, qty = 1 } })
Run(5); assert(not stage.shown, "faded away")

-- option off
ns.db.catchEffects = false
listeners.CATCH({ { id = 1, qty = 1 } }); assert(not stage.shown, "setting off: nothing")
listeners.SKILL_UP(); assert(not stage.shown, "setting off: no light")
ns.db.catchEffects = true

-- skill-up: lap around the bar, flight, glow on the skill bar
panelOpen = true
listeners.SKILL_UP(); assert(stage.shown)
Frame()
now = now + 0.5; Frame()
now = now + 0.9; Frame() -- 1.4 s: flying, light not landed yet
assert(stage.shown)
now = now + 0.5; Frame() -- 1.9 s: landed (lap 1.1 + flight 0.8)
Run(0.3); assert(stage.shown, "sparks of the burst are still flying")
Run(1.5); assert(not stage.shown, "light and sparks done")

-- skill-up without a skill bar: fades out
panelOpen = false
listeners.SKILL_UP()
Run(1.1 + 0.5)
local atMiddle = false
for _, t in ipairs(TEXS) do if t.shown and t.x == 500 and t.y == 100 then atMiddle = true end end
assert(atMiddle, "no skill bar: the light ends in the middle of the cast bar, not in the corner")
Run(2.0 + FADE_AND_SPARKS)
assert(not stage.shown, "light faded without a target")

-- a hidden cast bar has no usable position: no lap, no error, nothing left behind
panelOpen = true; meter.shown = false
listeners.SKILL_UP(); Run(3); assert(not stage.shown, "hidden cast bar: the light still ends")
meter.shown = true

ns.parts = { Star = function(t, on) t.lit = on end }
-- collector card: waits for the catch line, flips, leaves; the next waits its turn
local bronze = { key = "bronze", name = "Bronze", color = { 0.8, 0.5, 0.25 } }
local gold = { key = "gold", name = "Gold", color = { 1, 0.82, 0.1 } }
local first = #made + 1
ns.RevealCard(7, bronze, 1)
ns.RevealCard(8, gold, 1000)
assert(stage.shown, "stage running")
Run(0.3)
local card = made[first]
assert(card.name and not card.shown, "card made, waits for the catch line")
Run(0.2 + 0.45 + 0.45 + 0.4)
assert(card.shown and card.name.text == "item7" and card.count.text == "NEW CARD" and card.banner.text == "FIRST CATCH!", "first card face up")
assert(card.icon.shown and not card.mark.shown, "front shown after the flip")
Run(2.6 + 0.6)
assert(card.name.text == "item8" and card.banner.text == "GOLD CARD" and card.count.text == "1000 caught", "second card next")
assert(card.mark.shown and not card.icon.shown, "it starts face down")
Run(1.5); assert(card.icon.shown, "flipped")
Run(4 + 0.6 + FADE_AND_SPARKS)
assert(not card.shown and not stage.shown, "gone, then all done")
-- an error drops the cards and stops the stage
local said; ns.Print = function(m) said = m end
ns.ItemName = function() error("boom") end
ns.RevealCard(7, bronze, 1); ns.RevealCard(8, gold, 1000)
Run(1)
assert(said and said:find("boom") and not stage.shown and not card.shown, "error reported, everything dropped")
local late = false
ns.ItemName = function(id) if id ~= 7 or late then return "item" .. id end end
ns.RevealCard(7, bronze, 1)
Run(0.5 + 0.45 + 0.4) -- just before the flip
assert(card.mark.shown and card.name.text == "A new fish", "face down, no name yet")
now = now + 0.4; Frame() -- one slow frame jumps over the whole second half of the flip
assert(card.icon.shown and not card.mark.shown and card.bannerF.shown, "turned over all the same")
late = true; Run(0.1)
assert(card.name.text == "item7", "the name once the game has it")
Run(8); assert(not stage.shown, "works again after an error")
-- the arcanite card: longer charge, a wash over the screen at the flip, then all gone
local arcanite = { key = "arcanite", name = "Arcanite", color = { 0.45, 0.85, 1 } }
local played = {}
PlaySound = function(id) played[#played + 1] = id end
ns.RevealCard(9, arcanite, 5000)
Run(0.5 + 0.45 + 1.8 + 0.34 + 0.1)
assert(card.banner.text == "ARCANITE CARD" and card.icon.shown, "arcanite card face up after its longer charge")
assert(card.screen.alpha and card.screen.alpha > 0, "the wash over the screen at the flip")
Run(8.5 + 0.6 + FADE_AND_SPARKS)
assert(not card.shown and not stage.shown, "arcanite card gone, all done")
assert(table.concat(played, ",") == "83681,54126,74437,63971,50111,54127,146819,325763,8454", "layered sounds: " .. table.concat(played, ","))
-- the other metals run too
for _, key in ipairs({ "silver", "mithril", "thorium" }) do ns.RevealCard(9, { key = key, name = key, color = { 1, 1, 1 } }, 100) end
Run(45); assert(card.banner.text == "THORIUM CARD" and not stage.shown, "all three went by")
played = {}; ns.RevealStar(9, arcanite, 1, 7500); Run(8); assert(not stage.shown and table.concat(played, ",") == "83681,43502,118238", "a star of the highest: not its whole show again: " .. table.concat(played, ","))
-- a new star: the card comes again with those it had, the new one strikes it, the next card waits
played = {}
ns.RevealStar(9, bronze, 2, 50); ns.RevealCard(7, bronze, 1)
Run(0.5 + 0.45 + 0.45 + 0.34 + 0.2); assert(card.banner.text == "NEW STAR" and card.count.text == "50 caught" and card.name.text == "item9", "the card")
assert(card.stars[1].lit and not card.stars[2].lit and not card.stars[3].lit and not card.newStar.shown, "the one it had")
Run(0.5); assert(card.newStar.shown and not card.stars[2].lit, "it comes")
Run(0.3); assert(card.stars[2].lit and not card.stars[3].lit and table.concat(played, ",") == "44294,54125,44295", "it struck: " .. table.concat(played, ","))
Run(1.0); assert(not card.newStar.shown and not card.starGlow.shown and card.stars[2].lit, "it stays on the card")
Run(2.5); assert(card.name.text == "item7" and not card.stars[1].lit, "the next card, without stars"); Run(8); assert(not stage.shown, "all done")
ns.RevealCard(77, { key = "silver", name = "Silver", color = { 1, 1, 1 } }, 2); Run(0.5 + 0.45 + 0.45 + 0.34 + 1); assert(card.name.shown and card.name.text == "item77" and not card.stars[1].shown, "a rare fish: no stars"); Run(8)
ns.RevealCard(7, bronze, 1); Run(0.5 + 0.45 + 0.45 + 0.34 + 1); assert(card.name.text == "item7" and card.stars[1].shown, "the others have them"); Run(8)
-- the sound of the reveal can be switched off
ns.db.cardSound = false
played = {}
ns.RevealCard(9, arcanite, 5000)
Run(0.5 + 0.45 + 1.8 + 0.34 + 8.5 + 0.6 + 6 + FADE_AND_SPARKS)
assert(#played == 0, "cardSound off: silent")
ns.db.cardSound = nil
PlaySound = nil
print("flight tests ok")
