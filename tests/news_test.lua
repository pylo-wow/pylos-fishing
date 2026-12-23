-- Offline check: News.lua: the notice after an update comes once, when nothing is in its way, and not to new players
local dir = arg[1] or "."
local H = dofile(dir .. "/tests/harness.lua")
dofile(dir .. "/tests/frame_stub.lua")()
GetLocale = function() return "deDE" end

local fm = H.newFm()
fm.translations, fm.L, fm.LF = nil, nil, nil
assert(loadfile(dir .. "/Locale.lua"))("PylosFishing", fm)
assert(loadfile(dir .. "/Locales/deDE.lua"))("PylosFishing", fm)
local init = {}
fm.OnInit = function(fn) init[#init + 1] = fn end
fm.db, fm.char = {}, {}
local panel, line, asking = CreateFrame("Frame", "Panel"), false, false
fm.PanelFrame = function() return panel end
fm.CloseButton = function(f, click) local b = CreateFrame("Button", nil, f); b:SetScript("OnClick", click); return b end
fm.Root, fm.ApplyWindowStyle, fm.PoolAsking = function() return UIParent end, function() end, function() return asking end
assert(loadfile(dir .. "/Notice.lua"))("PylosFishing", fm)
fm.line = { IsOut = function() return line end }
local reading = false
fm.book = { IsShown = function() return reading end }
assert(loadfile(dir .. "/News.lua"))("PylosFishing", fm)
local news = fm.news
local win
local function Tick() H.runAll(fm.ticks); win = frame_PylosFishingNews; return win ~= nil and win.shown end

-- the content: short, and in German too
assert(#news.points >= 1 and #news.points <= 7, "at most seven points")
for _, p in ipairs(news.points) do
    assert(#p == 3 and p[3]:match("%.$"), "icon, title, a sentence: " .. p[2])
    assert(fm.L(p[2]) ~= p[2] and fm.L(p[3]) ~= p[3], "German text: " .. p[2])
end

H.runAll(init); H.eq(fm.db.newsSeen, nil, "saved data of an older version: not seen yet")
H.eq(Tick(), false, "fish window closed: nothing")
panel.shown = true
H.combat = true; H.eq(Tick(), false, "not in a fight"); H.combat = false
line = true; H.eq(Tick(), false, "not while the line is out"); line = false
asking = true; H.eq(Tick(), false, "the pool question goes first"); asking = false
reading = true; H.eq(Tick(), false, "not while the journal is open"); reading = false
H.eq(Tick(), true, "now it comes"); H.eq(win.title.text, "Neu in " .. news.version, "title")
-- hidden by the pool question or a reload: not read yet, it comes again; closed: never again
news.Hide(); H.eq(win.shown, false, "makes room"); H.eq(Tick(), true, "comes again until it was closed")
win.close.scripts.OnClick(); H.eq(win.shown, false, "closed"); H.eq(fm.db.newsSeen, news.version, "seen, for all characters")
H.eq(Tick(), false, "once")
-- by hand, any time
local route
fm.book.Open, fm.db.newsSeen = function(r) route = r end, nil
panel.shown = false; win.scripts.OnClick(); H.eq(route.tab .. "/" .. route.entry, "settings/New in this version", "its page in the journal"); H.eq(fm.db.newsSeen, news.version, "read there: seen")
fm.list = { GOLD = {} }; H.eq(#news.Lines(), 1 + 3 * #news.points, "all points on it")
-- the next update; a new player
panel.shown = true; news.version = "9.9.9"; H.eq(Tick(), true, "the next version"); win.shown = false
fm.db, fm.newPlayer = {}, true; H.runAll(init); H.eq(Tick(), false, "new player: nothing is new")
print("news tests ok")
