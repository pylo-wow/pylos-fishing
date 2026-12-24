-- BookHistory.lua: the tab "History" of the journal: every finished session (Journal.lua keeps them) and the weeks of the
-- Stranglethorn Fishing Extravaganza (Extravaganza.lua). A session's entry is its key, a week's its day;
-- what is open has its details in a box under the table.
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

-- the time at pools as a bar, gold on blue, with its share
local BAR = 40
local function Piece(wide, color) return wide > 0 and ("|TInterface/Buttons/WHITE8X8:8:%d:0:0:8:8:0:8:0:8:%s|t"):format(wide, color) or "" end
local function PoolShare(e) return (fm.SessionPools(e)) end
local function PoolText(e)
    local share = fm.SessionPools(e)
    if not share then return nil end
    local wide = math.floor(BAR * share + 0.5)
    return Piece(wide, "224:176:48") .. Piece(BAR - wide, "47:111:148") .. (" %.0f%%"):format(share * 100)
end
local function PoolTip(e)
    local share, pool, open = fm.SessionPools(e)
    return share and { title = ZoneOf(e), LF("%d from a pool", pool), LF("%d from open water", open) } or nil
end

-- What it brought at pools and in open water, each beside what is usual in the zone; nil before their time was counted.
local function Split(e)
    if e.contest or (e.poolSecs or 0) + (e.openSecs or 0) <= 0 then return {} end
    local pool, open = fm.SessionSplit(e)
    local usualOpen, usualPool = fm.rates.Zone(tonumber(e.mapID))
    local lines = { { head = L("This session"), cells = { { text = L("Time"), width = 56 }, { text = L("Catches"), width = 50 }, { text = L("Gold/h"), width = 64 }, { text = L("usual here"), width = 74 } } } }
    for _, side in ipairs({ { "Pools", pool, usualPool }, { "Open water", open, usualOpen } }) do
        local own, usual = side[2], side[3]
        if own.secs > 0 then
            lines[#lines + 1] = { name = L(side[1]), cells = { { text = fm.Duration(own.secs), width = 56 }, { text = tostring(own.n), width = 50 },
                { text = own.perHour and Money(own.perHour) or "-", width = 64 }, { text = usual and usual.perHour and Money(usual.perHour) or "-", width = 74, color = list.GREY } } }
        end
    end
    return lines
end

local COLUMNS = {
    { name = "Date", width = 92, left = true, get = function(e) return e.at end, text = function(e) return e.date or "?" end, color = list.GREY },
    { name = "Zone", get = ZoneOf },
    { name = "Duration", width = 72, get = function(e) return e.took end, text = function(e) return fm.Duration(e.took) end },
    { name = "Distance", width = 66, get = function(e) return e.walked end, text = function(e) return e.walked and fm.Distance(e.walked) end },
    { name = "Value", width = 84, get = function(e) return e.value end, text = function(e) return Money(e.value) end },
    { name = "Gold/h", width = 84, get = function(e) return e.perHour end, text = function(e) return Money(e.perHour) end },
    { name = "On pools", width = 86, get = PoolShare, text = PoolText },
    { name = "Catches", width = 60, get = function(e) return e.catches end, text = function(e) return tostring(e.catches) end },
    { name = "Used up", width = 80, get = function(e) return (e.cost or 0) > 0 and e.cost or nil end,
        text = function(e) return (e.cost or 0) > 0 and Money(e.cost) or nil end },
}
local sessionSort, weekSort = { by = 1 }, { by = 1 }

