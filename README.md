# Pylos Fishing

Fish with one key in WoW Forever. It equips your pole, puts on a lure, eats fishing food, casts and reels in. Every cast goes into a journal that shows you where fishing pays off.

## Getting started

1. Copy the folder `PylosFishing` into `World of Warcraft\_forever_\Interface\AddOns` and start the game.
2. Type `/pf key F` (any key or extra mouse button works), or pick a button with `/pf pad` if you play with a controller.
3. Middle-click the minimap button to start fishing mode. Left-click opens the fish window, right-click the settings.

`/pf help` explains the chat commands. Needs no other addon. English and German, whichever your game uses.

## While you fish

- Picks the weakest lure and food that still lands every fish, and skips the lure if you don't need it.
- Shows the cast, your lure and your food as arcs around your character, or in a small window.
- Puts your weapon back on when something attacks you.
- Opens clams and crates between casts.
- Turns music and ambience down so you hear the splash, or uses the volumes you set.
- Hides the parts of the game's interface you choose: action bars, chat, minimap, buffs, names and more. In a fight all of it is back.
- Immersion mode, a button in the fish window, hides everything at once but the world and the addon's own windows.

Almost everything can be switched off. Game settings the addon changes return to your own values when fishing mode ends.

## What the journal tells you

- Which of your zones makes the most gold per hour, in open water and at pools, and when pools are worth the way.
- What you catch in each zone and sub-zone, and how often.
- When a fish bites, on its card.
- How many fish got away in your last 100 casts.
- Where each fish can be caught, on a map of the zone.
- What can be caught in each lake, river and stretch of coast.
- Where you fished in each session, how long at pools and what it brought.
- What was in your clams, crates and chests, and what an opening brings on average.
- Your chance to land a fish in any zone, and which gear, lure or food would raise it.

The figures come from your own casts; which fish live in a water comes from the vmangos database. Prices come from TradeSkillMaster or Auctionator if you have one of them, otherwise from the vendor.

There are also collector cards for all 67 fish and trophies, the known places of pools on the world map and the minimap, and a countdown and Tastyfish counter for the Stranglethorn Extravaganza.

## Something broken?

Send the error text from the chat together with what you were doing.

## License

Free software under the GNU General Public License, version 3 or later (`LICENSE`). The zone values are taken from the vmangos project and the game's own data tables; `SOURCES.md` has the details.

## Development

The offline tests run in plain LuaJIT with a stand-in for the game's API: `luajit tests/<name>_test.lua .` from the repo folder, or `tests\run.ps1` for all of them. `tools/` holds the generators for `Data.lua` and the pool icon.
