-- Offline check: News.lua: the window after an update comes once, when nothing is in its way, and not to new players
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
local panel, line, other, refused = CreateFrame("Frame", "Panel"), false, false, false
fm.PanelFrame = function() return panel end
fm.ShowWindow = function(shown) if refused then return false end panel.shown = shown; return true end
fm.line = { IsOut = function() return line end }
local win, spec
local reading = false
fm.book = { IsShown = function() return reading end }
fm.flyout = { AnyOpen = function() return other or win ~= nil and win.shown end, Create = function(s)
    spec, win = s, CreateFrame("Frame", s.name, s.panel, "PortraitFrameTemplate")
    win.width = 450
    win.SetHeight = function(self, h) self.height = h end
    rawset(win, "Show", function(self) self.shown = true; s.onDock() end)
    return win
end }
assert(loadfile(dir .. "/News.lua"))("PylosFishing", fm)
local news = fm.news
local function Tick() H.runAll(fm.ticks); return win ~= nil and win.shown end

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
other = true; H.eq(Tick(), false, "not over the settings"); other = false
reading = true; H.eq(Tick(), false, "not while the journal is open"); reading = false
H.eq(Tick(), true, "now it comes"); H.eq(spec.title, "Neu in " .. news.version, "title")
assert(win.height > 150, "as high as its texts: " .. tostring(win.height))
-- hidden by the journal or a reload: not read yet, it comes again; closed: never again
win.shown = false; H.eq(Tick(), true, "comes again until it was closed")
win.CloseButton.scripts.OnClick(); H.eq(win.shown, false, "closed"); H.eq(fm.db.newsSeen, news.version, "seen, for all characters")
H.eq(Tick(), false, "once")
-- by hand, any time
panel.shown = false; news.Show(); H.eq(panel.shown and win.shown, true, "opens the fish window with it")
panel.shown, win.shown, refused = false, false, true; news.Show(); H.eq(win.shown, false, "in a fight the fish window stays closed")
panel.shown = true; news.Show(); H.eq(win.shown, false, "nor beside an open one: it could not be docked"); refused = false
-- the next update; a new player
panel.shown = true; news.version = "9.9.9"; H.eq(Tick(), true, "the next version"); win.shown = false
fm.db, fm.newPlayer = {}, true; H.runAll(init); H.eq(Tick(), false, "new player: nothing is new")
print("news tests ok")
