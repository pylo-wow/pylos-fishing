-- What the settings show; the kinds: Settings.lua.
local _, fm = ...
local L, LF = fm.L, fm.LF

local settings = {}
fm.settings = settings

local function redraw() if fm.Redraw then fm.Redraw() end end
local function rebind() fm.keys.Bind() end
-- the Open button hides while containers open by themselves
local function remacro()
    fm.keys.Refresh()
    if fm.boxes then fm.boxes.Update() end
    if fm.Redraw then fm.Redraw() end
end
local function retune() fm.tuning.Reapply() end
local function revolume() if fm.tuning.Volumes() then fm.soundTest.MusicAgain() end end
local function volume(field, label, tip)
    return { kind = "slider", field = field, label = label, tip = tip, min = 0, max = 100, unit = "%", dep = "loudSplash", play = true,
        value = function() return fm.tuning.Volume(field) end, changed = revolume }
end
local function replace() fm.PlaceWindows() end
local function repin() fm.poolMap.Refresh() end
local function reprice() fm.worth.Reset(); redraw() end

-- also on the journal's map (PoolMap.lua)
settings.POOL_ICONS = {
    { kind = "check", field = "poolMap", label = "Show pools", changed = repin,
      tip = "Also on the journal's maps. Your catches there: mouse over, in the journal click." },
    { kind = "slider", field = "poolMapSize", label = "Icon size", min = 8, max = 48, unit = " px", dep = "poolMap", changed = repin,
      tip = "Also on the journal's maps." },
    { kind = "slider", field = "poolMapOpacity", label = "Opacity", min = 10, max = 100, unit = "%", dep = "poolMap", changed = repin,
      tip = "Also on the journal's maps." },
}

local function resetPlaces()
    local char = fm.char
    char.windowPos, char.zenWindowPos, char.timerPos, char.zenTimerPos, char.journalPos, char.zenJournalPos = nil, nil, nil, nil, nil, nil
    fm.PlaceWindows()
    if InCombatLockdown() then
        fm.Print("Window places are reset after the fight.")
    else
        fm.Print("Window places reset.")
    end
end

