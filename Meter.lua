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
local GROW = 0.22 -- seconds a due lure, meal or draught flies from its icon into the big one
local FLASH, ARC = 0.25, 16  -- seconds of light where it lands, height of its flight
local DEFAULT_POS = { "CENTER", "CENTER", 0, -160 }

local cast        -- the cast on the bar, a record of Line.lua; nil when its outcome has been shown
local act         -- lure cast, mount cast or meal shown on the bar: { kind, start, ends, result, ... }
local hideAt      -- GetTime() at which the bar disappears
local bigKey, grow, landed -- what the big icon shows, and the running animation
local nextStep, nextID -- what the press after that does
local haul -- the catch on the bar: { id = the most valuable item, value, kinds = { [id] = true }, n = how many kinds }
local burst, ring -- the light where the icon lands
local DRAIN = 0.25 -- seconds the bar takes to run back when the line is cast again
local filled, drain = 1, nil -- the fill's width, and the running back { from, t0 }

local frame, icon, iconEdge, keyText, ghost, bar, fill, recast, title, value, statusText
local buffIcons    -- what works or is missing, under the bar
local BUFF_SIZE, BUFF_GAP = 20, 12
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
    icon:SetPoint("TOPLEFT", 8, -8)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    iconEdge = frame:CreateTexture(nil, "BACKGROUND")
    iconEdge:SetPoint("TOPLEFT", icon, -1, 1)
    iconEdge:SetPoint("BOTTOMRIGHT", icon, 1, -1)
    keyText = frame:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    keyText:SetPoint("TOPRIGHT", icon, "TOPRIGHT", -1, -2)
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
    bigKey, grow, landed = nil, nil, nil

    value = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    value:SetPoint("TOPRIGHT", TEXT_END - WIDTH, -8)
    title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", 51, -8)
    title:SetPoint("RIGHT", value, "LEFT", -6, 0)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)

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

    statusText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusText:SetPoint("TOPLEFT", 51, -35)
    statusText:SetWidth(BAR_WIDTH)
    statusText:SetJustifyH("LEFT")
    statusText:SetWordWrap(false)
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
        buffIcons[i] = { icon = icon, edge = edge, left = left, hit = hit, count = count, none = none }
    end
    local above = CreateFrame("Frame", nil, frame) -- over the row of buttons, where the flying icon starts
    above:SetFrameLevel((frame:GetFrameLevel() or 1) + 20)
    ghost = above:CreateTexture(nil, "OVERLAY")
    ghost:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    ghost:Hide()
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
    if frame and frame:IsShown() then frame:Hide() end
end

--------------------------------------------------------------------
-- Drawing
--------------------------------------------------------------------

local function Paint(colorName)
    local c = COLORS[colorName]
    fill:SetColorTexture(c[1], c[2], c[3], 1)
end

-- The pale yellow start of the bar, where the key casts again. None without `first`.
local function DrawSpan(first, duration)
    recast:SetShown(first ~= nil)
    if first then recast:SetWidth(math.min(BAR_WIDTH, first / duration * BAR_WIDTH)) end
end

local odds = "" -- the chance to land a hooked fish here, as the bar is
local function ReadOdds()
    local chance = fm.rod.Held() and fm.skill.Odds((fm.Whereabouts()))
    local color = chance and (chance == 1 and "|cff40ff40" or chance >= 0.5 and "|cffffd100" or "|cffff9933")
    odds = chance and ("%s%d%%|r"):format(color, math.floor(chance * 100 + 0.5)) or ""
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

local function DrawLure(elapsed, duration)
    DrawSpan()
    local right, color, part, text = ("%.0f s"):format(duration - elapsed), "blue", elapsed / duration, NextText()
    if act.result == "done" then right, color, part, text = "", "green", 1, StepText()
    elseif act.result == "failed" then right, color, text = "", "red", "Lure interrupted" end
    Draw(act.name or "Lure", right, color, part, text)
