local _, Esky = ... Esky:AddFile("UltimateShaman", function(...) -- Ultimate Shaman - notes of the latest version, for Ultimate Combat's "What's new"
-- window. English only for now (enUS is the fallback for every language).
local _, ns = ...
if ns.skip then return end

ns.changelog = {
    added = {
        {
            enUS = [=[**Scroll to buff.** Missing your Lightning / Water Shield or a weapon imbue? Scroll the mouse wheel and it gets cast. Once you're all buffed up the wheel zooms your camera again. Out of combat only. Settings: `/uc config`, Ultimate Shaman, Scroll to buff.]=],
        },
        {
            enUS = [=[**Ultimate Shaman says g'day.** Ability alerts for interrupts (Earth Shock), Purge, Flame Shock, Stormstrike, Lava Burst, Maelstrom Weapon, a missing shield and a few healer cooldowns. A weapon imbue nag, and totem timers for all four elements. Find them on the Ultimate Shaman card in `/uc config`.]=],
        },
    },
    fixed = {
    },
}
end)
