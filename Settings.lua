-- The tab "Settings" of the journal: groups at the left, options at the right, a search over all. The contents: Options.lua.
--   page = { name, groups = { { name, options, note = grey text under them, empty = { last section, text while none of its options is shown },
--            notes = { [section] = grey text under its title }, lines = function() return lines of List.lua end (in place of options) } } }
--   option = { kind, field, label, tip, changed = function(value), visible = function, dep = field it hangs under (dim while that is off),
--              idle = function (why the option does nothing now, "" = only dim), more = options its button leads to }, and what its kind
--              needs (see builders).
-- Every option has a row of its own, made when it is first shown.
local _, fm = ...

local settings = fm.settings or {}
fm.settings = settings
local L, LF = fm.L, fm.LF

local GOLD = "|cffffd200"
local INDENT, EDGE = 20, 8
local TIP_ROOM, TAB_ROOM = 330, 52 -- the tooltip is about this wide; the tabs stand out this far
local HOME = "Keybinds"

local pages
local rows = {}      -- option -> { frame, height, refresh }
local binding        -- { button, field, label } while a key is being asked for
local waiting        -- the field while a controller button is being asked for
local searched = ""

local function allRefresh() settings.Refresh() end

local function changed(option, value)
    if option.changed then option.changed(value) end
end

---------------- tooltip

-- at a fixed place that covers no option: right of the journal, or left of it
local function attachTip(frame, label, tip)
    frame:HookScript("OnEnter", function(self)
        local tooltip, book, room = fm.Tooltip(), fm.book.Frame(), TAB_ROOM
        local small = fm.castOptions and fm.castOptions.Frame()
        if small and small:IsShown() and small:IsMouseOver() then book, room = small, 4 end
        local right = book:GetRight()
        local fits = not right or (right + room) * book:GetScale() + TIP_ROOM <= fm.Root():GetWidth()
        tooltip:SetOwner(self, "ANCHOR_NONE")
        tooltip:ClearAllPoints()
        if fits then tooltip:SetPoint("TOPLEFT", book, "TOPRIGHT", room, -30)
        else tooltip:SetPoint("TOPRIGHT", book, "TOPLEFT", -4, -30) end
        tooltip:SetText(L(label or ""), 1, 1, 1)
        if tip then tooltip:AddLine(L(tip), 1, 0.82, 0, true) end
        tooltip:Show()
    end)
    frame:HookScript("OnLeave", function() fm.HideTooltip() end)
end

---------------- the rows: the label at the left, what changes it at the right

local function makeButton(parent, text, width)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(text)
    return b
end

local function makePlay(parent, click)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(18, 18)
    b:SetNormalAtlas("creditsscreen-assets-buttons-play")
    b:SetHighlightTexture("Interface/Buttons/UI-Common-MouseHilight", "ADD")
    b:SetScript("OnClick", click)
    return b
end

-- up to `control`, without one over the whole row
local function makeLabel(row, control)
    local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("LEFT", EDGE, 0)
    if control then label:SetPoint("RIGHT", control, "LEFT", -8, 0) else label:SetPoint("RIGHT", -EDGE, 0) end
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    return label
end

local function currentKeyText(field)
    local value = fm.db[field]
    return GOLD .. (value and value ~= "" and fm.keys.Label(value) or L("not bound")) .. "|r"
end

local builders = {}
settings.builders = builders -- also for the small box on a map (PoolMap.lua)

function builders.check(option, row)
    local check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    check:SetSize(26, 26)
    check:SetPoint("RIGHT", -EDGE, 0)
    local label = makeLabel(row, check)
    local function toggle()
        fm.db[option.field] = not fm.db[option.field]
        changed(option, fm.db[option.field])
        allRefresh()
    end
    check:SetScript("OnClick", toggle)
    row:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" then toggle() end
    end)
    attachTip(check, option.label, option.tip)
    return function()
        check:SetChecked(fm.db[option.field] and true or false)
        local why = option.idle and option.idle()
        label:SetText(L(option.label) .. (why and why ~= "" and " (" .. L(why) .. ")" or ""))
    end
end

