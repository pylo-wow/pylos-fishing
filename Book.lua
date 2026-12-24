-- Book.lua: the window of the journal. It stands for itself (not at the fish window), keeps the place it was dragged to,
-- and shows one page at a time. The tabs at its right edge are the parts of the journal; each is a module that adds itself:
--   fm.book.Add{ key, name, icon, order, Page = function(route, query) return page end,
--                Leave = function() end (optional: what is open is left, or the window closes),
--                home = entry (optional: a list of entries at the left, the open one at the right; it opens on this one) }
-- route = { tab, view = the table shown, entry = what is open in it, part = the page of its box }. book.Go(route) opens it, book.Toggle(entry)
-- opens or closes something in the table shown. What it shows is made anew with every draw:
--   { title, views = { { key, name }, ... } (buttons at the upper right), view = the shown one, search = false (no search
--     line) or its hint, full = lines, box = the panel of the open entry (List.lua), or list = lines and detail = lines, or map = a map
--     (CatchMap.lua): in place of the search line stands the button choose = { text, menu (list.Dropdown) }; a table has it behind the search }
-- With a box the table keeps the top and scrolls for itself, the box fills the rest: nothing covers the place one came from, so
-- there is no way back. The cards do the same with a panel among their own lines (BookCollection.lua).
-- The big map of a zone lies over whatever is shown (book.OpenMap): the cross on it or Escape takes it off, and all is as it was.
-- Nothing here is protected, so the journal opens and closes in a fight too; no use button may ever hang on it.
local _, fm = ...
local L = fm.L
local book = {}
fm.book = book

local WIDTH, HEIGHT = 840, 600
local TAB_ROOM = 47                      -- the side tabs stand out this far
local PAD, TOOL_Y, BODY_Y, FOOT = 12, 32, 66, 12
local LIST_W, LIST_GAP = 244, 12
local TAB_Y, TAB_STEP = 32, 58
book.WIDTH, book.HEIGHT = WIDTH - 2 * PAD, HEIGHT - BODY_Y - FOOT -- of the body
book.TABLE = fm.list.HEIGHTS.head + 7 * fm.list.HEIGHTS.row -- of a table with a box under it
book.BOX = book.HEIGHT - book.TABLE - 8
local MAP_W = math.floor(book.HEIGHT * 1.5) -- a map as high as the body, in its middle

local tabs, byKey = {}, {}
local frame
local now                                -- the route shown
local last = {}                          -- [tab] = its route when it was left
local over                               -- { zone, fish } or { session }: the map over the page (BookZones.lua, BookHistory.lua), nil: none
local query = {}                         -- [tab] = text of its search line
local offsets = {}                       -- [table or list] = how far it is scrolled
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
        part = type(route) == "table" and route.part or nil }
end

local function SameEntry(a, b) return a and b and a.tab == b.tab and a.entry == b.entry end

local function OffsetKey(route) return route.tab .. ":" .. (route.view or "") end

local function Keep() -- how far the lists are scrolled
    if not (frame and now) then return end
    if byKey[now.tab].home then offsets[OffsetKey(now)] = frame.list.offset
    elseif not now.entry then offsets[OffsetKey(now)] = frame.full.offset end -- with something open: as it was before
end

local function Scrolled() -- as far as they were
    (byKey[now.tab].home and frame.list or frame.full).offset = offsets[OffsetKey(now)] or 0
end

local function Show(route)
    Keep()
    local before = now
    now, over = route, nil
    local same = SameEntry(before, now)
    if before and not same then
        local tab = byKey[before.tab]
        if tab.Leave then tab.Leave() end
    end
    last[now.tab] = now
    fm.db.journalView = { tab = now.tab, view = now.view, entry = now.entry, part = now.part }
    if frame then
        if not (before and before.entry and now.entry and OffsetKey(before) == OffsetKey(now)) then Scrolled() end -- from one line to another it stays
        if not same then frame.detail.offset = 0 end
        reveal = not same
        frame.full.smooth = before and not same and before.tab == now.tab and before.view == now.view and frame.full:IsShown() -- another card is open, or none
        frame.search:SetText(query[now.tab] or "")
        book.Refresh()
        frame.full.smooth = nil
    end
end

function book.Go(route) Show(Clean(route)) end

-- Opens this in the table shown now; what is open is closed.
function book.Toggle(entry)
    book.Go({ tab = now.tab, view = now.view, entry = now.entry ~= entry and entry or nil, part = now.part })
end

-- The map of a zone over the page, with a fish or container chosen or none; session: the key of one, only its places.
function book.OpenMap(zone, fish, session)
    over = { zone = zone, fish = fish, session = session }
    book.Refresh()
end

function book.CloseMap()
    over = nil
    book.Refresh()
end

-- what the search line of the shown tab holds
function book.Search(text)
    query[now.tab] = text
    frame.search:SetText(text)
end

