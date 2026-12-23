local _, fm = ...

local settings = fm.settings or {}
fm.settings = settings
local L, LF = fm.L, fm.LF

local MARGIN, SCROLLBAR, WHEEL, TOP_OF_VIEW = 14, 10, 40, 60
local GOLD = "|cffffd200"
local INDENT = 18
local TAB_W = 56 -- width of a side tab (Flyout.lua), when it has no size yet
local TIP_ROOM = 330 -- the tooltip is about this wide: it needs this much screen left of the fish window

local win, panel, box, hint, view, content, bar
local pages, entries = {}, {}   -- pages from Options.lua; one entry per option, in order
local pageIndex, query = 1, ""   -- query is the normalised search text
local winW, winH, viewH, contentH, offset = 300, 520, 0, 0, 0
local syncing = false            -- setting the scroll bar must not scroll again
local placed = {}                -- things put into the content by the last render
local heads, tags = {}, {}       -- group headings and "Page > Group" lines, made once
local title, countLine
local binding                    -- { button, field } while a key is being asked for

local function round(value)
    return math.floor(value * 1e6 + 0.5) / 1e6
end

---------------------------------------------------------------- tooltip

local function attachTip(frame, label, tip)
    frame:HookScript("OnEnter", function(self)
        local tooltip = fm.Tooltip()
        tooltip:SetOwner(self, "ANCHOR_NONE")
        tooltip:ClearAllPoints()
        -- at a fixed place that covers neither the settings nor the fish window. Settings left of the fish window: left
        -- of the settings and their tabs. Settings right of it: left of the fish window, when there is room
        local beside, gap = win or self, 4
        if win and win.side == "left" then
            local tab = win.tabs and win.tabs[1]
            gap = ((tab and tab:GetWidth()) or TAB_W) + 6
        elseif panel and panel:IsShown() and (panel:GetLeft() or 0) > TIP_ROOM then
            beside = panel
        end
        tooltip:SetPoint("TOPRIGHT", beside, "TOPLEFT", -gap, -30)
        tooltip:SetText(L(label or ""), 1, 1, 1)
        if tip then tooltip:AddLine(L(tip), 1, 0.82, 0, true) end
        tooltip:Show()
    end)
    frame:HookScript("OnLeave", function() fm.HideTooltip() end)
end

---------------------------------------------------------------- rows (one per option, made once)

local rows = {} -- option -> { frame, height, refresh }

local function makeButton(parent, text, width, x, y)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    if x then b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y) end -- without x the caller places it
    b:SetText(text)
    return b
end

-- `control`: the label stands left of it, in the middle of the row (two columns); without it the label has the row
local function makeLabel(row, x, control)
    local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if control then
        label:SetPoint("LEFT", row, "LEFT", x, 0)
        label:SetPoint("RIGHT", control, "LEFT", -8, 0)
    else
        label:SetPoint("TOPLEFT", row, "TOPLEFT", x, -3)
        label:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, -3)
    end
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    return label
end

local function changed(option, value)
    if option.changed then return option.changed(value) end
end

-- option.dep: the field of the option this one depends on; while that is off the row is dim (it stays clickable)
-- option.visible: a function; the row is left out while it says no (an option for an addon that is not there)
local function shownOption(option) return not option.visible or option.visible() end
-- option.idle: a function; says why the option does nothing now ("" = only dim), else nil
local function dim(option) return (option.dep and not fm.db[option.dep] or option.idle and option.idle()) and 0.45 or 1 end

local function allRefresh()
    for _, entry in ipairs(entries) do
        entry.row.refresh()
        entry.row.frame:SetAlpha(dim(entry.option))
    end
end

local function currentKeyText(field)
    local value = fm.db[field]
    return GOLD .. (value and value ~= "" and fm.keys.Label(value) or L("not bound")) .. "|r"
end

local builders = {}

