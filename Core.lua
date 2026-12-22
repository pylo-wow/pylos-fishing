local ADDON, fm = ...

fm.MAIN_HAND = 16
fm.OFF_HAND = 17

-- The record logs (every cast, every catch, the pool answers, the container trace) are for the developer's own analysis:
-- they are written only while the private addon PylosDev is loaded. Looked up once, at the first need (all addons are loaded then).
local collecting
function fm.Collecting()
    if collecting == nil then
        local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
        collecting = loaded and loaded("PylosDev") and true or false
    end
    return collecting
end

function fm.IsHidden(value)
    return (issecretvalue and issecretvalue(value)) and true or false
end

---------------------------------------------------------------- output

local PREFIX = "|cff33ccffPylos Fishing:|r "

local function say(text)
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage(text) end
end

function fm.Print(text)
    say(PREFIX .. fm.L(tostring(text)))
end

function fm.Ping()
    local id = (SOUNDKIT and SOUNDKIT.MAP_PING) or 3175
    if PlaySound then pcall(PlaySound, id) end
end

function fm.Alert(text, silent)
    text = fm.L(text)
    fm.Print(text)
    if RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo then
        pcall(RaidNotice_AddMessage, RaidWarningFrame, text, ChatTypeInfo.RAID_WARNING)
    end
    if not silent and PlaySound and not (fm.db and fm.db.alertSound == false) then
        pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959)
    end
end

---------------------------------------------------------------- running functions safely

local shownAt = {} -- error text -> time, so alternating errors do not slip through

local function report(place, err)
    local text = place .. ": " .. tostring(err)
    local now = GetTime()
    if shownAt[text] and now - shownAt[text] < 30 then return end
    for key, at in pairs(shownAt) do
        if now - at >= 30 then shownAt[key] = nil end
    end
    shownAt[text] = now
    say("|cffff3333Pylos Fishing error in " .. text .. "|r")
end

