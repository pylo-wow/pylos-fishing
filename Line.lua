-- The fishing line and its bobber: when it is out, where the bobber is, bite times and how each cast ended.
local _, fm = ...
local line = {}
fm.line = line
line.FIRST = 3       -- seconds before no fish bites (the earliest of 2170 catches came after 5.7): the key casts again
line.NEEDED = 10     -- bite times needed before the end of the bite span is known
line.outSince = nil  -- time the line went out, nil while it is in
line.bobber = "none" -- none, flying, far, friend, unknown, reached, object, covered
line.cast = nil      -- record of the latest cast

local MAX_BITES = 100
local serial = 0

function line.IsOut()
    local name, _, _, _, _, _, _, spellID = UnitChannelInfo("player")
    if fm.IsHidden(name) or fm.IsHidden(spellID) or not name then return false end
    return line.IsFishing(spellID, name)
end

function line.IsFishing(spellID, name)
    return fm.data.FISHING_SPELLS[spellID] ~= nil or name ~= nil and name == fm.skillName
end

function line.Note(kind)
    if line.cast then line.cast.note = kind end
end

-- A result is set once per cast.
local function finish(cast, result)
    if cast.result then return end
    cast.result = result
    cast.seconds = (cast.stopped or GetTime()) - cast.start
    if cast.ctx then cast.ctx.duration = cast.duration end
    fm.Fire("CAST_RESULT", result, cast.seconds, cast.ctx, cast)
    fm.keys.Refresh()
end

-- A cast that ended without loot gets its result a moment after the line came in.
local function settle(cast)
    if cast.result then return end
    local result = cast.note
    if not result then
        local later = line.cast
        if later ~= cast and later.start - cast.stopped < 1 then
            result = "recast"
        else
            result = "missed"
            for _, counts in pairs({ zone = fm.tally.Zone(), session = fm.RunningSession() or nil }) do
                counts.missed = (counts.missed or 0) + 1
            end
        end
    end
    finish(cast, result)
end

-- the line went out at `since` (GetTime)
local function Begin(since)
    local _, _, _, startMs, endMs = UnitChannelInfo("player")
    serial = serial + 1
    local cast = { id = serial, start = since, ctx = fm.CastContext() }
    if startMs and endMs and not fm.IsHidden(startMs) and not fm.IsHidden(endMs) and endMs > startMs then
        cast.start, cast.ends = startMs / 1000, endMs / 1000
        cast.duration = cast.ends - cast.start
    end
    line.outSince, line.bobber, line.cast = since, "flying", cast
    fm.Fire("LINE_OUT", cast)
end

fm.On("UNIT_SPELLCAST_CHANNEL_START", function(unit)
    if unit ~= "player" or not line.IsOut() then return end
    Begin(GetTime())
end)

-- A /reload during a cast: no CHANNEL_START comes, but the line is out. It went out when the channel started (not
-- now: the key would cast again "too early" instead of reeling in).
fm.On("PLAYER_ENTERING_WORLD", function(_, isReload)
    if not isReload or line.outSince or not line.IsOut() then return end
    local _, _, _, startMs = UnitChannelInfo("player")
    Begin(startMs and not fm.IsHidden(startMs) and startMs / 1000 or GetTime())
end)

fm.On("UNIT_SPELLCAST_CHANNEL_STOP", function(unit)
    if unit ~= "player" then return end
    local wasOut = line.outSince ~= nil
    local cast = line.cast
    line.outSince, line.bobber = nil, "none"
    if cast and not cast.stopped then
        cast.stopped = GetTime()
        C_Timer.After(1.2, function() settle(cast) end)
    end
    if wasOut then fm.Fire("LINE_IN") end
end)

-- Loot ends a cast as a catch. `fishingOnly`: the loot window must be one of a fishing cast.
local function looted(fishingOnly)
    if fm.LootWindowKind() == "container" or (fishingOnly and not fm.tally.IsFishingLoot()) then return end
    local cast = line.cast
    if not cast or cast.result then return end
    local seconds = GetTime() - cast.start
    if seconds > 60 then return end
    if seconds > 0.5 then
        local bites = fm.db.biteTimes
        bites[#bites + 1] = seconds
        while #bites > MAX_BITES do table.remove(bites, 1) end
    end
    finish(cast, "catch")
end

fm.On("LOOT_READY", function() looted(true) end)
fm.On("LOOT_OPENED", function() looted(true) end)
fm.Listen("CATCH", function() looted(false) end)

-- The bite span: from line.FIRST to the longest bite time, less the second needed to reel in (nil until enough are known).
function line.BiteSpan()
    local bites = fm.db.biteTimes
    local count = #bites
    if count < line.NEEDED then return line.FIRST, nil, count end
    local hi = bites[1]
    for _, seconds in ipairs(bites) do
        if seconds > hi then hi = seconds end
    end
    return line.FIRST, math.max(hi - 1, line.FIRST), count
end

function line.ForgetBites()
    fm.db.biteTimes = {}
end

fm.OnInit(function()
    fm.db.biteTimes = fm.db.biteTimes or {}
end)

-- The game reports no bite, but "softinteract" can only be our own bobber among our game objects.
function line.Look()
    if not line.outSince then return "none" end
    local age = GetTime() - line.outSince
    if age < 0.4 then return "flying" end
    if UnitExists("target") and not UnitCanAttack("player", "target") then return "friend" end
    -- soft targeting off for the keyboard (the game's setting, kept when the key does not reel in): "softinteract"
    -- is always empty, so the bobber cannot be told and is not "far"
    local soft = tonumber(fm.GetCVar("SoftTargetInteract") or "")
    if soft and soft < 2 then return "unknown" end
    local ok, guid = pcall(UnitGUID, "softinteract")
    if not ok or fm.IsHidden(guid) then return "unknown" end
    if not guid then return age < 1.2 and "flying" or "far" end
    local entry = guid:match("^GameObject%-[^-]*%-[^-]*%-[^-]*%-[^-]*%-([^-]*)")
    if not entry then return "covered" end -- a creature stands in the way
    local name = UnitName("softinteract")
    local known = not fm.IsHidden(name) and name ~= nil
    if entry == fm.data.BOBBER_ENTRY then
        if known then fm.db.bobberLabel = name end
        return "reached"
    end
    if known and name == fm.db.bobberLabel then return "reached" end
    return "object"
end

local function look()
    local ok, state = pcall(line.Look)
    if not ok then state = "unknown" end -- a hidden value in an answer of the game
    if state == line.bobber then return end
    line.bobber = state
    if state == "far" and fm.mode.on and line.cast and not line.cast.pinged then
        line.cast.pinged = true
        if fm.db.alertSound ~= false then fm.Ping() end
    end
    fm.Fire("BOBBER", state)
    if fm.Redraw then fm.Redraw() end
end

local watcher = CreateFrame("Frame")
local waited = 0
watcher:SetScript("OnUpdate", function(_, elapsed)
    if not line.outSince then return end
    waited = waited + elapsed
    if waited >= 0.2 then
        waited = 0
        look()
    end
end)

fm.On("PLAYER_SOFT_INTERACT_CHANGED", look)
fm.On("PLAYER_TARGET_CHANGED", look)
