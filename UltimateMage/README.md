# Ultimate Mage

A class module for **Ultimate Combat** (by Neill83), built the same way as Ultimate Warrior and Ultimate Shaman, for mages on **World of Warcraft: Forever** (interface 16001, same as Ultimate Combat 0.5.2-beta).

Unofficial: not made by or affiliated with Ultimate Combat's author. You need Ultimate Combat installed for this to do anything.

Ultimate Combat gives you the shared goodies (combat text, announcer, weapon skill bars, level-up banner, racials, nameplates, settings window). Ultimate Mage bolts the mage bits on top.

## What it does

**Ability and proc alerts** (big pulsing icons, same look and options as Ultimate Warrior's):

| Alert | Shows when | Default |
|---|---|---|
| Interrupt! | Your target is casting something interruptible: Counterspell it. Seconds left on their cast in yellow, red tint if you're out of range | On |
| Clearcasting | Arcane Concentration procced: next spell is free | On |
| Missile Barrage | Next Arcane Missiles is fast and free (Forever's version) | On |
| Pyroblast! | Heating Up, Forever's Hot Streak, has 3 stacks (a 1.5 s Pyroblast). Stacks needed is adjustable | On |
| Fingers of Frost | Your next spells treat the target as frozen: Ice Lance it. Number = charges | On |
| Arcane Blast | Your Arcane Blast stacks hit 4 (adjustable), seconds before they drop in yellow | On |
| Evocation | Ready in combat and you're under 30% mana | On |
| Mana gem | You carry one, it's ready and you're under 60% mana. Number = gems left | On |
| Ice Block | Ready and you're under 25% health | On |
| Frost Nova / Presence of Mind / Arcane Power / Combustion | Ready in combat (Frost Nova only while the target is hitting you) | Off |

**Armor & Intellect**: a nag icon when your armor (Frost, Ice, Mage or Molten Armor) or Arcane Intellect is missing (red `!`) or has under 3 minutes left (yellow). Suggests the armor you cast last, or the one you pick. Arcane Brilliance counts as Intellect. Quiet in combat unless you ask for it.

**Pantry**: counts conjured water, food and mana gems in your bags and shows an icon with the number when you're low (water under 20, a gem under 1; food is off by default). Forever's new conjured ranks are picked up by name ("Conjured ...") and what they do when used, so they count too. Out of combat only.

**Polymorph timer**: a bar with who you sheeped and the seconds left, flashing in the last 5. It reads the real debuff whenever the sheep is your target, focus, mouseover or has a nameplate, and shows "Broken!" when someone breaks it early. Otherwise it counts from your cast. Optional chat warning (to you only).

**Scroll to buff**: while your armor or Arcane Intellect is missing (or nearly gone), or you're low on conjured water, food or a mana gem, scroll the mouse wheel to cast it. Order: armor, Arcane Intellect (always on yourself), then water, food, gem. Once you're sorted the wheel zooms your camera again. Out of combat only, and not while mounted unless you say so. Pick wheel up, down or either way in settings.

How it works: a hidden secure action button holds the spell, and an override binding points the mouse wheel at it only while something is needed. Blizzard won't let addons change buttons or bindings in combat, so the wheel is released the moment a fight starts. Nothing is ever cast without you scrolling.

Fire Blast and Ice Lance kills count as finishing blows: the announcer plays "Executed" for them and the level-up banner shows how many you got.

## Commands

`/umage` (or `/ultimatemage`, or `/uc`) plus:

- `/umage check` which abilities and procs the alerts found, and how
- `/umage buffs` what the game says about your armor and Arcane Intellect
- `/umage pantry` your conjured water, food and mana gem counts
- `/umage poly` who you've sheeped and for how long
- `/umage wheel` what the mouse wheel would cast right now
- `/uc config` the settings window: the **Ultimate Mage** card has the Ability alerts, Armor & Intellect, Pantry, Polymorph and Scroll to buff tabs

(`/um` was left alone on purpose: too many other addons grab it.)

## How it plugs in

- `Guard.lua` shows the "please install Ultimate Combat" window if the core is missing (one shared window if Ultimate Shaman is missing it too), and does nothing on other classes.
- Ultimate Combat 0.5.2-beta only lists warrior and rogue in `UC.CLASS_ADDONS`, so `Guard.lua` adds `MAGE = "UltimateMage"` before login.
- `Mage.lua` calls `UC:RegisterClass("MAGE", {...})` with the class colour, slash commands, finishers, combat text hooks and level-up stats.
- `Stock.lua` holds the shared helpers: bag counting, item cooldowns, aura look-ups.
- Each module calls `UC:RegisterModule(name, M, "MAGE")` and each settings page `UC:RegisterSettingsPage({..., class = "MAGE"})`.
- Settings are saved per character in `UltimateMageDB`, managed by Ultimate Combat's profiles.

## Forever quirks it respects

- No combat log (Forever blocks it). Casts come from `UNIT_SPELLCAST_SENT` / `UNIT_SPELLCAST_SUCCEEDED`.
- Values the game hides in combat ("secret" values) go through `UC.Clean()`. When buffs, debuffs or cooldowns are hidden, the addon falls back to its own timers from your casts, or shows nothing rather than nag you wrongly.
- Forever-only names (Heating Up, Forever's Missile Barrage, Fingers of Frost charges) are matched by name as well as spell ID, since the IDs aren't public yet. Ice Lance's 8 second cooldown and the hour-long Arcane Intellect come from the game, not hard-coded.

## Install

Copy the `UltimateMage` folder into `World of Warcraft\_forever_\Interface\AddOns\` (next to `UltimateCombat`). Enable both.

## Status

v0.1.0. Tested only outside the game: the real Ultimate Combat 0.5.2-beta core plus this addon, loaded in a Lua 5.1 harness with stubbed WoW API (alerts, procs, pantry, Polymorph break detection, scroll to buff, every settings page in the real settings window, hidden "secret" values, side by side with Ultimate Shaman). Not yet tried in game, so `/umage check` is your friend if something doesn't show.

English only for now; other client languages see English text with their own spell names.

## Esky check

If Esky itself isn't loaded, this addon answers the hidden "who's running Esky?" check from your guild or group: it whispers the asker, as a hidden addon message, which of these addons you have on and their versions. Nothing shows in chat, and it never speaks first. `/eskyshare off` stops it answering, `/eskyshare on` turns it back on.
