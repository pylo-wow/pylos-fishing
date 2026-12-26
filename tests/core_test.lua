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
C_Spell = { GetSpellName = function() return "Fishing" end }
local ns = {}
for _, f in ipairs({ "Defaults", "Locale", "Core", "Look" }) do assert(loadfile(repo .. "/" .. f .. ".lua"))("PylosFishing", ns) end

assert(ns.Duration(45) == "45s" and ns.Duration(185) == "3m 5s" and ns.Duration(7800) == "2h 10m"
    and ns.Duration(100000) == "1d 3h" and ns.Duration(-5) == "0s", "durations")
assert(ns.Money(0):find("^0") and ns.Money(12345):find("^1|T") and ns.Money(100):find("^1|T.*Silver"), "money")
assert(ns.Shorten("abcdef", 5) == "ab..." and ns.Shorten("abc", 4) == "abc" and ns.Shorten(nil, 3) == "", "truncate")
assert(ns.Shorten("\195\164\195\182\195\188xyz", 5) == "\195\164\195\182...", "truncate counts characters, not bytes")
assert(ns.LinkID("|cff|Hitem:6291::|h[x]|h") == 6291 and ns.LinkID(5) == nil, "item id from link")
assert(ns.ItemCount(nil) == 0 and ns.ItemName(nil) == nil and ns.ItemLink(nil) == "[?]", "nil item")

