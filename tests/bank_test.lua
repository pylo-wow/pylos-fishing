-- Offline check of Bank.lua: the bank is remembered while it is open, Baganator's data counts before the first visit.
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

eq(fm.BankCount(6532), 0, "no visit, no Baganator: nothing")
local character = { bankTabs = {} }
Syndicator = { API = { GetCurrentCharacter = function() return "Me-Realm" end, GetCharacter = function(n) return n == "Me-Realm" and character or nil end } }
H.now = 105; eq(fm.BankCount(6532), 0, "not read every time")
H.now = 111; eq(fm.BankCount(6532), 0, "Baganator has not seen the bank")
character.bankTabs = { { slots = { { itemID = 6532, itemCount = 5 }, {}, { itemID = 6365, itemCount = 1 } } }, { slots = { { itemID = 6532, itemCount = 2 } } } }
H.now = 122; eq(fm.BankCount(6532), 7, "from Baganator, over all tabs"); eq(fm.BankCount(6365), 1, "a pole"); eq(fm.char.bank, nil, "not taken over")
character.bankTabs = { { name = "another form" } }
H.now = 133; eq(fm.BankCount(6532), 0, "a form that is not known: no error")

bags = { [6] = { { 6532, 20 }, { 6948, 1 } }, [7] = { { 6532, 3 } } }
H.emit(fm, "BAG_UPDATE_DELAYED"); eq(fm.char.bank, nil, "closed: not looked at")
H.emit(fm, "BANKFRAME_OPENED"); eq(fm.BankCount(6532), 23, "own memory, over all tabs"); eq(fm.char.bank[6948], nil, "only fishing things")
bags[7] = {}; H.emit(fm, "BAG_UPDATE_DELAYED"); eq(fm.BankCount(6532), 20, "taken out while it is open")
bags = {}; H.emit(fm, "BAG_UPDATE_DELAYED"); eq(fm.BankCount(6532), 20, "nothing readable: the memory stays")
H.emit(fm, "BANKFRAME_CLOSED"); bags = { [6] = {} }; H.emit(fm, "BAG_UPDATE_DELAYED"); eq(fm.BankCount(6532), 20, "closed: it stays")
H.emit(fm, "BANKFRAME_OPENED"); eq(fm.BankCount(6532), 0, "an empty bank is remembered too")
print("bank tests ok")
