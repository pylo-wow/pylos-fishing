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
    { kind = "check", field = "poolMap", label = "Pools on the world map", changed = repin,
      tip = "Shows the pools on the world map and on the maps of the journal. The mouse over one says what you caught there, in the journal a click." },
    { kind = "slider", field = "poolMapSize", label = "World map: icon size", min = 8, max = 48, unit = " px", dep = "poolMap", changed = repin,
      tip = "Size of the pool icons on the world map and on the maps of the journal." },
    { kind = "slider", field = "poolMapOpacity", label = "World map: icon opacity", min = 10, max = 100, unit = "%", dep = "poolMap", changed = repin,
      tip = "How solid the pool icons on the world map and on the maps of the journal are." },
}

local function resetPlaces()
    local char = fm.char
    char.windowPos, char.zenWindowPos, char.timerPos, char.zenTimerPos, char.journalPos, char.zenJournalPos = nil, nil, nil, nil, nil, nil
    char.arcPos, char.zenArcPos = nil, nil
    fm.PlaceWindows()
    if InCombatLockdown() then
        fm.Print("All windows go back to their places after the fight.")
    else
        fm.Print("All windows are back in their places.")
    end
end

-- the options that go back to the standard; keys and controller buttons have buttons of their own
local VALUE_KINDS = { check = true, slider = true, choice = true, step = true }
local function resetOptions()
    local callbacks, seen = {}, {}
    for _, page in ipairs(settings.Pages()) do
        for _, group in ipairs(page.groups) do
            for _, option in ipairs(group.options or {}) do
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
    end
    -- each follow-up once, with every value already back
    for _, call in ipairs(callbacks) do
        local ok, err = pcall(call[1], call[2])
        if not ok then fm.Print(LF("An option could not be applied: %s", tostring(err))) end
    end
    if fm.settings.Refresh then fm.settings.Refresh() end
    redraw()
    fm.Print("All options are back to the standard.")
end

local function askOptions(button)
    fm.Ask({ title = L("Reset all options"), text = L("All options go back to the standard. This cannot be undone."), yes = L("Reset"), run = resetOptions, anchor = button })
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

local function slot(field, title, label, tip)
    return { kind = "pad", field = field, title = title, label = label, tip = tip }
end

