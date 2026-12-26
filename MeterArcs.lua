-- The arc look of the cast window (db.castLook): the cast on the left of the character, what is left of lure and food on the right,
-- texts and buttons below. Meter.lua owns the parts and decides what they show, here is where they stand and what the arcs do.

local _, fm = ...
local arcLook = {}
fm.arcLook = arcLook

local motion = fm.motion
-- The middle of the frame is where the character stands; all places are told from there.
local WIDTH, HEIGHT = 480, 336
local ICON_X, ICON_SIZE = -138, 24 -- a little larger than those of lure and food (20)
local TEXTS = { -- name in Meter.lua -> place of its upper edge, width (between the lower ends of the arcs), how much larger
    value = { x = ICON_X, y = -ICON_SIZE / 2 - 5, larger = 1 },
    title = { x = 0, y = -98, width = 250, larger = 2 },
    status = { x = 0, y = -112, width = 250, larger = 1 },
}
local ROW_Y, ROW_WIDTH = -126, 224
local BUTTONS = { auto = 62, walk = 99, mount = 136 } -- from the left end of their row
local INNER_X, INNER_STEP = 138, 42 -- the icons of lure and food, as far from the middle as the one on the left
local OUTER_X, OUTER_STEP = 212, 38 -- all others, in a column outside
local CATCH_X, CATCH_Y, CATCH_OUT, CATCH_TOP = 200, -40, 236, 104 -- inner edge and foot of the catches; beside the outer column of icons; over the head
local OWN = { lure = { 0.75, 0.55, 1 }, food = { 0.3, 0.88, 0.78 } }
local EMBER = { 1, 0.28, 0.12 } -- about to end (castBar.Supplies)
arcLook.home = { x = WIDTH / 2 + ICON_X, y = -HEIGHT / 2, size = ICON_SIZE } -- of the big icon, as in Meter.lua

local arcs -- cast, lure, food
local style, sets, host = nil, {}, nil -- how they look (db.arcStyle), each style has arcs of its own
local STYLES = { liquid = {}, line = { line = true }, clean = { line = true, calm = true }, simple = { simple = true } }
local inside, outside, placed = 0, 0, 0 -- how many icons stand in the two columns, how many of the outer one have their place

local function Outline(t, larger) -- it stands on the world
    local file, size = t:GetFont()
    if file then t:SetFont(file, size + larger, "OUTLINE") end
end

-- the arcs of the style that is chosen, they take over what the others showed; true: it has changed
local function Choose()
    local chosen = STYLES[fm.db.arcStyle] and fm.db.arcStyle or "liquid"
    if chosen == style then return false end
    local old, simple = arcs, chosen == "simple"
    local function New(spec)
        for key, value in pairs(STYLES[chosen]) do spec[key] = value end
        return fm.arc.New(host, spec)
    end
    if not sets[chosen] then
        local thick = simple and 12 or 15
        sets[chosen] = { cast = New({ tip = 128, height = 95, depth = 48, thick = thick, drift = 8 }),
            lure = New({ tip = 128, height = 95, depth = 48, thick = thick, right = true, drift = 6 }),
            food = New({ tip = 136, height = 105, depth = 54, thick = simple and 6 or 8, right = true, drift = simple and 0 or 4 }) }
    end
    style, arcs = chosen, sets[chosen]
    for step, a in pairs(arcs) do
        a.shift = 0
        a.f:SetPoint("CENTER", host, "CENTER", 0, 0)
        a.f:Show()
        if old then
            for _, key in ipairs({ "here", "missing", "ending", "id", "ends", "total", "zone", "lit" }) do a[key] = old[step][key] end
            old[step].f:Hide()
        end
    end
    return true
end

-- lines: text -> { name, old = its twin }
function arcLook.Arrange(frame, lines, buffIcons)
    frame:SetSize(WIDTH, HEIGHT)
    for t, line in pairs(lines) do
        local place = TEXTS[line.name]
        for _, one in ipairs({ t, line.old }) do
            Outline(one, place.larger)
            one:SetPoint("TOP", frame, "CENTER", place.x, place.y)
            if place.width then one:SetWidth(place.width); one:SetJustifyH("CENTER") end
        end
    end
    for _, b in ipairs(buffIcons) do Outline(b.left, 0) end
    host = frame
    Choose()
    for _, a in pairs(arcs) do a.f:Show() end
end

function arcLook.Hide()
    for _, a in pairs(arcs or {}) do a.f:Hide() end
end

-- the row of buttons, from the frame's top left, and theirs in it
function arcLook.Row() return (WIDTH - ROW_WIDTH) / 2, ROW_Y - HEIGHT / 2, BUTTONS end

-- where the catches end that stand on the left, or begin on the right, and their foot; above: no side (db.catchSide)
function arcLook.CatchSide()
    if fm.db.catchSide == "above" then return nil, CATCH_TOP end
    if fm.db.catchSide ~= "right" then return -CATCH_X, CATCH_Y end
    return outside > 0 and CATCH_OUT or CATCH_X, CATCH_Y
