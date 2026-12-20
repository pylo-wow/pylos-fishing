local _, fm = ...
local L, LF = fm.L, fm.LF

local boxes = {}
fm.boxes = boxes

boxes.known = {}

local list = {}
local dirty = true
local needsKey = {}      -- item id -> true/false, from the tooltip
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

function boxes.Is(id)
    local saved = fm.db and fm.db.boxContents
    return boxes.known[id] or (saved ~= nil and saved[id] ~= nil) or false
end

-- a box with a lock line in its tooltip needs a key, so the button cannot open it; nil while the tooltip cannot be
-- read yet (a box just caught has no item data for a moment): such a box is not listed, so a locked chest never
-- shows up for a moment and then drops out
local function lockedByKey(id, bag, slot)
    if needsKey[id] ~= nil then return needsKey[id] end
    if not (C_TooltipInfo and C_TooltipInfo.GetBagItem) then return false end
    local ok, data = pcall(C_TooltipInfo.GetBagItem, bag, slot)
    if not ok or type(data) ~= "table" or type(data.lines) ~= "table" then return nil end
    local found = false
    for _, line in ipairs(data.lines) do
        local text = line.leftText
        if type(text) == "string" and not fm.IsHidden(text) then
            text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            if text == (LOCKED or "Locked") then found = true break end
        end
    end
    needsKey[id] = found
    return found
end

-- every box the button and the key may open, read from the bags now
function boxes.Find()
    local found = {}
    fm.EachBagItem(function(id, bag, slot)
        local _, hasLoot, locked = boxes.ReadSlot(bag, slot)
        if not hasLoot then return end
        boxes.known[id] = true
        if locked then return end -- being looted right now
        if lockedByKey(id, bag, slot) ~= false then return end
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

function boxes.Update()
    dirty = true
    if not button then return end
    if InCombatLockdown() then buttonDirty = true return end
    buttonDirty = false
    local entry, count = boxes.Next()
    if entry and not fm.panelFolded then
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
fm.On("PLAYER_REGEN_ENABLED", function()
    if buttonDirty then boxes.Update() end
end)

---------------------------------------------------------------- boxes opened by hand

if hooksecurefunc and C_Container and C_Container.UseContainerItem then
    hooksecurefunc(C_Container, "UseContainerItem", function(bag, slot)
        local id, hasLoot = boxes.ReadSlot(bag, slot)
        if id and hasLoot then
            boxes.known[id] = true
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
-- a box that just came into the bags can be missed by every event above: its slot is still locked,
-- or the game does not know yet that it holds loot (the item data comes a moment later), and nothing says when that
-- changes. So the bags are read again (1) at short intervals after a known box was caught, until it is there, (2) when
-- item data arrives, and (3) once a second while fishing mode is on. The list is cached; it never waits for the next
-- bag event for more than a second.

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
        if boxes.Is(item.id) then Watch(item.id, 16) return end -- 4 s
    end
end)

local function fishing() return fm.mode and fm.mode.on end
fm.On("GET_ITEM_INFO_RECEIVED", function() if fishing() then later() end end)
fm.OnTick(function() if fishing() then boxes.Update() end end)
