-- What the saved data starts with. Core.lua fills in every key that is missing at load.
local _, fm = ...

fm.DEFAULTS = {}

fm.DEFAULTS.account = {
    minimapButton = true,
    castTimer = true,          -- the cast window is shown while fishing mode is on
    castKey = nil,                 -- cast and hook key
    castKey2 = nil,             -- another key for the same
    padCast = nil,              -- controller button for the same
    padStop = nil,          -- controller button that cancels the running cast
    padMount = nil,         -- controller buttons for the mount and the water walking draught
    padWalk = nil,
    keyMount = nil,         -- the same on the keyboard
    keyWalk = nil,
    rightClickCast = true,        -- cast with a double right-click
    -- immersion mode (the interface hidden) is only started by hand
    zenOwnPos = false,         -- the windows have their own positions in immersion mode (moved there, they stay there)
    zenFade = true,            -- see-through in immersion mode until the mouse is over them
    hideQuests = false,        -- the quest tracker is gone while fishing mode is on, but not in a fight
    hideUnits = false,         -- the frames of player, pet, target, focus and group too
    hideBars = false,          -- the action bars too, these of them:
    hideBar1 = true, hideBar2 = true, hideBar3 = true, hideBar4 = true, hideBar5 = true, hideBar6 = true, hideBar7 = true,
    hideBar8 = true, hideBarStance = true, hideBarPet = true,
    hideXP = false,
    hideMenu = false,
    hideBags = false,
    hideMinimap = false,
    hideBuffs = false,
    hideMeter = false,
    hideChat = false,
    hideCastBar = false,
    hidePadHelp = false,
    hideSmall = false,         -- swing timers, broken armor, group finder eye, extra abilities, displays at the top
    hideNames = false,
    hideHealKit = false,
    hideCooldowns = false,
    noSoftEnemy = true,        -- no controller soft targeting of mobs and players while fishing mode is on
    quickLoot = true,           -- loot catches without the window while fishing
    autoSupplies = true,        -- the cast key uses lure and food
    walkWarn = true,           -- a warning before water walking ends
    autoOpen = true,           -- chests and clams from the bags open by themselves in fishing mode (Boxes.lua)
    equipMode = false,         -- equipping a pole turns fishing mode on
    autoGear = true,           -- fishing gear from the bags goes on with the pole, the usual pieces return afterwards
    fightSwap = true,         -- weapon back on when attacked, pole after the fight
    sessionGapMin = 15,        -- a session ends after this long with fishing mode off or without a cast
    loudSplash = true,          -- own volumes while fishing: volumeMaster, volumeSFX, ... (nil: the standard, Tuning.lua)
    catchLines = 5,            -- lines of the caught list shown at once, 5 to 20 (the rest scrolls)
    catchSort = "price",        -- order of the caught list: "price" (the value shown), "count" or "name"
    catchEach = false,          -- the caught list shows the price of one, not of the whole pile
    catchGroups = true,         -- the caught list under the heads Fish, Containers and Other
    catchEffects = true,         -- catch icons after a catch and the light of a skill-up
    cardReveal = true,           -- a new card or tier of the collection is shown big (else a chat line)
    catchSound = true,           -- a sound with a valuable catch, by its worth
    cardSound = true,            -- the sounds of that reveal
    alertSound = true,           -- the warning sound of the announcements (Core.lua Alert)
    extraWindow = true,          -- the STV Fishing Extravaganza window under the fish window on Sundays
    mountChoice = nil,         -- mount id picked for the mount button (nil = a random favorite)
    ahMinOverVendor = 0,       -- percent above the vendor price before the auction price counts
    showOnLogin = false,       -- the fish window is shown at login
    reopen = true,             -- after a /reload the windows are open again as they were (Book.lua)
    tsmSource = "chain",      -- "chain" = sale avg, else market, else min buyout
    windowFolded = false,      -- the fish window shows only the mode and immersion buttons
    useBaganator = true,       -- what is in the bank comes from Baganator when it is there (Bank.lua)
    journalView = nil,         -- the page of the journal: { tab, entry, view, fish }, until the next login (Book.lua)
    poolMap = true,            -- the pool pins are on the world map and the maps of the journal
    poolMapSize = 24,          -- pool pins on the world map: size in pixels, opacity in percent
    poolMapOpacity = 100,
    poolMiniSize = 16,         -- the same on the minimap
    poolMiniOpacity = 100,
    poolKnown = true,          -- places where a pool can appear (PoolPlaces.lua) are shown grey until you fished there
    poolMinimap = true,        -- the pool pins are on the minimap too
    poolMiniFade = true,       -- ... but not the ones close by
    mapButtonAngle = nil,      -- where the minimap button was dragged to
    theme = "glass",           -- background of the fish window and the small windows (Look.lua): "blizzard" or "glass"
    themeCast = "glass",       -- of the cast window
    castLook = "arcs",         -- the cast window: "window" or "arcs" around the character (MeterArcs.lua)
    catchOpacity = 100,        -- how solid the catch display is, in percent, 10 to 100
    catchSide = "left",        -- the catches beside the arcs: "left" or "right"
    arcsTold = false,          -- the notice that the cast window looks new was closed (CastOptions.lua)
    arcStyle = "clean",        -- how the arcs look: "liquid", "line", "clean" or "simple" (MeterArcs.lua)
    arcOpacity = 100,          -- how solid the arcs with their icons and texts are, in percent, 10 to 100
    arcIconColors = false,     -- the bars of lure and food in the color of the icon (Data.lua), else as in BarColors.lua
    arcFadeButtons = true,     -- the buttons under them are faint until the mouse is on them
    arcScale = 100,            -- size of the arcs in percent, 50 to 250
    themeJournal = "glass",    -- of the journal
    campOpen = false,          -- the camping window under the fish window is open
    windowScale = 100,         -- size of the fish window in percent, 60 to 150
    castScale = 100,           -- of the cast window in its window look, 60 to 150
    journalScale = 100,        -- size of the journal in percent, 80 to 130
    journalDock = false,       -- the journal stands among the game's own windows at the left (Book.lua)
    extraClosed = nil,         -- the event window was closed since it last came by itself
    sessionCollapsed = false,
    caughtCollapsed = false,
    zoneCollapsed = false,
    boxContents = {},        -- [container id] = { opened, [item id] = amount }
    containerHits = {},        -- [container id] = { opens, [item id] = openings it came out in }
    catchPrices = {},          -- [item id][day] = { pieces with a price, sum of their unit prices }, 14 days (Worth.lua)
    catchValues = {},          -- [map id] = { copper, day } of its last 100 catches in 14 days (Worth.lua)
    outcomes = {},             -- [mapID][sub-zone] = { [effective skill] = { catches, escapes, too early, missed } }
    poolAsk = true,            -- ask when a catch may have come from a pool and nothing else can tell (Pools.lua)
    extravaganza = {},         -- [day] = one Stranglethorn Fishing Extravaganza (Extravaganza.lua)
    serverOffset = nil,        -- the server's offset from UTC in seconds (Extravaganza.lua)
    extraDone = {},            -- [rare fish id] = its Fishbot quest was handed in
    poolSpots = {},                -- [mapID] = { { entry, x, y, n catches, visits, last, name, trunks = { [item id] = n } }, ... } (Pools.lua)
    fishRates = {},            -- [mapID][pool name or "~open"] = { n catches, secs with the way, pools fished, items = { [id] = pieces } } (Rates.lua)
    fishRatesFilled = false,   -- what was fished before was counted into it once
    catchSpots = {},           -- [mapID][field] = { sub, items = { [id] = n }, pool = { of these from a pool }, open = { ... }, at = { casts, x, y } } (CatchMap.lua)
    waterCatches = {},         -- [mapID][water] = { items = { [id] = n }, pool = { of these from a pool }, open = { ... } } (WaterMap.lua)
    catchSpotsFromLog = false, -- the cast log was counted into catchSpots once
    catchSpotsPlaced = false,  -- ... and where in the field they were
    trunksFromLog = false,     -- the trunks of the catch log were counted into the pool spots (PoolMap.lua)
    catchSpotsWater = false,   -- ... and pool or open water from the catch log
    zoneStats = {},              -- [zone] = statistics
    journal = {},              -- finished sessions, oldest first (Journal.lua)
    campFishing = {},          -- [buff spell id][map id] = { casts, catches, items } (Journal.lua)
    subFishing = {},           -- per map and sub-zone: casts, catches, items (Journal.lua)
    openFish = {},             -- [map id][item id] = catches that were open water, not a pool (Pools.lua)
}

fm.DEFAULTS.character = {
    bank = nil,               -- [item id] = count of the fishing things in the bank, at the last visit (Bank.lua)
    usualGear = {},           -- [slot] = item id worn when not fishing
    usualArmor = {},          -- [slot] = armor piece taken off for fishing gear
}
