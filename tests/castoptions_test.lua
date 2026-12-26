-- Offline check: CastOptions.lua: the button opens the small window and the frozen cast window, rows, live changes, reset, and what closes it.
local dir = arg[1] or "."
local H = dofile(dir .. "/tests/harness.lua")
dofile(dir .. "/tests/frame_stub.lua")()
LIVE_FRAMES = LiveFrames()
UISpecialFrames = {}
C_Timer = { After = function() end }
local root = CreateFrame("Frame"); root.w, root.h = 1820, 1024
UIParent.w, UIParent.h = 1820, 1024
local fm, listens, events, said, asked = H.newFm(), {}, {}, nil, nil
fm.Root = function() return root end
fm.Listen = function(name, fn) listens[name] = fn end
fm.On = function(name, fn) events[name] = fn end
fm.Print = function(text) said = text end
fm.Ask = function(spec) asked = spec end
fm.CloseButton = function(f, click) local b = CreateFrame("Button", nil, f); b:SetScript("OnClick", click); return b end
fm.CastScale = function() return 1 end
fm.HideTooltip, fm.ApplyTheme, fm.Redraw = function() end, function() end, function() end
fm.THEMES = { { "blizzard", "Blizzard" } }
loadfile(dir .. "/Defaults.lua")("PylosFishing", fm)
fm.db, fm.char = {}, {}
for k, v in pairs(fm.DEFAULTS.account) do fm.db[k] = v end
assert(fm.db.castLook == "arcs", "the standard"); fm.db.castLook = "window"
fm.mode, fm.NOTICE_PAD = { on = false }, 12
fm.DressNotice = function(f, _, close) f.x = close; f.Write = function() return 60 end end
local inits = {}; fm.OnInit = function(fn) inits[#inits + 1] = fn end
fm.worth = { SOURCES = {}, Auctionator = function() return false end }
fm.data = { ICON_COLORS = {} }; fm.news = { Lines = function() return {} end }; fm.HELP = {}
local demo, middle = {}, 910
fm.castBar = { Demo = function(on) demo.bar = on end, Place = function() demo.placed = (demo.placed or 0) + 1 end, Frame = function() end, Apply = function() end, veil = { SetAlpha = function() end, GetAlpha = function() end } }
fm.flight = { Demo = function(on) demo.catch = on and fm.db.catchEffects end, CenterOf = function() return middle, 500 end }
local bookOpen = true
fm.book = { Close = function() bookOpen = false end, Add = function() end, IsShown = function() return bookOpen end, Frame = function() return root end, Route = function() return { tab = "x" } end }
local win, told
fm.NewDialog = function(name)
    local f = CreateFrame("Frame", name); f.SetPoint = function(_, ...) f.at = { ... } end
    if name == "PylosFishingNewLook" then told = f else win = f end
    return f
end
for _, name in ipairs({ "BarColors", "List", "Options", "Settings", "CastOptions" }) do assert(loadfile(dir .. "/" .. name .. ".lua"))("PylosFishing", fm) end

local fight = false
InCombatLockdown = function() return fight end
fight = true; fm.castOptions.Open(); assert(not win and said, "not in a fight"); fight = false
local open
for _, page in ipairs(fm.settings.Pages()) do for _, group in ipairs(page.groups) do for _, o in ipairs(group.options or {}) do if o.more then open = o.buttons[1][3] end end end end
open(); assert(win.shown and demo.bar == true and demo.catch == true and not bookOpen, "the window, the cast window with all it has; the journal is out of the way")
local function Shown() -- the fields of the rows, from the top
    local out = {}
    for _, o in ipairs(fm.settings.CAST) do if fm.settings.Row(o).frame.shown then out[#out + 1] = o.field or o.color end end
    return table.concat(out, " ")
end
local COLORS = " cast mount early good bad arcIconColors lure food"
assert(Shown() == "castLook themeCast castScale catchEffects catchOpacity" .. COLORS, Shown())
local high = win.h
assert(win.at[1] == "TOPLEFT" and win.at[4] == 1170, "right of it")
fm.db.castLook = "arcs"; fm.settings.Refresh()
assert(Shown() == "castLook arcStyle arcScale arcOpacity arcFadeButtons catchEffects catchOpacity catchSide" .. COLORS, Shown())
assert(win.h > high, "as high as its rows")
fm.db.catchSide = "right"; fm.settings.Refresh(); assert(win.at[1] == "TOPRIGHT" and win.at[4] == 650, "the catches stand on the right: left of it")
win.at = nil; fm.settings.Refresh(); assert(not win.at, "stays where it was dragged")
fm.db.catchEffects = false; fm.settings.Refresh(); assert(demo.catch == false, "no catches any more"); assert(fm.settings.Row(fm.settings.CAST[9]).frame.alpha == 0.45, "dim")

-- reset: a question first, then only what is in this window
fm.db.barColors, fm.db.cardReveal, fm.db.castTimer = { cast = { 1, 0, 0 } }, false, false
fm.settings.AskCast(); assert(asked and fm.db.barColors); asked.run()
assert(fm.db.barColors == nil and fm.db.castLook == fm.DEFAULTS.account.castLook and fm.db.catchEffects and fm.db.cardReveal == false and fm.db.castTimer == false, "only these")

-- what closes it
listens.LINE_OUT(); assert(not win.shown and demo.bar == false and demo.catch == false, "a cast")
open(); assert(win.shown and demo.bar); events.PLAYER_REGEN_DISABLED(); assert(not win.shown and demo.bar == false, "a fight")
open(); local picker = 0; ColorPickerFrame = { Hide = function() picker = picker + 1 end }; fm.barColors.picking = "cast"; win:Hide(); assert(picker == 1, "the color picker goes with it")
-- the notice after the first cast with the arcs, once
local Result = listens.CAST_RESULT
local buttons = {}
local real = fm.list.Button; fm.list.Button = function(parent, text, click) buttons[text or ""] = click; return real(parent, text, click) end
fm.db.castLook, fm.db.castTimer = "arcs", true
Result("catch"); assert(not told, "not without fishing mode"); fm.mode.on = true
fm.db.castTimer = false; Result("catch"); assert(not told, "not without the cast window"); fm.db.castTimer = true
fm.db.castLook = "window"; Result("catch"); assert(not told, "not with the other look"); fm.db.castLook = "arcs"
Result("catch"); assert(told.shown and told.at[1] == "TOPLEFT" and not fm.db.arcsTold, "beside the arcs, away from the catches")
listens.LINE_OUT(); assert(told.shown, "a cast does not close it")
events.PLAYER_REGEN_DISABLED(); assert(not told.shown and not fm.db.arcsTold, "a fight does, for now"); Result("missed"); assert(told.shown, "again")
buttons.Customize(); assert(not told.shown and win.shown and demo.bar and fm.db.arcsTold, "to the options"); win:Hide()
Result("catch"); assert(not told.shown, "only once")
fm.castOptions.Tell(); demo.placed = 0; local look = told.look; assert(look.text == "Old look"); told.at = nil
look:click(); assert(fm.db.castLook == "window" and demo.placed == 1 and told.shown and look.text == "New look", "the old look, it stays open")
look:click(); assert(fm.db.castLook == "arcs" and demo.placed == 2 and told.shown and look.text == "Old look" and not told.at, "and back, at its place"); told:Hide()
fm.db.castLook, fm.db.arcsTold = "arcs", false; fm.castOptions.Tell(); told.x(); assert(fm.db.arcsTold and fm.db.castLook == "arcs", "X: seen")
fm.db.arcsTold, fm.newPlayer = false, true; for _, fn in ipairs(inits) do fn() end; assert(fm.db.arcsTold, "a new player knows no other")
print("cast options ok")
