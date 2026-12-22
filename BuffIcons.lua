-- The row in the cast bar: lure and food as they are, one button that switches both for the cast key, the water walking
-- draught (left click drinks, right click: the cast key does it) and the mount (left click mounts, right click picks from
-- the mount collection).

local _, fm = ...
local L, LF = fm.L, fm.LF

local SIZE = 36
local GREY = "|cff999999"
local MENU_SIZE, MENU_GAP, MENU_PAD = 40, 10, 8
local MOUNT_FALLBACK = "Interface/Icons/Ability_Mount_RidingHorse"
local MOUNT_MENU_MAX, MOUNT_MENU_COLUMN = 40, 10 -- entries in the mount menu, entries per column

--------------------------------------------------------------------
-- Pick menu of the mounts: columns of icons above or below the clicked icon (above when it sits in the lower half of
-- the screen). The first entry is a random favorite; the picked one glows.
-- A click anywhere else closes it.
--------------------------------------------------------------------

local menu

local function MenuButton(i)
    local b = menu.buttons[i]
    if b then return b end
    b = CreateFrame("Button", nil, menu)
    b:SetSize(MENU_SIZE, MENU_SIZE)
    b:RegisterForClicks("LeftButtonUp")
    b:SetHighlightTexture("Interface/Buttons/ButtonHilight-Square", "ADD")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.glow = b:CreateTexture(nil, "OVERLAY")
    b.glow:SetTexture("Interface/Buttons/UI-ActionButton-Border")
    b.glow:SetBlendMode("ADD")
    b.glow:SetPoint("CENTER")
    b.glow:SetSize(MENU_SIZE * 1.6, MENU_SIZE * 1.6)
    b.glow:SetVertexColor(1, 0.82, 0.2)
    b.label = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    b.label:SetPoint("BOTTOM", 0, 2)
    b:SetScript("OnClick", function(self)
        fm.db.mountChoice = self.pick -- nil = a random favorite
        menu:Hide()
        fm.keys.Refresh()
        fm.Redraw()
        fm.UpdateQuickBar()
    end)
    b:SetScript("OnEnter", function(self)
        local GameTooltip = fm.Tooltip()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local name = self.pick and fm.MountInfo(self.pick)
        GameTooltip:SetText(name or L("Random favorite"), 1, 1, 1)
        if not self.pick then GameTooltip:AddLine(L("Calls one of the mounts you marked as favorite in the collection."), 1, 0.82, 0, true) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() fm.HideTooltip() end)
    menu.buttons[i] = b
    return b
end

