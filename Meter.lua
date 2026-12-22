-- Cast bar: the window with the running cast and its bite span (Line.lua measures both), what the cast key does now
-- and next (Steps.lua), a lure being put on, a meal, an opened container and the fishing buffs under it.
-- ASCII text only: the game font draws squares for other characters.

local _, fm = ...
local castBar = {}
fm.castBar = castBar

local USUAL_LENGTH = 22    -- seconds on the bar when the game does not tell how long the line stays out
local KEEP = { cast = 4, lure = 2, food = 3, open = 4, mount = 2 } -- seconds an outcome stays before the bar is idle again
local FISHING_ICON = "Interface/Icons/Trade_Fishing"
local ICON_SIZE = 36
local ICON_MID = 8 + ICON_SIZE / 2 -- the big icon's middle, from the window's left and top
local PAD = 12 -- the border's distance around the window
local WIDTH, SLIM = 280, 224 -- the window with and without a next action (its column on the left)
local RESIZE = 0.15          -- seconds to widen or narrow
local BAR_WIDTH = 163
local TEXT_END = 51 + BAR_WIDTH -- where the middle column ends, from the window's left
local NEXT = { size = 36, x = -30, y = -26 } -- the small next icon: size and middle from the window's top left
local FLY = 0.35 -- seconds a due lure or meal takes from the buff row to its new place
local GROW, POP = 0.22, 0.12 -- seconds: the small icon flies into the big one; the next small one pops up
local FLASH, ARC = 0.25, 16  -- seconds of light where it lands, height of its flight
local DEFAULT_POS = { "CENTER", "CENTER", 0, -160 }

local cast        -- the cast on the bar, a record of Line.lua; nil when its outcome has been shown
local act         -- lure cast, mount cast or meal shown on the bar: { kind, start, ends, result, ... }
local hideAt      -- GetTime() at which the bar disappears
local bigKey, smallKey, smallSince, grow, landed -- what the two icons show, and the running animation
local burst, ring -- the light where the icon lands
local opened = 0  -- 0 narrow, 1 wide
local DRAIN = 0.25 -- seconds the bar takes to run back when the line is cast again
local filled, drain = 1, nil -- the fill's width, and the running back { from, t0 }
local windowBorder -- it alone grows to the left for the next column; icon and text never move
local Flying, Origin
local buffAt, flyIn = {}, nil -- where the lure and food buff icons stand; the small icon on its way from there

local frame, icon, iconEdge, keyText, small, nextMark, ghost, bar, fill, band, recast, title, value, statusText
local buffIcons    -- active fishing buffs under the bar
local BUFF_SIZE, BUFF_GAP = 20, 12
local buffTip      -- own tooltip: the game's one is hidden with the interface in immersion mode

local function ShowBuffTip(self)
    if not self.tip then return end
    if not buffTip then
        buffTip = CreateFrame("GameTooltip", "PylosFishingBuffTooltip", fm.Root(), "GameTooltipTemplate")
        buffTip:SetFrameStrata("TOOLTIP")
    end
    buffTip:SetOwner(self, "ANCHOR_RIGHT")
    if type(self.tip) == "table" then -- a missing buff: the item the key will use
        if self.tip.item then pcall(buffTip.SetItemByID, buffTip, self.tip.item) else buffTip:SetText(fm.L(self.tip.name)) end
    elseif self.tip == "pole" then
        pcall(buffTip.SetInventoryItem, buffTip, "player", 16) -- the lure is an enchant on the pole
    else
        local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, self.tip)
        local instance = ok and aura and not fm.IsHidden(aura) and aura.auraInstanceID
        if not (instance and pcall(buffTip.SetUnitBuffByAuraInstanceID, buffTip, "player", instance)) then
            pcall(buffTip.SetSpellByID, buffTip, self.tip)
        end
    end
    buffTip:Show()
end

local function HideBuffTip(self)
    if buffTip and buffTip:GetOwner() == self then buffTip:Hide() end
