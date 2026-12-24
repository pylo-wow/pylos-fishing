-- BookHistory.lua: the tab "History" of the journal: every finished session (Journal.lua keeps them) and the weeks of the
-- Stranglethorn Fishing Extravaganza (Extravaganza.lua). A session's entry is its key, a week's its day.
local _, fm = ...
local L, LF = fm.L, fm.LF
local parts, list, book = fm.parts, fm.list, fm.book
local Money = parts.Money

local ICON = "Interface/Icons/INV_Misc_PocketWatch_01"

--------------------------------------------------------------------
-- Sessions
--------------------------------------------------------------------

-- All sessions, the newest first, each with .at, .key, .took and .perHour (not kept in the saved entry). A session can have two parts in one zone: they are numbered from the
-- oldest on, so a key stays when a new one comes.
local function Sessions()
    local all, seen, out = fm.JournalEntries(), {}, {}
    for i = #all, 1, -1 do
        local e = all[i]
        local base = (e.id or 0) .. "/" .. tostring(e.mapID)
        seen[base] = (seen[base] or 0) + 1
        local took = e.real or e.seconds -- real time where it was measured
        out[i] = setmetatable({ at = #all - i, key = base .. "/" .. seen[base], took = took,
            perHour = took > 0 and e.value / math.max(60, took) * 3600 or 0 }, { __index = e })
    end
    return out
end

local function ZoneOf(e) return e.zone or "?" end
local function Loss(copper) return copper < 0 and "|cffff4040-|r" .. Money(-copper) or Money(copper) end

local COLUMNS = {
    { name = "Date", width = 92, left = true, get = function(e) return e.at end, text = function(e) return e.date or "?" end, color = list.GREY },
    { name = "Zone", get = ZoneOf },
    { name = "Duration", width = 84, get = function(e) return e.took end, text = function(e) return fm.Duration(e.took) end },
    { name = "Distance", width = 72, get = function(e) return e.walked end, text = function(e) return e.walked and fm.Distance(e.walked) end },
    { name = "Value", width = 84, get = function(e) return e.value end, text = function(e) return Money(e.value) end },
    { name = "Gold/h", width = 84, get = function(e) return e.perHour end, text = function(e) return Money(e.perHour) end },
    { name = "Casts", width = 56, get = function(e) return e.casts end, text = function(e) return tostring(e.casts) end },
    { name = "Catches", width = 60, get = function(e) return e.catches end, text = function(e) return tostring(e.catches) end },
    { name = "Used up", width = 80, get = function(e) return (e.cost or 0) > 0 and e.cost or nil end,
        text = function(e) return (e.cost or 0) > 0 and Money(e.cost) or nil end },
}
local sessionSort, weekSort = { by = 1 }, { by = 1 }

local function Line(e, on)
    return { id = e.key, name = ZoneOf(e), color = e.running and list.GREEN or nil, on = on,
        click = function() book.Go({ tab = "history", entry = e.key, view = book.Route().entry and book.Route().view or nil }) end }
end

local function SessionTable(sessions, chosen) -- with a chosen one: the list beside its page
    if #sessions == 0 then return { { note = L("No session yet. Every session with a cast is kept here.") } } end
    return list.Table({ columns = COLUMNS, items = sessions, state = sessionSort, again = book.Refresh, beside = chosen ~= nil,
        row = function(e) return Line(e, e.key == chosen) end })
end