function builders.check(option, row)
    local check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    check:SetSize(22, 22)
    check:SetPoint("TOPLEFT", row, "TOPLEFT", -4, 1)
    local label = makeLabel(row, 20)
    local function toggle()
        local old = fm.db[option.field]
        local new = not old
        fm.db[option.field] = new
        if changed(option, new) == false then fm.db[option.field] = old end
        allRefresh()
    end
    check:SetScript("OnClick", toggle)
    row:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" then toggle() end
    end)
    attachTip(check, option.label, option.tip)
    return 26, function()
        check:SetChecked(fm.db[option.field] and true or false)
        local why = option.idle and option.idle()
        label:SetText(L(option.label) .. (why and why ~= "" and " (" .. L(why) .. ")" or ""))
    end
end

function builders.step(option, row)
    local function move(direction)
        local value = tonumber(fm.db[option.field]) or option.min
        value = value + direction * option.step
        value = round(math.min(option.max, math.max(option.min, value)))
        fm.db[option.field] = value
        changed(option, value)
        allRefresh()
    end
    local plus = makeButton(row, "+", 22)
    plus:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    plus:SetScript("OnClick", function() move(1) end)
    local text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("RIGHT", plus, "LEFT", -4, 0)
    text:SetWidth(56)
    text:SetJustifyH("CENTER")
    local minus = makeButton(row, "-", 22)
    minus:SetPoint("RIGHT", text, "LEFT", -4, 0)
    minus:SetScript("OnClick", function() move(-1) end)
    makeLabel(row, 0, minus):SetText(L(option.label))
    attachTip(minus, option.label, option.tip)
    attachTip(plus, option.label, option.tip)
    return 28, function()
        text:SetText((fm.db[option.field] or option.min) .. (option.unit or ""))
    end
end

-- the game's own slider of its options window (with the steppers); option.deferred: `changed` runs when the
-- mouse is let go, not while dragging (the window size would change under the mouse)
function builders.slider(option, row)
    local slider = CreateFrame("Frame", nil, row, "MinimalSliderWithSteppersTemplate")
    slider:SetSize(150, 40) -- leaves the label about 170 of the 408 px
    -- the value stands right of the slider, outside its frame (25 px away, about 45 px wide): room for it, or the
    -- window clips it
    slider:SetPoint("RIGHT", row, "RIGHT", -80, 0)
    makeLabel(row, option.play and 24 or 0, slider):SetText(L(option.label))
    local play
    if option.play then -- examples of the sound until the next click (SoundTest.lua)
        play = CreateFrame("Button", nil, row)
        play:SetSize(18, 18)
        play:SetPoint("LEFT", row, "LEFT", 0, 0)
        play:SetHighlightTexture("Interface/Buttons/UI-Common-MouseHilight", "ADD")
        play:SetScript("OnClick", function() fm.soundTest.Toggle(option.field); allRefresh() end)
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
    slider:RegisterCallback(Event.OnInteractEnd, function()
        dragging = false
        if pending then
            pending = false
            changed(option, fm.db[option.field])
            allRefresh()
        end
    end, settings)
    attachTip(slider.Slider, option.label, option.tip)
    return 40, function()
        if play then play:SetNormalAtlas(fm.soundTest.Playing() == option.field and "creditsscreen-assets-buttons-pause" or "creditsscreen-assets-buttons-play") end
        local value = fm.db[option.field] or option.value and option.value() or option.min -- value: while nothing was picked
        if slider.shownValue == value then return end -- not while it is dragged: Init would start over
        slider.shownValue = value
        refreshing = true
        slider:Init(value, option.min, option.max, option.max - option.min, formatters)
        refreshing = false
    end
end

