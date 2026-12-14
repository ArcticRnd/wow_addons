local _, Esky = ... Esky:AddFile("UltimateShaman", function(...) local _, ns = ...
if ns.skip then return end
-- Ultimate Shaman - Weapon imbue reminder
-- On WoW: Forever the shaman weapon imbues (Rockbiter, Flametongue,
-- Frostbrand, Windfury Weapon) last 60 minutes. This shows a big icon of the
-- imbue you want when a weapon has none, or when it is about to run out
-- (the minutes left in yellow). One icon for the main hand, and one for the
-- off hand when you hold a second weapon (not a shield or an off-hand item).
-- By default it only nags out of combat, so it never clutters a fight.
--
-- Which imbue: the one you cast last (remembered per character), or the one
-- chosen in the settings.

local UC = UltimateCombat

local IMBUES = {
    { key = "windfury",    id = 8232, names = { "Windfury Weapon" } },
    { key = "flametongue", id = 8024, names = { "Flametongue Weapon" } },
    { key = "rockbiter",   id = 8017, names = { "Rockbiter Weapon" } },
    { key = "frostbrand",  id = 8033, names = { "Frostbrand Weapon" } },
}

local M = {
    imbues = IMBUES,
    defaults = {
        enabled = true,
        iconSize = 44,
        warnMinutes = 5,     -- nag this many minutes before it runs out
        inCombat = false,    -- also show in combat
        offHand = true,      -- check the off-hand weapon too
        mainImbue = "auto",  -- "auto" (the one you cast last) or an imbue key
        offImbue = "auto",   -- "auto" (same as main hand) or an imbue key
        point = { "CENTER", "CENTER", 0, 60 },
    },
}

local frame, slots = nil, {}
local preview, testUntil = false, nil
local accum = 0

---------------------------------------------------------------------------
-- What the game says
---------------------------------------------------------------------------

local function ImbueByKey(key)
    for _, im in ipairs(IMBUES) do if im.key == key then return im end end
end

function M:ResolveSpells()
    for _, im in ipairs(IMBUES) do
        local names = { unpack(im.names) }
        local n = UC.GetSpellName(im.id)
        if n then names[#names + 1] = n end
        local id, name, icon = UC.FindInSpellbook(names)
        im.spellID, im.name, im.icon, im.learned = id, name, icon, name ~= nil
    end
    self.resolved = true
end

-- The imbue to suggest for a hand ("main" / "off"), or nil if none is known.
local function Wanted(hand)
    local db = M.db
    local choice = hand == "off" and db.offImbue or db.mainImbue
    if hand == "off" and choice == "auto" then choice = db.mainImbue end
    if choice == "auto" then choice = db.lastImbue end
    local im = choice and ImbueByKey(choice)
    if im and im.learned then return im end
    for _, x in ipairs(IMBUES) do if x.learned then return x end end
end

-- Is there a weapon in the off hand (not a shield, not a held-in-off-hand item)?
local function OffHandWeapon()
    local itemID = UC.Clean(GetInventoryItemID("player", 17))
    if not itemID then return false end
    local getInfo = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not getInfo then return false end
    local _, _, _, equipLoc = getInfo(itemID)
    equipLoc = UC.Clean(equipLoc)
    return equipLoc == "INVTYPE_WEAPON" or equipLoc == "INVTYPE_WEAPONOFFHAND"
end

local function MainHandWeapon()
    return UC.Clean(GetInventoryItemID("player", 16)) ~= nil
end

-- has, secondsLeft for both hands; nil for a hand the game hides.
local function EnchantInfo()
    if not GetWeaponEnchantInfo then return end
    local ok, hasMain, mainMS, _, _, hasOff, offMS = pcall(GetWeaponEnchantInfo)
    if not ok then return end
    local function Hand(has, ms)
        if UC.IsSecret(has) then return nil end
        ms = UC.Clean(ms)
        return has and true or false, (has and ms) and ms / 1000 or nil
    end
    local mHas, mLeft = Hand(hasMain, mainMS)
    local oHas, oLeft = Hand(hasOff, offMS)
    return mHas, mLeft, oHas, oLeft
end

-- For the scroll-to-buff module: the imbue each hand needs right now (nil if
-- that hand is fine, has no weapon, or the game hides it).
function M:Needed()
    if not self.resolved then self:ResolveSpells() end
    local warn = (self.db and self.db.warnMinutes or 5) * 60
    local mHas, mLeft, oHas, oLeft = EnchantInfo()
    local function Need(has, left)
        if has == nil then return false end
        return (not has) or (left ~= nil and left <= warn)
    end
    local main = MainHandWeapon() and Need(mHas, mLeft) and Wanted("main") or nil
    local off = self.db and self.db.offHand and OffHandWeapon() and Need(oHas, oLeft) and Wanted("off") or nil
    return main, off
end

---------------------------------------------------------------------------
-- Display
---------------------------------------------------------------------------

local function CreateSlot(hand)
    local f = CreateFrame("Frame", nil, frame)
    f.tex = f:CreateTexture(nil, "ARTWORK")
    f.tex:SetAllPoints()
    f.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local border = f:CreateTexture(nil, "BACKGROUND")
    border:SetPoint("TOPLEFT", -2, 2)
    border:SetPoint("BOTTOMRIGHT", 2, -2)
    border:SetColorTexture(0.00, 0.44, 0.87, 1)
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
    f.hand = hand
    f:Hide()
    return f
end

local function Create()
    frame = CreateFrame("Frame", "UltimateShamanImbues", UIParent)
    slots.main = CreateSlot("main")
    slots.off = CreateSlot("off")
    UC:MakeMovable(frame, M.db, function() return M.moving end)
end

local function Layout()
    if not frame then return end
    local size, gap = M.db.iconSize, 10
    frame:SetSize(size * 2 + gap, size + 16)
    local list = {}
    if slots.main:IsShown() then list[#list + 1] = slots.main end
    if slots.off:IsShown() then list[#list + 1] = slots.off end
    local total = #list * size + math.max(0, #list - 1) * gap
    for i, f in ipairs(list) do
        f:SetSize(size, size)
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", frame, "TOP", -total / 2 + (i - 1) * (size + gap), 0)
    end
end

-- One hand: show it? with what text?
local function HandState(has, left, now)
    local warn = M.db.warnMinutes * 60
    if has == nil then return false end -- hidden by the game: don't guess
    if not has then return true, "!" end
    if left and left <= warn then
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

    local states = {}
    if showAll then
        states.main = { true, "!" }
        states.off = { db.offHand, "4m" }
    else
        local quiet = (UC.InCombat() and not db.inCombat)
            or UC.Clean(UnitIsDeadOrGhost("player"))
            or UC.Clean(UnitOnTaxi and UnitOnTaxi("player"))
            or (UnitInVehicle and UC.Clean(UnitInVehicle("player")))
        if not quiet then
            local mHas, mLeft, oHas, oLeft = EnchantInfo()
            if MainHandWeapon() then states.main = { HandState(mHas, mLeft, now) } end
            if db.offHand and OffHandWeapon() then states.off = { HandState(oHas, oLeft, now) } end
        end
    end

    local changed = false
    for hand, f in pairs(slots) do
        local st = states[hand]
        local im = Wanted(hand)
        local show = st and st[1] and (im ~= nil or showAll)
        if show then
            if not f:IsShown() then changed = true; f.pulse:Play() end
            f.tex:SetTexture((im and (im.icon or UC.GetSpellIcon(im.id))) or 136018)
            f.text:SetText(st[2] or "")
            if st[2] == "!" then f.text:SetTextColor(1, 0.25, 0.25) -- red: no imbue at all
            else f.text:SetTextColor(1, 0.82, 0) end                -- yellow: running out
            f.label:SetText(hand == "main" and Lt.IMB_MAIN or Lt.IMB_OFF)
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

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, unit, _, spellID)
    if event == "SPELLS_CHANGED" then
        M:ResolveSpells()
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        spellID = UC.Clean(spellID)
        if not spellID then return end
        local n = UC.GetSpellName(spellID)
        for _, im in ipairs(IMBUES) do
            if spellID == im.id or spellID == im.spellID or (n and im.name and n:lower() == im.name:lower()) then
                M.db.lastImbue = im.key
            end
        end
    end
    Update()
end)

---------------------------------------------------------------------------
-- Module
---------------------------------------------------------------------------

-- /ush imbues
function M:Report()
    local Lt = UC.L
    local mHas, mLeft, oHas, oLeft = EnchantInfo()
    local function Line(label, has, left)
        if has == nil then return label .. ": " .. Lt.HIDDEN_BY_GAME end
        if not has then return label .. ": " .. Lt.IMB_NONE end
        return label .. ": " .. (left and string.format(Lt.IMB_LEFT, math.floor(left / 60), math.floor(left % 60)) or Lt.YES)
    end
    UC:Print(Line(Lt.IMB_MAIN, mHas, mLeft))
    if OffHandWeapon() then UC:Print(Line(Lt.IMB_OFF, oHas, oLeft)) end
    local w = Wanted("main")
    UC:Print(string.format(Lt.IMB_SUGGEST, w and w.name or Lt.IMB_NONE_KNOWN))
end

function M:ApplySettings() Layout(); Update() end

function M:Enable()
    if not frame then Create() end
    self:ResolveSpells()
    frame:Show()
    frame:SetScript("OnUpdate", OnUpdate)
    events:RegisterEvent("SPELLS_CHANGED")
    events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:RegisterEvent("PLAYER_REGEN_DISABLED")
    pcall(events.RegisterUnitEvent, events, "UNIT_INVENTORY_CHANGED", "player")
    pcall(events.RegisterEvent, events, "PLAYER_EQUIPMENT_CHANGED")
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

UC:RegisterModule("Imbues", M, "SHAMAN")
end)
