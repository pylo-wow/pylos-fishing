local dir = arg[1] or "."
local H = dofile(dir .. "/tests/harness.lua")
dofile(dir .. "/tests/frame_stub.lua")()

-- the frames the settings window asks for, with the few extras the tests look at
local makeFrame = CreateFrame
local made = {}
CreateFrame = function(ftype, name, parent, template)
    local f = makeFrame(ftype, name, parent, template)
    f.ftype, f.template = ftype, template
    f.SetPoint = function(self, ...) self.point = { ... } end -- the last place, to see the indent
    if ftype == "EditBox" then f.GetText = function(self) return self.text end end
    if template == "UICheckButtonTemplate" then f.SetChecked = function(self, v) self.checked = v end end
    if template == "MinimalScrollBar" then
        f.RegisterCallback = function(self, _, fn) self.cb = fn end
        f.SetScrollPercentage = function(self, p) self.pct = p; if self.cb then self.cb(self, p) end end -- like the game: fires OnScroll
    end
    if name == "PylosFishingSettings" then
        f.SetHeight = function(self, h) self.h = h end
        f.SetWidth = function(self, w) self.w = w end
    end
    f.SetNormalAtlas = function(self, atlas) self.atlas = atlas end
    made[#made + 1] = f
    return f
end
ScrollBarMixin = { Event = { OnScroll = "OnScroll" } }
UISpecialFrames = {}
local function byText(text) -- font strings too: the stub makes them without CreateFrame
    for i = #ALL_FRAMES, 1, -1 do if ALL_FRAMES[i].text == text then return ALL_FRAMES[i] end end
end
local function byTemplate(template)
    for i = #made, 1, -1 do if made[i].template == template then return made[i] end end
end
local function click(frame) frame.scripts.OnClick(frame) end
local function visible(text) local f = byText(text); return f ~= nil and f.shown end -- placed by the page
local function has(text) return byText(text) ~= nil end              -- inside a row

local fm = H.newFm()
fm.db = { volume = 1, size = 3, style = "zzz" }
local panel = CreateFrame("Frame", "Panel")
panel.GetWidth = function() return 400 end
panel.GetHeight = function() return 300 end
panel.GetEffectiveScale = function() return 1 end
panel.GetRight = function() return 400 end
panel.GetLeft = function() return 600 end
UIParent.GetEffectiveScale = function() return 1 end
UIParent.GetWidth = function() return 1920 end
UIParent.GetHeight = function() return 334 end -- a small screen: 300 high
local panelCalls, docked, redraws, binds = 0, nil, 0, 0
function fm.PanelFrame() return panel end
function fm.ShowWindow(on) panelCalls = panelCalls + 1; panel:Show() end
function fm.SkillsBackground() end
function fm.StretchArt() end
function fm.Redraw() redraws = redraws + 1 end
function fm.Tooltip() return CreateFrame("Frame") end
function fm.HideTooltip() end
local taken
fm.keys = { Label = function(k) return "<" .. k .. ">" end, Bind = function() binds = binds + 1 end,
    Taken = function() return taken end, Clash = function() end }
local catchResult, catchArgs = true, nil
local padCleared
fm.pad = { Clear = function(field) padCleared = field end, Catch = function(cb, field) catchArgs = { cb, field }; return catchResult end }

local deferredRuns = 0
local sounds = { stops = 0 }
fm.soundTest = { Playing = function() return sounds.on end, Toggle = function(field) sounds.on = sounds.on ~= field and field or nil end,
    Stop = function() sounds.on = nil; sounds.stops = sounds.stops + 1 end }
local deny, changes, wiped, pagesCalls = false, {}, 0, 0
fm.settings = { Pages = function()
    pagesCalls = pagesCalls + 1
    return {
        { name = "General", groups = {
            { name = "Nothing here", options = {
                { kind = "check", field = "hiddenOpt2", label = "Also hidden", visible = function() return false end },
            } },
            { name = "Basics", options = {
                { kind = "check", field = "depOpt", label = "Dependent option", dep = "quickLoot" },
                { kind = "check", field = "idleOpt", label = "Waiting switch", idle = function() return fm.db.volume == 0 and "needs more" or nil end },
                { kind = "check", field = "hiddenOpt", label = "Hidden option", visible = function() return false end },
                { kind = "check", field = "quickLoot", label = "Auto loot", tip = "Loots by itself.",
                    changed = function(v) changes[#changes + 1] = tostring(v); if deny then return false end end },
                { kind = "step", field = "volume", label = "Volume", min = 0, max = 3, step = 1, unit = "%" },
                { kind = "slider", field = "size", label = "Bar size", min = 1, max = 10 },
                { kind = "slider", field = "scale", label = "Scale", min = 1, max = 10, deferred = true, changed = function() deferredRuns = deferredRuns + 1 end },
                { kind = "slider", field = "loud", label = "Loudness", min = 0, max = 100, play = true, value = function() return 30 end },
                { kind = "choice", field = "style", label = "Style", options = { { "a", "Alpha" }, { "b", "Beta" } } },
            } },
            { name = "Keys", options = {
                { kind = "key", field = "castKey", label = "Cast key" },
                { kind = "pad", field = "padCast", title = "Cast button" },
            } },
        } },
        { name = "Data", groups = { { name = "Danger", options = {
            { kind = "buttons", buttons = { { "Wipe everything", 120, function() wiped = wiped + 1 end, confirm = true } } },
        } } } },
    }
end }
loadfile(dir .. "/Flyout.lua")("PylosFishing", fm)
local journal = fm.flyout.Create({ name = "OtherFlyout", title = "Other", panel = panel, tabs = {}, selected = function() end })
journal:Show()
loadfile(dir .. "/Settings.lua")("PylosFishing", fm)
local settings = fm.settings

-- nothing before the window exists
H.eq(settings.Frame(), nil, "no window yet")
settings.Dock()

-- opening: fish window first, journal hidden, window docked and sized
panel:Hide()
settings.Toggle()
local win = settings.Frame()
win.scripts.OnShow() -- the game runs it on Show: the other flyout goes
H.eq(win.name, "PylosFishingSettings", "name")
H.eq(panelCalls, 1, "fish window shown first")
H.eq(journal.shown, false, "journal hidden")
H.eq(win.shown, true, "shown")
H.eq(win.w, 600, "docked 1.5 times as wide as the fish window")
H.eq(win.h, 300, "fixed height, 90% of a small screen")
H.eq(UISpecialFrames[1], "PylosFishingSettings", "Esc closes it")
H.eq(pagesCalls, 1, "Pages once")
local bar = byTemplate("MinimalScrollBar")
H.eq(bar.shown, true, "long page: scroll bar")

-- dependent and conditional options: dim while the other is off, left out (and a group with nothing to show) when not visible
H.eq(visible("Dependent option") or has("Dependent option"), true, "dependent option is there")
H.eq(visible("Hidden option"), false, "an option that says no is left out")
H.eq(visible("Nothing here"), false, "a group without a visible option has no heading")
local depRow
for _, entry in ipairs(made) do if entry.alpha == 0.45 then depRow = entry end end
H.eq(depRow ~= nil, true, "quickLoot is off: the dependent row is dim")

-- a dependent row hangs 18 pixels further in; the tip stands left of the window
local depPlace, plainPlace
for _, entry in ipairs(made) do
    if entry.alpha == 0.45 and entry.point then depPlace = entry.point[4] end
    if entry.alpha ~= 0.45 and entry.point and entry.ftype == "Frame" and entry.scripts.OnMouseUp then plainPlace = plainPlace or entry.point[4] end
end
H.eq(depPlace ~= nil and plainPlace ~= nil and depPlace - plainPlace, 18, "dependent option is indented")
local tipPoint
fm.Tooltip = function() local t = CreateFrame("Frame"); t.SetPoint = function(_, ...) tipPoint = { ... } end; return t end
local anyCheck = byTemplate("UICheckButtonTemplate")
local side = win.side
win.side = "left" -- settings left of the fish window, the tabs on their left edge: the tip stands left of the tabs
anyCheck.scripts.OnEnter(anyCheck)
H.eq(tipPoint[1] == "TOPRIGHT" and tipPoint[2] == win and tipPoint[3] == "TOPLEFT" and tipPoint[4] < -56, true, "tip: left of the settings and their tabs")
win.side = "right" -- settings right of the fish window: the tip stands left of the fish window when there is room
anyCheck.scripts.OnEnter(anyCheck)
H.eq(tipPoint[2] == panel and tipPoint[4] == -4, true, "tip: left of the fish window")
panel.GetLeft = function() return 100 end
anyCheck.scripts.OnEnter(anyCheck)
H.eq(tipPoint[2] == win, true, "tip: no room left of the fish window: left of the settings")
panel.GetLeft = function() return 600 end
win.side = side

-- check box: change, refused change, text click
local checkRow
for _, f in ipairs(made) do if f.scripts.OnMouseUp then checkRow = f end end
local check = byTemplate("UICheckButtonTemplate")
click(check)
H.eq(fm.db.quickLoot, true, "checked")
H.eq(check.checked, true, "shows the value")
deny = true
checkRow.scripts.OnMouseUp(checkRow, "LeftButton")
H.eq(fm.db.quickLoot, true, "refused: value goes back")
H.eq(check.checked, true, "refused: box too")
deny = false
checkRow.scripts.OnMouseUp(checkRow, "RightButton")
H.eq(fm.db.quickLoot, true, "right click does nothing")
checkRow.scripts.OnMouseUp(checkRow, "LeftButton")
H.eq(fm.db.quickLoot, false, "text click toggles")

-- step
local plus, minus = byText("+"), byText("-")
click(plus); click(plus); click(plus); click(plus)
H.eq(fm.db.volume, 3, "clamped at max")
H.eq(has("3%"), true, "value shown with unit")
for _ = 1, 5 do click(minus) end
H.eq(fm.db.volume, 0, "clamped at min")
H.eq(has("Waiting switch (needs more)"), true, "an option that does nothing now says why")
click(plus); H.eq(has("Waiting switch"), true, "and stops saying it"); click(minus)

-- slider: change, no change while refreshing
local slider
for _, f in ipairs(made) do if f.template == "MinimalSliderWithSteppersTemplate" and not slider then slider = f end end
slider.callbacks.OnValueChanged(6.4)
H.eq(fm.db.size, 6, "whole steps")
H.eq(slider.value, 6, "the game's slider shows it")
-- deferred: while the mouse is down only the value moves, the change comes when it is let go
local scaleSlider
for _, f in ipairs(made) do if f.template == "MinimalSliderWithSteppersTemplate" and f ~= slider and not scaleSlider then scaleSlider = f end end
scaleSlider.callbacks.OnInteractStart()
scaleSlider.callbacks.OnValueChanged(4); scaleSlider.callbacks.OnValueChanged(5)
H.eq(fm.db.scale, 5, "dragging sets the value")
H.eq(deferredRuns, 0, "but changes nothing yet")
scaleSlider.callbacks.OnInteractEnd()
H.eq(deferredRuns, 1, "let go: once")
scaleSlider.callbacks.OnValueChanged(7)
H.eq(deferredRuns, 2, "a stepper click is not a drag: at once")

-- a volume: nothing picked shows the standard; its button plays and stops the examples
local loudSlider, playButton
for _, f in ipairs(made) do if f.template == "MinimalSliderWithSteppersTemplate" then loudSlider = f end end
H.eq(loudSlider.value, 30, "the standard")
for _, f in ipairs(made) do if f.atlas and tostring(f.atlas):find("buttons-play", 1, true) then playButton = f end end
click(playButton); H.eq(sounds.on, "loud", "plays"); H.eq(playButton.atlas:find("pause", 1, true) ~= nil, true, "now a pause button")
click(playButton); H.eq(sounds.on, nil, "stopped"); H.eq(playButton.atlas:find("play", 1, true) ~= nil, true, "a play button again")

-- choice: a dropdown; an unknown value counts as the first, picking an entry sets it
local dd
for _, f in ipairs(made) do if f.template == "WowStyle1DropdownTemplate" and f.radios and f.radios[1].text == "Alpha" then dd = f end end
H.eq(dd.radios[1].selected, true, "unknown shown as first")
dd.radios[2].pick()
H.eq(fm.db.style, "b", "picked")
H.eq(dd.radios[2].selected and not dd.radios[1].selected, true, "shows the new one")

-- cast key
local binds_ = {}
for _, f in ipairs(made) do if f.text == "Bind" then binds_[#binds_ + 1] = f end end
local keyBind, padBind = binds_[1], binds_[2]
H.eq(has("Cast key: |cffffd200not bound|r"), true, "not bound")
H.combat = true
click(keyBind)
H.eq(keyBind.text, "Bind", "no binding in combat")
H.combat = false
click(keyBind)
H.eq(keyBind.text, "Which key?", "asking")
local binder = made[#made]
local mods = {}
IsAltKeyDown = function() return mods.alt end
IsControlKeyDown = function() return mods.ctrl end
IsShiftKeyDown = function() return mods.shift end
binder.scripts.OnKeyDown(binder, "LSHIFT")
H.eq(fm.db.castKey, nil, "lone modifier")
mods.ctrl, mods.shift = true, true
taken = "Jump"
fm.texts = {}
local before = binds
binder.scripts.OnKeyDown(binder, "F")
H.eq(fm.db.castKey, "CTRL-SHIFT-F", "key with modifiers in order")
H.eq(binds, before + 1, "bound")
H.eq(keyBind.text, "Bind", "asking ended")
H.eq(has("Cast key: |cffffd200<CTRL-SHIFT-F>|r"), true, "shown")
mods = {}
click(keyBind)
binder.scripts.OnKeyDown(binder, "ESCAPE")
H.eq(fm.db.castKey, "CTRL-SHIFT-F", "Esc keeps it")
H.eq(keyBind.text, "Bind", "Esc stops")
click(keyBind)
binder.scripts.OnEvent(binder, "GLOBAL_MOUSE_DOWN", "LeftButton")
binder.scripts.OnEvent(binder, "GLOBAL_MOUSE_DOWN", "RightButton")
H.eq(fm.db.castKey, "CTRL-SHIFT-F", "left and right do nothing")
binder.scripts.OnEvent(binder, "GLOBAL_MOUSE_DOWN", "Button4")
H.eq(fm.db.castKey, "BUTTON4", "mouse button 4")
click(keyBind)
binder.scripts.OnEvent(binder, "GLOBAL_MOUSE_DOWN", "MiddleButton")
H.eq(fm.db.castKey, "BUTTON3", "middle button")
click(keyBind); click(keyBind)
H.eq(keyBind.text, "Bind", "second click stops")
click(keyBind)
win.scripts.OnHide(win)
H.eq(keyBind.text, "Bind", "hiding stops")
local crosses = {}
for _, f in ipairs(made) do if f.text == "X" then crosses[#crosses + 1] = f end end
for _, cross in ipairs(crosses) do click(cross) end
H.eq(#crosses, 2, "one for the key, one for the controller button")
H.eq(fm.db.castKey, nil, "cleared")
H.eq(padCleared, "padCast", "the controller button too")

-- controller button
click(padBind)
H.eq(catchArgs[2], "padCast", "slot named")
H.eq(padBind.text, "Which button?", "waiting")
fm.db.padCast = "PAD1"
catchArgs[1]("PAD1")
H.eq(padBind.text, "Bind", "done")
H.eq(has("Cast button: |cffffd200<PAD1>|r"), true, "label")
catchResult = false
click(padBind)
H.eq(padBind.text, "Bind", "Catch refused")

-- buttons with confirmation
local pageTabs = {} -- the side tabs: General is 1, Data is 2
for _, f in ipairs(made) do if f.key == 1 then pageTabs.General = f elseif f.key == 2 then pageTabs.Data = f end end
click(pageTabs.Data)
H.eq(bar.shown, false, "short page: no scroll bar")
local wipe = byText("Wipe everything")
click(wipe)
H.eq(wiped, 0, "first click only asks")
H.eq(wipe.text, "Click again to confirm", "says so")
H.advance(4.1)
H.eq(wipe.text, "Wipe everything", "asking runs out")
click(wipe); H.advance(2); click(wipe)
H.eq(wiped, 1, "second click within 4 s")
H.eq(wipe.text, "Wipe everything", "text back")

-- search
local box = made[1]
for _, f in ipairs(made) do if f.name == "PylosFishingSettingsSearch" then box = f end end
local function search(text) box.text = text; box.scripts.OnTextChanged(box, true) end
search("  |cff00ff00LOOT|r ")
H.eq(visible("1 found"), true, "label and tip match")
H.eq(visible("General > Basics"), true, "page and group named")
search("wipe")
H.eq(visible("1 found") and visible("Data > Danger"), true, "button text")
search("general")
H.eq(visible("10 found"), true, "page name: the hidden options do not count")
search("zzz")
H.eq(visible("Nothing found."), true, "nothing")
box.scripts.OnEscapePressed(box)
H.eq(box.text, "", "Esc empties the box")
H.eq(visible("Data"), true, "back to the last page")
search("loot")
click(pageTabs.General)
H.eq(box.text, "", "page button clears the search")
H.eq(visible("General"), true, "page title")

-- scrolling: the wheel moves it, the bar follows without scrolling in a circle
local pct
bar.SetScrollPercentage = function(self, p) pct = p; self.cb(self, p) end
win.scripts.OnMouseWheel(win, -1)
H.eq(pct ~= nil and pct > 0, true, "bar follows the wheel")
local first = pct
bar.cb(bar, 0.5)
H.eq(pct, first, "scrolling by the bar does not set the bar again")

-- closing
redraws = 0
settings.Toggle()
H.eq(win.shown, false, "closed")
win.scripts.OnHide(win)
H.eq(redraws > 0, true, "redrawn")

-- the state for the time after a reload: closed nothing, else page and place in it
H.eq(settings.State(), nil, "closed: nothing to save")
settings.Reopen({ page = 2, offset = 0 })
H.eq(win.shown, true, "open again")
H.eq(settings.State().page, 2, "on the page")
win:Hide()

-- the entry in the game's settings; missing or throwing functions do not matter
H.runAll(fm.logins)
local registered = {}
Settings = { RegisterCanvasLayoutCategory = function(_, name) registered[#registered + 1] = name; return name end,
    RegisterAddOnCategory = function() registered[#registered + 1] = "added" end }
H.runAll(fm.logins)
H.eq(table.concat(registered, ","), "Pylos Fishing,added", "category")
Settings.RegisterAddOnCategory = function() error("x") end
H.runAll(fm.logins)

print("settings tests ok")
