-- The colors of the bars in the cast window, in both looks. db.barColors holds what the user picked: { name = { r, g, b } }.
local _, fm = ...
local barColors = {}
fm.barColors = barColors

local STANDARD = {
    cast = { 0.4, 0.7, 1 }, mount = { 1, 0.55, 0.15 }, lure = { 0.75, 0.55, 1 }, food = { 0.3, 0.88, 0.78 },
    early = { 1, 0.82, 0.1 }, -- a press casts again
    good = { 0.2, 0.9, 0.3 }, bad = { 1, 0.28, 0.12 }, -- cut off, or about to end
}
local DARKEST = 0.5 -- of the brightest part: a darker bar is not seen at night

barColors.picking = nil -- the one in the color picker: the cast window shows it meanwhile

function barColors.Get(name) return fm.db.barColors and fm.db.barColors[name] or STANDARD[name] end

-- step: "lure" or "food", id: the item that is on
function barColors.OfItem(step, id)
    return fm.db.arcIconColors and barColors.picking ~= step and fm.data.ICON_COLORS[id] or barColors.Get(step)
end

function barColors.Changed(name) return fm.db.barColors ~= nil and fm.db.barColors[name] ~= nil end

-- the standard one is not stored; without r: back to it
function barColors.Set(name, r, g, b)
    local own, usual = fm.db.barColors or {}, STANDARD[name]
    if r then
        local top = math.max(r, g, b)
        if top == 0 then
            r, g, b = DARKEST, DARKEST, DARKEST
        elseif top < DARKEST then
            r, g, b = r * DARKEST / top, g * DARKEST / top, b * DARKEST / top
        end
    end
    local same = not r or math.abs(r - usual[1]) + math.abs(g - usual[2]) + math.abs(b - usual[3]) < 0.01
    own[name] = not same and { r, g, b } or nil
    fm.db.barColors = next(own) and own or nil
end

-- the game's own color picker; `changed` after every step. Escape, Cancel and a click beside it bring the old color back.
local hooked
function barColors.Pick(name, changed)
    local picker, was = ColorPickerFrame, barColors.Get(name)
    if not hooked then
        hooked = true
        picker:HookScript("OnHide", function() barColors.picking = nil end)
    end
    picker:SetupColorPickerAndShow({ r = was[1], g = was[2], b = was[3],
        swatchFunc = function() barColors.Set(name, picker:GetColorRGB()); changed() end,
        cancelFunc = function() barColors.Set(name, was[1], was[2], was[3]); changed() end })
    barColors.picking = name
end
