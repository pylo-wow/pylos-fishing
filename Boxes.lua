local _, fm = ...
local L, LF = fm.L, fm.LF

local boxes = {}
fm.boxes = boxes

local list = {}
local dirty = true
local buttonDirty = false -- the button could not be dressed in combat

function boxes.ReadSlot(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if not info then return nil end
        return info.itemID, info.hasLoot and true or false, info.isLocked and true or false
    end
    if GetContainerItemInfo then
        local _, _, locked, _, _, lootable, link = GetContainerItemInfo(bag, slot)
        local id = fm.LinkID(link)
        if not id then return nil end
        return id, lootable and true or false, locked and true or false
    end
end

-- a container by the fixed lists in Data.lua, the locked chests included
function boxes.Is(id)
    return fm.data.CONTAINERS[id] or fm.data.LOCKED_CHESTS[id] or false
end

-- every box the button and the key may open, read from the bags now: only what the list says, nothing is guessed from
-- the item data or the tooltip
function boxes.Find()
    local found = {}
    fm.EachBagItem(function(id, bag, slot)
        if not fm.data.CONTAINERS[id] then return end
        local _, _, locked = boxes.ReadSlot(bag, slot)
        if locked then return end -- being looted right now
        found[#found + 1] = { id = id, bag = bag, slot = slot }
    end)
    return found
end

function boxes.Stale() dirty = true end

function boxes.All()
    if dirty then list, dirty = boxes.Find(), false end
    return list
end

function boxes.Next()
    local all = boxes.All()
    return all[1], #all
end

function boxes.Open()
    local found
    fm.EachBagItem(function(id, bag, slot)
        if found then return end
        local _, hasLoot, locked = boxes.ReadSlot(bag, slot)
        if hasLoot and locked then found = id end
    end)
    return found
end

---------------------------------------------------------------- the button

local button

function boxes.CreateButton(parent, x, y, width)
    button = CreateFrame("Button", "PylosFishingOpenButton", parent, "SecureActionButtonTemplate,UIPanelButtonTemplate")
    button:SetSize(width, 22)
    button:RegisterForClicks("AnyUp")
    button:SetAttribute("useOnKeyDown", false)
    button:SetAttribute("type", "macro")
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    button:SetScript("PostClick", function(self)
        if self.containerID and fm.RememberContainer then fm.RememberContainer(self.containerID) end
    end)
    button:SetScript("OnEnter", function(self)
        local tip = fm.Tooltip()
        tip:SetOwner(self, "ANCHOR_RIGHT")
        if self.containerID then pcall(tip.SetHyperlink, tip, "item:" .. self.containerID) end
        tip:AddLine(L("Opens what is in the bags, one after the other."), 1, 1, 1, true)
        tip:Show()
    end)
    button:SetScript("OnLeave", function() fm.HideTooltip() end)
    return button
end

-- The key opens containers itself while fishing mode is on (Steps.lua): the button is only for the rest of the time.
local function KeyOpens()
    return fm.db.keyPrepares and fm.db.autoOpen ~= false and fm.mode and fm.mode.on and true or false
end

function boxes.Update()
    dirty = true
    if not button then return end
    if InCombatLockdown() then buttonDirty = true return end
    buttonDirty = false
    local entry, count = boxes.Next()
    if entry and not fm.panelFolded and not KeyOpens() then
        button.containerID = entry.id
        button:SetAttribute("macrotext", "/use " .. entry.bag .. " " .. entry.slot)
        button:SetText(LF("Open (%d)", count))
        button:Enable()
        button:Show()
    else
        button.containerID = nil
        button:SetAttribute("macrotext", nil)
        button:Disable()
        button:Hide()
    end
end

fm.On("BAG_UPDATE_DELAYED", boxes.Update)
fm.WhenMode(function() boxes.Update() end) -- the button comes back when fishing mode ends
fm.On("PLAYER_REGEN_ENABLED", function()
    if buttonDirty then boxes.Update() end
end)

---------------------------------------------------------------- boxes opened by hand

if hooksecurefunc and C_Container and C_Container.UseContainerItem then
    hooksecurefunc(C_Container, "UseContainerItem", function(bag, slot)
        local id, hasLoot = boxes.ReadSlot(bag, slot)
        if id and hasLoot then
            if fm.RememberContainer then fm.RememberContainer(id) end
        end
    end)
end

---------------------------------------------------------------- slots stay locked a moment after the window closed

local waiting = false
local function later()
    if waiting then return end
    waiting = true
    C_Timer.After(0.3, function()
        waiting = false
        boxes.Update()
        if fm.keys and fm.keys.Refresh then fm.keys.Refresh() end
    end)
end
fm.On("LOOT_CLOSED", later)
fm.On("ITEM_LOCK_CHANGED", later)

---------------------------------------------------------------- a box that shows up late
-- a box that just came into the bags can be missed by every event above: its slot is still locked for a moment, and
-- nothing says when that changes. So the bags are read again (1) at short intervals after a box was caught, until it
-- is there, and (2) once a second while fishing mode is on. The list is cached; it never waits for the next bag event
-- for more than a second.

local function Listed(id)
    for _, c in ipairs(boxes.All()) do
        if c.id == id then return true end
    end
    return false
end

local function Watch(id, tries)
    boxes.Update()
    if Listed(id) then
        if fm.keys and fm.keys.Refresh then fm.keys.Refresh() end
    elseif tries > 0 then
        C_Timer.After(0.25, function() Watch(id, tries - 1) end)
    end
end

fm.Listen("CATCH", function(items)
    for _, item in ipairs(items or {}) do
        if fm.data.CONTAINERS[item.id] then Watch(item.id, 16) return end -- 4 s
    end
end)

local function fishing() return fm.mode and fm.mode.on end
fm.OnTick(function() if fishing() then boxes.Update() end end)
