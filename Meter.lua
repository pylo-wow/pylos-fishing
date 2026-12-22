-- Cast bar: the window with what the cast key does now and next (Steps.lua), the running cast, a lure being put on, a
-- meal, an opened container, the chance to land a fish here, and what works under it: lure, food,
-- water walking and camping buffs. Its lower part belongs to the row of buttons (BuffIcons.lua).
-- ASCII text only: the game font draws squares for other characters.

local _, fm = ...
local castBar = {}
fm.castBar = castBar

local USUAL_LENGTH = 22    -- seconds on the bar when the game does not tell how long the line stays out
local KEEP = { cast = 4, lure = 2, food = 3, open = 4, mount = 2 } -- seconds an outcome stays before the bar is idle again
local FISHING_ICON = "Interface/Icons/Trade_Fishing"
local ICON_SIZE = 36
local ICON_MID = 8 + ICON_SIZE / 2 -- the big icon's middle, from the window's left and top
local PAD = 6 -- the frame art reaches this far around the window
local WIDTH = 224
local ROW_Y = 52 -- the row of buttons starts here
local HEIGHT = ROW_Y + 40
local OLD_COLUMN = 56 -- the saved places still count a column on the left that is gone
local BAR_WIDTH = 163
local TEXT_END = 51 + BAR_WIDTH -- where the middle column ends, from the window's left
local motion = fm.motion -- the rules of how things move
local GROW = 0.22 -- seconds a due lure, meal or draught flies from its icon into the big one
local ARC = 16    -- height of its flight
local DEFAULT_POS = { "CENTER", "CENTER", 0, -160 }

local cast        -- the cast on the bar, a record of Line.lua; nil when its outcome has been shown
local act         -- lure cast, mount cast or meal shown on the bar: { kind, start, ends, result, ... }
local hideAt      -- GetTime() at which the bar disappears
local bigKey, grow, landed -- what the big icon shows, and the running animation
local leaving, shade = nil, 1 -- a flight that was cut off fades where it is; how bright the old icon is under a flight
local nextStep, nextID -- what the press after that does
local burst, ring -- the light where the icon lands
local want = {}  -- the bar as it should be now: about (cast or act), outcome, color, part or since and length, turn
local seen = { w = 1, color = { 0.5, 0.5, 0.5 }, turn = 0, spark = 0, effect = 0, span = 0, edge = 0 } -- what is on the screen
local blend      -- on the way from one to the other: { t0, w, color }
local sheenAt, shakeAt, springAt, turnAt -- when they began
local fresh      -- the window just opened: everything is in its place at once
local open, closing = 0, nil -- how far the window has faded in, and whether it is on its way out
local veil = 1   -- how much immersion mode lets it fade (Zen.lua)
local elapsedSum = 0
local function Soon() elapsedSum = 1 end -- something happened: drawn with the next picture, not up to 0.05 s later

local frame, icon, iconEdge, keyText, ghost, bar, fill, recast, title, value, statusText
local ghost2, spark, sheen, turnRing -- the flight that was cut off, the light at the bar's edge, the sheen, "your turn"
local lines = {} -- text -> { old = its twin that shows what stood there and fades out, said, at, from }
local iconTexture -- on the big icon
local buffIcons    -- what works or is missing, under the bar
local BUFF_SIZE, BUFF_GAP = 20, 12
local MISSING_WIDTH = 46 -- room for the word under a missing one
local buffTip      -- own tooltip: the game's one is hidden with the interface in immersion mode

local function ShowBuffTip(self)
    if not self.tip then return end
    if not buffTip then
        buffTip = CreateFrame("GameTooltip", "PylosFishingBuffTooltip", fm.Root(), "GameTooltipTemplate")
        buffTip:SetFrameStrata("TOOLTIP")
    end
    buffTip:SetOwner(self, "ANCHOR_RIGHT")
    if type(self.tip) == "table" then -- lure, food, draught: title and state
        buffTip:SetText(fm.L(self.tip[1]), 1, 1, 1)
        buffTip:AddLine(self.tip[2], 1, 1, 1, true)
        buffTip:Show()
        return
    end
    local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, self.tip)
    local instance = ok and aura and not fm.IsHidden(aura) and aura.auraInstanceID
    if not (instance and pcall(buffTip.SetUnitBuffByAuraInstanceID, buffTip, "player", instance)) then
        pcall(buffTip.SetSpellByID, buffTip, self.tip)
    end
    buffTip:Show()
end

local function HideBuffTip(self)
    if buffTip and buffTip:GetOwner() == self then buffTip:Hide() end
end


local COLORS = {
    blue = { 0.4, 0.7, 1 }, yellow = { 1, 0.82, 0.1 }, green = { 0.2, 0.9, 0.3 }, red = { 0.9, 0.3, 0.2 }, grey = { 0.5, 0.5, 0.5 },
    -- blue: running, yellow: a press casts again, green: done, red: went wrong, grey: waiting for you
}

--------------------------------------------------------------------
-- The frame
--------------------------------------------------------------------

local function Shift(point)
    if point:find("RIGHT") then return 0 end
    return point:find("LEFT") and OLD_COLUMN or OLD_COLUMN / 2
end

-- char.timerPos (and its twin for immersion mode) = { point, point of the screen, x, y } in UIParent units
local function KeepPlace()
    frame:StopMovingOrSizing()
    local point, _, screenPoint, x, y = frame:GetPoint()
    local scale = fm.WindowScale()
    fm.char[fm.PosField("timerPos")] = { point, screenPoint, scale * (x - Shift(point)), scale * y }
end

-- Also called by Zen.lua: immersion mode may have its own place.
function castBar.Place()
    if not frame then return end
    local scale = fm.WindowScale()
    local point, screenPoint, x, y = unpack(fm.char[fm.PosField("timerPos")] or fm.char.timerPos or DEFAULT_POS)
    frame:SetScale(scale)
    frame:ClearAllPoints()
    frame:SetPoint(point, UIParent, screenPoint, x / scale + Shift(point), y / scale)
    if fm.PlaceQuickBar then fm.PlaceQuickBar() end -- the row of buttons stands on it
