# Pylos Fishing

Fishing in WoW Forever, reduced to one button.

Stand at the water, start fishing mode and press your key. The addon equips the pole, puts on a lure, eats fishing food, throws the line and reels in, each with the same key. A small timer shows how long the line has been out and when your fish usually bite.

## Getting started

1. Copy the folder `PylosFishing` into `World of Warcraft\_forever_\Interface\AddOns` and start the game.
2. Type `/pf key F` (any key or extra mouse button works), or pick a button with `/pf pad` if you play with a controller.
3. Click the minimap button. Fishing mode is on.

Right-click the minimap button for the settings. `/pf help` explains the chat commands.

## What it keeps for you

- **Session:** time, catches, value and gold per hour. Prices come from TradeSkillMaster or Auctionator if you have one of them, otherwise from the vendor.
- **Journal:** every session, zone, fish, container and pool so far.
- **Collector cards:** one for each fish, in bronze, silver and gold.
- **Zone:** the skill you need here and how many catches the next points will take.

## What it does while you fish

- Opens clams and crates from your bags.
- Swaps to your weapon when something attacks you.
- Makes the splash louder and loots by itself.
- Hides the rest of the interface in immersion mode.

All of it can be switched off. Game settings the addon changes return to your own values when fishing mode ends.

## Something broken?

Send the error text from the chat together with what you were doing.

## License

Free software under the GNU General Public License, version 3 or later (`LICENSE`). The zone values are taken from the vmangos project and the game's own data tables; `SOURCES.md` has the details.

## Development

The offline tests run in plain LuaJIT with a stand-in for the game's API: `luajit tests/<name>_test.lua .` from the repo folder, or `tests\run.ps1` for all of them. `tools/` holds the generators for `Data.lua` and the pool icon.
