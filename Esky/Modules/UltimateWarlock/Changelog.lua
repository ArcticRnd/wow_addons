local _, Esky = ... Esky:AddFile("UltimateWarlock", function(...) -- Ultimate Warlock - notes of the latest version, for Ultimate Combat's "What's new"
-- window. English only for now (enUS is the fallback for every language).
local _, ns = ...
if ns.skip then return end

ns.changelog = {
    added = {
        {
            enUS = [=[**Ultimate Warlock says g'day.** A demon bar with Attack, Stop, Stay, Mode and Health Funnel buttons, your demon's own abilities and a summon button for every demon you know (shift for Fel Domination), plus a button that writes the same thing as real macros you can drag onto your action bars. Alerts for Spell Lock, Shadow Trance, Backlash, Life Tap, healthstones, Death Coil and friends. Nags for your armor, a missing demon and an unused soulstone, soul shard and healthstone counts, DoT and curse timers on your target, and scroll the mouse wheel to cast whatever's missing. Find it all on the Ultimate Warlock card in `/uc config`.]=],
        },
    },
    fixed = {
        {
            enUS = [=[**Demon bar: your demon's abilities have their icons again.** The game's pet bar answers in a slightly different shape on Forever, so they came up as blank squares (with a glow when autocast was on). Empty pet bar slots no longer leave gaps either.]=],
        },
    },
}
end)
