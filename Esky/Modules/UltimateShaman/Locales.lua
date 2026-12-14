local _, Esky = ... Esky:AddFile("UltimateShaman", function(...) local _, ns = ...
if ns.skip then return end
-- Ultimate Shaman - Translations
-- English is the base; every other language overrides what it has (none yet,
-- so every client sees English). Only the shaman texts are here; the shared
-- ones are in Ultimate Combat. Ability names come from the game, in your language.

local UC = UltimateCombat

local enUS = {
    -- alerts page
    S_ALERTS            = "Ability alerts",
    S_ALERTS_INFO       = "Big icons for the things a shaman forgets mid-pull: interrupts, Purge, Flame Shock, procs and your shield. They pulse when they're ready and go grey with a number while on cooldown.",
    S_SHOW_LABELS       = "Show ability names",
    S_PULSE             = "Pulsing icons",
    S_PULSE_TIP         = "Icons gently pulse while the ability is ready. Subtle, like a totem to the face.",
    S_ALWAYS_SHOW       = "Always show all abilities in combat",
    S_ALWAYS_SHOW_TIP   = "In combat, every ability you switched on below stays on screen. When it can't be used right now (cooldown, no mana, no target...) it is greyed out, with the cooldown time if known. The shield and Maelstrom reminders only show when they mean it.",
    S_HIDE_CD           = "Hide abilities while on cooldown",
    S_HIDE_CD_TIP       = "No greyed-out icons with a timer: an ability only appears once it can actually be used.",
    S_ICON_SIZE         = "Icon size",
    S_LAYOUT            = "Layout",
    S_HORIZONTAL        = "Horizontal",
    S_VERTICAL          = "Vertical",
    S_ABILITIES         = "Abilities",
    S_FINE_TUNING       = "Fine tuning",
    S_AB_INTERRUPT      = "Interrupt (Earth Shock)",
    S_AB_SHIELD         = "Shield reminder (Lightning / Water Shield)",
    S_AB_TIP_INTERRUPT  = "Shows Earth Shock while your target is casting something you can stop, with the seconds left on their cast. Red when you're out of range.",
    S_AB_TIP_PURGE      = "Your target has a magic buff you can strip. The number is how many.",
    S_AB_TIP_FLAMESHOCK = "Your Flame Shock is missing from your target, or about to drop off. In combat only.",
    S_AB_TIP_STORMSTRIKE = "Stormstrike is ready and you're close enough to use it.",
    S_AB_TIP_LAVABURST  = "Lava Burst is ready and your Flame Shock is on the target (more damage). Only if your game still has Lava Burst.",
    S_AB_TIP_MAELSTROM  = "Enough Maelstrom Weapon stacks for a quick (or instant) Lightning Bolt. The number is the stacks, yellow is the time left.",
    S_AB_TIP_SHIELD     = "No Lightning Shield or Water Shield on you. Suggests the shield you cast last. Out of combat only, unless you tick the option below.",
    S_AB_TIP_RIPTIDE    = "Riptide is off cooldown in combat.",
    S_AB_TIP_FARSEER    = "Rage of the Farseer is ready while you're fighting something.",
    S_AB_TIP_MANATIDE   = "Mana Tide Totem is ready and your mana is running low.",
    S_SHIELD_COMBAT     = "Shield reminder in combat too",
    S_SHIELD_COMBAT_TIP = "In combat the game often hides your buffs, so the reminder only shows when the game says for sure that your shield is gone.",
    S_FLAME_REFRESH     = "Flame Shock: nag before it drops",
    S_MAELSTROM_STACKS  = "Maelstrom Weapon: stacks needed",
    S_MANATIDE_PCT      = "Mana Tide: below this much mana",
    S_SECONDS_FMT       = "%d s",
    S_MINUTES_FMT       = "%d min",
    AB_INTERRUPT        = "Interrupt!",
    AB_SHIELD           = "Shield up",
    ALERTS_NOT_LOADED   = "Alerts module not loaded.",
    FOUND_VIA           = "%s: found via %s (ID %s)",
    VIA_SPELLBOOK       = "the spellbook",
    VIA_SPELLID         = "the spell ID",
    NOT_FOUND           = "%s: not found. Not learned yet, or Forever calls it something else.",
    HIDDEN_BY_GAME      = "hidden by the game (in combat)",
    YES                 = "yes",

    -- imbues page
    S_IMBUES            = "Weapon imbues",
    S_IMB_INFO          = "A big nag when a weapon has no imbue, or yours is about to run out. On Forever they last an hour, so there's really no excuse.",
    S_IMB_WARN          = "Warn this long before it runs out",
    S_IMB_COMBAT        = "Also show in combat",
    S_IMB_COMBAT_TIP    = "Off by default: you can't re-imbue mid-fight without losing a global anyway.",
    S_IMB_OFFHAND       = "Check the off-hand weapon too",
    S_IMB_AUTO          = "The one I cast last",
    S_IMB_SAME          = "Same as main hand",
    S_IMB_AUTO_TIP      = "Which imbue the icon suggests. \"The one I cast last\" remembers your last imbue on this character.",
    IMB_MAIN            = "Main hand",
    IMB_OFF             = "Off hand",
    IMB_NONE            = "no imbue. Naked weapon, very brave.",
    IMB_LEFT            = "%d min %d s left",
    IMB_SUGGEST         = "Suggested imbue: %s",
    IMB_NONE_KNOWN      = "none learned yet",

    -- totems page
    S_TOTEMS            = "Totem timers",
    S_TOTEM_INFO        = "One icon per element with the time your totem has left. It flashes near the end so you can drop a fresh one before the buff falls off. Forever has its own totem tracker too: keep whichever you like.",
    S_TOTEM_WARN        = "Flash this long before it goes",
    S_TOTEM_EMPTY       = "Show empty elements",
    S_TOTEM_EMPTY_TIP   = "Keeps a dim spot for an element with no totem down, so you can see what's missing.",
    S_TOTEM_NAMES       = "Show totem names",
    TOTEM_EARTH         = "Earth",
    TOTEM_FIRE          = "Fire",
    TOTEM_WATER         = "Water",
    TOTEM_AIR           = "Air",
    TOTEM_NONE          = "nothing down",

    -- scroll to buff page
    S_WHEEL             = "Scroll to buff",
    S_WHEEL_INFO        = "While a shield or weapon imbue is missing (or the imbue is nearly gone), scroll your mouse wheel to cast it. Once you're all buffed, the wheel zooms your camera again like nothing happened. Out of combat only: Blizzard doesn't let addons swap bindings mid-fight, so the wheel is the camera's in combat. Scrolling over a window (chat, bags) still scrolls that window.",
    S_WHEEL_UP          = "Wheel up",
    S_WHEEL_DOWN        = "Wheel down",
    S_WHEEL_BOTH        = "Either way",
    S_WHEEL_DIRECTION   = "Which way casts",
    S_WHEEL_SHIELD      = "Lightning / Water Shield",
    S_WHEEL_IMBUES      = "Weapon imbues",
    S_WHEEL_IMBUES_TIP  = "Uses the imbue picked on the Weapon imbues tab, and its \"warn before it runs out\" time.",
    S_WHEEL_MOUNTED     = "Also while mounted",
    S_WHEEL_MOUNTED_TIP = "Off by default: casting a shield knocks you off your mount, which is rarely the vibe.",
    S_WHEEL_ANNOUNCE    = "Tell me in chat when the wheel is armed",
    S_WHEEL_CASTS       = "Scroll now casts: %s",
    S_WHEEL_NOTHING     = "Scroll now zooms your camera (nothing missing).",
    S_WHEEL_WHAT        = "What it casts, in this order",
    WHEEL_READY         = "Scroll your mouse wheel to cast %s.",
    WHEEL_IDLE          = "Nothing missing: your mouse wheel zooms the camera as usual.",
    WHEEL_COMBAT        = "In combat the mouse wheel is left alone. Try again after the fight.",

    -- slash commands
    CMD_CHECK           = "show which abilities the alerts found",
    CMD_IMBUES          = "show what the game says about your weapon imbues",
    CMD_TOTEMS          = "show what the game says about your totems",
    CMD_WHEEL           = "show what the mouse wheel would cast right now",
    S_HINT              = "Left-click the minimap button to move frames. /ush for commands.",

    -- level-up banner and announcer
    LVL_SHOCKS          = "%d shock kills",
    S_LVL_SHOW_SHOCKS   = "Shock kills",
    EV_EXECUTE          = "Kill with a shock (Executed)",
}

local translations = {}

UC:AddLocale("SHAMAN", enUS, translations)
end)