end

local function BuildFrame()
    frame = CreateFrame("Frame", "PylosFishingCastBar", fm.Root(), BackdropTemplateMixin and "BackdropTemplate" or nil)
    -- above all windows; only the catch effects (FULLSCREEN_DIALOG, they run around it) and tooltips are higher
    frame:SetFrameStrata("FULLSCREEN")
    frame:SetSize(WIDTH, HEIGHT)
    fm.MakeDraggable(frame)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:SetScript("OnDragStop", KeepPlace)
    for _, script in ipairs({ "OnShow", "OnHide" }) do -- the row of buttons comes and goes with it
        frame:SetScript(script, function() if fm.UpdateQuickBar then fm.UpdateQuickBar() end end)
    end
    local art = CreateFrame("Frame", nil, frame) -- frame and background of the fish window
    art:SetPoint("TOPLEFT", -PAD, PAD)
    art:SetPoint("BOTTOMRIGHT", PAD, -PAD)
    art:SetFrameLevel(math.max(0, (frame:GetFrameLevel() or 1) - 1))
    fm.ApplyPanelStyle(art, frame:GetFrameLevel() or 1)

    -- every phase has the same parts and the same height: title, one value on the right,
    -- the bar, one white line
    -- the big icon is what the key does now
    icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetSize(ICON_SIZE, ICON_SIZE)
    icon:SetPoint("CENTER", frame, "TOPLEFT", ICON_MID, -ICON_MID) -- by its middle: it springs
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    iconEdge = frame:CreateTexture(nil, "BACKGROUND")
    iconEdge:SetPoint("TOPLEFT", icon, -1, 1)
    iconEdge:SetPoint("BOTTOMRIGHT", icon, 1, -1)
    keyText = frame:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    keyText:SetPoint("TOPRIGHT", icon, "TOPRIGHT", -1, -2)
    burst, ring = motion.NewLight(frame, icon)
    turnRing = frame:CreateTexture(nil, "OVERLAY", nil, 3)
    turnRing:SetTexture("Interface/Buttons/UI-ActionButton-Border")
    turnRing:SetBlendMode("ADD")
    turnRing:SetVertexColor(1, 0.82, 0.2, 1)
    turnRing:SetPoint("CENTER", icon, "CENTER", 0, 0)
    turnRing:SetSize(ICON_SIZE * 1.7, ICON_SIZE * 1.7)
    turnRing:SetAlpha(0)
    bigKey, grow, landed, leaving, shade = nil, nil, nil, nil, 1

    local function Line(font, place) -- a text and the twin behind it for the change
        local texts = {}
        for i = 1, 2 do
            texts[i] = frame:CreateFontString(nil, "OVERLAY", font)
            place(texts[i])
        end
        lines[texts[1]] = { old = texts[2] }
        texts[2]:SetAlpha(0)
        return texts[1]
    end
    value = Line("GameFontHighlightSmall", function(t) t:SetPoint("TOPRIGHT", TEXT_END - WIDTH, -8) end)
    title = Line("GameFontNormalSmall", function(t)
        t:SetPoint("TOPLEFT", 51, -8)
        t:SetPoint("RIGHT", value, "LEFT", -6, 0)
        t:SetJustifyH("LEFT")
        t:SetWordWrap(false)
    end)

    bar = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    bar:SetPoint("TOPLEFT", 51, -22)
    bar:SetSize(BAR_WIDTH, 8)
    bar:SetColorTexture(0.15, 0.15, 0.15, 1)
    recast = frame:CreateTexture(nil, "ARTWORK", nil, 1)
    recast:SetPoint("LEFT", bar)
    recast:SetHeight(8)
    recast:SetColorTexture(1, 0.82, 0.1, 0.35)
    fill = frame:CreateTexture(nil, "ARTWORK", nil, 2)
    fill:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
    fill:SetHeight(8)
    fill:SetColorTexture(0.5, 0.5, 0.5, 1)
    spark = frame:CreateTexture(nil, "OVERLAY", nil, 1)
    spark:SetTexture("Interface/CastingBar/UI-CastingBar-Spark")
    spark:SetBlendMode("ADD")
    spark:SetSize(14, 20)
    spark:SetPoint("CENTER", fill, "RIGHT", 0, 0)
    spark:SetAlpha(0)
    sheen = {} -- two halves, bright where they meet
    for i, side in ipairs({ "RIGHT", "LEFT" }) do
        local half = frame:CreateTexture(nil, "ARTWORK", nil, 3)
        half:SetColorTexture(1, 1, 1, 1)
        half:SetBlendMode("ADD")
        half:SetHeight(8)
        if half.SetGradient and CreateColor then
            pcall(half.SetGradient, half, "HORIZONTAL", CreateColor(1, 1, 1, i == 1 and 0 or 1), CreateColor(1, 1, 1, i == 1 and 1 or 0))
        end
        half:Hide()
        sheen[i] = { t = half, side = side }
    end

    statusText = Line("GameFontHighlightSmall", function(t)
        t:SetPoint("TOPLEFT", 51, -35)
        t:SetWidth(BAR_WIDTH)
        t:SetJustifyH("LEFT")
        t:SetWordWrap(false)
    end)
    -- textures with a plain hover frame, no secure buttons: the bar is hidden in combat
    buffIcons = {}
    for i = 1, 7 do
        local icon = frame:CreateTexture(nil, "ARTWORK")
        icon:SetSize(BUFF_SIZE, BUFF_SIZE)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) -- cut off the icon's own rim
        local edge = frame:CreateTexture(nil, "BACKGROUND")
        edge:SetColorTexture(0, 0, 0, 0.9)
        edge:SetPoint("TOPLEFT", icon, -2, 2)
        edge:SetPoint("BOTTOMRIGHT", icon, 2, -2)
        local left = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        left:SetPoint("TOP", icon, "BOTTOM", 0, -4)
        local hit = CreateFrame("Frame", nil, frame)
        hit:SetAllPoints(icon)
        hit:EnableMouse(true)
        if hit.SetMouseClickEnabled then hit:SetMouseClickEnabled(false) end -- clicks go on to the world
        hit:SetScript("OnEnter", ShowBuffTip)
        hit:SetScript("OnLeave", HideBuffTip)
        hit:SetScript("OnHide", HideBuffTip)
        local count = hit:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        count:SetPoint("BOTTOMRIGHT", 1, 0)
        local none = fm.NoneMark(hit)
        icon:Hide(); edge:Hide(); left:Hide(); hit:Hide()
        local light, halo = motion.NewLight(frame, icon)
        buffIcons[i] = { icon = icon, edge = edge, left = left, hit = hit, count = count, none = none, burst = light, ring = halo, level = 0, x = 0 }
    end
    local above = CreateFrame("Frame", nil, frame) -- over the row of buttons, where the flying icon starts
    above:SetFrameLevel((frame:GetFrameLevel() or 1) + 20)
    local function Ghost(sublevel)
        local t = above:CreateTexture(nil, "OVERLAY", nil, sublevel)
        t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        t:Hide()
        return t
    end
    ghost, ghost2 = Ghost(1), Ghost(0)
    castBar.Place()
    frame:Hide()