-- option.toggles = { { field, name }, ... }, a lit button = on
function builders.toggles(option, row)
    local buttons = {}
    for i = #option.toggles, 1, -1 do -- from the right edge
        local field, name = option.toggles[i][1], option.toggles[i][2]
        local b = fm.list.Button(row, tonumber(name) and name or L(name), function()
            fm.db[field] = not fm.db[field]
            changed(option, fm.db[field])
            allRefresh()
        end)
        if buttons[i + 1] then b:SetPoint("RIGHT", buttons[i + 1], "LEFT", -4, 0) else b:SetPoint("RIGHT", -EDGE, 0) end
        attachTip(b, option.label, option.tip)
        buttons[i] = b
    end
    makeLabel(row, buttons[1]):SetText(L(option.label))
    return function() for i, b in ipairs(buttons) do b.Mark(fm.db[option.toggles[i][1]]) end end
end

function builders.step(option, row)
    local function move(direction)
        local value = (tonumber(fm.db[option.field]) or option.min) + direction * option.step
        fm.db[option.field] = math.min(option.max, math.max(option.min, value))
        changed(option, fm.db[option.field])
        allRefresh()
    end
    local plus = makeButton(row, "+", 22)
    plus:SetPoint("RIGHT", -EDGE, 0)
    plus:SetScript("OnClick", function() move(1) end)
    local text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("RIGHT", plus, "LEFT", -4, 0)
    text:SetWidth(64)
    text:SetJustifyH("CENTER")
    local minus = makeButton(row, "-", 22)
    minus:SetPoint("RIGHT", text, "LEFT", -4, 0)
    minus:SetScript("OnClick", function() move(-1) end)
    makeLabel(row, minus):SetText(L(option.label))
    attachTip(minus, option.label, option.tip)
    attachTip(plus, option.label, option.tip)
    return function() text:SetText((fm.db[option.field] or option.min) .. (option.unit or "")) end
end

-- option.deferred: `changed` runs when the mouse is let go (the journal would move away under it). option.value: counts while
-- nothing was picked. option.play: a button for examples of the sound. option.narrow: for the small box on a map.
function builders.slider(option, row)
    local slider = CreateFrame("Frame", nil, row, "MinimalSliderWithSteppersTemplate")
    slider:SetSize(option.narrow and 120 or 190, option.narrow and 24 or 34)
    slider:SetPoint("RIGHT", option.narrow and -52 or -100, 0) -- the value and the play button stand right of it
    makeLabel(row, slider):SetText(L(option.label))
    local play
    if option.play then
        play = makePlay(row, function() fm.soundTest.Toggle(option.field); allRefresh() end)
        play:SetPoint("RIGHT", -EDGE - 4, 0)
        attachTip(play, "Example sounds", "Plays examples at the volumes of fishing mode until you click again. At 0% there is nothing to hear: move the slider up.")
    end
    local unit = option.unit or ""
    local Label = MinimalSliderWithSteppersMixin.Label
    local formatters = { [Label.Right] = CreateMinimalSliderFormatter(Label.Right, function(value) return math.floor(value + 0.5) .. unit end) }
    local refreshing, dragging, pending = false, false, false
    local function set(value)
        value = math.floor(math.min(option.max, math.max(option.min, value)) + 0.5)
        if value == fm.db[option.field] then return end
        fm.db[option.field] = value
        if dragging and option.deferred then pending = true else changed(option, value) end
        allRefresh()
    end
    local Event = MinimalSliderWithSteppersMixin.Event
    slider:RegisterCallback(Event.OnValueChanged, function(_, value)
        if not refreshing then set(value) end
    end, settings)
    slider:RegisterCallback(Event.OnInteractStart, function() dragging = true end, settings)
    local function letGo()
        if not pending then return end
        pending = false
        changed(option, fm.db[option.field])
        allRefresh()
    end
    slider.Slider:HookScript("OnMouseUp", letGo) -- OnInteractEnd comes only when the mouse has left the slider too
    slider:RegisterCallback(Event.OnInteractEnd, function() dragging = false; letGo() end, settings)
    attachTip(slider.Slider, option.label, option.tip)
    return function()
        if play then play:SetNormalAtlas(fm.soundTest.Playing() == option.field and "creditsscreen-assets-buttons-pause" or "creditsscreen-assets-buttons-play") end
        local value = fm.db[option.field] or option.value and option.value() or option.min
        if slider.shownValue == value then return end -- while it is dragged Init would start over
        slider.shownValue = value
        refreshing = true
        slider:Init(value, option.min, option.max, option.max - option.min, formatters)
        refreshing = false
    end
end

