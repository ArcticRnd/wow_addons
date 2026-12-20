-- Esky: what's in the esky. One entry per module, in the order the hub lists them.
--   standalone  folder name of the separate addon (defaults to the key). If that
--               addon is running, the module naps and the standalone wins.
--   sv/svChar   the module's saved variables (account / per character)
--   hosts       addons it needs, any one of them will do
--   class       only loads on this class
--   check       function() -> ok, why; false keeps it asleep on this client
--   settings    slash command the hub's Settings button runs, or
--   options     simple switches the hub draws itself (for the tiny ones)

local _, Esky = ...

Esky:Define("PewMeter", {
    title = "Pew Meter", version = "1.3.1", slash = "/pew",
    icon = "Interface\\Icons\\Spell_Nature_Lightning",
    blurb = "Tiny personal fight meter: DPS, healing, mana and damage taken by ability.",
    sv = { "PewMeterDB" },
    settings = "/pew config",
    check = function()
        if C_DamageMeter and C_DamageMeter.GetCombatSessionSourceFromType then return true end
        return false, "needs the built-in damage meter (retail only)"
    end,
})

Esky:Define("BuffThanks", {
    title = "Buff Thanks", version = "1.3.1", slash = "/bth",
    icon = "Interface\\Icons\\Spell_Holy_WordFortitude",
    blurb = "Thanks kind strangers who buff you, with a message per buff.",
    sv = { "BuffThanksDB" },
    settings = "/bth",
})

Esky:Define("GuildRankHighlight", {
    title = "Guild Rank Highlight", version = "1.3.1", slash = "/grh",
    icon = "Interface\\Icons\\Achievement_GuildPerk_EverybodysFriend",
    blurb = "Colours guildies' nameplates by guild rank.",
    sv = { "GuildRankHighlightDB" },
    settings = "/grh",
})

Esky:Define("KillsToLevel", {
    title = "Kills To Level", version = "1.1.1", slash = "/ktl",
    icon = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01",
    blurb = "Adds \"Kills to level: N\" to mob tooltips.",
    svChar = { "KillsToLevelDB" },
    options = {
        { type = "button", label = "How much have you learnt?", slash = "/ktl" },
        { type = "button", label = "Forget every mob", slash = "/ktl reset" },
    },
})

Esky:Define("RageAdvisor", {
    title = "Rage Advisor", version = "1.1.1", slash = "/ra",
    icon = "Interface\\Icons\\Ability_Warrior_InnerRage",
    blurb = "Tells warriors which button to smash right now.",
    sv = { "RageAdvisorDB" },
    class = "WARRIOR",
    settings = "/ra",
})

Esky:Define("GoblinGrind", {
    title = "Goblin Grind", version = "1.4.1", slash = "/grind",
    icon = "Interface\\Icons\\INV_Misc_Coin_02",
    blurb = "Crafting profit and the cheapest skill-ups, priced by Auctionator.",
    sv = { "GoblinGrindDB" }, svChar = { "GoblinGrindCharDB" },
    hosts = { "Auctionator", "TradeSkillMaster" }, hostLabel = "Auctionator",
    settings = "/grind config",
})

Esky:Define("LootCount", {
    title = "Loot Count", version = "1.0.1", slash = "/lcount",
    icon = "Interface\\Icons\\INV_Misc_Bag_10",
    blurb = "Adds your new total to loot lines: [Light Leather]x2 (22).",
    sv = { "LootCountDB" },
    options = {
        { type = "toggle", key = "enabled", label = "Add counts to loot messages" },
        { type = "toggle", key = "bank", label = "Include the bank",
          tooltip = "Bank totals only update after you've opened your bank this session." },
        { type = "toggle", key = "gear", label = "Count gear and other one-per-slot items too" },
    },
})

Esky:Define("EmoteRoulette", {
    title = "Emote Roulette", version = "1.1.1", slash = "/emo",
    icon = "Interface\\Icons\\Spell_Magic_PolymorphChicken",
    blurb = "A button per mood that fires a random emote at your friendly target.",
    sv = { "EmoteRouletteDB" },
    settings = "/emo config",
})

