-- The cast window: what the cast key does now and next, the running cast, lure, meal or mount, the chance to land a fish here, and
-- what works under it. ASCII only: the game font draws squares for other characters.

local _, fm = ...
local castBar = {}
fm.castBar = castBar

local USUAL_LENGTH = 22    -- seconds, when the game does not tell
local KEEP = { cast = 2, lure = 2, food = 3, mount = 2 } -- seconds an outcome stays
local FISHING_ICON = "Interface/Icons/Trade_Fishing"
local ICON_SIZE = 36
local ICON_MID = 8 + ICON_SIZE / 2 -- from the window's left and top
local PAD = 6 -- the frame art around the window
local WIDTH = 224
local ROW_Y = 52 -- the row of buttons starts here
local HEIGHT = ROW_Y + 40
local OLD_COLUMN = 56 -- the saved places still count a column on the left that is gone
local BAR_WIDTH = 163
local TEXT_END = 51 + BAR_WIDTH -- from the window's left
local motion = fm.motion
local DRAIN = 0.75 -- seconds more to run empty from full, when the next cast begins
local GROW = 0.22 -- seconds from its icon into the big one
local ARC = 16    -- height of its flight
local DEFAULT_POS = { window = { "CENTER", "CENTER", 0, -160 }, arcs = { "CENTER", "CENTER", 0, 20 } }

local cast        -- a record of Line.lua; nil when its outcome has been shown
local act         -- lure, mount or meal: { kind, start, ends, result, ... }
local demo        -- all there is at once and no bar goes on, while the options stand beside it (CastOptions.lua)
local hideAt      -- GetTime() at which the bar disappears
local bigKey, grow, landed -- what the big icon shows, its flight, when it landed
local leaving, shade = nil, 1 -- a flight that was cut off; brightness of the old icon under a flight
local nextStep, nextID -- the press after that
local burst, ring
local want = {}  -- as it should be: about (cast or act), outcome, color, part or since and length, turn
local seen = { w = 1, color = { 0.5, 0.5, 0.5 }, ground = { 0.5, 0.5, 0.5 }, turn = 0, spark = 0, effect = 0, span = 0 } -- as it is on the screen
local blend      -- on the way from one to the other: { t0, w, color }
local sheenAt, shakeAt, springAt, turnAt -- when they began
local fresh      -- just opened: everything is in its place at once
local open, closing = 0, nil -- how far it has faded in; on its way out
local veil = 1   -- how much immersion mode lets it fade (Zen.lua)
local elapsedSum = 0
local function Soon() elapsedSum = 1 end -- drawn with the next picture, not up to 0.05 s later

local frame, icon, iconEdge, keyText, ghost, bar, fill, recast, title, value, statusText
local ghost2, spark, sheen, turnRing -- the flight that was cut off, the light at the bar's edge, the sheen, "your turn"
local arcLook = fm.arcLook
local look -- "window" or "arcs", as it is on the screen
local WINDOW_HOME = { x = ICON_MID, y = -ICON_MID, size = ICON_SIZE } -- the middle of the big icon, from the top left, and its size
local home = WINDOW_HOME
local strip, art, grip, press -- the bar's own frame, the ground of the window, what it is dragged by, the big icon for the mouse
local rowLevel = 1 -- in the arc look the row of buttons is faint until the mouse is on it
local ROW_FAINT = 0.2
local lines = {} -- text -> { name, face = its font as it was made, old = its twin that fades out, said, at, from }
local iconTexture
local buffIcons    -- what works or is missing, under the bar
local BUFF_SIZE, BUFF_GAP = 20, 12
local MISSING_WIDTH = 46
local buffTip      -- the game's one is hidden in immersion mode

local function ShowBuffTip(self)
    if not self.tip then return end
    if not buffTip then
        buffTip = CreateFrame("GameTooltip", "PylosFishingBuffTooltip", fm.Root(), "GameTooltipTemplate")
        buffTip:SetFrameStrata("TOOLTIP")
    end
    buffTip:SetOwner(self, "ANCHOR_RIGHT")
    if type(self.tip) == "table" then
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

local GREY = { 0.5, 0.5, 0.5 } -- waiting for you, all others: BarColors.lua

---------------- The frame

local function Shift(point)
    if point:find("RIGHT") then return 0 end
    return point:find("LEFT") and OLD_COLUMN or OLD_COLUMN / 2
end

-- char.timerPos and zenTimerPos = { point, point of the screen, x, y } in UIParent units
local dragged
-- Clicks on the icon go on to the world, where Keys.lua has them do what the cast key does. With Shift it takes them, to be dragged.
-- Not while it is dragged: letting go of Shift first would leave it hanging on the mouse.
local function Catch()
    if not dragged and not InCombatLockdown() then press:SetMouseClickEnabled(look == "window" and IsShiftKeyDown() and true or false) end
end
local function KeepPlace()
    if not dragged then return end
    dragged = nil
    frame:StopMovingOrSizing()
    Catch()
    local point, _, screenPoint, x, y = frame:GetPoint()
    local scale = fm.CastScale()
    fm.char[fm.PosField("timerPos")] = { point, screenPoint, scale * (x - Shift(point)), scale * y }
end

local function BothOf(t, fn) fn(t); fn(lines[t].old) end

local function ArrangeWindow()
    frame:SetSize(WIDTH, HEIGHT)
    BothOf(value, function(t) t:SetPoint("TOPRIGHT", TEXT_END - WIDTH, -8) end)
    BothOf(title, function(t)
        t:SetWidth(0)
        t:SetJustifyH("LEFT")
        t:SetPoint("TOPLEFT", 51, -8)
        t:SetPoint("RIGHT", value, "LEFT", -6, 0)
    end)
    BothOf(statusText, function(t)
        t:SetWidth(BAR_WIDTH)
        t:SetJustifyH("LEFT")
        t:SetPoint("TOPLEFT", 51, -35)
    end)
    arcLook.Hide()
