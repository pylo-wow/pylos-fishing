-- Protected buttons for the cast key, the macro they run, and the key bindings of the fishing mode.
local _, fm = ...
local keys = {}
fm.keys = keys

local LOCK = 0.3  -- seconds after the cast in which the keys do nothing
local LATE = 0.04 -- rebinding timers run a little after the moment they are meant for

local owner = CreateFrame("Frame") -- owns every override binding

local function newButton(name, template, ...)
    local button = CreateFrame("Button", name, WorldFrame, template)
    button:SetSize(1, 1)
    button:SetPoint("BOTTOMLEFT", WorldFrame, "BOTTOMLEFT")
    button:RegisterForClicks(...)
    return button
end

local castButton = newButton("PylosFishingKey", "SecureActionButtonTemplate", "AnyUp", "AnyDown")
local mouseButton = newButton("PylosFishingMouse", "SecureActionButtonTemplate", "AnyUp")
mouseButton:SetAttribute("useOnKeyDown", false)
newButton("PylosFishingIdle", nil, "AnyUp", "AnyDown") -- a second press right after the cast must not cancel it
-- a friendly target while the line is out: the key only clears it, the next press reels in (the cast button would cast
-- again and lose the fish)
local clearButton = newButton("PylosFishingClear", "SecureActionButtonTemplate", "AnyUp", "AnyDown")
clearButton:SetAttribute("type", "macro")
clearButton:SetAttribute("macrotext", "/cleartarget")
local cancelButton = newButton("PylosFishingCancel", "SecureActionButtonTemplate", "AnyUp", "AnyDown")
cancelButton:SetAttribute("type", "macro")
cancelButton:SetAttribute("macrotext", "/stopcasting")
local mountButton = newButton("PylosFishingMount", "SecureActionButtonTemplate", "AnyUp") -- secure: casts a picked form (BuffIcons.lua)
mountButton:SetAttribute("useOnKeyDown", false)
mountButton:HookScript("PostClick", function() fm.ToggleMount() end)
fm.mountButtons = fm.mountButtons or {}
fm.mountButtons[#fm.mountButtons + 1] = mountButton
local walkButton = newButton("PylosFishingWalk", "SecureActionButtonTemplate", "AnyUp")
walkButton:SetAttribute("useOnKeyDown", false)
walkButton:SetAttribute("type", "macro")
walkButton:HookScript("PostClick", function() fm.steps.WhenUsed(fm.steps.WALK_POTION, "Potion") end)

local loaded                    -- macro text the cast buttons hold now
local pendingRefresh = false    -- a Refresh was asked for in combat
local pendingBind = false       -- a Bind was asked for in combat
local lockEnd = 0               -- the keys do nothing until this time
local applying = false          -- a lure is being applied
local lastDue = false           -- water walking potion was due at the last look
local bindCount = 0             -- counts Bind runs, to see whether anything rebound meanwhile
local heldCount                 -- bindCount right after a double right click bound BUTTON2
local lastRight                 -- time of the last single right press

-- the keyboard keys of the addon: a key can only have one job
local KEY_FIELDS = { castKey = "cast key", keyMount = "mount key", keyWalk = "water walking key" }
function keys.Clash(field, combo)
    for other, name in pairs(KEY_FIELDS) do
        if other ~= field and fm.db[other] == combo then return name end
    end
end

local function isOut()
    return fm.line.outSince ~= nil and fm.line.IsOut()
end

-- the interact target is only our bobber while it is within reach (or cannot be told)
local function hookable(out)
    local state = fm.line.bobber
    return out and keys.CanInteract() and (state == "reached" or state == "unknown")
end

-- Before the first bite is possible the key casts again, to put the bobber elsewhere.
local function tooEarly(out)
    if not out or fm.db.recastEarly == false then return false end
    local first = fm.line.BiteSpan()
    return first ~= nil and GetTime() - fm.line.outSince < first
end

function keys.Bound()
    local list, db = {}, fm.db
    if db.castKey and db.castKey ~= "" then list[1] = db.castKey end
    if db.padCast and db.padCast ~= "" and db.padCast ~= db.castKey and fm.pad.Active() then list[#list + 1] = db.padCast end
    return list
end

function keys.Label(key)
    if key:find("PAD", 1, true) then
        local ok, text = pcall(GetBindingText, key)
        if ok and text and text ~= "" then return text end
    end
    return key
end

function keys.Names()
    local names = {}
    for _, key in ipairs(keys.Bound()) do names[#names + 1] = keys.Label(key) end
    if #names == 0 then return nil end
    return table.concat(names, " / ")
end

-- the game's key format: capitals, digits and underscores, optional modifiers joined by "-"
function keys.Valid(text)
    if type(text) ~= "string" or text == "" then return false end
    for part in (text .. "-"):gmatch("([^-]*)-") do
        if not part:match("^[A-Z0-9_]+$") then return false end
    end
    return true
end

-- the game action a key already covers, nil when none or when it is ours
function keys.Taken(key)
    local ok, action = pcall(GetBindingAction, key, true)
    if not ok or not action or action == "" or action:lower():find("pylosfishing", 1, true) then return nil end
    return action
end

function keys.CanInteract()
    return rawget(_G, "BINDING_NAME_INTERACTTARGET") ~= nil
end

function keys.Macro()
    local db = fm.db
    local step, item = fm.steps.Now()
    local lines, tag = {}, ""
    if db.fightSwap then
        for _, slot in ipairs({ fm.MAIN_HAND, fm.OFF_HAND }) do
            local weapon = fm.char.usualGear and fm.char.usualGear[slot]
            local name = weapon and fm.ItemName(weapon)
            if name then
                lines[#lines + 1] = "/equipslot [combat] " .. slot .. " " .. name
                tag = " [nocombat]" -- everything after the swap lines is for out of combat only
            end
        end
    end
    lines[#lines + 1] = "/cleartarget [nocombat]" -- a selected NPC would take the interact key
    local actions
    if step == "choose" or step == "eating" then
        actions = {}
    elseif step == "pole" then
        local name = fm.ItemName(item)
        actions = name and { "/equip" .. tag .. " " .. name }
    elseif step == "lure" then
        local name = fm.ItemName(item)
        actions = name and { "/use" .. tag .. " " .. name, "/use" .. tag .. " 16" }
    elseif step == "food" or step == "walk" then
        actions = { "/use" .. tag .. " item:" .. item }
    elseif step == "open" then
        local c = fm.boxes.Next()
        if c then
            item = c.id
            actions = { "/use" .. tag .. " " .. c.bag .. " " .. c.slot }
        end
    end
    if not actions then
        step, item = nil, nil
        actions = { "/cast" .. tag .. " " .. fm.skillName }
    end
    fm.steps.step, fm.steps.item = step, item
    for _, action in ipairs(actions) do lines[#lines + 1] = action end
    return table.concat(lines, "\n")
end

local function load(text)
    local step, item = fm.steps.step, fm.steps.item
    -- the two-line macro would use the pole itself when the lure is already on, so a lure is used as an item
    local lure = step == "lure" and fm.ItemName(item) or nil
    for _, button in ipairs({ castButton, mouseButton }) do
        button:SetAttribute("macrotext", text)
        button:SetAttribute("type", lure and "item" or "macro")
        button:SetAttribute("item", lure)
        button:SetAttribute("target-slot", lure and 16 or nil)
    end
    loaded = text
end

function keys.Refresh()
    if not fm.skillName then return end
    if InCombatLockdown() then
        pendingRefresh = true
        return
    end
    pendingRefresh = false
    if fm.ApplyMountForm then fm.ApplyMountForm() end
    local text = keys.Macro()
    if text ~= loaded then load(text) end
end

function keys.Bind()
    if InCombatLockdown() then
        pendingBind = true
        return
    end
    pendingBind = false
    bindCount = bindCount + 1
    ClearOverrideBindings(owner)
    if not fm.mode.on then return end
    local db, line = fm.db, fm.line
    local out = isOut()
    local locked = GetTime() < lockEnd
    local function click(key, button) SetOverrideBindingClick(owner, true, key, button) end
    local function action(key, name) SetOverrideBinding(owner, true, key, name) end

    if fm.pad.Active() then
        local function free(key)
            return key and key ~= "" and key ~= db.padCast and key ~= db.padStop and key ~= db.castKey
        end
        local mount, walk = db.padMount, db.padWalk
        if db.padStop and db.padStop ~= "" and db.padStop ~= db.padCast and (out or applying) then
            click(db.padStop, "PylosFishingCancel")
        end
        if free(mount) then click(mount, "PylosFishingMount") end
        if free(walk) and walk ~= mount and fm.steps.WalkDue() then click(walk, "PylosFishingWalk") end
        if free("PADLSTICK") and mount ~= "PADLSTICK" and walk ~= "PADLSTICK" then
            action("PADLSTICK", "TOGGLEAUTORUN")
        end
    end

    -- the mount and the draught on keys of the keyboard, as on the controller
    local function keyFree(key) return key and key ~= "" and key ~= db.castKey end
    if keyFree(db.keyMount) then click(db.keyMount, "PylosFishingMount") end
    if keyFree(db.keyWalk) and db.keyWalk ~= db.keyMount and fm.steps.WalkDue() then click(db.keyWalk, "PylosFishingWalk") end

    local reach = hookable(out)
    if reach and db.rightClickCast and not locked then action("BUTTON2", "INTERACTTARGET") end
    local early = tooEarly(out)
    for _, key in ipairs(keys.Bound()) do
        if locked or (out and line.bobber == "flying") then
            click(key, "PylosFishingIdle")
        elseif reach and db.keyReels and not early then
            action(key, "INTERACTTARGET")
        elseif out and line.bobber == "friend" and not early then
            click(key, "PylosFishingClear")
        else
            click(key, "PylosFishingKey")
        end
    end
end

-- Called by Mode when combat starts, just before the lock sets in.
function keys.ForCombat(withWeapons)
    castButton:SetAttribute("type", "macro")
    mouseButton:SetAttribute("type", "macro")
    loaded, pendingRefresh = nil, true -- the buttons are rebuilt after combat
    if fm.mode.on then ClearOverrideBindings(owner) end
    if withWeapons then
        for _, key in ipairs(keys.Bound()) do SetOverrideBindingClick(owner, true, key, "PylosFishingKey") end
    end
end

local function bindLater(delay)
    C_Timer.After(delay, function() keys.Bind() end)
end

-- The cast key is reported twice, down and up. Only the one the game acts on counts: its own setting decides for
-- the key, the mouse always acts on release.
local function hookClicks(button)
    local function mine(down)
        local onDown = button == castButton and fm.GetCVar("ActionButtonUseKeyDown") == "1"
        return (down and true or false) == onDown and not InCombatLockdown()
    end
    button:HookScript("PreClick", function(_, _, down)
        if not mine(down) then return end
        local steps = fm.steps
        if steps.step == "pole" then
            fm.rod.KeepWeapons()
            fm.char.poleID = steps.item
        elseif steps.step == "choose" then
            fm.rod.Offer(true)
        end
    end)
    button:HookScript("PostClick", function(_, _, down)
        if not mine(down) then return end
        local had = fm.steps.step
        fm.steps.Pressed()
        C_Timer.After(0.3, function() keys.Refresh() end)
        if had then fm.pad.FreeCursorSoon() end
        if button == mouseButton then keys.Bind() end
    end)
end
hookClicks(castButton)
hookClicks(mouseButton)

-- Two quick right presses: the second one binds BUTTON2 while still held, so the release already acts.
local function rebindAfterMouse(count)
    if heldCount ~= count then return end
    heldCount = nil
    if bindCount == count then keys.Bind() end
end

WorldFrame:HookScript("OnMouseDown", function(_, button)
    if button ~= "RightButton" or not fm.mode.on or not fm.db.rightClickCast or InCombatLockdown() then return end
    local now = GetTime()
    local gap = lastRight and now - lastRight
    if not (gap and gap > 0.04 and gap < 0.4) then
        lastRight = now
        return
    end
    lastRight = nil
    local out = isOut()
    if hookable(out) and not tooEarly(out) then
        SetOverrideBinding(owner, true, "BUTTON2", "INTERACTTARGET")
    else
        SetOverrideBindingClick(owner, true, "BUTTON2", "PylosFishingMouse")
    end
    bindCount = bindCount + 1
    local count = bindCount
    heldCount = count
    C_Timer.After(0.8, function() rebindAfterMouse(count) end)
end)

fm.On("GLOBAL_MOUSE_UP", function(button)
    local count = heldCount
    if button == "RightButton" and count then
        C_Timer.After(0.05, function() rebindAfterMouse(count) end)
    end
end)

fm.OnLogin(function()
    walkButton:SetAttribute("macrotext", "/use item:" .. fm.steps.WALK_POTION)
    keys.Refresh()
end)

fm.On("BAG_UPDATE_DELAYED", function() keys.Refresh() end)

-- the preview of "eating" ends when the buff arrives: offer the cast at once
fm.On("UNIT_AURA", function(unit)
    if unit == "player" and fm.steps.step == "eating" and fm.steps.Now() ~= "eating" then keys.Refresh() end
end)

fm.On("PLAYER_REGEN_ENABLED", function()
    if pendingRefresh then keys.Refresh() end
    if pendingBind or fm.mode.on then keys.Bind() end
end)

fm.OnTick(function()
    if not fm.mode.on then return end
    local due = fm.steps.WalkDue() and true or false
    if due ~= lastDue then
        lastDue = due
        keys.Bind()
    end
    if InCombatLockdown() or isOut() then return end
    local step, item = fm.steps.Now()
    if step ~= fm.steps.step or item ~= fm.steps.item then keys.Refresh() end
end)

-- a lure being applied changes what the exit key of a controller does
for _, event in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_STOP" }) do
    fm.On(event, function(unit, _, spellID)
        if unit ~= "player" or fm.IsHidden(spellID) or not fm.data.LURE_SPELLS[spellID] then
            return
        end
        local now = event == "UNIT_SPELLCAST_START"
        if now ~= applying then
            applying = now
            if fm.mode.on then keys.Bind() end
        end
    end)
end

fm.Listen("LINE_OUT", function()
    lockEnd = GetTime() + LOCK
    if not fm.mode.on then return end
    keys.Bind()
    bindLater(LOCK + LATE)
    local first = fm.line.BiteSpan()
    if first and first > 0 and fm.db.recastEarly ~= false then bindLater(first + LATE) end
end)

fm.Listen("LINE_IN", function()
    lockEnd = 0
    if not fm.mode.on then return end
    keys.Bind()
    C_Timer.After(0.2, function()
        keys.Bind()
        if fm.Redraw then fm.Redraw() end
    end)
end)

fm.Listen("BOBBER", function()
    if fm.mode.on then keys.Bind() end
end)