end

-- a mount, or the form chosen as mount, being cast
local function DrawMount(elapsed, duration)
    DrawSpan()
    local right, color, part, text = ("%.1f s"):format(duration - elapsed), "blue", elapsed / duration, NextText()
    if act.result == "done" then right, color, part, text = "", "green", 1, StepText()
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
        Draw(name, ("%.0f s"):format(buffAt - elapsed), "blue", elapsed / buffAt, NextText())
    end
end

-- A container was opened: the window says so for a moment.
local function DrawOpened()
    DrawSpan()
    Draw(act.name or "Container", "", "green", 1, fm.steps.step == "open" and "One more to open" or StepText())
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

-- where that icon is, in UIParent coordinates, and how big; nil when something else comes first
function castBar.Target(id)
    if not (frame and frame:IsShown()) or bigKey ~= "open:" .. id then return end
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
    local oldNext = nextStep
    nextStep, nextID = fm.steps.After(step)
    local texture = StepIcon(step, id)
    if Flying(key) then waiting, texture = true, FISHING_ICON
    elseif waiting then waiting, landed = nil, GetTime() end
    local changed = key ~= bigKey
    if changed then
        icon:SetVertexColor(1, 1, 1)
        local from = bigKey and Origin(step)
        grow = from and { t0 = GetTime(), texture = texture, from = from } or nil
        if grow then ghost:SetTexture(texture) end
        bigKey = key
    end
    if not grow then icon:SetTexture(texture) end
    if (changed or nextStep ~= oldNext) and fm.UpdateQuickRims then fm.UpdateQuickRims() end
    if step == "open" then iconEdge:SetColorTexture(1, 0.82, 0, 1) else iconEdge:SetColorTexture(0, 0, 0, 1) end
    local keys = fm.keys and fm.keys.Names()
    keyText:SetText(keys and ShortKey(keys:match("^(.-) / ") or keys) or "")
end

-- Every frame: the bar runs back, a due item flies from its button into the big icon.
local function Animate()
    local now = GetTime()
    if drain then
        local p = math.min(1, (now - drain.t0) / DRAIN)
        local left = (1 - p) * (1 - p)
        fill:SetWidth(filled + (drain.from - filled) * left)
        if p >= 1 then drain = nil end
    end
    if grow then
        local p = math.max(0, (now - grow.t0) / GROW)
        if p >= 1 then
            icon:SetTexture(grow.texture)
            icon:SetVertexColor(1, 1, 1)
            grow, landed = nil, now
        else
            local back = p - 1
            local ease = 1 + 2.7 * back * back * back + 1.7 * back * back -- shoots past its size and settles
            local travel = 1 - back * back
            local from = grow.from
            local size = from.size + (ICON_SIZE - from.size) * ease
            local shade = 1 - 0.7 * p -- the old icon sinks into the dark
            icon:SetVertexColor(shade, shade, shade)
            ghost:SetSize(size, size)
            ghost:ClearAllPoints()
            ghost:SetPoint("CENTER", icon, "CENTER", (from.x - ICON_MID) * (1 - travel),
                (from.y + ICON_MID) * (1 - travel) + ARC * math.sin(math.pi * p))
        end
    end
    ghost:SetShown(grow ~= nil)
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
end

local RESULTS = { -- result of a fishing cast -> title, what to do, color
    catch = { "Catch", "", "green" },
    missed = { "No catch", "", "red" },
    escape = { "Got away", "Skill too low", "red" },
    early = { "Too early", "", "red" },
}

-- the name of the catch; what it is worth and how many flies over the window (Flight.lua)
local function HaulText()
    local name = haul and ItemName(haul.id)
    return name and haul.n > 1 and fm.LF("%s +%d more", name, haul.n - 1) or name
end

