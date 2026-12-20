# Buff Thanks

Some random priest just slapped Fortitude on you while you were running past? Manners matter. Buff Thanks notices when a player **outside your party or raid** buffs you and thanks them for you, so you can keep looking busy and important.

Version 1.3.1. Works on retail (Midnight, 12.x) and WoW Forever from the same folder.

## Install

1. Unzip so you end up with `Interface/AddOns/BuffThanks/` containing the `.toc`, `.lua` files and this readme.
2. Retail loads `BuffThanks.toc`, WoW Forever loads `BuffThanks_Forever.toc`. You don't need to do anything, the game picks the right one.
3. `/reload` or log in, then type `/bth`.

## What it does

- Watches your own buffs. When a new one turns up from another player who isn't in your group, it works out who cast it and thanks them.
- **Default thanks:** `/thank <name>`, which does the THANK emote at them ("You thank Bob.").
- **Custom message per buff:** give Arcane Intellect a whisper, Power Infusion a `/kiss`, and Soulstone a `/bow`. Anything you don't customise uses the default.
- **Throttle:** the same person won't get thanked again for 5 minutes (change it in the window), so a paladin rebuffing the whole city doesn't trigger a thank-a-thon.
- **Batching:** if someone gives you two buffs at once (Fort plus Shadow Protection, say) they get one thank you, not two. A buff with its own custom message wins.
- **Waits for combat to end** before popping up (secure buttons can't be touched mid fight anyway).

## How the thanking actually happens

Blizzard is fussy about what addons may do by themselves, so there are two routes:

- **The Thank button (always works).** A popup slides in with a **Thank** button. It's a secure macro button, so clicking it runs `/thank Bob` exactly as if you'd typed it. The game never blocks that. Ignore the popup and it wanders off after 30 seconds.
- **Bind a key for one-tap thanks:** Esc > Options > Key Bindings > AddOns > Buff Thanks > "Thank the newest buffer". It thanks whoever's in the newest popup. A macro with `/click BuffThanksKeyButton` does the same.
- **Automatic emotes (opt in).** BuffTap on WoW Forever thanks people with no click at all, by calling the emote function itself while you're outdoors, solo and out of combat. Buff Thanks can do the same in "Emote automatically" mode, emote messages only (whispers and /say always use the button). If your client blocks it, you'll see Blizzard's popup once, then the addon switches automatic emotes off on that client for good and uses the Thank button instead. `/bth unblock` lets it try again after a patch.

## Three moods

Pick one in the window, or shift + right click the minimap button to cycle:

- **Pop up a Thank button:** the popup described above.
- **Emote automatically (outdoors, solo)** (default): no click needed, where the game allows it. Falls back to the popup in instances, in combat, for whispers and /say, and on clients that block it.
- **Just tell me in chat:** prints who buffed you and leaves the manners to you.

## Writing messages

| You type | What happens |
|---|---|
| `/thank <name>` | The THANK emote aimed at the caster. Any emote works: `/bow <name>`, `/cheer <name>`, `/kiss <name>`... |
| `/thank` | The emote with no target |
| `/w Cheers for the <spell>!` | Whispers the caster. Whispers always go to the caster, so no need to type their name. |
| `/e tips their hat to <name>` | Custom emote ("Myst tips their hat to Bob") |
| `/s Ta <name>!` | Says it out loud |
| `Legend, ta for the <spell>` | No slash? It gets whispered to the caster. |

`<name>` is swapped for the caster's name and `<spell>` for the buff's name.

## The window

Open with `/bth`, the minimap button, the AddOn compartment (retail), or Esc > Options > AddOns > Buff Thanks.

- **Left side:** on/off, the three moods, thank group members too, chat notes, popup sound, minimap button, how long before you'll thank the same person again, how long the popup sticks around.
- **Right side:** the default message, then one row per buff. Buffs strangers have given you show up here automatically, or type a spell name or ID into the box and hit Add. Leave a row's message empty to use the default. Tick **Skip** to never thank anyone for that buff. The X forgets it.
- **Bottom:** **Test** pretends your target (or "Testy McBuffface") just buffed you and shows what would be sent, without actually sending anything. **Forget who I've thanked** resets the throttle. **Reset popup position** brings the popups back to the top of the screen (drag a popup to move them).

## Slash commands

- `/bth` opens the window
- `/bth status` shows the mode and anything that would stop an automatic thank (instance, combat, blocked...)
- `/bth debug` turns on chatter about every buff it sees, who it thinks cast it, and why it did or didn't thank them
- `/bth test` runs a pretend buff
- `/bth toggle` turns it on or off
- `/bth mode` cycles the three moods
- `/bth unblock` lets automatic emotes try again if the game blocked them before
- `/bth minimap` shows or hides the minimap button
- `/bth reset` forgets who you've already thanked

## Things to know

- **Minimap button (new in 1.3.0):** it's now a proper **LibDBIcon** button (a LibDataBroker launcher), so it behaves like everyone else's: minimap button bags and managers can scoop it up, and LDB displays like Titan Panel or ChocolateBar get a launcher too. It stays exactly where you left it, same clicks, same show/hide setting. The libraries ship inside the addon's `Libs` folder, nothing extra to install, and if another addon brings a newer copy the game quietly uses the newest one.
- **The addon has to know who the caster is.** Ideally the buff says so (when the caster is your target, mouseover, focus or has a nameplate). If not, the addon asks the game for the caster's ID and keeps an eye out for them for 10 seconds: mouse over them, target them, or have friendly nameplates on (Shift + V) and it'll spot them. Automatic emotes need that live sighting, so the emote lands on the right person. If they never turn up, you get the popup with their name instead.
- **No combat log:** WoW Forever runs on Midnight-era rules, where an addon merely registering the combat log triggers Blizzard's blocked popup. That's what 1.0.0 tripped over. Buff Thanks only reads your buffs, so the nameplate advice above applies everywhere.
- **Midnight secret values:** in combat Blizzard can hide buff details from addons. Anything the addon can't read gets quietly skipped, so a buff landing mid fight might not get a thank you.
- **Chat lockdown:** during a Mythic+ run, a PvP match or a boss encounter, Midnight stops addons sending chat. Automatic emotes wait it out; the Thank button runs as if you typed it.
- **Held popups:** popups held back during combat show up when it ends, unless the fight took over 5 minutes, because "thanks for that buff ten minutes ago" is just weird.
- **Buffs you already had when you logged in or zoned** don't count, so you won't thank a whole raid for buffs you got yesterday.
- **Your own group** doesn't get thanked unless you tick that option. They're contractually obliged to buff you anyway.

## Esky check

If Esky itself isn't loaded, this addon answers the hidden "who's running Esky?" check from your guild or group: it whispers the asker, as a hidden addon message, which of these addons you have on and their versions. Nothing shows in chat, and it never speaks first. `/eskyshare off` stops it answering, `/eskyshare on` turns it back on.