-- the options that go back to the standard; keys and controller buttons have buttons of their own
local VALUE_KINDS = { check = true, slider = true, choice = true, step = true }
local function reset(groups)
    local callbacks, seen = {}, {}
    fm.db.barColors = nil
    for _, options in ipairs(groups) do
        for _, option in ipairs(options) do
            for _, toggle in ipairs(option.toggles or {}) do fm.db[toggle[1]] = fm.DEFAULTS.account[toggle[1]] end
            if VALUE_KINDS[option.kind] and option.field or option.toggles then
                if option.field then fm.db[option.field] = fm.DEFAULTS.account[option.field] end
                if option.changed and not seen[option.changed] then
                    seen[option.changed] = true
                    callbacks[#callbacks + 1] = { option.changed, fm.db[option.field] }
                end
            end
        end
    end
    -- each follow-up once, with every value already back
    for _, call in ipairs(callbacks) do
        local ok, err = pcall(call[1], call[2])
        if not ok then fm.Print(LF("Option not applied: %s", tostring(err))) end
    end
    if fm.settings.Refresh then fm.settings.Refresh() end
    redraw()
    fm.Print("Options reset.")
end

local function resetOptions()
    local groups = { settings.CAST }
    for _, page in ipairs(settings.Pages()) do
        for _, group in ipairs(page.groups) do groups[#groups + 1] = group.options end
    end
    reset(groups)
end

function settings.AskCast(button)
    fm.Ask({ title = L("Cast window"), text = L("Look, size and colors back to the standard. This cannot be undone."), yes = L("Reset"), anchor = button,
        run = function() reset({ settings.CAST }) end })
end

local function askOptions(button)
    fm.Ask({ title = L("Reset all options"), text = L("Keys, mount and records stay. This cannot be undone."), yes = L("Reset"), run = resetOptions, anchor = button })
end

local function clearPads()
    for _, slot in ipairs({ "padCast", "padStop", "padMount", "padWalk" }) do fm.pad.Clear(slot) end
end

-- (option.idle)
local function noAutoLoot()
    return fm.db.autoOpen and not fm.db.quickLoot and fm.GetCVar("autoLootDefault") ~= "1" and "needs auto loot" or nil
end

-- a sound that comes with something shown elsewhere
local function needs(field, shown, why)
    return function() return fm.db[field] and not fm.db[shown] and why or nil end
end

local function haveHealKit() return HealKitAnchor ~= nil end
local function haveTSM() return TSM_API ~= nil end
local function havePrices() return haveTSM() or fm.worth.Auctionator() end

local function slot(field, label, tip)
    return { kind = "pad", field = field, title = label, label = label, tip = tip }
end

local function fishing()
    return { name = "Fishing", groups = {
        { name = "Keybinds", note = "Only in fishing mode. X clears a key.", options = {
            "Keyboard and mouse",
            { kind = "key", field = "castKey", label = "Cast key",
              tip = "Casts and reels in." },
            { kind = "key", field = "castKey2", label = "Second cast key" },
            { kind = "check", field = "rightClickCast", label = "Cast with right click", changed = function() rebind(); retune() end,
              tip = "Double click casts, one click reels in. No right click move while fishing." },
            { kind = "key", field = "keyMount", label = "Mount key" },
            { kind = "key", field = "keyWalk", label = "Water walking key",
              tip = "Drinks the draught when due. Otherwise the game keeps it." },
            "Controller",
            slot("padCast", "Fish button", "Same as the cast key."),
            slot("padStop", "Reel-in button", "Ends a cast without a catch. Also stops applying a lure."),
            slot("padMount", "Mount button", "Pick the mount: right click the mount button in the cast window."),
            slot("padWalk", "Water walking button", "Drinks the draught when due. Otherwise the game keeps it."),
            { kind = "buttons", label = "All buttons", buttons = {
                { "A, B, X, Y", 100, function() fm.pad.Defaults() end, tip = "A: fish. B: reel in. X: draught. Y: mount." },
                { "Clear", 100, clearPads, tip = "Frees all four buttons." },
            } },
            { kind = "text", label = "Left stick press: autorun",
              tip = "Unless bound above." },
            { kind = "check", field = "noSoftEnemy", label = "Ignore mobs and players", changed = retune,
              tip = "For controller targeting. Not in a fight." },
        } },
        { name = "Automatic", options = {
            "Start",
            { kind = "check", field = "equipMode", label = "Equipping a pole starts fishing mode",
              tip = "Waits in a fight." },
            "Gear",
            { kind = "check", field = "autoGear", label = "Wear fishing gear",
              tip = "Best gear and pole, your own afterwards. Rings and trinkets stay." },
            { kind = "check", field = "fightSwap", label = "Weapon in a fight",
              tip = "The pole returns afterwards." },
            "Supplies",
            { kind = "check", field = "autoSupplies", label = "Use lure and food", changed = remacro,
              tip = "The weakest pair with which no fish gets away, else the strongest. None if every fish would get away. Luremaster: always a lure." },
            { kind = "check", field = "walkWarn", label = "Water walking warning",
              tip = "30 seconds before it ends: screen, chat, sound." },
            "Loot",
            { kind = "check", field = "quickLoot", label = "Loot without window", changed = retune,
              tip = "Catches go straight to the bags." },
            { kind = "check", field = "autoOpen", label = "Open containers", changed = remacro, idle = noAutoLoot,
              tip = "Needs auto loot and 5 free bag slots." },
        } },
        { name = "Sound", options = {
            "Addon sounds",
            { kind = "check", field = "alertSound", label = "Alerts",
              tip = "Announcements, meal finished, lure on, bobber far away." },
            { kind = "check", field = "catchSound", label = "Valuable catches", idle = needs("catchSound", "catchEffects", "needs catch display"),
              tip = "Green items and catches worth far more than usual in the zone. Three steps." },
            { kind = "check", field = "cardSound", label = "Card reveal", idle = needs("cardSound", "cardReveal", "needs card reveal") },
            "Volumes while fishing",
            { kind = "check", field = "loudSplash", label = "Own volumes", changed = retune,
              tip = "Your usual ones return afterwards. Pet sounds off, background sound on." },
            volume("volumeMaster", "Master volume", "Until moved: your own volume."),
            volume("volumeSFX", "Sound effects", "With the splash."),
            volume("volumeMusic", "Music", "Until moved: 30% of your own."),
            volume("volumeAmbience", "Ambience"),
            volume("volumeDialog", "Dialog"),
        } },
        { name = "Session and data", empty = { "Prices", "Auction prices need the addon TradeSkillMaster or Auctionator. Without: vendor prices." }, options = {
            { kind = "step", field = "sessionGapMin", label = "Session ends after", min = 5, max = 60, step = 5, unit = " min",
              tip = "Time without a cast. Reloads do not count." },
            { kind = "check", field = "useBaganator", label = "Bank data from Baganator", visible = fm.HasBaganator,
              tip = "For Gear in the journal. Else: your last bank visit." },
            "Prices",
            { kind = "choice", field = "tsmSource", label = "TSM price source", changed = reprice, options = fm.worth.SOURCES, visible = haveTSM,
              tip = "Default: sale average, market value, cheapest offer. Auctionator goes first." },
            { kind = "slider", field = "ahMinOverVendor", label = "Auction must beat vendor by", min = 0, max = 100, unit = "%", changed = reprice, visible = havePrices,
              tip = "Below: vendor price." },
        } },
    } }
end

local function placeCast() fm.castBar.Place() end
-- each look of the cast window shows only its own options
local function inArcs() return fm.db.castLook == "arcs" end
local function inWindow() return not inArcs() end
local function byIcon() return fm.db.arcIconColors and "" end

-- in a small window beside the cast window (CastOptions.lua)
settings.CAST = {
    { kind = "choice", field = "castLook", label = "Look", changed = placeCast,
      options = { { "window", "Window" }, { "arcs", "Arcs" } },
      tip = "Arcs around the character: cast on the left, lure and food on the right. They do not follow the camera. Waits in a fight." },
    { kind = "choice", field = "arcStyle", label = "Arc style", visible = inArcs,
      options = { { "liquid", "Vial" }, { "line", "Current" }, { "clean", "Still water" }, { "simple", "Simple" } } },
    { kind = "choice", field = "themeCast", label = "Theme", visible = inWindow, changed = fm.ApplyTheme, options = fm.THEMES },
    { kind = "slider", field = "castScale", narrow = true, label = "Size", min = 60, max = 150, unit = "%", visible = inWindow, changed = placeCast,
      tip = "Also the catch display. Waits in a fight." },
    { kind = "slider", field = "arcScale", narrow = true, label = "Size", min = 50, max = 250, unit = "%", visible = inArcs, changed = placeCast,
      tip = "Also the catch display. Waits in a fight." },
    { kind = "slider", field = "arcOpacity", narrow = true, label = "Opacity", min = 10, max = 100, unit = "%", visible = inArcs,
      changed = function() local veil = fm.castBar.veil; veil:SetAlpha(veil:GetAlpha()) end,
      tip = "Arcs, icons and texts." },
    { kind = "check", field = "arcFadeButtons", label = "Fade buttons", visible = inArcs,
      tip = "Clear under the mouse." },
    { kind = "check", field = "catchEffects", label = "Show", section = "Catch display",
      tip = "Also the light at a skill-up." },
    { kind = "slider", field = "catchOpacity", label = "Opacity", section = "Catch display", narrow = true, min = 10, max = 100, unit = "%", dep = "catchEffects" },
    { kind = "choice", field = "catchSide", label = "Side", section = "Catch display", visible = inArcs, dep = "catchEffects",
      options = { { "left", "Left" }, { "right", "Right" } } },
    { kind = "color", color = "cast", label = "Cast", section = "Bar colors" },
    { kind = "color", color = "mount", label = "Mount", section = "Bar colors" },
    { kind = "check", field = "arcIconColors", label = "Lure and food in icon colors", section = "Bar colors" },
    { kind = "color", color = "lure", label = "Lure", section = "Bar colors", idle = byIcon },
    { kind = "color", color = "food", label = "Food", section = "Bar colors", idle = byIcon },
    { kind = "color", color = "early", label = "Too early for a bite", section = "Bar colors" },
    { kind = "color", color = "good", label = "Catch, done", section = "Bar colors" },
    { kind = "color", color = "bad", label = "Failed, runs out", section = "Bar colors" },
}

local function display()
    return { name = "Display", groups = {
        { name = "Fish window", options = {
            { kind = "choice", field = "theme", label = "Theme", changed = fm.ApplyTheme, options = fm.THEMES,
              tip = "Also for all small windows." },
            { kind = "slider", field = "windowScale", label = "Size", min = 60, max = 150, unit = "%", changed = replace,
              tip = "Waits in a fight." },
            { kind = "slider", field = "catchLines", label = "Caught list rows", min = 5, max = 20, changed = redraw,
              tip = "The rest: mouse wheel." },
            { kind = "check", field = "showOnLogin", label = "Open at login",
              tip = "Only characters who can fish." },
            { kind = "check", field = "reopen", label = "Reopen after a reload",
              tip = "Also the journal." },
            { kind = "check", field = "extraWindow", label = "Event window",
              changed = function() fm.db.extrasAuto = nil; fm.extraWindow.Refresh() end, -- off and on: a closed one comes again
              tip = "Sundays in Stranglethorn Vale: countdown, Tastyfish, rare fish." },
            { kind = "check", field = "minimapButton", label = "Minimap button", changed = function() fm.mapButton.Refresh() end,
              tip = "Clicks: left fish window, middle fishing mode, right settings." },
        } },
        { name = "Cast window", options = {
            { kind = "check", field = "castTimer", label = "Show cast window", changed = function() fm.castBar.Apply() end,
              tip = "Next step, catch chance, buffs, buttons. Click on the fishing icon: same as the cast key." },
            { kind = "buttons", label = "Look, size, colors", more = settings.CAST, buttons = {
                { "Customize", 120, function() fm.castOptions.Open() end } } },
        } },
        { name = "Journal", options = {
            { kind = "choice", field = "themeJournal", label = "Theme", changed = fm.ApplyTheme, options = fm.THEMES },
            { kind = "slider", field = "journalScale", label = "Size", min = 80, max = 130, unit = "%", deferred = true,
              changed = function() fm.book.Place(); fm.book.Refresh() end, tip = "As far as the screen has room." },
            { kind = "check", field = "journalDock", label = "Dock like the game's windows", changed = function() fm.book.Dock() end,
              tip = "At the left edge, not movable. Closes when there is no room." },
            { kind = "check", field = "cardReveal", label = "Card reveal",
              tip = "New cards and tiers big on the screen. Off: chat line and banner." },
        } },
        { name = "Pools", options = {
            { kind = "check", field = "poolAsk", label = "Ask about pools",
              tip = "When a catch might be from a pool. Improves statistics and map." },
            { kind = "check", field = "poolKnown", label = "Pools not fished yet", changed = repin,
              tip = "Known places in grey. None in the new zones." },
            "World map",
            settings.POOL_ICONS[1], settings.POOL_ICONS[2], settings.POOL_ICONS[3],
            "Minimap",
            { kind = "check", field = "poolMinimap", label = "Show pools", changed = repin,
              tip = "Your catches there: mouse over." },
            { kind = "check", field = "poolMiniFade", label = "Hide close pools", dep = "poolMinimap", changed = repin,
              tip = "Fades from 40 yards, gone at 25." },
            { kind = "slider", field = "poolMiniSize", label = "Icon size", min = 8, max = 32, unit = " px", dep = "poolMinimap", changed = repin },
            { kind = "slider", field = "poolMiniOpacity", label = "Opacity", min = 10, max = 100, unit = "%", dep = "poolMinimap", changed = repin },
        } },
        { name = "Game UI", note = "Checked: hidden while fishing. Back in a fight.",
          notes = { ["Immersion mode"] = "Hides all but the world and this addon. Start: Immersion button or /pf immersion. End: Esc, Alt+Z or a question of the game. A fight pauses it until the next cast." }, options = {
            "Hide: bars and units",
            { kind = "check", field = "hideUnits", label = "Player, target, group", changed = retune,
              tip = "Also pet and focus." },
            { kind = "check", field = "hideBars", label = "Action bars", changed = retune,
              tip = "Keys still work." },
            { kind = "toggles", label = "Which bars", dep = "hideBars", changed = retune, toggles = { { "hideBar1", "1" }, { "hideBar2", "2" },
                { "hideBar3", "3" }, { "hideBar4", "4" }, { "hideBar5", "5" }, { "hideBar6", "6" }, { "hideBar7", "7" }, { "hideBar8", "8" },
                { "hideBarStance", "Stance" }, { "hideBarPet", "Pet" } },
              tip = "Lit: hidden. Numbers as in the game's settings. Controller bar: 1." },
            { kind = "check", field = "hideCastBar", label = "The game's cast bar", changed = retune },
            { kind = "check", field = "hideXP", label = "Experience bar", changed = retune,
              tip = "Also reputation." },
            { kind = "check", field = "hideBuffs", label = "Buffs and debuffs", changed = retune },
            { kind = "check", field = "hideCooldowns", label = "Cooldown manager", changed = retune },
            "Hide: screen edge",
            { kind = "check", field = "hideQuests", label = "Quest tracker", changed = retune,
              tip = "Also Questie." },
            { kind = "check", field = "hideMinimap", label = "Minimap", changed = retune,
              tip = "With all its buttons." },
            { kind = "check", field = "hideChat", label = "Chat", changed = retune,
              tip = "Also whispers and messages of this addon. Typing still works." },
            { kind = "check", field = "hideMenu", label = "Micro menu", changed = retune,
              tip = "Keys still work." },
            { kind = "check", field = "hideBags", label = "Bag buttons", changed = retune,
              tip = "Keys still work." },
            { kind = "check", field = "hideMeter", label = "Damage meter", changed = retune,
              tip = "Only the game's own." },
            { kind = "check", field = "hidePadHelp", label = "Controller button help", changed = retune,
              tip = "At the upper left." },
            { kind = "check", field = "hideSmall", label = "Small displays", changed = retune,
              tip = "Swing timers, broken armor, group finder eye, extra and zone abilities, top middle." },
            "Hide: world and addons",
            { kind = "check", field = "hideNames", label = "Names", changed = retune,
              tip = "Also nameplates." },
            { kind = "check", field = "hideHealKit", label = "HealKit", visible = haveHealKit, changed = retune },
            "Immersion mode",
            { kind = "check", field = "zenOwnPos", label = "Own window places", changed = replace,
              tip = "Apply only in immersion mode." },
            { kind = "check", field = "zenFade", label = "Fade windows",
              tip = "Clear under the mouse." },
        } },
    } }
end

local function commandLines()
    local lines = {}
    for i, text in ipairs(fm.HELP) do lines[i] = { note = L(text) } end
    return lines
end

local function help()
    return { name = "Help", groups = {
        { name = "New in this version", lines = fm.news.Lines },
        { name = "Chat commands", lines = commandLines },
        { name = "Reset", options = {
            { kind = "buttons", label = "Window places", buttons = { { "Reset", 120, resetPlaces } },
              tip = "Fish window, cast window and journal." },
            { kind = "buttons", label = "All options", buttons = { { "Reset", 120, askOptions } },
              tip = "Keys, mount and records stay." },
            { kind = "buttons", label = "All records", buttons = { { "Erase", 120, fm.AskWipe } },
              tip = "Catches, zones, journal and logs, for good. Options stay." },
        } },
    } }
end

-- a text among the options heads those after it: their section
local function sections(options)
    local out, section = {}, nil
    for _, option in ipairs(options) do
        if type(option) == "string" then section = option else option.section = section; out[#out + 1] = option end
    end
    return out
end

function settings.Pages()
    local pages = { fishing(), display(), help() }
    for _, page in ipairs(pages) do
        for _, group in ipairs(page.groups) do group.options = group.options and sections(group.options) end
    end
    return pages
end