end

-- the parts at their places for the look that is chosen
local function Arrange()
    local chosen = fm.db.castLook == "arcs" and "arcs" or "window"
    if chosen == look then return end
    look = chosen
    local window = look == "window"
    frame:SetClampedToScreen(window) -- large arcs reach past it, and would be pushed off the character
    grip:SetShown(window) -- the arcs leave the middle of the screen free for clicks
    art:SetShown(window)
    strip:SetShown(window)
    -- SetFontObject does not undo a SetFont: the font as it was made
    local function Plain(t, face) if face[1] then t:SetFont(face[1], face[2], face[3]) end end
    for t, line in pairs(lines) do
        BothOf(t, function(one) Plain(one, line.face); one:ClearAllPoints() end)
    end
    for _, b in ipairs(buffIcons) do Plain(b.left, b.face) end
    if window then ArrangeWindow() else arcLook.Arrange(frame, lines, buffIcons) end
    home = window and WINDOW_HOME or arcLook.home
    icon:SetSize(home.size, home.size)
    turnRing:SetSize(home.size * 1.7, home.size * 1.7)
    icon:ClearAllPoints()
    icon:SetPoint("CENTER", frame, "TOPLEFT", home.x, home.y) -- by its middle: it springs
    press:SetSize(home.size, home.size)
    press:SetPoint("CENTER", frame, "TOPLEFT", home.x, home.y)
    press.glow:SetSize(home.size * 1.6, home.size * 1.6)
    rowLevel = 1
    if frame:IsShown() then castBar.veil:SetAlpha(veil) end -- as solid as this look is
    grow, leaving, landed, fresh = nil, nil, nil, true -- everything is there at once
    Soon()
end

-- where the row of buttons stands, from the top left; in the arc look also where each button stands in it
function castBar.Row()
    if look == "arcs" then return arcLook.Row() end
    return 0, -ROW_Y
end

-- Only in the arc look, from the frame's middle: the way of the skill-up light, and where the catches stand (their right edge and
-- foot). Over the head they would cover the bobber and the pool.
function castBar.Path(p) if look == "arcs" then return arcLook.Path(p) end end
function castBar.CatchSide() if look == "arcs" then return arcLook.CatchSide() end end

-- is the mouse on it; the arcs themselves let it through
function castBar.IsOver()
    if demo then return true end -- it stays clear
    if look ~= "arcs" then return frame:IsMouseOver() end
    if press:IsMouseOver() then return true end
    for _, b in ipairs(buffIcons) do if b.hit:IsShown() and b.hit:IsMouseOver() then return true end end
    return false
end

function castBar.Place()
    if not frame or InCombatLockdown() then return end -- the row of buttons on it is locked in a fight
    Arrange()
    local arcs = look == "arcs"
    local scale = arcs and (fm.db.arcScale or 100) / 100 or fm.CastScale()
    local point, screenPoint, x, y = unpack(not arcs and (fm.char[fm.PosField("timerPos")] or fm.char.timerPos) or DEFAULT_POS[look]) -- the arcs always stand around the character
    frame:SetScale(scale)
    frame:ClearAllPoints()
    frame:SetPoint(point, UIParent, screenPoint, x / scale + (arcs and 0 or Shift(point)), y / scale)
    if fm.PlaceQuickBar then fm.PlaceQuickBar() end
end