end


local COLORS = {
    blue = { 0.4, 0.7, 1 }, green = { 0.2, 0.9, 0.3 }, red = { 0.9, 0.3, 0.2 }, grey = { 0.5, 0.5, 0.5 },
    -- blue: running, green: click now or done, red: went wrong, grey: waiting for you
}

--------------------------------------------------------------------
-- The frame
--------------------------------------------------------------------

-- the places are saved for the wide window; the frame is its right, always shown part
local function Shift(point)
    if point:find("RIGHT") then return 0 end
    return point:find("LEFT") and WIDTH - SLIM or (WIDTH - SLIM) / 2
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
    if fm.PlaceQuickBar then fm.PlaceQuickBar() end -- the quick buttons stand on it
end

local function BuildFrame()
    frame = CreateFrame("Frame", "PylosFishingCastBar", fm.Root(), BackdropTemplateMixin and "BackdropTemplate" or nil)
    opened = 0
    -- above all windows; only the catch effects (FULLSCREEN_DIALOG, they run around it) and tooltips are higher
    frame:SetFrameStrata("FULLSCREEN")
    frame:SetSize(SLIM, 52)
    fm.MakeDraggable(frame)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:SetScript("OnDragStop", KeepPlace)
    windowBorder = fm.BorderAround and fm.BorderAround(frame, PAD)

    -- every phase has the same parts and the same height: title, one value on the right,
    -- the bar, one white line
    -- the big icon is what the key does now, the small one (in its own place) what the
    -- press after that does
    icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetSize(ICON_SIZE, ICON_SIZE)
    icon:SetPoint("TOPLEFT", 8, -8)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    iconEdge = frame:CreateTexture(nil, "BACKGROUND")
    iconEdge:SetPoint("TOPLEFT", icon, -1, 1)
    iconEdge:SetPoint("BOTTOMRIGHT", icon, 1, -1)
    keyText = frame:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    keyText:SetPoint("TOPRIGHT", icon, "TOPRIGHT", -1, -2)
    ghost = frame:CreateTexture(nil, "OVERLAY", nil, 3)
    ghost:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    ghost:Hide()
    local function Light(path, sublevel)
        local t = frame:CreateTexture(nil, "OVERLAY", nil, sublevel)
        t:SetTexture(path)
        t:SetBlendMode("ADD")
        t:SetPoint("CENTER", icon, "CENTER", 0, 0)
        t:Hide()
        return t
    end
    burst = Light("Interface/Cooldown/star4", 4)
    ring = Light("Interface/Buttons/UI-ActionButton-Border", 5)
    ring:SetVertexColor(1, 0.82, 0.2, 1)
    small = frame:CreateTexture(nil, "ARTWORK")
    small:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    small:SetPoint("CENTER", frame, "TOPLEFT", NEXT.x, NEXT.y)
    -- darker and paler: not to be taken for what the key does now
    small:SetDesaturation(0.35)
    small:SetVertexColor(0.65, 0.65, 0.65)
    small:Hide()
    -- "Next" where the current icon has its key
    local tag = frame:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    tag:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
    tag:SetPoint("TOPRIGHT", small, "TOPRIGHT", -1, -2)
    tag:SetText(fm.L("Next"))
    tag:Hide()
    nextMark = { tag = tag, text = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall") }
    nextMark.text:SetText(">")
    nextMark.text:SetPoint("CENTER", frame, "TOPLEFT", -2, NEXT.y)
    nextMark.text:Hide()
    bigKey, smallKey, grow, landed, flyIn = nil, nil, nil, nil, nil
    buffAt = {}

    value = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    value:SetPoint("TOPRIGHT", TEXT_END - SLIM, -8)
    title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", 51, -8)
    title:SetPoint("RIGHT", value, "LEFT", -6, 0)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)

    bar = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    bar:SetPoint("TOPLEFT", 51, -22)
    bar:SetSize(BAR_WIDTH, 8)
    bar:SetColorTexture(0.15, 0.15, 0.15, 1)
    band = frame:CreateTexture(nil, "ARTWORK", nil, 1)
    band:SetHeight(8)
    band:SetColorTexture(0.2, 0.9, 0.3, 0.35)
    recast = frame:CreateTexture(nil, "ARTWORK", nil, 1)
    recast:SetPoint("LEFT", bar)
    recast:SetHeight(8)
    recast:SetColorTexture(1, 0.82, 0.1, 0.35)
    fill = frame:CreateTexture(nil, "ARTWORK", nil, 2)
    fill:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
    fill:SetHeight(8)

    statusText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusText:SetPoint("TOPLEFT", 51, -35)
    statusText:SetWidth(BAR_WIDTH)
    statusText:SetJustifyH("LEFT")
    statusText:SetWordWrap(false)
    -- textures with a plain hover frame, no secure buttons: the bar is hidden in combat
    buffIcons = {}
    for i = 1, 5 do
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
        icon:Hide(); edge:Hide(); left:Hide(); hit:Hide()
        buffIcons[i] = { icon = icon, edge = edge, left = left, hit = hit }
    end
    castBar.Place()
    frame:Hide()