-- the game's dropdown (radio list) instead of a button that cycles
function builders.choice(option, row)
    local dropdown = CreateFrame("DropdownButton", nil, row, "WowStyle1DropdownTemplate")
    dropdown:SetWidth(180)
    dropdown:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    makeLabel(row, 0, dropdown):SetText(L(option.label))
    local function index() -- an unknown value counts as the first
        for i, choice in ipairs(option.options) do
            if choice[1] == fm.db[option.field] then return i end
        end
        return 1
    end
    dropdown:SetupMenu(function(_, root)
        for i, choice in ipairs(option.options) do
            root:CreateRadio(L(choice[2]), function() return index() == i end, function()
                fm.db[option.field] = choice[1]
                changed(option, choice[1])
                allRefresh()
            end, choice[1])
        end
    end)
    attachTip(dropdown, option.label, option.tip)
    return 30, function() dropdown:GenerateMenu() end -- the shown text follows the value
end

---------------------------------------------------------------- binding a key

local binder

local function stopBinding()
    if not binding then return end
    binding = nil
    if binder then
        binder:EnableKeyboard(false)
        binder:UnregisterEvent("GLOBAL_MOUSE_DOWN")
    end
    allRefresh()
end

local MODIFIER_KEYS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true,
    LMETA = true, RMETA = true }

local function modifiers()
    return (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "")
end

local function assignKey(field, key, label)
    if InCombatLockdown() then
        stopBinding()
        fm.Print(L("Not possible in combat."))
        return
    end
    local combo = modifiers() .. key
    stopBinding()
    local clash = fm.keys.Clash(field, combo)
    if clash then
        fm.Print(LF("%s is the %s already.", fm.keys.Label(combo), L(clash)))
        allRefresh()
        return
    end
    fm.db[field] = combo
    fm.keys.Bind()
    if fm.Redraw then fm.Redraw() end
    fm.Print(L(label or "Cast key") .. ": " .. fm.keys.Label(combo))
    local action = fm.keys.Taken(combo)
    if action then
        fm.Print(LF("%s normally does %s. That is replaced in fishing mode.", fm.keys.Label(combo), tostring(action)))
    end
    allRefresh()
end

