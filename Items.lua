-- What comes out of containers (chests, crates, clams), per session and for the account; finding and opening them: Boxes.lua.

local _, fm = ...

local CLICK_MEMORY = 3     -- seconds a click on a container stays valid
local AFTER_OPEN = 1.5     -- seconds after an open in which loot windows still count as container loot
local CHAT_WAIT = 0.5      -- how long chat lines are collected after a click when no window came

-- a queue: quick openings click several times, each loot window answers the oldest one
local clicks = {}  -- { { id, t, n }, ... }: containers just clicked (oldest first) and how many we had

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
local window       -- the loot window handled since the last LOOT_CLOSED: { kind = "container" | "other", id, time, coin, got, empty }
local chatLines    -- loot lines that arrived before any window, after a click

-- Is a container's loot window open, or was it just now? Its contents are no fishing catch.
function fm.ContainerLootNow()
    local now = GetTime()
    if (window and window.kind == "container" and now - window.time < 5) or fm.boxes.Open() or (fm.containerAt and now - fm.containerAt < AFTER_OPEN) then return true end
    -- a window the game itself calls a fishing window still counts as a catch
    return #Fresh() > 0 and not (IsFishingLoot and IsFishingLoot())
end

local function Remember(id)
    local now = GetTime()
    local last = clicks[#clicks]
    -- the button and the bag hook both report one press: the same container within a frame is one click
    if last and last.id == id and now - last.t < 0.05 then return end
    clicks[#clicks + 1] = { id = id, t = now, n = fm.ItemCount(id) }
    while #clicks > 10 do table.remove(clicks, 1) end
end
fm.RememberContainer = Remember -- those that open by themselves too (Boxes.lua)

---------------- Recording what came out

-- hits: in how many openings each item came out, for the chance shown in the journal
local function Hits(cid)
    local all = fm.db.containerHits
    if not all then all = {}; fm.db.containerHits = all end
    all[cid] = all[cid] or { opens = 0 }
    return all[cid]
end

-- Returns the account log of the container and the session's table of what came out of it. Those out of the bags count too: they were fished.
local function CountOpen(cid, opens)
    opens = opens or 1
    local all = fm.db.boxContents
    local log = all[cid] or { opened = 0 }
    all[cid] = log
    log.opened = opens + (log.opened or 0)
    local hits = Hits(cid) -- here and not in Opened: an opening with nothing but coins counts too
    hits.opens = hits.opens + opens
    local s = fm.session
    if not s then return log, nil end
    s.opened = s.opened or {}
    s.openedN = s.openedN or {}
    s.opened[cid] = s.opened[cid] or {}
    s.openedN[cid] = (s.openedN[cid] or 0) + opens
    return log, s.opened[cid]
end

-- items = { { id, qty }, ... }; opening: its loot window, nil without one. The coins of the same window come on their own (CountCopper).
local function Opened(cid, items, opening)
    if #items == 0 then return end
    local hits, seen = Hits(cid), {}
    for _, item in ipairs(items) do
        if not seen[item.id] then seen[item.id] = true; hits[item.id] = (hits[item.id] or 0) + 1 end
    end
    fm.Fire("CONTAINER_OPENED", cid, items, opening)
end

local function Add(log, sess, id, qty)
    qty = math.max(1, qty or 1)
    log[id] = (log[id] or 0) + qty
    if sess then sess[id] = (sess[id] or 0) + qty end
end

---------------- The loot window

-- Read at LOOT_READY: auto loot has not emptied it yet, and LOOT_OPENED does not come with it. The source of its loot is the GUID of the
-- container, whoever opened it. Only without one do the locked bag slot and then the queue of clicks name it.

function fm.LootWindowKind() return window and window.kind or nil end

-- "item", container id | "world" (creature, object, ...) | nil: the game names no readable source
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

-- { { id, qty }, ... }; coins have no item link
local function WindowItems()
    local items = {}
    for slot = 1, GetNumLootItems and GetNumLootItems() or 0 do
        local link = GetLootSlotLink(slot)
        local id = type(link) == "string" and not fm.IsHidden(link) and fm.LinkID(link) or nil
        if id then items[#items + 1] = { id = id, qty = math.max(1, select(3, GetLootSlotInfo(slot)) or 1) } end
    end
    return items
end

local function WindowHasMoney()
    if not (GetLootSlotType and Enum and Enum.LootSlotType and GetNumLootItems) then return false end
    for slot = 1, GetNumLootItems() do
        local ok, kind = pcall(GetLootSlotType, slot)
        if ok and kind == Enum.LootSlotType.Money then return true end
    end
    return false
end

-- A money slot has no amount that can be read reliably: coins are the change of GetMoney while the window is open and just after.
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
    if target and target.kind == "container" and target.coin then
        CountCopper(target.id, delta)
        fm.Fire("CONTAINER_COINS", target.id, delta, target)
    end
end)

local function OnLootWindow()
    local now = GetTime()
    local items = WindowItems()
    -- LOOT_READY, LOOT_OPENED and LOOT_READY again come for one window, 0.2 s apart, and the later ones can list items not loaded at
    -- first: before LOOT_CLOSED it is the same opening, only new items are added.
    if window and now - window.time < 2 then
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
                -- the first report was empty, so this is the opening's first loot
                if window.empty then window.empty = nil; Opened(window.id, more, window) end
            end
        end
        return
    end
    local kind, id = WindowSource()
    if not id and kind ~= "world" and not (IsFishingLoot and IsFishingLoot()) then
        id = fm.boxes.Open() or Fresh()[1] and Fresh()[1].id -- the game names no source: the locked bag slot, then the oldest click
    end
    if not id then window = { kind = "other", time = now }; return end
    window = { kind = "container", id = id, time = now, coin = WindowHasMoney() }
    -- lastMoney stays: the coins of the window before can arrive after this one began
    if GetMoney and not lastMoney then lastMoney = GetMoney() end
    TakeClick(id) -- the click this window answers
    fm.containerAt = now
    if #items == 0 then
        -- nothing listed (a fast-loot addon took it): the chat lines fill the container in
        local log, sess = CountOpen(id, 1)
        window.got, window.empty = {}, true
        awaitingChat = { cid = id, log = log, sess = sess, t = now, items = {}, opening = window }
        return
    end
    awaitingChat = nil
    local log, sess = CountOpen(id, 1)
    window.got = {}
    for _, item in ipairs(items) do
        Add(log, sess, item.id, item.qty)
        window.got[item.id] = (window.got[item.id] or 0) + item.qty
    end
    Opened(id, items, window)
end

fm.On("LOOT_READY", OnLootWindow)
fm.On("LOOT_OPENED", OnLootWindow)

---------------- Fallback: the chat lines (when no window is ever read)

local function FlushChatLines()
    local lines = chatLines
    chatLines = nil
    if not lines then return end
    -- a window came after the first line: it counted this loot already
    if fm.containerAt and fm.containerAt >= lines.t0 then return end
    local pending = Fresh()
    if #pending == 0 then return end
    local cid, before = pending[1].id, pending[1].n
    for _, c in ipairs(pending) do
        if c.id ~= cid then clicks = {}; return end -- of different containers: not attributed
    end
    -- as many openings as are gone from the bags; none: it did not open, other loot
    local opens = before and (before - fm.ItemCount(cid)) or 1
    if before and opens <= 0 then return end
    opens = math.max(1, math.min(opens, #pending))
    for _ = 1, opens do TakeClick(cid) end
    fm.containerAt = GetTime()
    local log, sess = CountOpen(cid, opens)
    for _, line in ipairs(lines) do Add(log, sess, line.id, line.qty) end
    Opened(cid, lines)
end

fm.On("CHAT_MSG_LOOT", function(msg)
    if type(msg) ~= "string" or fm.IsHidden(msg) then return end
    local now = GetTime()
    local filling = awaitingChat and now - awaitingChat.t < AFTER_OPEN
    if not filling then
        if #Fresh() == 0 then return end
        if fm.containerAt and now - fm.containerAt < AFTER_OPEN then return end
    end
    local id, qty = fm.tally.ReadChat(msg)
    if not id then return end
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
            -- a slow line comes after 1.2 s
            C_Timer.After(math.max(0.05, current.t + AFTER_OPEN - now), function() Opened(current.cid, current.items, current.opening) end)
        end
    else
        if not chatLines then chatLines = { t0 = now }; C_Timer.After(CHAT_WAIT, FlushChatLines) end
        chatLines[#chatLines + 1] = { id = id, qty = tonumber(qty) or 1 }
    end
end)

fm.On("LOOT_CLOSED", function()
    if window then window.closed = GetTime(); closedWindow = window end
    window = nil
end)
