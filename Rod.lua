-- Finds the best fishing pole, swaps it in and out of the hands, sums the fishing bonus of worn gear.
local _, fm = ...
local L, LF = fm.L, fm.LF
local rod = {}
fm.rod = rod
rod.bonus = 0

local MAIN, OFF = fm.MAIN_HAND, fm.OFF_HAND
local STAT = "ITEM_MOD_FISHING_SHORT"
local CHECKS, CHECK_GAP = 4, 0.5 -- look again every half second for two seconds

local generation = 0 -- a newer swap retires the timers of the older one
local due = false     -- fishing is over, the weapon is not back yet

local function isPole(id)
    local class, subclass = fm.ItemClass(id)
    return class == fm.data.POLE_CLASS and subclass == fm.data.POLE_SUBCLASS
end

local function worn(slot)
    return GetInventoryItemID("player", slot)
end

local function statOf(link)
    local ok, stats = pcall(C_Item.GetItemStats, link)
    return ok and type(stats) == "table" and stats[STAT] or 0
end

local itemsAt = -1000 -- reset by a bag or equipment change
fm.On("BAG_UPDATE_DELAYED", function() itemsAt = -1000 end)
fm.On("PLAYER_EQUIPMENT_CHANGED", function(slot)
    itemsAt = -1000
    rod.CountBonus()
    rod.Settle(slot)
    if slot == MAIN and not rod.Held() then due = false end
    -- a pole put on by hand: the weapons are gone when it is told, so they are noted before. Later, as the off hand empties first.
    if slot == MAIN or slot == OFF then C_Timer.After(CHECK_GAP, function() if not fm.mode.on then rod.KeepWeapons() end end) end
end)
fm.OnLogin(function() rod.CountBonus(); rod.KeepWeapons() end)

function rod.Held()
    local id = worn(MAIN)
    return id ~= nil and isPole(id)
end

function rod.Usable(id)
    local needs = fm.data.GEAR_NEEDS[id]
    if not needs then return true end
    local rank = fm.skill.Rank()
    return (not rank or rank >= (needs.skill or 0)) and UnitLevel("player") >= (needs.level or 0)
end

function rod.KeepWeapons()
    local main = worn(MAIN)
    if main and not isPole(main) then
        fm.char.usualGear = { [MAIN] = main, [OFF] = worn(OFF) }
    end
end

-- In a fight the game blocks every way for an addon to change what is worn, weapons too (seen in game).
function rod.TryWear(id, slot)
    if worn(slot) == id then return true end
    if fm.ItemCount(id) == 0 then return false end
    if InCombatLockdown() then return false end
    return (pcall(C_Item.EquipItemByName, id, slot))
end

-- wants = { { slot =, id = }, ... } in the order to be worn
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

local function swap(wants, done) -- done(): all of it is on
    generation = generation + 1
    local mine, looks = generation, 0
    send(wants)
    local function look()
        if mine ~= generation then return end
        looks = looks + 1
        local open = pending(wants)
        if #open == 0 then if done then done() end return end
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

