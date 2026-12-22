# Changelog

## 1.2.0

### Journal
- Map of your catches: click a fish or container in the Collection tab and a map shows where you caught it, blue for pools, orange for open water. Zoom with the buttons, drag to move, switch to the whole zone. The map fills from this version on.
- New tab "Skill check": pick any zone and see your chance to land a fish there, what the skill is made of, which pole, line, gear, lure and food you have in bags and bank, what they cost, and what to do next.
- Bank contents come from Baganator if you have it, otherwise from your last visit to the bank.
- Charts show no bar under 10 casts and a pale one under 30, so a single lucky cast no longer reads as 100%.
- The Collection scrolls in small steps while a card is open.

### Cast window
- Rebuilt with a fixed size: it always says what your key does next and what is missing, with buttons for lure and food, water walking and your mount.
- Every catch lists name and value of each item with its own total. New catches move the older ones up.
- A cast you cut off says "interrupted" and no longer counts.

### Fishing mode
- Containers open by themselves at the start of a cast and in pauses, without a key press. Needs auto loot and 5 free bag slots.
- Lure and food are planned together: the key takes the weakest pair with which no fish gets away, else the strongest. One switch for both.
- The lure is skipped when your skill is enough without it, unless you know Luremaster.
- The Hook of the Master Angler is no longer put on by itself.

### Windows
- Themes: "Blizzard Glass" is the new standard and gives every window a dark, slightly see-through background. "Blizzard" is the look as before.
- After a /reload the windows that were open come back.
- Camping opens from a small tab at the lower right of the fish window.
- The Extravaganza page has no button any more. On Sundays in Stranglethorn Vale it opens by itself under the fish window, and again when the event starts.
- After an update a window tells what is new. `/pf news` shows it again.

### Fixes
- The skill of worn gear was counted twice. Counts that are still in the log are put right.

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
