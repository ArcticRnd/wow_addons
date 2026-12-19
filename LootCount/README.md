# Loot Count

Ever looted a Light Leather and wondered "how many of these have I actually got now?" without cracking open four bags like a raccoon in a bin? Sorted.

Your own loot lines get your new total tacked on the end:

```
You receive loot: [Light Leather]x2 (22)
You receive loot: [Lion Meat] (5)
```

Works on **WoW Forever** (1.60.1, Interface 16001) and retail Midnight (12.1.7, Interface 120107, plus the 12.2.0 PTR). One folder, two .toc files, and each game picks up its own.

## Install

1. Close WoW (or be ready to `/reload`).
2. Unzip so you end up with:
   - Forever: `World of Warcraft\_forever_\Interface\AddOns\LootCount\LootCount_Forever.toc` (if your install folder is named differently, it's the one next to `_retail_`)
   - Retail: `World of Warcraft\_retail_\Interface\AddOns\LootCount\LootCount.toc`
   (Folder name must match the .toc name exactly.)
3. Launch the game and tick **Loot Count** in the AddOns list.

## What gets a number

- Your own loot, items pushed into your bags (quest rewards, mail-style pushes), things you craft and bonus rolls.
- Not other people's loot. Their bags are their business.
- Gear and other one-per-slot things are skipped by default, because "(1)" on every green is just noise. Turn it on with `/lcount gear` if you like noise.

## Slash commands

- `/lcount` (or `/lootcount`) shows your settings.
- `/lcount on` / `/lcount off` switches the counts on or off.
- `/lcount bank` toggles adding your bank (and reagent / warband bank on retail) to the total. The bank number only knows what's in there once you've opened the bank this session.
- `/lcount gear` toggles counts on unstackable items.

## Things to know

- **The timing race.** The loot message and the bag update arrive in either order, so a naive "count my bags" is often one short. The addon keeps a snapshot of your bags and a tiny ledger of what's been announced versus what's actually landed, so the number is right whichever one wins.
- **Midnight restrictions (Forever has them too):** chat text can be "secret" in combat and instances. When it is, the line is left exactly as Blizzard wrote it. No combat log is touched at all.
- Settings are account wide (`LootCountDB`).

## Esky check

If Esky itself isn't loaded, this addon answers the hidden "who's running Esky?" check from your guild or group: it whispers the asker, as a hidden addon message, which of these addons you have on and their versions. Nothing shows in chat, and it never speaks first. `/eskyshare off` stops it answering, `/eskyshare on` turns it back on.
