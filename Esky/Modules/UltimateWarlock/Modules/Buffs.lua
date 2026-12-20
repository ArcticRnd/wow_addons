local _, Esky = ... Esky:AddFile("UltimateWarlock", function(...) local _, ns = ...
if ns.skip then return end
-- Ultimate Warlock - Armor, demon and soulstone reminder
-- Big icons, out of combat by default, when:
--   armor      your armor (Demon Skin / Demon Armor / Fel Armor) is missing
--              or about to run out (minutes left in yellow)
--   demon      you have no demon out (or it died): shows the one to summon
--   soulstone  you carry a soulstone, it's off cooldown, and nobody (you
--              included) is wearing it: by default only while you're solo,
--              since in a group it usually goes on the healer
--
-- Which armor: the one you cast last (remembered per character), or the one
-- chosen in the settings. Which demon: the one you summoned last, or a pick.

local UC = UltimateCombat
local S = ns.Stock

local ARMORS = {
    { key = "fel",   id = 28176, names = { "Fel Armor" },   ids = { 28176, 28189 } },
    { key = "demon", id = 706,   names = { "Demon Armor" }, ids = { 706, 1086, 11733, 11734, 11735, 27260 } },
    { key = "skin",  id = 687,   names = { "Demon Skin" },  ids = { 687, 696 } },
}

local SOULSTONE_AURA = { names = { "Soulstone Resurrection", "Soulstone" },
                         ids = { 20707, 20762, 20763, 20764, 20765, 27239 } }

local DURATION = { armor = 30 * 60, soulstone = 30 * 60 }

local M = {
    armors = ARMORS,
    defaults = {
        enabled = true,
        iconSize = 44,
        warnMinutes = 3,     -- nag this many minutes before the armor runs out
        inCombat = false,    -- also show in combat
        armor = "auto",      -- "auto" (the one you cast last), an armor key, or "none"
        demon = "auto",      -- "auto" (the one you summoned last), a demon key, or "none"
        soulstone = true,    -- nag about an unused soulstone
        soulstoneSolo = true, -- ...only while you're not in a group
        point = { "CENTER", "CENTER", 0, 60 },
    },
}

local frame, slots = nil, {}
local preview, testUntil = false, nil
local accum = 0
local castAt = {}   -- "armor" / "soulstone" -> time of your last cast (for when buffs are hidden)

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
    SOULSTONE_AURA.auraNames = S.NamesOf(SOULSTONE_AURA)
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

-- The demon to suggest: { def, name, icon } or nil.
local function WantedDemon()
    local db = M.db
    if db.demon == "none" then return nil end
    local known = S.KnownDemons()
    if #known == 0 then return nil end
    local choice = db.demon
    if choice == "auto" then choice = db.lastDemon end
    for _, d in ipairs(known) do if d.def.key == choice then return d end end
    -- Nothing picked yet: the Voidwalker if you have it (the solo favourite), else the first.
    for _, d in ipairs(known) do if d.def.key == "voidwalker" then return d end end
    return known[1]
end
M.WantedDemon = WantedDemon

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

local function ArmorState() return AuraState(ARMORS, "armor") end

local function InGroup()
    return (IsInGroup and UC.Clean(IsInGroup())) or (GetNumGroupMembers and (UC.Clean(GetNumGroupMembers()) or 0) > 0)
        or false
end

-- A soulstone in your bags that is ready to use and nobody wears yours:
-- returns the item ID, or nil.
local function SpareSoulstone()
    local db = M.db
    if not db.soulstone then return nil end
    if db.soulstoneSolo and InGroup() then return nil end
    local stock = S.Count()
    if not stock.bestSoulstone or stock.soulstone <= 0 then return nil end
    local left = S.ItemCooldownLeft(stock.bestSoulstone)
    if left == nil then
        -- hidden: your last soulstone went on someone half an hour ago or less
        if castAt.soulstone and GetTime() - castAt.soulstone < DURATION.soulstone then return nil end
    elseif left > 0 then
        return nil -- on cooldown: it's on someone already
    end
    local state = AuraState({ SOULSTONE_AURA }, "soulstone")
    if state ~= "missing" then return nil end
    return stock.bestSoulstone
end

local function DemonMissing()
    if S.HasPet() then return false end
    if UC.Clean(IsMounted and IsMounted()) then return false end
    return true
end

-- Does this armor need casting? (missing, or under the warn time)
local function Needs(state, left)
    if state == "missing" then return true end
    if state == "on" and left and left <= M.db.warnMinutes * 60 then return true end
    return false
end

