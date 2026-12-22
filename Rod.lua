-- Rod.lua: finds and chooses the fishing pole, swaps it in and out of the hands, sums the fishing bonus of worn gear.
local _, fm = ...
local L, LF = fm.L, fm.LF
local rod = {}
fm.rod = rod
rod.bonus = 0

local MAIN, OFF = fm.MAIN_HAND, fm.OFF_HAND
local STAT = "ITEM_MOD_FISHING_SHORT"
local CHECKS, CHECK_GAP = 4, 0.5 -- look again every half second for two seconds
local BUTTON, GAP, PAD = 40, 6, 16

local owned, dirty = {}, true
local generation = 0 -- a newer swap raises it, which retires the timers of the older one
local chooser, buttons = nil, {}

local function isPole(id)
    local class, subclass = fm.ItemClass(id)
    return class == fm.data.POLE_CLASS and subclass == fm.data.POLE_SUBCLASS
end

local function worn(slot)
    return GetInventoryItemID("player", slot)
end

local function statOf(link)
    local get = C_Item and C_Item.GetItemStats or GetItemStats
    local ok, stats = pcall(get, link)
    return ok and type(stats) == "table" and stats[STAT] or 0
end

local itemsAt = -1000 -- when rod.FishingItems last looked; a bag or equipment change resets it
fm.On("BAG_UPDATE_DELAYED", function() dirty = true; itemsAt = -1000 end)
fm.On("PLAYER_EQUIPMENT_CHANGED", function()
    dirty = true
    itemsAt = -1000
    rod.CountBonus()
end)
fm.OnLogin(function() rod.CountBonus() end)

function rod.Held()
    local id = worn(MAIN)
    return id ~= nil and isPole(id)
end

