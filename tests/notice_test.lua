-- Offline check: Notice.lua (the parts of a notice, what hangs at the fish window) with Camping.lua and the event of
-- ExtraWindow.lua: when they come and go, their order, under or over the fish window, nothing secure moves in a fight.
local dir = arg[1]
local Frame = dofile(dir .. "/tests/frame_stub.lua")()
LIVE_FRAMES = LiveFrames()
local H = dofile(dir .. "/tests/harness.lua")
local eq = H.eq
CreateFrame = (function(make) return function(kind, name, parent, template)
    local f = make(kind, name, parent, template); f.shown, f.parent = true, parent
    f.SetPoint = function(self, ...) self.point = { ... } end
    return f
end end)(CreateFrame)
local fm = H.newFm()
fm.db, fm.char = { extravaganza = {}, extraDone = {} }, {}
fm.ApplyWindowStyle, fm.HideTooltip = function() end, function() end
local counts, bottom, panel = {}, 600, nil
fm.PanelFrame = function() return panel end
fm.ItemCount, fm.ItemName, fm.ItemIcon = function(id) return counts[id] or 0 end, function(id) return "item" .. id end, function(id) return "icon" .. id end
local map = 1434
fm.Whereabouts = function() return map end
local clock = 13 * 3600
fm.db.serverOffset = 0
local sunday = 1797724800
GetServerTime = function() return sunday + clock end
time = GetServerTime
date = function(f, t) return os.date(f:sub(1, 1) == "!" and f or "!" .. f, t) end
eq(os.date("!%w", sunday), "0", "a Sunday")
GetBindLocation = function() return "Booty Bay" end
for _, name in ipairs({ "Notice", "Extravaganza", "Camping", "ExtraWindow" }) do assert(loadfile(dir .. "/" .. name .. ".lua"))("PylosFishing", fm) end
local function Tick() H.runAll(fm.ticks) end
local function Bags() H.emit(fm, "BAG_UPDATE_DELAYED") end
local function At(f) return f.point[1] .. " " .. (f.point[2].name or "?") .. " " .. f.point[5] end

-- the parts: as high as the texts, at least the icon
local n = CreateFrame("Frame"); fm.DressNotice(n, "icon", function() end)
eq(n.w, 300, "width"); eq(n.Write("Title", "Text"), 12 + 34, "the icon is higher"); eq(n.Write("Title"), 46, "without a text")
n = CreateFrame("Frame"); fm.DressNotice(n, nil, function() end); eq(n.Write("Title", "Text"), 12 + 12 + 4 + 12, "no icon: the texts")

