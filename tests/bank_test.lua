-- Offline check of Bank.lua: Baganator's data comes first, else the bank is remembered while it is open.
local dir = arg[1]
local H = dofile(dir .. "/tests/harness.lua")
local eq = H.eq
local fm = H.newFm()
assert(loadfile(dir .. "/Data.lua"))("PylosFishing", fm)
local bags = {}
Enum = Enum or {}; Enum.BagIndex = { CharacterBankTab_1 = 6, CharacterBankTab_2 = 7 }
fm.BagSize = function(bag) return bags[bag] and 4 or 0 end
C_Container = { GetContainerItemInfo = function(bag, slot)
    local item = bags[bag][slot]
    return item and { itemID = item[1], stackCount = item[2] }
end }
H.now = 100
assert(loadfile(dir .. "/Bank.lua"))("PylosFishing", fm)

eq(fm.HasBaganator(), false, "no Baganator"); eq(fm.BankCount(6532), 0, "no visit: nothing")

-- own memory
bags = { [6] = { { 6532, 20 }, { 6948, 1 } }, [7] = { { 6532, 3 } } }
H.emit(fm, "BAG_UPDATE_DELAYED"); eq(fm.char.bank, nil, "closed: not looked at")
H.emit(fm, "BANKFRAME_OPENED"); eq(fm.BankCount(6532), 23, "over all tabs"); eq(fm.char.bank[6948], nil, "only fishing things")
bags[7] = {}; H.emit(fm, "BAG_UPDATE_DELAYED"); eq(fm.BankCount(6532), 20, "taken out while it is open")
bags = {}; H.emit(fm, "BAG_UPDATE_DELAYED"); eq(fm.BankCount(6532), 20, "nothing readable: the memory stays")
H.emit(fm, "BANKFRAME_CLOSED"); bags = { [6] = {} }; H.emit(fm, "BAG_UPDATE_DELAYED"); eq(fm.BankCount(6532), 20, "closed: it stays")

-- Baganator comes first
local character = { bankTabs = {} }
Syndicator = { API = { GetCurrentCharacter = function() return "Me-Realm" end, GetCharacter = function(n) return n == "Me-Realm" and character or nil end } }
eq(fm.HasBaganator(), true, "Baganator is there")
eq(fm.BankCount(6532), 20, "it has not seen this bank: the own memory")
character.bankTabs = { { slots = { { itemID = 6532, itemCount = 5 }, {}, { itemID = 6365, itemCount = 1 } } }, { slots = { { itemID = 6532, itemCount = 2 } } } }
H.now = 101; eq(fm.BankCount(6532), 20, "not read every time")
H.now = 103; eq(fm.BankCount(6532), 7, "from Baganator, over all tabs"); eq(fm.BankCount(6365), 1, "a pole"); eq(fm.char.bank[6532], 20, "the own memory is left as it is")
fm.db.useBaganator = false; eq(fm.BankCount(6532), 20, "switched off: at once the own one"); fm.db.useBaganator = true; eq(fm.BankCount(6532), 7, "on again")
character.bankTabs = { { slots = {} } }; H.now = 106; eq(fm.BankCount(6532), 0, "an empty bank is empty")
character.bankTabs = { { name = "another form" } }; H.now = 109; eq(fm.BankCount(6532), 20, "a form that is not known: no error, the own one")

H.emit(fm, "BANKFRAME_OPENED"); fm.db.useBaganator = false; eq(fm.BankCount(6532), 0, "an empty bank is remembered too")
print("bank tests ok")
