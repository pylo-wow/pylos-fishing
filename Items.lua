-- What comes out of containers (chests, crates, clams), recorded per session and for the account. Finding and opening
-- them is in Boxes.lua.
--
-- A container's loot window can be opened by the button, by a right click in the bags or by another
-- addon. Three signals identify the container: its bag slot stays locked while the window is open
-- (best), the click on our button or on a bag item (fallback), and the chat loot lines when a fast
-- looter takes the window before it can be read.

local _, fm = ...

local CLICK_MEMORY = 3     -- seconds a click on a container stays valid
local AFTER_OPEN = 1.5     -- seconds after an open in which loot windows still count as container loot
local CHAT_WAIT = 0.5      -- how long chat lines are collected after a click when no window came

-- clicks are a queue, not one value. Quick openings queue several (the addon itself and the
-- button both click), and each loot window answers the oldest one.
local clicks = {}  -- { { id, t, n }, ... }: containers just clicked (oldest first) and how many we had

-- The clicks that are still fresh.
local function Fresh()
    local now = GetTime()
    while clicks[1] and now - clicks[1].t > CLICK_MEMORY do table.remove(clicks, 1) end
    return clicks
end

-- Removes the oldest fresh click of container `id` (of any container when nil) and returns it.
local function TakeClick(id)
    Fresh()
    for i, c in ipairs(clicks) do
        if not id or c.id == id then return table.remove(clicks, i) end
    end
end
local awaitingChat -- { log, sess, t }: a window that listed nothing; chat lines fill it in
local window       -- the loot window handled since the last LOOT_CLOSED: { kind = "container" | "other", id, via, time, event, sig }
local chatLines    -- loot lines that arrived before any window, after a click

-- (exported as fm.Trace for Tally.lua's fishing windows)
-- What the open and loot events saw: time|clock|event|locked container|oldest click
-- container|its age|loot slots|IsFishingLoot|detail. Kept to find out why the contents of a container go missing.
local function Trace(event, detail)
    local list = fm.db and fm.db.openTrace
    if not list or not fm.Collecting() then return end
    local now = GetTime()
    list[#list + 1] = table.concat({ time and time() or "", ("%.1f"):format(now), event, fm.boxes.Open() or "",
        clicks[1] and clicks[1].id or "", clicks[1] and ("%.1f"):format(now - clicks[1].t) or "", GetNumLootItems and GetNumLootItems() or "",
        IsFishingLoot and tostring(IsFishingLoot()) or "", detail or "" }, "|")
    while #list > 300 do table.remove(list, 1) end
end
fm.Trace = Trace

-- True while a container's loot window is open or just was: its contents are no fishing catch.
function fm.ContainerLootNow()
    local now = GetTime()
    if (window and window.kind == "container" and now - window.time < 5) or fm.boxes.Open() or (fm.containerAt and now - fm.containerAt < AFTER_OPEN) then return true end
    -- clicked and nothing read yet; a window the game itself calls a fishing window still counts as a catch
    return #Fresh() > 0 and not (IsFishingLoot and IsFishingLoot())
end