-- the camp row: none without the fish window or with empty bags, else only what is there, from the right
Tick(); Bags(); eq(frame_PylosFishingCamp, nil, "no fish window yet")
panel = CreateFrame("Frame", "Panel"); panel.GetBottom = function() return bottom end
map = 1; Tick()
local row = frame_PylosFishingCamp
eq(row.parent, panel, "hangs at the fish window"); eq(row.shown, false, "nothing in the bags: no row"); eq(frame_PylosFishingEvent, nil, "no event elsewhere: no frame")
counts[279981], counts[279966] = 3, 1; Bags()
local cells = {}; for _, f in ipairs(ALL_FRAMES) do if f.attrs.type == "macro" then cells[#cells + 1] = f end end
eq(row.shown, true, "row"); eq(row.h, 46, "height"); eq(cells[2].shown, false, "no rack"); eq(cells[3].point[4] .. " " .. cells[1].point[4], "-12 -50", "from the right edge on, no gap")
eq(cells[1].count.text .. "|" .. cells[3].count.text, "3|", "how many, from two on"); eq(At(row), "TOPLEFT Panel -6", "under the fish window")
H.combat = true; counts[279965] = 1; Bags(); eq(cells[2].shown, false, "nothing changes in a fight"); H.combat = false
H.emit(fm, "PLAYER_REGEN_ENABLED"); eq(cells[2].attrs.macrotext, "/use item:279965", "after it it does")

-- the event: under the row, on Sundays there, by itself; the X keeps it closed until the start
map = 1434; Tick()
local event = frame_PylosFishingEvent
eq(event.shown, true, "before the start"); eq(At(event), "TOPLEFT PylosFishingCamp -6", "under the camp row"); eq(event.h, 34 + 30 + 12, "title and hearthstone")
event.close.scripts.OnClick(); eq(event.shown, false, "closed"); Tick(); eq(event.shown, false, "stays closed")
clock = 14 * 3600 + 60; Tick(); eq(event.shown, true, "it starts: once more"); eq(event.h, 34 + 29 + 10 + 34 + 12, "bar and rare fish")
counts = {}; Bags(); eq(row.shown, false, "the row goes"); eq(At(event), "TOPLEFT Panel -6", "the event moves up")
-- over the fish window without room; in a fight only what is not secure moves
counts[279965] = 1; Bags(); bottom = 100; fm.PlaceHung(); eq(At(row), "BOTTOMLEFT Panel 6", "no room: over it"); eq(At(event), "BOTTOMLEFT PylosFishingCamp 6", "over the row")
H.combat = true; bottom = 600; row.point = "locked"; fm.PlaceHung(); eq(row.point, "locked", "the row stays in a fight"); eq(event.point[1], "BOTTOMLEFT", "and the event beside it"); H.combat = false; fm.PlaceHung(); eq(At(row), "TOPLEFT Panel -6", "after it")
-- over: it stays if it was open, and does not come
clock = 18 * 3600 + 60; Tick(); eq(event.shown, true, "the result stays")
event.close.scripts.OnClick(); Tick(); eq(event.shown, false, "closed"); fm.db.extrasAuto, fm.db.extraClosed = nil, nil; Tick(); eq(event.shown, false, "over: it does not come")
clock = 15 * 3600; Tick(); eq(event.shown, true, "running"); map = 1; Tick(); eq(event.shown, false, "left the zone"); map = 1434; Tick(); eq(event.shown, true, "back"); fm.db.extraWindow = false; Tick(); eq(event.shown, false, "switched off")
-- the mouse on one of them keeps the fish window clear in immersion mode
row.IsVisible = function() return true end; eq(fm.OverHung(), false, "mouse elsewhere"); row.IsMouseOver = function() return true end; eq(fm.OverHung(), true, "on the row")

-- the pool question: whatever closes it, Escape is the game's again (Window.lua)
UISpecialFrames = {}
fm.data, fm.LastCast, fm.MapPosition, fm.CurrentPool = { BOBBER_ENTRY = "1" }, function() end, function() end, nil
fm.NewDialog = function(name, rank) local f = CreateFrame("Frame", name); f:Hide(); fm.AddWindow(f, rank); return f end
fm.AddWindow = nil
for _, name in ipairs({ "Window", "Pools" }) do assert(loadfile(dir .. "/" .. name .. ".lua"))("PylosFishing", fm) end
fm.db.poolSpots, fm.db.poolAsk, fm.db.poolLoot, fm.db.poolStats, fm.db.openFish = { [1434] = { { entry = "Firefin", name = "Firefin", x = 0.5, y = 0.5, n = 9, visits = 2 } } }, true, { Firefin = { [5] = 40 } }, {}, { [1434] = { [5] = 3 } }
local cast = { map = 1434, x = 0.5, y = 0.5, facing = 0, items = { { id = 5, qty = 1 } }, lootEntry = "1", sub = "" }
fm.LastCast, fm.MapPosition = function() return cast end, function() return 0.5, 0.5 end
H.listen(fm, "CATCH", {}); H.advance(0.4)
local ask = frame_PylosFishingPoolAsk
eq(ask and ask.shown, true, "it asks"); eq(frame_PylosFishingEscape.shown, true, "Escape would close it")
frame_PylosFishingPoolAnswer2.scripts.OnClick(frame_PylosFishingPoolAnswer2)
eq(ask.shown, false, "answered"); eq(frame_PylosFishingEscape.shown, false, "Escape is free")
print("notice tests ok")