-- At the start of a fight, just before the lock: one order each. late(): two seconds on, something did not come (the game refuses
-- while a lure is being applied). A third weapon in hand is the player's own choice. False: no weapon noted or none in the bags.
function rod.TakeWeapons(late)
    local gear, wants = fm.char.usualGear or {}, {}
    for _, slot in ipairs({ MAIN, OFF }) do
        if gear[slot] and fm.ItemCount(gear[slot]) > 0 then wants[#wants + 1] = { slot = slot, id = gear[slot] } end
    end
    if not wants[1] or wants[1].slot ~= MAIN then return false end
    generation = generation + 1
    local mine = generation
    send(wants)
    C_Timer.After(2, function()
        if mine == generation and #pending(wants) > 0 and (rod.Held() or worn(MAIN) == wants[1].id) then late() end
    end)
    return true
end

-- shortcut: rings and trinkets (two slots each) are left alone, an empty slot is not emptied again
local GEAR_SLOT = {
    INVTYPE_HEAD = 1, INVTYPE_NECK = 2, INVTYPE_SHOULDER = 3, INVTYPE_CHEST = 5, INVTYPE_ROBE = 5, INVTYPE_WAIST = 6,
    INVTYPE_LEGS = 7, INVTYPE_FEET = 8, INVTYPE_WRIST = 9, INVTYPE_HAND = 10, INVTYPE_CLOAK = 15,
}

local function gearSlot(id)
    local ok, _, _, _, loc = pcall(C_Item.GetItemInfoInstant, id)
    return ok and GEAR_SLOT[loc] or nil
end

-- worn whenever carried: Lucky Fishing Hat, Nat Pagle's Extreme Anglin' Boots
local ALWAYS = { [19972] = 1, [19969] = 8 }
local HOOK = 19979 -- Hook of the Master Angler: listed as fishing gear, never put on by itself
local FISHING_ENCHANT = fm.data.GLOVE_ENCHANT.enchant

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

-- per slot, in the order to be worn; the piece taken off is noted
function rod.GearWants(keepPole)
    local wants = {}
    if not gearOn() or InCombatLockdown() then return wants end
    local best = {}
    local function offer(slot, id, bonus, enchanted)
        if not best[slot] or bonus > best[slot].bonus then best[slot] = { id = id, bonus = bonus, enchanted = enchanted } end
    end
    fm.EachBagItem(function(id, bag, bagSlot)
        if ALWAYS[id] then return offer(ALWAYS[id], id, math.huge) end
        local slot = gearSlot(id)
        if not slot then return end
        if slot == 10 and enchantOf(bagLink(bag, bagSlot)) == FISHING_ENCHANT then return offer(10, id, math.huge, true) end
        local bonus = statOf(fm.ItemLink(id))
        if bonus > 0 and rod.Usable(id) then offer(slot, id, bonus) end
    end)
    fm.char.usualArmor = fm.char.usualArmor or {}
    for slot, pick in pairs(best) do
        local link = GetInventoryItemLink("player", slot)
        local current = worn(slot)
        local have = pick.id == current or (pick.enchanted and enchantOf(link) == FISHING_ENCHANT)
        if not have and pick.bonus > (link and statOf(link) or 0) then
            if current and not fm.char.usualArmor[slot] then fm.char.usualArmor[slot] = current end
            wants[#wants + 1] = { slot = slot, id = pick.id }
        end
    end
    table.sort(wants, function(a, b) return a.slot < b.slot end)
    if not keepPole and rod.Held() then
        local top = rod.Best()
        if top and top ~= worn(MAIN) then table.insert(wants, 1, { slot = MAIN, id = top }) end
    end
    return wants
end

-- Every pole and piece of gear with fishing skill, worn and in the bags: { { id, bonus, worn, kind = "pole" | "gear", slot (nil: a ring
-- or trinket), line = the Eternium line is on this pole, total = bonus with the line } }. Gloves count with their fishing
-- enchant, ALWAYS and HOOK even without a skill. Also looked up every 30 s: an item may not have been loaded.
local fishingItems = {}
function rod.FishingItems()
    local now = GetTime()
    if now - itemsAt < 30 then return fishingItems end
    itemsAt = now
    local list, seen = {}, {}
    local function add(id, isWorn, link)
        if not id or seen[id] or not (isWorn or rod.Usable(id)) then return end
        local bonus = statOf(fm.ItemLink(id)) -- without what is on it
        local pole = isPole(id)
        local on = enchantOf(link)
        local line = pole and on == fm.data.LINE.enchant
        if on == FISHING_ENCHANT then bonus = bonus + fm.data.GLOVE_ENCHANT.bonus end
        if pole or bonus > 0 or ALWAYS[id] or id == HOOK then
            seen[id] = true
            list[#list + 1] = { id = id, bonus = bonus, worn = isWorn, kind = pole and "pole" or "gear",
                slot = pole and MAIN or gearSlot(id), line = line, total = bonus + (line and fm.data.LINE.bonus or 0) }
        end
    end
    for slot = 1, 18 do add(worn(slot), true, GetInventoryItemLink("player", slot)) end
    fm.EachBagItem(function(id, bag, slot) add(id, false, bagLink(bag, slot)) end)
    fishingItems = list
    return list
end

-- the best piece for every slot: the skill that adds, and its pole (nil without one)
function rod.Plan()
    local now, best = {}, {}
    for _, item in ipairs(rod.FishingItems()) do
        local slot = item.slot
        if slot then
            if item.worn then now[slot] = item.total end
            if not best[slot] or item.total > best[slot].total then best[slot] = item end -- the worn ones come first
        end
    end
    local sum = 0
    for slot, item in pairs(best) do sum = sum + item.total - (now[slot] or 0) end
    return sum, best[MAIN]
end

function rod.Best() -- the one in hand before an equal one; nil without one
    local _, best = rod.Plan()
    return best and best.id
end

function rod.WearGear()
    local wants = rod.GearWants()
    if #wants > 0 then swap(wants) end
end

function rod.Wear(id, done)
    local wants = {}
    due = false
    if worn(MAIN) ~= id then
        rod.KeepWeapons()
        wants[1] = { slot = MAIN, id = id }
    end
    for _, want in ipairs(rod.GearWants(true)) do wants[#wants + 1] = want end
    if #wants > 0 then swap(wants, done) end
    return true
end

-- A usual armor piece is noted until it is on again: the game may refuse the order, then it is tried after the next fight. Also
-- done: another piece without fishing skill went on, the player's own choice.
function rod.Settle(slot)
    local armor = fm.char and fm.char.usualArmor
    if not (armor and armor[slot]) then return end
    local id = worn(slot)
    local own = id ~= nil and not fm.mode.on
    for _, item in ipairs(own and rod.FishingItems() or {}) do own = own and item.id ~= id end
    if own or id == armor[slot] then armor[slot] = nil end
end

local function armorBack(wants)
    local armor = fm.char.usualArmor
    if armor then
        for slot, id in pairs(armor) do
            if worn(slot) == id or fm.ItemCount(id) == 0 then armor[slot] = nil
            else wants[#wants + 1] = { slot = slot, id = id } end
        end
    end
    return wants
end

function rod.SwapBack()
    local gear, wants = rod.Held() and fm.char.usualGear, {} -- a weapon put on by hand stays
    due = gear and gear[MAIN] ~= nil or false
    if InCombatLockdown() then return end -- after the fight, see below
    if UnitCastingInfo("player") or UnitChannelInfo("player") then -- the pole out of the hand would end the cast: after it
        generation = generation + 1
        local mine = generation
        C_Timer.After(CHECK_GAP, function() if mine == generation and not fm.mode.on then rod.SwapBack() end end)
        return
    end
    for _, slot in ipairs({ MAIN, OFF }) do
        if gear and gear[slot] then wants[#wants + 1] = { slot = slot, id = gear[slot] } end
    end
    armorBack(wants)
    if #wants > 0 then swap(wants) end
end

function rod.Due() return due end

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

function rod.PutOn(done) -- true: the pole is on its way; done(): it is in hand
    if InCombatLockdown() then return end
    local id = rod.Best()
    if id then return rod.Wear(id, done) end
    fm.Print("You carry no fishing pole.")
end

-- stopped in a fight: the armor comes back now, and the weapon; not with the pole in hand again
fm.On("PLAYER_REGEN_ENABLED", function()
    if fm.mode.on or not due and (rod.Held() or not next(fm.char.usualArmor or {})) then return end
    rod.SwapBack()
end)