local function BuildFrame()
    frame = CreateFrame("Frame", "PylosFishingCastBar", fm.Root(), BackdropTemplateMixin and "BackdropTemplate" or nil)
    -- above bags and the fish window; the journal is in the same strata on a higher level
    frame:SetFrameStrata("HIGH")
    frame:SetMovable(true)
    grip = CreateFrame("Frame", nil, frame)
    grip:EnableMouse(true)
    grip:SetPoint("TOPLEFT", ICON_MID + ICON_SIZE / 2, 0)
    grip:SetPoint("BOTTOMRIGHT")
    press = CreateFrame("Frame", nil, frame)
    press:EnableMouse(true)
    press.glow = press:CreateTexture(nil, "OVERLAY")
    press.glow:SetTexture("Interface/Buttons/UI-ActionButton-Border")
    press.glow:SetBlendMode("ADD")
    press.glow:SetPoint("CENTER")
    press.glow:SetVertexColor(1, 1, 1, 0.7)
    press.glow:Hide()
    local function Hover(on)
        press.glow:SetShown(on)
        fm.keys.Hover(on)
    end
    press:SetMouseClickEnabled(false)
    press:SetScript("OnEnter", function() Catch(); Hover(true) end)
    press:SetScript("OnLeave", function() Hover(false) end)
    press:SetScript("OnHide", function() Hover(false) end)
    press:SetScript("OnEvent", function() if press.glow:IsShown() then Catch() end end)
    press:RegisterEvent("MODIFIER_STATE_CHANGED")
    for _, f in ipairs({ grip, press }) do
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function()
            if InCombatLockdown() then return end
            dragged = true
            frame:StartMoving()
        end)
        f:SetScript("OnDragStop", KeepPlace)
    end
    for _, script in ipairs({ "OnShow", "OnHide" }) do
        frame:SetScript(script, function() if fm.UpdateQuickBar then fm.UpdateQuickBar() end end)
    end
    art = CreateFrame("Frame", nil, frame)
    art:SetPoint("TOPLEFT", -PAD, PAD)
    art:SetPoint("BOTTOMRIGHT", PAD, -PAD)
    art:SetFrameLevel(math.max(0, (frame:GetFrameLevel() or 1) - 1))
    fm.ApplyPanelStyle(art, frame:GetFrameLevel() or 1, "themeCast")

    -- the same parts and height in every phase: big icon, title, a value on the right, the bar, one white line
    icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    iconEdge = frame:CreateTexture(nil, "BACKGROUND")
    iconEdge:SetPoint("TOPLEFT", icon, -1, 1)
    iconEdge:SetPoint("BOTTOMRIGHT", icon, 1, -1)
    iconEdge:SetColorTexture(0, 0, 0, 1)
    keyText = frame:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    keyText:SetPoint("TOPRIGHT", icon, "TOPRIGHT", -1, -2)
    burst, ring = motion.NewLight(frame, icon)
    turnRing = frame:CreateTexture(nil, "OVERLAY", nil, 3)
    turnRing:SetTexture("Interface/Buttons/UI-ActionButton-Border")
    turnRing:SetBlendMode("ADD")
    turnRing:SetVertexColor(1, 0.82, 0.2, 1)
    turnRing:SetPoint("CENTER", icon, "CENTER", 0, 0)
    turnRing:SetAlpha(0)
    bigKey, grow, landed, leaving, shade = nil, nil, nil, nil, 1

    local function Line(name, font) -- with the twin behind it for the change; Arrange puts them in their places
        local texts = {}
        for i = 1, 2 do
            texts[i] = frame:CreateFontString(nil, "OVERLAY", font)
            texts[i]:SetWordWrap(false)
        end
        lines[texts[1]] = { name = name, face = { texts[1]:GetFont() }, old = texts[2] }
        texts[2]:SetAlpha(0)
        return texts[1]
    end
    value = Line("value", "GameFontHighlightSmall")
    title = Line("title", "GameFontNormalSmall")
    statusText = Line("status", "GameFontHighlightSmall")

    strip = CreateFrame("Frame", nil, frame)
    strip:SetAllPoints()
    bar = strip:CreateTexture(nil, "BACKGROUND", nil, 1)
    bar:SetPoint("TOPLEFT", 51, -22)
    bar:SetSize(BAR_WIDTH, 8)
    bar:SetColorTexture(0.15, 0.15, 0.15, 1)
    recast = strip:CreateTexture(nil, "ARTWORK", nil, 1)
    recast:SetPoint("LEFT", bar)
    recast:SetHeight(8)
    fill = strip:CreateTexture(nil, "ARTWORK", nil, 2)
    fill:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
    fill:SetHeight(8)
    fill:SetColorTexture(0.5, 0.5, 0.5, 1)
    spark = strip:CreateTexture(nil, "OVERLAY", nil, 1)
    spark:SetTexture("Interface/CastingBar/UI-CastingBar-Spark")
    spark:SetBlendMode("ADD")
    spark:SetSize(14, 20)
    spark:SetPoint("CENTER", fill, "RIGHT", 0, 0)
    spark:SetAlpha(0)
    for _, t in ipairs({ fill, spark }) do -- glides between the pixels
        if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false); t:SetTexelSnappingBias(0) end
    end
    sheen = {} -- two halves, bright where they meet
    for i, side in ipairs({ "RIGHT", "LEFT" }) do
        local half = strip:CreateTexture(nil, "ARTWORK", nil, 3)
        half:SetColorTexture(1, 1, 1, 1)
        half:SetBlendMode("ADD")
        half:SetHeight(8)
        if half.SetGradient and CreateColor then
            pcall(half.SetGradient, half, "HORIZONTAL", CreateColor(1, 1, 1, i == 1 and 0 or 1), CreateColor(1, 1, 1, i == 1 and 1 or 0))
        end
        half:Hide()
        sheen[i] = { t = half, side = side }
    end

    -- no secure buttons: the bar is hidden in combat
    buffIcons = {}
    for i = 1, 7 do
        local icon = frame:CreateTexture(nil, "ARTWORK")
        icon:SetSize(BUFF_SIZE, BUFF_SIZE)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) -- cut off the icon's own rim
        local edge = frame:CreateTexture(nil, "BACKGROUND")
        edge:SetColorTexture(0, 0, 0, 0.9)
        edge:SetPoint("TOPLEFT", icon, -1, 1)
        edge:SetPoint("BOTTOMRIGHT", icon, 1, -1)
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
        buffIcons[i] = { icon = icon, edge = edge, left = left, face = { left:GetFont() }, hit = hit, count = count, none = none, burst = light, ring = halo, level = 0, x = 0, y = 0 }
    end
    local above = CreateFrame("Frame", nil, frame) -- over the row of buttons
    above:SetFrameLevel((frame:GetFrameLevel() or 1) + 20)
    local function Ghost(sublevel)
        local t = above:CreateTexture(nil, "OVERLAY", nil, sublevel)
        t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        t:Hide()
        return t
    end
    ghost, ghost2 = Ghost(1), Ghost(0)
    look = nil
    castBar.Place()
    frame:Hide()
end

-- nil until it was built
function castBar.Frame() return frame end

-- not shown yet: the row of buttons stands on it
function castBar.Build()
    if not frame then BuildFrame() end
    return frame
end

local function Solid() return look == "arcs" and (fm.db.arcOpacity or 100) / 100 or 1 end

-- set here alone, with that of the row of buttons
local function ShowAlpha()
    frame:SetAlpha(open * veil * Solid())
    local row = fm.QuickFrame and fm.QuickFrame()
    if row then row:SetAlpha(open * veil * rowLevel) end
end

-- for Zen.lua, which fades windows by these two methods
castBar.veil = {
    GetAlpha = function() return veil end,
    SetAlpha = function(_, alpha) veil = alpha; if frame then ShowAlpha() end end,
}

