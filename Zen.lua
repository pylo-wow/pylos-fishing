-- Immersion mode: the game's own "hide the interface" (Alt+Z). A hidden UIParent shows nothing, takes no mouse and cannot be
-- undone by the game showing a bar again. What stays hangs on fm.Root(). The state is read from UIParent: Alt+Z, Esc or a
-- cinematic end it here as well. The names of other players go by game settings (Tuning.lua).

local _, fm = ...

local FADE_ALPHA = 0.35 -- the fish window while the mouse is elsewhere
local CATCH_ALPHA = 0.6 -- the catch display, only slightly

---------------- the root: a copy of UIParent that is not under it

local root
local onWorld, homePending = false, false
local rootPending = false -- scale or showing asked for in combat: the root holds protected buttons, it waits

-- same rectangle and scale as UIParent: numbers mean the same under both
local function FitRoot()
    if not root then return end
    if InCombatLockdown() then rootPending = true; return end
    root:SetScale(onWorld and UIParent:GetEffectiveScale() / WorldFrame:GetEffectiveScale() or 1)
end

-- Under WorldFrame the whole interface is drawn over the root, whatever its strata: there only in immersion mode. Not in
-- combat (protected buttons).
local function HomeRoot()
    if not root then return end
    local world = fm.zenActive and true or false
    if world == onWorld then return end
    if InCombatLockdown() then homePending = true; return end
    homePending, onWorld = false, world
    root:SetParent(world and WorldFrame or UIParent)
    root:SetAllPoints(UIParent)
    FitRoot()
end

local function FollowUIParent()
    if not root then return end
    if InCombatLockdown() then rootPending = true; return end
    root:SetShown(UIParent:IsShown() or fm.zenActive and true or false)
end

-- Parent for the windows that stay in immersion mode.
function fm.Root()
    if root then return root end
    root = CreateFrame("Frame", "PylosFishingRoot", UIParent)
    -- keeps its layer, and that of every frame under it, when the parent changes
    if root.SetFixedFrameStrata then root:SetFixedFrameStrata(true) end
    root:SetAllPoints(UIParent)
    FitRoot()
    UIParent:HookScript("OnHide", FollowUIParent)
    UIParent:HookScript("OnShow", function()
        if fm.zenActive then fm.ZenEnded() end
        FollowUIParent()
    end)
    fm.On("UI_SCALE_CHANGED", FitRoot)
    fm.On("DISPLAY_SIZE_CHANGED", FitRoot)
    fm.On("PLAYER_ENTERING_WORLD", FitRoot)
    return root
end

---------------- own positions in immersion mode (zenOwnPos)

-- Name of the saved position for the current mode: "windowPos" or "zenWindowPos".
function fm.PosField(field)
    if fm.zenActive and fm.db.zenOwnPos then return "zen" .. field:sub(1, 1):upper() .. field:sub(2) end
    return field
end

local placePending = false

-- Puts the windows where the current mode wants them; in combat later: the fish window holds protected buttons.
function fm.PlaceWindows()
    if InCombatLockdown() then placePending = true; return end
    placePending = false
    if fm.PlacePanel then fm.PlacePanel() end
    if fm.book then fm.book.Place() end
    if fm.castBar then fm.castBar.Place() end
end

-- Esc bound to our own button while immersion runs (more at ListenForEsc)
local keys, escPending

local function EscBinding(on)
    if InCombatLockdown() then escPending = not on or nil; return end
    escPending = nil
    if on then SetOverrideBindingClick(keys, true, "ESCAPE", "PylosFishingZenEsc") else ClearOverrideBindings(keys) end
end

fm.On("PLAYER_REGEN_ENABLED", function() -- what had to wait for the end of combat
    if escPending then EscBinding(false) end
    if homePending then HomeRoot() end
    if rootPending then
        rootPending = false
        FitRoot()
        FollowUIParent()
    end
    if placePending then fm.PlaceWindows() end
end)

