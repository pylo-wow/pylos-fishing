-- What the saved data starts with. Core.lua fills in every key that is missing at load.
local _, fm = ...

fm.DEFAULTS = {}

fm.DEFAULTS.account = {
    minimapButton = true,
    castTimer = true,          -- the cast timer is shown while fishing mode is on
    castKey = nil,                 -- cast and hook key
    padCast = nil,              -- controller button for the same
    padStop = nil,          -- controller button that cancels the running cast
    padMount = nil,         -- controller buttons for the mount and the water walking draught
    padWalk = nil,
    keyMount = nil,         -- the same on the keyboard
    keyWalk = nil,
    rightClickCast = true,        -- cast with a double right-click
    keyReels = true,       -- hook with the interact key
    zenAuto = false,           -- immersion mode (the interface hidden) goes with fishing mode
    zenOwnPos = false,         -- the windows have their own positions in immersion mode (moved there, they stay there)
    zenFade = true,            -- the fish window and the cast timer are see-through in immersion mode until the mouse is over it
    hideQuests = false,        -- the quest tracker is hidden while fishing mode is on
    hideCooldowns = false,     -- the game's cooldown manager is off while fishing mode is on
    noSoftEnemy = true,        -- no controller soft targeting of mobs and players while fishing mode is on
    quickLoot = true,           -- loot catches without the window while fishing
    recastEarly = true,        -- in the first seconds (line.FIRST) the key casts again instead of hooking
    keyPrepares = true,         -- the key goes pole -> lure -> food -> cast
    autoSupplies = true,        -- the cast key uses lure and food (Supplies.lua takes over the two older switches)
    autoWalk = false,          -- the cast key drinks the water walking draught when it is due (its button in the cast bar)
    autoOpen = true,           -- chests and clams from the bags open by themselves in fishing mode (Boxes.lua)
    equipMode = false,         -- equipping a pole turns fishing mode on
    autoGear = true,           -- fishing gear from the bags goes on with the pole, the usual pieces return afterwards
    fightSwap = true,         -- weapon back on when attacked, pole after the fight
    sessionGapMin = 15,        -- a session ends after this long with fishing mode off or without a cast
    loudSplash = true,          -- loud splash: music at 30%, ambience and dialog muted
    catchLines = 5,            -- lines of the caught list shown at once, 5 to 20 (the rest scrolls)
    catchSort = "price",        -- order of the caught list: "price" (value of the pile), "count" or "name"
    catchGroups = true,         -- the caught list under the heads Fish, Containers and Other
    catchEffects = true,         -- catch icons after a catch and the light of a skill-up
    cardReveal = true,           -- a new card or tier of the collection is shown big (else a chat line)
    cardSound = true,            -- the sounds of that reveal
    alertSound = true,           -- the warning sound of the announcements (Core.lua Alert)
    extraWindow = true,          -- the STV Fishing Extravaganza window under the fish window on Sundays
    mountChoice = nil,         -- mount id picked for the mount button (nil = a random favorite)
    ahMinOverVendor = 0,       -- the auction price counts only when it is this many percent above the vendor price (else the vendor price)
    showOnLogin = false,       -- the fish window is shown at login
    reopen = true,             -- after a /reload the windows are open again as they were (Flyout.lua)
    tsmSource = "chain",      -- TSM price source for the value of catches ("chain" = sale avg, else market, else min buyout)
    windowFolded = false,      -- the fish window shows only the mode and immersion buttons
    useBaganator = true,       -- what is in the bank comes from Baganator when it is there (Bank.lua)
    checkSlot = "Lure",        -- the open tab of the skill check
    journalView = nil,         -- the page of the journal
    poolMapSize = nil,         -- pool pins on the world map (nil = the standard of PoolMap.lua)
    poolMapOpacity = nil,
    poolMiniSize = nil,        -- the same on the minimap
    poolMiniOpacity = nil,
    poolMinimap = true,        -- the pool pins are on the minimap too
    mapButtonAngle = nil,      -- where the minimap button was dragged to
    theme = "glass",           -- background of the windows (Look.lua): "blizzard" or "glass"
    windowScale = 100,         -- size of the fish window and the cast timer in percent, 60 to 150
    extrasPage = nil,          -- the page open in the extra window under the fish window (nil = only the tab)
    sessionCollapsed = false,
    zoneCollapsed = false,
    boxContents = {},        -- [container id] = { opened, [item id] = amount }
    containerHits = {},        -- [container id] = { opens, [item id] = openings it came out in }
    castLog = {},              -- one line per finished cast, the newest last, capped (format in castLogFormat; Stats.lua)
    castLogFormat = nil,
    catchLog = {},             -- one line per caught item (where, when, what, price, gear, state), the newest last, capped (format in catchLogFormat; Stats.lua)
    catchLogFormat = nil,
    auraCatches = {},          -- [buff spell id] = { name, casts, catches, items = { [item id] = amount } }: what was caught while a buff was on (Stats.lua)
    itemInfo = {},             -- [item id] = { name, quality, vendor price }: what the ids in the logs are (Stats.lua)
    catchPrices = {},          -- [item id] = { n, sum }: pieces caught with a price and the sum of their unit prices (average worth when caught, Journal)
    priceLog = {},             -- [item id] = { time, price, time, price, ... }: the price now and then, at most one entry in 20 hours
    outcomes = {},             -- [mapID][sub-zone] = { [effective skill] = { catches, escapes, too early, missed } }
    skillLog = {},             -- one line per skill-up: time|mapID|sub-zone|new rank|old rank
    openLog = {},              -- "time|container id|character level|openings|id:qty,..." per opening (Items.lua)
    openTrace = {},            -- what the open and loot events saw around containers, newest last, capped (Items.lua)
    poolAsk = true,            -- ask when a catch may have come from a pool and nothing else can tell (Pools.lua)
    extravaganza = {},         -- [day] = one Stranglethorn Fishing Extravaganza (Extravaganza.lua)
    serverOffset = nil,        -- the server's offset from UTC in seconds (Extravaganza.lua)
    extraDone = {},            -- [rare fish id] = its Fishbot quest was handed in
    extraBackfilled = false,   -- the weeks from before the records were rebuilt from the logs
    poolAnswers = {},          -- one line per question and answer, format in poolAnswersFormat (Pools.lua)
    poolAnswersFormat = nil,
    poolSpots = {},                -- [mapID] = { { entry, x, y, n catches, visits, last, name }, ... }: spots where the loot window named a pool (Pools.lua)
    catchHours = {},           -- [item id] = { server = { [hour] = catches }, pc = { [hour] = catches }, months = { [month] = catches } }; id 0 counts every catch (Stats.lua)
    zoneBites = {},            -- [mapID] = { casts = { [hour] = casts }, fish = { [item id] = { [hour] = catches } }, months = { [item id] = { [month] = catches } } }: when which fish was caught where, server hours (Stats.lua, Journal "Time of day")
    zoneBitesFromLog = false,  -- the cast log was counted into zoneBites once (Stats.lua)
    zoneBitesClams = false,
    chartData = true,          -- journal charts: a grey column behind each says how much was measured (/pf chart)    -- the clams of the cast log were counted into zoneBites once (Stats.lua)
    catchSpots = {},           -- [mapID][field] = { sub = sub-zone, items = { [id] = caught }, pool = { [id] = of these from a pool }, open = { ... }, at = { casts, x, y } }: the map in the collection (CatchMap.lua)
    catchSpotsFromLog = false, -- the cast log was counted into catchSpots once
    catchSpotsPlaced = false,  -- ... and where in the field they were
    catchSpotsWater = false,   -- ... and pool or open water from the catch log
    zoneStats = {},              -- [zone] = statistics
    journal = {},              -- finished sessions, oldest first (Journal.lua)
    campFishing = {},          -- [buff spell id][map id] = { casts, catches, items }: what was caught under camp buffs (Journal.lua)
    subFishing = {},           -- per map and sub-zone: casts, catches, items (Journal.lua)
    openFish = {},             -- [map id][item id] = catches that were open water, not a pool (Pools.lua)
    itemUses = {},             -- [item id] = { n, kind, last }: items the addon used (Journal.lua)
}

fm.DEFAULTS.character = {
    bank = nil,               -- [item id] = count of the fishing things in the bank, at the last visit (Bank.lua)
    usualGear = {},           -- [slot] = item id worn when not fishing
    usualArmor = {},          -- [slot] = armor piece taken off for fishing gear
}
