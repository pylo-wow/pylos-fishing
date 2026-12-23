-- Immersion mode: the game's own "hide the interface" (Alt+Z, SetUIVisibility).
--
-- No alpha tricks, no cover frames, no frame lists: everything the game draws sits under UIParent, and a hidden
-- UIParent shows nothing, shows no tooltips, takes no mouse (the world gets every click, so the double
-- right-click works anywhere) and cannot be undone by the game putting a bar back (its Show calls run under a
-- hidden parent). Nameplates and other in-world UI follow the same switch, as with Alt+Z.
-- What has to stay (cast timer, fish window, catch effects) hangs on fm.Root() instead of on UIParent.
-- The state is read from UIParent, not guessed: Alt+Z, Esc, a cinematic or the game's own code showing UIParent
-- ends zen here as well.
-- The names of other players are switched off with game settings (Tuning.lua), nothing else is hidden by hand.

local _, fm = ...

local FADE_ALPHA = 0.35 -- the fish window while the mouse is elsewhere
local CATCH_ALPHA = 0.6 -- the catch display, only slightly

--------------------------------------------------------------------
-- The root: a copy of UIParent that is not under it
--------------------------------------------------------------------

local root
local onWorld, homePending = false, false
local rootPending = false -- scale or showing asked for in combat: the root holds protected buttons, it waits

-- Same rectangle and same scale as UIParent, so numbers (positions, offsets, sizes) mean the same under both.
local function FitRoot()
    if not root then return end
    if InCombatLockdown() then rootPending = true; return end
    root:SetScale(onWorld and UIParent:GetEffectiveScale() / WorldFrame:GetEffectiveScale() or 1)
end

-- the root hangs on UIParent and moves to WorldFrame only for immersion mode. Under
-- WorldFrame the whole interface is drawn over it, whatever its frame strata. Not in combat (protected buttons).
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

-- Parent for the windows that stay in immersion mode. Follows UIParent (cinematics, Alt+Z) except in immersion mode.
function fm.Root()
    if root then return root end
    root = CreateFrame("Frame", "PylosFishingRoot", UIParent)
    -- keeps its layer when it changes its parent (HomeRoot), and with it every frame under it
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

--------------------------------------------------------------------
-- Own positions in immersion mode
--------------------------------------------------------------------
-- With the option zenOwnPos the windows (fish window, cast timer) are moved to positions of their own while zen
-- mode runs and back to the normal ones when it ends. A window moved in immersion mode saves to the zen position, the
-- normal one is not touched. Without a zen position the window stays where it is.

-- Name of the saved position for the current mode: "windowPos" or "zenWindowPos".
function fm.PosField(field)
    if fm.zenActive and fm.db.zenOwnPos then return "zen" .. field:sub(1, 1):upper() .. field:sub(2) end
    return field
end

local placePending = false

-- Puts the windows where the current mode wants them (later when in combat: the fish window holds protected buttons).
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

--------------------------------------------------------------------
-- Fading the fish window and the cast timer
--------------------------------------------------------------------

-- The fish window with what hangs at it (Notice.lua), the journal and its small windows: one to the eye, so they fade together
-- and the mouse over one keeps all clear. frame(): the window or nil; over(): without it the frame's own rectangle counts.
local together = { { frame = function() return fm.PanelFrame and fm.PanelFrame() end,
    over = function(panel) return panel:IsMouseOver() or fm.OverHung ~= nil and fm.OverHung() end } }
