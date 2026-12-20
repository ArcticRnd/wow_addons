# Esky

All of Myst's addons in one folder, packed on ice. Install one addon, tick the modules you want in one window, and leave the rest at home. The standalone addons still exist and still work on their own; Esky is the "grab the lot" option.

- Version 1.7.1
- Slash: `/esky`
- Retail (Midnight, interface 120107 / 120200) via `Esky.toc`, WoW Forever (16001) via `Esky_Forever.toc`

## What's in the esky

| Module | Slash | Needs | Settings from the hub |
| --- | --- | --- | --- |
| Pew Meter | `/pew` | Retail (built-in damage meter) | Its own window |
| Buff Thanks | `/bth` | | Its own window (and its page under Esky in the game's AddOns settings) |
| Guild Rank Highlight | `/grh` | | Its own window (and its pages under Esky in the game's AddOns settings) |
| Kills To Level | `/ktl` | | Small Esky panel |
| Rage Advisor | `/ra` | Warriors (sits out on other classes) | Its own window |
| Goblin Grind | `/grind` | Auctionator (or TradeSkillMaster) | Its own window |
| Loot Count | `/lcount` | | Small Esky panel |
| Emote Roulette | `/emo` | | Its own window |
| Tidy Bags (was Bagnon Auto Sort) | `/tidy` | Bagnon or Baganator | Small Esky panel |
| How Now Brown Cow | `/cow` | | Small Esky panel |
| Ultimate Shaman | `/ush` | Ultimate Combat (WoW Forever) | Ultimate Combat's settings window |
| Ultimate Mage | `/umage` | Ultimate Combat (WoW Forever) | Ultimate Combat's settings window |
| Ultimate Warlock | `/ulock` | Ultimate Combat (WoW Forever) | Ultimate Combat's settings window |
| Tally Ho | `/tally` | | Its own window |

Each module keeps every slash command it has as a standalone addon.

## The hub

Open it with `/esky`, the minimap button, or the AddOn compartment (the puzzle piece) on retail. Every module gets a row with:

- a tick box to switch it on or off,
- what it's doing right now: running, off, napping because the standalone addon is on, needs its host addon, other class, not on this client, or broke while loading (with the error),
- a Settings button that opens that module's own settings.

**Switching a module on or off takes a `/reload`.** The game can't unload code, so Esky only decides what runs when the UI loads. The hub tells you when you've got changes waiting and has a Reload UI button.

A module that's off does nothing at all: its code never runs, so no frames, no events, no slash commands.

Other commands: `/esky list`, `/esky on <module>`, `/esky off <module>`, `/esky import <module>`, `/esky version`, `/esky share on|off`, `/esky minimap`, `/esky reload`. A module can be named like `pewmeter`, `pew meter` or by its slash, `pew`.

## One minimap button

Esky has one LibDataBroker launcher and LibDBIcon button. The modules' own minimap buttons don't appear inside Esky, so the "show minimap button" tick in a module's own settings does nothing here. Hover the Esky button for a status list of every module.

## If you've still got the standalone addons

Esky checks before it runs anything. If the standalone version of a module is on, the standalone wins and the Esky module naps (the hub says so). No double events, no slash command fights.

Moving across is painless:

1. Turn the standalones on (Esky can only read an addon's saved settings while that addon is on) and log in. Esky copies their settings. It does this at every login and logout while a standalone is on, so Esky's copy is always the latest.
2. Do that on each character you care about if you use Kills To Level or Goblin Grind, because their recipes and mob lists are saved per character.
3. Turn the standalones off in the AddOns list and `/reload`. The Esky modules take over with your settings.

The hub's "Grab settings" button (or `/esky import <module>`) copies them again on demand, while the standalone is still on.

## Staying up to date

Addons can't go online, so Esky can't check CurseForge itself. It does what the big raid addons do: it swaps version numbers with other people running Esky, using hidden addon messages in guild and group chat (nobody sees them in chat).

- At login, and when you join a group, Esky says hello with its version. Anyone with a newer Esky answers, after a short random wait, and only one or two of them do.
- If someone has a newer Esky, you get one line in chat straight away, and a red reminder after every login or `/reload` until you update: "a newer Esky (1.5.0) is out. You've got 1.4.0. Grab the latest, then /reload." The top of the hub and the minimap button's tooltip say it too.
- When Esky itself gets updated, the first login after says so and lists the modules whose version changed.
- If a standalone addon is the one running (its Esky module naps) but it's older than the copy inside Esky, its row in the hub turns red with both version numbers, the top of the hub says how many, and chat reminds you after every `/reload`. Update the standalone, or turn it off and `/reload` to use Esky's copy.
- `/esky version` lists Esky's version, the newest one heard, and every module next to its standalone's version. `/esky version forget` clears a reminder. A version that nobody mentions again for 30 days is forgotten anyway.

It only knows about versions other Esky users have. If nobody you group with or share a guild with runs a newer one, there's nothing to hear.

## Who's on Esky

Anyone in your guild or group can ask, with a hidden addon message, who's running Esky. Your Esky answers them alone, by hidden whisper, with its version, which game client you're on, and which modules you have on (running, off, or napping because the standalone is on). It waits a random second or few first, so a big guild doesn't all answer at once, and it answers the same person at most once every 30 seconds and five people a minute.

Nothing else is sent: no character details, settings or anything you've done in game.

`/esky share off` keeps your module list to yourself, so you answer with your version only. `/esky share on` turns it back on, and `/esky share` says which you've got.

The standalone addons answer the same check when Esky isn't loaded, listing which of them you have on and their versions (`/eskyshare off` stops them). With Esky loaded they stay quiet and Esky answers for them all. They share one file, `EskyBeacon.lua`, which the build leaves out of Esky.

## Saved settings

Everything lives in `EskyDB` (account) and `EskyCharDB` (per character). Inside, each module's settings are kept under the standalone's own name (`PewMeterDB`, `KillsToLevelDB` and so on), so they stay separate per module.

## How it's built (for whoever works on it next)

The modules are the standalone addons' own code, not rewrites. `tools/build_esky.py` copies each standalone's Lua files into `Esky/Modules/<Name>/`, wraps each file in a function (on its first line, so error line numbers still match the standalone file), copies media, merges the key bindings into `Esky/Bindings.xml`, and writes the file list into both Esky TOCs.

**After changing a standalone addon, run `python3 tools/build_esky.py` and bump Esky's version.** `EskyBeacon.lua` is the one file not to edit in a standalone: change `tools/shared/EskyBeacon.lua` and run `python3 tools/sync_beacon.py`, which copies it into every standalone. Don't edit `Esky/Modules` by hand. The build also copies each standalone's TOC version into `Modules.lua`, which is what the old-standalone warning compares against. Esky's own version comes from its TOC at load.

At load, `Core.lua` runs each module that's on, has its host and isn't running standalone, inside a small environment that:

- gives it the real globals,
- hides LibDBIcon (one minimap button),
- files its Settings pages under Esky,
- remembers its frames so it can be handed its own `ADDON_LOADED`.

Module descriptions (title, slash, saved variables, host addons, class, settings) are in `Modules.lua`.

## Known quirks

- Inside Esky every module reports to the game as "Esky". Blocked action messages name Esky, not the module.
- If the standalone Buff Thanks or Emote Roulette is installed alongside Esky, both declare the same key bindings. They control the same buttons, so set the key once.
- Ultimate Shaman, Ultimate Mage and Ultimate Warlock register with Ultimate Combat under the name "Esky". Nobody has tested that against Ultimate Combat in game yet, so they're the modules most likely to need a tweak.