end

-- The bar window (nil until it was built); Flight.lua anchors its effects to it.
function castBar.Frame() return frame end

-- the window built without being shown, for the row of buttons that stands on it (BuffIcons.lua)
function castBar.Build()
    if not frame then BuildFrame() end
    return frame
end

castBar.Soon = Soon -- a container's icon landed in the big one (Flight.lua)

-- The alpha of the window and of its row of buttons is set here alone.
local function ShowAlpha()
    frame:SetAlpha(open * veil)
    local row = fm.QuickFrame and fm.QuickFrame()
    if row then row:SetAlpha(open * veil) end
end

-- for Zen.lua, which fades windows by these two methods
castBar.veil = {
    GetAlpha = function() return veil end,
    SetAlpha = function(_, alpha) veil = alpha; if frame then ShowAlpha() end end,
}

-- Opens the window if it may be seen: option on, fishing mode on, no fight.
local function Open()
    if InCombatLockdown() or not (fm.mode.on and fm.db.castTimer) then return end
    if not frame then BuildFrame() end
    hideAt, closing = nil, nil
    if not act and cast and cast.result then hideAt = GetTime() + KEEP.cast end -- its outcome came unseen
    Soon()
    if frame:IsShown() then return end -- on its way out: it comes back from where it is
    open, fresh = 0, true -- no motion left over from the last time
    blend, sheenAt, shakeAt, springAt, landed, grow, leaving, shade = nil, nil, nil, nil, nil, nil, nil, 1
    ShowAlpha()
    frame:Show()
end

-- Forgets the lure, meal or outcome on the bar; a line that is still out stays.
local function Clear()
    act, hideAt = nil, nil
    if cast and cast.result then cast = nil end
end

-- It fades out as it stands; `now`: gone at once, for a fight.
local function Close(now)
    Clear()
    if not (frame and frame:IsShown()) then return end
    closing = true
    if now or open == 0 then open = 0; ShowAlpha(); frame:Hide() end -- open 0: closed again before its first picture
end

--------------------------------------------------------------------
-- Drawing
--------------------------------------------------------------------

local spanWidth
-- The pale yellow start of the bar, where the key casts again. None without `first`.
local function DrawSpan(first, duration)
    spanWidth = first and math.min(BAR_WIDTH, first / duration * BAR_WIDTH) or nil
    if spanWidth then recast:SetWidth(spanWidth) end
end

local odds = "" -- the chance to land a hooked fish here, as the bar is
local function ReadOdds()
    local chance = fm.rod.Held() and fm.skill.Odds((fm.Whereabouts()))
    local color = chance and (chance == 1 and "|cff40ff40" or chance >= 0.5 and "|cffffd100" or "|cffff9933")
    odds = chance and ("%s%d%%|r"):format(color, math.floor(chance * 100 + 0.5)) or ""
end

-- `quiet`: a number that counts, it changes without a fade
local function Say(t, text, quiet)
    local line = lines[t]
    local was = line.said
    line.said = text
    if was and was ~= text and not quiet and not fresh then
        line.old:SetText(was)
        line.from = t:GetAlpha() or 1 -- cut off in the middle of a change: from what is there
        line.at = GetTime()
        t:SetAlpha(0)
    end
    t:SetText(text)
end

-- One picture of the window: title, the value on the right, bar color and how full (0 to 1), the line below.
-- `outcome`: "done", "failed" or nil while it runs; `since`, `length`: the bar grows by itself from picture to picture.
local function Draw(name, right, color, part, text, outcome, since, length)
    local about, now = act or cast, GetTime()
    local other = about ~= want.about
    if other or outcome ~= want.outcome then
        if fresh or not about then -- nothing began and nothing ended
        elseif outcome == "done" then sheenAt, shakeAt, seen.effect = sheenAt or now, nil, 1
        elseif outcome == "failed" then shakeAt, sheenAt, seen.effect = now, nil, 1
        else springAt = springAt or now end
    end
    Say(title, fm.L(name))
    Say(value, right, not other and outcome == want.outcome)
    Say(statusText, fm.L(text))
    if color ~= want.color or since ~= want.since or not since and part ~= want.part then
        blend = not fresh and { t0 = now, w = seen.w, color = { unpack(seen.color) } } or nil
    end
    want.about, want.outcome, want.color, want.part, want.since, want.length = about, outcome, color, part, since, length
    want.turn = outcome ~= nil or not about -- nothing runs: the key waits for you
end

local function ItemIcon(id) return id and fm.ItemIcon(id) end
local function ItemName(id) return id and fm.ItemName and fm.ItemName(id) end

-- what the key does now, as the line under the bar (Steps.lua)
local STEPS = { pole = "Equip %s", choose = "Choose a pole", lure = "Apply %s", food = "Eat %s", open = "Open %s",
    walk = "Drink %s", eating = "Eating" }