function rod.Owned()
    if dirty then
        dirty = false
        local list, seen = {}, {}
        local function add(id)
            if id and not seen[id] and isPole(id) then
                seen[id] = true
                list[#list + 1] = id
            end
        end
        add(worn(MAIN))
        fm.EachBagItem(add)
        owned = list
    end
    return owned
end

function rod.Favourite()
    local list = rod.Owned()
    if fm.db and fm.db.autoGear and #list > 0 then -- the pole with the most fishing skill
        local best, top
        for _, id in ipairs(list) do
            local bonus = statOf(fm.ItemLink(id))
            if not top or bonus > top or (bonus == top and id == fm.char.poleID) then best, top = id, bonus end
        end
        return best, list
    end
    for _, id in ipairs(list) do
        if id == fm.char.poleID then return id, list end
    end
    if #list == 1 then return list[1], list end
    return nil, list
end

function rod.KeepWeapons()
    local main = worn(MAIN)
    if main and not isPole(main) then
        fm.char.usualGear = { [MAIN] = main, [OFF] = worn(OFF) }
    end
end

function rod.TryWear(id, slot)
    if worn(slot) == id then return true end
    if fm.ItemCount(id) == 0 then return false end
    if InCombatLockdown() and slot ~= MAIN and slot ~= OFF then return false end
    local equip = C_Item and C_Item.EquipItemByName or EquipItemByName
    return (pcall(equip, id, slot))
end

-- wants = { { slot =, id = }, ... } in the order they are to be worn
local function pending(wants)
    local open = {}
    for _, want in ipairs(wants) do
        if worn(want.slot) ~= want.id then open[#open + 1] = want end
    end
    return open
end

local function send(wants)
    for _, want in ipairs(wants) do rod.TryWear(want.id, want.slot) end
end

local function swap(wants)
    generation = generation + 1
    local mine, looks = generation, 0
    send(wants)
    local function look()
        if mine ~= generation then return end
        looks = looks + 1
        local open = pending(wants)
        if #open == 0 then return end
        if looks == CHECKS then
            local links = {}
            for _, want in ipairs(open) do
                if fm.ItemCount(want.id) > 0 then links[#links + 1] = fm.ItemLink(want.id) end
            end
            if #links > 0 then fm.Print(LF("Could not equip %s.", table.concat(links, ", "))) end
            return
        end
        send(open)
        C_Timer.After(CHECK_GAP, look)
    end
    C_Timer.After(CHECK_GAP, look)
end

-- fishing gear from the bags goes on with the pole, the usual pieces come back afterwards
-- shortcut: rings and trinkets (two slots each) are left alone, and an empty slot is not emptied again
local GEAR_SLOT = {
    INVTYPE_HEAD = 1, INVTYPE_NECK = 2, INVTYPE_SHOULDER = 3, INVTYPE_CHEST = 5, INVTYPE_ROBE = 5, INVTYPE_WAIST = 6,
    INVTYPE_LEGS = 7, INVTYPE_FEET = 8, INVTYPE_WRIST = 9, INVTYPE_HAND = 10, INVTYPE_CLOAK = 15,
}

local function gearSlot(id)
    local fn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local ok, _, _, _, loc = pcall(fn, id)
    return ok and GEAR_SLOT[loc] or nil
end

-- worn whenever carried: Lucky Fishing Hat, Nat Pagle's Extreme Anglin' Boots, Hook of the Master Angler (second trinket slot)
local ALWAYS = { [19972] = 1, [19969] = 8 }
local HOOK = 19979 -- Hook of the Master Angler (client data; by its English name it was never found on a German client)
local FISHING_ENCHANT = 846 -- Enchant Gloves - Fishing

local function enchantOf(link)
    return type(link) == "string" and tonumber(link:match("item:%d+:(%d*)")) or nil
end

local function bagLink(bag, slot)
    local get = C_Container and C_Container.GetContainerItemLink
    if not get then return nil end
    local ok, link = pcall(get, bag, slot)
    return ok and link or nil
end

local function gearOn()
    return fm.mode and fm.mode.on and fm.db and fm.db.autoGear and true or false
end

-- the better fishing piece per slot, in the order they are to be worn; the piece taken off is noted
function rod.GearWants(keepPole)
    local wants = {}
    if not gearOn() or InCombatLockdown() then return wants end
    local best = {}
    local function offer(slot, id, bonus, enchanted)
        if not best[slot] or bonus > best[slot].bonus then best[slot] = { id = id, bonus = bonus, enchanted = enchanted } end
    end
    fm.EachBagItem(function(id, bag, bagSlot)
        if ALWAYS[id] then return offer(ALWAYS[id], id, math.huge) end
        if id == HOOK then return offer(14, id, math.huge) end
        local slot = gearSlot(id)
        if not slot then return end
        if slot == 10 and enchantOf(bagLink(bag, bagSlot)) == FISHING_ENCHANT then return offer(10, id, math.huge, true) end
        local bonus = statOf(fm.ItemLink(id))
        if bonus > 0 then offer(slot, id, bonus) end
    end)
    fm.char.usualArmor = fm.char.usualArmor or {}
    for slot, pick in pairs(best) do
        local link = GetInventoryItemLink("player", slot)
        local current = worn(slot)
        local have = pick.id == current or (slot == 14 and worn(13) == pick.id)
            or (pick.enchanted and enchantOf(link) == FISHING_ENCHANT)
        if not have and pick.bonus > (link and statOf(link) or 0) then
            if current and not fm.char.usualArmor[slot] then fm.char.usualArmor[slot] = current end
            wants[#wants + 1] = { slot = slot, id = pick.id }
        end
    end
    table.sort(wants, function(a, b) return a.slot < b.slot end)
    if not keepPole and rod.Held() then
        local top = rod.Favourite()
        if top and top ~= worn(MAIN) and statOf(fm.ItemLink(top)) > statOf(GetInventoryItemLink("player", MAIN)) then
            table.insert(wants, 1, { slot = MAIN, id = top })
        end
    end
    return wants
end

-- Every pole and every piece of gear with fishing skill, worn and in the bags: { { id, bonus, worn, kind = "pole" | "gear",
-- slot (nil: a ring or trinket) } }.
-- The two always-worn pieces and the hook count even when the game gives no skill for them. Looked up again after a change of
-- the bags or the equipment, and every 30 s (an item the game had not loaded yet).
local fishingItems = {}
function rod.FishingItems()
    local now = GetTime()
    if now - itemsAt < 30 then return fishingItems end
    itemsAt = now
    local list, seen = {}, {}
    local function add(id, isWorn)
        if not id or seen[id] then return end
        local bonus = statOf(fm.ItemLink(id))
        local pole = isPole(id)
        if pole or bonus > 0 or ALWAYS[id] or id == HOOK then
            seen[id] = true
            list[#list + 1] = { id = id, bonus = bonus, worn = isWorn, kind = pole and "pole" or "gear",
                slot = pole and MAIN or gearSlot(id) }
        end
    end
    for slot = 1, 18 do add(worn(slot), true) end
    fm.EachBagItem(function(id) add(id, false) end)
    fishingItems = list
    return list
end

-- What the bags hold that is better than what is worn: the skill it adds, and the pieces { id, slot, gain }, the pole first.
-- Without a pole in hand the best one counts even when it adds nothing.
-- shortcut: what a piece asks for (skill, level) is not checked; the game refuses it and the swap says so
function rod.Better()
    local has, best = {}, {}
    for _, item in ipairs(rod.FishingItems()) do
        if item.slot and item.worn then has[item.slot] = item.bonus end
    end
    for _, item in ipairs(rod.FishingItems()) do
        local slot = item.slot
        if slot and not item.worn and item.bonus > (has[slot] or (slot == MAIN and -1 or 0))
            and not (best[slot] and best[slot].bonus >= item.bonus) then best[slot] = item end
    end
    local sum, pieces = 0, {}
    for slot, item in pairs(best) do
        local gain = item.bonus - (has[slot] or 0)
        sum = sum + gain
        pieces[#pieces + 1] = { id = item.id, slot = slot, gain = gain }
    end
    table.sort(pieces, function(a, b)
        if (a.slot == MAIN) ~= (b.slot == MAIN) then return a.slot == MAIN end
        return a.slot < b.slot
    end)
    return sum, pieces
end

-- puts those pieces on; what comes off is noted and comes back when fishing stops
function rod.WearBest()
    if InCombatLockdown() then return end
    local _, pieces = rod.Better()
    fm.char.usualArmor = fm.char.usualArmor or {}
    for _, piece in ipairs(pieces) do
        if piece.slot == MAIN then rod.KeepWeapons()
        elseif not fm.char.usualArmor[piece.slot] then fm.char.usualArmor[piece.slot] = worn(piece.slot) end
    end
    if #pieces > 0 then swap(pieces) end
end

function rod.WearGear()
    local wants = rod.GearWants()
    if #wants > 0 then swap(wants) end
end

function rod.Wear(id)
    if InCombatLockdown() then
        fm.Print("The pole cannot be changed in combat.")
        return
    end
    fm.char.poleID = id
    local wants = {}
    if worn(MAIN) ~= id then
        rod.KeepWeapons()
        wants[1] = { slot = MAIN, id = id }
    end
    for _, want in ipairs(rod.GearWants(true)) do wants[#wants + 1] = want end
    if #wants > 0 then swap(wants) end
    return true
end

-- the usual armor pieces join `wants`; not in combat (the game refuses armor there, they wait for the end of the fight)
local function armorBack(wants)
    local armor = fm.char.usualArmor
    if armor and not InCombatLockdown() then
        for slot, id in pairs(armor) do wants[#wants + 1] = { slot = slot, id = id } end
        fm.char.usualArmor = {}
    end
    return wants
end

function rod.SwapBack(quiet)
    local gear, wants = fm.char.usualGear, {}
    for _, slot in ipairs({ MAIN, OFF }) do
        if gear and gear[slot] then wants[#wants + 1] = { slot = slot, id = gear[slot] } end
    end
    armorBack(wants)
    if #wants > 0 then
        swap(wants)
    elseif not quiet then
        fm.Print("No normal weapons are noted yet. Wear them once, then start fishing.")
    end
end

function rod.Stop()
    generation = generation + 1
end

function rod.CountBonus()
    local sum = 0
    for slot = 1, 18 do
        local link = GetInventoryItemLink("player", slot)
        if link then sum = sum + statOf(link) end
    end
    rod.bonus = sum
    return sum
end

local function newButton()
    local b = CreateFrame("Button", nil, chooser)
    b:SetSize(BUTTON, BUTTON)
    b.border = b:CreateTexture(nil, "BACKGROUND")
    b.border:SetPoint("TOPLEFT", -2, 2)
    b.border:SetPoint("BOTTOMRIGHT", 2, -2)
    b.border:SetColorTexture(1, 0.82, 0, 1)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.label = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.label:SetPoint("BOTTOMRIGHT", -2, 2)
    b:SetScript("OnEnter", function(self)
        local tip = fm.Tooltip()
        tip:SetOwner(self, "ANCHOR_BOTTOM")
        tip:SetHyperlink("item:" .. self.id)
        tip:Show()
    end)
    b:SetScript("OnLeave", function() fm.HideTooltip() end)
    b:SetScript("OnClick", function(self)
        if rod.Wear(self.id) then
            fm.Print(LF("Using %s. Type /pf pole to choose another pole.", fm.ItemLink(self.id)))
            chooser:Hide()
        end
    end)
    return b
end

local function openChooser(list)
    local entries = {}
    for i, id in ipairs(list) do entries[i] = { id = id, bonus = statOf(fm.ItemLink(id)) } end
    table.sort(entries, function(a, b)
        if a.bonus ~= b.bonus then return a.bonus > b.bonus end
        return a.id < b.id
    end)
    if not chooser then
        chooser = fm.NewDialog("PylosFishingRodChooser")
        chooser:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
        local title = chooser:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOP", 0, -10)
        title:SetText(L("Choose your fishing pole"))
        CreateFrame("Button", nil, chooser, "UIPanelCloseButton"):SetPoint("TOPRIGHT", 2, 2)
    end
    local strip = #entries * (BUTTON + GAP) - GAP
    chooser:SetSize(math.max(220, 2 * PAD + strip), 96)
    for i, entry in ipairs(entries) do
        buttons[i] = buttons[i] or newButton()
        local b = buttons[i]
        b.id = entry.id
        b:SetPoint("TOPLEFT", chooser, "TOP", (i - 1) * (BUTTON + GAP) - strip / 2, -36)
        b.icon:SetTexture(fm.ItemIcon(entry.id))
        b.label:SetText(entry.bonus > 0 and "+" .. entry.bonus or "")
        b.border:SetShown(entry.id == fm.char.poleID)
        b:Show()
    end
    for i = #entries + 1, #buttons do buttons[i]:Hide() end
    chooser:Show()
end

function rod.Offer(always)
    if InCombatLockdown() then return end
    local favourite, list = rod.Favourite()
    if #list == 0 then
        fm.Print("You carry no fishing pole.")
    elseif favourite and (not always or #list == 1) then
        return rod.Wear(favourite) -- true: the pole is on its way
    else
        openChooser(list)
    end
end

-- fishing stopped in a fight: the weapons came back, the armor waited; it comes back now unless the pole is in hand
-- again (the mode may start once more)
fm.On("PLAYER_REGEN_ENABLED", function()
    if fm.mode.on or rod.Held() or not next(fm.char.usualArmor or {}) then return end
    local wants = armorBack({})
    if #wants > 0 then swap(wants) end
end)
