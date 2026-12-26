local dir = arg[1] or "."
local H = dofile(dir .. "/tests/harness.lua")
dofile(dir .. "/tests/frame_stub.lua")()

-- frames whose RegisterEvent refuses an event the client does not know
local makeFrame = CreateFrame
CreateFrame = function(...)
    local f = makeFrame(...)
    f.RegisterEvent = function(_, event) if event == "NO_SUCH_EVENT" then error("unknown event") end end
    return f
end
local chat = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) chat[#chat + 1] = text end }

local fm = {}
loadfile(dir .. "/Locale.lua")("PylosFishing", fm)
loadfile(dir .. "/Core.lua")("PylosFishing", fm)
local function fire(event, ...) fm.frame.scripts.OnEvent(fm.frame, event, ...) end

-- hidden values
H.eq(fm.IsHidden(1), false, "no issecretvalue")
issecretvalue = function(v) return v == H.SECRET end
H.eq(fm.IsHidden(H.SECRET), true, "hidden")
H.eq(fm.IsHidden("x"), false, "visible")

-- handlers: order, unknown event, a failing function does not stop the others
local order = {}
fm.On("A_EVENT", function(a, b) order[#order + 1] = "1:" .. a .. b end)
fm.On("A_EVENT", function() error("boom") end)
fm.On("A_EVENT", function() order[#order + 1] = "3" end)
fm.On("NO_SUCH_EVENT", function() order[#order + 1] = "never" end)
fire("A_EVENT", "x", "y")
fire("NO_SUCH_EVENT")
H.eq(table.concat(order, ","), "1:xy,3", "order")
H.eq(#chat, 1, "one error line")
H.eq(chat[1]:find("event A_EVENT", 1, true) ~= nil, true, "place named")

-- same error at most once per 30 s, also when errors alternate
local n = 0
fm.On("ALT", function() n = n + 1; error(n % 2 == 0 and "even" or "odd") end)
for _ = 1, 4 do fire("ALT") end
H.eq(#chat, 3, "alternating errors once each") -- boom + odd + even
H.advance(31)
fire("ALT")
H.eq(#chat, 4, "shown again after 30 s")

-- own events
local got
fm.Listen("MINE", function(...) got = { ... } end)
fm.Fire("MINE", 1, 2)
H.eq(got[2], 2, "own event")

-- saved data and login
fm.DEFAULTS = { account = { list = { 1, 2 }, flag = false }, character = { c = 5 } }
PylosFishingDB = { flag = true }
local inits = 0
fm.OnInit(function() inits = inits + 1 end)
fire("ADDON_LOADED", "OtherAddon")
H.eq(fm.db, nil, "other addon ignored")
fire("ADDON_LOADED", "PylosFishing")
H.eq(fm.db.flag, true, "existing kept")
H.eq(fm.db.list[2], 2, "default filled")
fm.DEFAULTS.account.list[1] = 99
H.eq(fm.db.list[1], 1, "deep copy")
H.eq(PylosFishingCharDB.c, 5, "character db")
H.eq(inits, 1, "init ran")

local ticks, logged = 0, false
fm.OnTick(function() ticks = ticks + 1 end)
fm.OnLogin(function() logged = (fm.ready == nil) end)
fm.frame.scripts.OnUpdate(fm.frame, 1.5)
H.eq(ticks, 0, "no tick before ready")
C_Spell = { GetSpellName = function() return "Angeln" end }
fire("PLAYER_LOGIN")
H.eq(fm.skillName, "Angeln", "spell name")
H.eq(logged, true, "login before ready")
H.eq(fm.ready, true, "ready")
H.eq(chat[#chat]:find("/pf", 1, true) ~= nil, true, "hello line")
fm.frame.scripts.OnUpdate(fm.frame, 1.5)
H.eq(ticks, 1, "tick")

-- money, duration, shorten
local function plain(s) return (s:gsub("|T.-|t", "#")) end
H.eq(plain(fm.Money(123456)), "12# 34# 56#", "money")
H.eq(plain(fm.Money(10000)), "1#", "zero units left out")
H.eq(plain(fm.Money(nil)), "0#", "nil money")
H.eq(plain(fm.Money(99.6)), "1#", "rounded: 100 copper is 1 silver")
H.eq(fm.Duration(45), "45s", "d1")
H.eq(fm.Duration(185), "3m 5s", "d2")
H.eq(fm.Duration(7800), "2h 10m", "d3")
H.eq(fm.Duration(100800), "1d 4h", "d4")
H.eq(fm.Duration(-3), "0s", "negative")
H.eq(fm.Duration(nil), "0s", "nil")
H.eq(fm.Shorten(nil, 5), "", "shorten nil")
H.eq(fm.Shorten("abc", 5), "abc", "short enough")
H.eq(fm.Shorten("abcdefghij", 8), "abcde...", "cut")
H.eq(fm.Shorten("\195\164\195\182\195\188\195\164\195\182\195\188", 5), "\195\164\195\182...", "utf-8 not cut inside a character")

-- items
local requested
C_Item = { GetItemInfo = function(id) if id == 1 then return "Fish", "|Hitem:1|h[Fish]|h", 0, 0, 0, "", "", 0, "", 0, 55 end end,
    RequestLoadItemDataByID = function(id) requested = id end }
H.eq(fm.ItemName(1), "Fish", "name")
H.eq(fm.ItemQuality(1), 0, "quality")
H.eq(fm.VendorPrice(1), 55, "price")
H.eq(fm.VendorPrice(nil), nil, "nil id")
H.eq(fm.ItemLink(nil), "[?]", "link nil")
H.eq(fm.ItemLink(2), "[...]", "link not loaded")
H.eq(requested, 2, "load asked")
H.eq(fm.LinkID("|Hitem:1234:0|h[x]|h"), 1234, "link id")
H.eq(fm.LinkID(42), nil, "link id of a number")
H.eq(fm.LinkID(H.SECRET), nil, "link id hidden")
H.eq(fm.ItemCount(nil), 0, "count nil")

-- profession: missing or throwing functions give nil
H.eq(fm.ProfessionName(), nil, "no functions")
GetProfessions = function() return 1, 2, 3, 4 end
GetProfessionInfo = function(i) return i == 4 and "Fishing" or "x" end
H.eq(fm.ProfessionName(), "Fishing", "profession")
GetProfessionInfo = function() error("no") end
H.eq(fm.ProfessionName(), nil, "throws")

-- CVar
C_CVar = { GetCVar = function() error("no") end, SetCVar = function() return true end }
H.eq(fm.GetCVar("x"), nil, "cvar throws")
H.eq(fm.SetCVar("x", 1), true, "setcvar")

-- bags
C_Container = { GetContainerNumSlots = function(bag) return bag == 1 and 2 or 0 end,
    GetContainerItemID = function(bag, slot) if slot == 2 then return 77 end end }
local seen = {}
fm.EachBagItem(function(id, bag, slot) seen[#seen + 1] = id .. "@" .. bag .. ":" .. slot end)
H.eq(table.concat(seen, ","), "77@1:2", "bag items")

-- map: name falls back to the zone text, then "?"
C_Map = { GetBestMapForUnit = function() return 12 end, GetMapInfo = function() return { name = "Barrens" } end }
local id, name = fm.Whereabouts()
H.eq(id .. name, "12Barrens", "map")
C_Map = nil
GetZoneText = function() return "Zone" end
H.eq(select(2, fm.Whereabouts()), "Zone", "zone text")
GetZoneText = nil
H.eq(select(2, fm.Whereabouts()), "?", "unknown")

-- alerts and ping do not fail without game functions
fm.Ping(); fm.Alert("hi")
local sounds = {}
PlaySound = function(id) sounds[#sounds + 1] = id end
RaidNotice_AddMessage = function() error("no") end
RaidWarningFrame, ChatTypeInfo = {}, { RAID_WARNING = {} }
fm.Alert("x"); fm.Ping()
H.eq(table.concat(sounds, ","), "8959,3175", "sounds")
do -- in immersion mode a text of its own, gone after a while
    local line, later = {}, {}
    function line:SetPoint() end function line:SetText(t) self.text = t end
    function line:Show() self.shown = true end function line:Hide() self.shown = false end
    local now, clock, timer = 100, GetTime, C_Timer
    GetTime, C_Timer = function() return now end, { After = function(_, fn) later[#later + 1] = fn end }
    fm.Root, fm.zenActive = function() return { CreateFontString = function() return line end } end, true
    fm.Alert("one"); H.eq(line.text, "one", "on the screen"); now = 103; fm.Alert("two")
    now = 105.1; later[1](); H.eq(line.shown, true, "the second one has its time"); now = 108.1; later[2](); H.eq(line.shown, false, "over")
    GetTime, C_Timer, fm.zenActive = clock, timer, nil
end

print("core tests ok")
