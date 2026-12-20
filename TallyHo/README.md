# Tally Ho

For when you need 14 Swoop feathers and the Swoops have other ideas. Put the mobs you're farming on a hunting list, switch Hunt on, and Tally Ho keeps score: a tiny red X wherever one died, what they dropped and how often, the fastest lap of all those X's, and a key that targets the next one.

Works on retail (Midnight) and WoW Forever: the folder ships `TallyHo.toc` (interface 120107 / 120200) and `TallyHo_Forever.toc` (16001), and each client picks its own. Also rides along inside [Esky](../Esky/) as a module.

## How to use it

1. **Target a mob and hit Add target** (in the window, `/tally add`, or a keybind). Do it for each kind you're after, for example Swoop, Taloned Swoop and Wiry Swoop. Up to 10 on the list. Typing works too: `/tally add Wiry Swoop`.
2. **Hit Hunt.** From now on, every listed mob you kill:
   - leaves a tiny **red X** on the world map and the minimap where it died,
   - gets its **loot tallied** when you loot it: corpses looted, how often each item dropped (%), how many you got in total, and average coin.
3. **Hit Circuit** once you've got X's dotted about. It works out the shortest loop through them on the map you're on and draws it in yellow on the world map, with numbered stops. A **gold star** on the minimap points to your next stop (stuck to the rim when it's out of range) and moves on to the next one when you get there.
4. **Press the target key** to grab the next mob on the list (see below).

Click a mob in the list to see its drop table. Hover an item for its tooltip, shift-click to link it in chat.

## The target key (and why it isn't fully automatic)

The game only lets an addon change your target when you press a key or click a button. No addon can target things all on its own, that's Blizzard's rule and it's not negotiable. So Tally Ho does the next best thing:

- **In range alert:** while Hunt is on, twice a second it looks over every enemy nameplate (plus your target and mouseover) for live, untapped mobs from the list. You get a red "Swoop in range! Press F" line mid-screen and a ding when a new one turns up, and again straight after your target dies if there are more about. It stays quiet while you've got a live enemy targeted. The floating button glows and shows how many are in sight.
  - Turn **enemy nameplates** on (V) or it can't see them coming. It warns you when you switch Hunt on with them off.
  - Nameplates only show out to the game's nameplate range. On WoW Forever that's 20 yards out of the box; `/console nameplateMaxDistance 41` stretches it (out of combat), and that's as far as the alert can see.
- **One key to target:** bind **Key Bindings > AddOns > Tally Ho > Target the next mob on the list**. It runs a secure macro built from your list, top to bottom, the same shape as a hand made one:

  ```
  /cleartarget [noharm][dead]
  /targetexact [noexists] Taloned Swoop
  /cleartarget [dead]
  /targetexact [noexists] Swoop
  /cleartarget [dead]
  ...
  ```

  It never swaps you off a live enemy you're already on, and it rebuilds itself whenever the list changes (out of combat; changes made mid-fight land when combat ends). Use the little up arrow in the list to say which mob it should prefer. `/tally macro` prints what it'll run.
- **Floating Target button:** the same thing for mouse folk. It shows while you're hunting and glows when the alert fires. Shift-drag to move it.
- **Skull marking** (off by default): adds `/tm [exists,nodead] 8` to the key. Heads up, `/tm` is a toggle, so pressing the key again on the same mob takes the skull back off.

Macros top out at 255 characters, so a very long list gets trimmed from the bottom for the key. Six or so typical names fit fine.

## How it spots kills

The combat log is off limits to addons on Midnight era clients (WoW Forever included), so Tally Ho uses three witnesses and makes sure one death only counts once:

1. a listed mob you can see (target, mouseover, nameplate) turns up dead, and wasn't tapped by someone else,
2. the "Swoop dies, you gain 45 experience." line,
3. you loot a corpse of a listed mob it somehow missed.

The X goes where **you** are when it notices, which is near enough to where the mob dropped (you're usually standing on it). Grey mobs give no XP, so for them it relies on seeing them die or on the loot.

Drop % is out of corpses **looted**, not killed, so skipping a corpse doesn't drag the numbers down.

## Window

`/tally`, the minimap button (left click), or the AddOn compartment on retail.

- **Add target / Hunt / Circuit / Rub out X's** along the top.
- The list: tick to hunt (untick parks a mob: no X's, no counting, the key skips it), kills, looted, X's on this map, priority arrow, remove.
- The selected mob's drop table.
- Switches: X's on the world map, X's on the minimap, show the circuit, in range alert, alert sound, skull marking, floating Target button, minimap button.

Minimap button: left click opens the window, right click toggles Hunt, shift click works out a circuit.

## Slash commands

`/tally` or `/tallyho`.

| Command | What it does |
| --- | --- |
| `/tally` | Open or close the window |
| `/tally add [name]` | Add your target (or a typed name) to the list |
| `/tally remove <name>` | Take it off the list (its X's and loot are kept) |
| `/tally hunt` | Hunting on / off (`/tally hunt on`, `/tally hunt off`) |
| `/tally circuit` | Shortest lap of the X's on this map |
| `/tally stop` | Bin the circuit |
| `/tally loot [name]` | Print the drop table in chat |
| `/tally clear` | Rub out the X's (and circuit) on this map |
| `/tally forget [name]` | Bin a mob's X's and loot everywhere; no name bins everything |
| `/tally cluster <yards>` | X's closer than this are one stop on the circuit (default 35) |
| `/tally mark` | Skull marking on the target key on / off |
| `/tally alert` / `/tally sound` | In range alert, and its ding |
| `/tally button` / `/tally minimap` | Floating Target button, minimap button |
| `/tally macro` | Show the macro the target key runs |
| `/tally debug` | What the game's telling it: map, position, map size in yards, minimap X's, nameplates, mobs in sight. Paste this if something looks off. |

## Key bindings

Under **Key Bindings > AddOns > Tally Ho**: Target the next mob on the list, Add my target to the hunting list, Hunt on / off, Open the Tally Ho window.

## Notes

- **The circuit** groups X's within 35 yards into one stop, starts at the stop nearest you, builds a nearest-neighbour loop and then untangles any crossed legs (2-opt). It's not guaranteed perfect, but for the dozen or so spawn spots you'll have it's within a hair of the best lap. It also tells you the length in yards and roughly how long a lap takes at a run.
- X's are kept per map, up to 400 each (oldest drop off). They're shared by all your characters, since mobs spawn in the same spots whoever's hunting them.
- The world map shows the X's for the zone you're looking at. Zoom out to the continent and they hide.
- No X's in instances: the game doesn't hand out your map position in there.
- **Minimap X's need the map's size in yards.** Tally Ho asks the game for it; on clients that won't say, it learns it by itself once you've walked 50 yards or so (diagonally) on that map, and remembers it. `/tally debug` shows which way it got it.

## Changes

- **1.1.1:** its own icon (a cranky drop bear guarding a mud map) in the addon list, AddOn compartment and minimap button.
- **1.1.0:** minimap X's work out distances from the map's size in yards instead of the world position (likely why they never showed on WoW Forever), and learn the size by walking if the game won't say. The in range alert scans every nameplate twice a second instead of only catching the moment one appears, re-alerts when your target dies, and warns when enemy nameplates are off. New `/tally debug`.
- **1.0.0:** first release.
- Saved in `TallyHoDB`.

## Esky check

If Esky itself isn't loaded, this addon answers the hidden "who's running Esky?" check from your guild or group: it whispers the asker, as a hidden addon message, which of these addons you have on and their versions. Nothing shows in chat, and it never speaks first. `/eskyshare off` stops it answering, `/eskyshare on` turns it back on.
