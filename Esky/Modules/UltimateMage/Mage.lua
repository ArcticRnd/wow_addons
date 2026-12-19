local _, Esky = ... Esky:AddFile("UltimateMage", function(...) -- Ultimate Mage - class module of Ultimate Combat
-- Tells Ultimate Combat what is special about mages. The shared features
-- (combat text, announcer, weapon skill, level-up banner, racials, minimap
-- button, settings window) live in Ultimate Combat; this addon adds the mage
-- modules (ability and proc alerts, armor and Arcane Intellect nags, conjured
-- stock, a Polymorph timer, scroll to buff) and their settings pages. Built
-- the same way as Ultimate Warrior and Ultimate Shaman.

local ADDON_NAME, ns = ...
if ns.skip then return end
local UC = UltimateCombat

local VERSION = "0.1.1"

UC:RegisterClass("MAGE", {
    addon = ADDON_NAME,
    title = "Ultimate Mage",
    version = VERSION,
    api = 1,
    color = "69ccf0",
    rgb = { 0.41, 0.80, 0.94 },
    savedVariable = "UltimateMageDB",
    -- Icon on its card in the settings, if the game has no round class emblems.
    cardIcon = "Interface\\Icons\\ClassIcon_Mage",
    logo = "Interface\\AddOns\\Esky\\Modules\\UltimateMage\\Media\\Logo",
    minimapAngle = 230,
    slash = { "/umage", "/ultimatemage" },

    -- Shown in Ultimate Combat's "What's new" window (see Changelog.lua).
    changelog = ns.changelog,

    -- Extra slash commands (/uc <name> or /umage <name>).
    commands = {
        -- Which abilities and procs the alerts found, and with which spell ID.
        check = function()
            local alerts = UC.modules.Alerts
            if alerts and alerts.Report then alerts:Report() else UC:Print(UC.L.ALERTS_NOT_LOADED) end
        end,
        -- What the game says about your armor and Arcane Intellect.
        buffs = function()
            local b = UC.modules.Buffs
            if b and b.Report then b:Report() end
        end,
        -- How much conjured water, food and mana gems you carry.
        pantry = function()
            local p = UC.modules.Pantry
            if p and p.Report then p:Report() end
        end,
        -- Who you have sheeped, and for how long.
        poly = function()
            local p = UC.modules.Polymorph
            if p and p.Report then p:Report() end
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
        { "pantry   ", "CMD_PANTRY" },
        { "poly     ", "CMD_POLY" },
        { "wheel    ", "CMD_WHEEL" },
    },

    -- Kill tracker: a kill by Fire Blast or Ice Lance counts as a finishing
    -- blow (info.byFinisher); the announcer plays "Executed" for it.
    finishers = {
        ids = { 2136, 2137, 2138, 8412, 8413, 10197, 10199,   -- Fire Blast
                30455 },                                       -- Ice Lance
        names = { "Fire Blast", "Ice Lance" },
    },

    combatText = {
        -- Spells that never hit the target directly: casting them must not
        -- claim the next hit (English, plus the client's language from the IDs).
        nonDamage = {
            "Arcane Intellect", "Arcane Brilliance", "Frost Armor", "Ice Armor", "Mage Armor",
            "Molten Armor", "Mana Shield", "Ice Barrier", "Ice Block", "Fire Ward", "Frost Ward",
            "Blink", "Evocation", "Counterspell", "Slow Fall", "Dampen Magic", "Amplify Magic",
            "Remove Lesser Curse", "Presence of Mind", "Arcane Power", "Combustion", "Cold Snap",
            "Comprehend Scroll", "Study",
        },
        -- Arcane Intellect, Arcane Brilliance, Frost Armor, Ice Armor, Mage
        -- Armor, Mana Shield, Ice Barrier, Ice Block, Fire Ward, Frost Ward,
        -- Blink, Evocation, Counterspell, Slow Fall, Dampen Magic, Amplify
        -- Magic, Remove Lesser Curse, Presence of Mind, Arcane Power,
        -- Combustion, Cold Snap.
        nonDamageIDs = { 1459, 23028, 168, 7302, 6117, 1463, 11426, 11958, 543, 6143,
                         1953, 12051, 2139, 130, 604, 1008, 475, 12043, 12042, 11129, 12472 },
        -- Conjuring, teleports, portals and sheep don't hit anything.
        nonDamageWords = { "conjure", "teleport", "portal", "polymorph" },
        queued = {},
        sample = { id = 133, name = "Fireball" },
    },

    -- Defence bar of the weapon skill: Ice Armor's icon (cold and armoured).
    weaponSkill = { defenseIconSpell = 7302 },

    levelUp = {
        stats = {
            { key = "blasts", label = "LVL_BLASTS", example = 7 },
        },
        lines = { { "time", "kills", "blasts", "streak" } },
        OnKill = function(info, s)
            if info.byFinisher then s.blasts = (s.blasts or 0) + 1 end
        end,
    },
})
end)