local function fishing()
    return { name = "Fishing", groups = {
        { name = "Keybinds", options = {
            "Keyboard and mouse",
            { kind = "key", field = "castKey", label = "Cast key",
              tip = "Throws the line and reels in while fishing mode is on. X clears it." },
            { kind = "key", field = "castKey2", label = "Second cast key",
              tip = "Another key that does the same as the cast key. X clears it." },
            { kind = "check", field = "rightClickCast", label = "Cast with the right mouse button", changed = function() rebind(); retune() end,
              tip = "Double right click throws the line, one right click reels in. The game's right click move is off while fishing." },
            { kind = "key", field = "keyMount", label = "Mount key",
              tip = "Mounts and dismounts while fishing mode is on. X clears it." },
            { kind = "key", field = "keyWalk", label = "Water walking key",
              tip = "Drinks the draught when it is due; otherwise the game keeps the key. X clears it." },
            "Controller",
            slot("padCast", "Fish", "Fish button", "Does what the cast key does, while fishing mode is on."),
            slot("padStop", "Reel in", "Reel-in button", "Gives up a cast: pulls the line in without a catch. Only while the line is out or a lure goes on."),
            slot("padMount", "Mount", "Mount button", "Mounts and dismounts. Right click the mount button in the cast window to pick a mount."),
            slot("padWalk", "Water walking", "Water walking button", "Drinks the draught when it is due; otherwise the game keeps the button."),
            { kind = "buttons", label = "All buttons", buttons = {
                { "Use A, B, X, Y", 160, function() fm.pad.Defaults() end, tip = "A fishes, B gives up the cast, X drinks the draught, Y mounts." },
                { "Clear", 100, clearPads, tip = "Gives all four buttons back to the game." },
            } },
            { kind = "text", label = "Press the left stick: autorun while fishing",
              tip = "Only in fishing mode and while a controller is in use. Bind the stick to one of the buttons above and it does that instead." },
            { kind = "check", field = "noSoftEnemy", label = "Ignore mobs and players", changed = retune,
              tip = "While fishing, the game's controller targeting skips mobs and players. In a fight it is back." },
        } },
        { name = "Automatic", note = "What happens by itself while you fish.", options = {
            "Start",
            { kind = "check", field = "equipMode", label = "Pole in hand starts it",
              tip = "Putting on a pole starts fishing mode. In a fight it waits." },
            "Gear",
            { kind = "check", field = "autoGear", label = "Wear fishing gear",
              tip = "Puts on your best fishing gear and the pole with the most skill. Your usual pieces return at the end. Rings and trinkets stay." },
            { kind = "check", field = "fightSwap", label = "Weapon back in a fight",
              tip = "Attacked: your weapon goes back on, the pole after the fight." },
            "Supplies",
            { kind = "check", field = "autoSupplies", label = "Use lure and food", changed = remacro,
              tip = "Lure and food when they are needed: the weakest pair from your bags with which no fish gets away, else the strongest. With the talent Luremaster there is always a lure. Nothing is used when every fish would get away anyway." },
            { kind = "check", field = "walkWarn", label = "Warn before water walking ends",
              tip = "A warning on the screen, in the chat and as a sound 30 seconds before it ends." },
            "Loot",
            { kind = "check", field = "quickLoot", label = "Loot without asking", changed = retune,
              tip = "No loot window while fishing; catches go straight to the bags." },
            { kind = "check", field = "autoOpen", label = "Open containers", changed = remacro, idle = noAutoLoot,
              tip = "Chests, crates and clams in your bags open by themselves, about 3 seconds into a cast and in pauses. Needs auto loot and 5 free bag slots." },
        } },
        { name = "Sound",
          notes = { ["Volumes while fishing"] = "These volumes count while fishing mode is on. Your own come back afterwards." }, options = {
            "Sounds of the addon",
            { kind = "check", field = "alertSound", label = "Alert sound",
              tip = "Sound for announcements, when a meal is finished or a lure is on and for the ping when the bobber is far away." },
            { kind = "check", field = "catchSound", label = "Sound of valuable catches", idle = needs("catchSound", "catchEffects", "needs the catch display"),
              tip = "For a green item or a catch worth much more than usual in the zone, in three steps: the more it is worth, the bigger the sound." },
            { kind = "check", field = "cardSound", label = "Sound of the card reveal", idle = needs("cardSound", "cardReveal", "needs the card reveal"),
              tip = "The sounds that go with the reveal." },
            "Volumes while fishing",
            { kind = "check", field = "loudSplash", label = "Own volumes while fishing", changed = retune,
              tip = "The volumes below count while fishing mode is on. Pet sounds are off, sound in the background is on. Back afterwards." },
            volume("volumeMaster", "Master volume", "For everything together. Your own volume until you move it."),
            volume("volumeSFX", "Sound effects", "The splash is one of them."),
            volume("volumeMusic", "Music", "30% of your own music volume until you move it."),
            volume("volumeAmbience", "Ambience", "Wind, water and birds."),
            volume("volumeDialog", "Dialog", "Voices of the people around you."),
        } },
        { name = "Session and data", empty = { "Prices", "With the addon TradeSkillMaster or Auctionator your catches count at their auction price, and the options for it stand here. Without one they count at what a vendor pays." }, options = {
            { kind = "step", field = "sessionGapMin", label = "Session ends after a break of", min = 5, max = 60, step = 5, unit = " min",
              tip = "Break: fishing mode off, or on without a cast. Reloads do not count." },
            { kind = "check", field = "useBaganator", label = "Use the bank data of Baganator", visible = fm.HasBaganator,
              tip = "The view Gear in the journal takes what is in your bank from Baganator. Off, or when Baganator has not seen this bank: what this addon found at your last visit." },
            "Prices",
            { kind = "choice", field = "tsmSource", label = "TSM price source", changed = reprice, options = fm.worth.SOURCES, visible = haveTSM,
              tip = "Values your catches. Default: sale average, then market value, then cheapest offer. Auctionator prices come first if installed." },
            { kind = "slider", field = "ahMinOverVendor", label = "Auction must beat vendor by", min = 0, max = 100, unit = "%", changed = reprice, visible = havePrices,
              tip = "A catch counts at its auction price only when that beats the vendor price by this much." },
        } },
    } }
