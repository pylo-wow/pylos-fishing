-- Offline check: Settings.lua as a tab of the journal (Book.lua): rows, keys, buttons, questions, search
local dir = arg[1] or "."
local H = dofile(dir .. "/tests/harness.lua")
dofile(dir .. "/tests/frame_stub.lua")()
LIVE_FRAMES = LiveFrames()
local makeFrame = CreateFrame
local made = {}
CreateFrame = function(ftype, name, parent, template)
    local f = makeFrame(ftype, name, parent, template)
    f.shown, f.ftype, f.template, f.parent = true, ftype, template, parent
    if template == "UICheckButtonTemplate" then f.SetChecked = function(self, v) self.checked = v end end
    f.SetParent, f.GetParent = function(self, p) self.parent = p end, function(self) return self.parent end
    f.SetNormalAtlas = function(self, atlas) self.atlas = atlas end
    f.EnableKeyboard = function(self, on) self.keyboard = on end
    made[#made + 1] = f
    return f
end
UISpecialFrames = {}
local root = CreateFrame("Frame"); root.w, root.h = 1820, 1024
local fm = H.newFm()
fm.Root = function() return root end
fm.db = { volume = 1, size = 3, style = "zzz", nA = 4, nB = 15 }
fm.Redraw = function() fm.settings.Refresh() end
fm.SkillsBackground, fm.HideTooltip = function() end, function() end
fm.PosField = function(field) return field end
fm.CloseButton = function(f, click) local b = CreateFrame("Button", nil, f); b:SetScript("OnClick", click); return b end
fm.NewDialog = function(name) local f = CreateFrame("Frame", name); f:Hide(); return f end
fm.spots = { MakeMap = function() end }
local tipPoint
fm.Tooltip = function() local t = CreateFrame("Frame"); t.SetPoint = function(_, ...) tipPoint = { ... } end; return t end
local binds, taken, clash = 0, nil, nil
fm.keys = { Label = function(k) return "<" .. k .. ">" end, Bind = function() binds = binds + 1 end, Taken = function() return taken end, Clash = function() return clash end }
local catchResult, catchArgs, padCleared, padStops = true, nil, nil, 0
fm.pad = { Clear = function(field) padCleared = field end, Stop = function() padStops = padStops + 1; catchArgs[1]() end,
    Catch = function(cb, field) if catchArgs then catchArgs[1]() end; catchArgs = { cb, field }; return catchResult end }
local sounds = { stops = 0 }
fm.soundTest = { Playing = function() return sounds.on end, Toggle = function(field) sounds.on = sounds.on ~= field and field or nil end,
    Stop = function() sounds.on = nil; sounds.stops = sounds.stops + 1 end }
local deny, changes, wiped, pagesCalls, deferredRuns = false, {}, 0, 0, 0
fm.settings = { Pages = function()
    pagesCalls = pagesCalls + 1
    return {
        { name = "Fishing", groups = {
            { name = "Keybinds", note = "A note.", options = {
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
            { name = "Keys", notes = { ["Second part"] = "Its note." }, options = {
                { kind = "key", field = "castKey", label = "Cast key" },
                { kind = "pad", field = "padCast", title = "Cast button" },
                { kind = "pad", field = "padStop", title = "Stop button" },
                { kind = "text", label = "Only a text" },
                { kind = "toggles", section = "Second part", label = "Which ones", toggles = { { "tA", "1" }, { "tB", "Two" } }, changed = function() toggled = (toggled or 0) + 1 end },
                { kind = "numbers", section = "Second part", label = "Numbers", fields = { "nA", "nB" }, play = function(i) heard = i end, now = function() return "of now" end },
            } },
        } },
        { name = "Data", groups = {
            { name = "Danger", options = { { kind = "buttons", label = "Everything", buttons = {
                { "Wipe everything", 120, function(b) fm.Ask({ title = "Wipe", text = "All?", yes = "Wipe", anchor = b, run = function() wiped = wiped + 1 end }) end } } } } },
            { name = "Prices", empty = { "Auction", "No prices." }, options = { { kind = "check", field = "hiddenOpt2", label = "Also hidden", visible = function() return false end } } },
            { name = "Reading", lines = function() return { { note = "A page of text." } } end },
        } },
    }
end }
for _, name in ipairs({ "List", "Pick", "Book", "Settings" }) do assert(loadfile(dir .. "/" .. name .. ".lua"))("PylosFishing", fm) end
fm.book.Add({ key = "zones", name = "Zones", order = 1, Page = function() return { full = { { name = "a zone" } } } end })
local settings, book = fm.settings, fm.book
local win, title

local function click(frame) frame.scripts.OnClick(frame) end
local function ofRow(row, test) for _, f in ipairs(ALL_FRAMES) do if f.parent == row and test(f) then return f end end end
local function find(pane, text) -- a drawn line by one of its texts
    for _, f in ipairs(pane.shownLines) do
        for _, t in ipairs({ f.name or false, f.text or false, f.title or false }) do if type(t) == "table" and t.text and t.text:find(text, 1, true) then return f end end
    end
end
local function hosts() local out = {}; for _, f in ipairs(win.detail.shownLines) do if f.ftype == "Frame" and f.parent == win.detail.canvas and not f.edge and not f.back then out[#out + 1] = f end end; return out end
local function group(text) for _, f in ipairs(win.list.shownLines) do if f.name.text == text then click(f) return end end error("no group " .. text) end
local function control(row, template) return ofRow(row, function(f) return f.template == template end) end
local function button(row, text) return ofRow(row, function(f) return f.template == "UIPanelButtonTemplate" and f.text == text end) end

-- opening: the journal on its fourth tab, the first group; nothing before
H.eq(pagesCalls, 0, "nothing is built before")
settings.Refresh()
settings.Toggle()
win = book.Frame(); win.SetTitle = function(_, text) title = text end; book.Refresh()
H.eq(title, "Journal - Settings: Keybinds", "title");
H.eq(win.search.hint.text, "Search all options", "search")
local names = {}; for i, f in ipairs(win.list.shownLines) do names[i] = f.name.text end
H.eq(table.concat(names, ","), "Fishing,Keybinds,Keys,Data,Danger,Prices,Reading", "pages and groups")
local rows = hosts()
H.eq(#rows, 8, "one row for each option that is shown"); H.eq(find(win.detail, "A note.") ~= nil, true, "the note"); H.eq(find(win.detail, "A note."), win.detail.shownLines[2], "right under the title")
local dep, idle, quick, step, bar, scale, loud, style = unpack(rows)
H.eq(dep.alpha, 0.45, "dim while the other is off"); H.eq(quick.alpha, 1, "not dim"); H.eq(dep.w, quick.w - 20, "it hangs under the other")

-- check box: change, refused change, a click on the row
local check = control(quick, "UICheckButtonTemplate")
click(check); H.eq(fm.db.quickLoot, true, "checked"); H.eq(check.checked, true, "shows the value"); H.eq(dep.alpha, 1, "the one under it wakes up")
deny = true; quick.scripts.OnMouseUp(quick, "LeftButton"); H.eq(fm.db.quickLoot, true, "refused: value goes back"); H.eq(check.checked, true, "refused: box too"); deny = false
quick.scripts.OnMouseUp(quick, "RightButton"); H.eq(fm.db.quickLoot, true, "right click does nothing")
quick.scripts.OnMouseUp(quick, "LeftButton"); H.eq(fm.db.quickLoot, false, "a click on the row toggles")
fm.db.quickLoot = true; settings.Refresh(); H.eq(check.checked, true, "changed elsewhere: it follows"); fm.db.quickLoot = false

-- the tip: right of the journal, left of it without room
win.GetRight = function() return 1330 end; check.scripts.OnEnter(check); H.eq(tipPoint[1] .. tipPoint[4], "TOPLEFT52", "right of the tabs")
win.GetRight = function() return 1700 end; check.scripts.OnEnter(check); H.eq(tipPoint[1] .. tipPoint[4], "TOPRIGHT-4", "no room: left")

-- step
for _ = 1, 4 do click(button(step, "+")) end; H.eq(fm.db.volume, 3, "clamped at max")
for _ = 1, 5 do click(button(step, "-")) end; H.eq(fm.db.volume, 0, "clamped at min")
H.eq(idle.alpha, 0.45, "an option that does nothing now is dim")

-- slider: whole steps; deferred: only when the mouse is let go
local s = control(bar, "MinimalSliderWithSteppersTemplate"); s.callbacks.OnValueChanged(6.4); H.eq(fm.db.size, 6, "whole steps"); H.eq(s.value, 6, "shown")
s = control(scale, "MinimalSliderWithSteppersTemplate"); s.callbacks.OnInteractStart(); s.callbacks.OnValueChanged(4); s.callbacks.OnValueChanged(5)
H.eq(fm.db.scale, 5, "dragging sets the value"); H.eq(deferredRuns, 0, "but changes nothing yet"); s.callbacks.OnInteractEnd(); H.eq(deferredRuns, 1, "let go: once")
s.callbacks.OnValueChanged(7); H.eq(deferredRuns, 2, "a stepper click is not a drag: at once")
H.eq(control(loud, "MinimalSliderWithSteppersTemplate").value, 30, "a volume nobody picked shows the standard")
local play = ofRow(loud, function(f) return f.atlas ~= nil end)
click(play); H.eq(sounds.on, "loud", "plays"); H.eq(play.atlas:find("pause", 1, true) ~= nil, true, "now a pause button"); click(play); H.eq(sounds.on, nil, "stopped")

-- choice: opens the list, an unknown value counts as the first
local drop = ofRow(style, function(f) return f.Write ~= nil end)
H.eq(drop.text, "Alpha", "unknown shown as the first"); drop:GenerateMenu()
H.eq(drop.radios[1].selected and not drop.radios[2].selected, true, "the chosen one"); drop:Choose("Beta")
H.eq(fm.db.style, "b", "picked"); H.eq(drop.text, "Beta", "shown")

-- binding a key
group("Keys"); H.eq(find(win.detail, "Second part") ~= nil, true, "a section has its title"); H.eq(find(win.detail, "Its note.") ~= nil, true, "and its note"); H.eq(title, "Journal - Settings: Keys", "another group"); H.eq(quick.shown, false, "the other rows are gone")
local key, pad, pad2 = unpack(hosts())
local bind = button(key, "Bind")
H.combat = true; click(bind); H.eq(bind.text, "Bind", "no binding in combat"); H.combat = false
click(bind); H.eq(bind.text, "Which key?", "asking")
local binder; for _, f in ipairs(made) do if f.scripts.OnKeyDown then binder = f end end
H.eq(binder.keyboard, true, "listening")
local mods = {}
IsAltKeyDown, IsControlKeyDown, IsShiftKeyDown = function() return mods.alt end, function() return mods.ctrl end, function() return mods.shift end
binder.scripts.OnKeyDown(binder, "LSHIFT"); H.eq(fm.db.castKey, nil, "lone modifier")
mods.ctrl, mods.shift, taken = true, true, "Jump"; binder.scripts.OnKeyDown(binder, "F")
H.eq(fm.db.castKey, "CTRL-SHIFT-F", "key with modifiers in order"); H.eq(binds, 1, "bound"); H.eq(binder.keyboard, false, "asking ended"); mods, taken = {}, nil
H.eq(bind.text, "Bind", "and the button says so")
click(bind); binder.scripts.OnKeyDown(binder, "ESCAPE"); H.eq(fm.db.castKey .. bind.text, "CTRL-SHIFT-FBind", "Esc stops and keeps it")
clash = "Mount key"; click(bind); binder.scripts.OnKeyDown(binder, "G"); H.eq(fm.db.castKey, "CTRL-SHIFT-F", "taken by another one"); clash = nil
click(bind); for _, b in ipairs({ "LeftButton", "RightButton" }) do binder.scripts.OnEvent(binder, "GLOBAL_MOUSE_DOWN", b) end; H.eq(fm.db.castKey, "CTRL-SHIFT-F", "left and right do nothing")
binder.scripts.OnEvent(binder, "GLOBAL_MOUSE_DOWN", "Button4"); H.eq(fm.db.castKey, "BUTTON4", "mouse button 4")
click(bind); binder.scripts.OnEvent(binder, "GLOBAL_MOUSE_DOWN", "MiddleButton"); H.eq(fm.db.castKey, "BUTTON3", "middle button")
click(bind); click(bind); H.eq(bind.text, "Bind", "a second click stops")
click(bind); H.emit(fm, "PLAYER_REGEN_DISABLED"); H.eq(binder.keyboard, false, "a fight stops it")
-- whatever takes the row away stops it: another group, another tab, the search, closing
click(bind); group("Danger"); H.eq(binder.keyboard, false, "another group"); group("Keys"); H.eq(bind.text, "Bind", "back: not asking")
click(bind); book.Go({ tab = "zones" }, true); H.eq(binder.keyboard, false, "another tab"); settings.Toggle(); H.eq(title, "Journal - Settings: Keys", "back on the same group")
click(bind); win.search:SetText("key"); win.search.scripts.OnTextChanged(win.search); H.eq(binder.keyboard, false, "the search"); group("Keys"); H.eq(win.search.text, "", "a group ends the search")
click(bind); settings.Toggle(); H.eq(win.shown, false, "a second click closes"); H.eq(binder.keyboard, false, "closing"); settings.Toggle()
click(button(key, "X")); H.eq(fm.db.castKey, nil, "cleared"); click(button(pad, "X")); H.eq(padCleared, "padCast", "the controller button too")

-- a controller button; asking for the next one ends the first
local b1, b2 = button(pad, "Bind"), button(pad2, "Bind")
click(b1); H.eq(catchArgs[2] .. b1.text, "padCastWhich button?", "waiting")
click(b2); H.eq(b1.text .. "|" .. b2.text, "Bind|Which button?", "only one waits")
fm.db.padStop = "PAD1"; catchArgs[1]("PAD1"); H.eq(b2.text, "Bind", "done")
catchResult = false; click(b1); H.eq(b1.text, "Bind", "refused"); catchResult = true
click(b1); group("Danger"); H.eq(padStops, 1, "another group ends the wait")

-- buttons with a question; a group without options; a page of text
local wipe = button(hosts()[1], "Wipe everything"); wipe.IsVisible, wipe.GetBottom = function() return true end, function() return 500 end
click(wipe); local pick = frame_PylosFishingPick; H.eq(pick.shown and wiped, 0, "it asks first"); click(pick.no); H.eq(wiped, 0, "no"); click(wipe); click(pick.yes); H.eq(wiped, 1, "yes")
group("Prices"); H.eq(find(win.detail, "No prices.") ~= nil, true, "says why it is empty")
group("Reading"); H.eq(find(win.detail, "A page of text.") ~= nil, true, "text")

-- search: over all groups, each with its place; a hit of a page of text leads there
local function search(text) win.search:SetText(text); win.search.scripts.OnTextChanged(win.search) end
search("  LOOT "); H.eq(find(win.detail, "1 found") ~= nil, true, "label and tip"); H.eq(find(win.detail, "Fishing > Keybinds") ~= nil, true, "where it is"); H.eq(hosts()[1], quick, "the option itself"); H.eq(title, "Journal - Settings", "title")
search("wipe"); H.eq(find(win.detail, "Data > Danger") ~= nil, true, "button text")
search("fishing"); H.eq(find(win.detail, "14 found") ~= nil, true, "page name: hidden options do not count")
-- several on/off values in one row
search("which ones"); local two = button(hosts()[1], "Two"); H.eq(two.on, false, "off"); click(two)
H.eq(fm.db.tB, true, "its own field"); H.eq(fm.db.tA, nil, "not the other"); H.eq(two.on, true, "lit"); H.eq(toggled, 1, "changed ran"); click(two); H.eq(fm.db.tB, false, "off again")
-- numbers to type, each with a button for its sound
search("numbers"); do local there; for _, f in ipairs(ALL_FRAMES) do there = there or f.text == "Numbers |cff999999(of now)|r" end; H.eq(there, true, "a value of the moment") end
local nums, plays = {}, {}; for _, f in ipairs(ALL_FRAMES) do if f.parent == hosts()[1] then
    if f.ftype == "EditBox" then table.insert(nums, 1, f) elseif f.atlas then table.insert(plays, 1, f) end end end
local function typed(box, text) box:SetText(text); box.scripts.OnTextChanged(box) end
H.eq(nums[1].text .. "|" .. nums[2].text, "4|15", "the values, from the left"); typed(nums[1], "2,5"); H.eq(fm.db.nA, 2.5, "counts at once, a comma too"); H.eq(fm.db.nB, 15, "not the other")
for _, bad in ipairs({ "", "x", "0", "-3" }) do typed(nums[1], bad); H.eq(fm.db.nA, 2.5, "no number above 0: " .. bad) end
nums[1].scripts.OnEditFocusLost(nums[1]); H.eq(nums[1].text, "2.5", "put back"); click(plays[2]); H.eq(heard, 2, "plays the second"); click(plays[1]); H.eq(heard, 1, "and the first")
search("zzz"); H.eq(find(win.detail, "Nothing found.") ~= nil, true, "nothing")
search("reading"); for _, f in ipairs(win.detail.shownLines) do if f.name and f.name.text == "Reading" then click(f) break end end; H.eq(title, "Journal - Settings: Reading", "to the page"); H.eq(win.search.text, "", "search over")
sounds.stops = 0; search("loud"); H.eq(sounds.stops, 1, "a playing example stops: its button may be gone")
search(""); H.eq(pagesCalls, 1, "the pages are made once")
book.Go({ tab = "settings", entry = "gone" }, true); H.eq(title, "Journal - Settings: Keybinds", "an unknown group: the first")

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
