# Ultimate Warlock

A class module for **Ultimate Combat** (by Neill83), built the same way as Ultimate Warrior, Ultimate Shaman and Ultimate Mage, for warlocks on **World of Warcraft: Forever** (interface 16001, same as Ultimate Combat 0.5.2-beta).

Unofficial: not made by or affiliated with Ultimate Combat's author. You need Ultimate Combat installed for this to do anything.

Ultimate Combat gives you the shared goodies (combat text, announcer, weapon skill bars, level-up banner, racials, nameplates, settings window). Ultimate Warlock bolts the warlock bits on top.

## What it does

**Demon bar**: a small movable bar for bossing your demon around.

| Button | Left-click | Other |
|---|---|---|
| Attack | `/petattack` your target | Shift: your focus. Optional setting: your mouseover first |
| Stop | `/petfollow` + `/stopattack`: call it off and bring it home | Right-click: also switch it to passive |
| Stay | `/petstay` | |
| Mode | Defensive | Right-click: passive. Shift-click: aggressive. Shows the current stance |
| Health Funnel | Health Funnel on your demon | Only once you know it |
| Demon abilities | Your demon's own pet bar slots 4 to 7 (Torment, Seduction, Spell Lock, Fire Shield...), whatever demon is out | Hover for the game's tooltip |
| Summons (second row) | A button per demon you know | Shift: Fel Domination first. Greyed out with no soul shard; the demon that's out gets a gold frame |

The top row hides while no demon is out and the summon row hides in combat (both can be changed). Clicks work in combat as normal. Blizzard only lets addons build action buttons out of combat, so a change made mid-fight (new spell, bigger buttons) applies once the fight is over.

**Demon macros**: prefer your own action bars? "Make demon macros" (settings, Demon bar tab) or `/ulock macros` writes the same commands as character macros you can drag anywhere (`/macro`, Character tab):

- `UL Attack`, `UL Stop`, `UL Stay`, `UL Mode`: as the buttons above
- `UL Funnel`: Health Funnel on your demon
- `UL Demon`: summons your favourite demon (the one picked on the Armor & Demon tab, or the one you summoned last), shift for Fel Domination
- `UL Control`: whatever the demon out does best: Seduction (mouseover first), Spell Lock (mouseover first), Torment, Intercept or Fire Shield

Once made they're kept up to date by themselves (new demon learned, new favourite). It only ever edits macros with these names, and never makes new ones unless you press the button.

**Ability and proc alerts** (big pulsing icons, same look and options as the other Ultimate modules):

| Alert | Shows when | Default |
|---|---|---|
| Spell Lock! | Your Felhunter is out and your target is casting something interruptible. Seconds left on their cast in yellow | On |
| Instant Bolt! | Shadow Trance (Nightfall): your next Shadow Bolt is instant | On |
| Backlash! | Your next Shadow Bolt or Incinerate is instant | On |
| Molten Core / Decimation / Backdraft | In case Forever gives you these procs | On |
| Life Tap | In combat, under 30% mana and over 60% health | On |
| Healthstone | You carry one, it's ready and you're under 35% health. Number = stones left | On |
| Death Coil | Ready and you're under 40% health | On |
| Health Funnel | Your demon is under 35% health | On |
| Fel Domination | Your demon died mid-fight and it's ready | On |
| Shadowburn | Ready and your target is under 20% health | On |
| Howl of Terror / Amplify Curse | Ready in combat (Howl only while the target is hitting you) | Off |

**Armor & Demon**: a nag icon when your armor (Fel Armor, Demon Armor or Demon Skin) is missing (red `!`) or has under 3 minutes left (yellow), when you've got no demon out, or when a soulstone sits unused in your bags while you're solo. Quiet in combat unless you ask for it.

**Shards & Stones**: counts soul shards, healthstones and soulstones, and shows the number when you're low (shards under 3, no healthstone, no soulstone). Optional "too many shards" warning in yellow. New Forever ranks count too ("... Healthstone", "... Soulstone").

