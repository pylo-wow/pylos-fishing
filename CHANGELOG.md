# Changelog

## 1.5.0

### New cast window
- Arcs around your character: the cast on the left, what is left of lure and food on the right. It is set after the update. A small window after your first cast leads back to the old look.
- Four styles: Still water, Current, Vial and Simple.
- Settings, Cast window, Customize: all its options in a small window, with a live preview beside it.
- Pick your own color for every bar, or let lure and food take the colors of their icons.
- Size, opacity and faint buttons of the arcs can be set. The old look has a size of its own.
- A click on the fishing icon does what the cast key does.
- Mounting has a color of its own. Results stay 2 seconds.

### Catches
- A fish that got away shows up in the catch display.
- Coins out of a container are shown, also when nothing else was in it.
- The catch display has its own opacity and can stand left or right of the arcs. It shows the price of one item, the total adds up.
- The caught list and its sum count a catch when its icon lands.
- Sounds for valuable catches start later: at 3, 15 and 30 times the usual catch of the zone, for containers at 1.5, 3 and 5 times their average. A container counts with all that was in it.

### Fights
- Your cast key does its usual job as soon as a fight begins, and your weapon comes back at once.
- The map of a session shows where you were attacked.

### Maps
- Pools fade from the minimap when you are close. Can be switched off.
- The number of places stands beside the icon.

### Better
- The settings are sorted by what you see or do, with short names and texts.
- A warning 30 seconds before water walking ends. The cast key no longer drinks the draught, its button and its own key do.
- The camping window shows the cooldown of its items.

### Fixes
- Fishing mode left during a cast: your weapon waits until the cast is over.
- A new collector card shows the count that brought it, not 301 after two fish at once.
- Mounting or eating right after a cast shows up at once.
- The size sliders work while you drag them.

## 1.4.1

### Better
- Less work for the game while you fish and on the maps.
- The German texts are reworked and use the terms of the German game.

### Fixes
- Your weapons come back also when you put the fishing pole on by hand.
- Fishing mode ended with a weapon in hand: your usual armor comes back at once, not after the next fight.
- Containers opened from the bags have a row of their own in the fish window, so the rows add up to the value of the session.
- A container with nothing but coins counts as an opening in the chances of its items.
- Pools of the Stranglethorn Extravaganza no longer count at their place on the map and in their loot either.
- Another player's linked recipes are no longer taken for your own.
- A purchase in the Extravaganza counts only when you really got the item.
- A shaman's Water Walking is recognized in every language, floating wreckage also in the German game.
- An open pool map shows the right pool after you picked another one in the question.
- The cast timer no longer shows an old lure as active when fishing mode starts, and the mount button shows its cooldown.
- The caught list leaves no old rows behind when you show fewer, and a catch flies to its own row.

## 1.4.0

### Journal
- Zones: open water and pools are rated apart, each with its gold per hour, and the zone tells from how many pools an hour on they are worth the way. Standing around does not count, containers count with what they give on average.
- New table of pools in the Zones tab: what one pool of each kind is worth and what is in it. The Stranglethorn Extravaganza is left out of all pool figures.
- History: how much of a session you spent at pools, the places you fished on a map, and what came out of each container. A filter shows sessions over 20 minutes, mainly at pools or mainly in open water.
- Details open in a box under the table. No more pages that slide in, no Back button.
- "Got away" counts your last 100 casts instead of all casts ever.
- The Collection is the first tab. Shift-click links an item in the chat.

### Collector cards
- Six metals from bronze to arcanite, with three stars each on the way to the next. Rare fish need only a few catches.
- Trophies, the rare fish, have a table of their own.
- A card shows when the fish bites and where you caught it. A fish you have not caught yet shows the zones it lives in.
- Containers show what an opening brings on average and the chance of each item.

### Maps
- Known places of pools are on the world map, the minimap and the journal's maps, grey until you fish there. The rim shows which trunk a pool can hold, the tooltip which pools can appear.
- One map for each zone, with a choice of fish: only the waters and pools that have it stand out.
- Click a water or a pool to see what can be caught there. Close pools are one icon with their number until you zoom in.

### Fishing
- A sound for valuable catches, in three steps. What is valuable goes by the usual catch of the zone.
- A sound when a meal is finished or a lure is on.
- A second cast key.
- The session clocks stand still while the game marks you as away.

### Prices
- The average price of an item comes from the last 14 days.
- Trophies count with the vendor price only.

### Removed
- The time of day view with its charts and `/pf chart`. When a fish bites is on its card.

### Fixes
- The auction house cut was taken off twice in the profession window.
- Reeling in too early is no longer counted as a miss.
- Fishing mode no longer casts without lure and food right after it starts.
- Your usual armor is remembered until it is worn again.
- The music setting survives a /reload, and loot that arrives late is counted.

## 1.3.0

Restart the game once after this update: a /reload does not load the new pictures.

### Journal
- Rebuilt as one window: every tab is a table, a click slides a page in beside it. With a search, a way back and one Escape for each window.
- Settings and help are a tab of the journal, with a search over all options.
- Maps of the waters of every zone, also in caves and cities. Each lake, river and stretch of coast shows what you caught in it; known pools are on the map. Size and opacity of the icons can be set right there.
- Sub-zones with a fishing skill of their own can be chosen in the gear view.
- Sessions show the way you covered.
- New option "Journal like the game's windows": it opens at the left and moves aside for other windows. Off by default.

### Fish window
- New zone block: your chance to land a fish on one bar, the skill the water asks for and one piece of advice.
- Session figures: catches per hour, share of misses, value of a catch. The gold per hour counts from the first cast on.
- The caught list can show the price of one instead of the whole pile.
- Shift-click on the fishing button starts a new session.

### Fishing mode
- Hide parts of the game's interface while fishing, each with its own option (Display, Game UI): player, target and group frames, action bars by number, experience bar, micro menu, bags, minimap, buffs, damage meter, chat, cast bar, names in the world and more. In a fight all of it is back.
- Immersion mode hides everything at once and is only started by hand now. The option to start it with fishing mode is gone.
- Volume sliders for fishing mode with example sounds.
- Containers open about 3 to 4 seconds into a cast, after the time in which a press casts again.
- The pole with the most skill is always taken, the choice of a pole is gone.

### Pools
- Pools you have fished are on the minimap too, with size and opacity of their own.
- New pool icon with a large fish. Icons can be made as small as 8 px.

### Windows
- A theme each for the fish window, the cast timer and the journal.
- Event, pool question and news are small notices with the same frame.

### Removed
- `/pf fx`, `/pf pools` and the button on the world map. Size and opacity of the pool icons are in the settings.

### Fixes
- Escape works again after a fight that began in immersion mode.
- Controller buttons work even when the controller wakes up later.
- Erasing all records clears the bite times too.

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