-- if it may be seen: option on, fishing mode on, no fight
local function Open()
    if InCombatLockdown() or not (demo or fm.mode.on and fm.db.castTimer) then return end
    if not frame then BuildFrame() end
    hideAt, closing = nil, nil
    if act and act.result and not frame:IsShown() then act = nil end -- it ended while the window was closed
    if not act and cast and cast.result then hideAt = GetTime() + KEEP.cast end -- its outcome came unseen
    Soon()
    if frame:IsShown() then return end -- on its way out: it comes back from where it is
    open, fresh, rowLevel = 0, true, 1
    blend, sheenAt, shakeAt, springAt, landed, grow, leaving, shade = nil, nil, nil, nil, nil, nil, nil, 1
    ShowAlpha()
    frame:Show()
end

-- a line that is still out stays
local function Clear()
    act, hideAt = nil, nil
    if cast and cast.result then cast = nil end
end

-- `now`: gone at once, for a fight
local function Close(now)
    Clear()
    if not (frame and frame:IsShown()) then return end
    closing = true
    if now or open == 0 then open = 0; ShowAlpha(); frame:Hide() end -- open 0: closed again before its first picture
end

---------------- Drawing

local spanWidth
-- the start of the bar, where the key casts again; none without `first`
local function DrawSpan(first, duration)
    spanWidth = first and math.min(BAR_WIDTH, first / duration * BAR_WIDTH) or nil
    if spanWidth then recast:SetWidth(spanWidth) end
end

local odds = "" -- the chance to land a hooked fish here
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
        line.from = t:GetAlpha() or 1
        line.at = GetTime()
        t:SetAlpha(0)
    end
    t:SetText(text)
end

-- in the arc look a lure and a meal have an arc and an icon of their own at the right: "lure", "food" or nil
local function OwnArc() return look == "arcs" and not demo and act and (act.kind == "lure" or act.kind == "food") and act.kind or nil end

-- part: how full, 0 to 1; outcome: "done", "failed" or nil while it runs; since, length: the bar grows by itself.
local function Draw(name, right, color, part, text, outcome, since, length)
    local about, now = demo or act or cast, GetTime()
    local own = OwnArc()
    want.own, want.ownPart, want.ownSince, want.ownLength = own, part, since, length -- it fills its own arc, that of the cast stays empty
    if own then right, color, part, since, length = odds, "grey", 0, nil, nil end -- the seconds stand at its icon (Working)
    local other = about ~= want.about
    if other or outcome ~= want.outcome then
        if fresh or not about then -- nothing began and nothing ended
        elseif outcome == "done" then sheenAt, shakeAt, seen.effect, seen.at = sheenAt or now, nil, 1, own
        elseif outcome == "failed" then shakeAt, sheenAt, seen.effect, seen.at = now, nil, 1, own
        else springAt = springAt or now end
    end
    Say(title, fm.L(name))
    Say(value, right, not other and outcome == want.outcome)
    Say(statusText, fm.L(text))
    if color ~= want.color or since ~= want.since or not since and part ~= want.part then
        blend = not fresh and { t0 = now, w = seen.w, color = { unpack(seen.color) }, ground = { unpack(seen.ground) } } or nil
    end
    want.about, want.outcome, want.color, want.part, want.since, want.length = about, outcome, color, part, since, length
    want.turn = outcome ~= nil or not about -- nothing runs: the key waits for you
end

local function ItemIcon(id) return id and fm.ItemIcon(id) end
local function ItemName(id) return id and fm.ItemName and fm.ItemName(id) end

-- as the line under the bar
local STEPS = { pole = "Equip %s", lure = "Apply %s", food = "Eat %s", eating = "Eating" }
local function StepText()
    if not ((fm.keys and fm.keys.Names()) or fm.db.rightClickCast) then return "No cast key set" end
    local step, id = fm.steps.step, fm.steps.item
    local text = step and STEPS[step] or "Cast"
    return text:find("%s", 1, true) and fm.LF(text, ItemName(id) or fm.L("it")) or text
end

-- `idle`: when that is just a cast
local function NextText(idle)
    if nextStep and nextStep ~= "cast" then return fm.LF("Next: %s", ItemName(nextID) or fm.L("it")) end
    return idle or fm.LF("Next: %s", fm.L("Cast"))
end

-- a lure, a mount or a form
local function DrawCast(elapsed, duration, unit, title_, failed)
    DrawSpan()
    if act.result == "done" then return Draw(act.name or title_, "", "good", 1, StepText(), "done") end
    if act.result == "failed" then return Draw(act.name or title_, "", "bad", elapsed / duration, failed, "failed") end
    Draw(act.name or title_, unit:format(duration - elapsed), act.kind, nil, NextText(), nil, act.start, duration)
end

-- the whole bar is the time until the buff arrives, the rest of the meal does not matter
local function DrawFood(elapsed, buffAt)
    DrawSpan()
    local name = ItemName(fm.supply.foodID) or "Food"
    if act.result == "done" then
        Draw(name, "", "good", 1, StepText(), "done")
    elseif act.result == "failed" then
        Draw(name, "", "bad", elapsed / buffAt, "Meal ended, no buff", "failed")
    else
        Draw(name, ("%.0f s"):format(buffAt - elapsed), "food", nil, NextText(), nil, act.start, buffAt)
    end
end

local function DrawIdle()
    DrawSpan()
    Draw("Ready", odds, "grey", 0, StepText())
end

-- as short as action bars write it
local function ShortKey(key)
    return (key:gsub("MOUSEWHEELUP", "WU"):gsub("MOUSEWHEELDOWN", "WD"):gsub("BUTTON", "M"):gsub("NUMPAD", "N")
        :gsub("SHIFT%-", "s-"):gsub("CTRL%-", "c-"):gsub("ALT%-", "a-"))
end

local function StepIcon(step, id)
    if step == "mount" then return act and act.icon or FISHING_ICON end
    return ItemIcon(id) or FISHING_ICON
end

