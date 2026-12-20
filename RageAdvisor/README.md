# Rage Advisor

A warrior's tiny, bossy backseat driver. It watches your target, your stance and your rage, and puts a big glowing icon on screen (plus a pulse on the matching action bar button) telling you what to smash right now.

Built for **WoW Forever** first, and it loads on retail too. `RageAdvisor_Forever.toc` is for Forever (Interface 16001), `RageAdvisor.toc` is for retail (12.1.7 / 12.2.0). The game picks the right one by itself.

## What it suggests (highest priority first)

| Suggestion | When |
|---|---|
| **Interrupt** (Pummel / Shield Bash) | Your target starts an interruptible cast |
| **Execute** | Target under 20% health (or Sudden Death on retail) |
| **Overpower** | Your target just dodged (the 5 second window) |
| **Revenge** | You just blocked, dodged or parried |
| **Victory Rush** | You just got a killing blow that counts |
| **Battle Shout** | You're fighting without it. Shameful. |
| **Rage dump** (Heroic Strike / Cleave) | You're sitting on more rage than the slider says, and nothing is queued yet |

Each one can be switched off in the settings window. Spells you haven't learnt yet are quietly skipped, so a level 10 warrior won't be nagged about Execute.

**Reading the icon:**
- Gold glow: press it now.
- Blue tint: it's up, but you're short on rage.
- Grey with a little stance badge: it's up, but you're in the wrong stance (Forever only, retail doesn't care about stances). The hint says which stance.
- Two small icons beside the big one show what's next in line.

## Install

1. Close WoW (or be ready to `/reload`).
2. Unzip so you end up with `Interface\AddOns\RageAdvisor\RageAdvisor.toc` (the folder name must match exactly). On WoW Forever that's the Forever client's own `Interface\AddOns` folder.
3. Tick **Rage Advisor** in the AddOns list on the character screen.

## Use

- **Settings window:** `/ra`, left click the minimap button, or the AddOn compartment on retail. Movable, Esc closes it.
  - Left: on/off, icon, next icons, text, action bar glow, sound, stance hints, hide out of combat, lock icon, minimap button, icon size, rage dump threshold.
  - Right: tick or untick each suggestion.
  - Bottom: **Test mode** (cycles fake suggestions so you can place the icon), **Reset icon position**, **Print status**.
- **Moving the icon:** it starts unlocked with a faint gold box. Drag it, then tick *Lock icon position* (or `/ra lock`).
- **Minimap button:** left click settings, right click on/off, drag to move.
- Slash commands: `/ra test`, `/ra toggle`, `/ra lock`, `/ra reset`, `/ra minimap`, `/ra status`, `/ra debug`, `/ra help`.

## How it works (and why it won't get you yelled at)

- **No combat log.** Listening to `COMBAT_LOG_EVENT_UNFILTERED` gets addons blocked on Midnight-era clients, Forever included (Buff Thanks learnt that the hard way). Rage Advisor never touches it.
- Instead it asks the game the same thing your action bar asks: *is this spell usable right now?* On Forever, Overpower, Revenge and Execute only become usable when their trigger has happened, so that's the signal. On retail it waits for Blizzard's own spell alert glow for Overpower and Revenge.
- Interrupts use the target's cast start/stop events. It doesn't need to read the cast, just know one started.
- **Secret values:** the game can hide rage, target health and cooldowns from addons in combat. When it does, the advisor skips that check rather than guessing. That mostly means the rage dump suggestion goes quiet in combat on clients that hide rage. Cooldowns it can't read are tracked from your own casts instead.
- The action bar glow is its own little frame laid over the button. It never modifies Blizzard's buttons, so no taint. Works with Blizzard bars, Bartender4 and Dominos.

## Things to know

- **Minimap button (new in 1.1.0):** it's now a proper **LibDBIcon** button (a LibDataBroker launcher), so it behaves like everyone else's: minimap button bags and managers can scoop it up, and LDB displays like Titan Panel or ChocolateBar get a launcher too. It stays exactly where you left it, same clicks, same show/hide setting. The libraries ship inside the addon's `Libs` folder, nothing extra to install, and if another addon brings a newer copy the game quietly uses the newest one.
- Not a warrior? It says so once and sits there looking pretty.
- If an ability is greyed out in the wrong stance (normal on Forever), the advisor can only spot the "swap stance" case when it has other evidence, such as being able to read target health for Execute or seeing the target start a cast for Pummel.
- If anything odd happens, `/ra status` dumps what it can see into chat, which makes a bug report very easy.

## Esky check

If Esky itself isn't loaded, this addon answers the hidden "who's running Esky?" check from your guild or group: it whispers the asker, as a hidden addon message, which of these addons you have on and their versions. Nothing shows in chat, and it never speaks first. `/eskyshare off` stops it answering, `/eskyshare on` turns it back on.
