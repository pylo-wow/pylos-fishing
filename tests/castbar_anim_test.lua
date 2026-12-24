-- Offline simulation of everything that moves in the cast window (Meter.lua), 60 pictures a second. It goes through every
-- course of events, cut off and in quick succession too, and fails when something jumps. CAST_DUMP=1 prints what it finds.
local dir = arg[1]
local dump = os.getenv("CAST_DUMP")
local now, auras, casting = 100, {}, nil
GetTime = function() return now end
local fight = false
InCombatLockdown = function() return fight end

-- regions that know their place, size, alpha and color
local Region
local methods = {
    SetTexture = function(s, v) s.tex = v end, GetTexture = function(s) return s.tex end,
    SetColorTexture = function(s, r, g, b, a) s.color = { r, g, b, a or 1 } end,
    SetVertexColor = function(s, r, g, b, a) s.vertex = { r, g, b, a or 1 } end,
    SetAlpha = function(s, a) assert(a >= 0 and a <= 1, "alpha " .. a) s.alpha = a end, GetAlpha = function(s) return s.alpha end,
    SetWidth = function(s, w) assert(w == w and w >= 0) s.w = w end, SetHeight = function(s, h) s.h = h end,
    SetSize = function(s, w, h) assert(w == w and w > 0 and h > 0, "size " .. tostring(w)) s.w, s.h = w, h end,
    GetWidth = function(s) return s.w end, GetHeight = function(s) return s.h end,
    SetText = function(s, t) s.text = t end, GetText = function(s) return s.text end,
    GetStringWidth = function(s) return #(s.text or "") * 6 end,
    ClearAllPoints = function(s) s.points = {} end,
    SetPoint = function(s, p, a, b, c, d) -- (point, x, y) or (point, frame, x, y) or (point, frame, point, x, y)
        if type(a) == "number" then a, b, c, d = s.parent, p, a, b
        elseif type(b) ~= "string" then b, c, d = p, b, c end
        for i = #s.points, 1, -1 do if s.points[i][1] == p then table.remove(s.points, i) end end
        s.points[#s.points + 1] = { p, a or s.parent, b or p, c or 0, d or 0 }
    end,
    Show = function(s) local was = s.shown; s.shown = true; if not was and s.OnShow then s:OnShow() end end,
    Hide = function(s) local was = s.shown; s.shown = false; if was and s.OnHide then s:OnHide() end end,
    SetShown = function(s, on) if on then s:Show() else s:Hide() end end,
    IsShown = function(s) return s.shown end,
    SetScript = function(s, ev, fn) s[ev] = fn end, HookScript = function() end,
    GetFrameLevel = function() return 5 end, GetScale = function() return 1 end, GetEffectiveScale = function() return 1 end,
    GetLeft = function() return 400 end, GetTop = function() return 300 end,
    GetCenter = function(s) -- only what Origin asks for: the icons under the window
        local p = s.points[1]
        return 400 + 224 + (p and p[4] or 0) - s.w / 2, 300 - 92 + (p and p[5] or 0) - s.h / 2
    end,
    CreateTexture = function(s) return Region(s, true) end, CreateFontString = function(s) return Region(s, true) end,
}
function Region(parent, shown)
    return setmetatable({ parent = parent, shown = shown, alpha = 1, w = 10, h = 10, points = {} }, { __index = function(_, k)
        if methods[k] then return methods[k] end
        if type(k) == "string" and k:find("^%u") and not k:find("^On") then return function() end end
    end })
end
local updaters = {}
CreateFrame = function(_, name, parent)
    local f = Region(parent, true)
    if not parent then updaters[#updaters + 1] = f end
    return f
end
UIParent = Region(nil, true)
hooksecurefunc = function() end
C_Timer = { After = function() end }
UnitCastingInfo = function() if casting then return casting.name, nil, casting.icon, casting.s * 1000, casting.e * 1000 end end
UnitChannelInfo = function() end
C_UnitAuras = { GetPlayerAuraBySpellID = function(id) return auras[id] end }
C_MountJournal = { GetMountFromSpell = function(spell) return spell == 1234 and 5 or nil end }

local handlers, listens, step = {}, {}, {}
local supply = { Plan = function() return { noLure = "none needed here", noFood = "none needed here" } end, FoodOn = function() return auras[1249521] ~= nil end,
    RefreshLure = function() end, Eating = function() end, WaterWalk = function() end,
    FoodTimer = function() local a = auras[1249521]; if a then return a.expirationTime - now, 12 end end }
local ns = { boxes = {}, supply = supply, Root = function() return UIParent end, PosField = function(f) return f end, WindowScale = function() return 1 end,
    MAIN_HAND = 16, OFF_HAND = 17, IsHidden = function() end, D = function() end, mode = { on = true }, db = { castTimer = true }, char = {},
    NoneMark = function(p) return Region(p, false) end, ApplyPanelStyle = function() end, line = { FIRST = 3 },
    rod = { Held = function() return true end }, skill = { Odds = function() return 1 end }, Whereabouts = function() return 1 end,
    Print = error, keys = { Names = function() return "F" end, Refresh = function() end }, Fire = function() end,
    steps = { After = function() return step.after, step.afterID end }, ItemIcon = function(id) return "icon" .. id end, ItemName = function(id) return "Item" .. id end,
    ItemCount = function() return 1 end, Duration = function(s) return math.floor(s) .. "s" end }
ns.On = function(ev, fn) handlers[ev] = handlers[ev] or {}; table.insert(handlers[ev], fn) end
ns.Listen = function(ev, fn) listens[ev] = fn end
ns.WhenMode = function(fn) ns.modeCb = fn end
local function fire(ev, ...) for _, fn in ipairs(handlers[ev] or {}) do fn(...) end end
for _, file in ipairs({ "Data", "Locale", "Motion", "Meter" }) do
    local chunk = loadfile(dir .. "/" .. file .. ".lua")
    if chunk then chunk("PylosFishing", ns) end
end

-- the window's own parts, by the names they have in Meter.lua
local seen, up = {}, {}
local function Collect(fn)
    if seen[fn] then return end
    seen[fn] = true
    for i = 1, 200 do
        local name, v = debug.getupvalue(fn, i)
        if not name then break end
        if type(v) == "function" and debug.getinfo(v, "S").source:find("Meter") then Collect(v) end
        up[name] = up[name] or { fn, i }
    end
end
for _, f in ipairs(updaters) do if f.OnUpdate then Collect(f.OnUpdate) end end
for _, fn in pairs(ns.castBar) do if type(fn) == "function" then Collect(fn) end end
local function Part(name) if up[name] then return (select(2, debug.getupvalue(up[name][1], up[name][2]))) end end

-- one picture of the window
local function Look()
    local fill, bar, frame = Part("fill"), Part("bar"), Part("frame")
    local pic = { shown = frame.shown, alpha = frame.shown and frame.alpha or 0, w = fill.w, color = fill.color or { 0, 0, 0 },
        x = bar.points[1][4], tex = Part("icon").tex, title = Part("title").text, titleAlpha = Part("title").alpha,
        status = Part("statusText").text, statusAlpha = Part("statusText").alpha, buffs = {},
        shade = Part("icon").vertex and Part("icon").vertex[1] or 1, size = Part("icon").w, edge = (Part("iconEdge").color or { 0 })[1], span = Part("recast").shown and Part("recast").alpha or 0,
        ghosts = {}, spark = Part("spark").alpha, turn = Part("turnRing").alpha }
    for _, g in ipairs({ Part("ghost"), Part("ghost2") }) do
        if g.shown then pic.ghosts[#pic.ghosts + 1] = { tex = g.tex, x = g.points[1][4], y = g.points[1][5], w = g.w, alpha = g.alpha } end
    end
    for _, b in ipairs(Part("buffIcons")) do
        if b.icon.shown and b.icon.tex then pic.buffs[b.icon.tex] = { x = b.icon.points[1][4], alpha = b.icon.alpha } end
    end
    return pic
end
local worst = {}
local found = 0
local function Note(what, kind, size, limit)
    if size <= limit then return end
    found = found + 1
    local key = what .. ": " .. kind
    worst[key] = math.max(worst[key] or 0, size)
end
local last
local real = pcall
local function Picture(what)
    pcall = function(f, ...) return true, f(...) end -- an error in the drawing fails the test
    now = now + 1 / 60
    for _, f in ipairs(updaters) do if f.OnUpdate then f.OnUpdate(f, 1 / 60) end end
    pcall = real
    local p = Look()
    if last then
        Note(what, "window comes or goes at once", math.abs(p.alpha - last.alpha), 0.35)
        if p.shown and last.shown and p.alpha > 0.3 then
            Note(what, "bar jumps (px)", math.abs(p.w - last.w), 40)
            local c = 0
            for i = 1, 3 do c = math.max(c, math.abs(p.color[i] - last.color[i])) end
            Note(what, "color jumps", c, 0.3)
            Note(what, "bar's place jumps (px)", math.abs(p.x - last.x), 3)
            if p.title ~= last.title then Note(what, "title swapped hard", p.titleAlpha, 0.6) end
            if p.status ~= last.status then Note(what, "line swapped hard", p.statusAlpha, 0.6) end
            local function Ghost(pic, tex, by) -- the one of that icon, nearest to `by`
                local best, near
                for _, g in ipairs(pic.ghosts) do
                    local d = g.tex == tex and (by and math.max(math.abs(g.x - by.x), math.abs(g.y - by.y)) or -g.w)
                    if d and (not near or d < near) then best, near = g, d end
                end
                return best
            end
            local under = Ghost(last, p.tex) -- the flying icon covers the big one when it takes its place
            if p.tex ~= last.tex then Note(what, "big icon swapped hard", under and 36 - under.w or 36, 6)
            elseif not (under and under.w > 30) then Note(what, "big icon's light jumps", math.abs(p.shade - last.shade), 0.15) end
            Note(what, "big icon's size jumps", math.abs(p.size - last.size), 3)
            for _, g in ipairs(last.ghosts) do
                local n = Ghost(p, g.tex, g)
                if not n and p.tex ~= g.tex then Note(what, "flying icon gone at once", g.alpha, 0.35) end
                if n and g.alpha > 0.35 then Note(what, "flying icon jumps (px)", math.max(math.abs(n.x - g.x), math.abs(n.y - g.y)), 45) end
            end
            for _, part in ipairs({ "edge", "span", "spark", "turn" }) do Note(what, part .. " jumps", math.abs(p[part] - last[part]), 0.2) end
            for tex, b in pairs(p.buffs) do
                local o = last.buffs[tex]
                if o then
                    Note(what, "buff icon jumps (px)", math.abs(b.x - o.x), 12)
                    Note(what, "buff icon blinks", math.abs(b.alpha - o.alpha), 0.35)
                else Note(what, "buff icon there at once", b.alpha, 0.5) end
            end
            for tex, o in pairs(last.buffs) do if not p.buffs[tex] then Note(what, "buff icon gone at once", o.alpha, 0.35) end end
        end
    end
    last = p
    return p
end
local function Run(seconds, what, each)
    for _ = 1, math.floor(seconds * 60 + 0.5) do local p = Picture(what); if each then each(p) end end
end

local record
local function LineOut() record = { start = now, duration = 30 }; listens.LINE_OUT(record) end
local function Result(result) record.result, record.seconds = result, now - record.start; listens.CAST_RESULT(result, record.seconds, nil, record) end
local function Cast(name, spell, length) casting = { name = name, icon = "mounticon", s = now, e = now + length }; fire("UNIT_SPELLCAST_START", "player", "g", spell) end
local function End(kind, spell) casting = nil; fire("UNIT_SPELLCAST_" .. kind, "player", "g", spell) end
local LURE, MOUNT = 8087, 1234

ns.castBar.Build(); Run(0.1, "start")
ns.castBar.Apply(); Run(1, "window opens")
LineOut(); Run(5, "cast"); Result("catch"); Run(1, "catch"); LineOut(); Run(1, "cast after a catch"); Result("cut"); Run(6, "cast cut off")
for _, result in ipairs({ "missed", "escape", "early" }) do LineOut(); Run(4, "cast"); Result(result); Run(5, result) end
LineOut(); Run(1, "recast"); Result("early"); LineOut(); Run(0.1, "recast"); Result("early"); LineOut(); Run(0.05, "recast"); LineOut(); Run(2, "recast three times at once")
Result("catch"); Run(5, "catch")
Cast("Bauble", LURE, 5); Run(5, "lure"); End("SUCCEEDED", LURE); Run(3, "lure done")
do -- a cut off cast stays where it was cut off
    Cast("Bauble", LURE, 5); Run(1, "lure"); End("INTERRUPTED", LURE); local w = Part("fill").w
    Run(1, "lure cut off"); Note("lure cut off", "bar runs on (px)", Part("fill").w - w, 6); Run(2, "lure cut off")
end
Cast("Bauble", LURE, 5); Run(0.2, "lure"); End("INTERRUPTED", LURE); LineOut(); Run(1, "lure cut off by a cast"); Result("cut"); Run(5, "cast cut off")
-- it runs evenly: every picture moves it on
do
    Cast("Horse", MOUNT, 1.5); Run(0.3, "mount")
    local w = Part("fill").w
    Run(1.1, "mount", function(p) assert(p.w > w + 1 and p.w < w + 2.6, "even: " .. p.w - w); w = p.w end)
    Run(0.1, "mount")
end
End("SUCCEEDED", MOUNT); Run(3, "mounted")
Cast("Horse", MOUNT, 1.5); Run(0.3, "mount"); End("INTERRUPTED", MOUNT); Cast("Horse", MOUNT, 1.5); Run(0.3, "mount again at once"); End("INTERRUPTED", MOUNT); Run(3, "mount cut off")
auras[1127] = { expirationTime = now + 27, duration = 27 }; fire("UNIT_AURA", "player"); Run(4, "meal")
auras[1127] = nil; fire("UNIT_AURA", "player"); Run(4, "meal cut off")
auras[1127] = { expirationTime = now + 27, duration = 27 }; fire("UNIT_AURA", "player"); Run(10, "meal")
auras[1249521] = { expirationTime = now + 900 }; fire("UNIT_AURA", "player"); Run(2, "meal: buff there")
-- the big icon: something due under the window flies in; it changes its mind on the way
local plan = { lure = 5, food = 6 }
supply.Plan = function() return plan end; auras[1249521] = nil; Run(1, "lure and meal missing")
ns.steps.step, ns.steps.item = "lure", 5; Run(0.1, "lure flies in"); ns.steps.step, ns.steps.item = "food", 6; Run(0.1, "meal instead"); ns.steps.step, ns.steps.item = "walk", 9; Run(0.05, "draught instead"); ns.steps.step = nil; Run(1, "back to a cast")
local lureEnds; supply.RefreshLure = function() supply.lureSeconds = lureEnds and lureEnds - now or nil end
lureEnds, supply.lureID = now + 32, 5; Run(8.3, "lure runs low"); lureEnds = now + 600; Run(2, "a new lure on it")
auras[1249521] = { expirationTime = now + 900 }; supply.foodID = 6; Run(1, "meal buff on"); lureEnds = nil; plan.noLure = "none needed here"; Run(1, "lure off")
-- closed and opened again at once, and a fight in the middle of it
ns.mode.on = false; ns.modeCb(); Run(0.05, "mode off"); ns.mode.on = true; ns.modeCb(); Run(1, "mode on again at once")
ns.mode.on = false; ns.modeCb(); Run(1, "mode off")
assert(not Part("frame").shown, "closed")
ns.mode.on = true; ns.modeCb(); Run(0.05, "mode on"); fire("PLAYER_REGEN_DISABLED"); assert(not Part("frame").shown, "a fight: gone at once, before the buttons are locked"); last = nil
fight = true; Run(1, "fight"); assert(not Part("frame").shown); fight = false; fire("PLAYER_REGEN_ENABLED"); Run(1, "after the fight"); assert(Part("frame").shown and Part("frame").alpha == 1)

-- the same mount pressed again while it is being cast: the second one fails, the first goes on; one whose end is never told goes by itself
do
    Cast("Horse", MOUNT, 1.5); Run(0.5, "mount pressed twice"); fire("UNIT_SPELLCAST_FAILED", "player", "other", MOUNT); Run(0.1, "mount pressed twice")
    assert(Part("title").text == "Horse" and Part("want").outcome == nil, "goes on")
    casting = nil; Run(3, "mount without an end"); assert(Part("act") == nil and Part("title").text == "Ready", "not for ever")
end
-- the same kind of event always looks the same: what works turns green with a sheen, what does not stops red and shakes
do
    local function Outcome(what, begin, finish, good)
        begin(); Run(0.9, what); local w = Part("fill").w
        assert(Part("want").outcome == nil and Part("spark").alpha > 0, what .. ": runs with a light at its edge")
        finish(); Run(0.22, what)
        assert((Part("sheenAt") ~= nil) == good and (Part("shakeAt") ~= nil) == not good, what .. ": sheen or shake")
        Run(0.6, what); local c = Part("fill").color
        assert(good and c[2] == 0.9 or not good and c[1] == 0.9, what .. ": color")
        assert(good or math.abs(Part("fill").w - w) < 4, what .. ": stays where it stopped"); assert(Part("spark").alpha == 0 and Part("bar").points[1][4] == 51)
        Run(5, what); assert(Part("fill").w == 1 and Part("title").text == "Ready", what .. ": idle again")
    end
    local buff, food = auras[1249521], auras[1127]; auras[1249521], auras[1127] = nil, nil
    local function Meal() auras[1127] = { expirationTime = now + 27, duration = 27 }; fire("UNIT_AURA", "player") end
    Outcome("catch", LineOut, function() Result("catch") end, true)
    for _, r in ipairs({ "missed", "escape", "early", "cut" }) do Outcome(r, LineOut, function() Result(r) end, false) end
    local played = {}; PlaySound = function(id) played[#played + 1] = id end
    Outcome("lure on", function() Cast("Bauble", LURE, 1) end, function() End("SUCCEEDED", LURE) end, true)
    Outcome("lure cut", function() Cast("Bauble", LURE, 5) end, function() End("INTERRUPTED", LURE) end, false)
    Outcome("mounted", function() Cast("Horse", MOUNT, 1) end, function() End("SUCCEEDED", MOUNT) end, true)
    Outcome("mount cut", function() Cast("Horse", MOUNT, 1.5) end, function() End("INTERRUPTED", MOUNT) end, false)
    Outcome("meal cut", Meal, function() auras[1127] = nil; fire("UNIT_AURA", "player") end, false)
    Outcome("meal", Meal, function() auras[1249521] = { expirationTime = now + 900 }; auras[1127] = nil; fire("UNIT_AURA", "player") end, true)
    PlaySound = nil; assert(table.concat(played, " ") == "73919 73919", "one sound when the lure is on, one when the buff is there; none for a mount or what is cut off")
    C_Timer.After = function() end
end
-- cast again in the yellow start, the new line a few pictures later: nothing red, no shake
for _, pictures in ipairs({ 1, 3, 6 }) do
    LineOut(); Run(1, "cast"); Result("early")
    local function Calm(p) assert(not Part("shakeAt") and p.title ~= "Too early" and p.color[1] >= p.color[2] * 0.5 and not (p.color[1] > 0.85 and p.color[2] < 0.5), "no failure shown") end
    Run(pictures / 60, "cast again", Calm); LineOut(); Run(1, "cast again", Calm)
    Result("catch"); Run(0.05, "catch"); LineOut(); Run(0.2, "cast right after a catch"); assert(not Part("sheenAt"), "the sheen does not run over the new cast")
    Result("cut"); Run(5, "cast cut off")
end
-- opened and closed before the first picture: gone, not there unseen with buttons that can be clicked
ns.mode.on = false; ns.modeCb(); Run(0.5, "mode off"); ns.mode.on = true; ns.modeCb(); ns.mode.on = false; ns.modeCb(); Run(0.3, "on and off at once")
assert(not Part("frame").shown, "closed"); ns.mode.on = true; ns.modeCb(); Run(0.5, "mode on")
-- the catch and the next cast in the same moment: the catch never shows
LineOut(); Run(4, "cast"); Result("catch"); LineOut(); Run(0.3, "cast in the same moment"); assert(not Part("sheenAt") and Part("want").outcome == nil); Result("cut"); Run(5, "cast cut off")
-- immersion mode dims it: opening and closing go up to that and no further
local veil = ns.castBar.veil; veil:SetAlpha(0.35); last = nil
ns.mode.on = false; ns.modeCb(); Run(1, "dimmed"); ns.mode.on = true; ns.modeCb(); Run(1, "dimmed", function(p) assert(p.alpha <= 0.35 + 1e-9) end); assert(veil:GetAlpha() == 0.35); veil:SetAlpha(1); last = nil
-- everything at once, in no order: nothing may jump whatever comes after what
do
    math.randomseed(7)
    local acts = {
        function() LineOut() end, function() if record and not record.result then Result(({ "catch", "missed", "escape", "early", "cut" })[math.random(5)]) end end,
        function() if not record or record.result then Cast("Bauble", LURE, 5) end end, function() End("INTERRUPTED", LURE) end, function() End("SUCCEEDED", LURE) end,
        function() Cast("Horse", MOUNT, 1.5) end, function() End("INTERRUPTED", MOUNT) end, function() End("SUCCEEDED", MOUNT) end,
        function() ns.steps.step, ns.steps.item = ({ "lure", "food", "walk", "cast" })[math.random(4)], math.random(5, 9); if ns.steps.step == "cast" then ns.steps.step, ns.steps.item = nil, nil end end,
        function() auras[1127] = not auras[1127] and { expirationTime = now + 27, duration = 27 } or nil; fire("UNIT_AURA", "player") end,
        function() auras[1249521] = not auras[1249521] and { expirationTime = now + 900 } or nil; fire("UNIT_AURA", "player") end,
        function() lureEnds = not lureEnds and now + 31 or nil end,
        function() plan.noLure = not plan.noLure and "none needed here" or nil end,
        function() ns.mode.on = not ns.mode.on; ns.modeCb() end,
    }
    for _ = 1, 3000 do acts[math.random(#acts)](); Run(math.random() ^ 3 * 1.2, "anything after anything"); assert(Part("frame").shown == ns.mode.on or Part("closing"), "up or gone") end
end

local list = {}
for key, size in pairs(worst) do list[#list + 1] = ("  %-55s %.2f"):format(key, size) end
table.sort(list)
if dump then print(table.concat(list, "\n")) end
assert(found == 0, #list .. " kinds of jumps:\n" .. table.concat(list, "\n"))
print("cast window animation ok")
