-- Offline simulation of everything that moves in the cast window (Meter.lua), 60 pictures a second. It goes through every
-- course of events, cut off and in quick succession too, and fails when something jumps. CAST_DUMP=1 prints what it finds.
local dir = arg[1]
local dump = os.getenv("CAST_DUMP")
local LOOK = arg[2] or "window" -- the next runs, at the end of this file, are with the arcs in three styles (arg[3])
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
    -- as in the game: the same font object again does not undo SetFont
    GetFont = function(s) return "font", s.size or 10, s.flags or "" end, SetFont = function(s, _, size, flags) s.size, s.flags = size, flags end,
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
local ns = { boxes = {}, supply = supply, Root = function() return UIParent end, PosField = function(f) return f end, CastScale = function() return 1 end,
    MAIN_HAND = 16, OFF_HAND = 17, IsHidden = function() end, D = function() end, mode = { on = true }, db = { castTimer = true, castLook = LOOK, arcStyle = arg[3] }, char = {},
    NoneMark = function(p) return Region(p, false) end, ApplyPanelStyle = function() end, line = { FIRST = 3 },
    rod = { Held = function() return true end }, skill = { Odds = function() return 1 end }, Whereabouts = function() return 1 end,
    Print = error, keys = { Names = function() return "F" end, Refresh = function() end, Hover = function(on) HOVER = on end }, Fire = function() end,
    steps = { After = function() return step.after, step.afterID end }, ItemIcon = function(id) return "icon" .. id end, ItemName = function(id) return "Item" .. id end,
    ItemCount = function() return 1 end, Duration = function(s) return math.floor(s) .. "s" end }
ns.On = function(ev, fn) handlers[ev] = handlers[ev] or {}; table.insert(handlers[ev], fn) end
ns.Listen = function(ev, fn) listens[ev] = fn end
ns.WhenMode = function(fn) ns.modeCb = fn end
local function fire(ev, ...) for _, fn in ipairs(handlers[ev] or {}) do fn(...) end end
for _, file in ipairs({ "Data", "Locale", "Motion", "BarColors", "Arc", "MeterArcs", "Meter" }) do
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
for _, module in ipairs({ ns.castBar, ns.arcLook }) do
    for _, fn in pairs(module) do if type(fn) == "function" then Collect(fn) end end
end
local function Part(name) if up[name] then return (select(2, debug.getupvalue(up[name][1], up[name][2]))) end end

-- the bar, or the arc in its place, as it is drawn
local function Bar()
    if LOOK == "arcs" then
        local a = Part("arcs").cast
        return { w = math.max(1, a.fill * 163), x = 51 + a.f.points[1][4], color = { unpack(a.color) }, spark = a.edge.alpha }
    end
    local fill = Part("fill")
    return { w = fill.w, x = Part("bar").points[1][4], color = fill.color or { 0, 0, 0 }, spark = Part("spark").alpha }
end

local BarOf = Bar

