-- Offline check of Camping.lua: the tab opens the window, the campfire button takes the best kit in the bags, a click
-- macro is set for each item, nothing is changed during a fight and it catches up after.
local repo = arg[1]

local function Widget(name)
    local w = { attrs = {}, shown = true, name = name }
    return setmetatable(w, { __index = function(self, key)
        if key == "SetAttribute" then return function(_, k, v) self.attrs[k] = v end end
        if key == "SetShown" then return function(_, s) self.shown = s end end
        if key == "Show" then return function() self.shown = true end end
        if key == "Hide" then return function() self.shown = false end end
        if key == "IsShown" then return function() return self.shown end end
        if key == "GetWidth" then return function() return 300 end end
        if key == "GetHeight" then return function() return 100 end end
        if key == "GetBottom" then return function() return 400 end end
        if key == "GetScale" then return function() return 1 end end
        if key == "SetChecked" then return function(_, c) self.checked = c end end
        if key == "SetScript" then return function(_, event, fn) self[event] = fn end end
        if key == "CloseButton" or key == "Bg" then local c = Widget(key); rawset(self, key, c); return c end
        return function() return Widget() end
    end })
end
local frames = {}
CreateFrame = function(_, name) local w = Widget(name); frames[#frames + 1] = w; return w end
local combat = false
InCombatLockdown = function() return combat end

local counts = {}
local tickFn, events = nil, {}
local panel = Widget("panel")
local clickTab
local fm = {
    L = function(s) return s end,
    db = {},
    ItemCount = function(id) return counts[id] or 0 end,
    ItemName = function() return "Name" end,
    ItemIcon = function() return nil end,
    Tooltip = function() return Widget() end,
    HideTooltip = function() end,
    Root = function() return Widget() end,
    SkillsBackground = function() return nil end,
    PanelFrame = function() return panel end,
    OnTick = function(fn) tickFn = fn end,
    On = function(event, fn) events[event] = fn end,
    flyout = { MakeTab = function(_, def, onTab) clickTab = onTab; local t = Widget("tab"); t.def = def; return t end, AnyShown = function() return false end },
}
assert(loadfile(repo .. "/Camping.lua"))("PylosFishing", fm)

local ITEMS = fm.camp.ITEMS
assert(#ITEMS == 3 and ITEMS[1].name == "Campfire" and ITEMS[2].ids[1] == 279965 and ITEMS[3].ids[1] == 279966, "three items")
assert(fm.camp.Pick(ITEMS[1]) == nil, "nothing in the bags")
counts[279981], counts[279974] = 3, 1
local id, n = fm.camp.Pick(ITEMS[1])
assert(id == 279974 and n == 1, "the best kit is taken")
counts[279974] = nil
id, n = fm.camp.Pick(ITEMS[1]); assert(id == 279981 and n == 3, "else the next one")

local function Cells()
    local list = {}
    for _, f in ipairs(frames) do if f.attrs.type == "macro" then list[#list + 1] = f end end
    return list
end

fm.camp.Refresh()
local window
for _, f in ipairs(frames) do if f.name == "PylosFishingCampWindow" then window = f end end
assert(window and window.shown == false, "built closed")
local cells = Cells()
assert(#cells == 3, "one secure button per item")
assert(clickTab, "the tab was made")

clickTab() -- open
assert(fm.db.campOpen == true and window.shown == true, "the tab opens the window")
cells = Cells()
assert(cells[1].attrs.macrotext == "/use item:279981", "campfire: the kit in the bags")
assert(cells[2].attrs.macrotext == nil and cells[3].attrs.macrotext == nil, "nothing to use: no macro")
counts[279965], counts[279966] = 1, 2
fm.camp.Refresh()
assert(cells[2].attrs.macrotext == "/use item:279965" and cells[3].attrs.macrotext == "/use item:279966", "rack and hut")

-- fight: no change, then it catches up
combat = true
counts[279974] = 1
fm.camp.Refresh()
assert(cells[1].attrs.macrotext == "/use item:279981", "unchanged during the fight")
fm.db.campOpen = false
fm.camp.Refresh()
assert(window.shown == true, "not hidden during the fight")
combat = false
events.PLAYER_REGEN_ENABLED()
assert(window.shown == false, "after the fight: closed")

clickTab()
assert(window.shown == true and cells[1].attrs.macrotext == "/use item:279974", "open again with the new kit")
window.CloseButton.OnClick()
assert(fm.db.campOpen == false and window.shown == false, "the close button closes it")
-- the tooltip: name, the lines of the item data (not the first, that is the name), the hint
local added = {}
fm.Tooltip = function()
    local t = Widget()
    t.SetOwner = function() end
    t.SetText = function(_, text) added[#added + 1] = "T:" .. text end
    t.AddLine = function(_, text) added[#added + 1] = text end
    t.Show = function() end
    return t
end
C_TooltipInfo = { GetHyperlink = function(link) assert(link == "item:279965", link); return { lines = { { leftText = "Fishing Rack" }, { leftText = "Use: Sets up a rack.", leftColor = { r = 0, g = 1, b = 0 } }, { leftText = "" } } } end }
for _, f in ipairs(frames) do
    if f.attrs.type == "macro" and f.entry.ids[1] == 279965 then f.OnEnter(f) end
end
assert(added[1] == "T:Name" and added[2] == "Use: Sets up a rack." and added[3] == "Click: use" and #added == 3, table.concat(added, "|"))
print("camping tests ok")