---------------- Fading the fish window and the cast window

-- Fade together, and the mouse over one keeps all clear. frame(): the window or nil; over(): without it its own rectangle.
local together = { { frame = function() return fm.PanelFrame and fm.PanelFrame() end,
    over = function(panel) return panel:IsMouseOver() or fm.OverHung ~= nil and fm.OverHung() end } }
function fm.FadeTogether(frame, over) together[#together + 1] = { frame = frame, over = over } end

local fader
local FADE_TIME = 0.15 -- seconds from clear to faint and back
local goal = {} -- frame -> the alpha it is heading for

-- ten times a second: what every window should be heading for
local function Aim()
    local fading = fm.db.zenFade ~= false
    local onOne = false
    for _, w in ipairs(together) do -- the frame method: this client has no global MouseIsOver
        local frame = w.frame()
        if frame and frame:IsShown() then onOne = onOne or (w.over or frame.IsMouseOver)(frame) end
    end
    for _, w in ipairs(together) do
        local frame = w.frame()
        if frame then goal[frame] = (fading and not onOne) and FADE_ALPHA or 1 end
    end
    local meter = fm.castBar and fm.castBar.Frame() -- the cast window fades the same way
    local quick = fm.QuickFrame and fm.QuickFrame() -- and the quick buttons beside it: one window to the eye
    local over = (meter and fm.castBar.IsOver()) or (quick and quick:IsMouseOver())
    if meter then goal[fm.castBar.veil] = (fading and not over) and FADE_ALPHA or 1 end -- it dims both
    -- the catch display too; it covers the screen, so no mouse check
    local catches = fm.FlightStage and fm.FlightStage()
    if catches then goal[catches] = fading and CATCH_ALPHA or 1 end
end

-- every frame: the whole range in FADE_TIME
local function Approach(elapsed)
    local step = elapsed / FADE_TIME * (1 - FADE_ALPHA)
    for frame, target in pairs(goal) do
        local now = frame.GetAlpha and frame:GetAlpha() or 1
        if now ~= target then
            now = now < target and math.min(target, now + step) or math.max(target, now - step)
            frame:SetAlpha(now)
        end
    end
end

local function StartFade()
    fader = fader or CreateFrame("Frame", nil, WorldFrame)
    local since = 0
    fader:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since >= 0.1 then
            since = 0
            Aim()
        end
        Approach(elapsed)
    end)
    Aim()
end

local function StopFade()
    if fader then fader:SetScript("OnUpdate", nil) end
    goal = {}
    for _, w in ipairs(together) do
        local frame = w.frame()
        if frame then frame:SetAlpha(1) end
    end
    if fm.castBar then fm.castBar.veil:SetAlpha(1) end
    local catches = fm.FlightStage and fm.FlightStage()
    if catches then catches:SetAlpha(1) end
end

---------------- On and off