end

-- The bar window (nil until it was built); Flight.lua anchors its effects to it.
function castBar.Frame() return frame end

-- the window built without being shown, for the quick buttons that stand on it (BuffIcons.lua)
function castBar.Border() return windowBorder end -- the frame of the stone and bronze around the window

function castBar.Build()
    if not frame then BuildFrame() end
    return frame
end

-- Opens the window if it may be seen: option on, fishing mode on, no fight.
local function Open()
    if InCombatLockdown() or not (fm.mode.on and fm.db.castTimer) then return end
    if not frame then BuildFrame() end
    hideAt = nil
    if not act and cast and cast.result then hideAt = GetTime() + KEEP.cast end -- its outcome came unseen
    frame:Show()
end

-- Forgets the lure, meal or outcome on the bar; a line that is still out stays.
local function Clear()
    act, hideAt = nil, nil
    if cast and cast.result then cast = nil end
end

local function Close()
    Clear()
    if frame then frame:Hide() end
end

--------------------------------------------------------------------
-- Drawing
--------------------------------------------------------------------

local function Paint(colorName)
    local c = COLORS[colorName]
    fill:SetColorTexture(c[1], c[2], c[3], 1)
end

-- The pale stretches of the bar: green where a bite can come, yellow before it, where the key casts again. None without `first`.
local function DrawSpan(first, last, duration)
    band:SetShown(first ~= nil)
    recast:SetShown(first ~= nil and fm.db.recastEarly ~= false)
    if not first then return end
    local perSecond = BAR_WIDTH / duration
    local from, to = math.min(BAR_WIDTH, first * perSecond), math.min(BAR_WIDTH, (last or duration) * perSecond)
    band:SetPoint("LEFT", bar, "LEFT", from, 0)
    band:SetWidth(math.max(2, to - from))
    recast:SetWidth(from)
end

-- One picture of the window: title, the value on the right, bar color and how full (0 to 1), the line below.
local function Draw(name, right, color, part, text)
    title:SetText(fm.L(name))
    value:SetText(right)
    Paint(color)
    filled = math.max(1, part * BAR_WIDTH)
    if not drain then fill:SetWidth(filled) end -- else Animate runs it back
    statusText:SetText(fm.L(text))
end

local function ItemIcon(id) return id and fm.ItemIcon(id) end
local function ItemName(id) return id and fm.ItemName and fm.ItemName(id) end

local function DrawLure(elapsed, duration)
    DrawSpan()
    local right, color, part, text = ("%.0f s"):format(duration - elapsed), "blue", elapsed / duration, ""
    if act.result == "done" then right, color, part = "", "green", 1
    elseif act.result == "failed" then right, color, text = "", "red", "Lure interrupted" end
    Draw(act.name or "Lure", right, color, part, text)
end