local function StepText()
    if not ((fm.keys and fm.keys.Names()) or fm.db.rightClickCast) then return "No cast key set" end
    local step, id = fm.steps.step, fm.steps.item
    local text = step and STEPS[step] or "Cast"
    return text:find("%s", 1, true) and fm.LF(text, ItemName(id) or fm.L("it")) or text
end

-- what comes after what is running; `idle`: when that is just a cast
local function NextText(idle)
    if nextStep and nextStep ~= "cast" then return fm.LF("Next: %s", ItemName(nextID) or fm.L("it")) end
    return idle or fm.LF("Next: %s", fm.L("Cast"))
end

-- a lure being applied, a mount or the form chosen as mount being cast
local function DrawCast(elapsed, duration, unit, title_, failed)
    DrawSpan()
    if act.result == "done" then return Draw(act.name or title_, "", "green", 1, StepText(), "done") end
    if act.result == "failed" then return Draw(act.name or title_, "", "red", elapsed / duration, failed, "failed") end
    Draw(act.name or title_, unit:format(duration - elapsed), "blue", nil, NextText(), nil, act.start, duration)
end

-- Meal: the whole bar is the time until the buff arrives, the rest of the meal does not matter; then the bar
-- goes back to idle.
local function DrawFood(elapsed, buffAt)
    DrawSpan()
    local name = ItemName(fm.supply.foodID) or "Food"
    if act.result == "done" then
        Draw(name, "", "green", 1, StepText(), "done")
    elseif act.result == "failed" then
        Draw(name, "", "red", elapsed / buffAt, "Meal ended, no buff", "failed")
    else
        Draw(name, ("%.0f s"):format(buffAt - elapsed), "blue", nil, NextText(), nil, act.start, buffAt)
    end
end

-- A container was opened: the window says so for a moment.
local function DrawOpened()
    DrawSpan()
    Draw(act.name or "Container", "", "green", 1, fm.steps.step == "open" and "One more to open" or StepText(), "done")
end

-- between casts the window stays
local function DrawIdle()
    DrawSpan()
    Draw("Ready", odds, "grey", 0, StepText())
end

-- the first key, as short as action bars write it: the corner of the button is small
local function ShortKey(key)
    return (key:gsub("MOUSEWHEELUP", "WU"):gsub("MOUSEWHEELDOWN", "WD"):gsub("BUTTON", "M"):gsub("NUMPAD", "N")
        :gsub("SHIFT%-", "s-"):gsub("CTRL%-", "c-"):gsub("ALT%-", "a-"))
end

local function StepIcon(step, id)
    if step == "mount" then return act and act.icon or FISHING_ICON end
    return ItemIcon(id) or FISHING_ICON
end

-- What the big icon stands for: a lure, meal or cast keeps it until it is over, else it is what the key does now.
local function Current()
    if act and not act.result and act.kind == "lure" then return "lure", fm.supply.triedLure or fm.supply.lureID end
    if act and not act.result and act.kind == "food" then return "food", fm.supply.foodID end
    if act and not act.result and act.kind == "mount" then return "mount" end
    if cast and not cast.result then return nil end
    local step, id = fm.steps.step, fm.steps.item
    if step == "eating" then return "food", fm.supply.foodID end
    return step, id
end

-- a caught container's card (Flight.lua) flies to the big icon when opening it is next; the icon waits until it arrived
local function Flying(key)
    local id = key and tonumber(key:match("^open:(%d+)$"))
    local since = id and fm.flying and fm.flying[id]
    return since and GetTime() - since < 4 or false
end

-- where that icon is, in UIParent coordinates, and how big; nil when something else comes first (`demo`: never)
function castBar.Target(id, demo)
    if not (frame and frame:IsShown()) or not demo and bigKey ~= "open:" .. id then return end
    local left, top = frame:GetLeft(), frame:GetTop()
    if not (left and top) then return end
    local k = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    return (left + ICON_MID) * k, (top - ICON_MID) * k, ICON_SIZE * k
end

-- where the icon of a due lure or meal (under the window) or the button of the draught is, from the window's top left
local function Origin(step)
    local from
    for _, b in ipairs(buffIcons) do if step and b.step == step then from = b.icon end end
    local row = fm.QuickFrame and fm.QuickFrame()
    if not from and row and row:IsShown() and step then from = row[step] end
    local x, y = nil, nil
    if from then x, y = from:GetCenter() end
    local left, top = frame:GetLeft(), frame:GetTop()
    if x and left and top then return { x = x - left, y = y - top, size = from:GetWidth() } end
end