local function CreateMenu()
    -- on fm.Root(), else invisible in immersion mode
    menu = CreateFrame("Frame", "PylosFishingBuffFlyout", fm.Root(), BackdropTemplateMixin and "BackdropTemplate" or nil)
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    fm.ApplyWindowStyle(menu, 4)
    menu.buttons = {}
    menu:SetScript("OnEvent", function(self) -- a mouse press outside the menu and its owner closes it
        if self:IsShown() and not self:IsMouseOver() and not (self.owner and self.owner:IsMouseOver()) then self:Hide() end
    end)
    menu:SetScript("OnShow", function(self) self:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
    menu:SetScript("OnHide", function(self) self:UnregisterEvent("GLOBAL_MOUSE_DOWN"); self.owner = nil end)
    if UISpecialFrames then table.insert(UISpecialFrames, "PylosFishingBuffFlyout") end
    menu:Hide()
end

-- ids() lists the mounts to offer; the choice is saved in db.mountChoice.
local function ToggleMenu(owner, ids)
    if not menu then CreateMenu() end
    if menu:IsShown() and menu.owner == owner then menu:Hide() return end
    menu.owner = owner
    local list = ids()
    local n = #list + 1
    local up = owner:GetBottom() and
        owner:GetBottom() * owner:GetEffectiveScale() < UIParent:GetHeight() * UIParent:GetEffectiveScale() / 2
    for i = 1, n do
        local b, id = MenuButton(i), list[i - 1] -- entry 1 is the random one
        b.pick = id
        b.icon:SetTexture(id and select(3, fm.MountInfo(id)) or MOUNT_FALLBACK)
        b.label:SetText(id and "" or L("Random"))
        b.glow:SetShown(fm.db.mountChoice == id)
        b:ClearAllPoints()
        -- a long list wraps into columns of MOUNT_MENU_COLUMN
        local column, row = math.floor((i - 1) / MOUNT_MENU_COLUMN), (i - 1) % MOUNT_MENU_COLUMN
        local step, across = row * (MENU_SIZE + MENU_GAP), MENU_PAD + column * (MENU_SIZE + MENU_GAP)
        if up then b:SetPoint("BOTTOMLEFT", menu, "BOTTOMLEFT", across, MENU_PAD + step)
        else b:SetPoint("TOPLEFT", menu, "TOPLEFT", across, -MENU_PAD - step) end
        b:Show()
    end
    for i = n + 1, #menu.buttons do menu.buttons[i]:Hide() end
    local columns, rows = math.ceil(n / MOUNT_MENU_COLUMN), math.min(n, MOUNT_MENU_COLUMN)
    menu:SetSize(columns * MENU_SIZE + (columns - 1) * MENU_GAP + 2 * MENU_PAD, rows * MENU_SIZE + (rows - 1) * MENU_GAP + 2 * MENU_PAD)
    menu:ClearAllPoints()
    if up then menu:SetPoint("BOTTOM", owner, "TOP", 0, 4) else menu:SetPoint("TOP", owner, "BOTTOM", 0, -4) end
    menu:Show()
end

--------------------------------------------------------------------
-- Icons
--------------------------------------------------------------------

-- The red crossed circle over a lure or food icon whose item is gone from the bags.
local NONE_TEXTURE = "Interface/PaperDollInfoFrame/UI-GearManager-LeaveItem-Opaque"
local function NoneMark(parent)
    local mark = parent:CreateTexture(nil, "OVERLAY")
    mark:SetTexture(NONE_TEXTURE)
    mark:SetAllPoints()
    mark:Hide()
    return mark
end

local function CountText(parent)
    local fs = parent:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    fs:SetPoint("TOPRIGHT", -2, -2)
    return fs
end

local function Switch(flag, on)
    fm.db[flag] = on
    fm.keys.Refresh() -- the cast key's macro is cached
    fm.Redraw()
    fm.UpdateQuickBar()
end

-- A use-icon: /use item:ID, count in the corner, grey with none in the bags. A right click switches db[flag].
local function UseIcon(parent, itemID, fallback, name, what, flag, tip)
    local b = CreateFrame("Button", nil, parent, "SecureActionButtonTemplate")
    b:SetSize(SIZE, SIZE)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    for attribute, value in pairs({ useOnKeyDown = false, type1 = "macro", macrotext1 = "/use item:" .. itemID }) do
        b:SetAttribute(attribute, value)
    end
    b:SetHighlightTexture("Interface/Buttons/ButtonHilight-Square", "ADD")
    b.itemID, b.fallback = itemID, fallback
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.count = CountText(b)
    b:SetScript("OnEnter", function(self)
        local GameTooltip = fm.Tooltip()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(fm.ItemName(self.itemID) or L(name), 1, 1, 1)
        GameTooltip:AddLine(L(what), 1, 0.82, 0, true)
        GameTooltip:AddLine(L(fm.db[flag] == true and "Auto-apply on" or "Auto-apply off"), 1, 1, 1)
        GameTooltip:AddLine(L(tip), 0.8, 0.8, 0.8, true)
        GameTooltip:AddLine(L("Left click: use"), 0.6, 0.6, 0.6)
        GameTooltip:AddLine(L("Right click: switch on / off"), 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() fm.HideTooltip() end)
    b:HookScript("PostClick", function(self, button)
        if button == "RightButton" then Switch(flag, fm.db[flag] ~= true)
        elseif fm.steps then fm.steps.WhenUsed(self.itemID, "Potion") end -- the journal counts the use
    end)
    return b
end

-- travel forms count as mounts of the mount button. The choice db.mountChoice is then the
-- key of a form ("wolf" for a shaman, "travel" for a druid) instead of a mount id.
local FORMS = { wolf = { spell = 2645, class = "SHAMAN" }, travel = { spell = 783, class = "DRUID" } }
local FORM_ORDER = { "wolf", "travel" }

local function FormSpell(key)
    local form = FORMS[key]
    if not form then return nil end
    local class = UnitClassBase and UnitClassBase("player") or UnitClass and select(2, UnitClass("player"))
    local known = (IsPlayerSpell and IsPlayerSpell(form.spell)) or (IsSpellKnown and IsSpellKnown(form.spell))
    if class ~= form.class or not known then return nil end
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(form.spell) or GetSpellInfo and GetSpellInfo(form.spell)
    if type(name) == "table" then name = name.name end
    local icon = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(form.spell) or GetSpellTexture and GetSpellTexture(form.spell)
    return name, form.spell, icon
end

-- Is that very form on now? (Another form of a druid does not count.)
function fm.FormActive(key)
    local form = FORMS[key]
    if not (form and GetNumShapeshiftForms and GetShapeshiftFormInfo) then return false end
    for i = 1, GetNumShapeshiftForms() do
        local _, active, _, spellID = GetShapeshiftFormInfo(i)
        if active and spellID == form.spell then return true end
    end
    return false
end

-- The form picked on the mount button, as its spell name; nil for a mount or a form this character lacks.
function fm.MountForm() return type(fm.db.mountChoice) == "string" and (FormSpell(fm.db.mountChoice)) or nil end

-- is there anything for the mount button to do? A form (shaman, druid) or a riding skill.
-- The riding skills are the spells Apprentice to Master Riding; where the game does not tell (no spell API), or a
-- spell id is not the one this client uses, a collected mount that can be used is proof as well. Once known it stays.
local RIDING = { 33388, 33391, 34090, 34091, 90265 }
local ridingKnown, ridingLook
local function RidingKnown()
    if ridingKnown then return true end
    if not (IsPlayerSpell or IsSpellKnown) then return true end -- cannot tell: leave the button
    for _, id in ipairs(RIDING) do
        if (IsPlayerSpell and IsPlayerSpell(id)) or (IsSpellKnown and IsSpellKnown(id)) then ridingKnown = true; return true end
    end
    if GetTime() - (ridingLook or -30) < 30 then return false end -- the collection is looked through now and then
    ridingLook = GetTime()
    if C_MountJournal and C_MountJournal.GetMountIDs then
        for _, id in ipairs(C_MountJournal.GetMountIDs() or {}) do
            local ok, name, _, _, _, usable, _, _, _, _, hidden, collected = pcall(C_MountJournal.GetMountInfoByID, id)
            if ok and name and collected and usable and not hidden then ridingKnown = true; return true end
        end
    end
    return false
end

function fm.CanMount()
    for _, key in ipairs(FORM_ORDER) do if FormSpell(key) then return true end end
    return RidingKnown()
end

-- The mount collection (C_MountJournal): name, spell id, icon, favorite of a mount id; nil without the API.
function fm.MountInfo(mountID)
    if type(mountID) == "string" then return FormSpell(mountID) end
    if not (C_MountJournal and C_MountJournal.GetMountInfoByID) then return nil end
    local ok, name, spellID, icon, active, _, _, favorite = pcall(C_MountJournal.GetMountInfoByID, mountID)
    if ok and name then return name, spellID, icon, active, favorite end
end

-- Collected mounts of this character, favorites first, then by name; at most MOUNT_MENU_MAX.
local function MountList()
    local out = {}
    if not (C_MountJournal and C_MountJournal.GetMountIDs) then return out end
    for _, id in ipairs(C_MountJournal.GetMountIDs() or {}) do
        local ok, name, _, _, _, _, _, favorite, _, _, hidden, collected = pcall(C_MountJournal.GetMountInfoByID, id)
        if ok and name and collected and not hidden then out[#out + 1] = { id = id, name = name, favorite = favorite and true or false } end
    end
    table.sort(out, function(a, b)
        if a.favorite ~= b.favorite then return a.favorite end
        return a.name < b.name
    end)
    local ids = {}
    for _, key in ipairs(FORM_ORDER) do if FormSpell(key) then ids[#ids + 1] = key end end
    for i = 1, math.min(#out, MOUNT_MENU_MAX) do ids[#ids + 1] = out[i].id end
    return ids
end

-- The mount button: left click calls the chosen mount (db.mountChoice), without a choice a random favorite
-- (C_MountJournal.SummonByID(0)); on a mount it dismounts. Right click picks from the collection.
function fm.ToggleMount()
    if fm.MountForm() then return end -- a form is cast by the secure button itself (fm.ApplyMountForm)
    if IsMounted and IsMounted() and C_MountJournal and C_MountJournal.Dismiss then
        C_MountJournal.Dismiss()
    elseif C_MountJournal and C_MountJournal.SummonByID then
        C_MountJournal.SummonByID(fm.db.mountChoice or 0)
    end
end

-- the mount buttons (icon in the cast bar, controller button) cast a picked form with a
-- left click: a secure macro that switches the form on and off. A mount or "random favorite" leaves the attribute
-- empty, the click then runs ToggleMount. Attributes only change out of combat.
fm.mountButtons = fm.mountButtons or {}
function fm.ApplyMountForm()
    if InCombatLockdown() then return end
    local name = fm.MountForm()
    for _, button in ipairs(fm.mountButtons) do
        button:SetAttribute("type1", name and "macro" or nil)
        button:SetAttribute("macrotext1", name and ("/cast [noform] " .. name .. "\n/cancelform [form]") or nil)
    end
end

local function MountButton(parent)
    local b = CreateFrame("Button", nil, parent, "SecureActionButtonTemplate")
    b:SetSize(SIZE, SIZE)
    b:SetAttribute("useOnKeyDown", false)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    fm.mountButtons[#fm.mountButtons + 1] = b
    b:SetHighlightTexture("Interface/Buttons/ButtonHilight-Square", "ADD")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b:HookScript("PostClick", function(self, button)
        if button == "RightButton" then ToggleMenu(self, MountList) else fm.ToggleMount() end
    end)
    b:SetScript("OnEnter", function(self)
        local name = fm.db.mountChoice and fm.MountInfo(fm.db.mountChoice)
        local GameTooltip = fm.Tooltip()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(name or L("Random favorite mount"), 1, 1, 1)
        GameTooltip:AddLine(L(fm.MountForm() and "Left click: form on or off" or "Left click: mount (or dismount)"), 0.6, 0.6, 0.6)
        GameTooltip:AddLine(L("Right click: choose a mount from your collection"), 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() fm.HideTooltip() end)
    return b
end

-- The lure or the food, only to look at: item picture, count in the corner, time left at the bottom.
-- `info` is a line the tooltip shows, set by UpdateSupplies.
local function SupplyIcon(parent, title)
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(SIZE, SIZE)
    b:EnableMouse(true)
    if b.SetMouseClickEnabled then b:SetMouseClickEnabled(false) end -- a drag moves the bar
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.count = CountText(b)
    b:SetScript("OnEnter", function(self)
        local GameTooltip = fm.Tooltip()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L(title), 1, 1, 1)
        if self.info then GameTooltip:AddLine(self.info, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() fm.HideTooltip() end)
    return b
end

-- The one switch for both.
local function AutoButton(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(SIZE, SIZE)
    b:RegisterForClicks("LeftButtonUp")
    b:SetHighlightTexture("Interface/Buttons/ButtonHilight-Square", "ADD")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.count = CountText(b) -- stays empty
    b:SetScript("OnClick", function() Switch("autoSupplies", fm.db.autoSupplies == false) end)
    b:SetScript("OnEnter", function(self)
        local GameTooltip = fm.Tooltip()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L("Use lure and food"), 1, 1, 1)
        GameTooltip:AddLine(L(fm.db.autoSupplies == false and "Auto-apply off" or "Auto-apply on"), 1, 0.82, 0)
        GameTooltip:AddLine(L("Lure and food when they are needed: the weakest pair from your bags with which no fish gets away, else the strongest. With the talent Luremaster there is always a lure."), 0.8, 0.8, 0.8, true)
        GameTooltip:AddLine(L("Left click: switch on / off"), 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() fm.HideTooltip() end)
    return b
end

-- The row, a frame of its own over the lower part of the cast bar: its buttons are protected, and a window that holds
-- some could not be hidden in a fight. It comes and goes with the bar, every button keeps its place.
local ROW_Y, ROW_H = 52, 48 -- as in Meter.lua
local BUTTON_Y = -7
local ORDER = { "lure", "food", "auto", "walk", "mount" }
local BUTTON_X = { lure = 8, food = 49, auto = 90, walk = 137, mount = 178 }
local SPLIT_X = 131 -- the line between what the key does and what you press
local quick
function fm.PlaceQuickBar()
    local bar = fm.castBar and fm.castBar.Frame()
    if not (quick and bar) then return end
    if InCombatLockdown() then return end -- the buttons are protected
    quick:SetScale(bar:GetScale())
    quick:ClearAllPoints()
    quick:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, -ROW_Y)
end

-- the dark sweep of a button that is not ready yet; start and duration as the game gives them (0 = ready)
local function Sweep(b, start, duration)
    if not b.cooldown then return end
    if not (start and duration and not fm.IsHidden(start) and not fm.IsHidden(duration) and duration > 1.5) then
        start, duration = nil, nil
    end
    if b.sweepStart == start and b.sweepDuration == duration then return end -- the same sweep: leave it running
    b.sweepStart, b.sweepDuration = start, duration
    if start then b.cooldown:SetCooldown(start, duration) else b.cooldown:Clear() end
end

local function ItemCooldown(id)
    local get = C_Container and C_Container.GetItemCooldown or GetItemCooldown
    if get then return get(id) end
end

local function SpellCooldown(id)
    if C_Spell and C_Spell.GetSpellCooldown then
        local info = C_Spell.GetSpellCooldown(id)
        if info then return info.startTime, info.duration end
    elseif GetSpellCooldown then
        return GetSpellCooldown(id)
    end
end

local FLASH, POP = 0.25, 0.12
-- Every frame: a button pops up when the bar opens (grows fast, slows down at its size and settles), a rim that comes on
-- lights up in a turning burst and a spreading golden ring, a lure about to run out blinks.
local function AnimateQuick(strip)
    local now = GetTime()
    for _, key in ipairs(ORDER) do
        local b = strip[key]
        if b.popAt then
            local q = (now - b.popAt) / POP
            if q <= 0 then
                b.icon:SetAlpha(0)
            elseif q < 1 then
                local size = SIZE * q * (1.6 - 0.6 * q)
                b.icon:SetAlpha(1)
                b.icon:ClearAllPoints(); b.icon:SetPoint("CENTER"); b.icon:SetSize(size, size)
            else
                b.icon:ClearAllPoints(); b.icon:SetAllPoints()
                b.popAt = nil
                b.icon:SetAlpha(b.alpha or 1)
            end
        elseif b.ending then
            b.icon:SetAlpha(now % 0.8 < 0.4 and 0.2 or 1)
        end
        local f = b.flashAt and (now - b.flashAt) / FLASH or 1
        if f < 1 then
            local out = 1 - (1 - f) * (1 - f)
            b.burst:SetSize(50 + 50 * out, 50 + 50 * out)
            b.burst:SetRotation(out * 1.2)
            b.burst:SetAlpha(1 - f)
            b.burst:Show()
            b.ring:SetSize(62 + 36 * out, 62 + 36 * out)
            b.ring:SetAlpha(1 - f)
            b.ring:Show()
        else
            b.flashAt = nil
            b.burst:Hide(); b.ring:Hide()
        end
    end
end

-- Gold rim: the cast key uses it now or next, or the automatic, the mount or the form is on. Light: runs at once on the game's events,
-- not only with the tick.
function fm.UpdateQuickRims(strip)
    strip = strip or quick
    if not strip or not strip:IsShown() then return end
    local function Rim(b, on)
        on = on and true or false
        if on and not b.rimOn then b.flashAt = GetTime() end -- the same flash as an icon landing on the bar
        b.rimOn = on
        b.active:SetShown(on)
    end
    for _, step in ipairs({ "lure", "food", "walk" }) do Rim(strip[step], fm.castBar.Due(step)) end
    Rim(strip.auto, fm.db.keyPrepares ~= false and fm.db.autoSupplies ~= false)
    local choice = fm.db.mountChoice
    Rim(strip.mount, type(choice) == "string" and fm.FormActive(choice) or (type(choice) ~= "string" and IsMounted and IsMounted()))
end

-- grey: it does nothing now; none: crossed out; low: the text at the bottom
local function Dress(b, texture, grey, count, none, low)
    b.icon:SetTexture(texture)
    b.icon:SetDesaturated(grey and true or false)
    b.alpha = grey and 0.6 or 1
    if not b.popAt then b.icon:SetAlpha(b.alpha) end -- the pop up sets it itself
    b.count:SetText(count > 0 and count or "")
    b.none:SetShown(none and true or false)
    b.low:SetText(low or "")
end

local function UpdateSupplies(strip)
    local db, supply = fm.db, fm.supply
    supply.RefreshLure()
    local on = db.keyPrepares ~= false and db.autoSupplies ~= false
    local plan = supply.Plan({ all = true }) -- switched off: what it would be
    local function Set(b, id, fallback, left, needless, info)
        local count = id and fm.ItemCount(id) or 0
        Dress(b, id and fm.ItemIcon(id) or fallback, not on or needless and not left, count, count == 0 and not left and not needless,
            left and fm.castBar.ShortTime(left))
        b.info = info(count)
    end
    Dress(strip.auto, "Interface/Icons/INV_Misc_Gear_01", not on, 0, false, L(on and "Auto" or "off"))
    local left = supply.lureSeconds
    local needless = plan.noLure == "none needed here"
    strip.lure.ending = left and left < 30
    Set(strip.lure, left and supply.lureID or plan.lure or supply.lureID, "Interface/Icons/INV_Misc_Orb_03", left, needless, function(count)
        if left then return "|cff33ff33" .. LF("Still works for %s", fm.Duration(left)) .. "|r" end
        if not fm.rod.Held() then return GREY .. L("Pole not equipped") .. "|r" end
        if needless then return GREY .. L("No lure needed here") .. "|r" end
        return count > 0 and "|cffffcc00" .. L("No lure on the pole") .. "|r" or GREY .. L("No lure in the bags") .. "|r"
    end)
    local foodLeft, bonus = supply.FoodTimer()
    local foodNeedless = plan.noFood == "none needed here"
    Set(strip.food, foodLeft and supply.foodID or plan.food or supply.foodID, "Interface/Icons/INV_Misc_Food_14", foodLeft, foodNeedless, function(count)
        if foodLeft then return "|cff33ff33" .. L("Buff") .. ": " .. (bonus and ("+" .. bonus .. ", ") or "") .. fm.Duration(foodLeft) .. "|r" end
        if supply.Eating() then return "|cffcccccc" .. L("Eating...") .. "|r" end
        if foodNeedless then return GREY .. L("No food needed here") .. "|r" end
        return count > 0 and "|cffffcc00" .. L("No food buff") .. "|r" or GREY .. L("No food in the bags") .. "|r"
    end)
end

function fm.UpdateQuickBar(strip) -- `strip`: only for the tests
    strip = strip or quick
    if not strip then return end
    fm.ApplyMountForm()
    if not InCombatLockdown() then
        local bar = fm.castBar.Frame()
        strip:SetShown(bar ~= nil and bar:IsShown())
    end
    if not strip:IsShown() then return end
    UpdateSupplies(strip)
    local walk, mount = strip.walk, strip.mount
    local have, left = fm.ItemCount(walk.itemID), fm.supply.WaterWalk()
    if fm.IsHidden(left) or left == 0 then left = nil end
    Dress(walk, fm.ItemIcon(walk.itemID) or walk.fallback, have == 0 and not left, have, have == 0 and not left, left and fm.castBar.ShortTime(left))
    walk.auto:SetShown(fm.db.keyPrepares ~= false and fm.db.autoWalk == true)
    Sweep(walk, ItemCooldown(walk.itemID))
    local choice = fm.db.mountChoice
    local _, spellID, mountIcon = fm.MountInfo(choice or -1)
    Dress(mount, mountIcon or MOUNT_FALLBACK, not fm.CanMount(), 0, choice ~= nil and mountIcon == nil) -- crossed out: a choice that is gone
    Sweep(mount, spellID and SpellCooldown(spellID))
    fm.UpdateQuickRims(strip)
end

fm.OnLogin(function()
    if not (fm.castBar and fm.castBar.Build) then return end
    quick = CreateFrame("Frame", "PylosFishingQuickBar", fm.Root())
    quick:SetFrameStrata("FULLSCREEN")
    quick:SetSize(fm.castBar.Build():GetWidth(), ROW_H)
    quick:SetFrameLevel(fm.castBar.Frame():GetFrameLevel() + 5)
    quick:Hide()
    local function Line(x, y, w, h)
        local t = quick:CreateTexture(nil, "ARTWORK")
        t:SetColorTexture(0.35, 0.28, 0.2, 1)
        t:SetPoint("TOPLEFT", x, y)
        t:SetSize(w, h)
    end
    Line(8, 0, quick:GetWidth() - 18, 1)
    Line(SPLIT_X, BUTTON_Y, 1, SIZE)
    quick.lure = SupplyIcon(quick, "Lure")
    quick.food = SupplyIcon(quick, "Fishing food")
    quick.auto = AutoButton(quick)
    quick.walk = UseIcon(quick, fm.steps.WALK_POTION, "Interface/Icons/INV_Potion_08", "Draught of Water Walking", "Lets you walk on water.",
        "autoWalk", "The cast key drinks the draught when the effect has less than a minute left or is missing. Off by default: it costs a draught each time.")
    quick.walk.auto = quick.walk:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    quick.walk.auto:SetPoint("TOPLEFT", 3, -3)
    quick.walk.auto:SetText("|cffffd100A|r")
    quick.mount = MountButton(quick)
    quick.mount.count = CountText(quick.mount) -- stays empty
    for i, key in ipairs(ORDER) do -- like the big icon of the bar: cut rim, black edge all round
        local b = quick[key]
        local button = key ~= "lure" and key ~= "food"
        b:SetPoint("TOPLEFT", quick, "TOPLEFT", BUTTON_X[key], BUTTON_Y) -- explicit frame: a protected frame refuses an implicit anchor
        b.low = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        b.low:SetPoint("BOTTOM", 0, 2)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local edge = b:CreateTexture(nil, "BACKGROUND")
        edge:SetColorTexture(0, 0, 0, 1)
        edge:SetPoint("TOPLEFT", -1, 1)
        edge:SetPoint("BOTTOMRIGHT", 1, -1)
        b.none = NoneMark(b)
        b.cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
        b.cooldown:SetAllPoints()
        if button then -- it looks like one: the action bar's slot around the icon, a pressed look
            local slot = b:CreateTexture(nil, "OVERLAY")
            slot:SetTexture("Interface/Buttons/UI-Quickslot2")
            slot:SetPoint("TOPLEFT", -15, 15)
            slot:SetPoint("BOTTOMRIGHT", 15, -15)
            slot:SetAlpha(0.9)
            b:SetPushedTexture("Interface/Buttons/UI-Quickslot-Depress")
        end
        local function Rim(r, g, bl, alpha)
            local t = b:CreateTexture(nil, "OVERLAY", nil, 2)
            t:SetTexture("Interface/Buttons/UI-ActionButton-Border")
            t:SetBlendMode("ADD")
            t:SetPoint("CENTER")
            t:SetSize(SIZE * 1.6, SIZE * 1.6)
            t:SetVertexColor(r, g, bl, alpha)
            t:Hide()
            return t
        end
        b.active = Rim(1, 0.82, 0.2, 1)
        local function Light(path, sublevel) -- as in Meter.lua: where an icon lands
            local t = b:CreateTexture(nil, "OVERLAY", nil, sublevel)
            t:SetTexture(path)
            t:SetBlendMode("ADD")
            t:SetPoint("CENTER")
            t:Hide()
            return t
        end
        b.burst = Light("Interface/Cooldown/star4", 4)
        b.ring = Light("Interface/Buttons/UI-ActionButton-Border", 5)
        b.ring:SetVertexColor(1, 0.82, 0.2, 1)
        b:HookScript("OnShow", function(self) -- they pop up one after the other when the window opens
            self.popAt = GetTime() + (i - 1) * 0.04
        end)
        if button then
            local hover = Rim(1, 1, 1, 0.7)
            b:HookScript("OnEnter", function() hover:Show() end)
            b:HookScript("OnLeave", function() hover:Hide() end)
            b:HookScript("OnHide", function() hover:Hide() end) -- no OnLeave comes when it goes away under the mouse
            b:HookScript("OnMouseDown", function()
                b.icon:ClearAllPoints(); b.icon:SetPoint("TOPLEFT", 1, -1); b.icon:SetPoint("BOTTOMRIGHT", 1, -1)
            end)
            b:HookScript("OnMouseUp", function()
                b.icon:ClearAllPoints(); b.icon:SetAllPoints()
            end)
        end
    end
    quick:SetScript("OnUpdate", AnimateQuick)
    fm.PlaceQuickBar()
    fm.UpdateQuickBar()
end)

-- for Zen.lua: it fades with the cast timer
function fm.QuickFrame() return quick end
fm.OnTick(function() fm.UpdateQuickBar() end)
fm.On("UPDATE_SHAPESHIFT_FORM", function() fm.UpdateQuickRims() end)
-- at once, not with the tick: the count after a draught, the sweep after a use
for _, event in ipairs({ "BAG_UPDATE_DELAYED", "BAG_UPDATE_COOLDOWN", "SPELL_UPDATE_COOLDOWN" }) do
    fm.On(event, function() fm.UpdateQuickBar() end)
end
fm.On("UNIT_AURA", function(unit) if unit == "player" then fm.UpdateQuickRims(); fm.UpdateQuickBar() end end) -- mounted, water walking on or off
if fm.WhenMode then fm.WhenMode(function() fm.UpdateQuickBar() end) end -- only in fishing mode