-- a lure, meal or cast keeps the icon until it is over, else it is what the key does now
local function Current()
    if demo then return nil end
    if act and not act.result and act.kind == "lure" then return "lure", fm.supply.triedLure or fm.supply.lureID end
    if act and not act.result and act.kind == "food" then return "food", fm.supply.foodID end
    if act and not act.result and act.kind == "mount" then return "mount" end
    if cast and not cast.result then return nil end
    local step, id = fm.steps.step, fm.steps.item
    if step == "eating" then return "food", fm.supply.foodID end
    return step, id
end

-- where the icon or button of a due step is, from the window's top left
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

local function DrawSteps(due) -- due: look again what comes next (it reads the bags)
    local step, id = Current()
    local oldNext = nextStep
    local own = OwnArc() and not act.result
    if own then -- its icon is at the right, here is what the key does then
        if due then nextStep, nextID = fm.steps.After(step) end
        step, id = nextStep, nextID
    end
    local key = (step or "cast") .. ":" .. (id or "")
    if leaving and key ~= bigKey then return end -- one change after the other
    local changed = key ~= bigKey
    if not own and (due or changed) then nextStep, nextID = fm.steps.After(step) end
    local texture = StepIcon(step, id)
    if changed then
        local from = bigKey and Origin(step)
        local shownNow = grow and grow.texture or iconTexture
        if grow and (from or texture ~= grow.texture) then -- cut off: it fades where it is
            leaving = { t0 = GetTime(), alpha = ghost:GetAlpha() or 1 }
            ghost2:SetTexture(grow.texture)
            ghost2:SetSize(grow.size or 1, grow.size or 1)
            ghost2:ClearAllPoints()
            ghost2:SetPoint("CENTER", frame, "TOPLEFT", home.x + (grow.x or 0), home.y + (grow.y or 0))
            grow = nil
        end
        -- with nowhere to come from it grows out of the middle of the old one
        if bigKey and not fresh and (from or texture ~= shownNow) and (from or texture ~= iconTexture) then
            grow = { t0 = GetTime(), texture = texture, from = from or { x = home.x, y = home.y, size = home.size * 0.5 }, flies = from ~= nil, shade = shade }
            ghost:SetTexture(texture)
        end
        bigKey = key
    end
    if not grow then icon:SetTexture(texture); iconTexture = texture end
    if (changed or nextStep ~= oldNext) and fm.UpdateQuickRims then fm.UpdateQuickRims() end
    local keys = fm.keys and fm.keys.Names()
    keyText:SetText(keys and ShortKey(keys:match("^(.-) / ") or keys) or "")
end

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
            grow.size = motion.Lerp(from.size, home.size, motion.BackOut(p))
            grow.x, grow.y = (from.x - home.x) * rest, (from.y - home.y) * rest + (grow.flies and ARC * math.sin(math.pi * p) or 0)
            shade = motion.Lerp(grow.shade, 0.3, p)
            ghost:SetAlpha(math.min(1, p * 4))
            ghost:SetSize(grow.size, grow.size)
            ghost:ClearAllPoints()
            ghost:SetPoint("CENTER", frame, "TOPLEFT", home.x + grow.x, home.y + grow.y)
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
    local size = home.size * (q < 1 and 1 - 0.16 * math.sin(2 * math.pi * q) * (1 - q) or 1) -- in, a bit out, back
    icon:SetSize(size, size)
    if not motion.StepLight(burst, ring, home.size, landed) then landed = nil end

    if want.turn and seen.turn == 0 then turnAt = now end
    seen.turn = motion.Toward(seen.turn, want.turn and 1 or 0, dt, motion.MOVE)
    turnRing:SetAlpha(seen.turn * 0.45 * motion.Breath(now - (turnAt or now), 2.4))
end

-- in the window; shift: while it shakes, g: how far the sheen has run
local function DrawBar(shift, g)
    local w = seen.w
    fill:SetWidth(w)
    fill:SetColorTexture(seen.color[1], seen.color[2], seen.color[3], 1)
    spark:SetAlpha(seen.spark * 0.8)
    local early = fm.barColors.Get("early")
    if recast.color ~= early then recast.color = early; recast:SetColorTexture(early[1], early[2], early[3], 0.35) end
    recast:SetAlpha(seen.span)
    recast:SetShown(seen.span > 0)
    bar:SetPoint("TOPLEFT", 51 + shift, -22) -- the fill hangs on it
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

local function PartOf(now, since, length, part) return since and motion.Clamp((now - since) / length) or part or 0 end

local function ColorOf(name)
    if name == "grey" then return GREY end
    if name == "lure" or name == "food" then return fm.barColors.OfItem(name, fm.supply[name .. "ID"]) end
    return fm.barColors.Get(name)
end

