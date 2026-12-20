# Ultimate Shaman

A class module for **Ultimate Combat** (by Neill83), built the same way as Ultimate Warrior, for shamans on **World of Warcraft: Forever** (interface 16001, same as Ultimate Combat 0.5.2-beta).

Unofficial: not made by or affiliated with Ultimate Combat's author. You need Ultimate Combat installed for this to do anything.

Ultimate Combat gives you the shared goodies (combat text, announcer, weapon skill bars, level-up banner, racials, nameplates, settings window). Ultimate Shaman bolts the shaman bits on top.

## What it does

**Ability alerts** (big pulsing icons, same look and options as Ultimate Warrior's):

| Alert | Shows when | Default |
|---|---|---|
| Interrupt! | Your target is casting something interruptible: Earth Shock it. Seconds left on their cast in yellow, red tint if you're out of range | On |
| Purge | Your target has magic buffs. The number is how many | On |
| Flame Shock | Missing from your target in combat, or about to drop (2 s, adjustable) | On |
| Stormstrike | Ready and you're in melee range | On |
| Lava Burst | Ready and your Flame Shock is on the target (only if your game still has it) | On |
| Maelstrom Weapon | Enough stacks (5, adjustable) for a quick Lightning Bolt | On |
| Shield up | No Lightning Shield or Water Shield on you (out of combat by default) | On |
| Riptide / Rage of the Farseer / Mana Tide Totem | Cooldown ready in combat (Mana Tide only below 50% mana) | Off |

**Weapon imbues**: a nag icon when a weapon has no imbue (red `!`) or it has under 5 minutes left (yellow). Checks the off hand only when it holds a weapon. Suggests the imbue you cast last, or the one you pick in settings. Quiet in combat unless you ask for it.

**Totem timers**: one icon per element (earth, fire, water, air) in the element's colour with the time left, flashing in the last 10 seconds. Forever has its own totem tracker too, so switch this off if you prefer the game's.

**Scroll to buff**: while your Lightning / Water Shield is missing, or a weapon imbue is missing or about to run out, scroll the mouse wheel to cast it (shield first, then main hand, then off hand). Once you're all buffed the wheel zooms your camera again. Out of combat only, and not while mounted unless you say so. Scrolling over a window (chat, bags) still scrolls the window. Pick wheel up, down or either way in settings.

How it works: a hidden secure action button holds the missing spell, and an override binding points the mouse wheel at it only while something is missing. Blizzard won't let addons change buttons or bindings in combat, so the wheel is released the moment a fight starts.

Shock kills count as finishing blows: the announcer plays "Executed" for them and the level-up banner shows your shock kills.

## Commands

`/ush` (or `/ultimateshaman`, or `/uc`) plus:

- `/ush check` which abilities the alerts found, and how
- `/ush imbues` what the game says about your weapon imbues
- `/ush totems` what the game says about your totems
- `/ush wheel` what the mouse wheel would cast right now
- `/uc config` the settings window: the **Ultimate Shaman** card has the Ability alerts, Weapon imbues, Totem timers and Scroll to buff tabs

## How it plugs in

- `Guard.lua` (follows the same pattern as Ultimate Warrior) shows the "please install Ultimate Combat" window if the core is missing, and does nothing on other classes.
- Ultimate Combat 0.5.2-beta only lists warrior and rogue in `UC.CLASS_ADDONS`, so `Guard.lua` adds `SHAMAN = "UltimateShaman"` before login. Without that the core would treat shamans as "no class module".
- `Shaman.lua` calls `UC:RegisterClass("SHAMAN", {...})` with the class colour, slash commands, finishers, combat text hooks and level-up stats.
- Each module calls `UC:RegisterModule(name, M, "SHAMAN")` and each settings page `UC:RegisterSettingsPage({..., class = "SHAMAN"})`.
- Settings are saved per character in `UltimateShamanDB`, managed by Ultimate Combat's profiles.

## Forever quirks it respects

- No combat log (Forever blocks it). Casts come from `UNIT_SPELLCAST_SUCCEEDED`.
- Values the game hides in combat ("secret" values) go through `UC.Clean()`. When buffs, debuffs or cooldowns are hidden, the addon falls back to its own timers from your casts (shared 6 s shock cooldown, 12 s Flame Shock), or shows nothing rather than nag you wrongly.
- Race isn't checked anywhere, so Skyborne shamans are fine (Ultimate Combat's Racials module handles Skyborne racials itself).

## Install

Copy the `UltimateShaman` folder into `World of Warcraft\_forever_\Interface\AddOns\` (next to `UltimateCombat`). Enable both.

## Status

v0.2.0. Tested only outside the game: the real Ultimate Combat 0.5.2-beta core plus this addon, loaded in a Lua 5.1 harness with stubbed WoW API (all scenarios pass, including hidden "secret" values). Not yet tried in game, so spell IDs for Forever-only spells (Water Shield, Maelstrom Weapon, Rage of the Farseer) are matched by name as a fallback. `/ush check` will tell you what it found.

English only for now; other client languages see English text with their own spell names.

## Esky check

If Esky itself isn't loaded, this addon answers the hidden "who's running Esky?" check from your guild or group: it whispers the asker, as a hidden addon message, which of these addons you have on and their versions. Nothing shows in chat, and it never speaks first. `/eskyshare off` stops it answering, `/eskyshare on` turns it back on.
