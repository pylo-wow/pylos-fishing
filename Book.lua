-- Book.lua: the window of the journal. It stands for itself (not at the fish window), keeps the place it was dragged to,
-- and shows one page at a time. The tabs at its right edge are the parts of the journal; each is a module that adds itself:
--   fm.book.Add{ key, name, icon, order, Page = function(route, query) return page end,
--                Leave = function() end (optional: the page is left or the window closes),
--                home = entry (optional: the tab has no table, it opens on this entry),
--                TableView = function(entry) return view end (optional: the view of the table this entry is in) }
-- route = { tab, entry, view, fish = the one a map shows, or the open card of the collection }: without an entry the table over the whole width, with one its page: the list of entries at
-- the left, the entry at the right. book.Go(route) opens it. A page is a table made anew with every draw:
--   { title, views = { { key, name }, ... } (buttons at the upper right), view = the shown one, search = false (no search
--     line) or its hint, full = lines, or list = lines and detail = lines (List.lua), or map = a map (CatchMap.lua): in
--     place of the search line stands the button choose = { text, menu (list.Dropdown) } }
--   top = height: `full` is only that high and stands over list and detail, side = width of that list (the collection)
-- From a table to a page of the same tab the page slides in from the right, over the table, and out again on the way back
-- (StartSlide). So the list beside a page is the same table made narrow (list.Table with `beside`), and its lines
-- have ids.
-- Back goes the way back: from a page to its table, from a jump to where it began. Nothing here is protected, so the
-- journal opens and closes in a fight too; no use button may ever hang on it.
local _, fm = ...
local L = fm.L
local book = {}
fm.book = book

local WIDTH, HEIGHT = 840, 600
local TAB_ROOM = 47                      -- the side tabs stand out this far
local PAD, TOOL_Y, BODY_Y, FOOT = 12, 32, 66, 12
local LIST_W, LIST_GAP = 244, 12
local TAB_Y, TAB_STEP = 32, 58
local ROOM = 8                            -- the scroll bar of a page stands out of it by less
local SLIDE = 0.3                         -- seconds
book.WIDTH, book.HEIGHT = WIDTH - 2 * PAD, HEIGHT - BODY_Y - FOOT -- of the body
local MAP_W = math.floor(book.HEIGHT * 1.5) -- a map as high as the body, in its middle

local tabs, byKey = {}, {}
local frame
local now                                -- the route shown
local stack = {}                         -- the routes Back goes to, the next one at the end
local last = {}                          -- [tab] = its route when it was left
local query = {}                         -- [tab] = text of its search line
local offsets = {}                       -- [table or list] = how far it is scrolled
local slide                              -- { time, back, height, fade }: a page slides in, or out again
local top, side = 0, LIST_W              -- as the page has it: the room over list and detail, how wide the list is
local reveal                             -- the chosen entry has to be scrolled into sight