-- option.color: its name in BarColors.lua. The game's color picker opens; the arrow is there while the color is not the usual one.
function builders.color(option, row)
    local swatch = CreateFrame("Button", nil, row)
    swatch:SetSize(64, 16)
    swatch:SetPoint("RIGHT", -EDGE, 0)
    local rim = swatch:CreateTexture(nil, "BACKGROUND")
    rim:SetAllPoints()
    rim:SetColorTexture(0, 0, 0, 1)
    local fill = swatch:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", -1, 1)
    swatch:SetHighlightTexture("Interface/Buttons/UI-Common-MouseHilight", "ADD")
    local undo = CreateFrame("Button", nil, row)
    undo:SetSize(18, 18)
    undo:SetPoint("RIGHT", swatch, "LEFT", -8, 0)
    undo:SetNormalAtlas("common-icon-undo")
    undo:SetHighlightTexture("Interface/Buttons/UI-Common-MouseHilight", "ADD")
    makeLabel(row, undo):SetText(L(option.label))
    local function refresh()
        local color = fm.barColors.Get(option.color)
        fill:SetColorTexture(color[1], color[2], color[3], 1)
        undo:SetShown(fm.barColors.Changed(option.color))
    end
    swatch:SetScript("OnClick", function() fm.barColors.Pick(option.color, refresh, row:GetParent()) end)
    undo:SetScript("OnClick", function() fm.barColors.Set(option.color); refresh() end)
    attachTip(undo, "Reset")
    return refresh
end

-- option.options = { { value, name }, ... }
function builders.choice(option, row)
    local function current() -- an unknown value counts as the first
        for _, choice in ipairs(option.options) do
            if choice[1] == fm.db[option.field] then return choice end
        end
        return option.options[1]
    end
    local button = fm.list.Dropdown(row)
    local function menu()
        local items = {}
        for i, choice in ipairs(option.options) do items[i] = { key = choice[1], name = L(choice[2]) } end
        return items, current()[1], function(item)
            fm.db[option.field] = item.key
            changed(option, item.key)
            allRefresh()
        end
    end
    button:SetPoint("RIGHT", -EDGE, 0)
    makeLabel(row, button):SetText(L(option.label))
    attachTip(button, option.label, option.tip)
    return function() button.Write(L(current()[2]), menu) end
end

---------------- binding a key

local binder

local function stopBinding()
    if not binding then return end
    binding = nil
    binder:EnableKeyboard(false)
    binder:UnregisterEvent("GLOBAL_MOUSE_DOWN")
end

local MODIFIER_KEYS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true,
    LMETA = true, RMETA = true }

local function modifiers()
    return (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "")
end

local function assignKey(field, key, label)
    local combo = modifiers() .. key
    stopBinding()
    if InCombatLockdown() then
        fm.Print(L("Not possible in combat."))
        return allRefresh()
    end
    local clash = fm.keys.Clash(field, combo)
    if clash then
        fm.Print(LF("%s is the %s already.", fm.keys.Label(combo), L(clash)))
        return allRefresh()
    end
    fm.db[field] = combo
    fm.keys.Bind()
    fm.Print(L(label or "Cast key") .. ": " .. fm.keys.Label(combo))
    local action = fm.keys.Taken(combo)
    if action then
        fm.Print(LF("%s normally does %s. That is replaced in fishing mode.", fm.keys.Label(combo), tostring(action)))
    end
    fm.Redraw()
end

local function startBinding(button, field, label)
    if binding and binding.button == button then stopBinding() return allRefresh() end
    if InCombatLockdown() then
        fm.Print(L("Not possible in combat."))
        return
    end
    stopBinding()
    if not binder then
        binder = CreateFrame("Frame", nil, fm.book.Frame())
        binder:SetScript("OnKeyDown", function(_, key)
            if not binding or fm.IsHidden(key) then return end
            if key == "ESCAPE" then stopBinding() return allRefresh() end
            if MODIFIER_KEYS[key] then return end
            assignKey(binding.field, key, binding.label)
        end)
        binder:SetScript("OnEvent", function(_, event, mouse)
            if not binding or event ~= "GLOBAL_MOUSE_DOWN" or fm.IsHidden(mouse) then return end
            local number = mouse == "MiddleButton" and "3" or tostring(mouse):match("^Button(%d+)$")
            if number then assignKey(binding.field, "BUTTON" .. number, binding.label) end
        end)
    end
    binding = { button = button, field = field, label = label }
    binder:EnableKeyboard(true)
    if binder.SetPropagateKeyboardInput then binder:SetPropagateKeyboardInput(false) end
    pcall(binder.RegisterEvent, binder, "GLOBAL_MOUSE_DOWN")
    allRefresh()
end