local function StepBar(now, dt)
    local picking = fm.barColors.picking
    if look == "arcs" and (picking == "lure" or picking == "food") then picking = nil end -- it has an arc of its own
    if picking ~= want.picking then
        want.picking = picking
        blend = { t0 = now, w = seen.w, color = { unpack(seen.color) }, ground = { unpack(seen.ground) } }
    end
    local part = picking and 0.7 or PartOf(now, want.since, want.length, want.part)
    local name = picking or want.color
    local w, color = math.max(1, part * BAR_WIDTH), ColorOf(name)
    local ground = name == "early" and ColorOf("cast") or color -- of an empty arc: the early color is only what fills it
    if blend and not blend.length then -- the further it has to empty, the longer it takes
        blend.drop = math.max(0, blend.w - w) / BAR_WIDTH
        blend.length = motion.MOVE + DRAIN * blend.drop
    end
    local p = blend and (now - blend.t0) / blend.length or 1
    if p < 1 then
        local e = blend.drop > 0 and p * p * (3 - 2 * p) or motion.Out(p)
        w = motion.Lerp(blend.w, w, e)
        for i = 1, 3 do
            seen.color[i] = motion.Lerp(blend.color[i], color[i], e)
            seen.ground[i] = motion.Lerp(blend.ground[i], ground[i], e)
        end
    else
        blend = nil
        for i = 1, 3 do seen.color[i], seen.ground[i] = color[i], ground[i] end
    end
    seen.w = w
    seen.spark = motion.Toward(seen.spark, (want.since or demo) and part < 1 and 1 or 0, dt, motion.FADE)
    seen.span = motion.Toward(seen.span, spanWidth and 1 or 0, dt, motion.FADE)

    if not want.outcome then seen.effect = motion.Toward(seen.effect, 0, dt, motion.FADE) end -- the next thing runs
    if seen.effect == 0 then shakeAt, sheenAt = nil, nil end
    local s = shakeAt and (now - shakeAt) / motion.SHAKE or 1
    if s >= 1 then shakeAt = nil end
    local shift = s < 1 and 3 * seen.effect * math.sin(s * 6 * math.pi) * (1 - s) or 0
    local g = sheenAt and (now - sheenAt) / motion.SHEEN or 1
    if g >= 1 then sheenAt = nil end
    if look ~= "arcs" then DrawBar(shift, g) return end
    seen.part, seen.over = w > 1 and w / BAR_WIDTH or 0, want.outcome ~= nil
    seen.zone, seen.shift, seen.sheen = spanWidth and spanWidth / BAR_WIDTH, shift, g < 1 and g or nil
    seen.own, seen.ownPart, seen.outcome = want.own, want.own and PartOf(now, want.ownSince, want.ownLength, want.ownPart), want.outcome
    arcLook.Step(now, dt, seen, fresh)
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

local function StepBuffs(now, dt)
    for _, b in ipairs(buffIcons) do
        if b.key then
            b.level = motion.Toward(b.level, b.gone and 0 or 1, dt, motion.MOVE)
            b.x, b.y = motion.Glide(b.x, b.goalX, dt), motion.Glide(b.y, b.goalY, dt)
            b.grey = motion.Toward(b.grey, b.missing and 1 or 0, dt, motion.MOVE)
            b.low = motion.Toward(b.low, b.lowAt and now > b.lowAt and motion.Breath(now - b.lowAt, 1.2) or 0, dt, motion.MOVE) -- a lure about to run out breathes
            local still = b.level == 1 and b.x == b.goalX and b.y == b.goalY and b.grey == (b.missing and 1 or 0) and b.low == 0
            if not (still and b.still) then
                b.icon:SetAlpha(b.level * (1 - 0.4 * b.grey) * (1 - 0.7 * b.low))
                if b.icon.SetDesaturation then b.icon:SetDesaturation(b.grey) else b.icon:SetDesaturated(b.missing or false) end
                b.edge:SetAlpha(b.level); b.left:SetAlpha(b.level); b.hit:SetAlpha(b.level)
                b.icon:ClearAllPoints()
                b.icon:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", b.x, b.y)
            end
            b.still = still
            if not motion.StepLight(b.burst, b.ring, BUFF_SIZE, b.litAt) then b.litAt = nil end
            if b.gone and b.level == 0 then
                b.key, b.gone, b.litAt = nil, nil, nil
                b.icon:Hide(); b.edge:Hide(); b.left:Hide(); b.hit:Hide()
            end
        end
    end
end

local function StepRow(dt)
    local row = fm.QuickFrame and fm.QuickFrame()
    if not row then return end
    local clear = look ~= "arcs" or row:IsMouseOver()
    local rest = fm.db.arcFadeButtons ~= false and math.min(ROW_FAINT, Solid()) or Solid()
    local level = motion.Toward(rowLevel, clear and 1 or rest, dt, clear and motion.FADE or 0.6)
    if level ~= rowLevel then rowLevel = level; ShowAlpha() end
end

local function Animate(dt)
    local now = GetTime()
    if open ~= (closing and 0 or 1) then
        open = motion.Toward(open, closing and 0 or 1, dt, motion.FADE)
        ShowAlpha()
        if open == 0 then frame:Hide() return end
    end
    if closing then return end
    if fresh then
        seen.spark, seen.span, seen.turn = 0, spanWidth and 1 or 0, 0
        for t, line in pairs(lines) do line.at = nil; t:SetAlpha(1); line.old:SetText("") end
    end
    StepIcons(now, dt)
    StepBar(now, dt)
    StepTexts(now)
    StepBuffs(now, dt)
    StepRow(dt)
    fresh = nil
end

local RESULTS = { -- title, what to do, color
    catch = { "Catch", "", "good" },
    missed = { "No catch", "", "bad" },
    escape = { "Got away", "Skill too low", "bad" },
    early = { "Too early", "", "bad" },
}

local function DrawFinishedCast(duration)
    local seconds = cast.seconds or 0
    local r = RESULTS[cast.result] or { "Cast interrupted", "", "bad" }
    local text = r[2] ~= "" and r[2] or StepText()
    Draw(r[1], odds, r[3], math.min(1, seconds / duration), text, cast.result == "catch" and "done" or "failed")
end

local function DrawRunningCast(elapsed, duration)
    if elapsed < fm.line.FIRST then return Draw("Too early for a bite", odds, "early", nil, "Press to cast again", nil, cast.start, duration) end
    Draw("Line is out", odds, "cast", nil, NextText("Wait for the bite"), nil, cast.start, duration)
end

-- Camping buffs ("Uncommon Fishing", ...), found by name: not every spell ID is known.
local campBuffs, campAt = {}, nil -- { icon, expires, spell id }, read every second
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

-- as the game's own buffs (SecondsToTimeAbbrev)
function castBar.ShortTime(seconds)
    if seconds >= 5400 then return ("%d h"):format(math.ceil(seconds / 3600)) end
    if seconds >= 90 then return ("%d m"):format(math.ceil(seconds / 60)) end
    return ("|cffffffff%d s|r"):format(math.floor(seconds))
end

