-- Guild Nigerian Prince Scam Lotto: core
-- Tickets, the prize pool, the draw, guild chat posts, history and slash commands.
-- Works on retail (Midnight) and WoW Forever.

local ADDON, ns = ...

ns.GOLD = "|cffffd100"
ns.ICON = "Interface\\Icons\\INV_Misc_Coin_02"
ns.TITLE = "Guild Nigerian Prince Scam Lotto"

local GOLD = ns.GOLD
local HISTORY_KEEP = 25
local PLACES = { "1st", "2nd", "3rd" }
ns.PLACES = PLACES

ns.defaults = {
    price = 10000,          -- copper per ticket (1g)
    pct1 = 50,              -- % of the ticket pool for 1st
    pct2 = 20,
    pct3 = 10,
    pctGuild = 20,          -- % for the guild bank (plus any leftover)
    cap = 0,                -- max tickets per person, 0 = no cap
    keyword = "lotto",      -- subject must contain this, any case
    guildOnly = true,       -- only count mail from guild members
    autoTake = true,        -- take the gold from lotto mail when the mailbox opens
    toGuild = true,         -- false = print posts to your own chat only (test mode)
    revealDelay = 4,        -- seconds between 3rd, 2nd and 1st
    showMinimap = true,
}

-------------------------------------------------------------------------------
-- Helpers
-------------------------------------------------------------------------------

function ns.Say(msg)
    DEFAULT_CHAT_FRAME:AddMessage(GOLD .. "[Lotto]|r " .. msg)
end
local Say = ns.Say