function fm.FadeTogether(frame, over) together[#together + 1] = { frame = frame, over = over } end

local fader
local FADE_TIME = 0.15 -- seconds from clear to faint and back
local goal = {} -- frame -> the alpha it is heading for

-- Looks where the mouse is (ten times a second) and says what every window should be heading for.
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
    local meter = fm.castBar and fm.castBar.Frame() -- the cast timer fades the same way
    local quick = fm.QuickFrame and fm.QuickFrame() -- and the quick buttons beside it: one window to the eye
    local over = (meter and meter:IsMouseOver()) or (quick and quick:IsMouseOver())
    if meter then goal[fm.castBar.veil] = (fading and not over) and FADE_ALPHA or 1 end -- it dims both
    -- the catch display too; it covers the screen, so no mouse check
    local catches = fm.FlightStage and fm.FlightStage()
    if catches then goal[catches] = fading and CATCH_ALPHA or 1 end
end

-- Every frame: a change of alpha runs over FADE_TIME instead of jumping (the whole range in that time).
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

--------------------------------------------------------------------
-- On and off
--------------------------------------------------------------------

-- Esc ends zen first (before the casting step of the game takes the key while the line is out). Not with
-- RegisterGameMenuEscHandler: registering from an addon taints the game's list of Esc handlers, and the game menu
-- then ran tainted ("PylosFishing has been blocked from an action only available to the Blizzard UI"). A frame that
-- listens to the keyboard only while immersion mode runs does the same without touching the game's code.
-- Every key goes on to the game: passing a key on is set before keys come, set in OnKeyDown it only counts for the
-- next key (in game, dev doc), and the first key after the start was swallowed (the cast key, W).
-- Esc is taken by an override binding on a button of our own while immersion runs. Should this client not let ESCAPE
-- be bound, the key frame ends immersion a moment later (then the game sees Esc too). Bindings change only out of
-- combat: one left in a fight is cleared after it. An open window of ours closes first (Window.lua), one for each press:
-- so the key frame stays quiet while the binding works.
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
        esc:SetScript("OnClick", function() if not fm.CloseTopWindow() then fm.Immerse(false) end end)
    end
    if not keys then return end
    keys:EnableKeyboard(on)
    EscBinding(on)
end

-- The interface is back (by us or by anything else): drop the state.
function fm.ZenEnded()
    fm.zenActive, fm.zenByMode = false, false
    if fm.char then fm.char.zenOn = nil end
    StopFade()
    ListenForEsc(false)
    HomeRoot()
    FollowUIParent()
    if fm.tuning then fm.tuning.HideNames(false) end
    if fm.db.zenOwnPos then fm.PlaceWindows() end
    if fm.Redraw then fm.Redraw() end
end

local function Show()
    pcall(SetUIVisibility, true)
    if not UIParent:IsShown() then pcall(UIParent.Show, UIParent) end
end

-- byMode: zen was started with fishing mode and ends with it.
function fm.Immerse(on, byMode)
    if on == (fm.zenActive and true or false) then return end
    if InCombatLockdown() then
        if on then fm.Print("Immersion mode has to wait until the fight is over.") end
        -- leaving is tried anyway (see PLAYER_REGEN_DISABLED), not every client allows it
        if on then return end
    end
    if not on then
        Show()
        if fm.zenActive and UIParent:IsShown() then fm.ZenEnded() end -- the OnShow hook has done it already when the game showed UIParent
        return
    end
    fm.Root()
    fm.zenActive, fm.zenByMode = true, byMode and true or false
    ListenForEsc(true)
    fm.char.zenOn = true
    HomeRoot()
    root:Show()
    if fm.tuning then fm.tuning.HideNames(true) end
    if fm.db.zenOwnPos then fm.PlaceWindows() end
    -- what the Alt+Z key does: close menus and windows first (not ours), then hide
    fm.keepWindows = true
    securecall("CloseMenus")
    securecall("CloseAllWindows")
    fm.keepWindows = false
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

--------------------------------------------------------------------
-- What ends immersion mode
--------------------------------------------------------------------

-- Fishing mode turns off (only if it started zen).
fm.WhenMode(function(on)
    if on then
        if fm.db.zenAuto and not InCombatLockdown() then fm.Immerse(true, true) end
    elseif fm.zenByMode then
        fm.Immerse(false)
    end
end)

-- Combat: the bars are needed. Whether an addon may show the interface in combat is not known; if it does not
-- work Alt+Z or Esc (the game's own keys) do.
fm.On("PLAYER_REGEN_DISABLED", function()
    if not fm.zenActive then return end
    Show()
    if UIParent:IsShown() then fm.ZenEnded() else fm.Print("immersion mode is still on: press Alt+Z or Esc.") end
end)

-- Windows that nobody can see in immersion mode: a loot window that did not close (full bags, auto loot off), a
-- confirmation (bind on equip, summon, resurrect).
fm.On("LOOT_OPENED", function()
    C_Timer.After(0.5, function()
        if fm.zenActive and LootFrame and LootFrame:IsShown() then fm.Immerse(false) end
    end)
end)
fm.OnLogin(function()
    if type(StaticPopup_Show) == "function" then
        hooksecurefunc("StaticPopup_Show", function() if fm.zenActive then fm.Immerse(false) end end)
    end
    -- reloaded or logged out during zen: the game comes back with the interface, the in-world part may not
    if fm.char and fm.char.zenOn then
        fm.char.zenOn = nil
        pcall(SetUIVisibility, true)
    end
end)
