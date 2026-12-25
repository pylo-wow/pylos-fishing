-- Fishing session: follows fishing mode (paused while it is off or the player away), survives /reload and a short logout, ends after
-- a long break. Two clocks: fishing time (elapsed) = every cast plus each gap between two up to GAP_CAP; real time (real) = fishing
-- mode on, so the walks between pools count.

local _, fm = ...

local LOGOUT_KEEP = 5 * 60 -- seconds until the next login that restores it
local GAP_CAP = 8         -- seconds of a gap that count as fishing time (the rest is a walk or a break)
local CAST_MAX = 30        -- a cast whose end was never seen counts this long at most

local casting = false

fm.session = nil

local function ZoneNow()
    return fm.Whereabouts and (fm.Whereabouts()) or nil
end

-- The picked legacy talents as "tree:node:rank:spell id,...", nil when the trees are not there (yet).
local function ReadLegacy()
    local trees = Constants and Constants.LegacyConsts
    local api = C_Traits
    if not (trees and api and api.GetConfigIDByTreeID and api.GetTreeNodes and api.GetNodeInfo) then return nil end
    local out = {}
    for _, key in ipairs({ "LEGACY_TREE_PROFESSIONS_ID", "LEGACY_TREE_ADVENTURE_ID", "LEGACY_TREE_PROGRESSION_ID" }) do
        local treeID = trees[key]
        local ok, configID = pcall(api.GetConfigIDByTreeID, treeID)
        local okNodes, nodes = pcall(api.GetTreeNodes, treeID)
        if treeID and ok and configID and okNodes and type(nodes) == "table" then
            for _, nodeID in ipairs(nodes) do
                local okInfo, info = pcall(api.GetNodeInfo, configID, nodeID)
                local rank = okInfo and type(info) == "table" and (info.ranksPurchased or 0) or 0
                if rank > 0 then
                    local spell = ""
                    local entryID = info.activeEntry and info.activeEntry.entryID
                    if entryID and api.GetEntryInfo and api.GetDefinitionInfo then
                        local okEntry, entry = pcall(api.GetEntryInfo, configID, entryID)
                        local okDef, def = pcall(api.GetDefinitionInfo, okEntry and entry and entry.definitionID)
                        spell = okDef and def and def.spellID or ""
                    end
                    out[#out + 1] = ("%d:%d:%d:%s"):format(treeID, nodeID, rank, tostring(spell))
                end
            end
        end
    end
    return #out > 0 and table.concat(out, ",") or nil
end

-- Kept for 30 s: the journal asks every second (three trees, a pcall per node).
local legacy, legacyAt
function fm.LegacyTalents()
    local now = GetTime()
    if not legacyAt or now - legacyAt >= 30 then legacy, legacyAt = ReadLegacy(), now end
    return legacy
end

-- points in it, by its spell
function fm.LegacyRank(spellID)
    return tonumber(((fm.LegacyTalents() or "") .. ","):match(":(%d+):" .. spellID .. ",")) or 0
end

function fm.NewSession()
    if fm.session and fm.ArchiveSession then fm.ArchiveSession(fm.session) end -- the old one goes into the journal
    fm.session = {
        id = time(), date = date("%d.%m %H:%M"),
        elapsed = 0, cast = 0, segSince = fm.mode.on and GetTime() or nil, segKind = fm.mode.on and "gap" or nil,
        real = 0, realSince = fm.mode.on and GetTime() or nil,
        walked = 0,                                   -- yards, see Walk
        quietAt = time(), offAt = (not fm.mode.on) and time() or nil, -- last cast or mode on; mode off since
        pausedAt = (not fm.mode.on) and time() or nil, -- wall clock: GetTime does not survive a relog
        mapID = ZoneNow(),
        zone = fm.Whereabouts and select(2, fm.Whereabouts()) or nil, -- for the journal
        casts = 0, catches = 0, escapes = 0, early = 0, missed = 0,
        items = {},
    }
end

-- two fields: the seconds so far, and since when it runs (nil while it stands)
local function Total(s, sum, since, now)
    if not s then return 0 end
    local from = s[since]
    return (s[sum] or 0) + (from and math.max(0, (now or GetTime()) - from) or 0)
end

-- the open segment: kind "cast" or "gap", since segSince
local function Seg(s, now)
    if not s.segSince then return 0 end
    return math.min(math.max(0, now - s.segSince), s.segKind == "cast" and CAST_MAX or GAP_CAP)
end

-- `at`: a GetTime value
local function Close(s, at)
    if not s.segSince then return end
    local d = Seg(s, at)
    s.elapsed = (s.elapsed or 0) + d
    if s.segKind == "cast" then s.cast = (s.cast or 0) + d end
    s.segSince, s.segKind = nil, nil
end

local function Open(s, kind)
    s.segSince, s.segKind = GetTime(), kind
    if fm.worth then fm.worth.Claim(s) end -- lures and meals used just before the first cast
end

-- Casts and the short gaps between them.
function fm.FishingTime(s)
    s = s or fm.session
    return s and (s.elapsed or 0) + Seg(s, GetTime()) or 0
end

-- Seconds a line was in the water.
function fm.CastSeconds(s)
    s = s or fm.session
    return s and (s.cast or 0) + (s.segKind == "cast" and Seg(s, GetTime()) or 0) or 0
end

-- Seconds with fishing mode on.
function fm.RealSeconds(s) return Total(s or fm.session, "real", "realSince") end

function fm.StartReal()
    local s = fm.session
    if s and not s.realSince then s.realSince, s.offAt, s.quietAt, s.away = GetTime(), nil, time(), nil end
end

function fm.StopReal()
    local s = fm.session
    if s and s.realSince then s.real, s.realSince, s.offAt = fm.RealSeconds(s), nil, time() end
end

function fm.StopClock()
    local s = fm.session
    if not (s and s.segSince) then return end
    Close(s, GetTime())
    s.pausedAt = time()
end

function fm.StartClock()
    local s = fm.session
    if s and not s.segSince then
        Open(s, "gap")
        s.pausedAt = nil
    end
end

function fm.RunningSession()
    local s = fm.session
    return s and s.segSince and s or nil
end

-- Ends the session after sessionGapMin minutes with fishing mode off, or on without a cast (then the real time ends at the last
-- cast). True when it ended.
function fm.ExpireSession()
    local s = fm.session
    if not s then return false end
    local limit = (fm.db.sessionGapMin or 15) * 60
    if s.realSince or s.away then
        if casting or time() - (s.quietAt or time()) <= limit then return false end
        s.real, s.realSince = s.realAtCast or 0, nil
        s.walked = s.walkedAtCast
    elseif not (s.offAt and time() - s.offAt > limit) then
        return false
    end
    if fm.ArchiveSession then fm.ArchiveSession(s) end
    fm.session = nil
    if fm.Redraw then fm.Redraw() end
    return true
end

fm.OnTick(fm.ExpireSession)

-- Away (AFK): the clocks go back to the end of the last cast and stand until the next one, fishing mode stays on.
fm.On("PLAYER_FLAGS_CHANGED", function(unit)
    local s, afk = fm.session, UnitIsAFK("player")
    if unit ~= "player" or not (s and s.realSince) or fm.IsHidden(afk) or not afk then return end
    fm.StopClock()
    fm.StopReal()
    if not casting then s.real, s.elapsed = s.realAtCast or 0, s.fishAtCast or 0 end
    s.away = true
    if fm.Redraw then fm.Redraw() end
end)

-- The way covered, once a second a straight line. The yards count for the session with fishing mode on, the seconds always
-- (Rates.lua). Not a taxi, nor what is too far for a second (hearthstone, portal, a ship with its about 40 yards).
local TOO_FAST = 20 -- yards a second; the fastest mount makes 14
local STEP = 1       -- yards a second; less is standing
local lastX, lastY, lastMap, lastAt
local moved = 0
function fm.MovedSeconds() return moved end
local function Walk()
    local s = fm.session
    local x, y, map, _
    if not UnitOnTaxi("player") then x, y, _, map = UnitPosition("player") end -- none in an instance
    local now = GetTime()
    if x and lastX and map == lastMap then
        local d = math.sqrt((x - lastX) ^ 2 + (y - lastY) ^ 2)
        if d <= TOO_FAST * (now - lastAt) then
            if s and s.realSince then s.walked = (s.walked or 0) + d end
            if d >= STEP * (now - lastAt) then moved = moved + now - lastAt end
        end
    end
    lastX, lastY, lastMap, lastAt = x, y, map, now
end
fm.OnTick(Walk)

fm.On("UNIT_SPELLCAST_CHANNEL_START", function(unit)
    if unit ~= "player" or not fm.line.IsOut() then return end
    fm.ExpireSession()
    casting = true
    if not fm.session and fm.mode.on then fm.NewSession() end -- it ran out while the mode stayed on
    local s = fm.session
    if not s then return end
    if s.away and fm.mode.on then fm.StartClock(); fm.StartReal() end -- the first cast after being away
    if s.segSince then Close(s, GetTime()); Open(s, "cast") end -- (a clock stopped by hand stays stopped)
    -- the walk to the water: the gold per hour leaves it out (Worth.lua)
    s.lead = s.lead or s.realAtCast and 0 or fm.RealSeconds(s)
    local map = ZoneNow() -- one line in the journal for each zone fished
    if map and map ~= s.mapID then
        if s.mapID and s.casts > 0 and fm.ClosePart then fm.ClosePart(s) end
        s.mapID, s.zone = map, select(2, fm.Whereabouts())
    end
    s.quietAt, s.realAtCast, s.walkedAtCast = time(), fm.RealSeconds(s), s.walked
end)

fm.On("UNIT_SPELLCAST_CHANNEL_STOP", function(unit)
    if not (unit == "player" and casting) then return end
    casting = false
    local s = fm.session
    if s then
        if s.segKind == "cast" then Close(s, GetTime()); Open(s, "gap") end
        s.fishAtCast = fm.FishingTime(s) -- for the journal: a gap after this is not yet in a zone
        s.quietAt, s.realAtCast, s.walkedAtCast = time(), fm.RealSeconds(s), s.walked
    end
end)

-- GetTime does not carry over: the open segment is closed into `elapsed`.
fm.On("PLAYER_LOGOUT", function()
    local s, char = fm.session, fm.char
    if not char then return end
    if not s then
        char.session, char.sessionSavedAt = nil, nil
        return
    end
    fm.StopReal()
    Close(s, GetTime())
    s.pausedAt = s.pausedAt or time()
    s.savedValue = fm.worth and fm.worth.Session(s) -- prices may be unknown at the next login
    char.session, char.sessionSavedAt = s, time()
end)

fm.OnInit(function()
    local char = fm.char
    local s, savedAt = char.session, char.sessionSavedAt
    char.session, char.sessionSavedAt = nil, nil -- written again at the next logout
    if type(s) == "table" and type(s.items) == "table" and savedAt and time() - savedAt <= LOGOUT_KEEP then
        s.segSince, s.segKind, s.realSince, s.savedValue = nil, nil, nil, nil
        s.real, s.offAt = s.real or s.elapsed, s.offAt or savedAt -- a session saved before there was a real time
        fm.session = s
    elseif type(s) == "table" and fm.ArchiveSession then
        fm.ArchiveSession(s) -- too long ago to go on
    end
end)