-- What works, and with the automatic on what is missing: { { step, id, texture, left = seconds or nil, ending = under 30 seconds and the
-- key will not renew it (it may not, or nothing in the bags would do), count, missing, none = and none in the
-- bags, tip = { title, state } }, ... }.
function castBar.Supplies()
    local L, LF, supply, db, list = fm.L, fm.LF, fm.supply, fm.db, {}
    local function Add(step, title, id, fallback, active, left, state)
        local count = id and fm.ItemCount(id) or 0
        list[#list + 1] = { step = step, id = id, texture = id and fm.ItemIcon(id) or fallback, left = left, count = count, missing = not active,
            none = not active and count == 0 and not (step == "food" and supply.Eating()), tip = { title, state(count) } }
    end
    supply.RefreshLure()
    local on = db.autoSupplies ~= false
    local plan = on and supply.Plan() or {}
    local needless = "none needed here"
    local function Ending(seconds, why) -- why: the reason in supply.Plan
        if not seconds or seconds >= 30 then return false end
        if not on then return true end
        local next_ = supply.Plan({ fresh = true })
        return next_[why] ~= nil and next_[why] ~= needless and not next_.hopeless
    end
    local left = supply.lureSeconds
    if left or on and fm.rod.Held() and plan.noLure ~= needless and not plan.hopeless then
        Add("lure", "Lure", left and supply.lureID or plan.lure or supply.lureID, "Interface/Icons/INV_Misc_Orb_03", left ~= nil, left, function(count)
            if left then return "|cff33ff33" .. LF("Still works for %s", fm.Duration(left)) .. "|r" end
            return count > 0 and "|cffffcc00" .. L("No lure on the pole") .. "|r" or "|cff999999" .. L("No lure in the bags") .. "|r"
        end)
    end
    local fed = supply.FoodOn()
    local foodLeft, bonus = supply.FoodTimer()
    if fed or on and fed == false and plan.noFood ~= needless and not plan.hopeless then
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
    for _, s in ipairs(list) do s.ending = Ending(s.left, s.step == "lure" and "noLure" or s.step == "food" and "noFood") end
    return list
end

-- The icon of the lure being put on or the meal being eaten: in color, with the seconds until it works.
local function Working(list)
    local kind, at = OwnArc(), nil
    if not kind or act.result == "failed" then return end
    for i, s in ipairs(list) do if s.step == kind then at = i end end
    local s = list[at]
    if act.result then
        if s then s.missing, s.none = false, false end -- on already, the game tells it a moment later
        return
    end
    if not s then
        s = { step = kind }
        table.insert(list, kind == "food" and list[1] and list[1].step == "lure" and 2 or 1, s)
    end
    local _, id = Current()
    s.id, s.texture = id or s.id, ItemIcon(id) or s.texture or act.icon or FISHING_ICON
    s.missing, s.none, s.ending = false, false, false
    s.work = math.max(0, (kind == "food" and math.min(act.ends, act.start + fm.data.FOOD_BUFF_AFTER) or act.ends) - GetTime())
end