local function Remember(id)
    local now = GetTime()
    local last = clicks[#clicks]
    -- the button and the bag hook both report one press: the same container within a frame is one click
    if last and last.id == id and now - last.t < 0.05 then return end
    clicks[#clicks + 1] = { id = id, t = now, n = fm.ItemCount(id) }
    while #clicks > 10 do table.remove(clicks, 1) end
    Trace("click", id)
end
fm.RememberContainer = Remember -- those that open by themselves too (Boxes.lua)

--------------------------------------------------------------------
-- Recording what came out
--------------------------------------------------------------------

-- Counts `opens` openings of container `cid`. Returns the account log of that container and the session table of what
-- came out of it. every opening counts in the session, whether the container was caught
-- in it or came from the bags (it came from fishing too).
local function CountOpen(cid, opens)
    opens = opens or 1
    local all = fm.db.boxContents
    local log = all[cid] or { opened = 0 }
    all[cid] = log
    log.opened = opens + (log.opened or 0)
    local s = fm.session
    if not s then return log, nil end
    s.opened = s.opened or {}
    s.openedN = s.openedN or {}
    s.opened[cid] = s.opened[cid] or {}
    s.openedN[cid] = (s.openedN[cid] or 0) + opens
    return log, s.opened[cid]
end

-- one line per opening with the character's level, only for later analysis
local MAX_OPEN_LOG = 3000
local function LogOpen(cid, items, opens)
    if not fm.Collecting() then return end
    local list = fm.db.openLog
    if not list then list = {}; fm.db.openLog = list end
    local parts = {}
    for _, item in ipairs(items) do parts[#parts + 1] = item.id .. ":" .. (item.qty or 1) end
    list[#list + 1] = ("%d|%d|%d|%d|%s"):format(time and time() or 0, cid, UnitLevel and UnitLevel("player") or 0,
        opens or 1, table.concat(parts, ","))
    while #list > MAX_OPEN_LOG do table.remove(list, 1) end
end

-- Tells the rest of the addon that a container gave `items` ({ { id, qty }, ... }).
local function Opened(cid, items, opens)
    if #items == 0 then return end
    -- hits: in how many openings each item came out, for the chance shown in the journal
    local all = fm.db.containerHits
    if not all then all = {}; fm.db.containerHits = all end
    local hits = all[cid] or { opens = 0 }
    all[cid] = hits
    hits.opens = hits.opens + (opens or 1)
    local seen = {}
    for _, item in ipairs(items) do
        if not seen[item.id] then seen[item.id] = true; hits[item.id] = (hits[item.id] or 0) + 1 end
    end
    LogOpen(cid, items, opens)
    fm.Fire("CONTAINER_OPENED", cid, items)
end

local function Add(log, sess, id, qty)
    qty = math.max(1, qty or 1)
    log[id] = (log[id] or 0) + qty
    if sess then sess[id] = (sess[id] or 0) + qty end
    -- the zone and the session also keep what came out, apart from the catches (not shown: the journal lists the
    -- containers, their value counts what was inside); a zone nobody has fished in has no record, so an opening in town
    -- counts for the session only
    local zone = fm.tally and fm.tally.Zone and fm.tally.Zone(true)
    if zone then zone.boxItems = zone.boxItems or {}; zone.boxItems[id] = (zone.boxItems[id] or 0) + qty end
    local s = fm.session
    if s then s.boxItems = s.boxItems or {}; s.boxItems[id] = (s.boxItems[id] or 0) + qty end
end

--------------------------------------------------------------------
-- The loot window
--------------------------------------------------------------------
-- One loot window is one opening. It is read at LOOT_READY: the slots are there before auto loot empties them, and
-- LOOT_OPENED does not come at all with auto loot on. The window names its own source: for loot out of a bag item the
-- source is the item's GUID ("Item-..."), and C_Item.GetItemIDByGUID turns it into the container's id. That is exact
-- however fast the openings follow each other and whoever opened the container (button, cast key, right click, a
-- macro, another addon). Only when the game names no source do the locked bag slot and then the queue of clicks
-- name the container (ForeverItemFinder and Profit read loot sources the same way).

function fm.LootWindowKind() return window and window.kind or nil end

-- "item", container id | "world" (creature, object, ...) | nil when the game names no readable source.
local function WindowSource()
    if not (GetLootSourceInfo and GetNumLootItems) then return nil end
    for slot = 1, GetNumLootItems() do
        local ok, guid = pcall(GetLootSourceInfo, slot)
        if ok and type(guid) == "string" and not fm.IsHidden(guid) then
            if guid:find("^Item%-") then
                local okId, id = pcall(C_Item and C_Item.GetItemIDByGUID or function() end, guid)
                return "item", (okId and type(id) == "number" and not fm.IsHidden(id)) and id or nil
            end
            return "world"
        end
    end
end

-- { { id, qty }, ... } of the item slots of the open window (coins have no item link).
local function WindowItems()
    local items = {}
    for slot = 1, GetNumLootItems and GetNumLootItems() or 0 do
        local link = GetLootSlotLink(slot)
        local id = type(link) == "string" and not fm.IsHidden(link) and fm.LinkID(link) or nil
        if id then items[#items + 1] = { id = id, qty = math.max(1, select(3, GetLootSlotInfo(slot)) or 1) } end
    end
    return items
end

-- true when the window lists coins (a money slot has no item link).
local function WindowHasMoney()
    if not (GetLootSlotType and Enum and Enum.LootSlotType and GetNumLootItems) then return false end
    for slot = 1, GetNumLootItems() do
        local ok, kind = pcall(GetLootSlotType, slot)
        if ok and kind == Enum.LootSlotType.Money then return true end
    end
    return false
end

-- The coins that came out of a container are counted from the money change while its window is open (and for a
-- moment after: the money event can come after the window closed). A money slot has no amount we could read
-- reliably, the change in GetMoney is exact.
local lastMoney, closedWindow
local function CountCopper(cid, copper)
    local log = fm.db.boxContents[cid]
    if not log then return end
    log.copper = (log.copper or 0) + copper
    local s = fm.session
    if s then
        s.openedCopper = s.openedCopper or {}
        s.openedCopper[cid] = (s.openedCopper[cid] or 0) + copper
    end
    Trace("money", cid .. " " .. copper)
end

fm.On("PLAYER_MONEY", function()
    local money = GetMoney and GetMoney()
    if type(money) ~= "number" or fm.IsHidden(money) then return end
    local delta = lastMoney and money - lastMoney or 0
    lastMoney = money
    if delta <= 0 then return end
    local target = window
    if not (target and target.kind == "container" and target.coin) then
        target = closedWindow and GetTime() - closedWindow.closed < 0.5 and closedWindow or nil
    end
    if target and target.kind == "container" and target.coin then CountCopper(target.id, delta) end
end)

local function OnLootWindow(event, isFromItem)
    local now = GetTime()
    local name = event == "LOOT_READY" and "ready" or "opened"
    local items = WindowItems()
    local ids = {}
    for _, item in ipairs(items) do ids[#ids + 1] = item.id .. "x" .. item.qty end
    local sig = (GetNumLootItems and GetNumLootItems() or 0) .. ":" .. table.concat(ids, ",")
    -- One window is open at a time and LOOT_CLOSED ends it (seen in every window of the trace). Forever sends
    -- LOOT_READY, LOOT_OPENED and LOOT_READY again for one window, 0.2 s apart (2026-12-12), and the later ones can list
    -- items the first did not have yet (an item not loaded gives no link at first). So anything before the close is
    -- the same window: no new opening, but items the window did not have are added.
    if window and now - window.time < 2 then
        Trace(name, "same window")
        if window.kind == "container" and window.got and #items > 0 then
            local want, log, sess = {}, fm.db.boxContents[window.id], fm.session and fm.session.opened and fm.session.opened[window.id]
            for _, item in ipairs(items) do want[item.id] = (want[item.id] or 0) + item.qty end
            local more = {}
            for id, qty in pairs(want) do
                local extra = qty - (window.got[id] or 0)
                if extra > 0 and log then
                    Add(log, sess, id, extra)
                    local hits = not window.empty and fm.db.containerHits and fm.db.containerHits[window.id]
                    if hits and not window.got[id] then hits[id] = (hits[id] or 0) + 1 end
                    window.got[id] = qty
                    more[#more + 1] = { id = id, qty = extra }
                end
            end
            if #more > 0 then
                awaitingChat = nil
                Trace(name, "items added to the window")
                -- the first report was empty, so this is the opening's first loot
                if window.empty then window.empty = nil; Opened(window.id, more, 1) end
            end
        end
        return
    end
    local kind, id = WindowSource()
    local via
    if kind == "item" and id then
        via = "source"
    elseif kind == "world" or (IsFishingLoot and IsFishingLoot()) then
        window = { kind = "other", time = now, event = event, sig = sig }
        Trace(name, "not a container"); return
    else
        -- the game names no source: the locked bag slot, then the oldest click
        id = fm.boxes.Open()
        via = id and "locked" or nil
        if not id then
            local c = Fresh()[1]
            if c then id, via = c.id, "click" end
        end
        if not id then
            window = { kind = "other", time = now, event = event, sig = sig }
            Trace(name, (isFromItem and "from an item, container unknown" or "no container") .. " src=" .. tostring(kind)); return
        end
    end
    window = { kind = "container", id = id, via = via, time = now, event = event, sig = sig, coin = WindowHasMoney() }
    -- lastMoney is not reset here: the coins of the window before can arrive after this one began (quick openings),
    -- and a reset would swallow them.
    if GetMoney and not lastMoney then lastMoney = GetMoney() end
    TakeClick(id) -- the click this window answers
    fm.containerAt = now
    Trace(name, "container " .. id .. " via " .. via .. " src=" .. tostring(kind) .. (window.coin and " coin" or " no coin"))
    if #items == 0 then
        -- nothing listed (a fast-loot addon took it): the chat lines fill the container in
        local log, sess = CountOpen(id, 1)
        window.got, window.empty = {}, true
        awaitingChat = { cid = id, log = log, sess = sess, t = now, items = {} }
        return
    end
    awaitingChat = nil
    local log, sess = CountOpen(id, 1)
    window.got = {}
    for _, item in ipairs(items) do
        Add(log, sess, item.id, item.qty)
        window.got[item.id] = (window.got[item.id] or 0) + item.qty
    end
    Opened(id, items, 1)
end

fm.On("LOOT_READY", function() OnLootWindow("LOOT_READY") end)
fm.On("LOOT_OPENED", function(_, isFromItem) OnLootWindow("LOOT_OPENED", isFromItem) end)

--------------------------------------------------------------------
-- Fallback: the chat lines (when no window is ever read)
--------------------------------------------------------------------

-- Chat lines gathered after a click, when no window came.
local function FlushChatLines()
    local lines = chatLines
    chatLines = nil
    if not lines then return end
    -- a window came after the first line: it counted this loot already
    if fm.containerAt and fm.containerAt >= lines.t0 then Trace("flush", "a window came"); return end
    local pending = Fresh()
    if #pending == 0 then return end
    local cid, before = pending[1].id, pending[1].n
    for _, c in ipairs(pending) do
        if c.id ~= cid then Trace("flush", "clicks of different containers, not attributed"); clicks = {}; return end
    end
    Trace("flush", ("%d lines, count %s, before %s"):format(#lines, tostring(fm.ItemCount(cid)), tostring(before)))
    -- the bags say how many openings the lines hold; none means it did not open (bags full, combat): other loot
    local opens = before and (before - fm.ItemCount(cid)) or 1
    if before and opens <= 0 then return end
    opens = math.max(1, math.min(opens, #pending))
    for _ = 1, opens do TakeClick(cid) end
    fm.containerAt = GetTime()
    local log, sess = CountOpen(cid, opens)
    for _, line in ipairs(lines) do Add(log, sess, line.id, line.qty) end
    Opened(cid, lines, opens)
end

fm.On("CHAT_MSG_LOOT", function(msg)
    if type(msg) ~= "string" or fm.IsHidden(msg) then return end
    local now = GetTime()
    local filling = awaitingChat and now - awaitingChat.t < AFTER_OPEN
    if not filling then
        if #Fresh() == 0 then return end
        -- a window just recorded this loot itself
        if fm.containerAt and now - fm.containerAt < AFTER_OPEN then return end
    end
    local id, qty = fm.tally.ReadChat(msg)
    if not id then return end
    Trace("chat", ("%d x%s %s"):format(id, tostring(qty), filling and "filling" or "after click"))
    if filling then
        local current = awaitingChat
        Add(current.log, current.sess, id, tonumber(qty))
        current.items[#current.items + 1] = { id = id, qty = tonumber(qty) or 1 }
        -- a later report of the same window must not count these again
        if window and window.id == current.cid and window.got then
            window.got[id], window.empty = (window.got[id] or 0) + (tonumber(qty) or 1), nil
        end
        if not current.announced then -- the lines of one window come together: announce them once
            current.announced = true
            -- until the lines are no longer taken (a slow line at 1.2 s must be in the report too)
            C_Timer.After(math.max(0.05, current.t + AFTER_OPEN - now), function() Opened(current.cid, current.items, 1) end)
        end
    else
        if not chatLines then chatLines = { t0 = now }; C_Timer.After(CHAT_WAIT, FlushChatLines) end
        chatLines[#chatLines + 1] = { id = id, qty = tonumber(qty) or 1 }
    end
end)

fm.Listen("CATCH", function(caught)
    local ids = {}
    for _, drop in ipairs(caught or {}) do ids[#ids + 1] = drop.id .. ":" .. drop.qty end
    Trace("catch", table.concat(ids, ","))
end)

fm.On("LOOT_CLOSED", function()
    Trace("closed")
    if window then window.closed = GetTime(); closedWindow = window end
    window = nil
end)