-- The choice over the table: what is ticked holds together; pools and open water rule each other out.
local LONG = 20 * 60
local FILTERS = {
    { key = "long", name = "Over 20 minutes", fits = function(e) return e.took > LONG end },
    { key = "pools", name = "Mainly pools", other = "open", fits = function(e) local share = PoolShare(e); return share and share >= 0.5 end },
    { key = "open", name = "Mainly open water", other = "pools", fits = function(e) local share = PoolShare(e); return share and share < 0.5 end },
}
local ticked = {}
local function Filtered(sessions)
    local out = {}
    for _, e in ipairs(sessions) do
        local fits = true
        for _, f in ipairs(FILTERS) do if ticked[f.key] and not f.fits(e) then fits = false end end
        if fits then out[#out + 1] = e end
    end
    return out
end
local function Choice()
    local names, items = {}, {}
    for i, f in ipairs(FILTERS) do
        items[i] = { key = f.key, name = L(f.name), other = f.other }
        if ticked[f.key] then names[#names + 1] = L(f.name) end
    end
    return { text = names[1] and table.concat(names, ", ") or L("All sessions"), menu = function()
        return items, ticked, function(item)
            ticked[item.key] = not ticked[item.key] or nil
            if item.other then ticked[item.other] = nil end
            book.Refresh()
        end
    end }
end

local function SessionTable(sessions, chosen, all)
    if all == 0 then return { { note = L("No session yet. Every session with a cast is kept here.") } } end
    if #sessions == 0 then
        return { { note = L("No session fits.") }, (ticked.pools or ticked.open) and { note = L("Where the fish came from is not known for every older session.") } or nil }
    end
    return list.Table({ columns = COLUMNS, items = sessions, state = sessionSort, again = book.Refresh, row = function(e)
        return { id = e.key, name = ZoneOf(e), color = e.running and list.GREEN or nil, on = e.key == chosen, tip = PoolTip(e), click = function() book.Toggle(e.key) end }
    end })
end

local function Title(e) return ZoneOf(e) .. ", " .. (e.date or "?") end

-- the empty map of its zone with the places you fished at; nil: the zone is not known
local function PlacesMap(e)
    local id = tonumber(e.mapID)
    return id and { id = id, places = e.places or {}, session = e.key } or nil
end

-- the same large (book.OpenMap)
local function Map(over)
    for _, e in ipairs(Sessions()) do
        if e.key == over.session then return { title = Title(e), map = PlacesMap(e) } end
    end
end

-- What was caught and used up; at the right what the table does not say, and where you fished.
local function SessionBox(e)
    local items = {}
    for id, n in pairs(e.items) do items[id] = n end
    for id in pairs(e.opened or {}) do items[id] = items[id] or 0 end -- from the bags, or caught in the zone before
    local lines, costs, spent = Split(e), {}, e.cost or 0
    for _, line in ipairs(parts.Loot(items, true, e.opened)) do lines[#lines + 1] = line end
    for id, c in pairs(e.costs or {}) do costs[#costs + 1] = { id = id, n = c.n, spent = c.spent or 0 } end
    table.sort(costs, function(a, b) if a.spent ~= b.spent then return a.spent > b.spent end return a.id < b.id end)
    if spent > 0 then lines[#lines + 1] = { head = L("Used up"), cells = { { text = Money(spent), width = 76 } } } end
    for _, c in ipairs(spent > 0 and costs or {}) do
        lines[#lines + 1] = { name = parts.Label(c.id), icon = parts.Icon(c.id),
            cells = { { text = tostring(c.n), width = 44 }, { text = "", width = 44 }, { text = Money(c.spent), width = 76 } } }
    end
    local tiles = { { Loss(e.value - spent), "left over" }, { tostring(e.escapes or 0), "got away" },
        { e.seconds > 0 and ("%.0f"):format(e.catches / e.seconds * 3600) or "-", "catches per hour" } }
    local sides, width = parts.Sides(book.BOX, lines, tiles, PlacesMap(e))
    return { panel = sides, left = width }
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

local function WeekTable(weeks, chosen)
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
    for _, line in ipairs(list.Table({ columns = WEEK_COLUMNS, items = weeks, state = weekSort, again = book.Refresh, row = function(w)
        return { id = w.day, name = WeekName(w), on = w.day == chosen, click = function() book.Toggle(w.day) end }
    end })) do
        lines[#lines + 1] = line
    end
    return lines
end

local function WeekBox(w)
    local ex = fm.extra
    local to40, toWin = ex.Spans(w)
    local lines, rewards = { { head = L("Rare fish") } }, { { head = L("Reward") } }
    for _, r in ipairs(ex.RARE) do
        local n = w.rares[r.fish] or 0
        if n > 0 then
            local row = parts.Item(r.fish)
            row.cells = { { text = tostring(n), width = 40 } }
            lines[#lines + 1] = row
        end
    end
    local bought = {}
    for id, n in pairs(w.bought or {}) do bought[id] = n end -- what the coin of the win was spent on
    if (w.mace or 0) > 0 then bought[ex.MACE] = w.mace end
    for _, item in ipairs(parts.Sorted(bought)) do
        rewards[#rewards + 1] = { name = parts.Label(item.id), icon = parts.Icon(item.id), tip = { item = item.id }, cells = { { text = tostring(item.n), width = 40 } } }
    end
    if #lines == 1 then lines[2] = { note = L("None caught.") } end
    if #rewards == 1 then rewards[2] = { note = L("None recorded.") } end
    for _, line in ipairs(rewards) do lines[#lines + 1] = line end
    local tiles = { { tostring(w.fish), "Tastyfish" }, { to40 and fm.Duration(to40) or "-", "to 40 fish" }, { toWin and fm.Duration(toWin) or "-", "to the win" } }
    local sides, width = parts.Sides(book.BOX, lines, tiles, ex.MAP, ex.TASTY)
    return { panel = sides, left = width }
end

--------------------------------------------------------------------
-- The tab
--------------------------------------------------------------------

local function Page(route, query)
    local sessions, weeks = Sessions(), Weeks()
    local events = route.view == "events"
    local page = { views = { { "sessions", L("Sessions") .. " " .. #sessions }, { "events", L("Tournaments") .. " " .. #weeks } }, view = events and "events" or "sessions",
        search = not events and "Search a zone", choose = not events and #sessions > 0 and Choice() or nil,
        full = events and WeekTable(weeks, route.entry) or SessionTable(Filtered(fm.Found(sessions, query, ZoneOf)), route.entry, #sessions) }
    if events then
        for _, w in ipairs(weeks) do if w.day == route.entry then page.title, page.box = WeekName(w), WeekBox(w) end end
    else
        for _, e in ipairs(sessions) do if e.key == route.entry then page.title, page.box = Title(e), SessionBox(e) end end
    end
    return page
end

book.Add{ key = "history", name = "History", icon = ICON, order = 5, Page = Page, Map = Map }
