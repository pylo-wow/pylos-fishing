-- How things move in the cast window and its row of buttons, in one place, so that the same event always looks the same:
--   something begins       the big icon springs, the bar runs from where it is to its new start
--   it runs                the bar grows every frame with a light at its edge
--   it worked              green, a sheen runs over the bar
--   it did not, or was cut the bar stops where it was, red, and shakes once
--   something arrived      a golden burst: an icon in the big one, a buff under the window, a button that is on
--   your turn, running low it breathes slowly
--   comes, goes, changes   fades; what stands beside it slides
-- Every motion starts from what is on the screen, never from where the last one was heading: cut off at any moment, nothing jumps.
local _, fm = ...
local motion = { FADE = 0.12, MOVE = 0.25, LIGHT = 0.25, SHAKE = 0.35, SHEEN = 0.45 }
fm.motion = motion

function motion.Clamp(v) return v < 0 and 0 or v > 1 and 1 or v end
function motion.Lerp(a, b, e) return a + (b - a) * e end
function motion.Out(e) return 1 - (1 - e) * (1 - e) end -- fast, then slows down at its place
function motion.BackOut(e) e = e - 1 return 1 + 2.7 * e * e * e + 1.7 * e * e end -- shoots past its place and settles
function motion.Breath(t, period) return 0.5 - 0.5 * math.cos(2 * math.pi * t / period) end -- 0 to 1 and back, from 0

-- `v` on its way to `goal` at the speed that takes `seconds` for the whole range of 1
function motion.Toward(v, goal, dt, seconds)
    local step = dt / seconds
    return v < goal and math.min(goal, v + step) or math.max(goal, v - step)
end

-- a frame's share of the way for things that glide after a goal which may move
function motion.Glide(v, goal, dt)
    v = v + (goal - v) * math.min(1, dt * 14)
    return math.abs(goal - v) < 0.1 and goal or v
end

-- The burst and the golden ring around `anchor`.
function motion.NewLight(parent, anchor)
    local function Light(path, sublevel)
        local t = parent:CreateTexture(nil, "OVERLAY", nil, sublevel)
        t:SetTexture(path)
        t:SetBlendMode("ADD")
        t:SetPoint("CENTER", anchor, "CENTER", 0, 0)
        t:Hide()
        return t
    end
    local burst, ring = Light("Interface/Cooldown/star4", 4), Light("Interface/Buttons/UI-ActionButton-Border", 5)
    ring:SetVertexColor(1, 0.82, 0.2, 1)
    return burst, ring
end

-- Draws them for an icon of `size`, lit at `at` (nil: dark); false when it is over.
function motion.StepLight(burst, ring, size, at)
    local f = at and (GetTime() - at) / motion.LIGHT or 1
    if f >= 1 then
        if burst.lit then burst.lit = nil; burst:Hide(); ring:Hide() end
        return false
    end
    burst.lit = true
    local out = motion.Out(f)
    burst:SetSize(size * 1.4 * (1 + out), size * 1.4 * (1 + out))
    burst:SetRotation(out * 1.2)
    burst:SetAlpha(1 - f)
    burst:Show()
    ring:SetSize(size * (1.7 + out), size * (1.7 + out))
    ring:SetAlpha(1 - f)
    ring:Show()
    return true
end
