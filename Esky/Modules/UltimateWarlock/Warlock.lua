local _, Esky = ... Esky:AddFile("UltimateWarlock", function(...) -- Ultimate Warlock - class module of Ultimate Combat
-- Tells Ultimate Combat what is special about warlocks. The shared features
-- (combat text, announcer, weapon skill, level-up banner, racials, minimap
-- button, settings window) live in Ultimate Combat; this addon adds the
-- warlock modules (demon bar and macros, ability and proc alerts, armor /
-- soulstone / demon nags, soul shard and healthstone counts, DoT and curse
-- timers, scroll to buff) and their settings pages. Built the same way as
-- Ultimate Warrior, Ultimate Shaman and Ultimate Mage.

local ADDON_NAME, ns = ...
if ns.skip then return end
local UC = UltimateCombat

local VERSION = "0.1.1"

UC:RegisterClass("WARLOCK", {
    addon = ADDON_NAME,
    title = "Ultimate Warlock",
    version = VERSION,
    api = 1,
    color = "9482c9",
    rgb = { 0.58, 0.51, 0.79 },
    savedVariable = "UltimateWarlockDB",
    -- Icon on its card in the settings, if the game has no round class emblems.
    cardIcon = "Interface\\Icons\\ClassIcon_Warlock",
    logo = "Interface\\AddOns\\Esky\\Modules\\UltimateWarlock\\Media\\Logo",
    minimapAngle = 230,
    slash = { "/ulock", "/ultimatewarlock" },

    -- Shown in Ultimate Combat's "What's new" window (see Changelog.lua).
    changelog = ns.changelog,

    -- Extra slash commands (/uc <name> or /ulock <name>).
    commands = {
        -- Which abilities and procs the alerts found, and with which spell ID.
        check = function()
            local alerts = UC.modules.Alerts
            if alerts and alerts.Report then alerts:Report() else UC:Print(UC.L.ALERTS_NOT_LOADED) end
        end,
        -- What the game says about your armor, soulstone and demon.
        buffs = function()
            local b = UC.modules.Buffs
            if b and b.Report then b:Report() end
        end,
        -- How many soul shards, healthstones and soulstones you carry.
        shards = function()
            local s = UC.modules.Shards
            if s and s.Report then s:Report() end
        end,
        -- The demon bar: show it again, or write the demon macros.
        bar = function()
            local d = UC.modules.DemonBar
            if d and d.Report then d:Report() end
        end,
        macros = function()
            local d = UC.modules.DemonBar
            if d and d.MakeMacros then d:MakeMacros() end
        end,
        -- Your DoTs and curses on the target.
        dots = function()
            local d = UC.modules.Dots
            if d and d.Report then d:Report() end
        end,
        -- What the mouse wheel would cast right now.
        wheel = function()
            local w = UC.modules.WheelCast
            if w and w.Report then w:Report() end
        end,
    },
    help = {
        { "check    ", "CMD_CHECK" },
        { "buffs    ", "CMD_BUFFS" },
        { "shards   ", "CMD_SHARDS" },
        { "bar      ", "CMD_BAR" },
        { "macros   ", "CMD_MACROS" },
        { "dots     ", "CMD_DOTS" },
        { "wheel    ", "CMD_WHEEL" },
    },

    -- Kill tracker: a kill by Drain Soul (a soul shard for you) or
    -- Shadowburn counts as a finishing blow (info.byFinisher); the announcer
    -- plays "Executed" for it.
    finishers = {
        ids = { 1120, 8288, 8289, 11675, 27217,                 -- Drain Soul
                17877, 18867, 18868, 18869, 18870, 18871, 27263 }, -- Shadowburn
        names = { "Drain Soul", "Shadowburn" },
    },

    combatText = {
        -- Spells that never hit the target directly: casting them must not
        -- claim the next hit (English, plus the client's language from the IDs).
        nonDamage = {
            "Life Tap", "Dark Pact", "Demon Skin", "Demon Armor", "Fel Armor", "Fel Domination",
            "Demonic Sacrifice", "Soul Link", "Unending Breath", "Detect Lesser Invisibility",
            "Detect Invisibility", "Detect Greater Invisibility", "Shadow Ward", "Sense Demons",
            "Health Funnel", "Fear", "Banish", "Howl of Terror", "Curse of Tongues",
            "Curse of Weakness", "Curse of Recklessness", "Curse of the Elements", "Curse of Shadow",
            "Curse of Exhaustion", "Amplify Curse", "Enslave Demon", "Eye of Kilrogg", "Soulshatter",
        },
        -- Life Tap, Dark Pact, Demon Skin, Demon Armor, Fel Armor, Fel
        -- Domination, Demonic Sacrifice, Soul Link, Unending Breath, Detect
        -- Lesser Invisibility, Shadow Ward, Sense Demons, Health Funnel, Fear,
        -- Banish, Howl of Terror, the curses that don't hurt, Amplify Curse,
        -- Enslave Demon, Eye of Kilrogg.
        nonDamageIDs = { 1454, 18220, 687, 706, 28176, 18708, 18788, 19028, 5697, 132, 6229, 5500,
                         755, 5782, 710, 5484, 1714, 702, 704, 1490, 17862, 18223, 18288, 1098, 126 },
        -- Summons, conjured stones and rituals don't hit anything.
        nonDamageWords = { "summon", "create", "ritual", "soulstone" },
        queued = {},
        sample = { id = 686, name = "Shadow Bolt" },
    },

    -- Defence bar of the weapon skill: Demon Armor's icon.
    weaponSkill = { defenseIconSpell = 706 },

    levelUp = {
        stats = {
            { key = "souls", label = "LVL_SOULS", example = 9 },
        },
        lines = { { "time", "kills", "souls", "streak" } },
        OnKill = function(info, s)
            if info.byFinisher then s.souls = (s.souls or 0) + 1 end
        end,
    },
})
end)
