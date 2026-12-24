-- What the saved data starts with. Core.lua fills in every key that is missing at load.
local _, fm = ...

fm.DEFAULTS = {}

fm.DEFAULTS.account = {
    minimapButton = true,
    castTimer = true,          -- the cast timer is shown while fishing mode is on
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
    zenFade = true,            -- the fish window and the cast timer are see-through in immersion mode until the mouse is over it
    hideQuests = false,        -- the quest tracker is gone while fishing mode is on, but not in a fight
    hideUnits = false,         -- the frames of player, pet, target, focus and group too
    hideBars = false,          -- the action bars too, these of them:
    hideBar1 = true, hideBar2 = true, hideBar3 = true, hideBar4 = true, hideBar5 = true, hideBar6 = true, hideBar7 = true,
    hideBar8 = true, hideBarStance = true, hideBarPet = true,
    hideXP = false,            -- the bars of experience and reputation too
    hideMenu = false,          -- the micro menu too
    hideBags = false,          -- the bag buttons too
    hideMinimap = false,       -- the minimap too
    hideBuffs = false,         -- the buffs and debuffs at the edge of the screen too
    hideMeter = false,         -- the game's damage meter too
    hideChat = false,          -- the chat windows too
    hideCastBar = false,       -- the game's own cast bar too
    hidePadHelp = false,       -- the game's list of controller buttons too
    hideSmall = false,         -- swing timers, broken armor, group finder eye, extra abilities, displays at the top too
    hideNames = false,         -- the names and nameplates in the world too
    hideHealKit = false,       -- the frames of the addon HealKit too
    hideCooldowns = false,     -- the game's cooldown manager too
    noSoftEnemy = true,        -- no controller soft targeting of mobs and players while fishing mode is on
    quickLoot = true,           -- loot catches without the window while fishing
    autoSupplies = true,        -- the cast key uses lure and food (Supplies.lua takes over the two older switches)
    autoWalk = false,          -- the cast key drinks the water walking draught when it is due (its button in the cast bar)
    autoOpen = true,           -- chests and clams from the bags open by themselves in fishing mode (Boxes.lua)
    equipMode = false,         -- equipping a pole turns fishing mode on
    autoGear = true,           -- fishing gear from the bags goes on with the pole, the usual pieces return afterwards
    fightSwap = true,         -- weapon back on when attacked, pole after the fight
    sessionGapMin = 15,        -- a session ends after this long with fishing mode off or without a cast
    loudSplash = true,          -- volumes of its own while fishing: volumeMaster, volumeSFX, ... (nil: the standard, Tuning.lua)
    catchLines = 5,            -- lines of the caught list shown at once, 5 to 20 (the rest scrolls)
    catchSort = "price",        -- order of the caught list: "price" (the value shown), "count" or "name"
    catchEach = false,          -- the caught list shows the price of one, not of the whole pile
    catchGroups = true,         -- the caught list under the heads Fish, Containers and Other
    catchEffects = true,         -- catch icons after a catch and the light of a skill-up
    cardReveal = true,           -- a new card or tier of the collection is shown big (else a chat line)
    catchSound = true,           -- a sound with a valuable catch, by its worth
    catchStep2 = 4, catchStep3 = 15, catchStep4 = 60, -- so many times the usual catch of the zone make a line special (Worth.lua)
    boxStep2 = 1, boxStep3 = 2, boxStep4 = 4, -- the same for what is in a container: times what it gives on average
    cardSound = true,            -- the sounds of that reveal
    alertSound = true,           -- the warning sound of the announcements (Core.lua Alert)
    extraWindow = true,          -- the STV Fishing Extravaganza window under the fish window on Sundays
    mountChoice = nil,         -- mount id picked for the mount button (nil = a random favorite)
    ahMinOverVendor = 0,       -- the auction price counts only when it is this many percent above the vendor price (else the vendor price)
    showOnLogin = false,       -- the fish window is shown at login
    reopen = true,             -- after a /reload the windows are open again as they were (Book.lua)
    tsmSource = "chain",      -- TSM price source for the value of catches ("chain" = sale avg, else market, else min buyout)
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
    mapButtonAngle = nil,      -- where the minimap button was dragged to
    theme = "glass",           -- background of the fish window and the small windows (Look.lua): "blizzard" or "glass"
    themeCast = "glass",       -- of the cast timer
    themeJournal = "glass",    -- of the journal
    campOpen = false,          -- the camping window under the fish window is open
    windowScale = 100,         -- size of the fish window and the cast timer in percent, 60 to 150
    journalScale = 100,        -- size of the journal in percent, 80 to 130
    journalDock = false,       -- the journal stands among the game's own windows at the left (Book.lua)
    extraClosed = nil,         -- the event window was closed since it last came by itself
    sessionCollapsed = false,
    caughtCollapsed = false,
    zoneCollapsed = false,
    boxContents = {},        -- [container id] = { opened, [item id] = amount }
    containerHits = {},        -- [container id] = { opens, [item id] = openings it came out in }
    catchPrices = {},          -- [item id][day] = { pieces caught with a price, sum of their unit prices }, the last 14 days (Worth.lua)
    catchValues = {},          -- [map id] = { copper, day } of its last 100 catches in 14 days, what is usual there (Worth.lua)
    outcomes = {},             -- [mapID][sub-zone] = { [effective skill] = { catches, escapes, too early, missed } }
    poolAsk = true,            -- ask when a catch may have come from a pool and nothing else can tell (Pools.lua)
    extravaganza = {},         -- [day] = one Stranglethorn Fishing Extravaganza (Extravaganza.lua)
    serverOffset = nil,        -- the server's offset from UTC in seconds (Extravaganza.lua)
    extraDone = {},            -- [rare fish id] = its Fishbot quest was handed in
    poolSpots = {},                -- [mapID] = { { entry, x, y, n catches, visits, last, name, trunks = { [item id] = how many were caught there } }, ... }: spots where the loot window named a pool (Pools.lua)
    fishRates = {},            -- [mapID][pool name or "~open"] = { n catches, secs with the way, pools fished, items = { [id] = pieces } }: what pools and open water bring (Rates.lua)
    fishRatesFilled = false,   -- what was fished before was counted into it once
    zoneBites = {},            -- [mapID] = { casts = { [hour] = casts }, fish = { [item id] = { [hour] = catches } }, months = { [item id] = { [month] = catches } } }: when which fish was caught where, server hours (Stats.lua); shown nowhere
    zoneBitesFromLog = false,  -- the cast log was counted into zoneBites once (Stats.lua)
    zoneBitesClams = false,    -- the clams of the cast log were counted into zoneBites once (Stats.lua)
    catchSpots = {},           -- [mapID][field] = { sub = sub-zone, items = { [id] = caught }, pool = { [id] = of these from a pool }, open = { ... }, at = { casts, x, y } }: the map in the collection (CatchMap.lua)
    waterCatches = {},         -- [mapID][water] = { items = { [id] = caught }, pool = { [id] = of these from a pool }, open = { ... } }: the waters on the zone page (WaterMap.lua)
    catchSpotsFromLog = false, -- the cast log was counted into catchSpots once
    catchSpotsPlaced = false,  -- ... and where in the field they were
    trunksFromLog = false,     -- the trunks of the catch log were counted into the pool spots (PoolMap.lua)
    catchSpotsWater = false,   -- ... and pool or open water from the catch log
    zoneStats = {},              -- [zone] = statistics
    journal = {},              -- finished sessions, oldest first (Journal.lua)
    campFishing = {},          -- [buff spell id][map id] = { casts, catches, items }: what was caught under camp buffs (Journal.lua)
    subFishing = {},           -- per map and sub-zone: casts, catches, items (Journal.lua)
    openFish = {},             -- [map id][item id] = catches that were open water, not a pool (Pools.lua)
}

fm.DEFAULTS.character = {
    bank = nil,               -- [item id] = count of the fishing things in the bank, at the last visit (Bank.lua)
    usualGear = {},           -- [slot] = item id worn when not fishing
    usualArmor = {},          -- [slot] = armor piece taken off for fishing gear
}
