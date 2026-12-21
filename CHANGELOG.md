# Changelog

## 1.1.0

### Fish window
- Caught list rebuilt: value of the whole pile per row with a bar behind it, groups (Fish, Containers, Other), sort chips, containers that fold their contents, and a tooltip with price, source and share of the session value.
- Session rebuilt: gold in the heading bar; below it Caught, Casts, Used up, Gold per hour, Total time and Effective time (the time really spent fishing).
- Cast timer: the first 3 seconds are marked yellow. A press there throws the line again, from the green part on it reels in. This holds from the first cast on and no longer has to be learned, so new players lose no early bites.
- At the skill cap of a rank a hint says what raises it.
- Fix: the numbers above the skill bar no longer reach out of the window.

### Journal
- Zones rebuilt: the fishing skill the water asks for, how many fish got away and at which skill, and what you caught most.
- Time of day for each zone: your measured catch chance per cast and hour, for every fish and clam.
- Sub-zones show from two on, recent sessions have their own list.
- Items are grouped into fish, containers, other and junk.
- Search line in the Collection tab.
- `/pf chart` shows or hides how much was measured behind each chart column.
- The two quest fish (Sickly Looking Fish, Darkshore Grouper) are no collector cards any more.

### Prices
- "Used up" takes the cheapest price to buy, vendor or auction house. It counts camping items too, and what you used up to 3 minutes before the session started.
- New TradeSkillMaster price source "Recent value".

### Fishing mode
- Options to hide the quest tracker and the cooldown manager while fishing mode is on.
- The free Camper's Lure is used first when it is enough. Lures are renewed with less than 25 seconds left.
- Containers come from fixed lists (clams, crates, chests, trunks, bloated fish). Locked chests are never offered, and the option "Include locked boxes" is gone.
- Catch lines stand above each other in one column and no longer cut each other off.
- Fix: no false "lure needed" right after fishing mode starts.

### General
- German translation of all texts, on a German game client.
- Less load in the background, and saved data nothing used any more is cleared.
- Many fixes for fishing mode, key bindings, catch counting and pools.

## 1.0.0
- First release. Fish with one key or controller button: the key equips the pole, puts on a lure, eats fishing food, throws the line and reels in. A cast timer shows when the next bite is due. Sessions, a journal with collector cards, zone skill info, pool pins on the world map and an immersion mode come with it.
