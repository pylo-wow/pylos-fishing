# Pylos Fishing: sources

Pylos Fishing is free software under the GNU General Public License,
version 3 or (at your option) any later version (`LICENSE`). Its game facts
(`Data.lua`: zones, sub-zones, fishing spells and lures) are generated from
the sources below.

## Blizzard Entertainment's game data

World of Warcraft, its game data and its names (of items, zones and spells),
its texts and its art are the property of Blizzard Entertainment, Inc. They
are not covered by the GNU General Public License of this addon, which
applies only to the addon's own work. They are used here, as every interface
add-on uses the game client's data, for a free user interface add-on of
World of Warcraft. This addon is not made or endorsed by Blizzard
Entertainment.

## The game client's tables

The client's DB2 tables `UiMapAssignment`, `UiMap`, `AreaTable` (the zone of
a position), `SpellEffect` (spells that put out a fishing bobber or a
temporary enchantment), `ItemSparse` (vendor prices), `UiMapXMapArt`, `WorldMapOverlay` and `WorldMapOverlayTile` (which
pictures of the client make up a fully explored zone map, `MapArt.lua`: only their numbers and places, no art), read as CSV from
[wago.tools](https://wago.tools/db2).

## The game client's terrain

The shapes of the waters (`Waters.lua`, `Media/waters*.blp`) are computed from
the water and the ground heights in the client's terrain files (ADT) and the
water in its building files (WMO, their areas from `WMOAreaTable`); the
pictures are drawn from these shapes and hold no art of the game.

## vmangos (1.12 data)

The [vmangos](https://github.com/vmangos/core) world database, licensed
GPL-2.0-or-later: the table `skill_fishing_base_level` (the skill a fishing
area needs), and the tables `gameobject`, `gameobject_template` and `gameobject_loot_template` (the
places of fishing pools, `PoolPlaces.lua`: put on the zone maps, places close
together made one, places without water today left out, with the kinds of pools of each), and the tables
`fishing_loot_template` and `reference_loot_template` (the fish of the open water of each zone, `ZoneFish.lua`). WoW Forever may place some things differently, so the addon also
learns from what it sees in game.

The zones of a few rare fish that these tables do not have (`data.MORE_IN` in `Data.lua`) were looked up in the
Warcraft Wiki (warcraft.wiki.gg) and in "One That Didn't Get Away" on almarsguides.com.

vmangos is licensed under the GNU General Public License, version 2 or (at
your option) any later version (GPL-2.0-or-later). Its copyright lines, as
its source files give them:

    Copyright (C) 2005-2011 MaNGOS <http://getmangos.com/>
    Copyright (C) 2009-2011 MaNGOSZero <https://github.com/mangos/zero>
    Copyright (C) 2011-2016 Nostalrius <https://nostalrius.org>
    Copyright (C) 2016-2017 Elysium Project <https://github.com/elysium-project>

and the vmangos contributors (https://github.com/vmangos/core). Thanks to
all of them.
