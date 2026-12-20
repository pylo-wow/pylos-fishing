-- Fishing mode: switching it on and off, starting it by equipping a pole, and the weapon swap in combat.
local _, fm = ...
local L, LF = fm.L, fm.LF
local mode = {}
fm.mode = mode
mode.on = false

local poleHeld = false     -- whether a pole was in the main hand at the last equipment change
local pendingStart = false -- a pole was put on in combat; the mode starts afterwards
local resume = false       -- a reload in combat: the mode comes back after the fight

function mode.Set(on, opts)
    on = on and true or false
    opts = opts or {}
    if on == mode.on then return end
    if on and InCombatLockdown() then
        fm.Print("Fishing mode cannot be started in combat.")
        return
    end
    mode.on = on
    fm.char.fishing = on
    if on then
        fm.tuning.Apply()
        if not fm.rod.Held() then fm.rod.Offer() else fm.rod.WearGear() end
        fm.ExpireSession()
        if fm.session then fm.StartClock() else fm.NewSession() end
        fm.StartReal()
        if #fm.keys.Bound() > 0 and fm.db.keyReels and not fm.keys.CanInteract() then
            fm.Print("This client has no interact key, so you have to click the bobber yourself.")
        end
    else
        fm.StopClock(opts.pauseAt)
        fm.StopReal()
        fm.tuning.Restore()
        fm.rod.Stop()
        if not opts.keepGear then
            if fm.rod.Held() then
                fm.rod.SwapBack(true)
            else
                -- a swap may still have been under way
                C_Timer.After(0.7, function()
                    if not mode.on and fm.rod.Held() then fm.rod.SwapBack(true) end
                end)
            end
        end
    end
    fm.keys.Bind()
    fm.ModeChanged(on)
    if fm.Redraw then fm.Redraw() end
end

function mode.Toggle()
    mode.Set(not mode.on)
end

-- After a reload the mode comes back by itself when the player wants that; not after a new login (logged out while
-- fishing, the mode would start by itself at the next reload in town).
fm.On("PLAYER_ENTERING_WORLD", function(isLogin, isReload)
    if isLogin then fm.char.fishing = false end
    if isReload and fm.char.fishing then
        C_Timer.After(1, function()
            if InCombatLockdown() then resume = true else mode.Set(true) end
        end)
    end
end)

fm.OnLogin(function() poleHeld = fm.rod.Held() and true or false end)

fm.On("PLAYER_EQUIPMENT_CHANGED", function(slot)
    fm.keys.Refresh()
    if slot ~= fm.MAIN_HAND then return end -- the off hand empties first when a pole goes on
    local held = fm.rod.Held() and true or false
    local wasHeld = poleHeld
    poleHeld = held
    if not fm.ready or wasHeld or not held or not fm.db.equipMode then return end
    if InCombatLockdown() then
        pendingStart = true
    else
        mode.Set(true, { keepGear = true })
    end
end)

fm.On("PLAYER_REGEN_DISABLED", function()
    if not (mode.on and fm.rod.Held()) then
        fm.keys.ForCombat(false)
        return
    end
    local gear = fm.char.usualGear or {}
    local mainID = gear[fm.MAIN_HAND]
    local swap = fm.db.fightSwap and mainID ~= nil
    local started = false
    if swap then
        for _, slot in ipairs({ fm.MAIN_HAND, fm.OFF_HAND }) do
            local id = gear[slot]
            if id and fm.ItemCount(id) > 0 and fm.rod.TryWear(id, slot) then started = true end
        end
    end
    local byKey = swap and fm.ItemName(mainID) ~= nil
    fm.keys.ForCombat(byKey)
    local names = fm.keys.Names()
    if started then
        fm.Alert(L("Your weapon is on its way.") .. (names and (" " .. LF("If that fails, press %s.", names)) or ""))
    elseif byKey and names then
        fm.Alert(LF("Press %s to take your weapon.", names))
    else
        fm.Alert("Take your weapon yourself.")
    end
end)

fm.On("PLAYER_REGEN_ENABLED", function()
    if resume then
        resume = false
        if fm.char.fishing then mode.Set(true) end
    end
    if pendingStart then
        pendingStart = false
        if fm.db.equipMode and fm.rod.Held() then mode.Set(true, { keepGear = true }) end
    end
    if mode.on and fm.db.fightSwap and not fm.rod.Held() then
        C_Timer.After(0.5, function()
            -- the fight also ends with death: a dead character equips nothing (the key offers the pole later)
            if mode.on and fm.db.fightSwap and not fm.rod.Held() and not InCombatLockdown() and not UnitIsDeadOrGhost("player")
                and fm.rod.Offer() then
                fm.Print("Your fishing pole is back in your hand.")
            end
        end)
    end
end)
