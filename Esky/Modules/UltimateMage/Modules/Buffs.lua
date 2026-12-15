local _, Esky = ... Esky:AddFile("UltimateMage", function(...) local _, ns = ...
if ns.skip then return end
-- Ultimate Mage - Armor and Arcane Intellect reminder
-- A big icon when your armor spell (Frost / Ice / Mage / Molten Armor) or
-- Arcane Intellect is missing from you, or about to run out (the minutes
-- left in yellow). On Forever Arcane Intellect lasts an hour, so this mostly
-- catches the "died, got rezzed, forgot everything" moment.
-- By default it only nags out of combat, so it never clutters a fight.
--
-- Which armor: the one you cast last (remembered per character), or the one
-- chosen in the settings. Arcane Brilliance (and anyone else's Intellect
-- buff of the same name) counts as Arcane Intellect.

local UC = UltimateCombat
local S = ns.Stock

local ARMORS = {
    { key = "ice",    id = 7302,  names = { "Ice Armor" },    ids = { 7302, 7320, 10219, 10220 } },
    { key = "frost",  id = 168,   names = { "Frost Armor" },  ids = { 168, 7300, 7301 } },
    { key = "mage",   id = 6117,  names = { "Mage Armor" },   ids = { 6117, 22782, 22783 } },
    { key = "molten", id = 30482, names = { "Molten Armor" }, ids = { 30482 } },
}

local INTELLECT = { key = "intellect", id = 1459, names = { "Arcane Intellect" },
                    ids = { 1459, 1460, 1461, 10156, 10157 } }
-- Also fine: these on you, from you or another mage.
local INTELLECT_ALSO = { { names = { "Arcane Brilliance" }, ids = { 23028 } },
                         { names = { "Dalaran Intellect", "Dalaran Brilliance" }, ids = { 61024, 61316 } } }

local DURATION = { armor = 30 * 60, intellect = 60 * 60 }

local M = {
    armors = ARMORS,
    defaults = {
        enabled = true,
        iconSize = 44,
        warnMinutes = 3,     -- nag this many minutes before it runs out
        inCombat = false,    -- also show in combat
        armor = "auto",      -- "auto" (the one you cast last) or an armor key, or "none"
        intellect = true,    -- nag about Arcane Intellect too
        point = { "CENTER", "CENTER", 0, 60 },
    },
}

local frame, slots = nil, {}
local preview, testUntil = false, nil
local accum = 0
local castAt = {}   -- "armor" / "intellect" -> time of your last cast (for when buffs are hidden)

---------------------------------------------------------------------------
-- What the game says
---------------------------------------------------------------------------

local function ArmorByKey(key)
    for _, a in ipairs(ARMORS) do if a.key == key then return a end end
end

local function Resolve(def)
    local id, name, icon = UC.FindInSpellbook(S.NamesOf(def))
    def.spellID, def.name, def.icon, def.learned = id, name, icon, name ~= nil
    def.auraNames = S.NamesOf({ names = def.names, ids = def.ids })
end

function M:ResolveSpells()
    for _, a in ipairs(ARMORS) do Resolve(a) end
    Resolve(INTELLECT)
    for _, x in ipairs(INTELLECT_ALSO) do x.auraNames = S.NamesOf(x) end
    self.resolved = true
end

-- The armor to suggest, or nil (none learned, or switched off).
local function WantedArmor()
    local db = M.db
    if db.armor == "none" then return nil end
    local choice = db.armor
    if choice == "auto" then choice = db.lastArmor end
    local a = choice and ArmorByKey(choice)
    if a and a.learned then return a end
    for _, x in ipairs(ARMORS) do if x.learned then return x end end
end
M.WantedArmor = WantedArmor

-- "on", secondsLeft | "missing" | "hidden" for any of a list of aura defs.
local function AuraState(defs, slot)
    local hidden = false
    for _, d in ipairs(defs) do
        local state, aura = S.FindAura(d.auraNames or d.names, d.ids)
        if state == "found" then return "on", S.TimeLeft(aura) end
        if state == "hidden" then hidden = true end
    end
    if hidden then
        -- Trust your own cast while it would still be up.
        local at = castAt[slot]
        if at and GetTime() - at < DURATION[slot] then
            return "on", DURATION[slot] - (GetTime() - at)
        end
        return "hidden"
    end
    return "missing"
end

local function ArmorState()
    return AuraState(ARMORS, "armor")
end

local function IntellectState()
    local defs = { INTELLECT }
    for _, x in ipairs(INTELLECT_ALSO) do defs[#defs + 1] = x end
    return AuraState(defs, "intellect")
end

-- Does this slot need casting? (missing, or under the warn time)
local function Needs(state, left)
    if state == "missing" then return true end
    if state == "on" and left and left <= M.db.warnMinutes * 60 then return true end
    return false
end

-- For the scroll-to-buff module: the spells you need right now, in order.
-- Returns a list of { name = spell, unit = "player" }.
function M:Needed()
    if not self.resolved then self:ResolveSpells() end
    local out = {}
    local armor = WantedArmor()
    if armor and Needs(ArmorState()) then out[#out + 1] = { name = armor.name, slot = "armor" } end
    if self.db.intellect and INTELLECT.learned and Needs(IntellectState()) then
        out[#out + 1] = { name = INTELLECT.name, slot = "intellect" }
    end
    return out
end

---------------------------------------------------------------------------
-- Display
---------------------------------------------------------------------------

local function CreateSlot(key)
    local f = CreateFrame("Frame", nil, frame)
    f.tex = f:CreateTexture(nil, "ARTWORK")
    f.tex:SetAllPoints()
    f.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local border = f:CreateTexture(nil, "BACKGROUND")
    border:SetPoint("TOPLEFT", -2, 2)
    border:SetPoint("BOTTOMRIGHT", 2, -2)
    border:SetColorTexture(0.41, 0.80, 0.94, 1)
    f.text = f:CreateFontString(nil, "OVERLAY", "NumberFontNormalLarge")
    f.text:SetPoint("CENTER")
    f.label = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.label:SetPoint("TOP", f, "BOTTOM", 0, -3)
    f.pulse = f:CreateAnimationGroup()
    f.pulse:SetLooping("BOUNCE")
    local a = f.pulse:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(0.45)
    a:SetDuration(0.6)
    f.key = key
    f:Hide()
    return f
end

local ORDER = { "armor", "intellect" }

local function Create()
    frame = CreateFrame("Frame", "UltimateMageBuffs", UIParent)
    slots.armor = CreateSlot("armor")
    slots.intellect = CreateSlot("intellect")
    UC:MakeMovable(frame, M.db, function() return M.moving end)
end

local function Layout()
    if not frame then return end
    local size, gap = M.db.iconSize, 10
    frame:SetSize(size * 2 + gap, size + 16)
    local list = {}
    for _, k in ipairs(ORDER) do if slots[k]:IsShown() then list[#list + 1] = slots[k] end end
    local total = #list * size + math.max(0, #list - 1) * gap
    for i, f in ipairs(list) do
        f:SetSize(size, size)
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", frame, "TOP", -total / 2 + (i - 1) * (size + gap), 0)
    end
end

-- One slot: show it? with what text?
local function SlotText(state, left)
    if state == "missing" then return true, "!" end
    if state == "on" and left and left <= M.db.warnMinutes * 60 then
        return true, left >= 60 and string.format("%dm", math.ceil(left / 60)) or string.format("%ds", math.floor(left))
    end
    return false
end

local function Update()
    if not frame then return end
    local db, Lt = M.db, UC.L
    local now = GetTime()
    if testUntil and now >= testUntil then testUntil = nil end
    local showAll = preview or testUntil ~= nil

    local armor = WantedArmor()
    local spells = { armor = armor, intellect = (db.intellect and INTELLECT.learned) and INTELLECT or nil }
    local states = {}
    if showAll then
        states.armor = { true, "!" }
        states.intellect = { db.intellect, "2m" }
    else
        local quiet = (UC.InCombat() and not db.inCombat)
            or UC.Clean(UnitIsDeadOrGhost("player"))
            or UC.Clean(UnitOnTaxi and UnitOnTaxi("player"))
            or (UnitInVehicle and UC.Clean(UnitInVehicle("player")))
        if not quiet then
            if armor then states.armor = { SlotText(ArmorState()) } end
            if spells.intellect then states.intellect = { SlotText(IntellectState()) } end
        end
    end

    local changed = false
    for key, f in pairs(slots) do
        local st = states[key]
        local def = spells[key]
        local show = st and st[1] and (def ~= nil or showAll)
        if show then
            if not f:IsShown() then changed = true; f.pulse:Play() end
            local icon = def and (def.icon or UC.GetSpellIcon(def.id))
            f.tex:SetTexture(icon or (key == "armor" and 135843 or 135932))
            f.text:SetText(st[2] or "")
            if st[2] == "!" then f.text:SetTextColor(1, 0.25, 0.25) -- red: not on you at all
            else f.text:SetTextColor(1, 0.82, 0) end                -- yellow: running out
            f.label:SetText(key == "armor" and Lt.BUFF_ARMOR or Lt.BUFF_INTELLECT)
            f:Show()
        else
            if f:IsShown() then changed = true end
            f.pulse:Stop()
            f:Hide()
        end
    end
    if changed then Layout() end
end

local function OnUpdate(_, dt)
    accum = accum + dt
    if accum < 0.5 then return end
    accum = 0
    Update()
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local function Matches(def, spellID, n)
    for _, id in ipairs(def.ids) do if id == spellID then return true end end
    return n and def.name and n:lower() == def.name:lower()
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, unit, _, spellID)
    if event == "SPELLS_CHANGED" then
        M:ResolveSpells()
    elseif event == "PLAYER_DEAD" then
        castAt = {}
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        spellID = UC.Clean(spellID)
        if not spellID then return end
        local n = UC.GetSpellName(spellID)
        for _, a in ipairs(ARMORS) do
            if Matches(a, spellID, n) then
                M.db.lastArmor = a.key
                castAt.armor = GetTime()
            end
        end
        if Matches(INTELLECT, spellID, n) or Matches({ ids = { 23028 }, name = "Arcane Brilliance" }, spellID, n) then
            castAt.intellect = GetTime()
        end
    end
    Update()
end)

---------------------------------------------------------------------------
-- Module
---------------------------------------------------------------------------

-- /umage buffs
function M:Report()
    if not self.resolved then self:ResolveSpells() end
    local Lt = UC.L
    local function Line(label, state, left)
        if state == "hidden" then return label .. ": " .. Lt.HIDDEN_BY_GAME end
        if state == "missing" then return label .. ": " .. Lt.BUFF_MISSING end
        return label .. ": " .. (left and string.format(Lt.BUFF_LEFT, math.floor(left / 60), math.floor(left % 60)) or Lt.YES)
    end
    UC:Print(Line(Lt.BUFF_ARMOR, ArmorState()))
    UC:Print(Line(Lt.BUFF_INTELLECT, IntellectState()))
    local w = WantedArmor()
    UC:Print(string.format(Lt.BUFF_SUGGEST, w and w.name or Lt.BUFF_NONE_KNOWN))
end

function M:ApplySettings() Layout(); Update() end

function M:Enable()
    if not frame then Create() end
    self:ResolveSpells()
    frame:Show()
    frame:SetScript("OnUpdate", OnUpdate)
    events:RegisterEvent("SPELLS_CHANGED")
    events:RegisterEvent("PLAYER_DEAD")
    events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    events:RegisterUnitEvent("UNIT_AURA", "player")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:RegisterEvent("PLAYER_REGEN_DISABLED")
    Layout()
end

function M:Disable()
    events:UnregisterAllEvents()
    if frame then
        frame:SetScript("OnUpdate", nil)
        frame:Hide()
    end
end

function M:Test()
    if not frame or not self.enabled then return end
    testUntil = GetTime() + 8
    Update()
end

function M:SetTest(on)
    if on then self:Test() else testUntil = nil; Update() end
end

function M:SetMoving(on)
    if not self.enabled then self.moving = false; return end
    self.moving = on and true or false
    self:SetLocked(UC.db.locked)
end

function M:SetLocked(locked)
    if not frame then return end
    locked = locked and not self.moving
    preview = not locked
    frame:EnableMouse(not locked)
    Update()
end

UC:RegisterModule("Buffs", M, "MAGE")
end)
