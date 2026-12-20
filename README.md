# WoW Addons by Myst Demeanour

Home-made World of Warcraft addons, built to scratch my own itches and shared in case they scratch yours. Every addon ships two TOC files, so one folder works on both clients:

- `<Name>.toc` for retail (Midnight, interface 120107 / 120200)
- `<Name>_Forever.toc` for WoW Forever (interface 16001)

The exception is Ultimate Shaman: it plugs into the third-party Ultimate Combat addon, which is Forever-only, so it ships one TOC at interface 16001.

Want the lot in one go? [Esky](Esky/) bundles most of them as modules you can switch on or off from one window, with one minimap button.

| Addon | Version | Slash | What it does |
| --- | --- | --- | --- |
| [Buff Thanks](BuffThanks/) | 1.3.1 | `/bth` | Notices when a kind stranger buffs you and thanks them, with a custom message per buff. |
| [Guild Rank Highlight](GuildRankHighlight/) | 1.3.1 | `/grh` | Highlights nearby guild members' nameplates, colour coded by guild rank. |
| [Kills To Level](KillsToLevel/) | 1.1.1 | `/ktl` | Adds "Kills to level: N" to mob tooltips and learns XP per kill as you go. |
| [Rage Advisor](RageAdvisor/) | 1.1.1 | `/ra` | Tells warriors which button to smash right now: Overpower, Execute, Revenge, interrupts and more. |
| [Loot Count](LootCount/) | 1.0.1 | `/lcount` | Adds your new total to your loot messages: [Light Leather]x2 (22). |
| [Pew Meter](PewMeter/) | 1.3.1 | `/pew` | Tiny personal fight meter: DPS, healing, mana spent, damage taken and kills by ability, plus your last 5 fights. Just you. |
| [Goblin Grind](GoblinGrind/) | 1.4.1 | `/grind` | Uses Auctionator prices and your professions to show what makes money, how many you can make from your bags and bank, and the cheapest way to skill up. |
| [Ultimate Shaman](UltimateShaman/) | 0.2.1 | `/ush` | Unofficial shaman class module for Ultimate Combat (Forever only, needs Ultimate Combat installed): interrupt, Purge and Flame Shock alerts, shield and weapon imbue nags (scroll the mouse wheel to cast what is missing), totem timers. |
| [Emote Roulette](EmoteRoulette/) | 1.1.1 | `/emo` | A button per mood (thanks, rude, respect, hello, cheer, flirt, silly, sorry) that fires a random emote at your friendly target. |
| [Tidy Bags](TidyBags/) | 2.0.3 | `/tidy` | Sorts your Bagnon or Baganator bags and bank every time you open them, then lines up junk cheapest first and food weakest first. |
| [Guild Nigerian Prince Scam Lotto](GuildNigerianPrinceScamLotto/) | 1.0.0 | `/lotto` | Guild lotto through your mailbox: guildies mail gold with "lotto" in the subject, get a ticket per gold, and a dramatic draw posts 1st, 2nd and 3rd to guild chat. Standalone only, not in Esky. |
| [How Now Brown Cow](HowNowBrownCow/) | 1.1.1 | `/cow` | Automatically /moo at any Tauren who runs past. Not in towns, not in combat, not in instances. |
| [Ultimate Mage](UltimateMage/) | 0.1.1 |  | Class module of Ultimate Combat for Mages in World of Warcraft: Forever: Counterspell and proc alerts, armor and Arcane Intellect nags, conjured food, water and mana gem stock, a Polymorph timer, and scroll the mouse wheel to cast a missing buff. |
| [Tally Ho](TallyHo/) | 1.1.2 | `/tally` | Hunt a list of mobs: red X's where they died, loot drop rates, the fastest lap of the spawns, and a key that targets the next one. |
| [Ultimate Warlock](UltimateWarlock/) | 0.1.1 | `/eskyshare` | Class module of Ultimate Combat for Warlocks in World of Warcraft: Forever: a demon bar with attack, stop, stay and mode buttons (and real macros to drag onto your bars), proc and interrupt alerts, armor, soulstone and demon nags, soul shard and healthstone counts, DoT and curse timers, and scroll the mouse wheel to cast what's missing. |
| [Esky](Esky/) | 1.7.1 | `/esky` | Everything above except the lotto, in one folder, packed on ice: tick the modules you want in one window, one minimap button. Standalone copies win if they're also installed. |

## Installing

Grab the zip for the addon you want from the [Releases](../../releases) page, unzip it into your game's `Interface/AddOns/` folder, and restart or `/reload`. The folder name must match the TOC name, so don't rename it. Each addon's own README has the details.

## Bugs and ideas

Open an issue. Be nice, I'm doing this for free and for fun.

## For developers

- `python3 tools/package.py` zips every addon into `dist/`, named by its TOC version. Name some addons (`python3 tools/package.py Esky TidyBags`) to zip only those.
- `python3 tools/build_esky.py` repacks the standalone addons into `Esky/Modules`. Run it after changing any standalone, and bump Esky's version.
- Releases (`.github/workflows/release.yml`):
  - **Run workflow** on the Actions tab releases the addons you type in (blank = all).
  - A tag like `esky-1.1.1` releases just that addon. The version must match its TOC.
  - A tag like `v2026.12.15` releases everything.
- CurseForge: on `v` tags, `tools/curseforge_upload.py` also uploads every addon listed in `curseforge/project-ids.json` (folder name to CurseForge project id, see `project-ids.example.json`) whose version changed since the previous `v` tag. Game versions come from each addon's TOCs (retail plus WoW Forever, or Forever only for the Ultimate Combat modules). The changelog comes from the addon's `CHANGELOG.md`. Needs the `CF_API_KEY` repo secret. The guild lotto is never uploaded.

## Licence

My code is MIT, see [LICENSE](LICENSE). The libraries under each addon's `Libs/` folder belong to their own authors, see [THIRD-PARTY.md](THIRD-PARTY.md).