-- in combat every key has to reach the game again
fm.On("PLAYER_REGEN_DISABLED", function() stopBinding(); allRefresh() end)

local function bindRow(option, row)
    local clear = makeButton(row, "X", 22)
    clear:SetPoint("RIGHT", -EDGE, 0)
    local bind = makeButton(row, L("Bind"), 120)
    bind:SetPoint("RIGHT", clear, "LEFT", -4, 0)
    attachTip(bind, option.label, option.tip)
    attachTip(clear, option.label, option.tip)
    return bind, clear, makeLabel(row, bind)
end

function builders.key(option, row)
    local field = option.field
    local bind, clear, label = bindRow(option, row)
    bind:SetScript("OnClick", function(self) startBinding(self, field, option.label) end)
    clear:SetScript("OnClick", function()
        if InCombatLockdown() then
            fm.Print(L("Not possible in combat."))
            return
        end
        fm.db[field] = nil
        fm.keys.Bind()
        fm.Redraw()
    end)
    return function()
        label:SetText(L(option.label) .. ": " .. currentKeyText(field))
        bind:SetText(binding and binding.button == bind and L("Which key?") or L("Bind"))
    end
end

function builders.pad(option, row)
    local bind, clear, label = bindRow(option, row)
    local function finished()
        waiting = nil
        allRefresh()
    end
    bind:SetScript("OnClick", function()
        -- an earlier wait ends inside Catch and reports before this one is noted
        waiting = fm.pad.Catch(finished, option.field) ~= false and option.field or nil
        allRefresh()
    end)
    clear:SetScript("OnClick", function()
        fm.pad.Clear(option.field)
        allRefresh()
    end)
    return function()
        label:SetText(L(option.title) .. ": " .. currentKeyText(option.field))
        bind:SetText(waiting == option.field and L("Which button?") or L("Bind"))
    end
end

-- only says something
function builders.text(option, row)
    makeLabel(row):SetText(L(option.label))
    return function() end
end

-- option.buttons = { { text, width, click(button), tip = its own }, ... }
function builders.buttons(option, row)
    local before
    for i = #option.buttons, 1, -1 do
        local spec = option.buttons[i]
        local button = makeButton(row, L(spec[1]), spec[2])
        if before then button:SetPoint("RIGHT", before, "LEFT", -6, 0) else button:SetPoint("RIGHT", -EDGE, 0) end
        button:SetScript("OnClick", spec[3])
        attachTip(button, spec[1], spec.tip or option.tip)
        before = button
    end
    makeLabel(row, before):SetText(L(option.label))
    return function() end
end

local HEIGHT = 34

-- parent and height: for the small window of the cast window (CastOptions.lua), as wide as that
local function Row(option, parent, height)
    local row = rows[option]
    if row then return row end
    local frame = CreateFrame("Frame", nil, parent or fm.book.Frame())
    frame:SetHeight(height or HEIGHT)
    if parent then frame:SetWidth(parent:GetWidth() - 20) end
    frame:EnableMouse(true)
    local line = frame:CreateTexture(nil, "BACKGROUND")
    line:SetColorTexture(1, 1, 1, 0.06)
    line:SetPoint("BOTTOMLEFT")
    line:SetPoint("BOTTOMRIGHT")
    line:SetHeight(1)
    row = { frame = frame, refresh = builders[option.kind](option, frame) }
    attachTip(frame, option.label or option.title, option.tip)
    rows[option] = row
    return row
end

---------------- the page

local function shown(option) return not option.visible or option.visible() end
local function dim(option) return option.dep and not fm.db[option.dep] or option.idle and option.idle() end
settings.Row = Row
settings.Shown = shown
settings.Dim = dim

local function Host(option, indent)
    local row = Row(option)
    row.refresh()
    row.frame:SetAlpha(dim(option) and 0.45 or 1)
    return { host = row.frame, height = HEIGHT, indent = indent }
end

local function Pages()
    pages = pages or settings.Pages()
    return pages
end

