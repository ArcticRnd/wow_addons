# Esky

All of Myst's addons in one folder, packed on ice. Install one addon, tick the modules you want in one window, and leave the rest at home. The standalone addons still exist and still work on their own; Esky is the "grab the lot" option.

- Version 1.3.0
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

Each module keeps every slash command it has as a standalone addon.

## The hub

Open it with `/esky`, the minimap button, or the AddOn compartment (the puzzle piece) on retail. Every module gets a row with:

- a tick box to switch it on or off,
- what it's doing right now: running, off, napping because the standalone addon is on, needs its host addon, other class, not on this client, or broke while loading (with the error),
- a Settings button that opens that module's own settings.

**Switching a module on or off takes a `/reload`.** The game can't unload code, so Esky only decides what runs when the UI loads. The hub tells you when you've got changes waiting and has a Reload UI button.

A module that's off does nothing at all: its code never runs, so no frames, no events, no slash commands.

Other commands: `/esky list`, `/esky on <module>`, `/esky off <module>`, `/esky import <module>`, `/esky minimap`, `/esky reload`. A module can be named like `pewmeter`, `pew meter` or by its slash, `pew`.

## One minimap button

Esky has one LibDataBroker launcher and LibDBIcon button. The modules' own minimap buttons don't appear inside Esky, so the "show minimap button" tick in a module's own settings does nothing here. Hover the Esky button for a status list of every module.

## If you've still got the standalone addons

Esky checks before it runs anything. If the standalone version of a module is on, the standalone wins and the Esky module naps (the hub says so). No double events, no slash command fights.

Moving across is painless:

1. Turn the standalones on (Esky can only read an addon's saved settings while that addon is on) and log in. Esky copies their settings. It does this at every login and logout while a standalone is on, so Esky's copy is always the latest.
2. Do that on each character you care about if you use Kills To Level or Goblin Grind, because their recipes and mob lists are saved per character.
3. Turn the standalones off in the AddOns list and `/reload`. The Esky modules take over with your settings.

The hub's "Grab settings" button (or `/esky import <module>`) copies them again on demand, while the standalone is still on.

## Saved settings

Everything lives in `EskyDB` (account) and `EskyCharDB` (per character). Inside, each module's settings are kept under the standalone's own name (`PewMeterDB`, `KillsToLevelDB` and so on), so they stay separate per module.

## How it's built (for whoever works on it next)

The modules are the standalone addons' own code, not rewrites. `tools/build_esky.py` copies each standalone's Lua files into `Esky/Modules/<Name>/`, wraps each file in a function (on its first line, so error line numbers still match the standalone file), copies media, merges the key bindings into `Esky/Bindings.xml`, and writes the file list into both Esky TOCs.

**After changing a standalone addon, run `python3 tools/build_esky.py` and bump Esky's version.** Don't edit `Esky/Modules` by hand.

At load, `Core.lua` runs each module that's on, has its host and isn't running standalone, inside a small environment that:

- gives it the real globals,
- hides LibDBIcon (one minimap button),
- files its Settings pages under Esky,
- remembers its frames so it can be handed its own `ADDON_LOADED`.

Module descriptions (title, slash, saved variables, host addons, class, settings) are in `Modules.lua`.

## Known quirks

- Inside Esky every module reports to the game as "Esky". Blocked action messages name Esky, not the module.
- If the standalone Buff Thanks or Emote Roulette is installed alongside Esky, both declare the same key bindings. They control the same buttons, so set the key once.
- Ultimate Shaman and Ultimate Mage register with Ultimate Combat under the name "Esky". Nobody has tested that against Ultimate Combat in game yet, so they're the modules most likely to need a tweak.
