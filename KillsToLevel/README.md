# Kills To Level

Hover a mob, see how many more of its mates you need to murder before you ding. That's it. That's the addon.

Adds a gold line to attackable mob tooltips: `Kills to level: 37`. Works on **WoW Forever** (1.60.1, Interface 16001) and retail Midnight (12.1.7, Interface 120107, plus the 12.2.0 PTR). One folder, two .toc files, and each game picks up its own.

## Install

1. Close WoW (or be ready to `/reload`).
2. Unzip so you end up with:
   - Forever: `World of Warcraft\_forever_\Interface\AddOns\KillsToLevel\KillsToLevel_Forever.toc` (if your install folder is named differently, it's the one next to `_retail_`, whatever the launcher called it)
   - Retail: `World of Warcraft\_retail_\Interface\AddOns\KillsToLevel\KillsToLevel.toc`
   (Folder name must match the .toc name exactly.)
3. Launch the game and tick **Kills To Level** in the AddOns list on the character screen.

## How it works

- Kill something. The "X dies, you gain N experience" message tells the addon how much that mob is worth (rested and group bonus included, since that's what you actually get).
- Hover that mob type again: exact count.
- Hover a mob you haven't killed yet: `~` estimate.
  - **Forever:** the good old classic XP formula (5 x your level + 45, more for higher mobs, less for lower ones, double for elites, double while rested). Grey mobs get told off as zero XP.
  - **Retail:** the average of your last 10 kills, because retail XP doesn't follow a public formula.
- Brand new retail character with zero kills? It says "kill one and I'll tell ya". Fair's fair.
- Hidden at max level, on players, on friendlies and on corpses.

## Slash commands

- `/ktl` shows how many mobs it has learned and your recent average XP per kill.
- `/ktl reset` forgets everything for this character.

## Things to know

- **Forever's XP may not be pure 2004.** If Blizzard has tweaked mob XP in Forever, the `~` formula guess will be a bit off, but the exact count after one kill is always right.
- **Midnight restrictions (Forever has them too):** addons can't read the combat log any more, and names or chat text can be hidden ("secret") in combat and in instances. When that happens the addon just skips that kill or tooltip rather than guessing wrong.
- **Rested XP runs out.** Counts learned while rested will be a bit optimistic once your rested bar is gone. They self correct on the next kill.
- Data is per character, keyed by mob name.

## Esky check

If Esky itself isn't loaded, this addon answers the hidden "who's running Esky?" check from your guild or group: it whispers the asker, as a hidden addon message, which of these addons you have on and their versions. Nothing shows in chat, and it never speaks first. `/eskyshare off` stops it answering, `/eskyshare on` turns it back on.