local function Section(out, name)
    if out[2] then out[#out + 1] = { gap = 14 } end
    out[#out + 1] = { cap = GOLD .. L(name) .. "|r" }
end

local function GroupLines(group)
    local out = { { title = L(group.name) }, (group.note or group.lines) and { gap = -14 } or nil } -- grey text stands close under it
    if group.lines then
        for _, line in ipairs(group.lines()) do out[#out + 1] = line end
        return out
    end
    if group.note then
        out[#out + 1] = { note = L(group.note) }
        out[#out + 1] = { gap = 6 }
    end
    local section
    for _, option in ipairs(group.options) do
        if shown(option) and option.section ~= section then -- options with the same section stand under its title
            section = option.section
            Section(out, section)
            if group.notes and group.notes[section] then
                out[#out + 1] = { note = L(group.notes[section]) }
                out[#out + 1] = { gap = 6 }
            end
        end
        if shown(option) then out[#out + 1] = Host(option, option.dep and INDENT) end
    end
    if group.empty and section ~= group.empty[1] then -- the last section has no option now: its title and why
        Section(out, group.empty[1])
        out[#out + 1] = { note = L(group.empty[2]) }
    end
    return out
end

local function Choose(group)
    fm.book.Search("")
    fm.book.Go({ tab = "settings", entry = group.name })
end

-- all that is written at an option, for the search
local function Words(page, group, option)
    local parts = { L(option.label or ""), L(option.title or ""), L(option.tip or ""), L(option.section or ""), L(group.name), L(page.name) }
    for _, spec in ipairs(option.buttons or {}) do parts[#parts + 1] = L(spec[1]) end
    for _, one in ipairs(option.more or {}) do parts[#parts + 1] = L(one.section or "") .. " " .. L(one.label) end
    return table.concat(parts, "\n")
end

local function FoundLines(query)
    local all = {}
    for _, page in ipairs(Pages()) do
        for _, group in ipairs(page.groups) do
            if group.lines then all[#all + 1] = { page = page, group = group, words = L(group.name) } end
            for _, option in ipairs(group.options or {}) do
                if shown(option) then all[#all + 1] = { page = page, group = group, option = option, words = Words(page, group, option) } end
            end
        end
    end
    local found, out = fm.Found(all, query, function(item) return item.words end), {}
    out[1] = { cap = #found == 0 and L("Nothing found.") or LF("%d found", #found) }
    for _, item in ipairs(found) do
        out[#out + 1] = { gap = 6 }
        local section = item.option and item.option.section
        out[#out + 1] = { cap = L(item.page.name) .. " > " .. L(item.group.name) .. (section and " > " .. L(section) or "") }
        out[#out + 1] = item.option and Host(item.option) or { name = L(item.group.name), click = function() Choose(item.group) end }
    end
    return out
end

local function Leave()
    stopBinding()
    if waiting then fm.pad.Stop() end
    fm.soundTest.Stop()
end

local function Page(route, query)
    if query ~= searched then searched = query; Leave() end
    local list, chosen = {}, nil
    for _, page in ipairs(Pages()) do
        list[#list + 1] = { head = L(page.name) }
        for _, group in ipairs(page.groups) do
            local line = { name = L(group.name), indent = 10, click = function() Choose(group) end }
            if group.name == route.entry then chosen = { group = group, line = line } end
            list[#list + 1] = line
        end
    end
    if not chosen then return Page({ entry = HOME }, query) end
    if query ~= "" then return { title = L("Settings"), search = "Search all options", list = list, detail = FoundLines(query) } end
    chosen.line.on = true
    return { title = L("Settings") .. ": " .. L(chosen.group.name), search = "Search all options", list = list, detail = GroupLines(chosen.group) }
end

fm.book.Add({ key = "settings", name = "Settings", icon = "Interface/Icons/INV_Misc_Gear_01", order = 6, home = HOME, Page = Page, Leave = Leave })

local function IsOpen() return fm.book.IsShown() and fm.book.Route().tab == "settings" end

function settings.Refresh()
    if IsOpen() then fm.book.Refresh() end
    if fm.castOptions then fm.castOptions.Refresh() end
end

function settings.Toggle()
    if IsOpen() then fm.book.Close() else fm.book.OpenTab("settings") end
end

fm.OnLogin(function()
    pcall(function()
        if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
        local canvas = CreateFrame("Frame")
        local text = canvas:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        text:SetPoint("TOPLEFT", canvas, "TOPLEFT", 16, -16)
        text:SetText(L("The settings of Pylos Fishing are in its journal."))
        local open = makeButton(canvas, L("Open settings"), 160)
        open:SetPoint("TOPLEFT", canvas, "TOPLEFT", 16, -44)
        open:SetScript("OnClick", function()
            if HideUIPanel and SettingsPanel then HideUIPanel(SettingsPanel) end
            if not IsOpen() then settings.Toggle() end
        end)
        local category = Settings.RegisterCanvasLayoutCategory(canvas, "Pylos Fishing")
        Settings.RegisterAddOnCategory(category)
    end)
end)
