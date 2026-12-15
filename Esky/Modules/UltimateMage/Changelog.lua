local _, Esky = ... Esky:AddFile("UltimateMage", function(...) -- Ultimate Mage - notes of the latest version, for Ultimate Combat's "What's new"
-- window. English only for now (enUS is the fallback for every language).
local _, ns = ...
if ns.skip then return end

ns.changelog = {
    added = {
        {
            enUS = [=[**Ultimate Mage says g'day.** Ability alerts for Counterspell, Clearcasting, Missile Barrage, Heating Up, Fingers of Frost, Arcane Blast stacks, Evocation, mana gems and Ice Block. An armor and Arcane Intellect nag, a pantry that counts your conjured water, food and gems, a Polymorph timer that notices when the warrior breaks your sheep, and scroll the mouse wheel to cast whatever's missing. Find them on the Ultimate Mage card in `/uc config`.]=],
        },
    },
    fixed = {
    },
}
end)