local function run(place, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then report(place, err) end
end

local function runAll(place, list, ...)
    for _, fn in ipairs(list) do run(place, fn, ...) end
end

---------------------------------------------------------------- events

local frame = CreateFrame("Frame")
fm.frame = frame
local handlers = {}   -- game event -> functions
local listeners = {}  -- our event -> functions
local initFns, loginFns, tickFns, modeFns = {}, {}, {}, {}

function fm.On(event, fn)
    if not handlers[event] then
        -- an event the client does not know makes RegisterEvent throw. Every unit event here is about the player: the
        -- other units (raids, nameplates: hundreds a second in a city) are not delivered at all.
        local ok
        if event:find("^UNIT_") and frame.RegisterUnitEvent then ok = pcall(frame.RegisterUnitEvent, frame, event, "player")
        else ok = pcall(frame.RegisterEvent, frame, event) end
        if not ok then return end
        handlers[event] = {}
    end
    table.insert(handlers[event], fn)
end

frame:SetScript("OnEvent", function(_, event, ...)
    if handlers[event] then runAll("event " .. event, handlers[event], ...) end
end)

function fm.Listen(name, fn)
    listeners[name] = listeners[name] or {}
    table.insert(listeners[name], fn)
end

function fm.Fire(name, ...)
    if listeners[name] then runAll("listener " .. name, listeners[name], ...) end
end

function fm.OnInit(fn) table.insert(initFns, fn) end
function fm.OnLogin(fn) table.insert(loginFns, fn) end
function fm.OnTick(fn) table.insert(tickFns, fn) end
function fm.WhenMode(fn) table.insert(modeFns, fn) end
function fm.ModeChanged(on) runAll("mode change", modeFns, on) end

local sinceTick = 0
frame:SetScript("OnUpdate", function(_, elapsed)
    sinceTick = sinceTick + elapsed
    if sinceTick < 1 then return end
    sinceTick = 0
    if fm.ready then runAll("tick", tickFns) end
end)

---------------------------------------------------------------- saved data and login

local function copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = copy(v) end
    return out
end

local function fill(target, defaults)
    for k, v in pairs(defaults or {}) do
        if target[k] == nil then target[k] = copy(v) end
    end
end

-- Saved keys of options and records that no code reads any more (found 2026-12-21 by comparing the save with the code).
local DEAD_KEYS = { "achGuild", "achShare", "achSilentDone", "achSound", "achToast", "achievements", "alarm", "alarmMobs",
    "alarmPlayers", "autoMode", "autoSellJunk", "bagWarn", "bobberName", "campNames", "campOpen", "castMode",
    "caughtCollapsed", "chatCatch", "closeNpc", "debug", "derbyAlert", "emoteAchievements", "emoteCooldown", "emoteEnd",
    "emoteMode", "emoteStart", "eventSounds", "extraFolded", "fadeInMode", "fishHours", "fishTooltip", "goals", "hideNames",
    "hideUI", "idleMinutes", "journalStyle", "loudMusic", "loudMuteAmbience", "loudMuteDialog", "lureSound", "lureWarn",
    "mapHidden", "markPool", "netCatches", "netChannel", "netGroup", "netGuild", "newSessionOnStart", "nextRow", "nextStyle",
    "padBindsCleaned", "padCombo", "padMountWalkDone", "padNav", "padVibrate", "panelModeV2", "panelWhileFishing",
    "poolMapTabDump", "pressLockMs", "quickCollapsed", "rateAsk", "recastRemind", "recordToast", "resumeMode", "seenSettings",
    "sessionIdleMin", "sessionZoneReset", "shotAchievement", "shotBadge", "shotRare", "showLocked", "showMapLabels", "showMapZones",
    "spotLearn", "spotStats", "wideFlyout", "windowOpen", "zenCamera", "zenNames" }

local function dropDeadKeys(db)
    if db.deadKeysGone then return end
    db.deadKeysGone = true
    for _, key in ipairs(DEAD_KEYS) do db[key] = nil end
end

fm.On("ADDON_LOADED", function(name)
    if name ~= ADDON then return end
    fm.newPlayer = PylosFishingDB == nil
    PylosFishingDB = PylosFishingDB or {}
    PylosFishingCharDB = PylosFishingCharDB or {}
    local defaults = fm.DEFAULTS or {}
    -- the card reveal and its sound used to follow catchEffects
    if PylosFishingDB.cardReveal == nil and PylosFishingDB.catchEffects == false then
        PylosFishingDB.cardReveal, PylosFishingDB.cardSound = false, false
    end
    dropDeadKeys(PylosFishingDB)
    -- containers used to open by the key only: with its help switched off they stay closed
    if not PylosFishingDB.openApart then
        if PylosFishingDB.keyPrepares == false then PylosFishingDB.autoOpen = false end
        PylosFishingDB.openApart = true
    end
    -- up to 1.2.0 "prepare before casting" was a switch of its own: off meant no lure, food or draught unasked
    if PylosFishingDB.keyPrepares == false then PylosFishingDB.autoSupplies, PylosFishingDB.autoWalk = false, false end
    PylosFishingDB.keyPrepares, PylosFishingDB.keyReels, PylosFishingDB.recastEarly = nil, nil, nil
    fill(PylosFishingDB, defaults.account)
    fill(PylosFishingCharDB, defaults.character)
    fm.db, fm.char = PylosFishingDB, PylosFishingCharDB
    runAll("init", initFns)
end)

fm.On("PLAYER_LOGIN", function()
    local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(7620)
    local name = type(info) == "table" and info.name or nil
    if not name and GetSpellInfo then name = GetSpellInfo(7620) end
    fm.skillName = name or fm.ProfessionName() or "Fishing"
    runAll("login", loginFns)
    fm.ready = true
    fm.Print("is here. /pf opens the window, /pf help lists the commands.")
end)

---------------------------------------------------------------- formatting

local function moneyIcon(kind)
    return "|TInterface/MoneyFrame/UI-" .. kind .. "Icon:0:0:2:0|t"
end

function fm.Money(copper)
    copper = math.floor((copper or 0) + 0.5)
    local gold, silver, rest = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if gold > 0 then parts[#parts + 1] = gold .. moneyIcon("Gold") end
    if silver > 0 then parts[#parts + 1] = silver .. moneyIcon("Silver") end
    if rest > 0 or #parts == 0 then parts[#parts + 1] = rest .. moneyIcon("Copper") end
    return table.concat(parts, " ")
end

function fm.Duration(seconds)
    local u = fm.Language() == "deDE" and { d = "T", h = "h", m = "min", s = "s" } or { d = "d", h = "h", m = "m", s = "s" }
    if type(seconds) ~= "number" or seconds < 0 then return "0" .. u.s end
    seconds = math.floor(seconds)
    local d, h, m = math.floor(seconds / 86400), math.floor(seconds / 3600) % 24, math.floor(seconds / 60) % 60
    local s = seconds % 60
    if d > 0 then return d .. u.d .. " " .. h .. u.h end
    if h > 0 then return h .. u.h .. " " .. m .. u.m end
    if m > 0 then return m .. u.m .. " " .. s .. u.s end
    return s .. u.s
end

-- the result, dots included, is at most max characters
function fm.Shorten(text, max)
    if not text then return "" end
    local count, pos = 0, 1
    local cutAt -- byte position where the text has to be cut to leave room for the dots
    while pos <= #text do
        if count == math.max(max - 3, 0) then cutAt = pos end
        local b = text:byte(pos)
        pos = pos + (b >= 240 and 4 or b >= 224 and 3 or b >= 192 and 2 or 1)
        count = count + 1
    end
    if count <= max then return text end
    return text:sub(1, cutAt - 1) .. "..."
end

---------------------------------------------------------------- items

function fm.GetItemInfo(...)
    local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if fn then return fn(...) end
end

local function infoField(id, n)
    if id == nil then return nil end
    return (select(n, fm.GetItemInfo(id)))
end

function fm.ItemName(id) return infoField(id, 1) end
function fm.ItemQuality(id) return infoField(id, 3) end
function fm.VendorPrice(id) return infoField(id, 11) end

function fm.ItemLink(id)
    if id == nil then return "[?]" end
    local name, link = fm.GetItemInfo(id)
    if link then return link end
    local request = C_Item and C_Item.RequestLoadItemDataByID
    if request then pcall(request, id) end
    return name and ("[" .. name .. "]") or "[...]"
end

function fm.ItemClass(id)
    local fn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not fn or id == nil then return nil end
    local _, _, _, _, _, class, subclass = fn(id)
    return class, subclass
end

function fm.ItemCount(id)
    local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not fn or id == nil then return 0 end
    return fn(id) or 0
end

function fm.LinkID(link)
    if type(link) ~= "string" or fm.IsHidden(link) then return nil end
    return tonumber(link:match("item:(%d+)"))
end

function fm.ProfessionName()
    if not GetProfessions or not GetProfessionInfo then return nil end
    local ok, name = pcall(function()
        local _, _, _, fishing = GetProfessions()
        if not fishing then return nil end
        return (GetProfessionInfo(fishing))
    end)
    if ok and name and name ~= "" then return name end
    return nil
end

---------------------------------------------------------------- settings of the game

function fm.GetCVar(name)
    local ok, value = pcall(C_CVar and C_CVar.GetCVar or GetCVar, name)
    if ok then return value end
    return nil
end

function fm.SetCVar(name, value)
    local ok, result = pcall(C_CVar and C_CVar.SetCVar or SetCVar, name, value)
    return ok and result ~= false
end

---------------------------------------------------------------- bags and map

function fm.BagSize(bag)
    local fn = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
    return fn and fn(bag) or 0
end

local function slotItemID(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local info = C_Container.GetContainerItemInfo(bag, slot)
        return info and info.itemID
    end
    if GetContainerItemInfo then return fm.LinkID((select(7, GetContainerItemInfo(bag, slot)))) end
end

function fm.EachBagItem(fn)
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, fm.BagSize(bag) do
            local id = slotItemID(bag, slot)
            if id then fn(id, bag, slot) end
        end
    end
end

function fm.Whereabouts()
    local id, name
    if C_Map and C_Map.GetBestMapForUnit then
        local ok, result = pcall(C_Map.GetBestMapForUnit, "player")
        if ok then id = result end
    end
    if id and C_Map.GetMapInfo then
        local ok, info = pcall(C_Map.GetMapInfo, id)
        if ok and type(info) == "table" then name = info.name end
    end
    if not name and GetZoneText then name = GetZoneText() end
    if name == nil or name == "" then name = "?" end
    return id, name
end

---------------------------------------------------------------- key binding texts

BINDING_HEADER_PYLOSFISHING = "Pylos Fishing"
-- read once at load: the language of the game client (the option is not loaded yet)
BINDING_NAME_PYLOSFISHING_TOGGLE = fm.L("Start or stop fishing")
BINDING_NAME_PYLOSFISHING_PANEL = fm.L("Open the fishing window")
_G["BINDING_NAME_CLICK PylosFishingKey:LeftButton"] = fm.L("Cast")

function PylosFishing_ToggleMode() fm.mode.Toggle() end
function PylosFishing_TogglePanel() fm.SwitchWindow() end