**DoTs & curses**: bars for your DoTs, curses and crowd control on your target (Corruption, Immolate, Curse of Agony, Siphon Life, Fear, Banish, Seduction...), soonest to drop off on top, red in the last 3 seconds. Reads your real debuffs when the game allows, otherwise times them from your casts.

**Scroll to buff**: while your armor is missing (or nearly gone), you have no demon out, a soulstone is going spare, or you're out of healthstones or soulstones, scroll the mouse wheel to cast it. Order: armor, demon, soulstone (on yourself), then make a healthstone, then a soulstone (only with a shard to make it from). Once you're sorted the wheel zooms your camera again. Out of combat only, not while mounted unless you say so.

Drain Soul and Shadowburn kills count as finishing blows: the announcer plays "Executed" for them and the level-up banner counts them.

## Commands

`/ulock` (or `/ultimatewarlock`, or `/uc`) plus:

- `/ulock check` which abilities and procs the alerts found, and how
- `/ulock buffs` your armor, demon and soulstone
- `/ulock shards` your soul shard, healthstone and soulstone counts
- `/ulock bar` what the demon bar can summon
- `/ulock macros` write the demon macros
- `/ulock dots` your DoTs and curses on the target
- `/ulock wheel` what the mouse wheel would cast right now
- `/uc config` the settings window: the **Ultimate Warlock** card has the Demon bar, Ability alerts, Armor & Demon, Shards & Stones, DoTs & curses and Scroll to buff tabs

## How it plugs in

- `Guard.lua` shows the "please install Ultimate Combat" window if the core is missing (one shared window with the other Ultimate modules), and does nothing on other classes.
- Ultimate Combat 0.5.2-beta only lists warrior and rogue in `UC.CLASS_ADDONS`, so `Guard.lua` adds `WARLOCK = "UltimateWarlock"` before login.
- `Warlock.lua` calls `UC:RegisterClass("WARLOCK", {...})` with the class colour, slash commands, finishers, combat text hooks and level-up stats.
- `Stock.lua` holds the shared helpers: bag counting, item cooldowns, aura look-ups, your demon's spellbook.
- Each module calls `UC:RegisterModule(name, M, "WARLOCK")` and each settings page `UC:RegisterSettingsPage({..., class = "WARLOCK"})`.
- Settings are saved per character in `UltimateWarlockDB`, managed by Ultimate Combat's profiles.

## Forever quirks it respects

- No combat log (Forever blocks it). Casts come from `UNIT_SPELLCAST_SENT` / `UNIT_SPELLCAST_SUCCEEDED`, your demon's too (for Spell Lock's cooldown).
- Values the game hides in combat ("secret" values) go through `UC.Clean()`. When buffs, debuffs or cooldowns are hidden, the addon falls back to its own timers from your casts, or shows nothing rather than nag you wrongly.
- Spells are matched by name as well as spell ID, since Forever's own IDs aren't public.
- `UL Control` and the Mode button's aggressive stance use English names (`[pet:Succubus]`, `/petaggressive`). Fine on an English client; if Forever renamed aggressive to assist, shift-click on Mode will say so in chat.

## Install

Copy the `UltimateWarlock` folder into `World of Warcraft\_forever_\Interface\AddOns\` (next to `UltimateCombat`). Enable both.

## Status

v0.1.1 (0.1.1: demon ability icons were blank on Forever, and empty pet bar slots left gaps). Tested only outside the game: the real Ultimate Combat 0.5.2-beta core plus this addon, loaded in a Lua 5.1 harness with stubbed WoW API (every module, every settings page, the demon bar with Voidwalker and Felhunter, macros, alerts, DoT timers read and from casts, scroll to buff, and nothing touched on a secure button in combat). Not yet tried in game, so `/ulock check` is your friend if something doesn't show.

English only for now; other client languages see English text with their own spell names.

## Esky check

If Esky itself isn't loaded, this addon answers the hidden "who's running Esky?" check from your guild or group: it whispers the asker, as a hidden addon message, which of these addons you have on and their versions. Nothing shows in chat, and it never speaks first. `/eskyshare off` stops it answering, `/eskyshare on` turns it back on.