local function startBinding(button, field, label)
    if binding and binding.button == button then stopBinding() return end
    if InCombatLockdown() then
        fm.Print(L("Not possible in combat."))
        return
    end
    stopBinding()
    if not binder then
        binder = CreateFrame("Frame", nil, win)
        binder:SetScript("OnKeyDown", function(self, key)
            if not binding or fm.IsHidden(key) then return end
            if key == "ESCAPE" then stopBinding() return end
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
fm.On("PLAYER_REGEN_DISABLED", stopBinding)

function builders.key(option, row)
    local field = option.field or "castKey"
    local clear = makeButton(row, "X", 22)
    clear:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    local bind = makeButton(row, L("Bind"), 100)
    bind:SetPoint("RIGHT", clear, "LEFT", -4, 0)
    local label = makeLabel(row, 0, bind)
    bind:SetScript("OnClick", function(self) startBinding(self, field, option.label) end)
    clear:SetScript("OnClick", function()
        if InCombatLockdown() then
            fm.Print(L("Not possible in combat."))
            return
        end
        fm.db[field] = nil
        fm.keys.Bind()
        if fm.Redraw then fm.Redraw() end
        allRefresh()
    end)
    attachTip(bind, option.label, option.tip)
    attachTip(clear, option.label, option.tip)
    return 28, function()
        label:SetText(L(option.label) .. ": " .. currentKeyText(field))
        bind:SetText(binding and binding.button == bind and L("Which key?") or L("Bind"))
    end
end

function builders.pad(option, row)
    local clear = makeButton(row, "X", 22)
    clear:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    local bind = makeButton(row, L("Bind"), 100)
    bind:SetPoint("RIGHT", clear, "LEFT", -4, 0)
    local label = makeLabel(row, 0, bind)
    local waiting = false
    local function finished()
        waiting = false
        allRefresh()
    end
    bind:SetScript("OnClick", function()
        waiting = true
        allRefresh()
        if fm.pad.Catch(finished, option.field) == false then finished() end
    end)
    clear:SetScript("OnClick", function()
        fm.pad.Clear(option.field)
        allRefresh()
    end)
    attachTip(clear, option.label or option.title, option.tip)
    attachTip(bind, option.label or option.title, option.tip)
    return 28, function()
        label:SetText(L(option.title) .. ": " .. currentKeyText(option.field))
        bind:SetText(waiting and L("Which button?") or L("Bind"))
    end
end

-- only says something
function builders.text(option, row)
    makeLabel(row, 0):SetText(L(option.label))
    return 22, function() end
end

function builders.buttons(option, row)
    local x = 0
    for _, spec in ipairs(option.buttons) do
        local text, width, action = L(spec[1]), spec[2], spec[3]
        local button = makeButton(row, text, width, x, 0)
        local armedAt
        local function reset()
            armedAt = nil
            button:SetText(text)
        end
        button:SetScript("OnClick", function()
            if spec.confirm and not (armedAt and GetTime() - armedAt <= 4) then
                local mine = GetTime()
                armedAt = mine
                button:SetText(L("Click again to confirm"))
                C_Timer.After(4, function() if armedAt == mine then reset() end end)
                return
            end
            reset()
            action()
        end)
        attachTip(button, text, spec.tip or option.tip)
        x = x + width + 6
    end
    return 26, function() end
end

local function buildRow(option)
    local row = CreateFrame("Frame", nil, content)
    row:EnableMouse(true)
    local builder = builders[option.kind]
    local height, refresh = builder(option, row)
    row:SetHeight(height)
    attachTip(row, option.label or option.title, option.tip)
    return { frame = row, height = height, refresh = refresh }
end

---------------------------------------------------------------- layout

local function place(object, x, y, width)
    object:ClearAllPoints()
    object:SetPoint("TOPLEFT", content, "TOPLEFT", x, -y)
    if width then object:SetWidth(width) end
    object:Show()
    placed[#placed + 1] = object
end

local function updateScroll()
    local maxScroll = math.max(0, contentH - viewH)
    offset = math.min(math.max(offset, 0), maxScroll)
    content:ClearAllPoints()
    content:SetPoint("TOPLEFT", view, "TOPLEFT", 0, offset)
    content:SetHeight(math.max(contentH, 1))
    bar:SetShown(maxScroll > 0)
    if maxScroll > 0 then
        bar:SetVisibleExtentPercentage(viewH / contentH)
        bar:SetPanExtentPercentage(WHEEL / maxScroll)
        syncing = true
        bar:SetScrollPercentage(offset / maxScroll)
        syncing = false
    end
end

local function fit()
    winH = fm.SideHeight(panel) -- as high as the journal
    viewH = winH - TOP_OF_VIEW - MARGIN
    win:SetHeight(winH)
    updateScroll()
end

local function fontLine(font)
    local line = content:CreateFontString(nil, "OVERLAY", font)
    line:SetJustifyH("LEFT")
    return line
end

local function render()
    if not win then return end
    for _, object in ipairs(placed) do object:Hide() end
    placed = {}
    local contentW = winW - 2 * MARGIN - SCROLLBAR
    local y = 0
    if query == "" then
        local page = pages[pageIndex]
        if page then
            title = title or fontLine("GameFontNormalLarge")
            title:SetText(L(page.name))
            place(title, 0, 0, contentW)
            y = 30
            for _, group in ipairs(page.groups or {}) do
                local options = {}
                for _, option in ipairs(group.options or {}) do
                    if shownOption(option) then options[#options + 1] = option end
                end
                local head = #options > 0 and heads[group]
                if #options == 0 then
                    -- nothing to show here: no heading either
                elseif not head then
                    head = CreateFrame("Button", nil, content, "SkillsHeaderTemplate")
                    head:SetHeight(24)
                    head:EnableMouse(false)
                    head.StateIcon:Hide()
                    fm.StretchArt(head)
                    head.Name:SetText(L(group.name))
                    heads[group] = head
                end
                if #options > 0 then
                    place(heads[group], 0, y, contentW)
                    y = y + 28
                    for _, option in ipairs(options) do
                        local row = rows[option]
                        local indent = option.dep and INDENT or 0 -- it hangs under the option it depends on
                        place(row.frame, 4 + indent, y, contentW - 4 - indent)
                        row.refresh()
                        row.frame:SetAlpha(dim(option))
                        y = y + row.height
                    end
                    y = y + 8
                end
            end
        end
    else
        local found = {}
        for _, entry in ipairs(entries) do
            if shownOption(entry.option) and entry.text:find(query, 1, true) then found[#found + 1] = entry end
        end
        countLine = countLine or fontLine("GameFontHighlightSmall")
        countLine:SetText(#found == 0 and L("Nothing found.") or LF("%d found", #found))
        place(countLine, 0, 0, contentW)
        y = 20
        for i, entry in ipairs(found) do
            tags[i] = tags[i] or fontLine("GameFontDisableSmall")
            tags[i]:SetText(L(entry.page.name) .. " > " .. L(entry.group.name))
            place(tags[i], 4, y, contentW - 4)
            y = y + 14
            place(entry.row.frame, 4, y, contentW - 4)
            entry.row.refresh()
            entry.row.frame:SetAlpha(dim(entry.option))
            y = y + entry.row.height + 6
        end
    end
    contentH = y
    content:SetWidth(contentW)
    fit()
end

---------------------------------------------------------------- search and pages

local function normalise(text)
    text = (text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return text:match("^%s*(.-)%s*$"):lower()
end

local function searchChanged()
    local raw = box:GetText() or ""
    hint:SetShown(raw == "")
    local new = normalise(raw)
    if new == query then return end -- also reported when nothing changed: the page stays where it is
    query = new
    offset = 0
    fm.soundTest.Stop()
    render()
end

local function selectPage(index)
    fm.soundTest.Stop() -- its button is gone
    pageIndex = index
    query = ""
    box:SetText("")
    hint:Show()
    offset = 0
    win.PlaceTabs()
    render()
end

local function layoutHeader()
    box:SetWidth(winW - 2 * MARGIN - 6)
end

---------------------------------------------------------------- the window

local function scrollBy(delta)
    offset = offset - delta * WHEEL
    updateScroll()
end

local function build()
    pages = settings.Pages and settings.Pages() or {}
    panel = fm.PanelFrame and fm.PanelFrame() or nil
    local tabs = {}
    for index, page in ipairs(pages) do tabs[index] = { key = index, name = L(page.name), icon = page.icon or "Interface/Icons/INV_Misc_Gear_01" } end
    win = fm.flyout.Create({
        name = "PylosFishingSettings", title = L("Settings"), panel = panel, tabs = tabs,
        selected = function() return pageIndex end,
        onTab = function(index) selectPage(index) end,
        onDock = function()
            winW = win.width
            layoutHeader()
            render()
        end,
        onShow = function()
            allRefresh()
            render()
        end,
    })
    if UISpecialFrames then table.insert(UISpecialFrames, "PylosFishingSettings") end
    if panel then
        panel:HookScript("OnSizeChanged", function() settings.Dock() end)
    else
        win:SetFrameStrata("DIALOG")
        win:SetPoint("CENTER")
        if fm.MakeDraggable then fm.MakeDraggable(win) end
    end

    box = CreateFrame("EditBox", "PylosFishingSettingsSearch", win, "InputBoxTemplate")
    box:SetHeight(20)
    box:SetPoint("TOPLEFT", win, "TOPLEFT", MARGIN + 6, -32)
    box:SetAutoFocus(false)
    hint = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("LEFT", box, "LEFT", 2, 0)
    hint:SetText(L("Search"))
    box:SetScript("OnTextChanged", searchChanged)
    box:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
        searchChanged()
    end)

    view = CreateFrame("Frame", nil, win)
    view:SetPoint("TOPLEFT", win, "TOPLEFT", MARGIN, -TOP_OF_VIEW)
    view:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -(MARGIN + SCROLLBAR), MARGIN)
    view:SetClipsChildren(true)
    content = CreateFrame("Frame", nil, view)
    bar = CreateFrame("EventFrame", nil, win, "MinimalScrollBar")
    bar:SetPoint("TOPLEFT", view, "TOPRIGHT", 2, 0)
    bar:SetPoint("BOTTOMLEFT", view, "BOTTOMRIGHT", 2, 0)
    if ScrollBarMixin and ScrollBarMixin.Event then
        bar:RegisterCallback(ScrollBarMixin.Event.OnScroll, function(_, percent)
            if syncing then return end
            offset = percent * math.max(0, contentH - viewH)
            content:ClearAllPoints()
            content:SetPoint("TOPLEFT", view, "TOPLEFT", 0, offset)
        end, settings)
    end
    for _, frame in ipairs({ win, view, content }) do
        frame:EnableMouseWheel(true)
        frame:SetScript("OnMouseWheel", function(_, delta) scrollBy(delta) end)
    end

    for index, page in ipairs(pages) do
        for _, group in ipairs(page.groups or {}) do
            for _, option in ipairs(group.options or {}) do
                local row = buildRow(option)
                rows[option] = row
                local parts = { L(option.label or ""), L(option.title or ""), L(option.tip or ""), L(group.name), L(page.name) }
                for _, spec in ipairs(option.buttons or {}) do parts[#parts + 1] = L(spec[1]) end
                entries[#entries + 1] = { option = option, row = row, page = page, group = group,
                    text = normalise(table.concat(parts, "\n")) }
            end
        end
    end

    win:Hide()
    win:SetScript("OnHide", function()
        stopBinding()
        fm.soundTest.Stop()
        if fm.Redraw then fm.Redraw() end
    end)
    pageIndex = 1
    win.PlaceTabs()
end

function settings.Frame() return win end

-- the rows follow the data again (after Options.lua reset it)
function settings.Refresh() if win and win:IsShown() then allRefresh() end end

function settings.Dock()
    if not win then return end
    win.Dock()
end

function settings.Toggle()
    if win and win:IsShown() then
        win:Hide()
        return
    end
    local current = fm.PanelFrame and fm.PanelFrame() or nil
    if fm.ShowWindow and not (current and current:IsShown()) then fm.ShowWindow(true) end
    if current and not current:IsShown() then return end -- refused in combat
    if not win then build() end
    settings.Dock()
    win:Show()
end

-- What is open here, to have it again after a reload (Flyout.lua); nil while it is closed.
function settings.State()
    if not (win and win:IsShown()) then return nil end
    return { page = pageIndex, offset = offset, search = box:GetText(), spot = fm.flyout.Spot(win) }
end

function settings.Reopen(state)
    if not win then build() end
    if pages[state.page] then selectPage(state.page) end
    if (state.search or "") ~= "" then box:SetText(state.search) end
    fm.flyout.SetSpot(win, state.spot)
    win:Show()
    offset = state.offset or 0 -- the page has its height now
    updateScroll()
end

---------------------------------------------------------------- entry in the game's settings

fm.OnLogin(function()
    pcall(function()
        if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
        local canvas = CreateFrame("Frame")
        local text = canvas:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        text:SetPoint("TOPLEFT", canvas, "TOPLEFT", 16, -16)
        text:SetText(L("The settings of Pylos Fishing have their own window."))
        local open = makeButton(canvas, L("Open settings"), 130, 16, -44)
        open:SetScript("OnClick", function()
            if HideUIPanel and SettingsPanel then HideUIPanel(SettingsPanel) end
            if not (win and win:IsShown()) then settings.Toggle() end
        end)
        local category = Settings.RegisterCanvasLayoutCategory(canvas, "Pylos Fishing")
        Settings.RegisterAddOnCategory(category)
    end)
end)