-- Plain text money (chat messages can't show coin icons): 12g 50s 3c
function ns.Money(copper)
    copper = math.floor(copper or 0)
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    local c = copper % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = g .. "g" end
    if s > 0 then parts[#parts + 1] = s .. "s" end
    if c > 0 or #parts == 0 then parts[#parts + 1] = c .. "c" end
    return table.concat(parts, " ")
end
local Money = ns.Money

local function MyRealm()
    local r = GetNormalizedRealmName and GetNormalizedRealmName()
    if not r or r == "" then r = (GetRealmName and GetRealmName() or ""):gsub("[%s%-]", "") end
    return r
end

-- "Bob-MyRealm" and "Bob" are the same punter; "Bob-OtherRealm" stays as is.
function ns.ShortName(name)
    if not name or name == "" then return nil end
    name = name:gsub("^%s+", ""):gsub("%s+$", "")
    local base, realm = name:match("^([^%-]+)%-(.+)$")
    if base and realm == MyRealm() then return base end
    return name
end

-- Proper case for names typed by hand: "bOB" -> "Bob" (keeps any realm part).
function ns.NiceName(name)
    name = ns.ShortName(name)
    if not name then return nil end
    local base, realm = name:match("^([^%-]+)%-(.+)$")
    base = base or name
    -- names can start with an accented letter, so only touch plain ASCII
    if base:match("^[%a]") then base = base:sub(1, 1):upper() .. base:sub(2):lower() end
    return realm and (base .. "-" .. realm) or base
end

function ns.Post(msg)
    local db = ns.db
    if db.toGuild and IsInGuild and IsInGuild() then
        local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
        send(msg, "GUILD")
    else
        Say("|cff9d9d9d(test mode, only you see this)|r " .. msg)
    end
end

-------------------------------------------------------------------------------
-- Guild roster (for the guildies only rule)
-------------------------------------------------------------------------------

local guildies, rosterLoaded = {}, false

function ns.RequestRoster()
    if not (IsInGuild and IsInGuild()) then return end
    if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster()
    elseif GuildRoster then GuildRoster() end
end

function ns.RebuildRoster()
    local n = GetNumGuildMembers and GetNumGuildMembers() or 0
    if n == 0 then return end
    wipe(guildies)
    for i = 1, n do
        local name = GetGuildRosterInfo(i)
        local short = ns.ShortName(name)
        if short then guildies[short:lower()] = true end
    end
    rosterLoaded = true
end

function ns.RosterReady()
    return rosterLoaded or not (IsInGuild and IsInGuild())
end

function ns.IsGuildie(name)
    name = ns.ShortName(name)
    return name and guildies[name:lower()] or false
end

-------------------------------------------------------------------------------
-- The round: entries and pool maths
-------------------------------------------------------------------------------

local function NewRound()
    return { entries = {}, extraGuild = 0, started = time(), log = {} }
end

function ns.Round() return ns.db.round end

-- Sorted list of { name, tickets, copper, mails } by tickets, most first
function ns.EntryList()
    local list = {}
    for name, e in pairs(ns.db.round.entries) do
        if e.tickets > 0 then
            list[#list + 1] = { name = name, tickets = e.tickets, copper = e.copper, mails = e.mails or 0 }
        end
    end
    table.sort(list, function(a, b)
        if a.tickets ~= b.tickets then return a.tickets > b.tickets end
        return a.name < b.name
    end)
    return list
end

function ns.Totals()
    local punters, tickets, pool = 0, 0, 0
    for _, e in pairs(ns.db.round.entries) do
        if e.tickets > 0 then
            punters = punters + 1
            tickets = tickets + e.tickets
            pool = pool + e.copper
        end
    end
    return punters, tickets, pool
end

-- Split a pool into prizes. Pure maths so it can be tested.
-- Returns { [1]=c, [2]=c, [3]=c }, guildCopper. Prizes round down to whole silver;
-- the guild bank gets its own % plus every scrap left over (and the odd change).
function ns.SplitPool(pool, pcts, extraGuild, places)
    places = places or 3
    local prizes = {}
    local paid = 0
    for i = 1, 3 do
        local p = 0
        if i <= places then
            p = math.floor(pool * (pcts[i] or 0) / 100 / 100) * 100
        end
        prizes[i] = p
        paid = paid + p
    end
    return prizes, pool - paid + (extraGuild or 0)
end

function ns.Pcts()
    local db = ns.db
    return { db.pct1, db.pct2, db.pct3 }
end

function ns.CurrentSplit()
    local punters, _, pool = ns.Totals()
    return ns.SplitPool(pool, ns.Pcts(), ns.db.round.extraGuild, math.min(3, punters))
end

local function Log(text)
    local log = ns.db.round.log
    log[#log + 1] = date("%d/%m %H:%M") .. " " .. text
    while #log > 200 do table.remove(log, 1) end
end
ns.Log = Log

-- Give someone tickets for some copper. Whole tickets only; the change
-- (and anything over the ticket cap) goes to the guild bank.
-- Returns tickets added, copper sent to the guild.
function ns.Credit(name, copper, source)
    local db = ns.db
    name = ns.ShortName(name)
    if not name or not copper or copper <= 0 then return 0, 0 end

    local price = math.max(1, db.price)
    local tickets = math.floor(copper / price)
    local spare = copper - tickets * price

    local e = db.round.entries[name]
    if not e then
        e = { tickets = 0, copper = 0, mails = 0 }
        db.round.entries[name] = e
    end

    local over = 0
    if db.cap and db.cap > 0 and e.tickets + tickets > db.cap then
        over = e.tickets + tickets - db.cap
        tickets = tickets - over
        spare = spare + over * price
    end

    e.tickets = e.tickets + tickets
    e.copper = e.copper + tickets * price
    if source == "mail" then e.mails = (e.mails or 0) + 1 end
    db.round.extraGuild = db.round.extraGuild + spare

    Log(string.format("%s: %s from %s = %d ticket%s%s", source or "?", Money(copper), name, tickets,
        tickets == 1 and "" or "s", spare > 0 and (", " .. Money(spare) .. " to guild") or ""))

    local msg = string.format("%s%s|r sent %s: %s%d ticket%s|r (now %d).", GOLD, name, Money(copper),
        "|cff20ff20", tickets, tickets == 1 and "" or "s", e.tickets)
    if over > 0 then msg = msg .. " Hit the cap, " .. over .. " ticket(s) worth goes to the guild bank." end
    if spare > 0 and over == 0 then msg = msg .. " Odd change " .. Money(spare) .. " goes to the guild bank." end
    Say(msg)

    if ns.RefreshUI then ns.RefreshUI() end
    return tickets, spare
end

function ns.ManualAdd(name, tickets)
    name = ns.NiceName(name)
    tickets = tonumber(tickets)
    if not name or not tickets or tickets < 1 then
        Say("usage: /lotto add Name 3  (3 tickets, paid by trade)")
        return
    end
    tickets = math.floor(tickets)
    ns.Credit(name, tickets * ns.db.price, "trade")
end

function ns.RemoveEntry(name)
    local key = ns.ShortName(name)
    local entries = ns.db.round.entries
    if key and not entries[key] then
        for k in pairs(entries) do if k:lower() == key:lower() then key = k break end end
    end
    local e = key and entries[key]
    if not e then Say("No entry for " .. tostring(name) .. ".") return end
    entries[key] = nil
    Log("removed " .. key .. " (" .. e.tickets .. " tickets, " .. Money(e.copper) .. ")")
    Say(string.format("Removed %s (%d tickets). If you're refunding them, that's %s.", key, e.tickets, Money(e.copper)))
    if ns.RefreshUI then ns.RefreshUI() end
end

-------------------------------------------------------------------------------
-- Flagged mail (lotto mail from non-guildies, left in the inbox)
-------------------------------------------------------------------------------

function ns.Flag(sender, money, subject)
    local key = sender .. "|" .. money .. "|" .. subject
    local f = ns.db.flagged
    if f[key] then return end
    f[key] = { name = sender, money = money, subject = subject, at = time() }
    Say(string.format("|cffff5555%s|r mailed %s with subject \"%s\" but isn't in the guild. Left it in your inbox. " ..
        "/lotto allow %s to count them anyway.", sender, Money(money), subject, sender))
    if ns.RefreshUI then ns.RefreshUI() end
end

function ns.FlagList()
    local list = {}
    for key, f in pairs(ns.db.flagged) do
        list[#list + 1] = { key = key, name = f.name, money = f.money, subject = f.subject, at = f.at }
    end
    table.sort(list, function(a, b) return a.at < b.at end)
    return list
end

function ns.Allow(name)
    name = ns.ShortName(name)
    if not name then Say("usage: /lotto allow Name") return end
    ns.db.allowed[name:lower()] = true
    for key, f in pairs(ns.db.flagged) do
        if f.name:lower() == name:lower() then ns.db.flagged[key] = nil end
    end
    Say(name .. " is allowed in this round, guild or not. Their gold gets taken next time the mailbox scans.")
    if ns.ProcessInbox then ns.ProcessInbox() end
    if ns.RefreshUI then ns.RefreshUI() end
end

function ns.Dismiss(key)
    ns.db.flagged[key] = nil
    if ns.RefreshUI then ns.RefreshUI() end
end

function ns.IsAllowed(name)
    return ns.db.allowed[(ns.ShortName(name) or ""):lower()] or false
end

-------------------------------------------------------------------------------
-- The draw
-------------------------------------------------------------------------------

-- Weighted draw without replacement: each ticket is a chance, and once you
-- win a place every one of your tickets leaves the hat. Pure, testable.
-- entries: list of { name, tickets }. rng(n) returns 1..n.
function ns.WeightedDraw(entries, places, rng)
    rng = rng or math.random
    local pool = {}
    for _, e in ipairs(entries) do
        if e.tickets > 0 then pool[#pool + 1] = { name = e.name, tickets = e.tickets } end
    end
    local winners = {}
    for place = 1, places do
        local total = 0
        for _, e in ipairs(pool) do total = total + e.tickets end
        if total == 0 then break end
        local roll = rng(total)
        local idx
        for i, e in ipairs(pool) do
            roll = roll - e.tickets
            if roll <= 0 then idx = i break end
        end
        local w = table.remove(pool, idx)
        winners[place] = { name = w.name, tickets = w.tickets, roll = total }
    end
    return winners
end

local drawing = false
function ns.IsDrawing() return drawing end

local function Reveal(record)
    local d = math.max(1, ns.db.revealDelay or 4)
    ns.Post(string.format("[Lotto] The draw is ON! %d punters, %d tickets, %s in the pot. The Prince is rolling the dice...",
        record.punters, record.tickets, Money(record.pool)))

    local order = {}
    for i = #record.winners, 1, -1 do order[#order + 1] = i end
    local lines = {
        [3] = "[Lotto] 3rd place: %s with %d ticket%s takes %s. Not bad for a scam!",
        [2] = "[Lotto] 2nd place: %s with %d ticket%s pockets %s. So close!",
        [1] = "[Lotto] 1st place... %s with %d ticket%s WINS %s!!! The Prince thanks you for your business.",
    }
    for step, place in ipairs(order) do
        C_Timer.After(d * step, function()
            local w = record.winners[place]
            ns.Post(string.format(lines[place], w.name, w.tickets, w.tickets == 1 and "" or "s", Money(w.prize)))
        end)
    end
    C_Timer.After(d * (#order + 1), function()
        if record.guild > 0 then
            ns.Post(string.format("[Lotto] The guild bank gets %s. Thanks for playing, valued investors. New round is open now!",
                Money(record.guild)))
        else
            ns.Post("[Lotto] Thanks for playing, valued investors. New round is open now!")
        end
        drawing = false
        if ns.RefreshUI then ns.RefreshUI() end
    end)
end

function ns.Draw()
    if drawing then Say("Hold your horses, a draw is already happening.") return end
    local list = ns.EntryList()
    if #list == 0 then Say("Nobody's bought a ticket. Even the Prince can't draw from an empty hat.") return end

    local punters, tickets, pool = ns.Totals()
    local places = math.min(3, punters)
    local prizes, guild = ns.SplitPool(pool, ns.Pcts(), ns.db.round.extraGuild, places)
    local winners = ns.WeightedDraw(list, places)
    for i, w in ipairs(winners) do w.place = i w.prize = prizes[i] w.paid = false end

    local record = {
        drawn = time(), started = ns.db.round.started, price = ns.db.price,
        pcts = { ns.db.pct1, ns.db.pct2, ns.db.pct3, ns.db.pctGuild },
        punters = punters, tickets = tickets, pool = pool,
        extraGuild = ns.db.round.extraGuild, guild = guild,
        entries = list, winners = winners, log = ns.db.round.log,
    }
    -- Save before the reveal so a /reload or crash mid-drama loses nothing
    table.insert(ns.db.history, 1, record)
    while #ns.db.history > HISTORY_KEEP do table.remove(ns.db.history) end
    ns.db.round = NewRound()
    wipe(ns.db.allowed)

    drawing = true
    Reveal(record)
    if ns.RefreshUI then ns.RefreshUI() end
end

function ns.ConfirmDraw()
    if drawing then Say("A draw is already happening.") return end
    local punters, tickets, pool = ns.Totals()
    if punters == 0 then ns.Draw() return end
    StaticPopupDialogs.GNPSL_DRAW = StaticPopupDialogs.GNPSL_DRAW or {
        text = "%s",
        button1 = "Draw it!",
        button2 = "Not yet",
        OnAccept = function() ns.Draw() end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
    StaticPopup_Show("GNPSL_DRAW", string.format(
        "Draw the lotto now?\n\n%d punters, %d tickets, %s pool.\nResults go to %s.",
        punters, tickets, Money(pool), ns.db.toGuild and "guild chat" or "your chat only (test mode)"))
end

-------------------------------------------------------------------------------
-- Announce / promote
-------------------------------------------------------------------------------

local TAGLINES = {
    "Totally legit, the Prince promises.",
    "Your gold is in safe hands. Probably.",
    "Can't win if you don't send gold. Can't lose it either, but shh.",
    "Better odds than the Darkmoon Faire.",
    "A royal opportunity. Act now!",
}

function ns.Announce()
    local db = ns.db
    local punters, tickets = ns.Totals()
    local prizes, guild = ns.CurrentSplit()
    local me = UnitName("player")
    if punters == 0 then
        ns.Post(string.format("[Lotto] Guild lotto is OPEN! Mail %s %s per ticket with \"%s\" in the subject. " ..
            "Prizes %d%% / %d%% / %d%% of the pot, %d%% to the guild bank.",
            me, Money(db.price), db.keyword, db.pct1, db.pct2, db.pct3, db.pctGuild))
    else
        local _, _, pool = ns.Totals()
        ns.Post(string.format("[Lotto] %d punter%s, %d ticket%s, pot is %s! 1st %s, 2nd %s, 3rd %s, guild bank %s.",
            punters, punters == 1 and "" or "s", tickets, tickets == 1 and "" or "s", Money(pool),
            Money(prizes[1]), Money(prizes[2]), Money(prizes[3]), Money(guild)))
        ns.Post(string.format("[Lotto] Get in: mail %s %s per ticket, subject \"%s\". %s",
            me, Money(db.price), db.keyword, TAGLINES[math.random(#TAGLINES)]))
    end
end

-------------------------------------------------------------------------------
-- Settings
-------------------------------------------------------------------------------

function ns.SetOption(key, value)
    ns.db[key] = value
    if key == "showMinimap" and ns.UpdateMinimapButton then ns.UpdateMinimapButton() end
    if ns.RefreshUI then ns.RefreshUI() end
end

-- Percentages must add up to 100 or less; whatever is left goes to the guild bank.
function ns.SetPercents(p1, p2, p3, pg)
    p1, p2, p3, pg = tonumber(p1), tonumber(p2), tonumber(p3), tonumber(pg)
    if not (p1 and p2 and p3 and pg) or p1 < 0 or p2 < 0 or p3 < 0 or pg < 0 then
        Say("Percentages need to be numbers, 0 or more.")
        return false
    end
    if p1 + p2 + p3 + pg > 100 then
        Say(string.format("That adds up to %d%%. The Prince is a scammer, not a magician: keep it to 100%% or less.",
            p1 + p2 + p3 + pg))
        return false
    end
    local db = ns.db
    db.pct1, db.pct2, db.pct3, db.pctGuild = p1, p2, p3, pg
    if ns.RefreshUI then ns.RefreshUI() end
    return true
end

-------------------------------------------------------------------------------
-- History
-------------------------------------------------------------------------------

function ns.HistoryText(index)
    local r = ns.db.history[index]
    if not r then return nil end
    local lines = {}
    lines[#lines + 1] = string.format("%sRound drawn %s|r", GOLD, date("%d/%m/%Y %H:%M", r.drawn))
    lines[#lines + 1] = string.format("%d punters, %d tickets at %s, pool %s. Split %d/%d/%d, guild %d%%.",
        r.punters, r.tickets, Money(r.price), Money(r.pool), r.pcts[1], r.pcts[2], r.pcts[3], r.pcts[4])
    for _, w in ipairs(r.winners) do
        lines[#lines + 1] = string.format("  %s: %s (%d tickets, %d in the hat) %s %s", PLACES[w.place], w.name,
            w.tickets, w.roll, Money(w.prize), w.paid and "|cff20ff20paid|r" or "|cffff5555unpaid|r")
    end
    lines[#lines + 1] = string.format("  Guild bank: %s (includes %s odd change)", Money(r.guild), Money(r.extraGuild))
    local who = {}
    for _, e in ipairs(r.entries) do who[#who + 1] = e.name .. " " .. e.tickets end
    lines[#lines + 1] = "  Entries: " .. table.concat(who, ", ")
    return table.concat(lines, "\n")
end

-------------------------------------------------------------------------------
-- Payouts
-------------------------------------------------------------------------------

function ns.LastDraw() return ns.db.history[1] end

function ns.UnpaidCount()
    local r = ns.LastDraw()
    if not r then return 0 end
    local n = 0
    for _, w in ipairs(r.winners) do if not w.paid then n = n + 1 end end
    return n
end

function ns.MarkPaid(place, paid)
    local r = ns.LastDraw()
    local w = r and r.winners[place]
    if not w then return end
    w.paid = paid
    if ns.RefreshUI then ns.RefreshUI() end
end

-------------------------------------------------------------------------------
-- Slash commands
-------------------------------------------------------------------------------

local function Help()
    Say("/lotto  open the window")
    Say("/lotto announce | draw | settings | history | status")
    Say("/lotto add Name 3  (3 tickets, paid by trade)  |  /lotto remove Name")
    Say("/lotto allow Name  (count a non-guildie's lotto mail)  |  /lotto scan")
    Say("/lotto price 2  (gold per ticket)  |  /lotto split 50 20 10 20  (1st 2nd 3rd guild %)")
    Say("/lotto cap 10 (0 = off)  |  /lotto test (toggle guild chat / just me)  |  /lotto minimap")
end

local function Status()
    local punters, tickets, pool = ns.Totals()
    local prizes, guild = ns.CurrentSplit()
    Say(string.format("%d punters, %d tickets, pool %s. 1st %s, 2nd %s, 3rd %s, guild %s. Posting to %s.",
        punters, tickets, Money(pool), Money(prizes[1]), Money(prizes[2]), Money(prizes[3]), Money(guild),
        ns.db.toGuild and "guild" or "you only (test mode)"))
end

SLASH_GUILDNIGERIANPRINCESCAMLOTTO1 = "/lotto"
SLASH_GUILDNIGERIANPRINCESCAMLOTTO2 = "/gnpsl"
SlashCmdList.GUILDNIGERIANPRINCESCAMLOTTO = function(input)
    if not ns.db then return end
    local args = {}
    for w in (input or ""):gmatch("%S+") do args[#args + 1] = w end
    local cmd = (args[1] or ""):lower()

    if cmd == "" then ns.ToggleMain()
    elseif cmd == "help" then Help()
    elseif cmd == "announce" or cmd == "promo" then ns.Announce()
    elseif cmd == "draw" then ns.ConfirmDraw()
    elseif cmd == "settings" or cmd == "config" then ns.ToggleSettings()
    elseif cmd == "history" then ns.ToggleHistory()
    elseif cmd == "status" then Status()
    elseif cmd == "add" then ns.ManualAdd(args[2], args[3])
    elseif cmd == "remove" or cmd == "del" then ns.RemoveEntry(args[2])
    elseif cmd == "allow" then ns.Allow(args[2])
    elseif cmd == "scan" then
        if ns.MailOpen() then ns.ProcessInbox() else Say("Open a mailbox first, champ.") end
    elseif cmd == "price" then
        local g = tonumber(args[2])
        if not g or g <= 0 then Say("usage: /lotto price 1  (gold per ticket, 0.5 works too)") return end
        ns.SetOption("price", math.floor(g * 10000 + 0.5))
        Say("Tickets now cost " .. Money(ns.db.price) .. ". Tickets already bought keep their price.")
    elseif cmd == "split" then
        if ns.SetPercents(args[2], args[3], args[4], args[5]) then
            Say(string.format("Split is now 1st %d%%, 2nd %d%%, 3rd %d%%, guild %d%%.",
                ns.db.pct1, ns.db.pct2, ns.db.pct3, ns.db.pctGuild))
        end
    elseif cmd == "cap" then
        local n = tonumber(args[2])
        if not n or n < 0 then Say("usage: /lotto cap 10  (0 = no cap)") return end
        ns.SetOption("cap", math.floor(n))
        Say(n == 0 and "Ticket cap is off. Whales welcome." or ("Max " .. math.floor(n) .. " tickets per person."))
    elseif cmd == "test" then
        ns.SetOption("toGuild", not ns.db.toGuild)
        Say(ns.db.toGuild and "Posting to |cff20ff20guild chat|r." or "Test mode: posts only go to |cffff9020your chat|r.")
    elseif cmd == "minimap" then
        ns.SetOption("showMinimap", not ns.db.showMinimap)
        Say("minimap button " .. (ns.db.showMinimap and "|cff00ff00on|r" or "|cffff5555off|r") .. ".")
    else
        Help()
    end
end

-------------------------------------------------------------------------------
-- Startup
-------------------------------------------------------------------------------

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("GUILD_ROSTER_UPDATE")
ev:RegisterEvent("PLAYER_GUILD_UPDATE")
ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        GuildNigerianPrinceScamLottoDB = GuildNigerianPrinceScamLottoDB or {}
        local db = GuildNigerianPrinceScamLottoDB
        for k, v in pairs(ns.defaults) do
            if db[k] == nil then db[k] = v end
        end
        db.round = db.round or NewRound()
        db.round.entries = db.round.entries or {}
        db.round.extraGuild = db.round.extraGuild or 0
        db.round.log = db.round.log or {}
        db.flagged = db.flagged or {}
        db.allowed = db.allowed or {}
        db.history = db.history or {}
        ns.db = db
    elseif event == "PLAYER_LOGIN" then
        ns.RequestRoster()
        if ns.InitMinimapButton then ns.InitMinimapButton() end
    elseif event == "GUILD_ROSTER_UPDATE" then
        ns.RebuildRoster()
        if ns.OnRosterReady then ns.OnRosterReady() end
    elseif event == "PLAYER_GUILD_UPDATE" then
        ns.RequestRoster()
    end
end)
