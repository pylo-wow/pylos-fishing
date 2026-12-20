-- Offline check: PoolMap.lua (icons for the named pool spots of the shown map, button and sliders).
local dir = arg[1]
dofile(dir .. "/tests/frame_stub.lua")()
local login, shown = nil, true
local canvas = CreateFrame("Frame"); canvas.GetWidth = function() return 1000 end; canvas.GetHeight = function() return 500 end
WorldMapFrame = CreateFrame("Frame")
WorldMapFrame.ScrollContainer = { Child = canvas }
WorldMapFrame.GetMapID = function() return 7 end
WorldMapFrame.IsShown = function() return shown end
local hooks = {}
hooksecurefunc = function(_, _, fn) hooks[#hooks + 1] = fn end
ITEM_QUALITY_COLORS = { [3] = { r = 0, g = 0.4, b = 1 } }
local ns = { boxes = { Is = function(id) return id == 21150 end },
    OnLogin = function(fn) login = fn end, On = function() end,
    IsPoolName = function(n) return n:find("School") ~= nil or n:find("Wreckage") ~= nil end,
    ItemIcon = function(id) return "icon" .. id end,
    GetItemInfo = function(id) return "n", "l", 3 end,
    db = { poolLoot = { ["Sagefish School"] = { [21153] = 12, [21150] = 2 }, ["Floating Wreckage"] = { [21150] = 8, [3820] = 1 } },
        poolSpots = { [7] = { { name = "Sagefish School", x = 0.5, y = 0.2, n = 3, visits = 1 }, { name = "Floating Wreckage", x = 0.3, y = 0.3, n = 2 }, { name = "Oily Blackmouth School", x = 0.5002, y = 0.2, n = 4, visits = 2 },
            { name = "Fishing Bobber", x = 0.1, y = 0.1, n = 1 } } } } }
assert(loadfile(dir .. "/Locale.lua"))("PylosFishing", ns)
assert(loadfile(dir .. "/PoolMap.lua"))("PylosFishing", ns)
login()
assert(#hooks == 2, "map change and zoom hooked")
hooks[1]()
local clusters = {}
for _, fr in ipairs(ALL_FRAMES) do if fr.cluster and fr.shown then clusters[#clusters + 1] = fr.cluster end end
assert(#clusters == 2, "two places: schools sharing one are one icon, the bobber is no pool, got " .. #clusters)
table.sort(clusters, function(p, q) return #p.names > #q.names end)
local shared = clusters[1]
assert(#shared.names == 2 and shared.names[1] == "Oily Blackmouth School" and shared.pools["Sagefish School"].n == 3
    and shared.pools["Oily Blackmouth School"].visits == 2, "the shared place lists both pools with catches and visits")
-- the button opens the panel with the two sliders
local button
for _, fr in ipairs(ALL_FRAMES) do if fr.scripts.OnClick and not fr.spot then button = fr end end
assert(button, "map button")
button.scripts.OnClick()
local sliders = 0
for _, fr in ipairs(ALL_FRAMES) do if fr.scripts.OnValueChanged then sliders = sliders + 1 end end
assert(sliders == 2, "two sliders")
for _, fr in ipairs(ALL_FRAMES) do if fr.scripts.OnValueChanged then fr.scripts.OnValueChanged(fr, 40, true) end end
assert(ns.db.poolMapSize == 40 and ns.db.poolMapOpacity == 40, "sliders store size and opacity")
print("poolmap tests ok")
