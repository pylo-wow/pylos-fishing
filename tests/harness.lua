-- Shared fakes for the offline tests: clock, timers, combat flag, a hidden value and the fm event plumbing.
local H = { now = 100, combat = false, timers = {} }

local function refuse() error("a hidden value was compared or calculated with") end
H.SECRET = setmetatable({}, { __lt = refuse, __le = refuse, __add = refuse, __sub = refuse, __mul = refuse,
    __div = refuse, __concat = refuse })

GetTime = function() return H.now end
InCombatLockdown = function() return H.combat end
C_Timer = { After = function(seconds, fn) H.timers[#H.timers + 1] = { at = H.now + seconds, fn = fn } end }

-- runs the timers that fall due, in order, and moves the clock forward
function H.advance(seconds)
    local target = H.now + seconds
    while true do
        local best, index
        for i, timer in ipairs(H.timers) do
            if timer.at <= target and (not best or timer.at < best.at) then best, index = timer, i end
        end
        if not best then break end
        table.remove(H.timers, index)
        if best.at > H.now then H.now = best.at end
        best.fn()
    end
    H.now = target
end

function H.eq(got, want, what)
    assert(got == want, what .. ": got " .. tostring(got) .. ", wanted " .. tostring(want))
end

function H.newFm()
    local fm = { handlers = {}, listeners = {}, fired = {}, texts = {}, alerts = {}, pings = 0, inits = {},
        logins = {}, ticks = {}, db = {}, char = {}, MAIN_HAND = 16, OFF_HAND = 17, ready = true }
    fm.Language = function() return "enUS" end
    fm.L = function(text) return text end
    fm.LF = function(text, ...) return string.format(text, ...) end
    local function add(into, event, fn)
        into[event] = into[event] or {}
        table.insert(into[event], fn)
    end
    function fm.On(event, fn) add(fm.handlers, event, fn) end
    function fm.Listen(event, fn) add(fm.listeners, event, fn) end
    function fm.Fire(event, ...)
        fm.fired[#fm.fired + 1] = { event = event, ... }
        for _, fn in ipairs(fm.listeners[event] or {}) do fn(...) end
    end
    function fm.OnInit(fn) table.insert(fm.inits, fn) end
    function fm.OnLogin(fn) table.insert(fm.logins, fn) end
    function fm.OnTick(fn) table.insert(fm.ticks, fn) end
    function fm.Print(text) table.insert(fm.texts, text) end
    function fm.Alert(text) table.insert(fm.alerts, text) end
    function fm.SlotArt() end
    function fm.Ping() fm.pings = fm.pings + 1 end
    fm.windows = {}
    function fm.AddWindow(frame, rank, close) fm.windows[#fm.windows + 1] = { frame = frame, rank = rank, close = close } end -- Window.lua
    function fm.FadeTogether() end -- Zen.lua
    function fm.IsHidden(value) return value == H.SECRET end
    return fm
end

function H.emit(fm, event, ...)
    for _, fn in ipairs(fm.handlers[event] or {}) do fn(...) end
end
function H.listen(fm, event, ...)
    for _, fn in ipairs(fm.listeners[event] or {}) do fn(...) end
end
function H.runAll(list)
    for _, fn in ipairs(list) do fn() end
end

-- how often an internal event was fired, and the arguments of the last time
function H.fired(fm, event)
    local count, last = 0, nil
    for _, entry in ipairs(fm.fired) do
        if entry.event == event then count, last = count + 1, entry end
    end
    return count, last
end

return H