-- For the scroll-to-buff module: what you need right now, in order.
-- Returns a list of { name = spell or item name, slot = ..., item = itemID (items only) }.
function M:Needed()
    if not self.resolved then self:ResolveSpells() end
    local out = {}
    local armor = WantedArmor()
    if armor and Needs(ArmorState()) then out[#out + 1] = { name = armor.name, slot = "armor" } end
    local demon = WantedDemon()
    if demon and DemonMissing() then
        out[#out + 1] = { name = demon.name, slot = "demon", demon = demon.def.key }
    end
    local stone = SpareSoulstone()
    if stone then
        out[#out + 1] = { name = S.ItemName(stone) or "item:" .. stone, slot = "soulstone", item = stone }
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
    border:SetColorTexture(0.58, 0.51, 0.79, 1)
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

local ORDER = { "armor", "demon", "soulstone" }
local LABELS = { armor = "BUFF_ARMOR", demon = "BUFF_DEMON", soulstone = "BUFF_SOULSTONE" }
local FALLBACK_ICON = { armor = 136185, demon = 136218, soulstone = 136210 }

local function Create()
    frame = CreateFrame("Frame", "UltimateWarlockBuffs", UIParent)
    for _, k in ipairs(ORDER) do slots[k] = CreateSlot(k) end
    UC:MakeMovable(frame, M.db, function() return M.moving end)
end

local function Layout()
    if not frame then return end
    local size, gap = M.db.iconSize, 10
    frame:SetSize(size * #ORDER + gap * (#ORDER - 1), size + 16)
    local list = {}
    for _, k in ipairs(ORDER) do if slots[k]:IsShown() then list[#list + 1] = slots[k] end end
    local total = #list * size + math.max(0, #list - 1) * gap
    for i, f in ipairs(list) do
        f:SetSize(size, size)
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", frame, "TOP", -total / 2 + (i - 1) * (size + gap), 0)
    end
end

local function ArmorText(state, left)
    if state == "missing" then return true, "!" end
    if state == "on" and left and left <= M.db.warnMinutes * 60 then
        return true, left >= 60 and string.format("%dm", math.ceil(left / 60)) or string.format("%ds", math.floor(left))
    end
    return false
end

local function ItemIcon(id)
    local fn = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
    if not fn or not id then return nil end
    local ok, icon = pcall(fn, id)
    return ok and UC.Clean(icon) or nil
end

local function Update()
    if not frame then return end
    local db, Lt = M.db, UC.L
    local now = GetTime()
    if testUntil and now >= testUntil then testUntil = nil end
    local showAll = preview or testUntil ~= nil

    local armor, demon = WantedArmor(), WantedDemon()
    local states, icons = {}, {}
    icons.armor = armor and (armor.icon or UC.GetSpellIcon(armor.id))
    icons.demon = demon and demon.icon
    if showAll then
        states.armor = { true, "!" }
        states.demon = { true, "!" }
        states.soulstone = { db.soulstone, "" }
    else
        local quiet = (UC.InCombat() and not db.inCombat)
            or UC.Clean(UnitIsDeadOrGhost("player"))
            or UC.Clean(UnitOnTaxi and UnitOnTaxi("player"))
            or (UnitInVehicle and UC.Clean(UnitInVehicle("player")))
        if not quiet then
            if armor then states.armor = { ArmorText(ArmorState()) } end
            if demon and DemonMissing() then states.demon = { true, "!" } end
            local stone = SpareSoulstone()
            if stone then
                states.soulstone = { true, "" }
                icons.soulstone = ItemIcon(stone)
            end
        end
    end

    local changed = false
    for key, f in pairs(slots) do
        local st = states[key]
        local show = st and st[1]
        if show then
            if not f:IsShown() then changed = true; f.pulse:Play() end
            f.tex:SetTexture(icons[key] or FALLBACK_ICON[key])
            f.text:SetText(st[2] or "")
            if st[2] == "!" then f.text:SetTextColor(1, 0.25, 0.25) -- red: not on you at all
            else f.text:SetTextColor(1, 0.82, 0) end                -- yellow: running out
            f.label:SetText(Lt[LABELS[key]])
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
    for _, id in ipairs(def.ids or { def.id }) do if id == spellID then return true end end
    return n and def.name and n:lower() == def.name:lower()
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, unit, _, spellID)
    if event == "SPELLS_CHANGED" then
        M:ResolveSpells()
    elseif event == "PLAYER_DEAD" then
        castAt.armor = nil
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
        for _, d in ipairs(S.DEMONS) do
            local _, name = S.Known(d)
            if spellID == d.id or (n and name and n:lower() == name:lower()) then M.db.lastDemon = d.key end
        end
        if Matches(SOULSTONE_AURA, spellID, n) then castAt.soulstone = GetTime() end
    end
    Update()
end)

---------------------------------------------------------------------------
-- Module
---------------------------------------------------------------------------

-- /ulock buffs
function M:Report()
    if not self.resolved then self:ResolveSpells() end
    local Lt = UC.L
    local state, left = ArmorState()
    if state == "hidden" then UC:Print(Lt.BUFF_ARMOR .. ": " .. Lt.HIDDEN_BY_GAME)
    elseif state == "missing" then UC:Print(Lt.BUFF_ARMOR .. ": " .. Lt.BUFF_MISSING)
    else
        UC:Print(Lt.BUFF_ARMOR .. ": " .. (left and string.format(Lt.BUFF_LEFT, math.floor(left / 60), math.floor(left % 60)) or Lt.YES))
    end
    local w = WantedArmor()
    UC:Print(string.format(Lt.BUFF_SUGGEST, w and w.name or Lt.BUFF_NONE_KNOWN))
    local d = WantedDemon()
    UC:Print(string.format(Lt.BUFF_DEMON_LINE, S.HasPet() and (UC.Clean(UnitName("pet")) or "?") or Lt.BUFF_NO_DEMON,
        d and d.name or Lt.BUFF_NONE_KNOWN))
    local stock = S.Count()
    UC:Print(string.format(Lt.BUFF_SOULSTONE_LINE, stock.soulstone, SpareSoulstone() and Lt.BUFF_UNUSED or Lt.BUFF_FINE))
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
    pcall(events.RegisterUnitEvent, events, "UNIT_PET", "player")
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

UC:RegisterModule("Buffs", M, "WARLOCK")
end)
