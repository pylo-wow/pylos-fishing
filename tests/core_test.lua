-- Offline check: Core.lua formatting helpers, defaults and the event/tick bus.
local repo = arg and arg[1] or "."
local frameScripts, registered = {}, {}
CreateFrame = function()
    local f = {}
    function f:RegisterEvent(e) registered[e] = true end
    function f:RegisterUnitEvent(e, unit) registered[e] = unit end
    function f:SetScript(name, fn) frameScripts[name] = fn end
    return f
end
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
GetTime = function() return 0 end
local ns = {}
for _, f in ipairs({ "Defaults", "Locale", "Core", "Look" }) do assert(loadfile(repo .. "/" .. f .. ".lua"))("PylosFishing", ns) end

assert(ns.Duration(45) == "45s" and ns.Duration(185) == "3m 5s" and ns.Duration(7800) == "2h 10m"
    and ns.Duration(100000) == "1d 3h" and ns.Duration(-5) == "0s", "durations")
assert(ns.Money(0):find("^0") and ns.Money(12345):find("^1|T") and ns.Money(100):find("^1|T.*Silver"), "money")
assert(ns.Shorten("abcdef", 5) == "ab..." and ns.Shorten("abc", 4) == "abc" and ns.Shorten(nil, 3) == "", "truncate")
assert(ns.Shorten("\195\164\195\182\195\188xyz", 5) == "\195\164\195\182...", "truncate counts characters, not bytes")
assert(ns.LinkID("|cff|Hitem:6291::|h[x]|h") == 6291 and ns.LinkID(5) == nil, "item id from link")
-- the record logs are written only while PylosDev is loaded (looked up once)
IsAddOnLoaded = function(name) return name == "PylosDev" end
assert(ns.Collecting() == true, "PylosDev loaded: collecting")
IsAddOnLoaded = function() return false end
assert(ns.Collecting() == true, "looked up once")
assert(ns.ItemCount(nil) == 0 and ns.ItemName(nil) == nil and ns.ItemLink(nil) == "[?]", "nil item")

-- defaults fill missing keys without touching saved ones, and copy tables
local order, ticks = {}, 0
PylosFishingDB = { rightClickCast = false, zoneStats = { zone = 1 }, achievements = { 1 }, zenNames = true }
ns.OnInit(function() order[#order + 1] = "init" end)
ns.OnLogin(function() order[#order + 1] = "login" end)
ns.OnTick(function() ticks = ticks + 1 end)
assert(registered.ADDON_LOADED and registered.PLAYER_LOGIN, "core events registered")
ns.On("UNIT_AURA", function() end)
assert(registered.UNIT_AURA == "player", "unit events only for the player")
frameScripts.OnEvent(nil, "ADDON_LOADED", "Other"); assert(#order == 0, "other addons ignored")
frameScripts.OnEvent(nil, "ADDON_LOADED", "PylosFishing")
assert(PylosFishingDB.achievements == nil and PylosFishingDB.zenNames == nil and PylosFishingDB.deadKeysGone, "dead keys dropped once")
assert(PylosFishingDB.rightClickCast == false and PylosFishingDB.zoneStats, "live keys kept")
assert(PylosFishingDB.rightClickCast == false and PylosFishingDB.zoneStats.zone == 1, "saved values kept")
assert(PylosFishingDB.castTimer == true and PylosFishingDB.minimapButton == true, "defaults filled")
assert(PylosFishingDB.boxContents ~= nil and ns.db == PylosFishingDB and ns.char == PylosFishingCharDB)
frameScripts.OnUpdate(nil, 5); assert(ticks == 0, "no ticks before login")
frameScripts.OnEvent(nil, "PLAYER_LOGIN")
assert(order[1] == "init" and order[2] == "login" and ns.ready and ns.skillName == "Fishing")
frameScripts.OnUpdate(nil, 0.4); assert(ticks == 0, "less than a second")
frameScripts.OnUpdate(nil, 0.7); assert(ticks == 1, "one tick per second")

-- one failing handler does not stop the next one
local seen = {}
ns.Listen("X", function() error("boom") end)
ns.Listen("X", function(a) seen[#seen + 1] = a end)
ns.Fire("X", 7); assert(seen[1] == 7, "bus continues after an error")
ns.WhenMode(function(on) seen[#seen + 1] = on end); ns.ModeChanged(true); assert(seen[2] == true)
-- the window look: a box frame outside the window, dressed on its first show with the bronze Dialog frame
local made = {}
CreateFrame = function()
    local fr = { points = {}, scripts = {} }
    function fr:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function fr:SetFrameLevel(l) self.level = l end
    function fr:GetFrameLevel() return 7 end
    function fr:CreateTexture() local t = {}; setmetatable(t, { __index = function() return function() end end }); return t end
    function fr:SetScript(n, fn) self.scripts[n] = fn end
    function fr:IsVisible() return false end
    made[#made + 1] = fr
    return fr
end
NineSliceUtil = { GetLayout = function(n) return n == "Dialog" end, ApplyLayoutByName = function(box, n) box.layout = n end }
local win = { GetFrameLevel = function() return 7 end }
local box = ns.ApplyWindowStyle(win, 6)
assert(box == win.fmBox and ns.ApplyWindowStyle(win) == box, "one box per window")
assert(box.level == 6 and box.points[1][4] == -6 and box.points[1][5] == 6, "a level below, 6 px outside")
assert(not box.layout, "not dressed before it is shown")
box.scripts.OnShow(box)
assert(box.layout == "Dialog", "bronze Dialog frame on the first show")
-- the fish window's look for a window without a title: its metal frame, or stone and bronze without that layout
local plain = { GetFrameLevel = function() return 7 end }
assert(ns.ApplyPanelStyle(plain, 6) == plain.fmBox and plain.fmBox.layout == nil, "no such layout: the stone and bronze box")
NineSliceUtil.GetLayout = function(n) return n == "Dialog" or n == "ButtonFrameTemplateNoPortrait" end
local page = { GetFrameLevel = function() return 7 end }
local pbox = ns.ApplyPanelStyle(page, 6)
assert(pbox == page.fmBox and ns.ApplyPanelStyle(page) == pbox and pbox.layout == "ButtonFrameTemplateNoPortrait"
    and pbox.level == 6 and pbox.points[1][4] == -6, "the metal frame of the fish window, a level below, 6 px outside")
-- immersion mode: the game's tooltip is hidden, an own one stands in
GameTooltip = { Hide = function() end }
local own = { shown = true, SetFrameStrata = function() end, Hide = function(self) self.shown = false end }
CreateFrame = function() return own end
ns.Root = function() return {} end
assert(ns.Tooltip() == GameTooltip, "normal: the game's tooltip")
ns.zenActive = true
assert(ns.Tooltip() == own, "immersion: an own tooltip")
ns.zenActive = false
ns.HideTooltip(); assert(own.shown == false, "hiding closes the own one too")
local root, parent = {}, nil
ns.Root = function() return root end
ns.ApplyWindowStyle = function() end
CreateFrame = function(_, _, p) parent = p; return { SetFrameStrata = function() end, SetClampedToScreen = function() end, EnableMouse = function() end } end
ns.NewDialog("x"); assert(parent == root, "a dialog stays visible in immersion mode")
print("core tests ok")
