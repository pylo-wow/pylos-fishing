-- Bank.lua: what of the fishing things lies in the bank of this character. Looked through while the bank is open and
-- remembered (char.bank); before the first visit the data of Baganator (its addon Syndicator) is taken if it is there.
local _, fm = ...

local TABS = 9 -- the tabs of the bank are bags of their own (Enum.BagIndex.CharacterBankTab_1 and on)
local WAIT = 10 -- seconds until the data of Baganator is read again
local isOpen = false

-- the things the skill check lists: only they are remembered
local wanted
local function Wanted(id)
    if not wanted then
        local data = fm.data
        wanted = { [data.LINE.id] = true }
        for _, entry in ipairs(data.FISHING_GEAR) do wanted[entry[1]] = true end
        for _, set in ipairs({ data.LURES, data.FOODS }) do
            for item in pairs(set) do wanted[item] = true end
        end
    end
    return wanted[id]
end

local function Scan()
    if not isOpen or not (C_Container and C_Container.GetContainerItemInfo) then return end
    local counts, slots = {}, 0
    for tab = 1, TABS do
        local bag = Enum.BagIndex["CharacterBankTab_" .. tab]
        for slot = 1, bag and fm.BagSize(bag) or 0 do
            slots = slots + 1
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local id = info and info.itemID
            if id and Wanted(id) then counts[id] = (counts[id] or 0) + (info.stackCount or 1) end
        end
    end
    if slots > 0 then fm.char.bank = counts end -- no slots: nothing could be read, what is known stays
end

fm.On("BANKFRAME_OPENED", function() isOpen = true; Scan() end)
fm.On("BANKFRAME_CLOSED", function() isOpen = false end)
for _, event in ipairs({ "BAG_UPDATE_DELAYED", "PLAYERBANKSLOTS_CHANGED", "BANK_TABS_CHANGED" }) do fm.On(event, Scan) end

-- the same from Baganator: { [item id] = count }, nil when it is not there or has not seen this bank either
local function FromBaganator()
    local api = Syndicator and Syndicator.API
    if not (api and api.GetCurrentCharacter and api.GetCharacter) then return end
    local name = api.GetCurrentCharacter()
    local character = name and api.GetCharacter(name)
    local tabs = character and character.bankTabs
    if not tabs or #tabs == 0 then return end
    local counts = {}
    for _, tab in ipairs(tabs) do
        for _, item in pairs(tab.slots) do
            local id = item.itemID
            if id and Wanted(id) then counts[id] = (counts[id] or 0) + (item.itemCount or 1) end
        end
    end
    return counts
end

local other, otherAt = nil, -WAIT
function fm.BankCount(id)
    local bank = fm.char.bank
    if not bank then
        if GetTime() - otherAt >= WAIT then
            otherAt = GetTime()
            local ok, counts = pcall(FromBaganator) -- the data of another addon: its form may change
            other = ok and counts or nil
        end
        bank = other
    end
    return bank and bank[id] or 0
end
