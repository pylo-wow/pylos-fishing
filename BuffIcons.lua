-- The icon row of the fish window: lure, food and water walking (click switches auto-apply, right click opens a pick
-- menu), and the quick buttons on the cast bar: a draught use-icon and a mount button (left click mounts, right
-- click picks from the mount collection).

local _, fm = ...
local L, LF = fm.L, fm.LF

local SIZE = 40
local CLICK_ON_RELEASE = "AnyUp"
local GREY = "|cff999999"
local MENU_SIZE, MENU_GAP, MENU_PAD = 40, 10, 8
local MOUNT_FALLBACK = "Interface/Icons/Ability_Mount_RidingHorse"
local MOUNT_MENU_MAX, MOUNT_MENU_COLUMN = 40, 10 -- entries in the mount menu, entries per column

--------------------------------------------------------------------
-- Pick menu: a column of item icons above or below the clicked icon (above when it sits in the lower half of
-- the screen). The first entry is "Auto" (the best one), then the items in the bags; the picked one glows.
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
    b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.count:SetPoint("TOPRIGHT", -2, -2)
    b:SetScript("OnClick", function(self)
        fm.db[menu.choiceKey] = self.pick -- nil = Auto
        menu:Hide()
        fm.keys.Refresh()
        fm.Redraw()
        fm.UpdateQuickBar()
    end)
    b:SetScript("OnEnter", function(self)
        local GameTooltip = fm.Tooltip()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if menu.mounts then
            local name = self.pick and fm.MountInfo(self.pick)
            GameTooltip:SetText(name or L("Random favorite"), 1, 1, 1)
            if not self.pick then GameTooltip:AddLine(L("Calls one of the mounts you marked as favorite in the collection."), 1, 0.82, 0, true) end
        elseif self.pick then
            GameTooltip:SetItemByID(self.pick)
            GameTooltip:AddLine(LF("Bonus +%s", menu.bonus(self.pick)), 0.6, 1, 0.6)
        else
            GameTooltip:SetText(L("Auto"), 1, 1, 1)
            GameTooltip:AddLine(L(menu.choiceKey == "lureChoice" and "Uses the weakest one that reaches 100% catch chance here, else the strongest. None when your skill is enough without one, unless you have the talent Luremaster: then the cheapest."
                or "Uses the best one from your bags."), 1, 0.82, 0, true)
        end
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

-- ids() lists the item IDs to offer, bonus(id) their bonus; the choice is saved in db[choiceKey].
local function ToggleMenu(owner, choiceKey, ids, bonus, mounts)
    if not menu then CreateMenu() end
    if menu:IsShown() and menu.owner == owner then menu:Hide() return end
    menu.owner, menu.choiceKey, menu.bonus, menu.mounts = owner, choiceKey, bonus, mounts
    local list = ids()
    local n = #list + 1
    local up = owner:GetBottom() and
        owner:GetBottom() * owner:GetEffectiveScale() < UIParent:GetHeight() * UIParent:GetEffectiveScale() / 2
    for i = 1, n do
        local b, id = MenuButton(i), list[i - 1] -- entry 1 has no item: Auto
        b.pick = id
        if mounts then
            b.icon:SetTexture(id and select(3, fm.MountInfo(id)) or MOUNT_FALLBACK)
            b.label:SetText(id and "" or L("Random"))
            b.count:SetText("")
        else
            b.icon:SetTexture(fm.ItemIcon(id) or "Interface/Icons/INV_Misc_Gear_01")
            b.label:SetText(id and "" or L("Auto"))
            b.count:SetText(id and fm.ItemCount(id) or "")
        end
        b.glow:SetShown(fm.db[choiceKey] == id)
        b:ClearAllPoints()
        -- a long list (the mounts) wraps into columns of MOUNT_MENU_COLUMN
        local column, row = 0, i - 1
        if mounts then column, row = math.floor((i - 1) / MOUNT_MENU_COLUMN), (i - 1) % MOUNT_MENU_COLUMN end
        local step, across = row * (MENU_SIZE + MENU_GAP), MENU_PAD + column * (MENU_SIZE + MENU_GAP)
        if up then b:SetPoint("BOTTOMLEFT", menu, "BOTTOMLEFT", across, MENU_PAD + step)
        else b:SetPoint("TOPLEFT", menu, "TOPLEFT", across, -MENU_PAD - step) end
        b:Show()
    end
    for i = n + 1, #menu.buttons do menu.buttons[i]:Hide() end
    local columns, rows = 1, n
    if mounts then columns, rows = math.ceil(n / MOUNT_MENU_COLUMN), math.min(n, MOUNT_MENU_COLUMN) end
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

-- A use-icon: /use item:ID, count in the corner, grey with none in the bags. `x` = offset from the right edge.
local function UseIcon(parent, x, itemID, fallback, name, what, size)
    local b = CreateFrame("Button", nil, parent, "SecureActionButtonTemplate")
    b:SetSize(size or SIZE, size or SIZE)
    b:SetPoint("RIGHT", parent, "RIGHT", x, 0) -- explicit frame: a protected frame refuses an implicit anchor
    b:RegisterForClicks(CLICK_ON_RELEASE)
    for attribute, value in pairs({ useOnKeyDown = false, type = "macro", macrotext = "/use item:" .. itemID }) do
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
        GameTooltip:AddLine(L("Click: use"), 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() fm.HideTooltip() end)
    b:HookScript("PostClick", function(self) -- the journal counts the use
        if fm.steps then fm.steps.WhenUsed(self.itemID, "Potion") end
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

-- the mount buttons (icon in the window, controller button) cast a picked form with a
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

local function MountButton(parent, x, size)
    local b = CreateFrame("Button", nil, parent, "SecureActionButtonTemplate")
    b:SetSize(size or SIZE, size or SIZE)
    b:SetPoint("RIGHT", parent, "RIGHT", x, 0)
    b:SetAttribute("useOnKeyDown", false)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    fm.mountButtons[#fm.mountButtons + 1] = b
    b:SetHighlightTexture("Interface/Buttons/ButtonHilight-Square", "ADD")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b:HookScript("PostClick", function(self, button)
        if button == "RightButton" then ToggleMenu(self, "mountChoice", MountList, nil, true) else fm.ToggleMount() end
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

-- A buff icon: item picture, count in the corner, time left at the bottom. Left click switches the auto flag
-- db[flag] (grey icon), right click opens the pick menu. `info` is a line the tooltip shows, set by UpdateBuffs.
local function BuffIcon(parent, x, flag, choiceKey, ids, bonus, title, tip)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(SIZE, SIZE)
    b:SetPoint("LEFT", x, 0)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetHighlightTexture("Interface/Buttons/ButtonHilight-Square", "ADD")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.none = NoneMark(b)
    b.count = CountText(b)
    b.time = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    b.time:SetPoint("BOTTOM", 0, 2)
    b:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            if ids then ToggleMenu(self, choiceKey, ids, bonus) end
        else
            fm.db[flag] = (fm.db[flag] == false)
            fm.keys.Refresh() -- the cast key's macro is cached
            fm.Redraw()
        end
    end)
    b:SetScript("OnEnter", function(self)
        local GameTooltip = fm.Tooltip()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L(title), 1, 1, 1)
        if self.info then GameTooltip:AddLine(self.info, 1, 1, 1, true) end
        GameTooltip:AddLine(L(fm.db[flag] == false and "Auto-apply off" or "Auto-apply on"), 1, 0.82, 0)
        GameTooltip:AddLine(L(tip), 0.8, 0.8, 0.8, true)
        GameTooltip:AddLine(L("Left click: switch on / off"), 0.6, 0.6, 0.6)
        if ids then GameTooltip:AddLine(L("Right click: choose which one"), 0.6, 0.6, 0.6) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() fm.HideTooltip() end)
    return b
end

-- A function listing the items of `items` (a table keyed by item ID) that the bags hold, best bonus first.
local function OwnedIDs(items, bonusOf)
    return function()
        local list = {}
        for id in pairs(items) do
            if fm.ItemCount(id) > 0 then list[#list + 1] = id end
        end
        table.sort(list, function(a, b)
            local x, y = bonusOf(a), bonusOf(b)
            if x ~= y then return x > y end
            return a < b
        end)
        return list
    end
end

local function LureBonus(id) return fm.data.LURES[id] end
local function FoodBonus(id) return fm.data.FOODS[id][1] end

-- The four icons in a frame `width` wide and as high as an icon: lure and food at the left, the draught and the
-- mount button at the right. Fields: lure, food, walk, mount.
function fm.CreateBuffRow(parent, width)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(width, SIZE)
    row.lure = BuffIcon(row, 0, "autoLure", "lureChoice", OwnedIDs(fm.data.LURES, LureBonus), LureBonus, "Lure", "The cast key applies the chosen lure when none is on the pole. Auto: the weakest one in your bags that reaches 100% catch chance, else the strongest. None when your skill is enough without one, unless you have the talent Luremaster: then the cheapest.")
    row.food = BuffIcon(row, SIZE + 8, "autoFood", "foodChoice", OwnedIDs(fm.data.FOODS, FoodBonus), FoodBonus, "Fishing food", "The cast key eats the chosen or the best fishing food from your bags when the buff is missing.")
    -- the draught is an auto-use like lure and food; it is off until switched on
    row.walk = BuffIcon(row, 2 * (SIZE + 8), "autoWalk", nil, nil, nil, "Water walking", "The cast key drinks the draught when the effect has less than a minute left or is missing. Off by default: it costs a draught each time.")
    row.walk.itemID = fm.steps.WALK_POTION
    return row
end

-- the quick buttons, a window of its own right beside the cast timer (the way the journal
-- docks to the fish window): the draught (click: drink) and the mount button (click: mount, right click: choose).
-- Same height and look as the cast timer, only as wide as its one or two buttons, it grows to the right.
-- Only in fishing mode, in immersion mode too; db.quickBar turns it off.
local QUICK, QUICK_GAP, QUICK_PAD, QUICK_H = 36, 6, 8, 52 -- button size (that of the next icon on the bar), gap, room to the edge, height
local QUICK_JOIN = 22 -- between the two frames: the stone borders (12 px around each) touch and overlap a little
local quick
function fm.PlaceQuickBar()
    local bar = fm.castBar and fm.castBar.Frame()
    if not (quick and bar) then return end
    if InCombatLockdown() then return end -- the buttons are protected
    quick:SetScale(bar:GetScale())
    quick:ClearAllPoints()
    quick:SetPoint("TOPLEFT", bar, "TOPRIGHT", QUICK_JOIN, 0) -- the left edge stays at the cast timer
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

-- the window: width and the place of the mount button; a change runs over RESIZE seconds like the cast timer's widening
local RESIZE, FLASH, POP = 0.15, 0.25, 0.12 -- the same times as in Meter.lua
local resize
local function ApplyLayout(strip, width, mountX)
    strip.layoutW, strip.layoutX = width, mountX
    strip:SetWidth(width)
    strip.mount:ClearAllPoints()
    strip.mount:SetPoint("LEFT", strip, "LEFT", mountX, 0)
end

-- Every frame, like Meter.lua's Animate: the window widens or narrows, a button pops up (grows fast, slows down at its size and
-- settles), a rim that comes on lights up in a turning burst and a spreading golden ring.
local function AnimateQuick(strip, elapsed)
    local now = GetTime()
    if resize and not InCombatLockdown() then -- protected buttons: not in a fight
        resize.t = math.min(1, resize.t + elapsed / RESIZE)
        local e = resize.t * (2 - resize.t) -- slows down at the end
        ApplyLayout(strip, resize.w0 + (resize.w1 - resize.w0) * e, resize.x0 + (resize.x1 - resize.x0) * e)
        if resize.t >= 1 then resize = nil end
    end
    -- room made (the other button has slid out of its way, a little before the end): the button pops up
    if (not resize or resize.t >= 0.4) and not InCombatLockdown() then
        for _, b in ipairs({ strip.walk, strip.mount }) do
            if b.late then b.late = nil; b:Show() end
        end
    end
    for _, b in ipairs({ strip.walk, strip.mount }) do
        if b.popAt then
            local q = (now - b.popAt) / POP
            if q <= 0 then
                b.icon:SetAlpha(0)
            elseif q < 1 then
                local size = QUICK * q * (1.6 - 0.6 * q)
                b.icon:SetAlpha(1)
                b.icon:ClearAllPoints(); b.icon:SetPoint("CENTER"); b.icon:SetSize(size, size)
            else
                b.icon:ClearAllPoints(); b.icon:SetAllPoints(); b.icon:SetAlpha(1)
                b.popAt = nil
                fm.UpdateQuickBar() -- the icon's own alpha (grey without a draught)
            end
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

-- gold rim while it is in effect: the draught works, or the mount / the form is on. Light: runs at once on the
-- game's events, not only with the tick.
function fm.UpdateQuickRims(strip)
    strip = strip or quick
    if not strip then return end
    -- the bar is only there in fishing mode: with the mode off and the bar away there is nothing to draw (this ran on
    -- every global cooldown of a fight)
    if strip == quick and not (fm.mode and fm.mode.on) and not strip:IsShown() then return end
    local function Rim(b, on)
        if not b.active then return end
        on = on and true or false
        if on and not b.rimOn then b.flashAt = GetTime() end -- it takes effect: the same flash as an icon landing on the bar
        b.rimOn = on
        b.active:SetShown(on)
    end
    local left = fm.supply.WaterWalk()
    Rim(strip.walk, left ~= nil and not fm.IsHidden(left) and left > 0)
    local choice = fm.db.mountChoice
    Rim(strip.mount, type(choice) == "string" and fm.FormActive(choice) or (type(choice) ~= "string" and IsMounted and IsMounted()))
end

function fm.UpdateQuickBar(strip) -- `strip`: only for the tests
    strip = strip or quick
    if not strip then return end
    local walk = strip.walk
    local have = fm.ItemCount(walk.itemID)
    walk.icon:SetTexture(fm.ItemIcon(walk.itemID) or walk.fallback)
    walk.icon:SetDesaturated(have == 0)
    if not walk.popAt then walk.icon:SetAlpha(have == 0 and 0.6 or 1) end -- the pop up sets it itself
    walk.count:SetText(have > 0 and have or "")
    if walk.none then walk.none:SetShown(have == 0) end -- none in the bags: crossed out
    Sweep(walk, ItemCooldown(walk.itemID))
    local choice = fm.db.mountChoice
    local _, spellID, mountIcon = fm.MountInfo(choice or -1)
    strip.mount.icon:SetTexture(mountIcon or MOUNT_FALLBACK)
    if strip.mount.none then strip.mount.none:SetShown(choice ~= nil and mountIcon == nil) end -- a choice that is gone
    Sweep(strip.mount, spellID and SpellCooldown(spellID))
    fm.UpdateQuickRims(strip)
    fm.ApplyMountForm()
    -- the draught has its own icon in the fish window when the cast key drinks it: one button less here
    local auto = fm.db.keyPrepares ~= false and fm.db.autoWalk == true
    if strip.SetShown and not InCombatLockdown() then
        local wasShown = strip:IsShown()
        -- up to two buttons from the left: the window grows to the right. The draught is away while its auto-use
        -- runs, the mount button without riding skill or form; no button at all: no window.
        -- with auto-use the draught button is only there while the buff is missing altogether (the key does the rest)
        local showWalk, showMount = not auto or fm.supply.WaterWalk() == 0, fm.CanMount()
        local count = (showWalk and 1 or 0) + (showMount and 1 or 0)
        local width = 2 * QUICK_PAD + count * QUICK + math.max(0, count - 1) * QUICK_GAP
        local mountX = QUICK_PAD + (showWalk and QUICK + QUICK_GAP or 0)
        strip:SetShown(count > 0 and fm.db.quickBar ~= false and fm.db.castTimer ~= false and fm.mode and fm.mode.on == true)
        if walk.SetPoint then
            if not strip.layoutW or not wasShown then -- the first look, or the window was away: no animation
                resize = nil
                ApplyLayout(strip, width, mountX)
            elseif width ~= strip.wantW or mountX ~= strip.wantX then -- widens or narrows like the cast timer
                resize = { t = 0, w0 = strip.layoutW, w1 = width, x0 = strip.layoutX, x1 = mountX }
            end
            strip.wantW, strip.wantX = width, mountX
        end
        -- a button goes at once; it comes back when the other has made room (AnimateQuick)
        local function Place(b, wanted)
            if not b.SetShown then return end
            if not wanted then
                b:SetShown(false)
                b.late = nil
            elseif not b:IsShown() then
                if resize then b.late = true else b:Show(); b.late = nil end
            end
        end
        Place(walk, showWalk)
        Place(strip.mount, showMount)
    end
end

fm.OnLogin(function()
    if not (fm.castBar and fm.castBar.Build) then return end
    quick = CreateFrame("Frame", "PylosFishingQuickBar", fm.Root())
    quick:SetFrameStrata("FULLSCREEN")
    quick:SetSize(2 * QUICK_PAD + 2 * QUICK + QUICK_GAP, QUICK_H)
    quick:Hide() -- the stone and the border are dressed at the first show
    fm.ApplyWindowStyle(quick, 12) -- the same stone and bronze as around the cast timer (it uses 12 px)
    quick.walk = UseIcon(quick, -(QUICK + QUICK_GAP), fm.steps.WALK_POTION, "Interface/Icons/INV_Potion_08",
        "Draught of Water Walking", "Lets you walk on water.", QUICK)
    quick.mount = MountButton(quick, 0, QUICK)
    for _, b in ipairs({ quick.walk, quick.mount }) do -- like the big icon of the bar: cut rim, black edge all round
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local edge = b:CreateTexture(nil, "BACKGROUND")
        edge:SetColorTexture(0, 0, 0, 1)
        edge:SetPoint("TOPLEFT", -1, 1)
        edge:SetPoint("BOTTOMRIGHT", 1, -1)
        b.none = NoneMark(b)
        b.cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
        b.cooldown:SetAllPoints()
        -- it looks like a button: the action bar's slot around the icon, a pressed look, a rim on hover and in effect
        local slot = b:CreateTexture(nil, "OVERLAY")
        slot:SetTexture("Interface/Buttons/UI-Quickslot2")
        slot:SetPoint("TOPLEFT", -15, 15)
        slot:SetPoint("BOTTOMRIGHT", 15, -15)
        slot:SetAlpha(0.9)
        b:SetPushedTexture("Interface/Buttons/UI-Quickslot-Depress")
        local function Rim(r, g, bl, alpha)
            local t = b:CreateTexture(nil, "OVERLAY", nil, 2)
            t:SetTexture("Interface/Buttons/UI-ActionButton-Border")
            t:SetBlendMode("ADD")
            t:SetPoint("CENTER")
            t:SetSize(QUICK * 1.6, QUICK * 1.6)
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
        b:HookScript("OnShow", function(self) -- pops up when the window opens (the mount button a moment after the draught)
            self.popAt = GetTime() + (self == quick.mount and quick.walk:IsShown() and 0.06 or 0)
        end)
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
    quick.walk:ClearAllPoints(); quick.walk:SetPoint("LEFT", quick, "LEFT", QUICK_PAD, 0)
    quick:SetScript("OnUpdate", function(self, elapsed) AnimateQuick(self, elapsed) end)
    fm.castBar.Build()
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

-- icon: item shown; left: seconds left of the buff (nil = none); count: in the bags; info: tooltip line
local function SetBuff(b, id, fallback, left, count, info, enabled)
    b.icon:SetTexture(fm.ItemIcon(id) or fallback)
    b.icon:SetDesaturated(not enabled)
    b.icon:SetAlpha(enabled and 1 or 0.6)
    b.time:SetText(left and fm.Duration(left) or "")
    b.count:SetText(count > 0 and count or "")
    b.none:SetShown(count == 0 and not left) -- nothing in the bags and nothing active: crossed out
    b.info = info
end

function fm.UpdateBuffRow(row)
    local db = fm.db
    fm.supply.RefreshLure()
    local lureID = fm.supply.Lure() or fm.supply.lureID -- honours the choice from the menu
    local count = lureID and fm.ItemCount(lureID) or 0
    local info
    if not fm.rod.Held() and not fm.supply.lureSeconds then info = GREY .. L("Pole not equipped") .. "|r"
    elseif fm.supply.lureSeconds then info = "|cff33ff33" .. LF("Still works for %s", fm.Duration(fm.supply.lureSeconds)) .. "|r"
    elseif fm.supply.SkipLure() then info = GREY .. L("No lure needed here") .. "|r"
    elseif count > 0 then info = "|cffffcc00" .. L("No lure on the pole") .. "|r"
    else info = GREY .. L("No lure in the bags") .. "|r" end
    SetBuff(row.lure, lureID, "Interface/Icons/INV_Misc_Orb_03", fm.supply.lureSeconds, count, info, db.keyPrepares ~= false and db.autoLure ~= false)

    local left, bonus = fm.supply.FoodTimer()
    local foodID = fm.supply.Food() or fm.supply.foodID
    count = foodID and fm.ItemCount(foodID) or 0
    if left then info = "|cff33ff33" .. L("Buff") .. ": " .. (bonus and ("+" .. bonus .. ", ") or "") .. fm.Duration(left) .. "|r"
    elseif fm.supply.Eating() then info = "|cffcccccc" .. L("Eating...") .. "|r"
    elseif count > 0 then info = "|cffffcc00" .. L("No food buff") .. "|r"
    else info = GREY .. L("No food in the bags") .. "|r" end
    SetBuff(row.food, foodID, "Interface/Icons/INV_Misc_Food_14", left, count, info, db.keyPrepares ~= false and db.autoFood ~= false)

    local drink = fm.supply.WaterWalk()
    if fm.IsHidden(drink) or drink == 0 then drink = nil end
    local have = fm.ItemCount(row.walk.itemID)
    if drink then info = "|cff33ff33" .. LF("Still works for %s", fm.Duration(drink)) .. "|r"
    elseif have > 0 then info = "|cffffcc00" .. L("No water walking") .. "|r"
    else info = GREY .. L("No draught in the bags") .. "|r" end
    SetBuff(row.walk, row.walk.itemID, "Interface/Icons/INV_Potion_08", drink, have, info, db.keyPrepares ~= false and db.autoWalk == true)
    fm.UpdateQuickBar()
end

fm.BUFF_ICON_SIZE = SIZE
