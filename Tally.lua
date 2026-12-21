local _, fm = ...

local tally = {}
fm.tally = tally

local castStart  -- time of the last player channel start
local stopTime   -- time the line stopped, nil after a new cast or a mob
local lastCatch  -- time of the last recorded catch
local window     -- the last recorded loot window
local chatLines  -- loot lines being collected for a catch the window did not show
local chatStop   -- the stop those lines belong to (a quick recast clears stopTime)
local castSession -- the session the running cast was counted in (the mode may go off before the fish lands)

---------------------------------------------------------------- counting

function tally.Zone(readOnly)
    local mapID, name = fm.Whereabouts()
    local key = tostring(mapID or name)
    local all = fm.db.zoneStats
    if not all and not readOnly then
        all = {}
        fm.db.zoneStats = all
    end
    local record = all and all[key]
    if not record and not readOnly then
        record = { name = name, mapID = mapID, casts = 0, catches = 0, escapes = 0, junk = 0, items = {} }
        all[key] = record
    elseif record and not readOnly then
        record.name = name
    end
    return record, mapID, name
end

local function bump(target, field)
    target[field] = (target[field] or 0) + 1
end

local function count(field)
    local record = tally.Zone()
    bump(record, field)
    local session = fm.RunningSession() -- nil while paused
    if session then bump(session, field) end
end

local function addItems(target, items)
    target.items = target.items or {}
    for _, item in ipairs(items) do
        target.items[item.id] = (target.items[item.id] or 0) + item.qty
    end
end

local function recordCatch(items)
    if #items == 0 then return end
    local record = tally.Zone()
    local session = fm.RunningSession()
    if not session and castStart and GetTime() - castStart < 60 then session = castSession end
    local firstOfZone = (record.catches or 0) == 0
    for _, item in ipairs(items) do
        item.isNew = not firstOfZone and (record.items[item.id] or 0) == 0
    end
    bump(record, "catches")
    if session then bump(session, "catches") end
    addItems(record, items)
    if session then addItems(session, items) end
    for _, item in ipairs(items) do
        local quality = fm.ItemQuality(item.id)
        if not fm.IsHidden(quality) and quality == 0 then
            bump(record, "junk")
            if session then bump(session, "junk") end
            break
        end
    end
    lastCatch = GetTime()
    fm.Fire("CATCH", items, record, session)
    return record, session
end

local function addMore(items, record, session)
    addItems(record, items)
    if session then addItems(session, items) end
    fm.Fire("CATCH_MORE", items, record, session)
end

---------------------------------------------------------------- is it fishing?

local function gameSaysFishing()
    if not IsFishingLoot then return false end
    local ok, result = pcall(IsFishingLoot)
    return ok and result and true or false
end

function tally.IsFishingLoot()
    if gameSaysFishing() then return true end
    local now = GetTime()
    if stopTime and now - stopTime < 3 then return true end
    return castStart ~= nil and now - castStart < 30 and fm.line.IsOut() and true or false
end

fm.On("UNIT_SPELLCAST_CHANNEL_START", function(unit)
    if fm.IsHidden(unit) or unit ~= "player" then return end
    if not fm.line.IsOut() then castStart = nil return end -- another channel: its end says nothing about fish
    castStart, stopTime = GetTime(), nil
    count("casts")
    if fm.NoteBiteCast then fm.NoteBiteCast() end
    castSession = fm.RunningSession()
end)

fm.On("UNIT_SPELLCAST_CHANNEL_STOP", function(unit)
    if fm.IsHidden(unit) or unit ~= "player" then return end
    local now = GetTime()
    if castStart and now - castStart <= 35 then stopTime = now end
end)

---------------------------------------------------------------- loot window