Esky:Define("TidyBags", {
    title = "Tidy Bags", version = "2.0.3", slash = "/tidy",
    icon = "Interface\\Icons\\INV_Misc_Bag_08",
    blurb = "Sorts your Bagnon or Baganator bags and bank every time you open them, junk and food lowest first.",
    sv = { "TidyBagsDB", "BagnonAutoSortDB" },
    hosts = { "Bagnon", "Baganator" }, hostLabel = "Bagnon or Baganator",
    options = {
        { type = "toggle", key = "enabled", label = "Sort when I open my bags" },
        { type = "toggle", key = "inventory", label = "Sort my bags" },
        { type = "toggle", key = "bank", label = "Sort my bank" },
        { type = "toggle", key = "shops", label = "Not while a vendor, mailbox, AH or trade is open" },
        { type = "toggle", key = "junk", label = "Junk cheapest stack first" },
        { type = "toggle", key = "food", label = "Food & drink lowest level first" },
        { type = "toggle", key = "chatty", label = "Say so in chat every time" },
        { type = "button", label = "Sort open bags now", slash = "/tidy now" },
        { type = "note", text = "Cooldown between sorts: /tidy cd <seconds>" },
    },
})

Esky:Define("HowNowBrownCow", {
    title = "How Now Brown Cow", version = "1.1.1", slash = "/cow",
    icon = "Interface\\Icons\\Ability_WarStomp",
    blurb = "Automatically /moo at any Tauren who runs past. Not in towns, combat or instances.",
    sv = { "HowNowBrownCowDB" },
    options = {
        { type = "toggle", key = "enabled", label = "Moo at passing Tauren" },
        { type = "toggle", key = "dryRun", label = "Test mode: print instead of mooing" },
        { type = "toggle", key = "mooBack", label = "Moo back when someone moos at me (Tauren only)" },
        { type = "toggle", key = "enemies", label = "Moo at the other faction too" },
        { type = "toggle", key = "highmountain", label = "Highmountain Tauren count as cows" },
        { type = "toggle", key = "chatty", label = "Say so in chat every time" },
        { type = "button", label = "Is it moo o'clock?", slash = "/cow status" },
        { type = "note", text = "Cooldowns: /cow cd <minutes>, /cow gap <seconds>" },
    },
})

Esky:Define("UltimateShaman", {
    title = "Ultimate Shaman", version = "0.2.1", slash = "/ush",
    icon = "Interface\\AddOns\\Esky\\Modules\\UltimateShaman\\Media\\Icon",
    blurb = "Shaman module for Ultimate Combat: alerts, imbue nags, totem timers.",
    sv = { "UltimateShamanDB" },
    hosts = { "UltimateCombat" }, hostLabel = "Ultimate Combat (WoW Forever)",
    settings = "/ush",
})

Esky:Define("UltimateMage", {
    title = "Ultimate Mage", version = "0.1.1", slash = "/umage",
    icon = "Interface\\AddOns\\Esky\\Modules\\UltimateMage\\Media\\Icon",
    blurb = "Mage module for Ultimate Combat: proc alerts, armor nags, pantry, sheep timer.",
    sv = { "UltimateMageDB" },
    hosts = { "UltimateCombat" }, hostLabel = "Ultimate Combat (WoW Forever)",
    settings = "/umage",
})

Esky:Define("UltimateWarlock", {
    title = "Ultimate Warlock", version = "0.1.1", slash = "/ulock",
    icon = "Interface\\AddOns\\Esky\\Modules\\UltimateWarlock\\Media\\Icon",
    blurb = "Warlock module for Ultimate Combat: demon bar and macros, proc alerts, shard counts, DoT timers.",
    sv = { "UltimateWarlockDB" },
    hosts = { "UltimateCombat" }, hostLabel = "Ultimate Combat (WoW Forever)",
    settings = "/ulock",
})

Esky:Define("TallyHo", {
    title = "Tally Ho", version = "1.1.2", slash = "/tally",
    icon = "Interface\\Icons\\Ability_Tracking",
    blurb = "Hunting list: red X's where your mobs died, loot drop rates, the fastest lap of the spawns and a target-next key.",
    sv = { "TallyHoDB" },
    settings = "/tally show",
})