local function DrawFinishedCast(duration)
    local seconds = cast.seconds or 0
    -- no loot and no message although the line had time left: moved, jumped or cancelled
    local cut = cast.result == "missed" and cast.duration and seconds < cast.duration - 0.5
    local r = not cut and RESULTS[cast.result] or { "Cast interrupted", "", "grey" }
    local text = cast.result == "catch" and HaulText() or r[2] ~= "" and r[2] or StepText()
    Draw(r[1], odds, r[3], math.min(1, seconds / duration), text)
end

local function DrawRunningCast(elapsed, duration, first)
    local part = math.min(1, elapsed / duration)
    if first and elapsed < first then return Draw("Too early for a bite", odds, "yellow", part, "Press to cast again") end
    Draw("Line is out", odds, "blue", part, NextText("Wait for the bite"))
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
    local n = math.min(#list, #buffIcons)
    for i, b in ipairs(buffIcons) do
        local s = i <= n and list[i] or nil
        b.step = s and s.step
        if not s then
            b.icon:Hide(); b.edge:Hide(); b.left:Hide(); b.hit:Hide()
        else -- the row sits under the window, flush with the bar's end
            b.icon:SetTexture(s.texture)
            b.icon:SetDesaturated(s.missing or false)
            local blink = s.step == "lure" and s.left and s.left < 30 and GetTime() % 0.8 < 0.4
            b.icon:SetAlpha(blink and 0.2 or s.missing and 0.6 or 1)
            if s.step and s.step ~= "walk" and castBar.Due(s.step) then b.edge:SetColorTexture(1, 0.82, 0, 1) else b.edge:SetColorTexture(0, 0, 0, 0.9) end
            b.left:SetText(s.left and castBar.ShortTime(s.left) or "")
            b.count:SetText((s.count or 0) > 0 and s.count or "")
            b.none:SetShown(s.none or false)
            b.hit.tip = s.tip
            b.icon:Show(); b.edge:Show(); b.left:Show(); b.hit:Show()
            b.icon:ClearAllPoints()
            b.icon:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", TEXT_END - WIDTH - (n - i) * (BUFF_SIZE + BUFF_GAP), -PAD - 8)
        end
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
    if not buffsAt or now - buffsAt >= 0.2 then buffsAt = now; DrawBuffs(); ReadOdds() end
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
    local first = fm.db.recastEarly ~= false and fm.line.FIRST or nil
    DrawSpan(first, duration)
    if cast.result then DrawFinishedCast(duration) else DrawRunningCast(now - cast.start, duration, first) end
end

local elapsedSum = 0
local reported = false -- a drawing error is said once, not swallowed
local function Try(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok and not reported then reported = true; fm.Print("cast bar error: " .. tostring(err)) end
end
CreateFrame("Frame"):SetScript("OnUpdate", function(_, elapsed)
    if frame and frame:IsShown() then Try(Animate) end
    elapsedSum = elapsedSum + elapsed
    if elapsedSum < 0.05 then return end
    elapsedSum = 0
    Try(Update)
end)

--------------------------------------------------------------------
-- What comes onto the bar
--------------------------------------------------------------------

fm.Listen("LINE_OUT", function(record)
    cast, act, haul = record, nil, nil -- fishing takes over the bar
    -- cast again over a full bar: it runs back instead of jumping
    if frame and frame:IsShown() then drain = { from = filled, t0 = GetTime() } end
    Open()
end)

fm.Listen("CAST_RESULT", function(_, _, _, record)
    if record == cast and frame and frame:IsShown() then hideAt = GetTime() + KEEP.cast end
end)

local function Hauled(items)
    haul = haul or { value = -1, kinds = {}, n = 0 }
    for _, item in ipairs(items or {}) do
        local value = fm.worth.Of(item.id) * (item.qty or 1)
        if not haul.kinds[item.id] then haul.kinds[item.id], haul.n = true, haul.n + 1 end
        if value > haul.value then haul.id, haul.value = item.id, value end
    end
end
fm.Listen("CATCH", Hauled)
fm.Listen("CATCH_MORE", Hauled)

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
