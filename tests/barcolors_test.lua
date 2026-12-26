-- Offline check of the bar colors (BarColors.lua): what is stored, the color picker of the game, back to the usual one.
local dir = arg[1]
local fm = { db = {}, data = { ICON_COLORS = { [5] = { 0.1, 0.9, 0.1 } } } }
assert(loadfile(dir .. "/BarColors.lua"))("PylosFishing", fm)
local colors = fm.barColors
local function Is(name, r, g, b)
    local c = colors.Get(name)
    assert(math.abs(c[1] - r) + math.abs(c[2] - g) + math.abs(c[3] - b) < 1e-6, ("%s: %.2f %.2f %.2f"):format(name, c[1], c[2], c[3]))
end

Is("cast", 0.4, 0.7, 1)
colors.Set("cast", 1, 0, 0); Is("cast", 1, 0, 0); assert(colors.Changed("cast") and not colors.Changed("lure")); Is("lure", 0.75, 0.55, 1)
colors.Set("lure", 0, 1, 0); colors.Set("cast"); Is("cast", 0.4, 0.7, 1); assert(not colors.Changed("cast") and colors.Changed("lure"), "only that one goes back")
colors.Set("lure", 0.75, 0.55, 1); assert(fm.db.barColors == nil, "the usual color is not stored")
colors.Set("food", 0, 0, 0); Is("food", 0.5, 0.5, 0.5); colors.Set("food", 0, 0, 0.1); Is("food", 0, 0, 0.5); colors.Set("food")

-- the color of the item, but while it is being picked the one that is picked
Is("lure", 0.75, 0.55, 1); assert(colors.OfItem("lure", 5)[1] == 0.75)
fm.db.arcIconColors = true; assert(colors.OfItem("lure", 5)[2] == 0.9 and colors.OfItem("lure", 6)[1] == 0.75 and colors.OfItem("lure")[1] == 0.75)
colors.picking = "lure"; assert(colors.OfItem("lure", 5)[1] == 0.75); colors.picking, fm.db.arcIconColors = nil, nil

-- the picker, as the game's: its step function runs already while it is set up
local now, info, hidden, hooks = { 1, 1, 1 }, nil, nil, 0
local at = { "LEFT", nil, "LEFT", 3, 4 }
ColorPickerFrame = { GetPoint = function() return unpack(at, 1, 5) end, ClearAllPoints = function() at = {} end, SetPoint = function(_, ...) at = { ... } end, HookScript = function(_, script, fn) assert(script == "OnHide"); hooks = hooks + 1; hidden = fn end,
    GetColorRGB = function() return now[1], now[2], now[3] end,
    SetupColorPickerAndShow = function(_, i) info = i; now = { i.r, i.g, i.b }; i.swatchFunc() end }
local steps = 0
local function Changed() steps = steps + 1 end
colors.Pick("mount", Changed, "window"); assert(colors.picking == "mount" and fm.db.barColors == nil, "opened: nothing has changed")
now = { 0, 1, 1 }; info.swatchFunc(); Is("mount", 0, 1, 1); assert(steps == 2)
info.cancelFunc({ r = 1, g = 0.55, b = 0.15 }); hidden(); Is("mount", 1, 0.55, 0.15); assert(fm.db.barColors == nil and colors.picking == nil and steps == 3, "cancelled")
colors.Pick("mount", Changed, "window"); now = { 0, 1, 1 }; info.swatchFunc(); hidden(); Is("mount", 0, 1, 1)
colors.Pick("mount", Changed, "window"); now = { 1, 0, 1 }; info.swatchFunc(); info.cancelFunc({}); hidden(); Is("mount", 0, 1, 1)
assert(hooks == 1, "hooked once")
assert(at[1] == "LEFT" and at[4] == 3, "back at its place"); colors.Pick("mount", Changed, "window"); assert(at[1] == "TOP" and at[2] == "window", "beside the arcs"); hidden(); assert(at[1] == "LEFT" and at[5] == 4)
print("bar colors ok")
