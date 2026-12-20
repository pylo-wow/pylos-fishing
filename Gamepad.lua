local _, fm = ...
local L, LF = fm.L, fm.LF

local pad = {}
fm.pad = pad

pad.catching = false

local SLOTS = { "padCast", "padStop", "padMount", "padWalk" }
local PURPOSE = {
    padCast = "Cast and reel in",
    padStop = "Cancel the cast",
    padMount = "Mount",
    padWalk = "Water walking draught",
}
local WISHES = {
    padCast = { "PAD1", "PAD3" },
    padStop = { "PAD2", "PAD4" },
    padMount = { "PAD4" },
    padWalk = { "PAD3" },
}
-- windows the game opens its controller mouse pointer for
local CURSOR_FRAMES = { "LootFrame", "MerchantFrame", "GossipFrame", "QuestFrame", "ContainerFrameCombinedBags",
    "ContainerFrame1", "BankFrame", "MailFrame", "AuctionHouseFrame" }

local function empty(slot)
    return fm.db[slot] == nil or fm.db[slot] == ""
end

local function inCombat()
    if InCombatLockdown() then
        fm.Print("Not possible in combat.")
        return true
    end
end

---------------------------------------------------------------- setting a slot

function pad.Assign(slot, combo)
    if inCombat() then return false end
    if not PURPOSE[slot] or type(combo) ~= "string" or combo == "" then return false end
    for _, other in ipairs(SLOTS) do
        if other ~= slot and fm.db[other] == combo then
            fm.Print(LF("%s is already used for: %s.", fm.keys.Label(combo), L(PURPOSE[other])))
            return false
        end
    end
    fm.db[slot] = combo
    fm.keys.Bind()
    if fm.Redraw then fm.Redraw() end
    fm.Print(L(PURPOSE[slot]) .. ": " .. fm.keys.Label(combo))
    local ok, action = false, nil
    if GetBindingAction then ok, action = pcall(GetBindingAction, combo) end
    if ok and type(action) == "string" and action ~= "" and not action:find("^PYLOSFISHING") then
        fm.Print(LF("%s normally does %s. That is replaced while fishing and returns afterwards.", fm.keys.Label(combo), _G["BINDING_NAME_" .. action] or action))
    end
    return true
end

function pad.Clear(slot)
    if inCombat() then return end
    fm.db[slot] = nil
    fm.keys.Bind()
    if fm.Redraw then fm.Redraw() end
end

function pad.Defaults(quiet)
    if InCombatLockdown() then
        if not quiet then fm.Print("Not possible in combat.") end
        return
    end
    for _, slot in ipairs(SLOTS) do
        if empty(slot) then
            for _, wish in ipairs(WISHES[slot]) do
                local used = false
                for _, other in ipairs(SLOTS) do
                    if other ~= slot and fm.db[other] == wish then used = true end
                end
                if not used then
                    if quiet then fm.db[slot] = wish else pad.Assign(slot, wish) end
                    break
                end
            end
        end
    end
    if quiet then fm.keys.Bind() end
end

---------------------------------------------------------------- waiting for a button

local catcher, done

local function stop(combo)
    if not pad.catching then return end
    pad.catching = false
    catcher:Hide()
    catcher:EnableKeyboard(false)
    catcher:EnableGamePadButton(false)
    local callback = done
    done = nil
    if callback then callback(combo) end
end

-- buttons the game uses as Shift/Ctrl/Alt must not become the key
local function isEmulatedModifier(button)
    for _, name in ipairs({ "GamePadEmulateShift", "GamePadEmulateCtrl", "GamePadEmulateAlt" }) do
        local value = fm.GetCVar(name)
        if value and value ~= "" and value ~= "NONE" and value == button then return true end
    end
    return false
end

local function buttonPressed(button, slot)
    if fm.IsHidden(button) or type(button) ~= "string" or isEmulatedModifier(button) then return end
    local combo = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "")
        .. (IsShiftKeyDown() and "SHIFT-" or "") .. button
    local taken = pad.Assign(slot, combo)
    stop(taken and combo or nil)
end

function pad.Catch(onDone, slot)
    slot = slot or "padCast"
    if inCombat() then return false end
    if not catcher then
        catcher = CreateFrame("Frame", nil, fm.Root())
        catcher:SetAllPoints()
        catcher:SetFrameStrata("FULLSCREEN_DIALOG")
        catcher:Hide()
    end
    if not catcher.EnableGamePadButton then
        fm.Print("This client reports no controller buttons. Set one by hand, for example /pf pad PAD1.")
        return false
    end
    stop(nil) -- an earlier wait ends first
    done = onDone
    catcher:SetScript("OnGamePadButtonDown", function(_, button) buttonPressed(button, slot) end)
    catcher:SetScript("OnKeyDown", function(_, key)
        if key == "ESCAPE" then
            fm.Print("Stopped, nothing changed.")
            stop(nil)
        end
    end)
    catcher:EnableGamePadButton(true)
    catcher:EnableKeyboard(true)
    if catcher.SetPropagateKeyboardInput then catcher:SetPropagateKeyboardInput(false) end
    pad.catching = true
    catcher:Show()
    fm.Print(LF("Press a controller button for: %s. Esc stops.", L(PURPOSE[slot] or slot)))
    return pad.catching
end

fm.On("PLAYER_REGEN_DISABLED", function() stop(nil) end)

---------------------------------------------------------------- is a controller in use?

function pad.Active()
    if not (C_GamePad and C_GamePad.IsEnabled) then return false end
    local ok, enabled = pcall(C_GamePad.IsEnabled)
    if not ok or not enabled then return false end

    local shown = (GamepadMainActionBarFrame and GamepadMainActionBarFrame:IsShown())
        or (GamepadReticle and GamepadReticle:IsShown())
    if not shown then
        local value = fm.GetCVar("GamePadEnable")
        if value ~= nil and value ~= "1" then return false end
    end

    if not C_GamePad.GetActiveDeviceID then return false end
    local okID, id = pcall(C_GamePad.GetActiveDeviceID)
    if not okID or id == nil then return false end
    -- the active id is never nil, so it has to be one of the connected devices
    local okList, devices = false, nil
    if C_GamePad.GetAllDeviceIDs then okList, devices = pcall(C_GamePad.GetAllDeviceIDs) end
    if okList and type(devices) == "table" then
        for _, device in ipairs(devices) do
            if device == id then return true end
        end
        return false
    end
    return true
end

---------------------------------------------------------------- the pointer the game leaves on

function pad.FreeCursor()
    if not (fm.mode and fm.mode.on) or not pad.Active() then return end
    for _, name in ipairs(CURSOR_FRAMES) do
        local frame = _G[name]
        if frame and frame:IsShown() then return end
    end
    if not (CanAutoSetGamePadCursorControl and SetGamePadCursorControl) then return end
    local ok, can = pcall(CanAutoSetGamePadCursorControl, false)
    if ok and can then pcall(SetGamePadCursorControl, false) end
end

function pad.FreeCursorSoon()
    C_Timer.After(0.3, pad.FreeCursor)
    C_Timer.After(1, pad.FreeCursor)
end

fm.On("LOOT_CLOSED", function() C_Timer.After(0.1, pad.FreeCursor) end)