-- a mount, or the form chosen as mount, being cast
local function DrawMount(elapsed, duration)
    DrawSpan()
    local right, color, part, text = ("%.1f s"):format(duration - elapsed), "blue", elapsed / duration, ""
    if act.result == "done" then right, color, part = "", "green", 1
    elseif act.result == "failed" then right, color, text = "", "red", "Mount interrupted" end
    Draw(act.name or "Mount", right, color, part, text)
end

-- Meal: the whole bar is the time until the buff arrives, the rest of the meal does not matter; then the bar
-- goes back to idle.
local function DrawFood(elapsed, buffAt)
    DrawSpan()
    local name = ItemName(fm.supply.foodID) or "Food"
    if act.result == "done" then
        Draw(name, "", "red", 1, "Meal ended, no buff")
    else
        Draw(name, ("%.0f s"):format(buffAt - elapsed), "blue", elapsed / buffAt, "")
    end
end

-- A container was opened: the window says so for a moment.
local function DrawOpened()
    DrawSpan()
    Draw(act.name or "Container", "", "green", 1, fm.steps.step == "open" and "One more to open" or "")
end

-- between casts the window stays and says what the key does next (Steps.lua)
local STEPS = { pole = "Equip %s", choose = "Choose a pole", lure = "Apply %s", food = "Eat %s", open = "Open %s",
    eating = "Eating" }
local function DrawIdle()
    DrawSpan()
    local step, id = fm.steps.step, fm.steps.item
    local text = step and STEPS[step] or ""
    if text:find("%s", 1, true) then text = fm.LF(text, ItemName(id) or fm.L("it")) end
    if not ((fm.keys and fm.keys.Names()) or fm.db.rightClickCast) then text = "No cast key set" end
    Draw("Ready", "", "grey", 0, text)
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

-- a caught container's card (Flight.lua) flies to the icon that stands for it; until it
-- arrived, that icon waits
function Flying(key)
    local id = key and tonumber(key:match("^open:(%d+)$"))
    local since = id and fm.flying and fm.flying[id]
    return since and GetTime() - since < 4 or false
end

-- where that icon is, in UIParent coordinates, and how big
function castBar.Target(id)
    if not (frame and frame:IsShown()) then return end
    local key, x, y, size = "open:" .. id
    if bigKey == key then x, y, size = ICON_MID, -ICON_MID, ICON_SIZE
    elseif smallKey == key then x, y, size = NEXT.x, NEXT.y, NEXT.size end
    local left, top = frame:GetLeft(), frame:GetTop()
    if not (x and left and top) then return end
    local k = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    return (left + x) * k, (top + y) * k, size * k
end

-- a lure or meal that falls due moves up from its buff icon under the bar
function Origin(step)
    local at = buffAt[step]
    if at then return { x = at, y = -52 - PAD + 3 - BUFF_SIZE / 2, size = BUFF_SIZE, t0 = GetTime() } end
end

local function DrawSteps()
    local step, id = Current()
    local key = (step or "cast") .. ":" .. (id or "")
    local nextStep, nextID
    if fm.steps then nextStep, nextID = fm.steps.After(step) end
    local nextKey = nextStep and (nextStep .. ":" .. (nextID or ""))
    local texture = StepIcon(step, id)
    if key ~= bigKey then
        if grow then -- the last change was still on its way: it has arrived, or an older icon would show again
            icon:SetTexture(grow.texture)
            icon:SetVertexColor(1, 1, 1)
            grow = nil
        end
        if key == smallKey then -- the one that waited moves up
            grow = { t0 = GetTime(), texture = texture }
            flyIn = nil
            ghost:SetTexture(texture)
            smallSince = grow.t0 + GROW
        else
            local from = bigKey and Origin(step)
            if from then -- straight from the buff row into the big icon
                grow = { t0 = from.t0, texture = texture, from = from }
                ghost:SetTexture(texture)
            else
                icon:SetTexture(texture)
                icon:SetVertexColor(1, 1, 1)
                grow = nil
            end
        end
        bigKey = key
    elseif not grow then
        icon:SetTexture(texture)
    end
    if nextKey ~= smallKey then
        flyIn = nextStep and Origin(nextStep) or nil
        smallKey = nextKey
        smallSince = grow and grow.t0 + GROW or GetTime()
    end
    if nextStep then small:SetTexture(StepIcon(nextStep, nextID)) end
    if step == "open" then iconEdge:SetColorTexture(1, 0.82, 0, 1) else iconEdge:SetColorTexture(0, 0, 0, 1) end
    local keys = fm.keys and fm.keys.Names()
    keyText:SetText(keys and ShortKey(keys:match("^(.-) / ") or keys) or "")
