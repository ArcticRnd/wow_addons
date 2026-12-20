# Guild Rank Highlight

Puts a coloured border and a `<Rank>` tag on the nameplates of nearby guild members, colour coded by guild rank. One folder works in both games: `GuildRankHighlight.toc` loads on retail (12.1.7 and 12.2.0 PTR), and `GuildRankHighlight_Forever.toc` loads on WoW Forever (Interface 16001). The game picks the right one by itself.

## Install

1. Close WoW (or be ready to `/reload`).
2. Unzip so you end up with this folder:
   `World of Warcraft\_retail_\Interface\AddOns\GuildRankHighlight\GuildRankHighlight.toc`
   (The folder name must match the .toc name exactly.)
   On WoW Forever it goes in that client's own `Interface\AddOns` folder (next to its `Wow.exe`).
3. Launch the game, tick **Guild Rank Highlight** in the AddOns list on the character screen.

## Use

- **Config window:** type `/grh`, left click the minimap button, or (retail) click it in the AddOn compartment by the minimap. It's movable and Esc closes it. Works the same on retail and WoW Forever.
  - Left side: highlight on/off, show border, show rank tag, border thickness, rank tag text size, turn on friendly nameplates, show minimap button
  - Right side: one colour swatch per guild rank, each with a Reset button
  - Bottom: Test mode, Reset all colours, and (where the game has it) a shortcut to the Blizzard options panel
- **Minimap button:** left click opens the config window, right click turns highlighting on or off (the icon goes grey when it's off), drag to move it around the minimap.
- **Blizzard options panel:** Esc > Options > AddOns > Guild Rank Highlight still has the same settings, kept in sync with the window. `/grh options` opens it.
- `/grh toggle` flips the highlight on and off.
- `/grh test` pretends every visible player is a guildie so you can preview colours in a busy city.
- `/grh minimap` shows or hides the minimap button.

## Things to know

- **Minimap button (new in 1.3.0):** it's now a proper **LibDBIcon** button (a LibDataBroker launcher), so it behaves like everyone else's: minimap button bags and managers can scoop it up, and LDB displays like Titan Panel or ChocolateBar get a launcher too. It stays exactly where you left it, same clicks, same show/hide setting. The libraries ship inside the addon's `Libs` folder, nothing extra to install, and if another addon brings a newer copy the game quietly uses the newest one.
- **Friendly nameplates must be on.** No nameplate, no highlight. Shift+V toggles friendly plates, or tick the option above.
- **Dungeons, raids, arenas:** Blizzard makes friendly nameplates forbidden frames inside instances, so the addon quietly does nothing there.
- **Combat (Midnight secret values):** player identity can be hidden from addons mid combat. Plates that appear during combat get checked again as soon as combat ends.
- **Range:** "nearby" means nameplate range (the `nameplateMaxDistance` CVar, roughly 40 to 60 yards).
- **Same faction only** for friendly plates, but that is your whole guild anyway.
- **WoW Forever:** same features and settings. Friendly plates are hidden from addons inside instances there too, and the secret values rules from Midnight apply. The config window and minimap button don't rely on Blizzard's Settings API, so they work there even if the options panel doesn't.

## Esky check

If Esky itself isn't loaded, this addon answers the hidden "who's running Esky?" check from your guild or group: it whispers the asker, as a hidden addon message, which of these addons you have on and their versions. Nothing shows in chat, and it never speaks first. `/eskyshare off` stops it answering, `/eskyshare on` turns it back on.
