# Guild Nigerian Prince Scam Lotto

Greetings, valued guildmate. I am a Prince of considerable means, and I need only a small sum of gold to unlock a GREAT FORTUNE, which I will share with three lucky winners. Totally legit.

It's a guild lotto run through your mailbox. Guildies mail you gold with **lotto** in the subject, the addon turns the gold into tickets, and when you hit **Draw!** it picks 1st, 2nd and 3rd weighted by tickets and reveals them in guild chat with maximum suspense. Send 4g, get 4 tickets. Simple.

Works on **WoW Forever** (Interface 16001) and retail Midnight (12.1.7, Interface 120107, plus the 12.2.0 PTR). One folder, two .toc files. Standalone, not part of Esky.

## Install

1. Close WoW (or be ready to `/reload`).
2. Unzip so you end up with:
   - Forever: `World of Warcraft\_forever_\Interface\AddOns\GuildNigerianPrinceScamLotto\GuildNigerianPrinceScamLotto_Forever.toc`
   - Retail: `World of Warcraft\_retail_\Interface\AddOns\GuildNigerianPrinceScamLotto\GuildNigerianPrinceScamLotto.toc`
   (Folder name must match the .toc name exactly. Yes, all of it.)
3. Tick **Guild Nigerian Prince Scam Lotto** in the AddOns list.

The lotto lives on the character you install it on (it's saved per character), because that's whose mailbox the gold lands in.

## How a round works

1. **Announce.** Hit **Announce** to post the pitch to guild chat: punters, tickets, the pot and what 1st, 2nd, 3rd and the guild bank get, plus how to enter.
2. **Guildies mail you gold** with a subject containing `lotto` (any case, so `LOTTO pls` counts). 1g per ticket out of the box.
3. **Open your mailbox.** The addon scans the inbox and takes the gold out of every lotto mail, one at a time, and hands out tickets. Taking the gold is how it knows a mail is counted, so nobody gets double tickets, even if you open the mailbox fifty times.
4. **Draw!** Asks you to confirm, then posts "the draw is ON", reveals 3rd, then 2nd, then 1st a few seconds apart, then the guild bank's cut. A new round opens straight away.
5. **Pay the winners.** At a mailbox, hit **Pay** next to a winner. It fills in the Send Mail form (name, subject, a gloating note, the gold). You check it and click Send, and it gets marked paid. Paid them some other way? Hit **Paid** to tick them off by hand.
6. **Guild bank cut.** The window shows how much belongs to the guild bank. Pop it in yourself. The Prince is watching.

## The rules it plays by

- **Whole tickets only.** 5g 50s at 1g a ticket is 5 tickets, and the 50s goes to the guild bank.
- **Guildies only.** Lotto mail from outside the guild is flagged in red and left in your inbox, gold untouched. Click **Allow** (or `/lotto allow Name`) to count it anyway, or **x** to dismiss the flag and return the mail yourself.
- **One prize each.** Once you win a place, all your tickets leave the hat. Big spenders get better odds, not a clean sweep.
- **Fewer than 3 punters?** The prizes for the empty places go to the guild bank.
- **Prizes round down to whole silver**, and the scraps go to the guild bank.
- **Ticket cap** (off by default): anything over the cap goes to the guild bank, so tell people before you turn it on.
- **Paid by trade?** Type their name (or leave it blank to use your target) and how many tickets in the **Paid by trade** box. Take the gold first, the addon doesn't check your bags.
- **Removing someone** (the **x** on their row) takes them out of the round but doesn't refund anything. It tells you how much to mail back.

## Prize split

Out of the box: **1st 50%, 2nd 20%, 3rd 10%, guild bank 20%** of the ticket pot. Change them in settings. They have to add up to 100 or less, and anything left over also goes to the guild bank. The odd change and cap overflow go to the guild bank on top of its percentage.

## Settings

Right-click the minimap coin, hit **Settings** in the window, or `/lotto settings`.

- Gold per ticket (changing it only affects tickets bought after)
- 1st, 2nd, 3rd and guild bank %
- Max tickets each (0 = no cap)
- Seconds between reveals (default 4)
- Subject must contain (default `lotto`)
- **Post to guild chat.** Untick it for test mode: announcements and draws only print in your own chat window, so you can rehearse without the guild seeing.
- Guildies only, take the gold automatically, show minimap button

## History

Every draw is saved (last 25): when, the price, the split, every entry and their tickets, the pot, the winners, how many tickets were in the hat for each pick, what each got, whether they've been paid, and the guild bank cut. Hit **History** or `/lotto history`. Handy for when someone yells "RIGGED" in guild chat.

## Slash commands

`/lotto` (or `/gnpsl`) opens the window.

| Command | Does |
| --- | --- |
| `/lotto announce` | Post the current pot and how to enter to guild chat |
| `/lotto draw` | Draw the winners (asks first) |
| `/lotto status` | Print the round to your own chat |
| `/lotto add Name 3` | Give someone 3 tickets they paid for by trade |
| `/lotto remove Name` | Take someone out of the round |
| `/lotto allow Name` | Count a non-guildie's lotto mail |
| `/lotto scan` | Rescan the open mailbox |
| `/lotto price 2` | 2g per ticket (0.5 works too) |
| `/lotto split 50 20 10 20` | 1st, 2nd, 3rd, guild bank % |
| `/lotto cap 10` | Max 10 tickets each (0 = off) |
| `/lotto test` | Flip between guild chat and test mode |
| `/lotto settings`, `/lotto history` | Open those windows |
| `/lotto minimap` | Show or hide the minimap button |

## Minimap button

A gold coin, via LibDataBroker + LibDBIcon, so minimap button bags and Titan Panel style bars pick it up. Left click opens the lotto, right click opens settings, drag to move. The tooltip shows the pot and any unpaid winners. On retail it's in the AddOns puzzle piece too.

## Good to know

- The addon never sends mail by itself. Payouts are filled in for you, and you click Send. That keeps it on the right side of the game's rules (and your conscience).
- If a mail's gold can't be taken after 3 tries (a busy mail server, say), it tells you so you can take it by hand and `/lotto add` them.
- Postal or another mail addon grabbing the gold first is fine: the ticket still gets counted when the gold lands.
- Guild chat is the default for posts. Check your guild is cool with it before you start fleecing them. Lovingly.

## Version

1.0.0: first release. The Prince has arrived.