end

-- Every frame: the small icon flies and grows into the big one, then the next one pops up.
local function Animate(elapsed)
    local now = GetTime()
    icon:SetAlpha(Flying(bigKey) and 0 or 1)
    if drain then
        local p = math.min(1, (now - drain.t0) / DRAIN)
        local left = (1 - p) * (1 - p)
        fill:SetWidth(filled + (drain.from - filled) * left)
        if p >= 1 then drain = nil end
    end
    local source = NEXT -- where the next icon flies from
    local goal = smallKey and 1 or 0
    if opened ~= goal then -- widen for a next action, narrow without one
        local step = (elapsed or 0) / RESIZE
        opened = goal == 1 and math.min(1, opened + step) or math.max(0, opened - step)
        local extra = (WIDTH - SLIM) * opened * (2 - opened)
        if windowBorder then windowBorder:SetPoint("TOPLEFT", frame, "TOPLEFT", -PAD - extra, PAD) end
        frame:SetHitRectInsets(-extra, 0, 0, 0) -- the column drags the window too
    end
    if grow then
        local p = math.max(0, (now - grow.t0) / GROW)
        if p >= 1 then
            icon:SetTexture(grow.texture)
            icon:SetVertexColor(1, 1, 1)
            ghost:Hide()
            grow, landed = nil, now
        else
            local back = p - 1
            local ease = 1 + 2.7 * back * back * back + 1.7 * back * back -- shoots past its size and settles
            local travel = 1 - back * back
            local src = grow.from or source
            local size = src.size + (ICON_SIZE - src.size) * ease
            local shade = 1 - 0.7 * p -- the old icon sinks into the dark
            icon:SetVertexColor(shade, shade, shade)
            ghost:SetSize(size, size)
            -- the colour comes back on the way up (a buff from the row below has it already)
            local dim = grow.from and 0 or 1 - math.min(1, p)
            ghost:SetDesaturation(0.35 * dim)
            ghost:SetVertexColor(1 - 0.35 * dim, 1 - 0.35 * dim, 1 - 0.35 * dim)
            ghost:ClearAllPoints()
            ghost:SetPoint("CENTER", icon, "CENTER", (src.x - ICON_MID) * (1 - travel),
                (src.y + ICON_MID) * (1 - travel) + ARC * math.sin(math.pi * p))
            ghost:Show()
        end
    else
        ghost:Hide()
    end
    local f = landed and (now - landed) / FLASH or 1
    if f < 1 then -- a burst that turns and a golden rim that spreads, both fading
        local out = 1 - (1 - f) * (1 - f)
        burst:SetSize(50 + 50 * out, 50 + 50 * out)
        burst:SetRotation(out * 1.2)
        burst:SetAlpha(1 - f)
        burst:Show()
        ring:SetSize(62 + 36 * out, 62 + 36 * out)
        ring:SetAlpha(1 - f)
        ring:Show()
    else
        burst:Hide(); ring:Hide()
    end
    local q = smallKey and math.min(1, (now - smallSince) / POP) or 0
    local fly = flyIn and math.max(0, (now - flyIn.t0) / FLY)
    if fly and fly >= 1 then flyIn, fly = nil, nil end
    local shown = smallKey and (fly or (q > 0 and opened > 0.8)) and true or false -- not outside the narrow window
    small:SetShown(shown)
    nextMark.text:SetShown(shown and not fly)
    nextMark.tag:SetShown(shown and not fly and not Flying(smallKey))
    if not shown then return end
    local x, y, size = NEXT.x, NEXT.y, NEXT.size * (q < 1 and q * (1.6 - 0.6 * q) or 1)
    if fly then
        local e = fly * fly * (3 - 2 * fly)
        x, y = flyIn.x + (NEXT.x - flyIn.x) * e, flyIn.y + (NEXT.y - flyIn.y) * e + ARC * math.sin(math.pi * fly)
        size = flyIn.size + (NEXT.size - flyIn.size) * e
    end
    small:SetAlpha(Flying(smallKey) and 0 or 1)
    small:SetSize(size, size)
    small:ClearAllPoints()
    small:SetPoint("CENTER", frame, "TOPLEFT", x, y)
