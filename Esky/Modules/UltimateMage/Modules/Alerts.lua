local _, Esky = ... Esky:AddFile("UltimateMage", function(...) local _, ns = ...
if ns.skip then return end
-- Ultimate Mage - Ability and proc alerts
-- Big icons when something needs a mage's attention:
--   interrupt       your target is casting something you can stop: Counterspell it
--   clearcasting    Clearcasting (Arcane Concentration): your next spell is free
--   missilebarrage  Missile Barrage: a fast, free Arcane Missiles
--   heatingup       Heating Up (Forever's Hot Streak) has enough stacks for a quick Pyroblast
--   fingers         Fingers of Frost: your next spells treat the target as frozen (Ice Lance it)
--   arcaneblast     Arcane Blast stacks are at the top (mana cost too), seconds left in yellow
--   evocation       Evocation is ready and your mana is low
--   managem         you carry a mana gem, it's ready and your mana is low
--   iceblock        Ice Block is ready and your health is low
--   frostnova, presence, arcanepower, combustion   ready in combat (off by default)
-- Same look and settings as Ultimate Warrior's and Ultimate Shaman's alerts:
-- a row (or column) of icons that pulse while ready, grey with a number
-- while on cooldown.
--
-- WoW: Forever blocks the combat log and can hide values from addons in
-- combat ("secret" values). Everything read from the game goes through
-- UC.Clean(); when the game hides something, the addon falls back to its own
-- timers from your casts, or shows nothing rather than nag you wrongly.

local UC = UltimateCombat
local S = ns.Stock

local ABILITIES = {
    { key = "interrupt", kind = "interrupt", id = 2139, names = { "Counterspell" },
      cooldown = 24, needTarget = true },
    { key = "clearcasting", kind = "proc", names = { "Clearcasting" }, auraIDs = { 12536, 16870 },
      iconID = 136170 },
    { key = "missilebarrage", kind = "proc", names = { "Missile Barrage" }, auraIDs = { 44401 },
      iconID = 236221, suggestIcon = 5143 },  -- shows the Arcane Missiles icon
    { key = "heatingup", kind = "stacks", names = { "Heating Up", "Hot Streak" }, auraIDs = { 48107, 48108 },
      minStacksKey = "heatStacks", iconID = 135808, suggestIcon = 11366 },  -- Pyroblast's icon
    { key = "fingers", kind = "proc", names = { "Fingers of Frost" }, auraIDs = { 44544, 74396 },
      iconID = 236227, suggestIcon = 30455 },  -- Ice Lance's icon
    { key = "arcaneblast", kind = "stacks", names = { "Arcane Blast" }, auraIDs = { 36032 },
      minStacksKey = "blastStacks", harmful = true, iconID = 135735 },
    { key = "evocation", kind = "ready", id = 12051, names = { "Evocation" },
      cooldown = 480, combatOnly = true, lowMana = "evoPct" },
    { key = "managem", kind = "gem", combatOnly = true, lowMana = "gemPct", iconID = 134104 },
    { key = "iceblock", kind = "ready", id = 11958, names = { "Ice Block" },
      cooldown = 300, combatOnly = true, lowHealth = "blockPct" },
    { key = "frostnova", kind = "ready", id = 122, names = { "Frost Nova" },
      cooldown = 25, combatOnly = true, needTarget = true, onMe = true },
    { key = "presence", kind = "ready", id = 12043, names = { "Presence of Mind" },
      cooldown = 180, combatOnly = true, needTarget = true },
    { key = "arcanepower", kind = "ready", id = 12042, names = { "Arcane Power" },
      cooldown = 180, combatOnly = true, needTarget = true },
    { key = "combustion", kind = "ready", id = 11129, names = { "Combustion" },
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
        heatStacks = 3,    -- Heating Up stacks needed (3 = a 1.5 s Pyroblast)
        blastStacks = 4,   -- Arcane Blast stacks to warn at
        evoPct = 30,       -- Evocation only below this much mana (%)
        gemPct = 60,       -- mana gem only below this much mana (%)
        blockPct = 25,     -- Ice Block only below this much health (%)
        show = { interrupt = true, clearcasting = true, missilebarrage = true, heatingup = true,
                 fingers = true, arcaneblast = true, evocation = true, managem = true, iceblock = true,
                 frostnova = false, presence = false, arcanepower = false, combustion = false },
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
-- last cast when the game hides it.
local function CooldownLeft(ab, now)
    if ab.kind == "gem" then
        if not ab.item then return 0 end
        local left = S.ItemCooldownLeft(ab.item)
        if left ~= nil then return left end
        return math.max(0, (ab.castAt or -1000) + 120 - now)
    end
    if not ab.name then return 0 end
    local left = UC.GetCooldownLeft(ab.name)
    if left ~= nil then return left end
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
    -- UnitCastingInfo: name, text, texture, start, end, tradeskill, castID, notInterruptible
    local casting, left = Check(UnitCastingInfo, 8)
    if casting ~= nil then return casting, left end
    -- UnitChannelInfo: name, text, texture, start, end, tradeskill, notInterruptible
    casting, left = Check(UnitChannelInfo, 7)
    return casting or false, left
end

-- Is your target hitting you (its target is you)?
local function TargetOnMe()
    local ok, yes = pcall(UnitIsUnit, "targettarget", "player")
    return ok and UC.Clean(yes) and true or false
end

local function Fraction(pctKey, frac)
    return frac ~= nil and frac * 100 < M.db[pctKey]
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

    -- Thin mage-blue frame around the icon.
    f.border = art:CreateTexture(nil, "BACKGROUND")
    f.border:SetPoint("TOPLEFT", -2, 2)
    f.border:SetPoint("BOTTOMRIGHT", 2, -2)
    f.border:SetColorTexture(0.41, 0.80, 0.94, 1)

    f.cd = art:CreateFontString(nil, "OVERLAY", "NumberFontNormalHuge")
    f.cd:SetPoint("CENTER")

    -- Count in the corner: stacks, charges, mana gems left.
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
    clearcasting = "Clearcasting", missilebarrage = "Missile Barrage", heatingup = "Heating Up",
    fingers = "Fingers of Frost", arcaneblast = "Arcane Blast",
}

local function LabelOf(ab)
    local Lt = L()
    if ab.key == "interrupt" then return Lt.AB_INTERRUPT end
    if ab.key == "managem" then return Lt.AB_MANAGEM end
    if ab.key == "heatingup" then return Lt.AB_PYRO end
    return ab.name or ab.auraName or (ab.id and UC.GetSpellName(ab.id)) or FALLBACK[ab.key]
        or (ab.names and ab.names[1]) or ab.key
end
M.LabelOf = LabelOf

local function IconOf(ab)
    if ab.suggestIcon then
        local icon = UC.GetSpellIcon(ab.suggestIcon)
        if icon then return icon end
    end
    if ab.kind == "gem" and ab.item then
        local fn = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
        local ok, icon = pcall(fn or function() end, ab.item)
        if ok and UC.Clean(icon) then return UC.Clean(icon) end
    end
    return ab.icon or (ab.name and UC.GetSpellIcon(ab.name)) or (ab.id and UC.GetSpellIcon(ab.id))
        or (ab.auraIDs and UC.GetSpellIcon(ab.auraIDs[1])) or ab.iconID or 134400
end
M.IconOf = IconOf

---------------------------------------------------------------------------
-- Deciding what to show (every 0.1 s)
---------------------------------------------------------------------------

-- One ability: returns show, cdText, timerText, tintRed, count.
local function Evaluate(ab, ctx)
    local db, now = M.db, ctx.now
    if not ab.learned then return false end
    if ab.combatOnly and not ctx.inCombat then return false end
    if ab.needTarget and not ctx.hostile then return false end

    if ab.kind == "interrupt" then
        if not ctx.casting then return false end
        local left = CooldownLeft(ab, now)
        local timer = ctx.castLeft and string.format("%.1f", ctx.castLeft) or ""
        local far = UC.InMeleeRange(ab.name) == false -- (any spell's range check works)
        if left > 0 then
            if db.hideOnCooldown then return false end
            return true, string.format("%.0f", math.ceil(left)), "", far
        end
        return true, "", timer, far

    elseif ab.kind == "proc" or ab.kind == "stacks" then
        local state, aura = S.FindAura(ab.auraNames, ab.auraIDs, ab.harmful)
        if state ~= "found" then return false end
        local stacks = S.Stacks(aura)
        if ab.minStacksKey and stacks < db[ab.minStacksKey] then return false end
        if type(aura) == "table" and UC.Clean(aura.name) then ab.auraName = UC.Clean(aura.name) end
        local left = S.TimeLeft(aura)
        local timer = left and string.format("%d", math.ceil(left)) or ""
        return true, "", timer, false, stacks > 1 and stacks or nil

    elseif ab.kind == "gem" then
        local stock = S.Count()
        ab.item = stock.bestGem
        if not ab.item or stock.gem <= 0 then return false end
        if not Fraction(ab.lowMana, ctx.mana) then return false end
        local left = CooldownLeft(ab, now)
        if left > 0 then
            if db.hideOnCooldown then return false end
            return true, string.format("%.0f", math.ceil(left)), "", false, stock.gem
        end
        return true, "", "", false, stock.gem

    elseif ab.kind == "ready" then
        if ab.lowMana and not Fraction(ab.lowMana, ctx.mana) then return false end
        if ab.lowHealth and not Fraction(ab.lowHealth, ctx.health) then return false end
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
    if ctx.hostile then
        ctx.casting, ctx.castLeft = TargetCasting()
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
        if ab.kind == "proc" or ab.kind == "stacks" then
            -- Talent procs: always "known", they only show when the buff is there.
            ab.auraNames = S.NamesOf({ names = ab.names, ids = ab.auraIDs })
            ab.learned, ab.via = true, "aura"
        elseif ab.kind == "gem" then
            ab.learned, ab.via = true, "bags"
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
        if ab.idSet and (ab.idSet[spellID] or SameName(spellID, ab.name)) then
            ab.castAt = now
        end
    end
    -- Using a mana gem: its own cooldown (when the game hides item cooldowns).
    local n = UC.GetSpellName(spellID)
    if n and n:lower():find("restore mana") then
        for _, ab in ipairs(ABILITIES) do if ab.kind == "gem" then ab.castAt = now end end
    end
end

-- /umage check: which abilities were found, and how.
function M:Report()
    local Lt = L()
    for _, ab in ipairs(ABILITIES) do
        local label = (ab.key == "interrupt" and Lt.S_AB_INTERRUPT) or (ab.key == "heatingup" and Lt.S_AB_HEATINGUP)
            or LabelOf(ab)
        if ab.via == "aura" then
            UC:Print(string.format(Lt.FOUND_PROC, label))
        elseif ab.via == "bags" then
            local stock = S.Count()
            UC:Print(string.format(Lt.FOUND_GEMS, stock.gem))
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
        container = CreateFrame("Frame", "UltimateMageAlerts", UIParent)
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
    self.watcher:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")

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

UC:RegisterModule("Alerts", M, "MAGE")
end)
