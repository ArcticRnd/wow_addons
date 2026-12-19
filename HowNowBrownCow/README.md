# How Now Brown Cow

A Tauren runs past. You `/moo` at them. You didn't even have to lift a hoof.

Works on retail (Midnight) and WoW Forever: the folder ships `HowNowBrownCow.toc` (interface 120107 / 120200) and `HowNowBrownCow_Forever.toc` (16001), and each client picks its own.

## What it does

Every second it peeks at nameplates, your target and your mouseover. Any player whose race is Tauren (and Highmountain Tauren, because moose are just cows with ambition) who's within about 28 yards gets a `/moo` aimed squarely at them.

It keeps its manners:

- **Not in town.** Nothing while you're resting (cities and inns) or in a sanctuary like Dalaran or Shattrath.
- **Not in instances.** No dungeons, raids, battlegrounds or arenas.
- **Not in combat**, not while dead, not on a flight path, not while chat is locked.
- **Same cow cooldown:** each Tauren gets mooed at most once every 10 minutes.
- **Global gap:** at most one moo every 30 seconds, however many cows are grazing nearby.
- **Own faction only** by default. The other faction does see emotes, but mooing at a hostile cow in War Mode is how you end up as a corpse with a story. Turn it on with `/cow enemies` if you like living dangerously.

## Moo back

Playing a Tauren (or a Highmountain Tauren, if they count as cows for you)? When someone `/moo`s at you, you moo straight back about a second later. Manners matter.

- **Works in town too.** It's a reply, and ignoring a moo is just rude. Still nothing in combat, in instances or while you're dead.
- **One reply per player per cooldown** (the same 10 minutes as above). If you mooed at them first, their moo back doesn't get another one, so two people running this addon can't moo at each other forever.
- It aims at the player if it can see them (nameplate, target, mouseover), otherwise at their name, which works as long as they're close.
- The game only tells addons "Bob moos at you." as chat text, so this works on English clients only.
- `/cow back` switches it off and on. Test mode prints "would /moo back at Bob" instead.

**Turn on friendly nameplates** (Shift+V, or Options > Nameplates) or it can only spot cows you target or mouse over.

## Slash commands

`/moo` is the game's own emote, so the addon lives at `/cow` (or `/hownow`).

| Command | What it does |
| --- | --- |
| `/cow` | Toggle auto moo on or off |
| `/cow on` / `/cow off` | Exactly what it says |
| `/cow test` | Test mode: prints "would /moo at Bob" in your chat instead of mooing. Same rules otherwise. |
| `/cow cd <minutes>` | How long before the same cow gets mooed again (default 10) |
| `/cow gap <seconds>` | Shortest gap between any two moos (default 30, minimum 2) |
| `/cow back` | Moo back when someone moos at you, if you're a Tauren (default on) |
| `/cow enemies` | Also moo at the other faction's cows |
| `/cow highmountain` | Whether Highmountain Tauren count (default yes) |
| `/cow chatty` | A chat line every time it moos |
| `/cow debug` | Explains why each cow it saw got skipped |
| `/cow status` | Current settings, and whether now is moo o'clock |
| `/cow reset` | Forget who's been mooed this session |
| `/cow unblock` | Retry automatic moos after the game blocked them (see below) |

## If the game says no

Automatic moos use the same trick as BuffTap and Buff Thanks: the emote is fired from a short timer, outdoors, out of combat, at the live unit. If a client ever answers with the "blocked from an action only available to the Blizzard UI" popup, the addon notices, switches automatic moos off on that client and moves to plan B:

- You get a "cow spotted: Bob" line in chat.
- Bind **Key Bindings > AddOns > How Now Brown Cow > Moo at the last cow spotted** and press it to moo. (Or put `/click HowNowBrownCowButton` in a macro.) Key presses are always allowed.

`/cow unblock` gives automatic mooing another go.

## Notes

- No minimap button. It's a cow detector, not a lifestyle.
- No combat log anywhere, and anything Midnight marks as secret is skipped rather than guessed at.
- Saved settings: `HowNowBrownCowDB`. Who's been mooed is only remembered until you log out.
- Also ships inside [Esky](../Esky/) as a module.

Tested in a Lua stub harness only, not in game yet. If a cow goes unmooed, `/cow debug` will tell you why.

## Esky check

If Esky itself isn't loaded, this addon answers the hidden "who's running Esky?" check from your guild or group: it whispers the asker, as a hidden addon message, which of these addons you have on and their versions. Nothing shows in chat, and it never speaks first. `/eskyshare off` stops it answering, `/eskyshare on` turns it back on.
