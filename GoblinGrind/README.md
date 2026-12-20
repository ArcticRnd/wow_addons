# Goblin Grind

Your inner goblin, now with a spreadsheet. Goblin Grind reads your professions, prices every recipe with **Auctionator's** auction data, and tells you two things:

- **Money makers:** what sells for more than the mats cost, sorted by profit per craft.
- **Cheapest skill-ups:** what each skill point actually costs you, so you level without setting your gold on fire.

Built for **WoW Forever** first, and it loads on retail too. `GoblinGrind_Forever.toc` is for Forever (Interface 16001), `GoblinGrind.toc` is for retail (12.1.7 / 12.2.0). The game picks the right one by itself.

## You'll need

- **Auctionator** (strongly recommended). Goblin Grind reads its price database through Auctionator's public API. Do a scan at the auction house every so often so the numbers are fresh. No Auctionator but you've got **TradeSkillMaster**? It'll use TSM's minimum buyout instead.
- With neither, it limps along on vendor prices. Like a peasant.

## Install

1. Close WoW (or be ready to `/reload`).
2. Unzip so you end up with `Interface\AddOns\GoblinGrind\GoblinGrind.toc` (the folder name must match exactly). On WoW Forever that's the Forever client's own `Interface\AddOns` folder.
3. Tick **Goblin Grind** in the AddOns list on the character screen.

## Use

1. Scan the AH with Auctionator.
2. Open a profession window. The advisor pops up beside it (switch that off in settings if you'd rather call it yourself).
3. Pick **Money makers** or **Skill-ups** (cheapest skill-ups first).

It refreshes itself after you log in (once Auctionator and the item cache have woken up), whenever Auctionator finishes a scan, and as item info trickles in from the server. Hit **Refresh** any time to re-read the open profession and reprice everything.

**What you can make:** the **Can make** column counts your mats. Green is how many you can make from your bags right now, and a blue **+N** is how many more once you raid the bank. Hover a recipe to see each mat as bags / bank. Bags are counted live. The game only lets addons see your bank while it's open, so open it once (and it recounts every visit). Until then the bank counts as empty. Sort by the column to see what you can crank out today.

**Fresh prices without a full scan:** hit **AH list** (or `/grind pricelist`). It makes an Auctionator shopping list called "Goblin Grind: <profession>" with every reagent and product of that profession. At the AH, search that list on Auctionator's Shopping tab and every price Goblin Grind uses gets refreshed in one go. Vendor stuff like thread is left out, because nobody sells that on the AH (well, nobody sane). Making it again replaces the old one, so it picks up new recipes.

**Sorting:** click any column header to sort by it, click again to flip it (the little ^ or v shows which way). The **Money makers** and **Skill-ups** buttons put the sort back to normal for that view.

Each profession you open is remembered for that character, so `/grind` shows the list any time, even at the AH. Click the profession button to flip between them (right click goes backwards).

**The columns:**

| Column | Means |
|---|---|
| Recipe | Coloured like your profession window (orange, yellow, green) |
| Can make | From your bags (green), plus more with the bank (blue +N) |
| Mats cost | Cheapest of AH or vendor for each reagent. A red `?` means something has no price |
| Sells for | AH price after the 5% cut, or the vendor price if that's better |
| Profit | Sells for minus mats cost, per craft |
| Skill | Rough chance of a skill point: orange 100%, yellow ~75%, green ~25% |
| Per point | Mats cost minus vendor value, divided by the skill chance. "free" means it pays you to level |

**In the list:**
- Hover a recipe for the full breakdown: each reagent, where it's cheapest, AH vs vendor value, how stale the price is.
- **Click** jumps your profession window to it.
- **Shift-click** links it in chat.
- **Right-click** makes an Auctionator shopping list of the AH mats (hold **Ctrl** for 5 crafts, **Alt** for 20). Then search that list at the AH. Goblin Grind never buys anything for you.

**Settings** (`/grind config`, right click the minimap button, or the Settings button): auto open, AH cut, whether skill-ups count AH value (off by default, because nobody buys 40 Brown Linen Vests), hide unpriced or losing recipes, only what you can make now, TSM fallback, minimap button, and the yellow/green skill-up chances.

**Slash commands:** `/grind` (or `/goblin`), `/grind profit` and `/grind skill` (top 5 in chat), `/grind config`, `/grind refresh`, `/grind pricelist`, `/grind forget`, `/grind minimap`, `/grind reset`, `/grind status`, `/grind debug`.

## How it works (and what it won't do)

- The game only lets addons read a profession while its window is open, so recipes are read then and cached. Prices are worked out live every time you look, so a fresh Auctionator scan updates the list straight away.
- Vendor reagents (thread, vials, flux, spices) are learnt every time you open any merchant. Thread is pre-loaded so tailors aren't left guessing on day one.
- Skill-up chances are averages from the recipe colour. The game doesn't hand addons the exact yellow/green/grey thresholds, so it can't plan a full 1 to 300 route. It ranks what's best **right now**; as recipes change colour, the list updates.
- No combat log, no auto-buying, no auto-crafting. Nothing that'll get you or the addon told off.

## Things to know

- **Minimap button (new in 1.3.0):** it's now a proper **LibDBIcon** button (a LibDataBroker launcher), so it behaves like everyone else's: minimap button bags and managers can scoop it up, and LDB displays like Titan Panel or ChocolateBar get a launcher too. It stays exactly where you left it, same clicks, same show/hide setting. The libraries ship inside the addon's `Libs` folder, nothing extra to install, and if another addon brings a newer copy the game quietly uses the newest one.
- Classic-style profession windows hide recipes under collapsed headers or the "Have materials" filter. Open the headers and clear filters so it can see everything.
- Enchants and other "service" recipes have nothing to sell, so they only show under skill-ups.
- Random-yield recipes use the average yield.
- WoW Forever's beta has a known bug where saved settings sometimes reset on reload. If your cached professions vanish, just open the profession windows again.
- Already using **SkillUp Forever**? It does exact-threshold levelling routes. Goblin Grind is the profit-first sidekick; they get along fine because Goblin Grind is its own window and doesn't touch the Professions frame.
- Something odd? `/grind status` dumps what it can see into chat.

## Esky check

If Esky itself isn't loaded, this addon answers the hidden "who's running Esky?" check from your guild or group: it whispers the asker, as a hidden addon message, which of these addons you have on and their versions. Nothing shows in chat, and it never speaks first. `/eskyshare off` stops it answering, `/eskyshare on` turns it back on.