-- Esc ends immersion first. Not with RegisterGameMenuEscHandler: it taints the game menu ("blocked from an action only
-- available to the Blizzard UI"). An override binding takes Esc; should this client not let it be bound, the key frame does it
-- a moment later. Passing keys on has to be set before they come: set in OnKeyDown it counts for the next key only.
local function EscBound()
    local action = GetBindingAction and GetBindingAction("ESCAPE", true)
    return type(action) == "string" and action:find("PylosFishingZenEsc", 1, true) ~= nil
end

local function ListenForEsc(on)
    if on and not keys then
        keys = CreateFrame("Frame", "PylosFishingZenKeys", WorldFrame)
        pcall(keys.SetPropagateKeyboardInput, keys, true)
        keys:SetScript("OnKeyDown", function(_, key)
            if key == "ESCAPE" and not InCombatLockdown() and not EscBound() then
                C_Timer.After(0, function() if fm.zenActive then fm.Immerse(false) end end)
            end
        end)
        local esc = CreateFrame("Button", "PylosFishingZenEsc", keys)
        esc:SetScript("OnClick", function() if not Menu.GetManager():HandleESC() and not fm.CloseTopWindow() then fm.Immerse(false) end end)
    end
    if not keys then return end
    keys:EnableKeyboard(on)
    EscBinding(on)
end

-- The interface is back (by us or by anything else): drop the state.
function fm.ZenEnded()
    fm.zenActive = false
    if fm.char then fm.char.zenOn = nil end
    StopFade()
    ListenForEsc(false)
    HomeRoot()
    FollowUIParent()
    if fm.tuning then fm.tuning.HideNames(false) end
    if fm.db.zenOwnPos then fm.PlaceWindows() end
    if fm.book then C_Timer.After(0, fm.book.Dock) end -- back among the game's windows
    if fm.Redraw then fm.Redraw() end
end

local function Show()
    pcall(SetUIVisibility, true)
    if not UIParent:IsShown() then pcall(UIParent.Show, UIParent) end
end

local back = false -- a fight ended it

function fm.Immerse(on)
    if on == (fm.zenActive and true or false) then return end
    if on and InCombatLockdown() then
        -- leaving is tried anyway (see PLAYER_REGEN_DISABLED), not every client allows it
        fm.Print("Immersion mode has to wait until the fight is over.")
        return
    end
    if not on then
        Show()
        if fm.zenActive and UIParent:IsShown() then fm.ZenEnded() end -- the OnShow hook has done it already when the game showed UIParent
        return
    end
    back = false
    fm.Root()
    fm.zenActive = true
    ListenForEsc(true)
    fm.char.zenOn = true
    HomeRoot()
    root:Show()
    if fm.tuning then fm.tuning.HideNames(true) end
    if fm.db.zenOwnPos then fm.PlaceWindows() end
    -- what the Alt+Z key does: close menus and windows first (not ours), then hide
    local journal = fm.book and fm.book.IsShown()
    fm.keepWindows = true
    securecall("CloseMenus")
    securecall("CloseAllWindows")
    fm.keepWindows = false
    if journal then fm.book.Open() end -- the game closed it when it stood among its windows
    pcall(SetUIVisibility, false)
    StartFade()
    C_Timer.After(0.3, function() -- the game refused (the only way to know)
        if fm.zenActive and UIParent:IsShown() then
            fm.ZenEnded()
            fm.Print("the game would not hide the interface.")
        end
    end)
    if fm.Redraw then fm.Redraw() end
end

function fm.SwitchImmersion() fm.Immerse(not fm.zenActive) end

---------------- What ends immersion mode

-- The bars are needed. If an addon may not show the interface in combat, Alt+Z or Esc do. The first cast after the fight brings
-- immersion back: until then there may be loot to take.
fm.On("PLAYER_REGEN_DISABLED", function()
    if not fm.zenActive then return end
    Show()
    if not UIParent:IsShown() then return fm.Print("immersion mode is still on: press Alt+Z or Esc.") end
    if fm.zenActive then fm.ZenEnded() end
    back = fm.mode.on
end)
fm.WhenMode(function(on) if not on then back = false end end)
fm.Listen("LINE_OUT", function() if back and not InCombatLockdown() then fm.Immerse(true) end end)

-- Windows nobody can see: a loot window that did not close, a confirmation (bind on equip, summon, resurrect).
fm.On("LOOT_OPENED", function()
    C_Timer.After(0.5, function()
        if fm.zenActive and LootFrame and LootFrame:IsShown() then fm.Immerse(false) end
    end)
end)
fm.OnLogin(function()
    if type(StaticPopup_Show) == "function" then
        hooksecurefunc("StaticPopup_Show", function() if fm.zenActive then fm.Immerse(false) end end)
    end
    -- reloaded or logged out in immersion mode: the names in the world may still be off
    if fm.char and fm.char.zenOn then
        fm.char.zenOn = nil
        pcall(SetUIVisibility, true)
    end
end)
