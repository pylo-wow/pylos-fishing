-- Offline check of Camping.lua: the campfire button takes the best kit in the bags, a click macro is set for each item,
-- nothing is set in a fight, the tooltip is the item's own lines without anything an addon adds.
local dir = arg[1]
local Frame = dofile(dir .. "/tests/frame_stub.lua")()
LIVE_FRAMES = LiveFrames()
local H = dofile(dir .. "/tests/harness.lua")
local fm = H.newFm()
local counts = {}
fm.ItemCount = function(id) return counts[id] or 0 end
fm.ItemName = function() return "Name" end
fm.ItemIcon = function() return nil end
fm.HideTooltip = function() end
local cooldowns = {}
C_Container = { GetItemCooldown = function(id) local c = cooldowns[id] or { 0, 0 }; return c[1], c[2], 1 end }
fm.Sweep = function(b, start, duration) b.sweep = start and start .. "+" .. duration or nil end
fm.CloseButton = function(f, click) local b = CreateFrame("Button", nil, f); b:SetScript("OnClick", click); return b end
fm.ApplyPanelStyle, fm.db = function() end, {}
fm.book = { MakeTab = function(parent, def, click) local t = Frame("tab"); t.Icon, t.click = Frame(), click; return t end }
local panel = Frame("panel"); panel:SetSize(300, 400); fm.PanelFrame = function() return panel end
assert(loadfile(dir .. "/Notice.lua"))("PylosFishing", fm)
assert(loadfile(dir .. "/Camping.lua"))("PylosFishing", fm)
local function eq(a, b, m) assert(a == b, m .. ": got " .. tostring(a) .. ", wanted " .. tostring(b)) end

local ITEMS = fm.camp.ITEMS
assert(#ITEMS == 3 and ITEMS[1].name == "Campfire" and ITEMS[2].ids[1] == 279965 and ITEMS[3].ids[1] == 279966, "three items")
assert(fm.camp.Pick(ITEMS[1]) == nil, "nothing in the bags")
counts[279981], counts[279974] = 3, 1
local id, n = fm.camp.Pick(ITEMS[1])
assert(id == 279974 and n == 1, "the best kit is taken")
counts[279974] = nil
id, n = fm.camp.Pick(ITEMS[1]); assert(id == 279981 and n == 3, "else the next one")

fm.camp.Refresh()
local cells = {}
for _, f in ipairs(ALL_FRAMES) do if f.attrs.type == "macro" then cells[#cells + 1] = f end end
eq(#cells, 3, "one secure button per item")

eq(cells[1].attrs.macrotext, "/use item:279981", "campfire: the kit in the bags")
assert(cells[2].attrs.macrotext == nil and cells[3].attrs.macrotext == nil, "nothing to use: no macro")
counts[279965], counts[279966] = 1, 2
fm.camp.Refresh()
assert(cells[2].attrs.macrotext == "/use item:279965" and cells[3].attrs.macrotext == "/use item:279966", "rack and hut")

-- the macro follows the bags with the next draw
counts[279974] = 1
eq(cells[1].attrs.macrotext, "/use item:279981", "unchanged until drawn")
fm.camp.Refresh()
eq(cells[1].attrs.macrotext, "/use item:279974", "the new kit after the draw")

-- the cooldown: none, one, of several kits the longest, also with the used one gone from the bags
eq(cells[1].sweep, nil, "ready")
cooldowns[279965] = { 100, 600 }; for _, fn in ipairs(fm.handlers.BAG_UPDATE_COOLDOWN) do fn() end
eq(cells[2].sweep, "100+600", "the rack waits"); eq(cells[3].sweep, nil, "the hut does not")
cooldowns[279961], cooldowns[279981] = { 90, 60 }, { 100, 300 }; fm.camp.Refresh(); eq(cells[1].sweep, "100+300", "the longest of the kits")
cooldowns = {}; fm.camp.Refresh(); eq(cells[1].sweep, nil, "ready again")

-- a click counts the item as used (when it has left the bags)
local used = {}
fm.steps = { WhenUsed = function(id) used[#used + 1] = id end }
cells[2].scripts.PostClick(cells[2])
eq(table.concat(used, ","), "279965", "click: counted")
cells[2].id = nil; cells[2].scripts.PostClick(cells[2])
eq(#used, 1, "nothing in the bags: nothing counted"); cells[2].id = 279965

-- the tooltip: name, the lines of the item data (not the first, that is the name), the hint
local added = {}
fm.Tooltip = function()
    local t = Frame()
    t.SetOwner = function() end
    t.SetText = function(_, text) added[#added + 1] = "T:" .. text end
    t.AddLine = function(_, text) added[#added + 1] = text end
    t.Show = function() end
    return t
end
C_TooltipInfo = { GetHyperlink = function(link) assert(link == "item:279965", link); return { lines = { { leftText = "Fishing Rack" }, { leftText = "Use: Sets up a rack.", leftColor = { r = 0, g = 1, b = 0 } }, { leftText = "" } } } end }
cells[2].scripts.OnEnter(cells[2])
eq(table.concat(added, "|"), "T:Name|Use: Sets up a rack.|Click: use", "tooltip")
added = {}; cells[2].id = nil; C_TooltipInfo = nil; cells[2].scripts.OnEnter(cells[2]); eq(table.concat(added, "|"), "T:Name|None in the bags", "nothing to use")
print("camping tests ok")
