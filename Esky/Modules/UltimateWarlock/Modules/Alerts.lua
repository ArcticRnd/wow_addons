local _, Esky = ... Esky:AddFile("UltimateWarlock", function(...) local _, ns = ...
if ns.skip then return end
-- Ultimate Warlock - Ability and proc alerts
-- Big icons when something needs a warlock's attention:
--   interrupt     your target is casting something and your Felhunter can Spell Lock it
--   nightfall     Shadow Trance (Nightfall): your next Shadow Bolt is instant
--   backlash      Backlash: your next Shadow Bolt or Incinerate is instant
--   moltencore, decimation, backdraft   newer procs, in case Forever has them
--   lifetap       your mana is low and your health isn't: Life Tap
--   healthstone   you carry a healthstone, it's ready and your health is low
--   deathcoil     Death Coil is ready and your health is low
--   funnel        your demon is low on health: Health Funnel
--   feldom        your demon died mid-fight and Fel Domination is ready
--   shadowburn    your target is nearly dead and Shadowburn is ready
--   howl, amplify ready in combat (off by default)
-- Same look and settings as the other Ultimate class modules: a row (or
-- column) of icons that pulse while ready, grey with a number while on cooldown.
--
-- WoW: Forever blocks the combat log and can hide values from addons in
-- combat ("secret" values). Everything read from the game goes through
-- UC.Clean(); when the game hides something, the addon falls back to its own
-- timers from your casts, or shows nothing rather than nag you wrongly.

local UC = UltimateCombat
local S = ns.Stock

local ABILITIES = {
    { key = "interrupt", kind = "interrupt", names = { "Spell Lock" }, petIDs = { 19244, 19647 },
      cooldown = 24, needTarget = true, iconID = 136174 },
    { key = "nightfall", kind = "proc", names = { "Shadow Trance", "Nightfall" }, auraIDs = { 17941 },
      iconID = 136223, suggestIcon = 686 },   -- shows Shadow Bolt's icon
    { key = "backlash", kind = "proc", names = { "Backlash" }, auraIDs = { 34936 },
      iconID = 236418, suggestIcon = 686 },
    { key = "moltencore", kind = "proc", names = { "Molten Core" }, auraIDs = { 47383, 71162, 71165 },
      iconID = 236546 },
    { key = "decimation", kind = "proc", names = { "Decimation" }, auraIDs = { 63165, 63167 },
      iconID = 135808, suggestIcon = 6353 },  -- Soul Fire's icon
    { key = "backdraft", kind = "proc", names = { "Backdraft" }, auraIDs = { 54274, 54276, 54277 },
      iconID = 236290 },
    { key = "lifetap", kind = "ready", id = 1454, names = { "Life Tap" },
      combatOnly = true, lowMana = "tapManaPct", highHealth = "tapHealthPct" },
    { key = "healthstone", kind = "stone", combatOnly = true, lowHealth = "stonePct", iconID = 135230 },
    { key = "deathcoil", kind = "ready", id = 6789, names = { "Death Coil" },
      cooldown = 120, combatOnly = true, needTarget = true, lowHealth = "coilPct" },
    { key = "funnel", kind = "ready", id = 755, names = { "Health Funnel" },
      combatOnly = true, petLow = "funnelPct" },
    { key = "feldom", kind = "ready", id = 18708, names = { "Fel Domination" },
      cooldown = 900, combatOnly = true, noPet = true },
    { key = "shadowburn", kind = "ready", id = 17877, names = { "Shadowburn" },
      cooldown = 15, combatOnly = true, needTarget = true, targetBelow = "burnPct" },
    { key = "howl", kind = "ready", id = 5484, names = { "Howl of Terror" },
      cooldown = 40, combatOnly = true, needTarget = true, onMe = true },
    { key = "amplify", kind = "ready", id = 18288, names = { "Amplify Curse" },
      cooldown = 180, combatOnly = true, needTarget = true },
}

local M = {
    abilities = ABILITIES,
    defaults = {
        enabled = true,
        iconSize = 52,
        spacing = 8,
        vertical = false,
        pulse = true,
        alwaysShow = false,
        hideOnCooldown = false,
        showLabels = true,
        point = { "CENTER", "CENTER", 0, 120 },
        tapManaPct = 30,     -- Life Tap only below this much mana (%)
        tapHealthPct = 60,   -- ...and above this much health (%)
        stonePct = 35,       -- healthstone only below this much health (%)
        coilPct = 40,        -- Death Coil only below this much health (%)
        funnelPct = 35,      -- Health Funnel when your demon is below this (%)
        burnPct = 20,        -- Shadowburn when the target is below this (%)
        show = { interrupt = true, nightfall = true, backlash = true, moltencore = true, decimation = true,
                 backdraft = true, lifetap = true, healthstone = true, deathcoil = true, funnel = true,
                 feldom = true, shadowburn = true, howl = false, amplify = false },
    },
}

local container
local icons = {}
local preview = false
local TEST_TIME = 8
local testUntil
local elapsedSinceUpdate = 0

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

local function L() return UC.L end

local function IDSet(...)
    local set = {}
    for i = 1, select("#", ...) do
        for _, id in ipairs(select(i, ...) or {}) do set[id] = true end
    end
    return set
end

local function HostileTarget()
    return (UC.Clean(UnitExists("target")) and UC.Clean(UnitCanAttack("player", "target"))
            and not UC.Clean(UnitIsDead("target"))) and true or false
end

-- Seconds of cooldown left: the game's answer, or our own timer from your
-- (or your demon's) last cast when the game hides it.
local function CooldownLeft(ab, now)
    if ab.kind == "stone" then
        if not ab.item then return 0 end
        local left = S.ItemCooldownLeft(ab.item)
        if left ~= nil then return left end
        return math.max(0, (ab.castAt or -1000) + 120 - now)
    end
    if ab.kind ~= "interrupt" and ab.name then
        local left = UC.GetCooldownLeft(ab.name)
        if left ~= nil then return left end
    end
    return math.max(0, (ab.castAt or -1000) + (ab.cooldown or 0) - now)
end

-- false only when the game says "not usable" (no mana, silenced...).
-- A hidden answer counts as usable: the cooldown check still applies.
local function Usable(ab)
    if not ab.name then return true end
    local usable = UC.RawSpellUsable(ab.name)
    if UC.IsSecret(usable) then return true end
    return usable and true or false
end

-- Is your target casting something you can interrupt?
-- Returns casting, secondsLeft (nil if unknown).
local function TargetCasting()
    local now = GetTime()
    local function Check(fn, notIntIndex)
        if not fn then return nil end
        local r = { pcall(fn, "target") }
        if not r[1] then return nil end
        local name = r[2]
        if UC.IsSecret(name) then return true, nil end -- something is being cast; the game won't say what
        if not name then return nil end
        local notInterruptible = r[notIntIndex + 1]
        if not UC.IsSecret(notInterruptible) and notInterruptible then return false end
        local endMS = UC.Clean(r[6])
        return true, endMS and math.max(0, endMS / 1000 - now) or nil
    end
    local casting, left = Check(UnitCastingInfo, 8)
    if casting ~= nil then return casting, left end
    casting, left = Check(UnitChannelInfo, 7)
    return casting or false, left
end

-- Is your target hitting you (its target is you)?
local function TargetOnMe()
    local ok, yes = pcall(UnitIsUnit, "targettarget", "player")
    return ok and UC.Clean(yes) and true or false
end

local function Below(pctKey, frac)
    return frac ~= nil and frac * 100 < M.db[pctKey]
end

local function Above(pctKey, frac)
    return frac ~= nil and frac * 100 > M.db[pctKey]
end

---------------------------------------------------------------------------
-- Icons
---------------------------------------------------------------------------

local function CreateIcon(parent, ability)
    local f = CreateFrame("Frame", nil, parent)
    local art = CreateFrame("Frame", nil, f)
    art:SetAllPoints()
    f.art = art

    f.tex = art:CreateTexture(nil, "ARTWORK")
    f.tex:SetAllPoints()
    f.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    -- Thin warlock-purple frame around the icon.
    f.border = art:CreateTexture(nil, "BACKGROUND")
    f.border:SetPoint("TOPLEFT", -2, 2)
    f.border:SetPoint("BOTTOMRIGHT", 2, -2)
    f.border:SetColorTexture(0.58, 0.51, 0.79, 1)

    f.cd = art:CreateFontString(nil, "OVERLAY", "NumberFontNormalHuge")
    f.cd:SetPoint("CENTER")

    -- Count in the corner: stacks, healthstones left.
    f.count = art:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    f.count:SetPoint("BOTTOMRIGHT", -3, 3)
    f.count:Hide()

    f.label = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.label:SetPoint("TOP", f, "BOTTOM", 0, -3)

    f.pulse = art:CreateAnimationGroup()
    f.pulse:SetLooping("BOUNCE")
    local a = f.pulse:CreateAnimation("Scale")
    a:SetScale(1.12, 1.12)
    a:SetDuration(0.45)
    a:SetSmoothing("IN_OUT")

    f.ability = ability
    f:Hide()
    return f
end

local LABEL_SPACE = 18

local function Layout()
    local db = M.db
    local shown = {}
    for _, f in ipairs(icons) do
        if f:IsShown() then shown[#shown + 1] = f end
        f.label:SetShown(db.showLabels)
    end
    local total = #shown * db.iconSize + math.max(0, #shown - 1) * db.spacing
    local labelSpace = db.showLabels and LABEL_SPACE or 0

    if db.vertical then
        container:SetSize(db.iconSize, math.max(total, db.iconSize))
        local y = 0
        for _, f in ipairs(shown) do
            f:ClearAllPoints()
            f:SetPoint("TOP", container, "TOP", 0, -y)
            f.label:ClearAllPoints()
            f.label:SetPoint("LEFT", f, "RIGHT", 8, 0)
            y = y + db.iconSize + db.spacing
        end
        return
    end

    container:SetSize(math.max(total, db.iconSize), db.iconSize + labelSpace * 2)
    local x = -total / 2
    for i, f in ipairs(shown) do
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", container, "TOP", x, -labelSpace)
        f.label:ClearAllPoints()
        -- names alternate below and above, so long ones don't overlap
        if i % 2 == 1 then f.label:SetPoint("TOP", f, "BOTTOM", 0, -3)
        else f.label:SetPoint("BOTTOM", f, "TOP", 0, 3) end
        x = x + db.iconSize + db.spacing
    end
end

local FALLBACK = {
    nightfall = "Shadow Trance", backlash = "Backlash", moltencore = "Molten Core",
    decimation = "Decimation", backdraft = "Backdraft",
}

local function LabelOf(ab)
    local Lt = L()
    if ab.key == "interrupt" then return Lt.AB_INTERRUPT end
    if ab.key == "healthstone" then return Lt.AB_HEALTHSTONE end
    if ab.key == "nightfall" then return Lt.AB_NIGHTFALL end
    if ab.key == "backlash" then return Lt.AB_BACKLASH end
    return ab.name or ab.auraName or (ab.id and UC.GetSpellName(ab.id)) or FALLBACK[ab.key]
        or (ab.names and ab.names[1]) or ab.key
end
M.LabelOf = LabelOf

local function IconOf(ab)
    if ab.suggestIcon then
        local icon = UC.GetSpellIcon(ab.suggestIcon)
        if icon then return icon end
    end
    if ab.kind == "stone" and ab.item then
        local fn = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
        local ok, icon = pcall(fn or function() end, ab.item)
        if ok and UC.Clean(icon) then return UC.Clean(icon) end
    end
    if ab.kind == "interrupt" and ab.pet and ab.pet.icon then return ab.pet.icon end
    return ab.icon or (ab.name and UC.GetSpellIcon(ab.name)) or (ab.id and UC.GetSpellIcon(ab.id))
        or (ab.auraIDs and UC.GetSpellIcon(ab.auraIDs[1])) or (ab.petIDs and UC.GetSpellIcon(ab.petIDs[1]))
        or ab.iconID or 134400
end
M.IconOf = IconOf

---------------------------------------------------------------------------
-- Deciding what to show (every 0.1 s)
---------------------------------------------------------------------------

-- One ability: returns show, cdText, timerText, tintRed, count.
local function Evaluate(ab, ctx)
    local db, now = M.db, ctx.now
    if ab.kind == "interrupt" then
        -- Spell Lock belongs to the Felhunter: only while one is out.
        ab.pet = ctx.hasPet and S.PetSpell(ab.names, ab.petIDs) or nil
        ab.learned = ab.pet ~= nil
    end
    if not ab.learned then return false end
    if ab.combatOnly and not ctx.inCombat then return false end
    if ab.needTarget and not ctx.hostile then return false end

    if ab.kind == "interrupt" then
        if not ctx.casting then return false end
        local left = CooldownLeft(ab, now)
        local timer = ctx.castLeft and string.format("%.1f", ctx.castLeft) or ""
        if left > 0 then
            if db.hideOnCooldown then return false end
            return true, string.format("%.0f", math.ceil(left)), "", false
        end
        return true, "", timer, false

    elseif ab.kind == "proc" then
        local state, aura = S.FindAura(ab.auraNames, ab.auraIDs)
        if state ~= "found" then return false end
        local stacks = S.Stacks(aura)
        if type(aura) == "table" and UC.Clean(aura.name) then ab.auraName = UC.Clean(aura.name) end
        local left = S.TimeLeft(aura)
        local timer = left and string.format("%d", math.ceil(left)) or ""
        return true, "", timer, false, stacks > 1 and stacks or nil

    elseif ab.kind == "stone" then
        local stock = S.Count()
        ab.item = stock.bestHealthstone
        if not ab.item or stock.healthstone <= 0 then return false end
        if not Below(ab.lowHealth, ctx.health) then return false end
        local left = CooldownLeft(ab, now)
        if left > 0 then
            if db.hideOnCooldown then return false end
            return true, string.format("%.0f", math.ceil(left)), "", false, stock.healthstone
        end
        return true, "", "", false, stock.healthstone

    elseif ab.kind == "ready" then
        if ab.lowMana and not Below(ab.lowMana, ctx.mana) then return false end
        if ab.lowHealth and not Below(ab.lowHealth, ctx.health) then return false end
        if ab.highHealth and not Above(ab.highHealth, ctx.health) then return false end
        if ab.petLow and not Below(ab.petLow, ctx.petHealth) then return false end
        if ab.noPet and ctx.hasPet then return false end
        if ab.targetBelow and not Below(ab.targetBelow, ctx.targetHealth) then return false end
        if ab.onMe and not TargetOnMe() then return false end
        if not Usable(ab) then return false end
        if CooldownLeft(ab, now) > 0 then return false end
        return true, "", ""
    end
    return false
end

local function Refresh()
    if not container then return end
    local db = M.db
    local now = GetTime()
    if testUntil and now >= testUntil then testUntil = nil end
    local showAll = preview or testUntil ~= nil

    local ctx = { now = now }
    ctx.inCombat = UC.InCombat()
    ctx.hostile = HostileTarget()
    ctx.mana = S.ManaFraction()
    ctx.health = S.HealthFraction()
    ctx.hasPet = S.HasPet()
    ctx.petHealth = S.PetHealthFraction()
    if ctx.hostile then
        ctx.casting, ctx.castLeft = TargetCasting()
        ctx.targetHealth = S.TargetHealthFraction()
    end

    local changed = false
    for _, f in ipairs(icons) do
        local ab = f.ability
        local show, cdText, timerText, tintRed, count, notReady = false, "", "", false, nil, false
        if db.show[ab.key] then
            if showAll then
                show = true
            else
                show, cdText, timerText, tintRed, count = Evaluate(ab, ctx)
                cdText, timerText = cdText or "", timerText or ""
            end
            -- "Always show" (combat only): every switched-on, learned ability
            -- stays on screen, greyed out while it can't be used. Procs only
            -- show when they happen.
            if not show and not showAll and db.alwaysShow and ctx.inCombat and ab.learned
               and (ab.kind == "ready" or ab.kind == "interrupt") then
                local left = CooldownLeft(ab, now)
                if not (db.hideOnCooldown and left > 0) then
                    show, notReady = true, true
                    cdText = left > 0 and string.format("%.0f", math.ceil(left)) or ""
                    timerText, tintRed, count = "", false, nil
                end
            end
        end

        if show then
            if not f:IsShown() then changed = true end
            f.tex:SetTexture(IconOf(ab))
            f.label:SetText(LabelOf(ab))
            f:Show()
            f:SetAlpha(notReady and 0.7 or 1)
            f.tex:SetVertexColor(1, tintRed and 0.3 or 1, tintRed and 0.3 or 1)
            f.tex:SetDesaturated(cdText ~= "" or notReady)
            if timerText ~= "" then
                f.cd:SetTextColor(1, 0.82, 0) -- yellow: time left to use it
                f.cd:SetText(timerText)
            else
                f.cd:SetTextColor(1, 1, 1)    -- white: cooldown
                f.cd:SetText(cdText)
            end
            if count and count > 0 then
                f.count:SetText(tostring(count)); f.count:Show()
            else
                f.count:Hide()
            end
            local ready = not tintRed and cdText == "" and not notReady
            if ready and db.pulse and not showAll then
                if not f.pulse:IsPlaying() then f.pulse:Play() end
            else
                f.pulse:Stop()
            end
        else
            if f:IsShown() then changed = true end
            f:Hide()
            f.pulse:Stop()
        end
    end
    if changed then Layout() end
end

local function OnUpdate(_, elapsed)
    elapsedSinceUpdate = elapsedSinceUpdate + elapsed
    if elapsedSinceUpdate < 0.1 then return end
    elapsedSinceUpdate = 0
    Refresh()
end

---------------------------------------------------------------------------
-- Spells and casts
---------------------------------------------------------------------------

function M:ResolveSpells()
    for _, ab in ipairs(ABILITIES) do
        if ab.kind == "proc" then
            -- Talent procs: always "known", they only show when the buff is there.
            ab.auraNames = S.NamesOf({ names = ab.names, ids = ab.auraIDs })
            ab.learned, ab.via = true, "aura"
        elseif ab.kind == "stone" then
            ab.learned, ab.via = true, "bags"
        elseif ab.kind == "interrupt" then
            ab.via = "pet"
            ab.idSet = IDSet(ab.petIDs)
        else
            local id, name, icon, all = UC.FindInSpellbook(S.NamesOf(ab))
            ab.spellID, ab.name, ab.icon, ab.allIDs = id, name, icon, all or {}
            ab.learned = name ~= nil
            ab.via = name and "spellbook" or nil
            ab.idSet = IDSet(ab.allIDs, { ab.id })
        end
    end
    self.resolved = true
end

local function SameName(id, name)
    if not name then return false end
    local n = UC.GetSpellName(id)
    return n ~= nil and n:lower() == name:lower()
end

function M:OnSpellCast(spellID)
    spellID = UC.Clean(spellID)
    if not spellID then return end
    local now = GetTime()
    for _, ab in ipairs(ABILITIES) do
        local name = ab.name or (ab.kind == "interrupt" and ab.names[1]) or nil
        if ab.idSet and (ab.idSet[spellID] or SameName(spellID, name)) then
            ab.castAt = now
        end
    end
    -- Eating a healthstone: its own cooldown (when the game hides item cooldowns).
    local n = UC.GetSpellName(spellID)
    if n and n:lower():find("healthstone") and not n:lower():find("create") then
        for _, ab in ipairs(ABILITIES) do if ab.kind == "stone" then ab.castAt = now end end
    end
end

-- /ulock check: which abilities were found, and how.
function M:Report()
    local Lt = L()
    if not self.resolved then self:ResolveSpells() end
    for _, ab in ipairs(ABILITIES) do
        local label = (ab.key == "interrupt" and Lt.S_AB_INTERRUPT) or LabelOf(ab)
        if ab.via == "aura" then
            UC:Print(string.format(Lt.FOUND_PROC, label))
        elseif ab.via == "bags" then
            UC:Print(string.format(Lt.FOUND_STONES, S.Count().healthstone))
        elseif ab.via == "pet" then
            local spell = S.PetSpell(ab.names, ab.petIDs)
            UC:Print(spell and string.format(Lt.FOUND_VIA, label, Lt.VIA_PET, tostring(spell.id))
                     or string.format(Lt.FOUND_NO_PET, label))
        elseif ab.learned then
            UC:Print(string.format(Lt.FOUND_VIA, label, Lt.VIA_SPELLBOOK, tostring(ab.spellID or ab.id)))
        else
            UC:Print(string.format(Lt.NOT_FOUND, label))
        end
    end
end

---------------------------------------------------------------------------
-- Module interface
---------------------------------------------------------------------------

function M:Enable()
    if not container then
        container = CreateFrame("Frame", "UltimateWarlockAlerts", UIParent)
        for _, ab in ipairs(ABILITIES) do icons[#icons + 1] = CreateIcon(container, ab) end
        UC:MakeMovable(container, self.db, function() return M.moving end)
    end
    for _, ab in ipairs(ABILITIES) do
        if self.db.show[ab.key] == nil then self.db.show[ab.key] = false end
    end
    self:ResolveSpells()
    for _, f in ipairs(icons) do f:SetSize(self.db.iconSize, self.db.iconSize) end

    if not self.watcher then
        self.watcher = CreateFrame("Frame")
        self.watcher:SetScript("OnEvent", function(_, event, unit, _, spellID)
            if event == "SPELLS_CHANGED" then
                M:ResolveSpells()
            elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
                M:OnSpellCast(spellID)
            end
        end)
    end
    self.watcher:RegisterEvent("SPELLS_CHANGED")
    -- yours and your demon's (Spell Lock's cooldown)
    self.watcher:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "pet")

    Layout()
    container:Show()
    container:SetScript("OnUpdate", OnUpdate)
end

function M:Disable()
    if self.watcher then self.watcher:UnregisterAllEvents() end
    if container then
        container:SetScript("OnUpdate", nil)
        container:Hide()
    end
end

function M:ApplySettings()
    if not container then return end
    for _, f in ipairs(icons) do f:SetSize(self.db.iconSize, self.db.iconSize) end
    Layout()
end

-- Test button: every switched-on alert for a few seconds.
function M:Test()
    if not container or not self.enabled then return end
    testUntil = GetTime() + TEST_TIME
    Refresh()
end

-- "Test all" in Ultimate Combat's settings.
function M:SetTest(on)
    if on then self:Test() else testUntil = nil; Refresh() end
end

function M:SetMoving(on)
    if not self.enabled then self.moving = false; return end
    self.moving = on and true or false
    self:SetLocked(UC.db.locked)
end

function M:SetLocked(locked)
    if not container then return end
    locked = locked and not self.moving
    preview = not locked
    container:EnableMouse(not locked)
    Refresh()
end

UC:RegisterModule("Alerts", M, "WARLOCK")
end)