local function UsedUp(e)
    local rows = { { head = L("Used up"), cells = { { text = Money(e.cost), width = 90 } } } }
    local costs = {}
    for id, c in pairs(e.costs or {}) do costs[#costs + 1] = { id = id, n = c.n, spent = c.spent or 0 } end
    table.sort(costs, function(a, b) if a.spent ~= b.spent then return a.spent > b.spent end return a.id < b.id end)
    for _, c in ipairs(costs) do
        rows[#rows + 1] = { name = parts.Label(c.id), icon = parts.Icon(c.id),
            cells = { { text = tostring(c.n), width = 34 }, { text = Money(c.spent), width = 74, color = list.GREY } } }
    end
    rows[#rows + 1] = { name = L("Left over"), cells = { { text = Loss(e.value - e.cost), width = 90 } } }
    return rows
end

local function SessionPage(e)
    local lines = {
        { title = ZoneOf(e), sub = e.running and L("This session is still running") or e.date or "?", icon = parts.ZONE_ICON },
        { gap = 6 },
        { tiles = { { Money(e.perHour), "gold per hour" }, { Money(e.value), "value of the catches" },
            { (e.cost or 0) > 0 and Loss(e.value - e.cost) or Money(e.value), "left over" } } },
        { tiles = { { tostring(e.casts), "casts" }, { tostring(e.catches), "catches" }, { tostring(e.escapes or 0), "got away" } } },
        { tiles = { { e.seconds > 0 and ("%.0f"):format(e.catches / e.seconds * 3600) or "-", "catches per hour" },
            { fm.Duration(e.took), e.real and "total time" or "fishing" }, { e.walked and fm.Distance(e.walked) or "-", "distance covered" } } },
        { gap = 6 },
    }
    local most = parts.Most(e.items, 10, function() book.Go({ tab = "history", entry = e.key, view = "loot" }) end)
    lines[#lines + 1] = { pair = { most, (e.cost or 0) > 0 and UsedUp(e) or {} } }
    return lines
end

--------------------------------------------------------------------
-- Tournaments
--------------------------------------------------------------------

local GREEN_TEXT, GOLD_TEXT = "|cff33ff33", "|cffffd100"

local function WeekName(w) return fm.extra.Day(w.time or 0, "%a %d %b %Y") end

-- what came of a week: the win with its time, else how far the 40 fish got
local function Result(w)
    local ex = fm.extra
    local to40, toWin = ex.Spans(w)
    if w.won then return GREEN_TEXT .. (toWin and LF("Won in %s", fm.Duration(toWin)) or L("Won")) .. "|r" end
    local win = fm.extraWindow
    local sod = win and select(2, win.ServerNow())
    if sod and w.day == ex.Day(time()) and sod < win.END then -- today's event is still on: how far it is; not handed in by 4 pm means no win
        if w.at40 then return GOLD_TEXT .. (to40 and LF("40 fish in %s", fm.Duration(to40)) or L("40 fish")) .. "|r" end
        return LF("%d/%d fish", w.fish, ex.NEEDED)
    end
    return L("No win")
end

-- attended: a Speckled Tastyfish was caught that day (or the win was handed in); newest first
local function Weeks()
    local out = {}
    for _, w in ipairs(fm.extra.Weeks()) do
        if w.fish > 0 or w.won then out[#out + 1] = w end
    end
    return out
end

local function Span(i) return function(w) return (select(i, fm.extra.Spans(w))) end end
local function SpanText(i)
    return function(w)
        local seconds = (select(i, fm.extra.Spans(w)))
        return seconds and fm.Duration(seconds) or nil
    end
end
local WEEK_COLUMNS = {
    { name = "Day", get = function(w) return w.time or 0 end },
    { name = "Result", width = 170, get = function(w) return w.won and 1 or 0 end, text = Result },
    { name = "Tastyfish", width = 90, get = function(w) return w.fish end, text = function(w) return tostring(w.fish) end },
    { name = "to 40 fish", width = 100, get = Span(1), text = SpanText(1) },
    { name = "to the win", width = 100, get = Span(2), text = SpanText(2) },
}

local function WeekLine(w, on)
    return { id = w.day, name = WeekName(w), on = on, click = function() book.Go({ tab = "history", entry = w.day }) end }
end

local function WeekTable(weeks)
    if #weeks == 0 then
        return { { note = L("No STV Fishing Extravaganza fished yet. It starts every Sunday at 2 pm server time in Stranglethorn Vale.") } }
    end
    local wins, fastest, prizes = 0, nil, {}
    for _, w in ipairs(weeks) do
        local _, toWin = fm.extra.Spans(w)
        if w.won then wins = wins + 1 end
        if toWin and (not fastest or toWin < fastest) then fastest = toWin end
    end
    for i, r in ipairs(fm.extra.Rares()) do
        prizes[i] = { id = r.fish, reward = r.reward, name = parts.Label(r.fish), icon = parts.Icon(r.fish), got = r.caught > 0 or r.bag > 0 or r.done }
    end
    local lines = { { tiles = { { tostring(#weeks), "attended" }, { tostring(wins), "won" }, { fastest and fm.Duration(fastest) or "-", "fastest win" } } },
        { prizes = prizes } }
    for _, line in ipairs(list.Table({ columns = WEEK_COLUMNS, items = weeks, state = weekSort, again = book.Refresh, row = function(w) return WeekLine(w) end })) do
        lines[#lines + 1] = line
    end
    return lines
end

local function WeekPage(w)
    local ex = fm.extra
    local to40, toWin = ex.Spans(w)
    local lines = {
        { title = WeekName(w), sub = Result(w), icon = parts.Icon(ex.TASTY) }, { gap = 6 },
        { tiles = { { tostring(w.fish), "Tastyfish" }, { to40 and fm.Duration(to40) or "-", "to 40 fish" }, { toWin and fm.Duration(toWin) or "-", "to the win" } } },
        { gap = 6 },
    }
    local rares, rewards = { { head = L("Rare fish") } }, { { head = L("Reward") } }
    for _, r in ipairs(ex.RARE) do
        local n = w.rares[r.fish] or 0
        if n > 0 then
            local row = parts.Item(r.fish)
            row.cells = { { text = tostring(n), width = 40 } }
            rares[#rares + 1] = row
        end
    end
    local bought = {}
    for id, n in pairs(w.bought or {}) do bought[id] = n end -- what the coin of the win was spent on
    if (w.mace or 0) > 0 then bought[ex.MACE] = w.mace end
    for _, item in ipairs(parts.Sorted(bought)) do
        rewards[#rewards + 1] = { name = parts.Label(item.id), icon = parts.Icon(item.id), tip = { item = item.id }, cells = { { text = tostring(item.n), width = 40 } } }
    end
    if #rares == 1 then rares[2] = { note = L("None caught.") } end
    if #rewards == 1 then rewards[2] = { note = L("None recorded.") } end
    lines[#lines + 1] = { pair = { rares, rewards } }
    return lines
end

--------------------------------------------------------------------
-- The tab
--------------------------------------------------------------------

local function IsWeek(entry) return type(entry) == "string" and entry:find("^%d+%-%d+%-%d+$") ~= nil end

local function Page(route, query)
    if IsWeek(route.entry) then
        local weeks, chosen = Weeks(), nil
        for _, w in ipairs(weeks) do if w.day == route.entry then chosen = w end end
        local lines = list.Table({ columns = WEEK_COLUMNS, items = weeks, state = weekSort, again = book.Refresh, beside = true,
            row = function(w) return WeekLine(w, w == chosen) end })
        if chosen then return { title = WeekName(chosen), search = false, list = lines, detail = WeekPage(chosen) } end
    elseif route.entry then
        local sessions, chosen = Sessions(), nil
        for _, e in ipairs(sessions) do if e.key == route.entry then chosen = e end end
        if chosen then
            local view = route.view == "loot" and "loot" or "overview"
            return { title = ZoneOf(chosen) .. ", " .. (chosen.date or "?"), views = { { "overview", L("Overview") }, { "loot", L("Catches") } }, view = view,
                list = SessionTable(fm.Found(sessions, query, ZoneOf), chosen.key), detail = view == "loot" and parts.Loot(chosen.items) or SessionPage(chosen) }
        end
    end
    local sessions, weeks = Sessions(), Weeks()
    local view = (route.view == "events" or IsWeek(route.entry)) and "events" or "sessions"
    return { views = { { "sessions", L("Sessions") .. " " .. #sessions }, { "events", L("Tournaments") .. " " .. #weeks } }, view = view,
        search = view == "sessions" and "Search a zone" or false,
        full = view == "events" and WeekTable(weeks) or SessionTable(fm.Found(sessions, query, ZoneOf)) }
end

book.Add{ key = "history", name = "History", icon = ICON, order = 5, Page = Page,
    TableView = function(entry) return IsWeek(entry) and "events" or nil end }