end

local RESULTS = { -- result of a fishing cast -> title, what to do, color
    catch = { "Catch", "", "green" },
    missed = { "No catch", "", "red" },
    escape = { "Got away", "Skill too low", "red" },
    early = { "Too early", "", "red" },
}

local function DrawFinishedCast(duration)
    local seconds = cast.seconds or 0
    local r = RESULTS[cast.result] or { "Cast interrupted", "", "grey" }
    Draw(r[1], ("%.1f s"):format(seconds), r[3], math.min(1, seconds / duration), r[2])
end

local function DrawRunningCast(elapsed, duration, first, last, known)
    local biting = elapsed >= first and elapsed <= (last or duration)
    local hint = last and "" or fm.LF("Still learning, %d/%d", known, fm.line.NEEDED)
    Draw("Line is out", ("%.1f s"):format(elapsed), biting and "green" or "blue", math.min(1, elapsed / duration), hint)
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

-- lure, food buff, water walking and the camping buffs with their time left, only
-- the active ones
local function ShortTime(seconds) -- the rule of the game's own buffs (SecondsToTimeAbbrev): seconds below 90, then
    if seconds >= 5400 then return ("%d h"):format(math.ceil(seconds / 3600)) end -- rounded up
    if seconds >= 90 then return ("%d m"):format(math.ceil(seconds / 60)) end
    return ("|cffffffff%d s|r"):format(math.floor(seconds))
end