end

-- the skill-up light, p from 0 to 1: up the left arc, over the head, down the right one
function arcLook.Path(p)
    if p < 0.42 then return fm.arc.Point(arcs.cast, math.max(0, p) / 0.42) end
    if p > 0.58 then return fm.arc.Point(arcs.lure, (1 - math.min(1, p)) / 0.42) end
    local over = (p - 0.42) / 0.16
    local x, y = fm.arc.Point(arcs.cast, 1)
    return x * (1 - 2 * over), y + 30 * math.sin(math.pi * over)
end

local function ColorOf(step, id) return fm.db.arcIconColors and fm.data.ICON_COLORS[id] or OWN[step] end

-- The first `shown` of castBar.Supplies and the camping buffs. They are read now and then, the arcs run on in between.
function arcLook.Read(list, shown)
    inside, outside, placed = 0, 0, 0
    arcs.lure.here, arcs.food.here = false, false
    for i = 1, shown do
        local s = list[i]
        local a = OWN[s.step] and arcs[s.step]
        if a then
            local minutes = s.step == "food" and fm.data.FOOD_MINUTES or fm.data.LURE_MINUTES[s.id] or fm.data.LURE_MINUTES.other
            inside = inside + 1
            a.here, a.missing, a.ending, a.id = true, s.missing, s.ending, s.id
            a.ends, a.total = s.left and GetTime() + s.left, minutes * 60
        else
            outside = outside + 1
        end
    end
end

-- after Read, from the last of the list to the first: the middle of its icon. Each column stands around the height of the icon on
-- the left, the outer one is filled from below.
function arcLook.BuffPlace(step)
    if OWN[step] then return INNER_X, inside < 2 and 0 or (step == "lure" and 0.5 or -0.5) * INNER_STEP end
    placed = placed + 1
    return OUTER_X, (placed - (outside + 1) / 2) * OUTER_STEP
end

-- what the end of something does to its arc: a sheen runs up, or it shakes
local function Effects(a, seen, mine)
    a.sheen, a.flash = mine and seen.sheen or nil, mine and seen.sheen and 0.6 * seen.effect * (1 - seen.sheen) or 0
    local shift = mine and seen.shift or 0
    if a.shift ~= shift then -- all its pictures hang on it
        a.shift = shift
        a.f:SetPoint("CENTER", host, "CENTER", shift, 0)
    end
end

-- seen: how the cast stands on the screen (StepBar of Meter.lua); own = "lure" or "food" while that is put on or eaten, how far
-- (ownPart) and its outcome; at = the arc of the last effect, nil: that of the cast. fresh: just opened, everything is in its place at once
function arcLook.Step(now, dt, seen, fresh)
    fresh = Choose() or fresh
    local a = arcs.cast
    a.fill, a.color, a.ground = seen.part, seen.color, seen.ground
    a.zone = seen.zone or a.zone
    a.lit = motion.Toward(a.lit, seen.zone and not seen.over and 1 or 0, dt, motion.MOVE)
    a.spark, a.sparks = seen.spark, seen.spark
    Effects(a, seen, seen.at == nil)
    fm.arc.Draw(a, now)
    for step in pairs(OWN) do
        a = arcs[step]
        local goalColor = ColorOf(step, a.id)
        a.own = a.own or { unpack(goalColor) }
        local left = a.here and a.ends and a.ends - now
        local low = a.here and a.ending
        local goal = a.here and not a.missing and (left and motion.Clamp(left / a.total) or 1) or 0
        local here = a.here and 1 or 0
        local works = seen.own == step
        if works then goal, here, low = seen.ownPart, 1, seen.outcome == "failed" end -- full when it begins to work: from there it runs down
        low = low and 1 or 0
        a.level = fresh and here or motion.Toward(a.level or 0, here, dt, motion.MOVE)
        a.fill = fresh and goal or motion.Toward(a.fill, goal, dt, 0.6)
        a.heat = fresh and low or motion.Toward(a.heat or 0, low, dt, motion.MOVE)
        for i = 1, 3 do
            a.own[i] = fresh and goalColor[i] or motion.Toward(a.own[i], goalColor[i], dt, motion.MOVE)
            a.color[i] = motion.Lerp(a.own[i], EMBER[i], a.heat)
        end
        Effects(a, seen, seen.at == step)
        a.spark = motion.Toward(a.spark, works and not seen.outcome and 1 or 0, dt, motion.FADE)
        a.flash, a.alarm = math.max(a.flash, 0.4 * a.heat), a.heat -- steady, it does not blink; hardly anything is left of the arc, so its empty part glows
        a.sparks = 0.6
        a.f:SetAlpha(a.level)
        a.f:SetShown(a.level > 0)
        if a.level > 0 then fm.arc.Draw(a, now) end
    end
end