local function readSlots()
    local ok, total = pcall(GetNumLootItems)
    if not ok or type(total) ~= "number" then total = 0 end
    local items, byID, read = {}, {}, 0
    for slot = 1, total do
        local link = GetLootSlotLink and GetLootSlotLink(slot)
        local id = fm.LinkID(link)
        if id then
            read = read + 1
            local amount = select(3, GetLootSlotInfo(slot))
            if type(amount) ~= "number" or fm.IsHidden(amount) or amount < 1 then amount = 1 end
            if byID[id] then
                byID[id].qty = byID[id].qty + amount
            else
                byID[id] = { id = id, qty = amount, link = link }
                items[#items + 1] = byID[id]
            end
        end
    end
    return items, total, read
end

local function lootSource()
    if not GetLootSourceInfo then return nil end
    local ok, source = pcall(GetLootSourceInfo, 1)
    if ok and type(source) == "string" and not fm.IsHidden(source) then return source end
end

-- the game's own auto loot turns round when a controller's shoulder button acts as Shift
local function autoLootSlots(total, gameLoots)
    if not (fm.mode.on and fm.db.quickLoot and tally.IsFishingLoot()) or gameLoots then return end
    for slot = total, 1, -1 do pcall(LootSlot, slot) end
end

local function onLootWindow(event, byGame)
    if fm.LootWindowKind() == "container" then return end
    local source = lootSource()
    if source and source:find("^Creature%-") then
        stopTime = nil -- a mob broke the cast: its chat lines are no catch
        return
    end
    if not tally.IsFishingLoot() then return end
    if not gameSaysFishing() and fm.ContainerLootNow() then return end
    -- a herb, an ore or a chest right after a lost fish is no catch: only the bobber (or no source) may follow the cast
    if source and not gameSaysFishing() and source:find("^GameObject%-") and not source:find("%-" .. ((fm.data and fm.data.BOBBER_ENTRY) or "35591") .. "%-") then return end

    local now = GetTime()
    local items, total, read = readSlots()
    local same = window ~= nil and not window.closed and now - window.time < 2
    fm.Trace("fish window", event .. " slots=" .. total .. " read=" .. read .. " same=" .. tostring(same))

    if same then
        local more = {}
        for _, item in ipairs(items) do
            local extra = item.qty - (window.counted[item.id] or 0)
            if extra > 0 then
                more[#more + 1] = { id = item.id, qty = extra, link = item.link }
                window.counted[item.id] = item.qty
            end
        end
        if #more > 0 then addMore(more, window.record, window.session) end
    elseif #items > 0 and not (lastCatch and now - lastCatch < 1) then
        local record, session = recordCatch(items)
        local counted = {}
        for _, item in ipairs(items) do counted[item.id] = item.qty end
        window = { time = now, closed = false, counted = counted, chat = {}, record = record, session = session }
        if source then fm.NoteLootSource(source) end
    end
    autoLootSlots(total, not fm.IsHidden(byGame) and byGame == true)
end

fm.On("LOOT_READY", function(byGame) onLootWindow("LOOT_READY", byGame) end)
fm.On("LOOT_OPENED", function(byGame) onLootWindow("LOOT_OPENED", byGame) end)
fm.On("LOOT_CLOSED", function()
    if window then window.closed = true end
end)

---------------------------------------------------------------- chat lines

local patterns

local function escape(text)
    return (text:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"))
end

function tally.ChatPatterns()
    if patterns then return patterns end
    patterns = {}
    -- the ones with an amount first: the plain ones would swallow the "x2"
    for _, name in ipairs({ "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF_MULTIPLE", "LOOT_ITEM_SELF", "LOOT_ITEM_PUSHED_SELF" }) do
        local format = _G[name]
        if type(format) == "string" then
            local pattern = escape(format):gsub("%%%%s", "(.+)"):gsub("%%%%d", "(%%d+)")
            patterns[#patterns + 1] = "^" .. pattern .. "$"
        end
    end
    return patterns
end

function tally.ReadChat(text)
    if type(text) ~= "string" or fm.IsHidden(text) then return nil end
    for _, pattern in ipairs(tally.ChatPatterns()) do
        local link, amount = text:match(pattern)
        local id = fm.LinkID(link)
        if id then return id, tonumber(amount) or 1, link end
    end
end

local function flushChat()
    local lines = chatLines
    chatLines = nil
    -- a window recorded the catch meanwhile
    local stop = chatStop
    if not stop or (lastCatch and lastCatch >= stop) then return end
    local items, byID = {}, {}
    for _, line in ipairs(lines) do
        if byID[line.id] then
            byID[line.id].qty = byID[line.id].qty + line.qty
        else
            byID[line.id] = line
            items[#items + 1] = line
        end
    end
    recordCatch(items)
end

fm.On("CHAT_MSG_LOOT", function(text)
    if not stopTime or GetTime() - stopTime >= 4 or fm.ContainerLootNow() then return end
    if MerchantFrame and MerchantFrame:IsShown() then return end -- a purchase is no catch
    local id, amount, link = tally.ReadChat(text)
    if not id then return end
    local now = GetTime()
    if window and now - window.time < 3 and window.time >= stopTime - 1 then -- (an older window is a former catch)
        window.chat[id] = (window.chat[id] or 0) + amount
        local extra = window.chat[id] - (window.counted[id] or 0)
        if extra > 0 then
            window.counted[id] = window.chat[id]
            addMore({ { id = id, qty = extra, link = link } }, window.record, window.session)
        end
    elseif not lastCatch or lastCatch < stopTime then
        if not chatLines then
            chatLines, chatStop = {}, stopTime
            C_Timer.After(0.4, flushChat)
        end
        chatLines[#chatLines + 1] = { id = id, qty = amount, link = link }
    end
end)

---------------------------------------------------------------- escapes

local textKinds = {} -- game text -> "escape" / "early"

fm.OnLogin(function()
    local data = fm.data or {}
    for kind, names in pairs({ escape = data.ESCAPE_NAMES, early = data.EARLY_NAMES }) do
        for name in pairs(names) do
            if type(_G[name]) == "string" then textKinds[_G[name]] = kind end
        end
    end
end)

local function messageKind(code, text)
    local data = fm.data or {}
    if code ~= nil and not fm.IsHidden(code) and GetGameMessageInfo then
        local ok, name = pcall(GetGameMessageInfo, code)
        if ok and type(name) == "string" and not fm.IsHidden(name) then
            if data.ESCAPE_NAMES and data.ESCAPE_NAMES[name] then return "escape" end
            if data.EARLY_NAMES and data.EARLY_NAMES[name] then return "early" end
        end
    end
    if type(text) == "string" and not fm.IsHidden(text) then return textKinds[text] end
end

local function onMessage(first, second)
    local code, text = first, second
    if not fm.IsHidden(second) and second == nil then code, text = nil, first end -- older clients send the text only
    local kind = messageKind(code, text)
    if not kind then return end
    count(kind == "escape" and "escapes" or "early")
    fm.line.Note(kind)
end

fm.On("UI_ERROR_MESSAGE", onMessage)
fm.On("UI_INFO_MESSAGE", onMessage)