-- is a lure or meal up there, as the action now or the next one
local function MovedUp(step)
    local prefix = step .. ":"
    local function Is(key) return key and key:sub(1, #prefix) == prefix end
    return Is(bigKey) or Is(smallKey)
end

local function DrawBuffs()
    local n = 0
    local function Add(texture, left, tip, missing) -- missing: greyed with a red "!"
        n = n + 1
        local b = buffIcons[n]
        if not b then return end
        b.icon:SetTexture(texture)
        b.left:SetText(missing and "|cffff4040!|r" or left and left < math.huge and ShortTime(left) or "")
        b.icon:SetDesaturated(missing and true or false)
        b.hit.tip = tip
        -- the lure about to run out blinks
        local alpha = tip == "pole" and left < 30 and GetTime() % 0.8 < 0.4 and 0.2 or 1
        b.icon:SetAlpha(alpha); b.edge:SetAlpha(alpha)
        b.icon:Show(); b.edge:Show(); b.left:Show(); b.hit:Show()
    end
    buffAt = {}
    local places = {}
    local plan = fm.supply.Plan()
    if fm.supply.lureSeconds then
        places.lure = n + 1
        Add(fm.ItemIcon(fm.supply.lureID) or "Interface/Icons/INV_Misc_Orb_03", fm.supply.lureSeconds, "pole")
    elseif fm.db.keyPrepares ~= false and fm.db.autoLure ~= false and plan.noLure ~= "none needed here" then -- one is needed: show that it is not there
        local id = plan.newLure or fm.supply.lureID
        places.lure = n + 1
        Add(fm.ItemIcon(id) or "Interface/Icons/INV_Misc_Orb_03", nil, { item = id, name = "No lure" }, true)
    end
    local food = fm.supply.FoodTimer()
    if food then
        places.food = n + 1
        Add(fm.ItemIcon(fm.supply.foodID) or "Interface/Icons/INV_Misc_Food_14", food, fm.data.FOOD_BUFF)
    elseif fm.db.keyPrepares ~= false and fm.db.autoFood ~= false and fm.supply.FoodOn() == false and plan.noFood ~= "none needed here" then
        local id = plan.newFood or fm.supply.foodID
        places.food = n + 1
        Add(fm.ItemIcon(id) or "Interface/Icons/INV_Misc_Food_14", nil, { item = id, name = "No food buff" }, true)
    end
    local walk = fm.supply.WaterWalk()
    local drinkIcon = fm.ItemIcon(fm.steps.WALK_POTION) or "Interface/Icons/INV_Potion_08"
    if walk and walk > 0 then
        places.walk = n + 1
        Add(drinkIcon, walk, 11319)
    elseif walk == 0 and fm.db.keyPrepares ~= false and fm.db.autoWalk == true then -- the key would drink one: show that it is not there
        places.walk = n + 1
        Add(drinkIcon, nil, { item = fm.steps.WALK_POTION, name = "No water walking" }, true)
    end
    EachCampBuff(Add)
    n = math.min(n, #buffIcons)
    for step, i in pairs(places) do buffAt[step] = TEXT_END - BUFF_SIZE / 2 - (n - i) * (BUFF_SIZE + BUFF_GAP) end
    for i, b in ipairs(buffIcons) do
        if i > n then
            b.icon:Hide(); b.edge:Hide(); b.left:Hide(); b.hit:Hide()
        else -- the row sits under the window, flush with the bar's end
            b.icon:ClearAllPoints()
            b.icon:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", TEXT_END - SLIM - (n - i) * (BUFF_SIZE + BUFF_GAP), 3 - PAD)
        end
    end
    for step, i in pairs(places) do -- it moved up: its place under the bar stays empty meanwhile
        local b = buffIcons[i]
        if b and MovedUp(step) then b.icon:Hide(); b.edge:Hide(); b.left:Hide(); b.hit:Hide() end
    end
end

local buffsAt -- when the buff row was drawn last
local function Update()
    if not frame or not frame:IsShown() then return end
    local now = GetTime()
    if hideAt and now >= hideAt then
        Clear()
        fm.keys.Refresh() -- the bar is idle: a waiting container is next
    end
    -- five times a second is enough for the times and the blink; it ranks the bags when a lure or meal is missing
    if not buffsAt or now - buffsAt >= 0.2 then buffsAt = now; DrawBuffs() end
    DrawSteps()
    if act then
        if act.kind == "open" then DrawOpened() return end
        local duration = math.max(0.1, act.ends - act.start)
        if act.kind == "food" then duration = math.min(duration, fm.data.FOOD_BUFF_AFTER) end
        local elapsed = math.max(0, math.min(now - act.start, duration))
        if act.kind == "lure" then DrawLure(elapsed, duration)
        elseif act.kind == "mount" then DrawMount(elapsed, duration)
        else DrawFood(elapsed, duration) end
        return
    end
    if not cast then DrawIdle() return end
    local duration = cast.duration or USUAL_LENGTH
    local first, last, known = fm.line.BiteSpan()
    DrawSpan(first, last, duration)
    if cast.result then DrawFinishedCast(duration) else DrawRunningCast(now - cast.start, duration, first, last, known) end
end

local elapsedSum = 0
local reported = false -- a drawing error is said once, not swallowed
local function Try(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok and not reported then reported = true; fm.Print("cast bar error: " .. tostring(err)) end
end
CreateFrame("Frame"):SetScript("OnUpdate", function(_, elapsed)
    if frame and frame:IsShown() and small then Try(Animate, elapsed) end
    elapsedSum = elapsedSum + elapsed
    if elapsedSum < 0.05 then return end
    elapsedSum = 0
    Try(Update)
end)

--------------------------------------------------------------------
-- What comes onto the bar
--------------------------------------------------------------------

fm.Listen("LINE_OUT", function(record)
    cast, act = record, nil -- fishing takes over the bar
    -- cast again over a full bar: it runs back instead of jumping
    if frame and frame:IsShown() then drain = { from = filled, t0 = GetTime() } end
    Open()
end)

fm.Listen("CAST_RESULT", function(_, _, _, record)
    if record == cast and frame and frame:IsShown() then hideAt = GetTime() + KEEP.cast end
end)

-- The lure's own cast, about 5 s; the spell tells its end apart from that of other casts.
fm.On("UNIT_SPELLCAST_START", function(caster, _, spell)
    if caster ~= "player" or fm.IsHidden(spell) or not fm.data.LURE_SPELLS[spell] then return end
    local info = { UnitCastingInfo("player") } -- name first, begin and end in ms at 4 and 5
    local from, to = info[4], info[5]
    if fm.IsHidden(from) or fm.IsHidden(to) or not (from and to) then return end
    act = { kind = "lure", spell = spell, name = info[1], start = from / 1000, ends = to / 1000 }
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

fm.On("UNIT_SPELLCAST_START", function(caster, _, spell)
    if caster ~= "player" or fm.IsHidden(spell) or not (fm.mode.on and fm.db.castTimer) or InCombatLockdown() then return end
    if (cast and not cast.result) or not IsMountSpell(spell) then return end
    local info = { UnitCastingInfo("player") } -- name first, texture third, begin and end in ms at 4 and 5
    local from, to = info[4], info[5]
    if fm.IsHidden(from) or fm.IsHidden(to) or not (from and to) then return end
    act = { kind = "mount", spell = spell, name = info[1], icon = info[3], start = from / 1000, ends = to / 1000 }
    Open()
end)

for event, result in pairs({ UNIT_SPELLCAST_SUCCEEDED = "done", UNIT_SPELLCAST_INTERRUPTED = "failed",
    UNIT_SPELLCAST_FAILED = "failed" }) do
    fm.On(event, function(caster, _, spell)
        local running = act and (act.kind == "lure" or act.kind == "mount") and not act.result
        if caster == "player" and running and not fm.IsHidden(spell) and act.spell == spell then
            act.result, hideAt = result, GetTime() + KEEP[act.kind]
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
        if act and act.kind == "food" then Clear() end
        return
    end
    local aura = FoodAura()
    if aura and (aura.duration or 0) > 0 then
        if not act or act.kind ~= "food" or act.ends ~= aura.expirationTime then
            act = { kind = "food", start = aura.expirationTime - aura.duration, ends = aura.expirationTime }
            Open()
        end
    elseif act and act.kind == "food" and not act.result then
        act.result = "done"
        hideAt = GetTime() + KEEP.food
    end
end)

-- A container came open (cast key, Open button or by hand): the bar tells you to cast again.
fm.Listen("CONTAINER_OPENED", function(cid)
    if cast and not cast.result then return end -- a fishing cast in progress owns the bar
    bigKey = nil -- the next of the same kind moves up anew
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
fm.On("PLAYER_REGEN_DISABLED", Close) -- out of the way while fighting

-- /pf meter switches the bar, /pf meter reset forgets the bite times and where the bar stood
function castBar.Toggle(arg)
    if arg ~= "reset" then
        fm.db.castTimer = not fm.db.castTimer
        castBar.Apply()
        fm.Print(fm.db.castTimer and "The cast bar is shown while you fish." or "The cast bar stays hidden.")
        return
    end
    fm.line.ForgetBites()
    fm.char.timerPos, fm.char.zenTimerPos = nil, nil
    castBar.Place()
    fm.Print("Bite times forgotten, the cast bar is back in its place.")
end