do -- shift-click: the link into the chat, by the new or the old name of the function; without shift the click goes on
    local held, said, item = false, {}, ns.ItemLink
    ns.ItemLink = function(id) return "item" .. id end
    IsShiftKeyDown = function() return held end
    ChatEdit_InsertLink = function(text) said[#said + 1] = "old " .. text end
    assert(ns.ClickLink(6291) == false and #said == 0, "no shift")
    held = true; assert(ns.ClickLink(nil) == false, "nothing to link")
    assert(ns.ClickLink(6291) == true and said[1]:find("^old "), "the old one")
    ChatFrameUtil = { InsertLink = function(text) said[#said + 1] = "new " .. text end }
    assert(ns.ClickLink(6291) and said[2]:find("^new "), "the new one first")
    IsShiftKeyDown, ChatEdit_InsertLink, ChatFrameUtil, ns.ItemLink = nil, nil, nil, item
end

-- defaults fill missing keys without touching saved ones, and copy tables
local order, ticks = {}, 0
PylosFishingDB = { keyPrepares = false, keyReels = false, rightClickCast = false, zoneStats = { zone = 1 }, windowScale = 120 }
ns.OnInit(function() order[#order + 1] = "init" end)
ns.OnLogin(function() order[#order + 1] = "login" end)
ns.OnTick(function() ticks = ticks + 1 end)
assert(registered.ADDON_LOADED and registered.PLAYER_LOGIN, "core events registered")
ns.On("UNIT_AURA", function() end)
assert(registered.UNIT_AURA == "player", "unit events only for the player")
frameScripts.OnEvent(nil, "ADDON_LOADED", "Other"); assert(#order == 0, "other addons ignored")
frameScripts.OnEvent(nil, "ADDON_LOADED", "PylosFishing")
assert(PylosFishingDB.autoSupplies == false and PylosFishingDB.keyPrepares == nil and PylosFishingDB.keyReels == nil, "preparing was off: nothing is used unasked")
assert(PylosFishingDB.rightClickCast == false and PylosFishingDB.zoneStats, "live keys kept")
assert(PylosFishingDB.rightClickCast == false and PylosFishingDB.zoneStats.zone == 1, "saved values kept")
assert(PylosFishingDB.castTimer == true and PylosFishingDB.minimapButton == true, "defaults filled")
assert(PylosFishingDB.castScale == 120, "the cast window keeps the size it had with the fish window")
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
NineSliceUtil = { GetLayout = function() return true end, ApplyLayoutByName = function(box, n) box.layout = n end }
-- the fish window's look for a window without a title: its frame layout, the lower corners also on top, turned over
local function Tex()
    local t = { points = {} }
    function t:SetTexCoord(...) self.coord = { ... } end
    function t:SetAtlas(a, own) self.atlas, self.used = a, self.coord; if own then self.w, self.h = 95, 100 end end
    function t:GetSize() return self.w, self.h end
    function t:SetColorTexture() self.color = true end
    function t:SetShown(on) self.shown = on end
    function t:SetSize(w, h) self.w, self.h = w, h end
    function t:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function t:GetPoint() return "", nil, "", self.x, self.y end
    return t
end
local metal
CreateFrame = function()
    metal = { SetAllPoints = function(self) self.all = true end, SetFrameLevel = function(self, l) self.level = l end }
    return metal
end
NineSliceUtil.ApplyLayoutByName = function(box, n)
    box.layout = n
    for _, key in ipairs({ "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner", "TopEdge" }) do box[key] = Tex() end
    box.BottomLeftCorner.x, box.BottomLeftCorner.y, box.BottomRightCorner.x, box.BottomRightCorner.y = -13, -8, 2, -8 -- as Forever has them
end
assert(ns.ApplyPanelStyle({ CreateTexture = Tex }, 9) == metal and metal.all and metal.level == 9 and metal.layout == "PortraitFrameTemplate",
    "the frame layout of the fish window, on the edges of the page")
local top, bottom = metal.TopLeftCorner, metal.BottomLeftCorner
assert(top.atlas == "UI-Frame-Metal-CornerBottomLeft" and bottom.atlas == top.atlas and top.h == 30 and bottom.h == 30, "no title bar in the corners")
assert(top.used[3] == 1 and top.used[4] == 0.7 and bottom.used[3] == 0.7 and bottom.used[4] == 1, "the upper one turned over, both cut to the bend")
local right = metal.TopRightCorner.points[1]
assert(top.points[1][1] == "TOPLEFT" and top.points[1][2] == -13 and top.points[1][3] == 8, "as far out as the lower left corner")
assert(right[1] == "TOPRIGHT" and right[2] == 2 and right[3] == 8, "as far out as the lower right corner: no step in the side bar")
assert(metal.TopEdge.atlas == "_UI-Frame-Metal-EdgeBottom" and metal.TopEdge.used[3] == 1, "no title bar in the upper edge")
-- the theme: every kind of window changes its background at once, a window built later has it from the start
do
    local made
    local function Host(more)
        local f = more or {}
        f.CreateTexture = function() local tex = Tex(); setmetatable(tex, { __index = function() return function() end end }); made[#made + 1] = tex; return tex end
        f.GetFrameLevel = function() return 7 end
        return f
    end
    local keep = CreateFrame
    local function Build(how) -- the backgrounds of a new window: { the art of the game }, the glass
        made = {}
        local stone = Tex()
        if how == "skills" then ns.SkillsBackground(Host({ Bg = stone }))
        elseif how == "panel" then CreateFrame = keep; ns.ApplyPanelStyle(Host(), 1); stone = nil
        else
            local box, win = Host({ points = {}, SetPoint = function(self, ...) self.points[#self.points + 1] = { ... } end, SetFrameLevel = function(self, l) self.level = l end }), Host()
            CreateFrame = function() CreateFrame = keep; return box end
            ns.ApplyWindowStyle(win); stone = nil
            assert(win.fmBox == box and box.level == 6 and box.points[1][2] == -6 and box.points[1][3] == 6, "a level below, 6 px outside")
            assert(metal.level == 7 and metal.layout == "PortraitFrameTemplate", "the frame of the fish window")
        end
        local glass, art = nil, { stone }
        for _, tex in ipairs(made) do if rawget(tex, "color") then glass = tex else art[#art + 1] = tex end end
        assert(glass and #art >= 1, how .. ": art and glass")
        return function(want, what)
            assert(glass.shown == want, how .. ": " .. what)
            for _, tex in ipairs(art) do assert(tex.shown == not want, how .. ": art, " .. what) end
        end
    end
    local kinds, checks = { "skills", "panel", "dialog" }, {}
    assert(ns.db.theme == "glass", "Blizzard Glass is the standard")
    ns.db.theme = "blizzard"
    for i, how in ipairs(kinds) do checks[i] = Build(how); checks[i](false, "as in the game") end
    ns.db.theme = "glass"; ns.ApplyTheme()
    for _, check in ipairs(checks) do check(true, "changed at once") end
    for _, how in ipairs(kinds) do Build(how)(true, "built later") end
    ns.db.theme = "blizzard"; ns.ApplyTheme()
    for _, check in ipairs(checks) do check(false, "and back") end
    do -- the journal and the cast window have a theme of their own
        made = {}; ns.SkillsBackground(Host({ Bg = Tex() }), "themeJournal", true); local glass
        for _, tex in ipairs(made) do if rawget(tex, "color") then glass = tex end end
        assert(glass.shown == true, "glass while the fish window has the stone"); ns.db.themeJournal = "blizzard"; ns.ApplyTheme(); assert(glass.shown == false, "changed for itself")
        assert(glass.points[1][2] == 7, "without a portrait the ground begins at the left bar")
    end
    CreateFrame = keep
    -- no window has a background of its own beside the theme
    for name in io.popen('dir /b "' .. repo:gsub("/", "\\") .. '\\*.lua"'):lines() do
        if name ~= "Look.lua" then
            local file = io.open(repo .. "/" .. name); local text = file:read("*a"); file:close()
            assert(not text:find("General%-BG") and not text:find("Background%-Rock"), name .. " paints its background without the theme")
        end
    end
end
do local keep = ns.Language; ns.Language = function() return "enUS" end; assert(ns.Distance(999.6) == "999 yd" and ns.Distance(1240) == "1.2k yd", "yards"); ns.Language = function() return "deDE" end; assert(ns.Distance(80.2) == "80 m" and ns.Distance(3260) == "3,3 km", "metres"); ns.Language = keep end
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
CreateFrame = function(_, _, p) parent = p; return { SetFrameStrata = function() end, SetClampedToScreen = function() end, EnableMouse = function() end, Hide = function() end } end
ns.AddWindow = function() end
ns.NewDialog("x"); assert(parent == root, "a dialog stays visible in immersion mode")
print("core tests ok")
