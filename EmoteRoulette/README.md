# Emote Roulette

A little bar of mood buttons. Pick a mate, click a mood, and the addon spins the wheel and fires a random emote from that mood at them. Thanks, rude, respect, and five more for good measure. Why type `/thank` like a peasant when you could let fate decide whether you `/bow` or `/hug`?

```
[|] [Thanks] [Rude] [Respect] [Hello] [Cheer] [Flirt] [Silly] [Sorry]
```

Works on **WoW Forever** (Interface 16001) and retail Midnight (12.1.7, Interface 120107, plus the 12.2.0 PTR). One folder, two .toc files, and each game picks up its own.

Buff Thanks already does the automatic thank-yous when strangers buff you. This one is all on demand: you press, it emotes.

## Install

1. Close WoW (or be ready to `/reload`).
2. Unzip so you end up with:
   - Forever: `World of Warcraft\_forever_\Interface\AddOns\EmoteRoulette\EmoteRoulette_Forever.toc` (if your install folder is named differently, it's the one next to `_retail_`)
   - Retail: `World of Warcraft\_retail_\Interface\AddOns\EmoteRoulette\EmoteRoulette.toc`
   (Folder name must match the .toc name exactly.)
3. Launch the game and tick **Emote Roulette** in the AddOns list.

## The moods

| Mood | Emotes it picks from (out of the box) |
| --- | --- |
| **Thanks** | thank, bow, applaud, hug, smile, cheer |
| **Rude** | rude, chicken, raspberry, moon, insult, spit, fart, taunt, mock |
| **Respect** | salute, kneel, praise, commend, nod, bow |
| **Hello** | wave, hello, greet, welcome, nod, smile |
| **Cheer** | cheer, dance, victory, congratulate, roar, flex |
| **Flirt** | flirt, kiss, wink, love, blush, shy, giggle, sexy |
| **Silly** | silly, dance, train, joke, giggle, tickle, poke, bonk |
| **Sorry** | sorry, cry, sigh, shrug, grovel, beg, oops |

All of it is editable, so if your idea of respect is `/moon`, who are we to judge.

**Friendly targets only.** Nothing fires unless your target is someone you could heal (a party member, a guildie, a random gnome in town). No target or a hostile one and you get a polite nudge in chat instead. You can still be rude to your friends. That's what friends are for.

**No back to back repeats.** Each button won't fire the same emote twice in a row (switch it off in settings if you like chaos).

## Cheeky lines (optional)

Each mood also has a few lines like *"Myst reckons Bob got dressed in the dark."* Turn up **Cheeky line chance** in settings and that's how often one goes out after the emote. It starts at 0, so out of the box it's emotes only.

- Plain lines go out as `/e`, so write them as actions: `tips their hat to %t.`
- Start a line with `/s` to say it out loud instead: `/s Cheers %t, you legend!`
- `%t` is your target's name.

## Settings and the minimap button

Type `/emo`, left-click the chicken on your minimap, or (retail) use the AddOns puzzle piece by the minimap.

- **Options:** show or lock the bar, stack it vertically, no repeats, minimap button, bar size, cheeky line chance.
- **Moods:** click a mood's icon to edit it. Tick or untick its button on the bar, edit its emotes (slash words, spaces or commas, no slash needed) and its cheeky lines (one per line). **Try it** fires one at your target, **Reset this mood** puts its lists back how they came.
- Reset bar position.

Drag the bar by the little yellow handle on its left. `/emo lock` hides the handle. Right-click the minimap button to show or hide the bar. Esc closes the settings window.

The chicken is a proper **LibDBIcon** button (a LibDataBroker launcher), so minimap button bags and managers can scoop it up, and LDB displays like Titan Panel or ChocolateBar get a launcher too. It stays where you left it, same clicks, same show/hide setting. The libraries ship in the addon's `Libs` folder, nothing extra to install.

## Keybinds

Options > Key Bindings > AddOns > Emote Roulette has a binding for every mood ("Random Rude emote" and friends). They work even if you've hidden that mood's button. Prefer macros? `/click EmoteRouletteButton_rude` does the same (swap in any mood: thanks, rude, respect, hello, cheer, flirt, silly, sorry).

## Slash commands

- `/emo` (or `/emoteroulette`) opens the settings window. `/emo help` lists the commands.
- `/emo thanks` / `rude` / `respect` / `hello` / `cheer` / `flirt` / `silly` / `sorry` fires one. Short versions work too: `/emo ty`, `/emo r`, `/emo hi`, `/emo soz`.
- `/emo bar` shows or hides the bar, `/emo lock` locks it, `/emo reset` puts it back, `/emo minimap` toggles the minimap button.

## How it plays nice with the game

Blizzard gets twitchy about addons emoting and chatting on their own, so this one never does:

- The bar buttons and keybinds are secure macro buttons. A click runs a line like `/bow` exactly as if you'd typed it, which the game always allows, combat included.
- The macro starts with `/stopmacro [nohelp]`, so the game itself checks your target is friendly.
- Secure buttons are frozen in combat, so out of combat each button gets dealt a shuffled deck of 12 picks, and a tiny secure snippet flips to the next one each click. Randomness keeps going mid fight. Edits you make in combat land when the fight ends.
- `/emo <mood>` and **Try it** fire straight from your key press or click.
- No combat log, no timers, nothing sent without you pressing something.
- Uses `C_ChatInfo.PerformEmote` where it exists (DoEmote is deprecated in 12.0).

## Version

1.1.0: the minimap button moved to LibDBIcon. 1.0.0 was tested outside the game only (a Lua stub harness that checks the rolling, macros, no-repeat, friendly target checks, combat deck and settings), so it hasn't met a real gnome yet. If something misbehaves in game, tell me what you clicked and what chat said.

## Esky check

If Esky itself isn't loaded, this addon answers the hidden "who's running Esky?" check from your guild or group: it whispers the asker, as a hidden addon message, which of these addons you have on and their versions. Nothing shows in chat, and it never speaks first. `/eskyshare off` stops it answering, `/eskyshare on` turns it back on.
