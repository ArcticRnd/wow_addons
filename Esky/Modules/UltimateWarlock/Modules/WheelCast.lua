local _, Esky = ... Esky:AddFile("UltimateWarlock", function(...) local _, ns = ...
if ns.skip then return end
-- Ultimate Warlock - Scroll to buff
-- While your armor is missing (or about to run out), you have no demon out,
-- a soulstone sits unused in your bags while you're solo, or you're out of
-- healthstones or soulstones, scrolling the mouse wheel casts (or uses) it.
-- Once nothing is missing, the wheel goes straight back to zooming your camera.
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

local BUTTON_NAME = "UltimateWarlockWheelCastButton"
local KEYS = { up = { "MOUSEWHEELUP" }, down = { "MOUSEWHEELDOWN" }, both = { "MOUSEWHEELUP", "MOUSEWHEELDOWN" } }

local M = {
    defaults = {
        enabled = true,
        wheel = "both",      -- "up", "down" or "both"
        armor = true,        -- cast a missing (or nearly gone) armor spell
        demon = true,        -- summon your demon when none is out
        soulstone = true,    -- put an unused soulstone on yourself (as set on the Armor & Demon tab)
        create = true,       -- make a healthstone / soulstone you're out of (as set on the Shards tab)
        whileMounted = false,
        announce = true,     -- one chat line when the wheel starts casting something
    },
}

local button, owner
local current        -- what the wheel casts now: { name, item } (nil = wheel is the camera's)
local bound = false
local announced    -- last spell named in chat (no repeats after every fight)
local accum = 0
local events = CreateFrame("Frame")

local function Locked()
    return InCombatLockdown and InCombatLockdown() or false
end

-- What should the wheel cast right now? { name = spell or item name, item = itemID }, or nil.
-- Armor first, then your demon, the soulstone, then making stones.
local function NextBuff()
    local db = M.db
    if UC.Clean(UnitIsDeadOrGhost("player")) then return end
    if UC.Clean(UnitOnTaxi and UnitOnTaxi("player")) then return end
    if not db.whileMounted and UC.Clean(IsMounted and IsMounted()) then return end
    if UnitInVehicle and UC.Clean(UnitInVehicle("player")) then return end

    local buffs = UC.modules.Buffs
    if buffs and buffs.Needed and buffs.db then
        for _, need in ipairs(buffs:Needed()) do
            if need.name and db[need.slot] then return need end
        end
    end
    if db.create then
        local shards = UC.modules.Shards
        if shards and shards.Needed and shards.db then
            local list = shards:Needed()
            if list[1] and list[1].name then return list[1] end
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
    -- Always on yourself: a soulstone would otherwise go to a friendly target.
    button:SetAttribute("unit", "player")
    owner = CreateFrame("Frame", "UltimateWarlockWheelCastOwner", UIParent)
end

local function ClearWheel()
    if not bound or Locked() then return end
    ClearOverrideBindings(owner)
    bound = false
end

local function Same(a, b)
    if a == nil or b == nil then return a == b end
    return a.name == b.name and a.item == b.item
end

-- Point the wheel at the spell or item (or give it back to the camera with nil).
local function Apply(need)
    if Locked() or not button then return end
    if Same(need, current) and (need ~= nil) == bound then return end
    if need then
        if need.item then
            button:SetAttribute("type", "item")
            button:SetAttribute("spell", nil)
            button:SetAttribute("item", "item:" .. need.item)
        else
            button:SetAttribute("type", "spell")
            button:SetAttribute("item", nil)
            button:SetAttribute("spell", need.name)
        end
        ClearOverrideBindings(owner)
        for _, key in ipairs(KEYS[M.db.wheel] or KEYS.both) do
            SetOverrideBindingClick(owner, true, key, BUTTON_NAME, "LeftButton")
        end
        bound = true
        if M.db.announce and need.name ~= announced then
            UC:Print(string.format(UC.L.WHEEL_READY, need.name))
        end
        announced = need.name
    else
        button:SetAttribute("spell", nil)
        button:SetAttribute("item", nil)
        ClearWheel()
        announced = nil
    end
    current = need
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

-- What the wheel does right now (for the settings page and /ulock wheel).
function M:Current() return bound and current and current.name or nil end

function M:Report()
    local Lt = UC.L
    if Locked() then UC:Print(Lt.WHEEL_COMBAT); return end
    local need = NextBuff()
    UC:Print(need and string.format(Lt.WHEEL_READY, need.name) or Lt.WHEEL_IDLE)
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
    pcall(events.RegisterUnitEvent, events, "UNIT_PET", "player")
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

UC:RegisterModule("WheelCast", M, "WARLOCK")
end)