function book.Add(tab)
    tabs[#tabs + 1], byKey[tab.key] = tab, tab
    table.sort(tabs, function(a, b) return a.order < b.order end)
end

function book.Frame() return frame end
function book.IsShown() return frame ~= nil and frame:IsShown() end
function book.Route() return now end

--------------------------------------------------------------------
-- Where it goes
--------------------------------------------------------------------

-- numbers in saved data may have become texts; a tab that is gone opens the first one
local function Clean(route)
    local tab = type(route) == "table" and byKey[route.tab] or tabs[1]
    local entry = type(route) == "table" and route.tab == tab.key and route.entry or nil
    return { tab = tab.key, entry = tonumber(entry) or entry or tab.home, view = type(route) == "table" and route.view or nil,
        fish = type(route) == "table" and tonumber(route.fish) or nil }
end

local function Table(route)
    local tab = byKey[route.tab]
    return { tab = route.tab, view = tab.TableView and tab.TableView(route.entry) or nil }
end

local function SameEntry(a, b) return a and b and a.tab == b.tab and a.entry == b.entry end

local function OffsetKey(route) return route.tab .. (route.entry and ":list" or ":" .. (route.view or "")) end

local function Keep() -- how far the lists are scrolled
    if not (frame and now) then return end
    if top > 0 then offsets[OffsetKey(now) .. ":beside"] = frame.list.offset
    elseif now.entry then offsets[OffsetKey(now)] = frame.list.offset
    elseif not frame.full.locked then offsets[OffsetKey(now)] = frame.full.offset end -- with a card open: as it was before
end

local function Scrolled() -- as far as they were
    local offset = offsets[OffsetKey(now)] or 0
    frame.list.offset = now.entry and offset or offsets[OffsetKey(now) .. ":beside"] or 0
    if not now.entry then frame.full.offset = offset end
end

-- The table `w` wide, the page with its left edge at x of the body, its buttons as clear as `seen`.
local function Stand(w, x, seen)
    frame.full.squeeze = book.WIDTH - w
    frame.full:Place(PAD, BODY_Y, w, top > 0 and top or book.HEIGHT)
    frame.detail:Place(x, ROOM + top, book.WIDTH - side - LIST_GAP, book.HEIGHT - top)
    frame.back:SetAlpha(seen)
    for _, b in ipairs(frame.views) do b:SetAlpha(seen) end
end

local function EndSlide()
    slide = nil
    Stand(book.WIDTH, side + LIST_GAP, 1)
    frame.list:Place(PAD, BODY_Y + top, side, book.HEIGHT - top)
    frame.full.shift = 0
    frame.full:SetAlpha(1)
    frame.list:SetAlpha(1)
end

local function Slide(elapsed)
    slide.time = slide.time + math.min(elapsed, 0.05) -- the frame that drew the page may have been a long one
    local left = 1 - slide.time / SLIDE
    if left <= 0 then return book.Refresh() end -- ends it
    left = left ^ 3 -- fast first, then slower
    local page = slide.back and left or 1 - left -- 0: the table alone, 1: the page stands
    local w = LIST_W + (book.WIDTH - LIST_W) * (1 - page)
    Stand(w, w + LIST_GAP, 1 - left) -- the buttons are those of the new page, both ways
    frame.full.shift = slide.height * page
    if slide.fade then
        frame.full:SetAlpha(1 - page)
        frame.list:SetAlpha(page)
        return frame.full:Draw(frame.full.lines)
    end
    frame.full:Lay(frame.full.lines)
    frame.full:Between(frame.list.places, frame.list.total, 1 - page) -- what is folded out in one of them only glides
end

local function Find(pane, fits) for _, at in ipairs(pane.places) do if fits(at.line) then return at end end end

local function FirstColumn(pane) -- the text over the first column behind the names
    local at = Find(pane, function(line) return line.head end)
    for _, cell in ipairs(at and at.line.cells or {}) do if not cell.left then return cell.text end end
end

-- After the new page is drawn: the table stays until the page stands (or is gone). Its lines go to their height in the
-- list, the first column goes along when the list has it too. A table without that line (cards) fades into the list.
local function StartSlide(back)
    local full, side = frame.full, frame.list
    local chosen = Find(side, function(line) return line.on end)
    local same = chosen and chosen.line.id and Find(full, function(line) return line.id == chosen.line.id end)
    local column, height = FirstColumn(side), 0
    full.push = column ~= nil and column == FirstColumn(full)
    if same then
        same.line.on = true
        if not back then -- as near to that height as the list can be scrolled
            side.offset = chosen.y - math.max(0, math.min(side.high - chosen.h, same.y - full.offset))
            side:Paint()
        end
        height = side.offset - full.offset
    end
    slide = { time = 0, back = back, height = height, fade = not same }
    full:Show()
    side:SetShown(slide.fade)
    frame.detail:Show()
    Slide(0)
end

local function Show(route)
    Keep()
    local before = now
    now = route
    local slides = book.IsShown() and before and before.tab == now.tab and (before.entry == nil) ~= (now.entry == nil) and not frame.map:IsShown()
    if before and not SameEntry(before, now) then
        local tab = byKey[before.tab]
        if tab.Leave then tab.Leave() end
    end
    last[now.tab] = now
    fm.db.journalView = { tab = now.tab, entry = now.entry, view = now.view, fish = now.fish }
    if frame then
        Scrolled()
        if not (SameEntry(before, now) and before.view == now.view and before.fish == now.fish) then frame.detail.offset = 0 end
        -- another card of the table is open, or none; coming from somewhere else it stands as it was left
        local folds = before and SameEntry(before, now) and not now.entry and before.view == now.view and before.fish ~= now.fish
        reveal = now.entry ~= nil or folds
        frame.full.smooth = folds and frame.full:IsShown()
        frame.list.smooth = before and before.tab == now.tab and before.entry and now.entry and not SameEntry(before, now) and frame.list:IsShown()
        frame.search:SetText(query[now.tab] or "")
        book.Refresh()
        frame.list.smooth, frame.full.smooth = nil, nil
        if slides and not frame.map:IsShown() then StartSlide(now.entry == nil) end
    end
end

-- Opens a page. `fresh`: it does not come from the page shown now (a tab, the fish window): Back leads to its table.
function book.Go(route, fresh)
    route = Clean(route)
    local top = stack[#stack]
    if fresh or not now then
        stack = route.entry and not byKey[route.tab].home and { Table(route) } or {}
    elseif SameEntry(now, route) and now.entry then -- another view; the map comes back to the one before it
        if route.view == "map" and now.view ~= "map" then stack[#stack + 1] = now
        elseif now.view == "map" and route.view ~= "map" and SameEntry(top, route) then stack[#stack] = nil end
    elseif now.tab == route.tab and now.entry and route.entry then -- another one of the list takes its place
        if SameEntry(top, now) then stack[#stack] = { tab = top.tab, entry = route.entry, view = top.view } end
    elseif now.tab ~= route.tab or route.entry then
        stack[#stack + 1] = now
    end
    Show(route)
end

function book.Back()
    local route = table.remove(stack)
    if route then Show(route) end
end

-- the chosen line of the list beside a page, clicked again: the page closes
local function ToTable()
    local top = stack[#stack]
    if top and top.tab == now.tab and not top.entry then book.Back() else Show(Table(now)) end
end

-- what the search line of the shown tab holds
function book.Search(text)
    query[now.tab] = text
    frame.search:SetText(text)
end

local function ClickTab(key)
    local tab = byKey[key]
    if now.tab == key then
        if not tab.home then book.Go({ tab = key }, true) end
    else
        book.Go(last[key] or { tab = key }, true)
    end
end

--------------------------------------------------------------------
-- The window
--------------------------------------------------------------------

-- its size on the screen: the option, but never larger than the screen
local function Scale()
    local k = math.max(0.8, math.min(1.3, (fm.db.journalScale or 100) / 100))
    local root = fm.Root()
    local w, h = root:GetWidth(), root:GetHeight()
    if type(w) == "number" and type(h) == "number" and w > 0 and h > 0 then
        k = math.min(k, w / (WIDTH + TAB_ROOM), h / HEIGHT)
    end
    return k
end

-- The option journalDock: the journal stands where the game's own windows stand. The game places it: opened with its
-- ShowUIPanel the journal takes a place at the left, moves aside for others and closes when there is no room. Addons may not
-- do that in a fight, and in immersion mode the game's windows are hidden: then it opens on its own, at the left as well in a
-- fight, and joins the others afterwards (Dock).
local docked = false -- the game places it now
local function Fixed() return fm.db.journalDock and not fm.zenActive and true or false end

-- At its saved place (its middle, from the middle of the screen, in units of the screen), else in the middle.
function book.Place()
    if not frame then return end
    local k = Scale()
    if docked then
        frame:SetScale(k)
        if frame:IsShown() and not InCombatLockdown() then UpdateUIPanelPositions(frame) end
        return
    end
    local pos = fm.char[fm.PosField("journalPos")] or fm.char.journalPos
    frame:SetScale(k)
    frame:ClearAllPoints()
    if Fixed() then frame:SetPoint("TOPLEFT", fm.Root(), "TOPLEFT", 16 / k, -116 / k) return end -- the game's own numbers
    frame:SetPoint("CENTER", fm.Root(), "CENTER", pos and pos[1] / k or 0, pos and pos[2] / k or 0)
end

local function Reveal()
    if frame:IsShown() then return end
    docked = Fixed() and not InCombatLockdown()
    book.Place()
    if docked then
        ShowUIPanel(frame)
        if frame:IsShown() then return end
        docked = false -- the game has no room for it now (a window of its own that allows no other)
        book.Place()
    end
    frame:Show()
end

function book.Close()
    if not book.IsShown() then return end
    if docked and not InCombatLockdown() then HideUIPanel(frame) else frame:Hide() end -- after a plain Hide the game tidies up itself
end

-- The open journal joins the game's windows or leaves them, when that has changed (the option, a fight, immersion mode).
function book.Dock()
    if not book.IsShown() or InCombatLockdown() or docked == Fixed() then return end
    book.Close()
    Reveal()
end
fm.On("PLAYER_REGEN_ENABLED", book.Dock)

local function Dragged()
    if Fixed() then return end
    frame:StopMovingOrSizing()
    local x, y = frame:GetCenter()
    local rootX, rootY = fm.Root():GetCenter()
    if x and rootX then
        local k = frame:GetScale()
        fm.char[fm.PosField("journalPos")] = { x * k - rootX, y * k - rootY }
    end
    book.Place()
end

-- the game's side tab, made for a right edge
local function MakeTab(f, def, onTab)
    local tab = CreateFrame("Frame", nil, f, "LargeSideTabButtonTemplate")
    tab.key = def.key
    tab:SetFillToInterior(true)
    tab.Icon:SetTexture(def.icon)
    local x = tab.GetFinalIconAnchorOffsets and tab:GetFinalIconAnchorOffsets() or -4
    tab.Icon:ClearAllPoints()
    tab.Icon:SetPoint("CENTER", x, 0)
    tab:SetCustomOnMouseUpHandler(function(_, _, upInside)
        if upInside == false then return end
        onTab(def.key)
    end)
    tab:SetScript("OnEnter", function(self) -- the template's own tooltip is not shown in immersion mode
        local GameTooltip = fm.Tooltip()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(def.name, 1, 1, 1)
        GameTooltip:Show()
    end)
    tab:SetScript("OnLeave", function() fm.HideTooltip() end)
    return tab
end
book.MakeTab = MakeTab -- for Camping.lua

local function MouseOver()
    if frame:IsMouseOver() then return true end
    for _, tab in ipairs(frame.tabs) do if tab:IsMouseOver() then return true end end
    return false
end

local function Build()
    frame = CreateFrame("Frame", "PylosFishingJournal", fm.Root(), "PortraitFrameTemplate")
    if frame.SetBorder then frame:SetBorder("ButtonFrameTemplateNoPortrait") end -- no big icon
    if frame.SetPortraitShown then frame:SetPortraitShown(false) end
    fm.SkillsBackground(frame, "themeJournal", true)
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetFrameStrata("HIGH") -- over the fish window
    frame:SetFrameLevel(100) -- over the cast timer and its buttons, which are in the same strata
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetClampRectInsets(0, TAB_ROOM, 0, 0)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function() if not Fixed() then frame:StartMoving() end end)
    for name, value in pairs({ defined = true, area = "left", pushable = 1, whileDead = 1, width = WIDTH, extraWidth = TAB_ROOM }) do -- for ShowUIPanel
        frame:SetAttribute("UIPanelLayout-" .. name, value)
    end
    frame:SetScript("OnDragStop", Dragged)
    frame:Hide()
    frame.CloseButton:SetScript("OnClick", book.Close)

    frame.tabs = {}
    for i, def in ipairs(tabs) do
        local tab = MakeTab(frame, { key = def.key, name = L(def.name), icon = def.icon }, ClickTab)
        tab:SetPoint("TOPLEFT", frame, "TOPRIGHT", -2, -TAB_Y - (i - 1) * TAB_STEP)
        frame.tabs[i] = tab
    end

    local back = CreateFrame("Button", nil, frame)
    back:SetSize(24, 20)
    back:SetPoint("TOPLEFT", PAD + LIST_W + LIST_GAP, -TOOL_Y - 4) -- beside the search line, over the page
    back:SetNormalAtlas("common-icon-backarrow")
    back:SetHighlightAtlas("common-icon-backarrow", "ADD")
    back:SetScript("OnClick", book.Back)
    back:SetScript("OnEnter", function(self) fm.ShowTip(self, "ANCHOR_RIGHT", { "Back" }) end)
    back:SetScript("OnLeave", function() fm.HideTooltip() end)
    frame.back = back

    local search = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    search:SetSize(LIST_W - 8, 20)
    search:SetPoint("TOPLEFT", PAD + 6, -TOOL_Y - 4)
    search:SetAutoFocus(false)
    search:SetMaxLetters(40)
    search.hint = search:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    search.hint:SetPoint("LEFT", 2, 0)
    search:SetScript("OnTextChanged", function(self)
        local text = self:GetText() or ""
        self.hint:SetShown(text == "")
        text = text:match("^%s*(.-)%s*$")
        if not now or text == (query[now.tab] or "") then return end -- also reported when nothing changed
        query[now.tab] = text
        frame.full.offset, frame.list.offset = 0, 0
        if byKey[now.tab].home then frame.detail.offset = 0 end -- there the right side shows what is found
        book.Refresh()
    end)
    search:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    frame.search = search
    frame.views = {}
    local choose = fm.list.Dropdown(frame)
    choose:SetPoint("TOPLEFT", PAD, -TOOL_Y - 1)
    frame.choose = choose

    local body = CreateFrame("Frame", nil, frame) -- cuts the page while it slides; its scroll bar needs the room around
    body:SetPoint("TOPLEFT", PAD, -BODY_Y + ROOM)
    body:SetSize(book.WIDTH + ROOM, book.HEIGHT + 2 * ROOM)
    body:SetClipsChildren(true)
    frame.full, frame.list, frame.detail = fm.list.New(frame), fm.list.New(frame), fm.list.New(body)
    EndSlide()
    frame.map = CreateFrame("Frame", nil, frame)
    frame.map:SetPoint("TOP", 0, -BODY_Y)
    frame.map:SetSize(MAP_W, book.HEIGHT)
    fm.spots.MakeMap(frame.map)
    local line = fm.list.Solid(frame.detail, "BACKGROUND", 0, 0.36, 0.30, 0.18) -- between list and page, it slides with the page
    line:SetPoint("TOPLEFT", -4, 0)
    line:SetPoint("BOTTOMLEFT", -4, 0)
    line:SetWidth(1)

    local since = 0
    frame:SetScript("OnUpdate", function(_, elapsed) -- the running session changes every second
        if slide then return Slide(elapsed) end
        for _, pane in ipairs({ frame.full, frame.list, frame.detail }) do
            if (pane.glide or pane.inner and pane.inner.glide) and pane:IsShown() then return end -- a new drawing would end it
        end
        since = since + elapsed
        if since >= 1 then since = 0; book.Refresh() end
    end)
    frame:SetScript("OnShow", function() book.Refresh() end)
    frame:SetScript("OnHide", function()
        if frame:IsShown() then return end -- only the whole interface is hidden
        docked = false
        local tab = byKey[now.tab]
        if tab.Leave then tab.Leave() end
    end)
    fm.AddWindow(frame, fm.RANK_BOOK, book.Close)
    fm.FadeTogether(book.Frame, MouseOver)
    book.Place()
end

local function PlaceViews(page)
    local specs = {}
    for i, view in ipairs(page.views or {}) do
        specs[i] = { key = view[1], name = view[2], on = view[1] == page.view,
            click = view[3] or function() book.Go({ tab = now.tab, entry = now.entry, view = view[1] }) end }
    end
    fm.list.Buttons(frame, frame.views, specs)
    local x = PAD
    for i = #specs, 1, -1 do
        local b = frame.views[i]
        b:ClearAllPoints()
        b:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -x, -TOOL_Y - 3)
        x = x + b.wide + 4
    end
end

-- Draws the page again.
function book.Refresh()
    if not (frame and frame:IsShown() and now) then return end
    if slide then EndSlide() end
    local tab = byKey[now.tab]
    local page = tab.Page(now, query[now.tab] or "")
    frame:SetTitle(L("Journal") .. " - " .. (page.title or L(tab.name)))
    for _, side in ipairs(frame.tabs) do side:SetChecked(side.key == now.tab) end
    frame.back:SetShown(#stack > 0)
    frame.search:SetShown(page.search ~= false and not page.map)
    frame.search.hint:SetText(L(page.search or "Search"))
    PlaceViews(page)
    frame.full:SetShown(page.full ~= nil)
    frame.list:SetShown(page.list ~= nil)
    frame.detail:SetShown(page.detail ~= nil)
    frame.map:SetShown(page.map ~= nil)
    frame.choose:SetShown(page.choose ~= nil)
    if page.choose then
        frame.choose.Write(page.choose.text, page.choose.menu)
    end
    if page.map then fm.spots.DrawMap(frame.map, page.map, MAP_W) end
    if (page.top or 0) ~= top or (page.side or LIST_W) ~= side then
        top, side = page.top or 0, page.side or LIST_W
        frame.full.smooth = nil -- another layout is there at once
        EndSlide()
    end
    if page.full then frame.full:Draw(page.full, reveal) end
    if page.list then
        for _, line in ipairs(page.list) do if line.on and not tab.home then line.click = ToTable end end
        frame.list:Draw(page.list, reveal)
    end
    if page.detail then frame.detail:Draw(page.detail) end
    reveal = false
end

--------------------------------------------------------------------
-- Opening
--------------------------------------------------------------------

-- Opens the journal on a page, without one on the last page.
function book.Open(route)
    if not frame then Build() end
    if route or not now then book.Go(route or fm.db.journalView, true) end
    Reveal()
end

-- on the page this tab was left on
function book.OpenTab(key) book.Open(last[key] or { tab = key }) end

-- The icon of the fish window: the last page, but never the settings, which have a click of their own.
function fm.ToggleJournal()
    local route = now or fm.db.journalView
    if type(route) == "table" and route.tab == "settings" then return book.Open({ tab = "collection" }) end
    if book.IsShown() then book.Close() else book.Open() end
end

-- open again after a reload: the way back and the scrolling too; the search texts are not kept
function fm.JournalState()
    if not book.IsShown() then return nil end
    Keep()
    return { route = now, stack = stack, offsets = offsets, detail = frame.detail.offset }
end

function fm.ReopenJournal(state)
    if type(state.route) ~= "table" then return end -- of a version before 1.3
    book.Open(state.route)
    stack = {}
    for i, route in ipairs(state.stack or {}) do stack[i] = Clean(route) end
    offsets = state.offsets or {}
    Scrolled()
    frame.detail.offset = state.detail or 0
    book.Refresh()
end

-- char.reopen: what was open at the reload, { panel = the fish window was, journal = its state }. The journal comes back in
-- a fight too, the fish window after it.
fm.On("PLAYER_LOGOUT", function()
    if not fm.char then return end
    local panel = fm.PanelFrame()
    fm.char.reopen = fm.db.reopen and { panel = panel ~= nil and panel:IsShown(), journal = fm.JournalState() } or nil
end)

local waiting -- the fish window, for the end of a fight
local function ReopenPanel()
    if not waiting or InCombatLockdown() then return end
    waiting = nil
    fm.ShowWindow(true)
end

fm.On("PLAYER_ENTERING_WORLD", function(isLogin, isReload)
    if isLogin then fm.db.journalView = nil end -- the first page after a login is the first tab, after a reload the last one
    local saved = isReload and fm.char.reopen
    fm.char.reopen = nil
    if not saved then return end
    if saved.journal then fm.ReopenJournal(saved.journal) end
    waiting = saved.panel ~= false
    ReopenPanel()
end)
fm.On("PLAYER_REGEN_ENABLED", ReopenPanel)

fm.On("UI_SCALE_CHANGED", book.Place)
fm.On("DISPLAY_SIZE_CHANGED", book.Place)