-- does the key use that lure, meal or draught now or with the next press
function castBar.Due(step)
    return nextStep == step or bigKey ~= nil and bigKey:sub(1, #step + 1) == step .. ":"
end

local waiting -- a card is on its way to the big icon
local function DrawSteps()
    local step, id = Current()
    local key = (step or "cast") .. ":" .. (id or "")
    if leaving and key ~= bigKey then return end -- one change after the other: the last one is still fading
    local oldNext = nextStep
    nextStep, nextID = fm.steps.After(step)
    local texture = StepIcon(step, id)
    if Flying(key) then waiting, texture = true, FISHING_ICON
    elseif waiting then waiting, landed = nil, GetTime() end
    local changed = key ~= bigKey
    if changed then
        local from = bigKey and Origin(step)
        local shownNow = grow and grow.texture or iconTexture
        if grow and (from or texture ~= grow.texture) then -- cut off: it fades where it is
            leaving = { t0 = GetTime(), alpha = ghost:GetAlpha() or 1 }
            ghost2:SetTexture(grow.texture)
            ghost2:SetSize(grow.size or 1, grow.size or 1)
            ghost2:ClearAllPoints()
            ghost2:SetPoint("CENTER", frame, "TOPLEFT", ICON_MID + (grow.x or 0), -ICON_MID + (grow.y or 0))
            grow = nil
        end
        -- without a place it comes from, the new icon grows out of the middle of the old one
        if bigKey and not fresh and (from or texture ~= shownNow) and (from or texture ~= iconTexture) then
            grow = { t0 = GetTime(), texture = texture, from = from or { x = ICON_MID, y = -ICON_MID, size = ICON_SIZE * 0.5 }, flies = from ~= nil, shade = shade }
            ghost:SetTexture(texture)
        end
        bigKey = key
    end
    if not grow then icon:SetTexture(texture); iconTexture = texture end
    if (changed or nextStep ~= oldNext) and fm.UpdateQuickRims then fm.UpdateQuickRims() end
    want.edge = step == "open" and 1 or 0
    local keys = fm.keys and fm.keys.Names()
    keyText:SetText(keys and ShortKey(keys:match("^(.-) / ") or keys) or "")
end

-- The big icon: what is due flies into it, it springs when something begins, it breathes when it is your turn.
local function StepIcons(now, dt)
    if grow then
        local p = motion.Clamp((now - grow.t0) / GROW)
        if p >= 1 then
            icon:SetTexture(grow.texture)
            iconTexture = grow.texture
            if grow.flies then landed = now end
            grow, shade = nil, 1
        else
            local from, rest = grow.from, 1 - motion.Out(p)
            grow.size = motion.Lerp(from.size, ICON_SIZE, motion.BackOut(p))
            grow.x, grow.y = (from.x - ICON_MID) * rest, (from.y + ICON_MID) * rest + (grow.flies and ARC * math.sin(math.pi * p) or 0)
            shade = motion.Lerp(grow.shade, 0.3, p) -- the old icon sinks into the dark
            ghost:SetAlpha(math.min(1, p * 4))
            ghost:SetSize(grow.size, grow.size)
            ghost:ClearAllPoints()
            ghost:SetPoint("CENTER", frame, "TOPLEFT", ICON_MID + grow.x, -ICON_MID + grow.y)
        end
    else
        shade = motion.Toward(shade, 1, dt, motion.MOVE)
    end
    icon:SetVertexColor(shade, shade, shade)
    ghost:SetShown(grow ~= nil)
    local gone = leaving and (now - leaving.t0) / motion.FADE or 1
    if gone < 1 then ghost2:SetAlpha(leaving.alpha * (1 - gone)) else leaving = nil end
    ghost2:SetShown(leaving ~= nil)

    local q = springAt and (now - springAt) / motion.MOVE or 1
    if q >= 1 then springAt = nil end
    local size = ICON_SIZE * (q < 1 and 1 - 0.16 * math.sin(2 * math.pi * q) * (1 - q) or 1) -- in, a bit out, back
    icon:SetSize(size, size)
    if not motion.StepLight(burst, ring, ICON_SIZE, landed) then landed = nil end

    seen.edge = motion.Toward(seen.edge, want.edge or 0, dt, motion.MOVE)
    iconEdge:SetColorTexture(seen.edge, 0.82 * seen.edge, 0, 1)
    if want.turn and seen.turn == 0 then turnAt = now end
    seen.turn = motion.Toward(seen.turn, want.turn and 1 or 0, dt, motion.MOVE)
    turnRing:SetAlpha(seen.turn * 0.45 * motion.Breath(now - (turnAt or now), 2.4))
end

local function StepBar(now, dt)
    local part = want.since and motion.Clamp((now - want.since) / want.length) or want.part or 0
    local w, color = math.max(1, part * BAR_WIDTH), COLORS[want.color] or COLORS.grey
    local p = blend and (now - blend.t0) / motion.MOVE or 1
    if p < 1 then
        local e = motion.Out(p)
        w = motion.Lerp(blend.w, w, e)
        for i = 1, 3 do seen.color[i] = motion.Lerp(blend.color[i], color[i], e) end
    else
        blend = nil
        for i = 1, 3 do seen.color[i] = color[i] end
    end
    seen.w = w
    fill:SetWidth(w)
    fill:SetColorTexture(seen.color[1], seen.color[2], seen.color[3], 1)

    seen.spark = motion.Toward(seen.spark, want.since and part < 1 and 1 or 0, dt, motion.FADE)
    spark:SetAlpha(seen.spark * 0.8)
    seen.span = motion.Toward(seen.span, spanWidth and 1 or 0, dt, motion.FADE)
    recast:SetAlpha(seen.span)
    recast:SetShown(seen.span > 0)

    if not want.outcome then seen.effect = motion.Toward(seen.effect, 0, dt, motion.FADE) end -- the next thing runs: the last one's sheen or shake ends
    if seen.effect == 0 then shakeAt, sheenAt = nil, nil end
    local s = shakeAt and (now - shakeAt) / motion.SHAKE or 1
    if s >= 1 then shakeAt = nil end
    bar:SetPoint("TOPLEFT", 51 + (s < 1 and 3 * seen.effect * math.sin(s * 6 * math.pi) * (1 - s) or 0), -22) -- the fill hangs on it

    local g = sheenAt and (now - sheenAt) / motion.SHEEN or 1
    if g >= 1 then sheenAt = nil end
    local half = math.min(18, w / 2)
    for _, side in ipairs(sheen) do
        side.t:SetShown(g < 1)
        if g < 1 then
            side.t:SetWidth(half)
            side.t:ClearAllPoints()
            side.t:SetPoint(side.side, fill, "LEFT", half + (w - 2 * half) * g, 0)
            side.t:SetAlpha(0.7 * seen.effect * math.sin(math.pi * g))
        end
    end
end

local function StepTexts(now)
    for t, line in pairs(lines) do
        if line.at then
            local p = motion.Clamp((now - line.at) / motion.FADE)
            t:SetAlpha(p)
            line.old:SetAlpha(line.from * (1 - p))
            if p >= 1 then line.at = nil; line.old:SetText("") end
        end
    end
end

-- What works or is missing under the window: comes and goes softly, the others slide; what begins to work lights up.
local function StepBuffs(now, dt)
    for _, b in ipairs(buffIcons) do
        if b.key then
            b.level = motion.Toward(b.level, b.gone and 0 or 1, dt, motion.MOVE)
            b.x = motion.Glide(b.x, b.goalX, dt)
            b.grey = motion.Toward(b.grey, b.missing and 1 or 0, dt, motion.MOVE)
            b.low = motion.Toward(b.low, b.lowAt and now > b.lowAt and motion.Breath(now - b.lowAt, 1.2) or 0, dt, motion.MOVE) -- a lure about to run out breathes
            b.icon:SetAlpha(b.level * (1 - 0.4 * b.grey) * (1 - 0.7 * b.low))
            if b.icon.SetDesaturation then b.icon:SetDesaturation(b.grey) else b.icon:SetDesaturated(b.missing or false) end
            for _, part in ipairs({ b.edge, b.left, b.hit }) do part:SetAlpha(b.level) end
            b.icon:ClearAllPoints()
            b.icon:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", b.x, -PAD - 8)
            if not motion.StepLight(b.burst, b.ring, BUFF_SIZE, b.litAt) then b.litAt = nil end
            if b.gone and b.level == 0 then
                b.key, b.gone, b.litAt = nil, nil, nil
                b.icon:Hide(); b.edge:Hide(); b.left:Hide(); b.hit:Hide()
            end
        end
    end
end

-- Every frame while the window is up.
local function Animate(dt)
    local now = GetTime()
    if open ~= (closing and 0 or 1) then
        open = motion.Toward(open, closing and 0 or 1, dt, motion.FADE)
        ShowAlpha()
        if open == 0 then frame:Hide() return end
    end
    if closing then return end -- it goes as it stands
    if fresh then -- opened just now: nothing slides to its place
        seen.edge, seen.spark, seen.span, seen.turn = want.edge or 0, 0, spanWidth and 1 or 0, 0
        for t, line in pairs(lines) do line.at = nil; t:SetAlpha(1); line.old:SetText("") end
        fresh = nil
    end
    StepIcons(now, dt)
    StepBar(now, dt)
    StepTexts(now)
    StepBuffs(now, dt)
end

local RESULTS = { -- result of a fishing cast -> title, what to do, color
    catch = { "Catch", "", "green" },
    missed = { "No catch", "", "red" },
    escape = { "Got away", "Skill too low", "red" },
    early = { "Too early", "", "red" },
}

local function DrawFinishedCast(duration)
    local seconds = cast.seconds or 0
    local r = RESULTS[cast.result] or { "Cast interrupted", "", "red" }
    local text = r[2] ~= "" and r[2] or StepText()
    Draw(r[1], odds, r[3], math.min(1, seconds / duration), text, cast.result == "catch" and "done" or "failed")
end

local function DrawRunningCast(elapsed, duration, first)
    if first and elapsed < first then return Draw("Too early for a bite", odds, "yellow", nil, "Press to cast again", nil, cast.start, duration) end
    Draw("Line is out", odds, "blue", nil, NextText("Wait for the bite"), nil, cast.start, duration)
end

-- the camping buffs "Uncommon Fishing" (Fishing Rack), "Rare Fishing" (Fishing Hut)
-- and their like, found by name since not every spell ID is known
local campBuffs, campAt = {}, nil -- { icon, expires, spell id }, read again every second: the bar draws 20 times as often
local function ReadCampBuffs()
    campBuffs = {}
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return end
    for index = 1, 60 do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", index, "HELPFUL")
        if not ok or not aura then break end
        local name, expires = aura.name, aura.expirationTime
        if type(name) == "string" and not fm.IsHidden(name) and (name:find("^%a+ Fishing$") or (not fm.IsHidden(aura.spellId) and fm.data.CAMP_BUFF_IDS[aura.spellId]))
            and type(expires) == "number" and not fm.IsHidden(expires) and not fm.IsHidden(aura.icon) then
            campBuffs[#campBuffs + 1] = { aura.icon, expires, not fm.IsHidden(aura.spellId) and aura.spellId or nil }
        end
    end
end

local function EachCampBuff(add)
    local now = GetTime()
    if not campAt or now - campAt >= 1 then
        campAt = now
        ReadCampBuffs()
    end
    for _, buff in ipairs(campBuffs) do
        add(buff[1], buff[2] > 0 and math.max(0, buff[2] - now) or math.huge, buff[3])
    end
end

-- the rule of the game's own buffs (SecondsToTimeAbbrev): seconds below 90, then rounded up
function castBar.ShortTime(seconds)
    if seconds >= 5400 then return ("%d h"):format(math.ceil(seconds / 3600)) end
    if seconds >= 90 then return ("%d m"):format(math.ceil(seconds / 60)) end
    return ("|cffffffff%d s|r"):format(math.floor(seconds))
end

-- Lure, food and water walking: what works, with its time left, and with the automatic on what is needed and missing.
-- Each { step, texture, left = seconds or nil, count, missing, none = and none in the bags, tip = { title, state } }.
function castBar.Supplies()
    local L, LF, supply, db, list = fm.L, fm.LF, fm.supply, fm.db, {}
    local function Add(step, title, id, fallback, active, left, state)
        local count = id and fm.ItemCount(id) or 0
        list[#list + 1] = { step = step, texture = id and fm.ItemIcon(id) or fallback, left = left, count = count, missing = not active,
            none = not active and count == 0 and not (step == "food" and supply.Eating()), tip = { title, state(count) } }
    end
    supply.RefreshLure()
    local on = db.keyPrepares ~= false and db.autoSupplies ~= false
    local plan = on and supply.Plan() or {}
    local needless = "none needed here"
    local left = supply.lureSeconds
    if left or on and fm.rod.Held() and plan.noLure ~= needless then
        Add("lure", "Lure", left and supply.lureID or plan.lure or supply.lureID, "Interface/Icons/INV_Misc_Orb_03", left ~= nil, left, function(count)
            if left then return "|cff33ff33" .. LF("Still works for %s", fm.Duration(left)) .. "|r" end
            return count > 0 and "|cffffcc00" .. L("No lure on the pole") .. "|r" or "|cff999999" .. L("No lure in the bags") .. "|r"
        end)
    end
    local fed = supply.FoodOn()
    local foodLeft, bonus = supply.FoodTimer()
    if fed or on and fed == false and plan.noFood ~= needless then
        Add("food", "Fishing food", fed and supply.foodID or plan.food or supply.foodID, "Interface/Icons/INV_Misc_Food_14", fed, foodLeft, function(count)
            if fed then
                local parts = { bonus and "+" .. bonus, foodLeft and fm.Duration(foodLeft) }
                return "|cff33ff33" .. L("Buff") .. (parts[1] and " " .. parts[1] or "") .. (parts[2] and ": " .. parts[2] or "") .. "|r"
            end
            if supply.Eating() then return "|cffcccccc" .. L("Eating...") .. "|r" end
            return count > 0 and "|cffffcc00" .. L("No food buff") .. "|r" or "|cff999999" .. L("No food in the bags") .. "|r"
        end)
    end
    local walk = supply.WaterWalk() -- 0 = not on
    if walk and walk > 0 then
        Add("walk", "Draught of Water Walking", fm.steps.WALK_POTION, "Interface/Icons/INV_Potion_08", true, walk < math.huge and walk or nil, function()
            return "|cff33ff33" .. (walk < math.huge and LF("Still works for %s", fm.Duration(walk)) or L("Buff")) .. "|r"
        end)
    end
    return list
end

local function DrawBuffs()
    local list = castBar.Supplies()
    EachCampBuff(function(texture, left, tip) list[#list + 1] = { texture = texture, left = left < math.huge and left or nil, tip = tip } end)
    local x, last, taken = TEXT_END - WIDTH, nil, {}
    local settled = not fresh
    for i = math.min(#list, #buffIcons), 1, -1 do -- from the right: flush with the bar's end
        local s, b = list[i], nil
        local key = (s.step or tostring(s.tip)) .. ":" .. tostring(s.texture) -- another lure is another icon
        for _, one in ipairs(buffIcons) do if one.key == key and not taken[one] then b = one end end
        for pass = 1, 2 do -- else a free one, else one that is fading out
            for _, one in ipairs(buffIcons) do if not b and not taken[one] and (not one.key or pass == 2 and one.gone) then b = one end end
        end
        if b then
            local width = s.missing and MISSING_WIDTH or BUFF_SIZE + BUFF_GAP
            if last then x = x - (last + width) / 2 end
            last = width
            taken[b] = true
            local new = b.key ~= key
            if new then b.low = 0; b.level, b.x, b.grey, b.litAt = settled and 0 or 1, x, s.missing and 1 or 0, nil end
            if fresh then b.level, b.x, b.grey = 1, x, s.missing and 1 or 0 end
            if settled and not s.missing and (new or b.missing) then b.litAt = GetTime() end
            b.key, b.gone, b.goalX, b.step, b.missing = key, nil, x, s.step, s.missing
            b.icon:SetTexture(s.texture)
            b.lowAt = s.step == "lure" and s.left and GetTime() + s.left - 30 or nil
            b.left:SetText(s.missing and "|cff999999" .. fm.L("Missing") .. "|r" or s.left and castBar.ShortTime(s.left) or "")
            b.count:SetText((s.count or 0) > 0 and s.count or "")
            b.none:SetShown(s.none or false)
            b.hit.tip = s.tip
            b.icon:Show(); b.edge:Show(); b.left:Show(); b.hit:Show()
        end
    end
    for _, b in ipairs(buffIcons) do
        if b.key and not taken[b] and not b.gone then b.gone, b.step, b.hit.tip = true, nil, nil; HideBuffTip(b.hit) end
        if fresh and b.gone then b.level = 0 end -- left over from the last time
    end
end

local buffsAt -- when the buff row was drawn last
local function Update()
    if not frame or not frame:IsShown() or closing then return end
    local now = GetTime()
    if act and not act.result and (act.kind == "lure" or act.kind == "mount") and now > act.ends + 1 and not UnitCastingInfo("player") then
        Clear() -- its end was never told
        fm.keys.Refresh()
    end
    if hideAt and now >= hideAt then
        Clear()
        fm.keys.Refresh() -- the bar is idle: a waiting container is next
    end
    if fresh or not buffsAt or now - buffsAt >= 0.2 then buffsAt = now; DrawBuffs(); ReadOdds() end
    DrawSteps()
    if act then
        if act.kind == "open" then DrawOpened() return end
        local duration = math.max(0.1, act.ends - act.start)
        if act.kind == "food" then duration = math.min(duration, fm.data.FOOD_BUFF_AFTER) end
        local elapsed = math.max(0, math.min((act.stopped or now) - act.start, duration))
        if act.kind == "lure" then DrawCast(elapsed, duration, "%.0f s", "Lure", "Lure interrupted")
        elseif act.kind == "mount" then DrawCast(elapsed, duration, "%.1f s", "Mount", "Mount interrupted")
        else DrawFood(elapsed, duration) end
        return
    end
    if not cast then DrawIdle() return end
    local duration = cast.duration or USUAL_LENGTH
    local first = fm.db.recastEarly ~= false and fm.line.FIRST or nil
    DrawSpan(first, duration)
    -- cast again: the old line ends a moment before the new one is out, that is no failure to show
    local again = (cast.result == "early" or cast.result == "cut") and cast.seconds and now < cast.start + cast.seconds + 0.15
    if cast.result and not again then DrawFinishedCast(duration) else DrawRunningCast(now - cast.start, duration, first) end
end

local reported = false -- a drawing error is said once, not swallowed
local function Try(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok and not reported then reported = true; fm.Print("cast bar error: " .. tostring(err)) end
end
CreateFrame("Frame"):SetScript("OnUpdate", function(_, elapsed)
    if not (frame and frame:IsShown()) then return end
    elapsedSum = elapsedSum + elapsed
    if elapsedSum >= 0.05 then
        elapsedSum = 0
        Try(Update)
    end
    Try(Animate, elapsed)
end)

--------------------------------------------------------------------
-- What comes onto the bar
--------------------------------------------------------------------

fm.Listen("LINE_OUT", function(record)
    cast, act = record, nil -- fishing takes over the bar
    Open()
end)

fm.Listen("CAST_RESULT", function(_, _, _, record)
    if record == cast and frame and frame:IsShown() then hideAt = GetTime() + KEEP.cast; Soon() end
end)

-- The lure's own cast, about 5 s; the spell tells its end apart from that of other casts.
local function Guid(id) return not fm.IsHidden(id) and id or nil end
fm.On("UNIT_SPELLCAST_START", function(caster, guid, spell)
    if caster ~= "player" or fm.IsHidden(spell) or not fm.data.LURE_SPELLS[spell] then return end
    local info = { UnitCastingInfo("player") } -- name first, begin and end in ms at 4 and 5
    local from, to = info[4], info[5]
    if fm.IsHidden(from) or fm.IsHidden(to) or not (from and to) then return end
    act = { kind = "lure", guid = Guid(guid), spell = spell, name = info[1], start = from / 1000, ends = to / 1000 }
    Open()
end)

-- a mount cast in fishing mode (about 1.5 s; Ghost Wolf and Travel Form too) shows on the bar
local MOUNT_FORMS = { [2645] = true, [783] = true }
local function IsMountSpell(spell)
    if MOUNT_FORMS[spell] then return true end
    if not (C_MountJournal and C_MountJournal.GetMountFromSpell) then return false end
    local ok, id = pcall(C_MountJournal.GetMountFromSpell, spell)
    return ok and id ~= nil
end

fm.On("UNIT_SPELLCAST_START", function(caster, guid, spell)
    if caster ~= "player" or fm.IsHidden(spell) or not (fm.mode.on and fm.db.castTimer) or InCombatLockdown() then return end
    if (cast and not cast.result) or not IsMountSpell(spell) then return end
    local info = { UnitCastingInfo("player") } -- name first, texture third, begin and end in ms at 4 and 5
    local from, to = info[4], info[5]
    if fm.IsHidden(from) or fm.IsHidden(to) or not (from and to) then return end
    act = { kind = "mount", guid = Guid(guid), spell = spell, name = info[1], icon = info[3], start = from / 1000, ends = to / 1000 }
    Open()
end)

for event, result in pairs({ UNIT_SPELLCAST_SUCCEEDED = "done", UNIT_SPELLCAST_INTERRUPTED = "failed",
    UNIT_SPELLCAST_FAILED = "failed" }) do
    fm.On(event, function(caster, guid, spell)
        local running = act and (act.kind == "lure" or act.kind == "mount") and not act.result
        if caster == "player" and running and not fm.IsHidden(spell) and act.spell == spell
            and (not act.guid or not Guid(guid) or act.guid == guid) then -- pressed again while it runs: that second one fails, not this one
            act.result, act.stopped, hideAt = result, GetTime(), GetTime() + KEEP[act.kind]
            Soon()
        end
    end)
end

-- The "Food" aura of fishing food carries the whole meal: its length is the bar.
local function FoodAura()
    for _, food in pairs(fm.data.FOODS) do
        local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, food[3])
        if ok and aura and not fm.IsHidden(aura) and not fm.IsHidden(aura.expirationTime) and not fm.IsHidden(aura.duration) then
            return aura
        end
    end
end

fm.On("UNIT_AURA", function(unit)
    if unit ~= "player" or not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then return end
    if cast and not cast.result then return end -- a fishing cast in progress owns the bar
    local left = fm.supply.FoodTimer()
    if left and left >= 30 then -- the buff is there (an old one about to run out is being renewed): the meal is nothing to wait for any more
        if act and act.kind == "food" and not act.result then
            act.result, hideAt = "done", GetTime() + KEEP.food
            Soon()
        end
        return
    end
    local aura = FoodAura()
    if aura and (aura.duration or 0) > 0 then
        if not act or act.kind ~= "food" or act.ends ~= aura.expirationTime then
            act = { kind = "food", start = aura.expirationTime - aura.duration, ends = aura.expirationTime }
            Open()
        end
    elseif act and act.kind == "food" and not act.result then
        act.result, act.stopped, hideAt = "failed", GetTime(), GetTime() + KEEP.food
        Soon()
    end
end)

-- A container came open (cast key, Open button or by hand): the bar tells you to cast again.
fm.Listen("CONTAINER_OPENED", function(cid)
    if cast and not cast.result then return end -- a fishing cast in progress owns the bar
    act = { kind = "open", cid = cid, name = fm.ItemName and fm.ItemName(cid) or nil }
    Open()
    if frame and frame:IsShown() then hideAt = GetTime() + KEEP.open end
end)

-- The option, the mode or a fight changed whether the window may be seen.
function castBar.Apply()
    if fm.mode.on and fm.db.castTimer then Open() else Close() end
end

fm.WhenMode(castBar.Apply)
fm.On("PLAYER_REGEN_ENABLED", castBar.Apply)
fm.On("PLAYER_REGEN_DISABLED", function() Close(true) end) -- out of the way while fighting

-- /pf meter switches the bar, /pf meter reset forgets where the bar stood
function castBar.Toggle(arg)
    if arg ~= "reset" then
        fm.db.castTimer = not fm.db.castTimer
        castBar.Apply()
        fm.Print(fm.db.castTimer and "The cast bar is shown while you fish." or "The cast bar stays hidden.")
        return
    end
    fm.char.timerPos, fm.char.zenTimerPos = nil, nil
    castBar.Place()
    fm.Print("The cast bar is back in its place.")
end

-- /pf fx all: a cast of `seconds` that ends well or is cut off after `cutAt`; whatever really happens takes its place
function castBar.Demo(seconds, cutAt)
    if not (frame and frame:IsShown()) or cast and not cast.result or act and not act.result then return end
    local now = GetTime()
    local demo = { kind = "mount", spell = 0, start = now, ends = now + seconds }
    act, hideAt = demo, nil
    Soon()
    C_Timer.After(cutAt or seconds, function()
        if act ~= demo then return end
        act.result, act.stopped, hideAt = cutAt and "failed" or "done", GetTime(), GetTime() + KEEP.mount
        Soon()
    end)
end
