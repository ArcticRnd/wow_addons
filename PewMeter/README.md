# Pew Meter

A teeny personal fight meter. How long did that fight take, what was your DPS, which buttons actually did the damage, where did all your mana go, and who was smacking you about? That's it. No raid meter, no leaderboard of your mates. Just you, admiring yourself. As you should.

```
1:42 Dmg  💀3            412 dps
Lightning Bolt       188  45.6%
Flame Shock           97  23.5%
Attack (Searing T..)  71  17.3%
Earth Shock           56  13.6%
```

Works on **WoW Forever** (1.60.1, Interface 16001) and retail Midnight (12.1.7, Interface 120107, plus the 12.2.0 PTR). One folder, two .toc files, and each game picks up its own.

## Install

1. Close WoW (or be ready to `/reload`).
2. Unzip so you end up with:
   - Forever: `World of Warcraft\_forever_\Interface\AddOns\PewMeter\PewMeter_Forever.toc` (if your install folder is named differently, it's the one next to `_retail_`)
   - Retail: `World of Warcraft\_retail_\Interface\AddOns\PewMeter\PewMeter.toc`
   (Folder name must match the .toc name exactly.)
3. Launch the game and tick **Pew Meter** in the AddOns list.

## The window

One small window, five views. **Click the header** to flip through them (right-click goes back one). **Scroll on the header** to flick back through your last 5 fights.

| View | What it shows |
| --- | --- |
| **Dmg** | DPS by ability, with each one's share of your damage. |
| **Heal** | HPS by ability. Healing Stream Totem gets its credit. |
| **Mana** | Mana spent by ability, per second and as a share. Hover a row for casts, mana per cast, and **damage (or healing) per mana**, so you can finally see which spells are worth the blue juice. |
| **Taken** | What hit you, and who did it, e.g. `Bite (Wolf)`. |
| **Stats** | Kills, damage taken, interrupts, dispels and purges, XP this fight, XP per hour this session, downtime before the pull (gently shaming your drinking breaks), how much of your session you spent fighting, and your best DPS ever on this character. |

The header always shows the fight timer, the view, a skull with your kill count and the headline number for that view.

- **In combat:** a ticking timer, kills, and Blizzard's live numbers for the view you're on. No bars or percentages yet, because the game won't let addons do maths on combat numbers mid-fight (more below). The Mana view is the exception: that's our own maths, so it's fully live.
- **When combat ends:** the full breakdown, with bars and percentages, and different ranks of the same spell merged into one line. Hover a row for the details.
- **Pets and totems count**, tagged with who did it, like `Attack (Searing Totem)`, with blue bars so you can see how hard your totems are carrying you. Don't want them? `/pew pets`.
- **Best DPS:** beat your record (in a fight of 10 seconds or more, so no one-shot brags) and you get a little chat message telling you how great you are.

Drag the window wherever you like.

## Settings and the minimap button

Type `/pew`, left-click the lightning bolt on your minimap, or (retail) use the AddOns puzzle piece by the minimap, and you get a little settings window:

- Show the meter, hide it out of combat, lock it, count pets and totems, show the minimap button.
- Sliders for how many abilities to list, window size and background darkness.
- Buttons to jump to any view, plus your best DPS on this character.
- Reset window position, reset best DPS, and print the last fight to chat.

Right-click the minimap button to show or hide the meter. Drag it around the minimap edge to wherever it annoys you least. Esc closes the settings window.

The minimap button is a proper **LibDBIcon** button (LibDataBroker launcher), so it behaves like everyone else's: minimap button bags and managers can scoop it up, and LDB displays like Titan Panel or ChocolateBar show a Pew Meter launcher too. The libraries ship inside the addon's `Libs` folder, nothing extra to install. If another addon brings a newer copy, the game quietly uses the newest one.

## Slash commands

- `/pew` (or `/pewmeter`) opens the settings window. `/pew help` lists the commands.
- `/pew minimap` shows or hides the minimap button.
- `/pew damage` / `healing` / `mana` / `taken` / `stats` jumps straight to a view.
- `/pew back` / `/pew next` flicks through your last 5 fights.
- `/pew show` / `/pew hide` / `/pew toggle` for the window.
- `/pew auto` hides the window out of combat. It pops up when you pull and hangs about for 20 seconds after, so you can bask.
- `/pew lock` stops it moving.
- `/pew pets` toggles pet and totem damage and healing (from the next fight).
- `/pew rows 8` sets how many abilities to list (1 to 12, default 6).
- `/pew report` prints the fight you're looking at to your chat window (only you see it).
- `/pew best reset` wipes your best DPS on this character, for a fresh start.
- `/pew reset` puts the window back near the middle of the screen.

## How it counts things (and where it can fib)

- **No combat log.** On Midnight-era clients (WoW Forever included) an addon that even listens to the combat log gets Blizzard's blocked popup. Damage, healing, damage taken, interrupts and dispels come from Blizzard's own built-in damage meter instead. If that meter is switched off or unavailable, Pew Meter tells you at login and sits quietly in the corner.
- **Secret numbers in combat.** During a fight the game hands over meter numbers as "secret values" that addons may show but not add up or compare. That's why the live view is plain and the fancy breakdown arrives when combat ends.
- **Mana** is your successful casts times each spell's listed mana cost. Refunds, procs that make a spell free (Clearcasting and friends) and channelled spells that drain per tick won't be exact. It tracks spending, not regen.
- **Kills** are hostile mobs you (or your group) tagged that we see die, either as your target or a nameplate vanishing as it drops, plus "X dies, you gain N experience" messages. Turn on enemy nameplates for the best count. A mob that dies off-screen with no nameplate and gives no XP can slip past.
- **Dispels / purges** is whatever Blizzard's meter counts as a dispel. Purge on enemies should land there, but that's untested.
- **"Fight" means one combat.** The timer starts when you enter combat and stops when you leave it. DPS is your damage divided by that time. Kills and XP that land a second or two after combat drops still count for that fight.
- **Last 5 fights and session stats** reset when you log out or `/reload`. Only your best DPS is saved.
- **Light as a feather.** No per-frame updates at all. It ticks twice a second only while you're in combat and reads the meter a couple of times after each fight.
- Settings are account wide (`PewMeterDB`), best DPS is kept per character.
- Only tested outside the game so far, against a pretend version of Blizzard's meter. Tell me what explodes.

## Esky check

If Esky itself isn't loaded, this addon answers the hidden "who's running Esky?" check from your guild or group: it whispers the asker, as a hidden addon message, which of these addons you have on and their versions. Nothing shows in chat, and it never speaks first. `/eskyshare off` stops it answering, `/eskyshare on` turns it back on.