-- one picture of the window
local function Look()
    local bar, frame = Bar(), Part("frame")
    local pic = { shown = frame.shown, alpha = frame.shown and frame.alpha or 0, w = bar.w, color = bar.color,
        x = bar.x, tex = Part("icon").tex, title = Part("title").text, titleAlpha = Part("title").alpha,
        status = Part("statusText").text, statusAlpha = Part("statusText").alpha, buffs = {},
        shade = Part("icon").vertex and Part("icon").vertex[1] or 1, size = Part("icon").w, full = Part("home").size, edge = (Part("iconEdge").color or { 0 })[1], span = Part("recast").shown and Part("recast").alpha or 0,
        ghosts = {}, spark = bar.spark, turn = Part("turnRing").alpha }
    for _, g in ipairs({ Part("ghost"), Part("ghost2") }) do
        if g.shown then pic.ghosts[#pic.ghosts + 1] = { tex = g.tex, x = g.points[1][4], y = g.points[1][5], w = g.w, alpha = g.alpha } end
    end
    if LOOK == "arcs" then
        pic.arcs = {}
        for step, a in pairs(Part("arcs")) do pic.arcs[step] = { fill = a.fill, r = a.color[1], g = a.color[2], alpha = a.f.shown and a.f.alpha or 0 } end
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
            if p.arcs then
                for step, a in pairs(p.arcs) do
                    local o = last.arcs[step]
                    Note(what, step .. " arc jumps", math.abs(a.fill - o.fill), 0.25)
                    Note(what, step .. " arc's color jumps", math.max(math.abs(a.g - o.g), math.abs(a.r - o.r)), 0.3)
                    if step ~= "cast" then Note(what, step .. " arc blinks", math.abs(a.alpha - o.alpha), 0.2) end
                end
            end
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
            if p.tex ~= last.tex then Note(what, "big icon swapped hard", under and p.full - under.w or p.full, 6)
            elseif not (under and under.w > p.full * 0.83) then Note(what, "big icon's light jumps", math.abs(p.shade - last.shade) * last.alpha, 0.15) end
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
    Cast("Bauble", LURE, 5); Run(1, "lure"); End("INTERRUPTED", LURE); local w = Bar().w
    Run(1, "lure cut off"); Note("lure cut off", "bar runs on (px)", Bar().w - w, 6); Run(2, "lure cut off")
end
Cast("Bauble", LURE, 5); Run(0.2, "lure"); End("INTERRUPTED", LURE); LineOut(); Run(1, "lure cut off by a cast"); Result("cut"); Run(5, "cast cut off")
-- it runs evenly: every picture moves it on
do
    Cast("Horse", MOUNT, 1.5); Run(0.3, "mount")
    local w = Bar().w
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
ns.steps.step, ns.steps.item = "lure", 5; Run(0.1, "lure flies in"); ns.steps.step, ns.steps.item = "food", 6; Run(0.1, "meal instead"); ns.steps.step = nil; Run(1, "back to a cast")
local lureEnds; supply.RefreshLure = function() supply.lureSeconds = lureEnds and lureEnds - now or nil end
ns.db.autoSupplies = false; lureEnds, supply.lureID = now + 32, 5; Run(8.3, "lure runs low"); ns.db.autoSupplies = true; lureEnds = now + 600; Run(2, "a new lure on it")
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
    local function Outcome(what, begin, finish, good, step) -- step: in the arc look it has an arc of its own
        local own = LOOK == "arcs" and step and Part("arcs")[step]
        local function Bar()
            if not own then return BarOf() end
            return { w = own.fill * 163, x = 51 + own.f.points[1][4], spark = own.edge.alpha, color = own.heat == 1 and { 1, 0.28 } or { 0, 0.9 } }
        end
        begin(); Run(0.9, what); local w = Bar().w
        assert(Part("want").outcome == nil and Bar().spark > 0, what .. ": runs with a light at its edge")
        finish(); Run(0.22, what)
        assert((Part("sheenAt") ~= nil) == good and (Part("shakeAt") ~= nil) == not good, what .. ": sheen or shake")
        Run(0.6, what); local c = Bar().color
        assert(good and c[2] == 0.9 or not good and c[1] == 1 and c[2] == 0.28, what .. ": color")
        assert(good or math.abs(Bar().w - w) < 4, what .. ": stays where it stopped"); assert(Bar().spark == 0 and Bar().x == 51)
        Run(5, what); assert(BarOf().w == 1 and Part("title").text == "Ready", what .. ": idle again")
    end
    local buff, food = auras[1249521], auras[1127]; auras[1249521], auras[1127] = nil, nil
    local function Meal() auras[1127] = { expirationTime = now + 27, duration = 27 }; fire("UNIT_AURA", "player") end
    Outcome("catch", LineOut, function() Result("catch") end, true)
    for _, r in ipairs({ "missed", "escape", "early", "cut" }) do Outcome(r, LineOut, function() Result(r) end, false) end
    local played = {}; PlaySound = function(id) played[#played + 1] = id end
    Outcome("lure on", function() Cast("Bauble", LURE, 1) end, function() End("SUCCEEDED", LURE) end, true, "lure")
    Outcome("lure cut", function() Cast("Bauble", LURE, 5) end, function() End("INTERRUPTED", LURE) end, false, "lure")
    Outcome("mounted", function() Cast("Horse", MOUNT, 1) end, function() End("SUCCEEDED", MOUNT) end, true)
    Outcome("mount cut", function() Cast("Horse", MOUNT, 1.5) end, function() End("INTERRUPTED", MOUNT) end, false)
    Outcome("meal cut", Meal, function() auras[1127] = nil; fire("UNIT_AURA", "player") end, false, "food")
    Outcome("meal", Meal, function() auras[1249521] = { expirationTime = now + 900 }; auras[1127] = nil; fire("UNIT_AURA", "player") end, true, "food")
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
-- a color of the user, live; while it is being picked its bar is shown
do
    local colors = ns.barColors
    colors.picking = "good"; Run(1, "picking"); assert(math.abs(Bar().w - 0.7 * 163) < 0.01 and Bar().color[2] == 0.9)
    colors.Set("good", 1, 0, 1); last = nil; Run(0.1, "picking"); assert(Bar().color[1] == 1 and Bar().color[2] == 0, "at once")
    colors.picking = nil; colors.Set("good"); Run(2, "picked"); assert(Bar().w == 1, "empty again")
    colors.picking = "lure"; Run(2, "picking a lure")
    if LOOK == "arcs" then assert(Bar().w == 1 and math.abs(Part("arcs").lure.fill - 0.7) < 0.01 and Part("arcs").lure.level == 1, "its own arc") else assert(math.abs(Bar().color[1] - 0.75) < 0.01, "the one bar") end
    colors.picking = nil; Run(3, "picked")
    colors.Set("cast", 1, 0, 1); LineOut(); Run(5, "cast"); assert(Bar().color[1] == 1 and Bar().color[2] == 0, "the cast"); Result("cut"); Run(4, "cast cut off"); colors.Set("cast")
end
-- the options stand beside it: all there is at once, no bar goes on, also without the fishing mode; then it is as before
do
    C_Spell = { GetSpellTexture = function(id) return "spell" .. id end }
    ns.mode.on = false; ns.modeCb(); Run(2, "mode off"); assert(not Part("frame").shown)
    last = nil; ns.castBar.Demo(true); Run(2, "demo"); last = nil
    local w = Bar().w
    assert(Part("frame").shown and Part("title").text == "Line is out" and math.abs(w - 0.62 * 163) < 0.01 and Bar().spark > 0.2, "a line that is out: " .. Bar().spark)
    local icons = 0; for _, b in ipairs(Part("buffIcons")) do if b.icon.shown then icons = icons + 1 end end
    assert(icons == 5, "all icons: " .. icons)
    local lure = LOOK == "arcs" and Part("arcs").lure.fill
    Run(20, "demo"); assert(Bar().w == w and (not lure or math.abs(Part("arcs").lure.fill - lure) < 0.001), "nothing goes on")
    if LOOK == "arcs" then assert(Part("arcs").lure.level == 1 and Part("arcs").food.level == 1) end
    assert(ns.castBar.IsOver(), "it does not fade in immersion mode")
    ns.castBar.Demo(false); Run(2, "demo over"); assert(not Part("frame").shown, "gone again"); last = nil
    ns.mode.on = true; ns.modeCb(); Run(2, "mode on"); last = nil; ns.castBar.Demo(true); Run(2, "demo"); last = nil
    fire("PLAYER_REGEN_DISABLED"); assert(not Part("frame").shown, "a fight"); ns.castBar.Demo(false); fire("PLAYER_REGEN_ENABLED"); last = nil
    Run(2, "after it"); assert(Part("frame").shown and Part("title").text ~= "Line is out"); last = nil
end
-- a mount has a color of its own
do
    Cast("Horse", MOUNT, 1.5); Run(0.5, "mount"); local w = Bar().w; Run(0.5, "mount"); local c = Bar().color
    assert(Bar().w > w + 40 and c[1] == 1 and c[2] == 0.55, "a mount"); End("INTERRUPTED", MOUNT); Run(5, "mount cut off")
end
-- mounting or eating right out of a cast: its bar comes at once, the result of the cast told a moment later does not end it
do
    LineOut(); Run(4, "cast"); Cast("Horse", MOUNT, 3); record.stopped = now; Run(0.2, "mount out of a cast"); assert(Part("title").text == "Horse", "at once")
    Run(1, "mount out of a cast"); Result("cut"); Run(1.7, "mount out of a cast"); assert(Part("title").text == "Horse" and Part("want").outcome == nil, "it goes on")
    Run(0.1, "mount out of a cast"); End("SUCCEEDED", MOUNT); Run(1, "mounted"); assert(Part("want").outcome == "done"); Run(1.3, "mounted"); assert(Part("title").text == "Ready", "then idle")
    local buff = auras[1249521]; auras[1249521] = nil; LineOut(); Run(4, "cast"); record.stopped = now
    auras[1127] = { expirationTime = now + 27, duration = 27 }; fire("UNIT_AURA", "player"); Run(1.2, "meal out of a cast"); assert(Part("act").kind == "food"); Result("cut"); Run(3, "meal out of a cast")
    assert(Part("act") and Part("act").kind == "food", "the meal goes on"); auras[1127] = nil; fire("UNIT_AURA", "player"); Run(4, "meal cut off"); auras[1249521] = buff; fire("UNIT_AURA", "player"); Run(1, "idle")
    LineOut(); Run(4, "cast"); Result("catch"); Run(1.8, "catch"); assert(Part("title").text == "Catch"); Run(0.5, "catch"); assert(Part("title").text == "Ready", "a result stays 2 s"); Run(1, "idle")
end
-- the catch and the next cast in the same moment: the catch never shows
LineOut(); Run(4, "cast"); Result("catch"); LineOut(); Run(0.3, "cast in the same moment"); assert(not Part("sheenAt") and Part("want").outcome == nil); Result("cut"); Run(5, "cast cut off")
-- immersion mode dims it: opening and closing go up to that and no further
local veil = ns.castBar.veil; veil:SetAlpha(0.35); last = nil
ns.mode.on = false; ns.modeCb(); Run(1, "dimmed"); ns.mode.on = true; ns.modeCb(); Run(1, "dimmed", function(p) assert(p.alpha <= 0.35 + 1e-9) end); assert(veil:GetAlpha() == 0.35); veil:SetAlpha(1); last = nil
-- from an almost full bar to a new cast: it runs empty in small steps, never back up, and is done within a second
do
    LineOut(); Run(29.5, "cast"); Result("catch"); Run(1, "catch"); assert(Bar().w > 155, "almost full")
    LineOut(); local w, most, pictures = Bar().w, 0, 0
    Run(1, "running empty", function(p)
        if p.w > 20 then pictures = pictures + 1; assert(p.w <= w + 1e-9, "not back up") end
        most, w = math.max(most, math.abs(w - p.w)), p.w
    end)
    assert(most < 5 and pictures > 35 and w < 12, ("%.1f px at most, %d pictures, ends at %.1f"):format(most, pictures, w))
    Result("cut"); Run(5, "cast cut off")
end
-- everything at once, in no order: nothing may jump whatever comes after what
do
    math.randomseed(7)
    local acts = {
        function() LineOut() end, function() if record and not record.result then Result(({ "catch", "missed", "escape", "early", "cut" })[math.random(5)]) end end,
        function() if not record or record.result then Cast("Bauble", LURE, 5) end end, function() End("INTERRUPTED", LURE) end, function() End("SUCCEEDED", LURE) end,
        function() Cast("Horse", MOUNT, 1.5) end, function() End("INTERRUPTED", MOUNT) end, function() End("SUCCEEDED", MOUNT) end,
        function() ns.steps.step, ns.steps.item = ({ "lure", "food", "cast" })[math.random(3)], math.random(5, 9); if ns.steps.step == "cast" then ns.steps.step, ns.steps.item = nil, nil end end,
        function() auras[1127] = not auras[1127] and { expirationTime = now + 27, duration = 27 } or nil; fire("UNIT_AURA", "player") end,
        function() auras[1249521] = not auras[1249521] and { expirationTime = now + 900 } or nil; fire("UNIT_AURA", "player") end,
        function() lureEnds = not lureEnds and now + 31 or nil end,
        function() plan.noLure = not plan.noLure and "none needed here" or nil end,
        function() ns.mode.on = not ns.mode.on; ns.modeCb(); Run(0.3, "anything after anything") end, -- nobody is faster
    }
    for _ = 1, 3000 do acts[math.random(#acts)](); Run(math.random() ^ 3 * 1.2, "anything after anything"); assert(Part("frame").shown == ns.mode.on or Part("closing"), "up or gone") end
end

local list = {}
for key, size in pairs(worst) do list[#list + 1] = ("  %-55s %.2f"):format(key, size) end
table.sort(list)
if dump then print(table.concat(list, "\n")) end
assert(found == 0, #list .. " kinds of jumps:\n" .. table.concat(list, "\n"))
-- the row of buttons: faint beside the arcs until the mouse is on it, always clear in the window
do
    local row, over = Region(nil, true), false
    rawset(row, "IsMouseOver", function() return over end); ns.QuickFrame = function() return row end
    local rest = LOOK == "arcs" and 0.2 or 1
    ns.mode.on = false; ns.modeCb(); Run(1, "closed"); ns.mode.on = true; ns.modeCb(); last = nil; Run(0.13, "open"); assert(row.alpha > 0.7, "there at first")
    Run(1, "row at rest"); assert(math.abs(row.alpha - rest) < 1e-9, "at rest: " .. row.alpha)
    over = true; Run(0.2, "mouse on it"); assert(row.alpha == 1, "clear under the mouse")
    over = false; Run(1, "mouse gone"); assert(math.abs(row.alpha - rest) < 1e-9)
    ns.db.arcOpacity = 50; ns.castBar.veil:SetAlpha(ns.castBar.veil:GetAlpha()); last = nil
    local solid = LOOK == "arcs" and 0.5 or 1
    assert(Part("frame").alpha == solid, "the slider, for the arcs only"); Run(1, "half"); assert(math.abs(row.alpha - rest) < 1e-9)
    ns.db.arcFadeButtons = false; Run(1, "no fading"); assert(math.abs(row.alpha - solid) < 1e-9, "as solid as the arcs")
    ns.db.castLook = LOOK == "arcs" and "window" or "arcs"; ns.castBar.Place(); assert(Part("frame").alpha == 1.5 - solid, "changes with the look")
    ns.db.castLook = LOOK; ns.castBar.Place(); assert(Part("frame").alpha == solid); ns.db.arcOpacity, ns.db.arcFadeButtons = nil, nil
    ns.castBar.veil:SetAlpha(1); last = nil; Run(1, "row at rest")
    ns.QuickFrame = nil
end
-- the other look: chosen in a fight it waits for the end of it, and back again everything stands as before
do
    ns.mode.on = true; ns.modeCb(); Run(5, "mode on"); last = nil
    local frame = Part("frame")
    local clamped; rawset(frame, "SetClampedToScreen", function(_, on) clamped = on end)
    local function State()
        local icon, title, status = Part("icon"), Part("title"), Part("statusText")
        return table.concat({ frame.w, frame.h, icon.points[1][4], icon.points[1][5], title.points[1][1], title.points[1][5], #title.points, title.w,
            status.points[1][5], status.w, tostring(Part("strip").shown), tostring(Part("art").shown), tostring(Part("grip").shown), (select(2, ns.castBar.Row())) }, " ")
    end
    local own, other = State(), LOOK == "arcs" and "window" or "arcs"
    ns.char.timerPos = { "TOPLEFT", "TOPLEFT", 1, 2 }
    fight = true; ns.db.castLook = other; ns.castBar.Place(); assert(State() == own and Part("look") == LOOK, "not in a fight")
    fight = false; fire("PLAYER_REGEN_ENABLED"); assert(State() ~= own and Part("look") == other and Part("grip").shown == (other == "window"), "after it; the arcs let clicks through")
    assert(clamped == (other == "window"), "large arcs are not pushed off the character")
    -- a click on the big icon goes on to the world, where it is a cast key; with Shift the icon takes it, to be dragged
    local press, shift, takes = Part("press"), false, nil
    rawset(press.glow, "IsShown", function(self) return self.shown end)
    rawset(press, "SetMouseClickEnabled", function(_, on) takes = on end); IsShiftKeyDown = function() return shift end
    press.OnEnter(press); assert(HOVER == true and takes == false, "the mouse is on it")
    shift = true; press.OnEvent(press); assert(takes == (other == "window"), "Shift: it can be dragged, the arcs not"); shift = false; press.OnEvent(press); assert(takes == false)
    press.OnLeave(press); assert(HOVER == false, "left"); shift = true; press.OnEvent(press); assert(takes == false, "elsewhere Shift does nothing"); shift = false; press.OnEnter(press); press.OnHide(press); assert(HOVER == false, "or gone under the mouse")
    assert((ns.castBar.Path(0) ~= nil) == (other == "arcs")); Run(1, "the other look"); last = nil
    local function Fonts() local l = Part("lines"); local out = {}
        for t, line in pairs(l) do out[#out + 1] = ("%s %d%s %d"):format(line.name, t.size, t.flags, line.old.size) end
        table.sort(out); return table.concat(out, ", ") .. " " .. Part("buffIcons")[1].left.size .. Part("buffIcons")[1].left.flags end
    for _ = 1, 5 do
        ns.db.castLook = "arcs"; ns.castBar.Place(); assert(Fonts() == "status 11OUTLINE 11, title 12OUTLINE 12, value 11OUTLINE 11 10OUTLINE", "the texts do not grow: " .. Fonts())
        ns.db.castLook = "window"; ns.castBar.Place(); assert(Fonts() == "status 10 10, title 10 10, value 10 10 10", "back to plain: " .. Fonts())
    end
    ns.db.castLook = LOOK; ns.castBar.Place(); assert(State() == own, "back: " .. State() .. " / " .. own); Run(1, "back")
    if LOOK == "arcs" then
        press.OnEnter(press); shift = true; press.OnEvent(press); assert(takes == false, "the arcs are not dragged"); shift = false; press.OnLeave(press)
        ns.char.arcPos = { "CENTER", "CENTER", 20, -20 } -- of an older version
        local function Middle(percent) -- of the arcs, in units of the screen
            ns.db.arcScale = percent; ns.castBar.Place(); return frame.points[1][5] * percent / 100
        end
        assert(Middle(200) == 20 and Middle(100) == 20, "another size keeps the middle of the arcs")
        -- more buffs than icons: those that are shown stand evenly around their middle
        local camps; C_UnitAuras.GetAuraDataByIndex = function(_, i) if i <= camps then return { name = "Rare Fishing", expirationTime = now + 2800, icon = "camp" .. i, spellId = i } end end
        local function Column(n)
            camps = n; Run(2, "camp buffs")
            local low, high, count = math.huge, -math.huge, 0
            for _, b in ipairs(Part("buffIcons")) do if b.key and not b.gone and not b.step then low, high, count = math.min(low, b.goalY), math.max(high, b.goalY), count + 1 end end
            return (low + high) / 2, count
        end
        local middle, one = Column(1); local many, count = Column(12)
        assert(one == 1 and count < 12 and math.abs(middle - many) < 1e-9, ("the column stays in the middle: %s, %s of %s"):format(middle, many, count))
        camps = 0; Run(1, "camp buffs gone")
        -- lure and food: one alone at the height of the big icon, two around it, no word at an empty one
        local function Buff(step) for _, b in ipairs(Part("buffIcons")) do if b.step == step and not b.gone then return b end end end
        local function Height(b) return b.goalY - 20 / 2 - frame.h / 2 end
        plan.noLure, plan.noFood, lureEnds, auras[1249521] = "none needed here", nil, nil, { expirationTime = now + 900 }; Run(1, "only a meal")
        assert(Height(Buff("food")) == 0 and not Buff("lure"), "alone: beside the big icon")
        plan.noLure, lureEnds = nil, now + 300; Run(1, "lure and meal")
        assert(Height(Buff("lure")) == -Height(Buff("food")) and Height(Buff("lure")) > 0, "two: around it")
        assert(Buff("lure").left.text ~= "")
        -- the colors of the icons: at the arcs, never at the icons
        local colors = ns.data.ICON_COLORS; ns.data.ICON_COLORS = { [5] = { 0.2, 0.4, 0.6 } }; ns.db.arcIconColors = true; Run(1, "colors of the icons")
        assert(Buff("lure").edge.color[2] == 0 and math.abs(Part("arcs").lure.color[2] - 0.4) < 1e-6, "as the icon")
        assert(Part("arcs").food.color[1] == 0.3, "an unknown one keeps the usual color")
        ns.db.arcIconColors = false; ns.data.ICON_COLORS = colors; Run(1, "the usual colors"); assert(math.abs(Part("arcs").lure.color[2] - 0.55) < 1e-6)
        lureEnds = nil; Run(1, "lure gone"); assert(Buff("lure").missing and Buff("lure").left.text == "", "the arc is empty, that says it")
        -- running low: red arcs, and nothing blinks
        auras[1249521] = { expirationTime = now + 20 }; plan.noLure, lureEnds = nil, now + 20; Run(1, "both run low")
        for _, step in ipairs({ "lure", "food" }) do assert(Part("arcs")[step].heat == 0, "the key renews it: no red") end
        plan.noLure, plan.noFood = "nothing usable in the bag", "none needed here"; Run(1, "the last lure")
        assert(Part("arcs").lure.heat == 1 and Part("arcs").food.heat == 0, "nothing left to renew it with: red; not needed: no red")
        plan.noLure, plan.noFood = nil, nil
        ns.db.autoSupplies = false; Run(1, "both run low")
        Run(2, "both run low", function() for _, step in ipairs({ "lure", "food" }) do assert(Buff(step).icon.alpha == 1 and Part("arcs")[step].color[2] < 0.5, step) end end)
        auras[1249521] = { expirationTime = now + 900 }; Run(1, "eaten again")
        lureEnds = now + 300; ns.mode.on = false; ns.modeCb(); Run(1, "closed"); ns.mode.on = true; ns.modeCb(); last = nil; Picture("open")
        assert(math.abs(Part("arcs").lure.fill - 0.5) < 0.01 and Part("arcs").lure.level == 1, "there at once: " .. Part("arcs").lure.fill)
        lureEnds = now + 20; Run(1, "lure low"); local flash = Part("arcs").lure.flash
        Run(1, "lure low", function() assert(Part("arcs").lure.flash == flash and Part("arcs").lure.alarm == 1 and Part("arcs").lure.color[2] < 0.3, "steady red, no blinking") end)
        local lx, ly = ns.castBar.Path(0); local rx, ry = ns.castBar.Path(1)
        assert(math.abs(lx + rx) < 1e-9 and ly == ry and lx < 0, "from the left arc to the right one")
        ns.db.autoSupplies = true
    end
end
-- a lure being put on and a meal fill their own arc, that of the cast stays empty; in the window it is the one bar
do
    ns.mode.on = true; ns.modeCb(); ns.db.autoSupplies = true; plan.noLure, plan.noFood = nil, nil
    lureEnds, auras[1249521], auras[1127] = nil, nil, nil; LineOut(); Result("cut"); Run(6, "nothing on"); last, worst = nil, {}
    local function Arc(step) return Part("arcs")[step] end
    local function Buff(step) for _, b in ipairs(Part("buffIcons")) do if b.step == step and not b.gone then return b end end end
    supply.lureID = 5; Cast("Bauble", LURE, 5); Run(2.5, "lure put on")
    if LOOK == "window" then assert(Bar().w > 70 and Bar().w < 95 and Part("icon").tex == "icon5" and Part("value").text:find(" s"), "half of the bar: " .. Bar().w)
    else
        local b = Buff("lure"); assert(b.icon.tex == "icon5" and b.grey == 0 and b.left.text:find("[23] s") and not b.litAt, "its icon at the right counts: " .. b.left.text)
        assert(Part("icon").tex == "Interface/Icons/Trade_Fishing" and Part("value").text == Part("odds"), "the rod stays at the left")
        assert(Bar().w == 1 and math.abs(Arc("lure").fill - 0.5) < 0.05 and Arc("food").fill == 0, "its own arc: " .. Arc("lure").fill)
        assert(Arc("lure").spark > 0.9 and Arc("lure").heat == 0)
        Run(2.5, "lure put on"); End("SUCCEEDED", LURE); lureEnds = now + 600; supply.lureID = 5
        Run(0.2, "lure on"); assert(Buff("lure").litAt and not Buff("lure").left.text:find(" s"), "lights up when it is on"); assert(Arc("lure").sheen and not Arc("cast").sheen, "the sheen runs over it")
        Run(6, "lure on", function() assert(Arc("lure").fill > 0.95 and Bar().w == 1, "full, then it runs down: " .. Arc("lure").fill) end)
        assert(Arc("lure").spark == 0)
        -- cut off: red where it stopped, then back to what is left of the old one
        lureEnds = now + 300; Run(1, "half left"); Cast("Bauble", LURE, 5); Run(1, "another one"); End("INTERRUPTED", LURE); Run(0.3, "cut off")
        assert(not Buff("lure").litAt, "no light"); assert(Arc("lure").heat == 1 and math.abs(Arc("lure").fill - 0.2) < 0.05, "red: " .. Arc("lure").fill)
        Run(6, "cut off"); assert(Arc("lure").heat == 0 and math.abs(Arc("lure").fill - 0.49) < 0.02, "the old one: " .. Arc("lure").fill)
        -- shown also when nothing had to be put on, and the cast right after it is on the left again
        plan.noLure, lureEnds = "none needed here", nil; Run(1, "none needed"); assert(Arc("lure").level == 0)
        Cast("Bauble", LURE, 5); Run(1, "one all the same"); assert(Arc("lure").level == 1 and Buff("lure").left.text:find("4 s"), "with an icon of its own"); End("INTERRUPTED", LURE); LineOut(); Run(1, "a cast at once")
        assert(Arc("lure").level == 0 and Bar().w > 1); Result("cut"); Run(5, "cast cut off")
        auras[1127] = { expirationTime = now + 27, duration = 27 }; fire("UNIT_AURA", "player"); Run(5, "meal")
        assert(Arc("food").fill > 0.3 and Bar().w == 1, "the meal too: " .. Arc("food").fill); assert(Buff("food").left.text:find(" s") and Part("icon").tex == "Interface/Icons/Trade_Fishing")
        auras[1249521] = { expirationTime = now + 900 }; fire("UNIT_AURA", "player"); Run(5, "meal: buff there"); assert(Arc("food").fill > 0.95)
        -- the other style in the middle of a cast: the same is shown at once, only by the arcs of that style
        LineOut(); Run(5, "cast"); local was, style = Part("arcs"), ns.db.arcStyle
        ns.db.arcStyle = style == "simple" and "liquid" or "simple"; last = nil; Run(1 / 60, "the other style"); local is = Part("arcs")
        assert(is ~= was and (is.cast.simple or false) ~= (was.cast.simple or false), "the other arcs")
        for step, a in pairs(is) do
            assert(a.f.shown == (step == "cast" or a.level > 0) and not was[step].f.shown and math.abs(a.fill - was[step].fill) < 0.01 and (step == "cast" or a.level == was[step].level), step .. " goes on")
        end
        ns.db.arcStyle = style; last = nil; Run(1 / 60, "back"); assert(Part("arcs") == was and was.cast.f.shown and not is.cast.f.shown, "back"); Result("cut"); Run(5, "cast cut off")
    end
    for what, size in pairs(worst) do error(what .. " " .. size) end
end
if LOOK == "window" then
    arg[2] = "arcs"
    assert(loadfile(arg[0]))()
    for _, style in ipairs({ "simple", "clean" }) do arg[3] = style; assert(loadfile(arg[0]))() end
end
print("cast window animation ok: " .. LOOK .. (LOOK == "arcs" and arg[3] and " " .. arg[3] or ""))
