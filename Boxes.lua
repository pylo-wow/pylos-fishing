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

-- every box the button and the addon itself may open, read from the bags now: only what the list says, nothing is guessed from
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

---------------------------------------------------------------- they open by themselves

-- In fishing mode the addon opens what is in the list, no key needed: in the first seconds of a cast, before anything can
-- bite, and in a pause (in the game on 2026-12-22: the line stays out and catches as ever; the contents are in
-- the bags after about 0.65 s).
local NEEDS = 0.8     -- seconds an opening takes at most before the first bite
local SETTLE = 0.25   -- seconds after the line went out before the first one
local PAUSE = 2       -- seconds without a new cast after which it counts as a pause
local MIN_FREE = 5    -- free bag slots: the most kinds seen in one trunk
local ANSWER = 3      -- seconds in which an opened one must leave the bags
local HOLD = 30       -- seconds of rest after one that did not
local trying          -- { id, count, at } of the one being opened
local heldUntil = 0
local lootOpen = false
local saidFull = false

-- general bags only: a quiver or a herb bag takes no loot
local function FreeSlots()
    local get = C_Container and C_Container.GetContainerNumFreeSlots
    if not get then return 0 end
    local free = 0
    for bag = 0, NUM_BAG_SLOTS or 4 do
        local n, kind = get(bag)
        if (kind or 0) == 0 then free = free + (n or 0) end
    end
    return free
end

-- Do they open by themselves now? Not without auto loot: every one would leave a window open.
function boxes.Auto()
    return fm.db.autoOpen ~= false and fm.mode and fm.mode.on and fm.GetCVar("autoLootDefault") == "1" and true or false
end

-- At a merchant, a bank, a letter or a trade the same call sells, stores, sends or trades the item.
local PLACES = { "TradePartner", "Merchant", "Banker", "GuildBanker", "Vendor", "MailInfo", "Auctioneer", "VoidStorageBanker",
    "BlackMarketAuctioneer", "ItemInteraction", "ScrappingMachine", "CharacterBanker", "AccountBanker" }
local WINDOWS = { "MerchantFrame", "MailFrame", "TradeFrame", "BankFrame", "GuildBankFrame", "AuctionHouseFrame", "AuctionFrame" }
local function Elsewhere()
    for _, name in ipairs(WINDOWS) do
        local f = _G[name]
        if f and f.IsShown and f:IsShown() then return true end
    end
    local is, types = C_PlayerInteractionManager and C_PlayerInteractionManager.IsInteractingWithNpcOfType, Enum and Enum.PlayerInteractionType
    if not (is and types) then return false end
    for _, name in ipairs(PLACES) do
        if types[name] and is(types[name]) then return true end
    end
    return false
end

local function Busy()
    if lootOpen and GetNumLootItems and GetNumLootItems() == 0 then lootOpen = false end
    if InCombatLockdown() or lootOpen or Elsewhere() then return true end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") or UnitOnTaxi and UnitOnTaxi("player") then return true end
    if GetCursorInfo and GetCursorInfo() or SpellIsTargeting and SpellIsTargeting() then return true end
    if IsModifiedClick and IsModifiedClick("AUTOLOOTTOGGLE") then return true end -- held (a controller's shoulder button too): auto loot is turned round
    if UnitCastingInfo("player") or fm.supply.Eating() then return true end
    local line = fm.line
    if line.IsOut() then
        local age = line.outSince and GetTime() - line.outSince
        return not age or age < SETTLE or age > line.FIRST - NEEDS
    end
    -- just reeled in: first the catch's own loot window, then most likely the next cast, which would fall into the
    -- container's loot window (never tried in the game)
    local cast = line.cast
    if cast and (not cast.result or GetTime() - (cast.stopped or 0) < PAUSE) then return true end
    return UnitChannelInfo("player") ~= nil -- something else is being channeled
end

local function OpenNext()
    if not boxes.Auto() then trying = nil return end
    local now = GetTime()
    if trying then
        if fm.ItemCount(trying.id) < trying.count then trying = nil
        elseif now - trying.at < ANSWER then return
        else trying, heldUntil = nil, now + HOLD end
    end
    if now < heldUntil or Busy() then return end
    local box = boxes.Next()
    if not box then return end
    if FreeSlots() < MIN_FREE then
        if not saidFull then
            saidFull = true
            fm.Print(LF("Containers stay closed until %d bag slots are free.", MIN_FREE))
        end
        return
    end
    saidFull = false
    local id, _, locked = boxes.ReadSlot(box.bag, box.slot) -- the bags may have been sorted since: only what is there now counts
    if id ~= box.id or locked then dirty = true return end
    trying = { id = id, count = fm.ItemCount(id), at = now }
    fm.RememberContainer(id)
    fm.steps.WhenUsed(id, "Container") -- counted when it left the bags
    pcall(C_Container.UseContainerItem, box.bag, box.slot)
end

-- a moment later, not in the event itself: everyone else has counted the last one by then
local planned = false
local function Plan(delay)
    if planned or not boxes.Auto() then return end
    planned = true
    C_Timer.After(delay or 0.05, function() planned = false; OpenNext() end)
end

for _, event in ipairs({ "LOOT_READY", "LOOT_OPENED" }) do fm.On(event, function() lootOpen = true end) end
fm.On("LOOT_CLOSED", function() lootOpen = false end)
fm.Listen("LINE_OUT", function() Plan(0.3) end)

function boxes.Update()
    dirty = true
    Plan()
    if not button then return end
    if InCombatLockdown() then buttonDirty = true return end
    buttonDirty = false
    local entry, count = boxes.Next()
    -- it is there when they do not open by themselves: fishing mode or the option off, bags too full, one that did not open
    if entry and not fm.panelFolded and not (boxes.Auto() and GetTime() >= heldUntil and FreeSlots() >= MIN_FREE) then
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
    if not Listed(id) and tries > 0 then C_Timer.After(0.25, function() Watch(id, tries - 1) end) end
end

fm.Listen("CATCH", function(items)
    for _, item in ipairs(items or {}) do
        if fm.data.CONTAINERS[item.id] then Watch(item.id, 16) return end -- 4 s
    end
end)

local function fishing() return fm.mode and fm.mode.on end
fm.OnTick(function() if fishing() then boxes.Update() end end)
