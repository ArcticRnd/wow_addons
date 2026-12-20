# Tidy Bags

*(Used to be called Bagnon Auto Sort. Then you went and swapped to Baganator.)*

You open your bags. Chaos. Linen Cloth in four places, a Hearthstone wedged between two fish. You press the sort button. Every. Single. Time.

Not anymore. Tidy Bags sorts your bags (and bank) whenever they open, then goes one better: your junk lines up cheapest stack first, and your food lines up weakest first. Your inventory, now with the personality of a Marie Kondo episode.

Works with **Bagnon** or **Baganator**, on **WoW Forever** (Interface 16001) and retail Midnight (Interface 120107, plus the 12.2.0 PTR). One folder, two .toc files, and each game picks up its own. If you've got both bag addons on, it drives Baganator.

## Why a separate addon?

Because bag addon updates would flatten any edits made inside them. Tidy Bags lives in its own folder, never touches their files, and just presses their own sort for you:

- **Bagnon:** the same thing the broom button does, so the broom's right-click options still apply (server sorting, reverse sorting, locked slots).
- **Baganator:** the same thing its sort button does, so your Baganator sort settings still apply. If you've ticked Baganator's own **Auto sort on open**, Tidy Bags leaves the bag sorting to Baganator and just does the junk and food tidy afterwards. (Its cooldown and vendor checks only apply when Tidy Bags does the sorting.)

## Install

1. Close WoW (or be ready to `/reload`).
2. If you had **Bagnon Auto Sort** installed, delete its `BagnonAutoSort` folder. Your settings carry over.
3. Unzip so you end up with:
   - Forever: `World of Warcraft\_forever_\Interface\AddOns\TidyBags\TidyBags_Forever.toc`
   - Retail: `World of Warcraft\_retail_\Interface\AddOns\TidyBags\TidyBags.toc`
   (Folder name must match the .toc name exactly.)
4. Launch the game and tick **Tidy Bags** in the AddOns list.

## When it sorts (and when it politely doesn't)

It sorts when your bag or bank window goes from closed to open. It skips the sort when:

- you're in combat, dead, or holding an item on your cursor,
- you're browsing an offline copy (an alt's bags, or your bank when you're not standing at it),
- the same window was auto sorted less than 10 seconds ago (the cooldown, so flicking your bags open and shut doesn't make it go feral),
- a vendor, mailbox, auction house or trade window is open (bags only, and you can switch this off). Nobody wants their junk sliding away mid-click at the vendor.

Guild bank and void storage are never touched. Rearranging the guild's stuff uninvited is how you end up in guild drama.

## Junk and food, lowest first

Bag sorts lump your greys together and your food together, but don't care which comes first. After every sort of your bags or bank (the automatic one or you clicking the sort button), Tidy Bags waits for the sort to properly finish, then shuffles items inside those piles only, reading left to right, top to bottom:

- **Junk** (grey items): cheapest stack first, by vendor price x stack size. Two Rock Chips (2s 22c) go before two Rotting Bear Carcasses (3s 36c). The stuff worth destroying is right up front. Switch off with `/tidy junk`.
- **Food & drink**: weakest first, by required level, then item level, then vendor price. Eat the stale bread before the fancy stuff. Switch off with `/tidy food`. Potions, bandages and the like aren't food, so they stay put.

The game's own sort (Bagnon's "server sorting") and Baganator's sorter both move things a bit at a time, so the tidy waits until the bags have stopped moving. Otherwise the sort would just undo it.

Two stacks of the same item are never swapped with each other (the game would merge them instead), so a part stack can sit next to its big brother rather than in perfect order.

**Baganator's category view** lays items out by its own rules, not by bag slot, so the junk and food tidy has nothing visible to do there. Use the single bag view to see it.

## Slash commands

`/tidy` (or `/bas`, or `/tidybags`):

- `/tidy` shows your settings and which bag addon it's driving.
- `/tidy on` / `/tidy off` switches auto sort on or off.
- `/tidy bags` toggles auto sort for your bags.
- `/tidy bank` toggles auto sort for your bank.
- `/tidy shops` toggles skipping bag sorts while a vendor, mail, AH or trade window is open.
- `/tidy cd 30` sets the cooldown in seconds (0 means sort on every open).
- `/tidy junk` toggles lining up junk cheapest stack first.
- `/tidy food` toggles lining up food & drink weakest first.
- `/tidy chatty` toggles a chat line every time it sorts.
- `/tidy now` sorts whatever bag windows are open right now, ignoring the cooldown and on/off settings.

## Things to know

- Settings are account wide (`TidyBagsDB`, copied from `BagnonAutoSortDB` the first time).
- Built against Bagnon 12.1.x and Baganator 848. If a future version renames its insides, Tidy Bags says so in chat and goes to sleep rather than throwing errors.

## Esky check

If Esky itself isn't loaded, this addon answers the hidden "who's running Esky?" check from your guild or group: it whispers the asker, as a hidden addon message, which of these addons you have on and their versions. Nothing shows in chat, and it never speaks first. `/eskyshare off` stops it answering, `/eskyshare on` turns it back on.
