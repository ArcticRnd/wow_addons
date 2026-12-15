local _, Esky = ... Esky:AddFile("UltimateMage", function(...) local _, ns = ...
if ns.skip then return end
-- Ultimate Mage - Scroll to buff
-- While one of your self-buffs is missing (your armor, Arcane Intellect, or
-- either is about to run out), or you're low on conjured water, food or mana
-- gems, scrolling the mouse wheel casts it. Once nothing is missing, the
-- wheel goes straight back to zooming your camera.
--
-- How (Blizzard only lets addons cast spells through a "secure" button that
-- the player clicks or presses a key for):
--   * one hidden SecureActionButton, its spell set to whatever is missing
--   * an override binding that points the mouse wheel at that button, set
--     only while something is missing
-- Buttons and bindings can't be changed in combat, so all of this happens
-- out of combat only: entering combat hands the wheel back to the camera.
-- The wheel over a scrolling window (chat, bags, the settings) still scrolls
-- that window, as the window gets the wheel first.

local UC = UltimateCombat

local BUTTON_NAME = "UltimateMageWheelCastButton"
local KEYS = { up = { "MOUSEWHEELUP" }, down = { "MOUSEWHEELDOWN" }, both = { "MOUSEWHEELUP", "MOUSEWHEELDOWN" } }

local M = {
    defaults = {
        enabled = true,
        wheel = "both",      -- "up", "down" or "both"
        armor = true,        -- cast a missing (or nearly gone) armor spell
        intellect = true,    -- cast a missing (or nearly gone) Arcane Intellect on yourself
        conjure = true,      -- conjure water / food / a mana gem you're low on (as set on the Pantry tab)
        whileMounted = false,
        announce = true,     -- one chat line when the wheel starts casting something
    },
}

local button, owner
local current        -- spell name the wheel casts now (nil = wheel is the camera's)
local bound = false
local announced    -- last spell named in chat (no repeats after every fight)
local accum = 0
local events = CreateFrame("Frame")

local function Locked()
    return InCombatLockdown and InCombatLockdown() or false
end

-- What should the wheel cast right now? spell name, or nil.
-- Buffs first (armor, then Arcane Intellect), then conjuring.
local function NextBuff()
    local db = M.db
    if UC.Clean(UnitIsDeadOrGhost("player")) then return end
    if UC.Clean(UnitOnTaxi and UnitOnTaxi("player")) then return end
    if not db.whileMounted and UC.Clean(IsMounted and IsMounted()) then return end
    if UnitInVehicle and UC.Clean(UnitInVehicle("player")) then return end

    local buffs = UC.modules.Buffs
    if buffs and buffs.Needed and buffs.db then
        for _, need in ipairs(buffs:Needed()) do
            if need.name and db[need.slot] then return need.name end
        end
    end
    if db.conjure then
        local pantry = UC.modules.Pantry
        if pantry and pantry.Needed and pantry.db then
            local list = pantry:Needed()
            if list[1] and list[1].name then return list[1].name end
        end
    end
end

local function CreateButton()
    button = CreateFrame("Button", BUTTON_NAME, UIParent, "SecureActionButtonTemplate")
    button:SetSize(1, 1)
    button:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10) -- off screen, never seen
    -- Key presses through a binding arrive as down and up; the template casts
    -- on the one the game's "cast on key down" setting picks.
    button:RegisterForClicks("AnyUp", "AnyDown")
    button:SetAttribute("type", "spell")
    -- Always on yourself: Arcane Intellect would otherwise go to a friendly target.
    button:SetAttribute("unit", "player")
    owner = CreateFrame("Frame", "UltimateMageWheelCastOwner", UIParent)
end

local function ClearWheel()
    if not bound or Locked() then return end
    ClearOverrideBindings(owner)
    bound = false
end

-- Point the wheel at the spell (or give it back to the camera with nil).
local function Apply(spell)
    if Locked() or not button then return end
    if spell == current and (spell ~= nil) == bound then return end
    if spell then
        button:SetAttribute("spell", spell)
        ClearOverrideBindings(owner)
        for _, key in ipairs(KEYS[M.db.wheel] or KEYS.both) do
            SetOverrideBindingClick(owner, true, key, BUTTON_NAME, "LeftButton")
        end
        bound = true
        if M.db.announce and spell ~= announced then
            UC:Print(string.format(UC.L.WHEEL_READY, spell))
        end
        announced = spell
    else
        button:SetAttribute("spell", nil)
        ClearWheel()
        announced = nil
    end
    current = spell
end

local function Update()
    if not M.enabled or Locked() then return end
    Apply(NextBuff())
end

local function OnUpdate(_, dt)
    accum = accum + dt
    if accum < 0.5 then return end
    accum = 0
    Update()
end

events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
        -- Last moment bindings can still change: give the wheel back.
        ClearWheel()
        current = nil
    else
        Update()
    end
end)

-- What the wheel does right now (for the settings page and /umage wheel).
function M:Current() return bound and current or nil end

function M:Report()
    local Lt = UC.L
    if Locked() then UC:Print(Lt.WHEEL_COMBAT); return end
    local spell = NextBuff()
    UC:Print(spell and string.format(Lt.WHEEL_READY, spell) or Lt.WHEEL_IDLE)
end

-- Settings changed (which wheel direction, what to cast): bind again.
function M:ApplySettings()
    if Locked() then return end
    current = nil
    ClearWheel()
    Update()
end

function M:Enable()
    if not button then CreateButton() end
    events:RegisterEvent("PLAYER_REGEN_DISABLED")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:RegisterUnitEvent("UNIT_AURA", "player")
    pcall(events.RegisterEvent, events, "BAG_UPDATE_DELAYED")
    owner:SetScript("OnUpdate", OnUpdate)
    Update()
end

function M:Disable()
    events:UnregisterAllEvents()
    if owner then owner:SetScript("OnUpdate", nil) end
    if not Locked() then
        if owner then ClearOverrideBindings(owner) end
        bound, current = false, nil
    else
        -- In combat: drop the binding as soon as the fight is over.
        local f = CreateFrame("Frame")
        f:RegisterEvent("PLAYER_REGEN_ENABLED")
        f:SetScript("OnEvent", function(self)
            self:UnregisterAllEvents()
            if not M.enabled and owner then ClearOverrideBindings(owner); bound, current = false, nil end
        end)
    end
end

UC:RegisterModule("WheelCast", M, "MAGE")
end)