end

local function placeCast() fm.castBar.Place() end
-- each look of the cast window shows only its own options
local function inArcs() return fm.db.castLook == "arcs" end
local function inWindow() return not inArcs() end

local function display()
    return { name = "Display", groups = {
        { name = "Fish window", options = {
            { kind = "choice", field = "theme", label = "Theme: fish window", changed = fm.ApplyTheme, options = fm.THEMES,
              tip = "Background of the fish window and of all small windows. Blizzard: the stone of the game's own windows. Blizzard Glass: dark and slightly see-through." },
            { kind = "slider", field = "windowScale", label = "Size of the fish window", min = 60, max = 150, unit = "%", changed = replace,
              tip = "Scales the fish window. Waits in a fight." },
            { kind = "slider", field = "catchLines", label = "Rows of the caught list", min = 5, max = 20, changed = redraw,
              tip = "Rows shown at once; the mouse wheel scrolls the rest." },
            { kind = "check", field = "showOnLogin", label = "Open the fish window at login",
              tip = "Only on characters who can fish." },
            { kind = "check", field = "reopen", label = "Open windows again after a reload",
              tip = "After /reload the fish window and the journal are open again on the same page." },
            { kind = "check", field = "extraWindow", label = "Event window in Stranglethorn Vale",
              changed = function() fm.db.extrasAuto = nil; fm.extraWindow.Refresh() end, -- off and on: a closed one comes again
              tip = "Opens by itself on Sundays under the fish window: countdown, Tastyfish count and rare fish of the Extravaganza." },
            { kind = "check", field = "minimapButton", label = "Minimap button", changed = function() fm.mapButton.Refresh() end,
              tip = "Left: fish window. Middle: fishing mode. Right: settings." },
        } },
        { name = "Cast window", options = {
            { kind = "check", field = "castTimer", label = "Show the cast window", changed = function() fm.castBar.Apply() end,
              tip = "Shows what the key does now and next, the chance to land a fish, what works or is missing, and buttons for lure and food, draught and mount. A click on the fishing icon does the same as the cast key." },
            { kind = "choice", field = "castLook", label = "Look of the cast window", changed = placeCast,
              options = { { "window", "Window" }, { "arcs", "Arcs around the character" } },
              tip = "Window: a bar in a small window. Arcs: the cast on the left of your character, what is left of lure and food on the right. To move them hold Shift and drag the icon on the left. The game does not tell where your character is on the screen, so they stand still when the camera moves. A change waits in a fight." },
            { kind = "choice", field = "themeCast", label = "Window: theme", visible = inWindow, changed = fm.ApplyTheme, options = fm.THEMES,
              tip = "Background of the cast window. The arcs have none." },
            { kind = "slider", field = "castScale", label = "Window: size", min = 60, max = 150, unit = "%", visible = inWindow, changed = placeCast,
              tip = "Scales the cast window and the catches above it. Waits in a fight." },
            { kind = "slider", field = "arcScale", label = "Arcs: size", min = 50, max = 250, unit = "%", visible = inArcs, changed = placeCast,
              tip = "Scales the arcs around the character and the catches beside them. Waits in a fight." },
            { kind = "slider", field = "arcOpacity", label = "Arcs: opacity", min = 10, max = 100, unit = "%", visible = inArcs,
              changed = function() local veil = fm.castBar.veil; veil:SetAlpha(veil:GetAlpha()) end,
              tip = "How solid the arcs with their icons and texts are. The buttons are clear while the mouse is on them." },
            { kind = "check", field = "arcIconColors", label = "Arcs: colors of the icons", visible = inArcs,
              tip = "The arcs of lure and food take the main color of the icon of what works. Off: violet for the lure, turquoise for the food." },
            { kind = "check", field = "arcFadeButtons", label = "Arcs: fade the buttons", visible = inArcs,
              tip = "The buttons under the arcs are faint until the mouse is on them. Off: as solid as the arcs." },
            { kind = "check", field = "catchEffects", label = "Catch display and skill-up light",
              tip = "Name, value and total of a catch at the cast window, then the icons fly into the window; a fish that gets away dives back. A skill-up lights the cast window." },
        } },
        { name = "Journal", options = {
            { kind = "choice", field = "themeJournal", label = "Theme: journal", changed = fm.ApplyTheme, options = fm.THEMES,
              tip = "Background of the journal." },
            { kind = "slider", field = "journalScale", label = "Journal size", min = 80, max = 130, unit = "%", deferred = true,
              changed = function() fm.book.Place(); fm.book.Refresh() end, tip = "Scales the journal, as far as the screen has room." },
            { kind = "check", field = "journalDock", label = "Journal like the game's windows", changed = function() fm.book.Dock() end,
              tip = "The journal opens at the left edge like the character window, moves aside for other windows, closes when there is no room and cannot be dragged. Off: it stands where you put it." },
            { kind = "check", field = "cardReveal", label = "Collector card reveal",
              tip = "New cards and tiers appear big on screen. Off: a chat line and a banner." },
        } },
        { name = "Pools", options = {
            { kind = "check", field = "poolAsk", label = "Ask about pools",
              tip = "Asks once when a catch might come from a pool. Your answers improve pool statistics and map pins." },
            { kind = "check", field = "poolKnown", label = "Pools you have not fished yet", changed = repin,
              tip = "Shows known places of pools in grey until you fish there. A pool is not always there. The new zones have none." },
            "World map",
            settings.POOL_ICONS[1], settings.POOL_ICONS[2], settings.POOL_ICONS[3],
            "Minimap",
            { kind = "check", field = "poolMinimap", label = "Pools on the minimap", changed = repin,
              tip = "Shows the pools on the minimap too. The mouse over one says what you caught there." },
            { kind = "check", field = "poolMiniFade", label = "Hide close pools", dep = "poolMinimap", changed = repin,
              tip = "An icon fades from 40 yards on and is gone at 25, so it does not cover the pool." },
            { kind = "slider", field = "poolMiniSize", label = "Minimap: icon size", min = 8, max = 32, unit = " px", dep = "poolMinimap", changed = repin,
              tip = "Size of the pool icons on the minimap." },
            { kind = "slider", field = "poolMiniOpacity", label = "Minimap: icon opacity", min = 10, max = 100, unit = "%", dep = "poolMinimap", changed = repin,
              tip = "How solid the pool icons on the minimap are." },
        } },
        { name = "Game UI", note = "Hide selected UI elements during fishing mode. All else stays as it is; in a fight everything is back.",
          notes = { ["Immersion mode"] = "Hides everything at once, other addons too; only the world and this addon's windows stay. Esc, Alt+Z or a question of the game ends it until you start it again: the Immersion button of the fish window or /pf immersion. A fight interrupts it, the first cast afterwards brings it back." }, options = {
            "Bars and units",
            { kind = "check", field = "hideUnits", label = "Hide player, target and group", changed = retune,
              tip = "The frames of you, your pet, target, focus and group." },
            { kind = "check", field = "hideBars", label = "Hide the action bars", changed = retune,
              tip = "The action bars chosen below. Their keys still work." },
            { kind = "toggles", label = "Which bars", dep = "hideBars", changed = retune, toggles = { { "hideBar1", "1" }, { "hideBar2", "2" },
                { "hideBar3", "3" }, { "hideBar4", "4" }, { "hideBar5", "5" }, { "hideBar6", "6" }, { "hideBar7", "7" }, { "hideBar8", "8" },
                { "hideBarStance", "Stance" }, { "hideBarPet", "Pet" } },
              tip = "The numbers are those of the game's settings. A lit one is hidden. With a controller its bar counts as number 1." },
            { kind = "check", field = "hideCastBar", label = "Hide the game's cast bar", changed = retune,
              tip = "The game's own cast bar, for all casts. The cast window of this addon stays." },
            { kind = "check", field = "hideXP", label = "Hide the experience bar", changed = retune,
              tip = "The bars of experience and reputation." },
            { kind = "check", field = "hideBuffs", label = "Hide buffs/debuffs", changed = retune,
              tip = "Your buffs and debuffs at the edge of the screen." },
            { kind = "check", field = "hideCooldowns", label = "Hide the cooldown manager", changed = retune,
              tip = "The game's own display of your cooldowns and buffs." },
            "Edge of the screen",
            { kind = "check", field = "hideQuests", label = "Hide the quest tracker", changed = retune,
              tip = "The game's own and Questie's." },
            { kind = "check", field = "hideMinimap", label = "Hide the minimap", changed = retune,
              tip = "The minimap and all buttons at it." },
            { kind = "check", field = "hideChat", label = "Hide the chat", changed = retune,
              tip = "The chat windows, so whispers and messages of this addon too. Writing still works." },
            { kind = "check", field = "hideMenu", label = "Hide the micro menu", changed = retune,
              tip = "The row of small menu buttons. Its keys still work." },
            { kind = "check", field = "hideBags", label = "Hide the bag buttons", changed = retune,
              tip = "The keys for the bags still work." },
            { kind = "check", field = "hideMeter", label = "Hide the damage meter", changed = retune,
              tip = "The game's own damage meter." },
            { kind = "check", field = "hidePadHelp", label = "Hide the controller button help", changed = retune,
              tip = "The game's list of controller buttons at the upper left." },
            { kind = "check", field = "hideSmall", label = "Hide small displays", changed = retune,
              tip = "Swing timers, the figure for broken armor, the eye of the group finder, buttons for extra and zone abilities and displays at the top middle." },
            "World and other addons",
            { kind = "check", field = "hideNames", label = "Hide names in the world", changed = retune,
              tip = "The names and nameplates over players, enemies, animals and all others." },
            { kind = "check", field = "hideHealKit", label = "Hide HealKit", visible = haveHealKit, changed = retune,
              tip = "HealKit's frames and its buff button." },
            "Immersion mode",
            { kind = "check", field = "zenOwnPos", label = "Own window places", changed = replace,
              tip = "Windows moved in immersion mode keep that place only there." },
            { kind = "check", field = "zenFade", label = "Fade the windows",
              tip = "Windows stay faint until the mouse is over them." },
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
            { kind = "buttons", label = "Addon windows", buttons = { { "Reset window places", 170, resetPlaces } },
              tip = "Fish window, cast window and journal back to their standard places, also in immersion mode." },
            { kind = "buttons", label = "Options", buttons = { { "Reset all options", 170, askOptions } },
              tip = "All options back to standard. Keys, controller buttons, picked mount, the order of the caught list and records stay." },
            { kind = "buttons", label = "Everything", buttons = { { "Erase all records", 170, fm.AskWipe } },
              tip = "Deletes catches, zones, journal and logs for good. Options stay." },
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
