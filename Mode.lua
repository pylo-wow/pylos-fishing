-- Fishing mode: on and off, starting it by equipping a pole, and the weapon swap in combat.
local _, fm = ...
local mode = {}
fm.mode = mode
mode.on = false

local poleHeld = false     -- whether a pole was in the main hand at the last equipment change
local pendingStart = false -- a pole was put on in combat; the mode starts afterwards
local resume = false       -- a reload in combat: the mode comes back after the fight

function mode.Set(on)
    on = on and true or false
    if on == mode.on then return end
    if on and InCombatLockdown() then
        fm.Print("Fishing mode cannot be started in combat.")
        return
    end
    mode.on = on
    fm.char.fishing = on
    if on then
        fm.tuning.Apply()
        if not fm.rod.Held() then fm.rod.PutOn() else fm.rod.WearGear() end
        fm.ExpireSession()
        if fm.session then fm.StartClock() else fm.NewSession() end
        fm.StartReal()
        if #fm.keys.Bound() > 0 and not fm.keys.CanInteract() then
            fm.Print("This client has no interact key, so you have to click the bobber yourself.")
        end
    else
        fm.StopClock()
        fm.StopReal()
        fm.tuning.Restore()
        fm.rod.Stop()
        if fm.rod.Held() then
            fm.rod.SwapBack()
        else
            -- the armor; and a pole may still have been under way
            C_Timer.After(0.7, function()
                if not mode.on then fm.rod.SwapBack() end
            end)
        end
    end
    fm.keys.Refresh() -- else the first press is still what was loaded without the mode: a cast without lure and meal
    fm.keys.Bind()
    fm.ModeChanged(on)
    if fm.Redraw then fm.Redraw() end
end

function mode.Toggle()
    mode.Set(not mode.on)
end

-- Not after a new login: logged out while fishing, the mode would start by itself at the next reload in town.
fm.On("PLAYER_ENTERING_WORLD", function(isLogin, isReload)
    if isLogin then fm.char.fishing = false end
    if isReload and fm.char.fishing then
        C_Timer.After(1, function()
            if InCombatLockdown() then resume = true else mode.Set(true) end
        end)
    end
end)

fm.OnLogin(function() poleHeld = fm.rod.Held() and true or false end)

-- the pole is in hand in a fight
local function Attacked()
    if not (fm.db.fightSwap and fm.rod.TakeWeapons()) then return fm.Alert("Take your weapon yourself.") end
    fm.Alert("Your weapon is on its way.")
    C_Timer.After(2, function()
        if mode.on and InCombatLockdown() and fm.rod.Held() then fm.Alert("Take your weapon yourself.") end
    end)
end

fm.On("PLAYER_EQUIPMENT_CHANGED", function(slot)
    fm.keys.Refresh()
    if slot ~= fm.MAIN_HAND then return end -- the off hand empties first when a pole goes on
    local held = fm.rod.Held() and true or false
    local wasHeld = poleHeld
    poleHeld = held
    if not fm.ready or wasHeld or not held then return end
    if mode.on and InCombatLockdown() then -- it was still under way when the fight began
        if fm.db.fightSwap then Attacked() end
    elseif not fm.db.equipMode then return
    elseif InCombatLockdown() then
        pendingStart = true
    else
        mode.Set(true)
    end
end)

fm.On("PLAYER_REGEN_DISABLED", function()
    if not mode.on then return end
    fm.rod.Stop() -- else it would go on putting on the pole
    if fm.rod.Held() then Attacked() end
end)

fm.On("PLAYER_REGEN_ENABLED", function()
    if resume then
        resume = false
        if fm.char.fishing then mode.Set(true) end
    end
    if pendingStart then
        pendingStart = false
        if fm.db.equipMode and fm.rod.Held() then mode.Set(true) end
    end
    if not mode.on then return end
    fm.rod.Stop() -- a weapon that did not come is not needed any more
    C_Timer.After(0.5, function()
        -- the fight also ends with death: a dead character equips nothing
        if not mode.on or InCombatLockdown() or UnitIsDeadOrGhost("player") then return end
        if fm.rod.Held() then fm.rod.WearGear()
        elseif fm.db.fightSwap then fm.rod.PutOn(function() fm.Print("Your fishing pole is back in your hand.") end) end
    end)
end)