local function ClickTab(key)
    local tab = byKey[key]
    if over and now.tab == key then return book.CloseMap() end
    if now.tab == key then
        if not tab.home then book.Go({ tab = key }) end
    else
        book.Go(last[key] or { tab = key })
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
    local map = over
    book.Close()
    over = map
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
        frame.full.offset, frame.list.offset, frame.detail.offset = 0, 0, 0
        book.Refresh()
    end)
    search:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    frame.search = search
    frame.views = {}
    local choose = fm.list.Dropdown(frame)
    choose:SetPoint("TOPLEFT", PAD, -TOOL_Y - 1)
    frame.choose = choose

    for _, key in ipairs({ "full", "box", "list", "detail" }) do frame[key] = fm.list.New(frame) end
    frame.box:Place(PAD, BODY_Y + book.HEIGHT - book.BOX, book.WIDTH, book.BOX)
    frame.list:Place(PAD, BODY_Y, LIST_W, book.HEIGHT)
    frame.detail:Place(PAD + LIST_W + LIST_GAP, BODY_Y, book.WIDTH - LIST_W - LIST_GAP, book.HEIGHT)
    frame.map = CreateFrame("Frame", nil, frame)
    frame.map:SetPoint("TOP", 0, -BODY_Y)
    frame.map:SetSize(MAP_W, book.HEIGHT)
    fm.spots.MakeMap(frame.map, nil, book.CloseMap)
    local line = fm.list.Solid(frame.detail, "BACKGROUND", 0, 0.36, 0.30, 0.18) -- between list and page
    line:SetPoint("TOPLEFT", -4, 0)
    line:SetPoint("BOTTOMLEFT", -4, 0)
    line:SetWidth(1)

    local since = 0
    frame:SetScript("OnUpdate", function(_, elapsed) -- the running session changes every second
        for _, pane in ipairs({ frame.full, frame.box, frame.list, frame.detail }) do
            if pane:IsShown() then -- a new drawing would end what glides
                if pane.glide then return end
                for _, side in ipairs(pane.inner or {}) do if side.glide then return end end
            end
        end
        since = since + elapsed
        if since >= 1 then since = 0; book.Refresh() end
    end)
    frame:SetScript("OnShow", function() book.Refresh() end)
    frame:SetScript("OnHide", function()
        if frame:IsShown() then return end -- only the whole interface is hidden
        docked, over = false, nil
        local tab = byKey[now.tab]
        if tab.Leave then tab.Leave() end
    end)
    fm.AddWindow(frame, fm.RANK_BOOK, function() if over then book.CloseMap() else book.Close() end end)
    fm.FadeTogether(book.Frame, MouseOver)
    book.Place()
end

local function PlaceViews(page)
    local specs = {}
    for i, view in ipairs(page.views or {}) do
        specs[i] = { key = view[1], name = view[2], on = view[1] == page.view,
            click = function() book.Go({ tab = now.tab, view = view[1] }) end }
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
    local tab = byKey[now.tab]
    local page = over and byKey[over.session and "history" or "zones"].Map(over)
    if not page then over, page = nil, tab.Page(now, query[now.tab] or "") end -- no such zone or session: no map to close
    frame:SetTitle(L("Journal") .. " - " .. (page.title or L(tab.name)))
    for _, side in ipairs(frame.tabs) do side:SetChecked(side.key == now.tab) end
    frame.search:SetShown(page.search ~= false and not page.map)
    frame.search.hint:SetText(L(page.search or "Search"))
    PlaceViews(page)
    frame.full:SetShown(page.full ~= nil)
    frame.box:SetShown(page.box ~= nil)
    frame.list:SetShown(page.list ~= nil)
    frame.detail:SetShown(page.detail ~= nil)
    frame.map:SetShown(page.map ~= nil)
    frame.choose:SetShown(page.choose ~= nil)
    if page.choose then
        frame.choose:SetPoint("TOPLEFT", PAD + (page.map and 0 or LIST_W + 8), -TOOL_Y - 1)
        frame.choose.Write(page.choose.text, page.choose.menu)
    end
    if page.map then fm.spots.DrawMap(frame.map, page.map, MAP_W) end
    if page.full then
        frame.full:Place(PAD, BODY_Y, book.WIDTH, page.box and book.TABLE or book.HEIGHT)
        frame.full:Draw(page.full, reveal)
    end
    if page.box then
        local box = page.box
        box.of, box.color = tostring(now.entry) .. ":" .. (now.part or ""), fm.list.GREY
        frame.box:Draw({ box })
    end
    if page.list then frame.list:Draw(page.list, reveal) end
    if page.detail then frame.detail:Draw(page.detail) end
    reveal = false
end

--------------------------------------------------------------------
-- Opening
--------------------------------------------------------------------

-- Opens the journal on a page, without one on the last page.
function book.Open(route)
    if not frame then Build() end
    if route or not now then book.Go(route or fm.db.journalView) end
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

-- open again after a reload: the scrolling too; the search texts are not kept
function fm.JournalState()
    if not book.IsShown() then return nil end
    Keep()
    return { route = now, over = over, offsets = offsets, detail = frame.detail.offset }
end

function fm.ReopenJournal(state)
    if type(state.route) ~= "table" then return end -- of a version before 1.3
    book.Open(state.route)
    offsets, over = state.offsets or {}, state.over
    Scrolled()
    reveal = true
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