local function DrawBuffs()
    local list = demo and demo.buffs or castBar.Supplies()
    if not demo then
        Working(list)
        EachCampBuff(function(texture, left, tip) list[#list + 1] = { texture = texture, left = left < math.huge and left or nil, tip = tip } end)
    end
    local x, last, taken = TEXT_END - WIDTH, nil, {}
    local settled = not fresh
    local shown = math.min(#list, #buffIcons)
    if look == "arcs" then arcLook.Read(list, shown) end
    for i = shown, 1, -1 do -- from the right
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
            local goalX, goalY = x, -PAD - 8
            if look == "arcs" then
                local midX, midY = arcLook.BuffPlace(s.step)
                goalX, goalY = midX + (BUFF_SIZE - frame:GetWidth()) / 2, midY + (BUFF_SIZE + frame:GetHeight()) / 2
            end
            local new = b.key ~= key
            if new then b.low, b.work = 0, nil; b.level, b.x, b.y, b.grey, b.litAt = settled and 0 or 1, goalX, goalY, s.missing and 1 or 0, nil end
            if fresh then b.level, b.x, b.y, b.grey = 1, goalX, goalY, s.missing and 1 or 0 end
            if new or fresh then b.still = nil end
            local ready = b.work and act and act.result == "done"
            if settled and not s.missing and not s.work and (new or b.missing or ready) then b.litAt = GetTime() end
            b.work = s.work
            b.key, b.gone, b.goalX, b.step, b.missing = key, nil, goalX, s.step, s.missing
            b.goalY = goalY
            if new then b.icon:SetTexture(s.texture) end
            b.lowAt = look == "window" and s.step == "lure" and s.ending and GetTime() + s.left - 30 or nil
            local below = s.left and not s.missing and castBar.ShortTime(s.left) or ""
            if s.work then below = ("|cffffffff%.0f s|r"):format(s.work) end
            if s.missing and look == "window" then below = "|cff999999" .. fm.L("Missing") .. "|r" end -- an empty arc says it by itself
            b.left:SetText(below)
            b.count:SetText((s.count or 0) > 0 and s.count or "")
            b.none:SetShown(s.none or false)
            b.hit.tip = s.tip
            b.icon:Show(); b.edge:Show(); b.left:Show(); b.hit:Show()
        end
    end
    for _, b in ipairs(buffIcons) do
        if b.key and not taken[b] and not b.gone then b.gone, b.step, b.hit.tip = true, nil, nil; HideBuffTip(b.hit) end
        if fresh and b.gone then b.level = 0 end
    end
end

local buffsAt, buffsOf
local function Update()
    if not frame or not frame:IsShown() or closing then return end
    local now = GetTime()
    if demo then
        if fresh or buffsOf ~= demo or now - buffsAt >= 0.2 then buffsAt, buffsOf = now, demo; DrawBuffs() end
        DrawSteps()
        DrawSpan(fm.line.FIRST, USUAL_LENGTH)
        return Draw("Line is out", "|cff40ff40100%|r", "cast", 0.62, "Wait for the bite")
    end
    if act and not act.result and (act.kind == "lure" or act.kind == "mount") and now > act.ends + 1 and not UnitCastingInfo("player") then
        Clear() -- its end was never told
        fm.keys.Refresh()
    end
    if hideAt and now >= hideAt then
        Clear()
        fm.keys.Refresh()
    end
    local of = act and (act.result or act) -- at once when a lure or a meal begins or ends
    local due = fresh or not buffsAt or now - buffsAt >= 0.2 or buffsOf ~= of
    if due then buffsAt, buffsOf = now, of; DrawBuffs(); ReadOdds() end
    DrawSteps(due)
    if act then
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
    DrawSpan(fm.line.FIRST, duration)
    -- the old line ends a moment before the new one is out: no failure to show
    local again = (cast.result == "early" or cast.result == "cut") and cast.seconds and now < cast.start + cast.seconds + 0.15
    if cast.result and not again then DrawFinishedCast(duration) else DrawRunningCast(now - cast.start, duration) end
end

local reported = false
local function Try(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok and not reported then reported = true; fm.Print("cast window error: " .. tostring(err)) end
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

---------------- What comes onto the bar

fm.Listen("LINE_OUT", function(record)
    cast, act = record, nil
    Open()
end)

fm.Listen("CAST_RESULT", function(_, _, _, record)
    if record == cast and not act and frame and frame:IsShown() then hideAt = GetTime() + KEEP.cast; Soon() end -- what came after it goes on
end)

local function Guid(id) return not fm.IsHidden(id) and id or nil end

local function IsMountSpell(spell)
    for _, form in pairs(fm.data.TRAVEL_FORMS) do if form.spell == spell then return true end end
    if not (C_MountJournal and C_MountJournal.GetMountFromSpell) then return false end
    local ok, id = pcall(C_MountJournal.GetMountFromSpell, spell)
    return ok and id ~= nil
end

-- The lure's own cast (about 5 s), and in fishing mode that of a mount or form; the spell tells its end apart from that of other casts.
fm.On("UNIT_SPELLCAST_START", function(caster, guid, spell)
    if caster ~= "player" or fm.IsHidden(spell) then return end
    local lure = fm.data.LURE_SPELLS[spell]
    if not lure and (not (fm.mode.on and fm.db.castTimer) or InCombatLockdown() or not IsMountSpell(spell)) then return end
    local info = { UnitCastingInfo("player") } -- name, texture third, begin and end in ms at 4 and 5
    local from, to = info[4], info[5]
    if fm.IsHidden(from) or fm.IsHidden(to) or not (from and to) then return end
    act = { kind = lure and "lure" or "mount", guid = Guid(guid), spell = spell, name = info[1], icon = info[3], start = from / 1000, ends = to / 1000 }
    Open()
end)

-- the lure is on, the meal is eaten (the short sound of a recipe learned)
local function ReadySound()
    if fm.mode.on and fm.db.alertSound ~= false and PlaySound then pcall(PlaySound, 73919) end
end

for event, result in pairs({ UNIT_SPELLCAST_SUCCEEDED = "done", UNIT_SPELLCAST_INTERRUPTED = "failed",
    UNIT_SPELLCAST_FAILED = "failed" }) do
    fm.On(event, function(caster, guid, spell)
        local running = act and (act.kind == "lure" or act.kind == "mount") and not act.result
        if caster == "player" and running and not fm.IsHidden(spell) and act.spell == spell
            and (not act.guid or not Guid(guid) or act.guid == guid) then -- pressed again while it runs: only that second one fails
            act.result, act.stopped, hideAt = result, GetTime(), GetTime() + KEEP[act.kind]
            if act.kind == "lure" and result == "done" then ReadySound() end
            Soon()
        end
    end)
end

-- The "Food" aura carries the whole meal: its length is the bar.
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
    if cast and not cast.result and not cast.stopped then return end
    local left = fm.supply.FoodTimer()
    if left and left >= 30 then -- the buff is there (an old one about to run out is being renewed)
        if act and act.kind == "food" and not act.result then
            act.result, hideAt = "done", GetTime() + KEEP.food
            ReadySound()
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

function castBar.Apply()
    if demo or fm.mode.on and fm.db.castTimer then Open() else Close() end
end

function castBar.Demo(on)
    if on == (demo ~= nil) then return end
    if act and act.result then act = nil end
    demo = on and { buffs = {
        { step = "lure", id = 6532, texture = ItemIcon(6532), left = 400, count = 7 },
        { step = "food", id = 13930, texture = ItemIcon(13930), left = 720, count = 12 },
        { step = "walk", texture = ItemIcon(fm.steps.WALK_POTION), left = 540, count = 4 },
    } } or nil
    for i, buff in ipairs(demo and fm.data.CAMP_BUFFS or {}) do
        table.insert(demo.buffs, { texture = C_Spell.GetSpellTexture(buff[1]), left = 3600 * i, tip = buff[1] })
    end
    castBar.Apply()
    Soon()
end

fm.WhenMode(castBar.Apply)
fm.On("PLAYER_REGEN_ENABLED", function() castBar.Place(); castBar.Apply() end)
fm.On("PLAYER_REGEN_DISABLED", function() demo = nil; KeepPlace(); Close(true) end)

-- /pf meter, /pf meter reset
function castBar.Toggle(arg)
    if arg ~= "reset" then
        fm.db.castTimer = not fm.db.castTimer
        castBar.Apply()
        fm.Print(fm.db.castTimer and "The cast window is shown while you fish." or "The cast window stays hidden.")
        return
    end
    fm.char.timerPos, fm.char.zenTimerPos = nil, nil
    castBar.Place()
    fm.Print("The cast window is back in its place.")
end

