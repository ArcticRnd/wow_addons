local _, Esky = ... Esky:AddFile("UltimateShaman", function(...) -- Ultimate Shaman - class module of Ultimate Combat
-- Tells Ultimate Combat what is special about shamans. The shared features
-- (combat text, announcer, weapon skill, level-up banner, racials, minimap
-- button, settings window) live in Ultimate Combat; this addon adds the
-- shaman modules (ability alerts, weapon imbues, totem timers) and their
-- settings pages. Built the same way as Ultimate Warrior.

local ADDON_NAME, ns = ...
if ns.skip then return end
local UC = UltimateCombat

local VERSION = "0.2.1"

UC:RegisterClass("SHAMAN", {
    addon = ADDON_NAME,
    title = "Ultimate Shaman",
    version = VERSION,
    api = 1,
    color = "0070de",
    rgb = { 0.00, 0.44, 0.87 },
    savedVariable = "UltimateShamanDB",
    -- Icon on its card in the settings, if the game has no round class emblems.
    cardIcon = "Interface\\Icons\\ClassIcon_Shaman",
    logo = "Interface\\AddOns\\Esky\\Modules\\UltimateShaman\\Media\\Logo",
    minimapAngle = 230,
    slash = { "/ush", "/ultimateshaman" },

    -- Shown in Ultimate Combat's "What's new" window (see Changelog.lua).
    changelog = ns.changelog,

    -- Extra slash commands (/uc <name> or /ush <name>).
    commands = {
        -- Which abilities the alerts found, and with which spell ID.
        check = function()
            local alerts = UC.modules.Alerts
            if alerts and alerts.Report then alerts:Report() else UC:Print(UC.L.ALERTS_NOT_LOADED) end
        end,
        -- What the game says about your weapon imbues right now.
        imbues = function()
            local im = UC.modules.Imbues
            if im and im.Report then im:Report() end
        end,
        -- What the mouse wheel would cast right now.
        wheel = function()
            local w = UC.modules.WheelCast
            if w and w.Report then w:Report() end
        end,
        -- What the game says about your four totem slots right now.
        totems = function()
            local t = UC.modules.Totems
            if t and t.Report then t:Report() end
        end,
    },
    help = {
        { "check    ", "CMD_CHECK" },
        { "imbues   ", "CMD_IMBUES" },
        { "totems   ", "CMD_TOTEMS" },
        { "wheel    ", "CMD_WHEEL" },
    },

    -- Kill tracker: a kill by one of your shocks counts as a finishing blow
    -- (info.byFinisher); the announcer plays "Executed" for it.
    finishers = {
        ids = { 8042, 8044, 8045, 8046, 10412, 10413, 10414,   -- Earth Shock
                8050, 8052, 8053, 10447, 10448, 29228,         -- Flame Shock
                8056, 8058, 10472, 10473 },                    -- Frost Shock
        names = { "Earth Shock", "Flame Shock", "Frost Shock" },
    },

    combatText = {
        -- Spells that never hit the target directly: casting them must not
        -- claim the next hit (English, plus the client's language from the IDs).
        nonDamage = {
            "Lightning Shield", "Water Shield", "Earth Shield",
            "Rockbiter Weapon", "Flametongue Weapon", "Frostbrand Weapon", "Windfury Weapon",
            "Purge", "Ghost Wolf", "Healing Wave", "Lesser Healing Wave", "Chain Heal", "Riptide",
            "Cure Poison", "Cure Disease", "Water Breathing", "Water Walking", "Far Sight",
            "Astral Recall", "Ancestral Spirit", "Totemic Recall", "Totemic Projection",
            "Call of the Elements", "Call of the Spirits", "Call of the Ancestors",
            "Rage of the Farseer",
        },
        -- Lightning Shield, Earth Shield, the four imbues, Purge, Ghost Wolf,
        -- Healing Wave, Lesser Healing Wave, Chain Heal, Cure Poison, Cure
        -- Disease, Water Breathing, Water Walking, Far Sight, Astral Recall,
        -- Ancestral Spirit.
        nonDamageIDs = { 324, 974, 8017, 8024, 8033, 8232, 370, 2645, 331, 8004, 1064,
                         526, 2870, 131, 546, 6196, 556, 2008 },
        -- Every totem: dropping one is a cast, but it doesn't hit anything
        -- (Searing and Magma totems hit later, on their own).
        nonDamageWords = { "totem" },
        queued = {},
        sample = { id = 403, name = "Lightning Bolt" },
    },

    -- Defence bar of the weapon skill: Stoneskin Totem's icon (rock solid).
    weaponSkill = { defenseIconSpell = 8071 },

    levelUp = {
        stats = {
            { key = "shocks", label = "LVL_SHOCKS", example = 9 },
        },
        lines = { { "time", "kills", "shocks", "streak" } },
        OnKill = function(info, s)
            if info.byFinisher then s.shocks = (s.shocks or 0) + 1 end
        end,
    },
})
end)
