local _, Esky = ... Esky:AddFile("UltimateShaman", function(...) local _, ns = ...
if ns.skip then return end
-- Ultimate Shaman - Ability alerts
-- Big icons when something needs a shaman's attention:
--   interrupt    your target is casting something you can stop: Earth Shock it
--   purge        your target has a magic buff you can rip off (count = how many)
--   flameshock   your Flame Shock is missing on your target (or about to drop)
--   stormstrike  Stormstrike is ready and you're in melee range
--   lavaburst    Lava Burst is ready and your Flame Shock is on the target
--   maelstrom    Maelstrom Weapon has enough stacks for a quick Lightning Bolt
--   shield       no Lightning Shield / Water Shield on you
--   riptide, farseer, manatide   cooldowns ready in combat (off by default)
-- Same look and settings as Ultimate Warrior's alerts: a row (or column) of
-- icons that pulse while ready, grey with a number while on cooldown.
--
-- WoW: Forever blocks the combat log and can hide values from addons in
-- combat ("secret" values). Everything read from the game goes through
-- UC.Clean(); when the game hides something, the addon falls back to its own
-- timers from your casts, or shows nothing rather than nag you wrongly.

local UC = UltimateCombat

local SHOCK_CD = 6 -- shocks share a 6 second cooldown

-- Every rank, so the addon can tell its own casts and debuffs apart.
local FLAME_SHOCK_IDS = { 8050, 8052, 8053, 10447, 10448, 29228 }
local LIGHTNING_SHIELD_IDS = { 324, 325, 905, 945, 8134, 10431, 10432 }
local WATER_SHIELD_IDS = { 52127, 52129, 52131, 52134, 52136, 52138, 24398, 33736 }
local MAELSTROM_IDS = { 53817, 408505, 51530 }

local ABILITIES = {
    { key = "interrupt", kind = "interrupt", id = 8042, names = { "Earth Shock" },
      shock = true, cooldown = SHOCK_CD, needTarget = true },
    { key = "purge", kind = "purge", id = 370, names = { "Purge" }, needTarget = true },
    { key = "flameshock", kind = "dot", id = 8050, names = { "Flame Shock" }, debuffIDs = FLAME_SHOCK_IDS,
      duration = 12, shock = true, cooldown = SHOCK_CD, combatOnly = true, needTarget = true },
    { key = "stormstrike", kind = "ready", id = 17364, names = { "Stormstrike" },
      cooldown = 8, combatOnly = true, needTarget = true, melee = true },
    { key = "lavaburst", kind = "ready", id = 51505, names = { "Lava Burst" },
      cooldown = 10, combatOnly = true, needTarget = true, needFlameShock = true },
    { key = "maelstrom", kind = "maelstrom", id = 53817, names = { "Maelstrom Weapon" },
      auraIDs = MAELSTROM_IDS, passive = true, iconID = 136048 },
    { key = "shield", kind = "shield", id = 324, names = { "Lightning Shield" } },
    { key = "riptide", kind = "ready", id = 61295, names = { "Riptide" }, cooldown = 6, combatOnly = true },
    { key = "farseer", kind = "ready", names = { "Rage of the Farseer" },
      cooldown = 180, combatOnly = true, needTarget = true },
    { key = "manatide", kind = "ready", id = 16190, names = { "Mana Tide Totem" },
      cooldown = 300, combatOnly = true, lowMana = true },
}

-- The shields you might wear (one at a time on Forever).
local SHIELDS = {
    { key = "lightning", id = 324, names = { "Lightning Shield" }, ids = LIGHTNING_SHIELD_IDS },
    { key = "water", id = 52127, names = { "Water Shield" }, ids = WATER_SHIELD_IDS },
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
        shieldInCombat = false,   -- nag about a missing shield in combat too
        flameRefresh = 2,         -- seconds before Flame Shock drops to start nagging
        maelstromStacks = 5,      -- Maelstrom Weapon stacks needed to show
        manaTidePct = 50,         -- Mana Tide only shows below this much mana (%)
        show = { interrupt = true, purge = true, flameshock = true, stormstrike = true,
                 lavaburst = true, maelstrom = true, shield = true,
                 riptide = false, farseer = false, manatide = false },
    },
}

local container
local icons = {}
local preview = false
local TEST_TIME = 8
local testUntil
local elapsedSinceUpdate = 0
local shockCastAt = -100
local lastShield            -- key of the shield you cast last ("lightning" / "water")
local lastShieldAt = -1000
local SHIELD_TRUST = 600    -- seconds your own shield cast is believed when buffs are hidden
local dotUntil = {}         -- target key -> time your Flame Shock runs out (own tracking)
local dotCastKey, dotCastAt

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

local function L() return UC.L end

-- Names to look for: the English ones plus the client's own from the ID.
local function NamesOf(def)
    local list = {}
    for _, n in ipairs(def.names or {}) do list[#list + 1] = n end
    if def.id then
        local n = UC.GetSpellName(def.id)
        if n then list[#list + 1] = n end
    end
    return list
end

local function IDSet(...)
    local set = {}
    for i = 1, select("#", ...) do
        for _, id in ipairs(select(i, ...) or {}) do set[id] = true end
    end
    return set
end

-- A key for your target: its GUID, or its name when the game hides the GUID.
local function TargetKey()
    local g = UC.Clean(UnitGUID and UnitGUID("target"))
    if g then return g end
    local n = UC.Clean(UnitName("target"))
    return n and ("name:" .. n) or nil
end

local function HostileTarget()
    return (UC.Clean(UnitExists("target")) and UC.Clean(UnitCanAttack("player", "target"))
            and not UC.Clean(UnitIsDead("target"))) and true or false
end

-- Seconds of cooldown left: the game's answer, or our own timer from your
-- last cast when the game hides it.
local function CooldownLeft(ab, now)
    if not ab.name then return 0 end
    local left = UC.GetCooldownLeft(ab.name)
    if left ~= nil then return left end
    local castAt = ab.castAt or -100
    if ab.shock and shockCastAt > castAt then castAt = shockCastAt end
    return math.max(0, castAt + (ab.cooldown or 0) - now)
end

-- false only when the game says "not usable" (no mana, wrong form...).
-- A hidden answer counts as usable: the cooldown check still applies.
local function Usable(ab)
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

-- How many magic buffs your target has (nil = the game hides them).
local function TargetMagicBuffs()
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        local n = 0
        for i = 1, 40 do
            local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "target", i, "HELPFUL")
            if not ok or UC.IsSecret(a) then return nil end
            if a == nil then return n end
            local okD, d = pcall(function() return a.dispelName end)
            d = okD and UC.Clean(d) or nil
            if d == "Magic" then n = n + 1 end
        end
        return n
    elseif UnitBuff then
        local n = 0
        for i = 1, 40 do
            local ok, name, _, _, dtype = pcall(UnitBuff, "target", i)
            if not ok or UC.IsSecret(name) then return nil end
            if not name then return n end
            if UC.Clean(dtype) == "Magic" then n = n + 1 end
        end
        return n
    end
end

-- Your Flame Shock on the target: "found", aura | "absent" | "hidden".
local function ScanTargetDot(ab)
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return "hidden" end
    local ids, lname = ab.debuffSet, ab.name and ab.name:lower()
    for i = 1, 40 do
        local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "target", i, "HARMFUL|PLAYER")
        if not ok or UC.IsSecret(a) then return "hidden" end
        if a == nil then return "absent" end
        local okI, id = pcall(function() return a.spellId end)
        local okN, n = pcall(function() return a.name end)
        id, n = okI and UC.Clean(id) or nil, okN and UC.Clean(n) or nil
        if (id and ids[id]) or (lname and type(n) == "string" and n:lower() == lname) then
            return "found", a
        end
    end
    return "absent"
end

-- Seconds left of your Flame Shock on the target (0 = not on it).
local function DotLeft(ab, now)
    local key = TargetKey()
    local state, aura = ScanTargetDot(ab)
    if state == "found" then
        local exp = UC.Clean(aura.expirationTime)
        if key then dotUntil[key] = (exp and exp > 0) and exp or (now + (ab.duration or 12)) end
        return key and (dotUntil[key] - now) or (ab.duration or 12)
    end
    if not key then return 0 end
    if state == "absent" then
        -- Just cast: the debuff can take a moment to show up.
        if dotCastKey == key and dotCastAt and now - dotCastAt < 1 then
            return math.max(0, (dotUntil[key] or now) - now)
        end
        dotUntil[key] = nil
        return 0
    end
    -- Hidden: trust your own casts.
    local untilT = dotUntil[key]
    return untilT and math.max(0, untilT - now) or 0
end

-- Your shield: "on", "missing" or "unknown"; and the shield to suggest.
local function ShieldState(now)
    local anyHidden, known = false, {}
    for _, s in ipairs(SHIELDS) do
        if s.learned then
            known[#known + 1] = s
            local state = UC.FindPlayerAura(s.name, s.ids)
            if state == "found" then return "on", s end
            if state == "hidden" then anyHidden = true end
        end
    end
    if #known == 0 then return "unknown" end
    local suggest
    for _, s in ipairs(known) do if s.key == lastShield then suggest = s end end
    -- Nobody told us: Water Shield if you have it (it's a healer's pick), else Lightning.
    if not suggest then
        for _, s in ipairs(known) do if s.key == "water" then suggest = s end end
    end
    suggest = suggest or known[1]
    if anyHidden then
        if now - lastShieldAt < SHIELD_TRUST then return "on", suggest end
        return "unknown", suggest
    end
    return "missing", suggest
end

-- For the scroll-to-buff module: "on" / "missing" / "unknown", and the shield to cast.
function M:ShieldState()
    if not self.resolved then self:ResolveSpells() end
    return ShieldState(GetTime())
end

local function ManaFraction()
    local cur = UC.Clean(UnitPower("player", 0))
    local max = UC.Clean(UnitPowerMax("player", 0))
    if not cur or not max or max <= 0 then return nil end
    return cur / max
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

    -- Thin shaman-blue frame around the icon.
    f.border = art:CreateTexture(nil, "BACKGROUND")
    f.border:SetPoint("TOPLEFT", -2, 2)
    f.border:SetPoint("BOTTOMRIGHT", 2, -2)
    f.border:SetColorTexture(0.00, 0.44, 0.87, 1)

    f.cd = art:CreateFontString(nil, "OVERLAY", "NumberFontNormalHuge")
    f.cd:SetPoint("CENTER")

    -- Count in the corner: magic buffs to Purge, Maelstrom stacks.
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

local function LabelOf(ab)
    local Lt = L()
    if ab.key == "interrupt" then return Lt.AB_INTERRUPT end
    if ab.key == "shield" then return Lt.AB_SHIELD end
    return ab.name or UC.GetSpellName(ab.id or 0) or (ab.names and ab.names[1]) or ab.key
end

local function IconOf(ab)
    if ab.key == "shield" and ab.suggest then
        return UC.GetSpellIcon(ab.suggest.name or ab.suggest.id) or 136051
    end
    return ab.icon or (ab.name and UC.GetSpellIcon(ab.name)) or (ab.id and UC.GetSpellIcon(ab.id))
        or ab.iconID or 134400
end

---------------------------------------------------------------------------
-- Deciding what to show (every 0.1 s)
---------------------------------------------------------------------------

-- One ability: returns show, cdText, timerText, tintRed, count, notReady.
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

    elseif ab.kind == "purge" then
        local n = ctx.magicBuffs
        if not n or n <= 0 or not Usable(ab) then return false end
        return true, "", "", UC.InMeleeRange(ab.name) == false, n

    elseif ab.kind == "dot" then
        local left = ctx.dotLeft or 0
        if left > db.flameRefresh then return false end
        local cd = CooldownLeft(ab, now)
        local timer = left > 0 and string.format("%d", math.ceil(left)) or ""
        if cd > 0 then
            if db.hideOnCooldown then return false end
            return true, string.format("%.0f", math.ceil(cd)), "", false
        end
        return true, "", timer, UC.InMeleeRange(ab.name) == false

    elseif ab.kind == "ready" then
        if ab.needFlameShock and ctx.flameKnown and (ctx.dotLeft or 0) <= 0 then return false end
        if ab.lowMana then
            local frac = ManaFraction()
            if not frac or frac * 100 >= db.manaTidePct then return false end
        end
        if ab.melee and UC.InMeleeRange(ab.name) == false then return false end
        if not Usable(ab) then return false end
        if CooldownLeft(ab, now) > 0 then return false end
        return true, "", ""

    elseif ab.kind == "maelstrom" then
        local state, aura = UC.FindPlayerAura(ab.name or ab.names[1], ab.auraIDs)
        if state ~= "found" or type(aura) ~= "table" then return false end
        local stacks = UC.Clean(aura.applications) or UC.Clean(aura.count) or 1
        if stacks < db.maelstromStacks then return false end
        local exp = UC.Clean(aura.expirationTime)
        local timer = (exp and exp > now) and string.format("%d", math.ceil(exp - now)) or ""
        return true, "", timer, false, stacks

    elseif ab.kind == "shield" then
        if ctx.inCombat and not db.shieldInCombat then return false end
        if ctx.dead or ctx.mounted then return false end
        local state, suggest = ShieldState(now)
        ab.suggest = suggest
        return state == "missing"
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
    ctx.dead = UC.Clean(UnitIsDeadOrGhost("player")) and true or false
    ctx.mounted = UC.Clean(IsMounted and IsMounted()) and true or false
    if ctx.hostile then
        ctx.casting, ctx.castLeft = TargetCasting()
        if db.show.purge then ctx.magicBuffs = TargetMagicBuffs() end
    end
    local flame
    for _, ab in ipairs(ABILITIES) do if ab.key == "flameshock" then flame = ab end end
    ctx.flameKnown = flame and flame.learned
    if ctx.hostile and ctx.flameKnown then ctx.dotLeft = DotLeft(flame, now) end

    local changed = false
    for _, f in ipairs(icons) do
        local ab = f.ability
        local show, cdText, timerText, tintRed, count, notReady = false, "", "", false, nil, false
        if db.show[ab.key] then
            if showAll then
                show = true
                if ab.key == "shield" then ab.suggest = select(2, ShieldState(now)) end
            else
                show, cdText, timerText, tintRed, count = Evaluate(ab, ctx)
                cdText, timerText = cdText or "", timerText or ""
            end
            -- "Always show" (combat only): every switched-on, learned ability
            -- stays on screen, greyed out while it can't be used.
            if not show and not showAll and db.alwaysShow and ctx.inCombat and ab.learned
               and ab.kind ~= "shield" and ab.kind ~= "maelstrom" then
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
        local id, name, icon, all = UC.FindInSpellbook(NamesOf(ab))
        ab.spellID, ab.name, ab.icon, ab.allIDs = id, name, icon, all or {}
        ab.learned = name ~= nil
        ab.via = name and "spellbook" or nil
        if not ab.learned and ab.passive then
            -- Talents like Maelstrom Weapon aren't always in the spellbook:
            -- treat them as known, they only show when the buff is there.
            ab.learned, ab.name = true, UC.GetSpellName(ab.id) or ab.names[1]
            ab.via = "spellID"
        end
        ab.idSet = IDSet(ab.allIDs, ab.debuffIDs, { ab.id })
        if ab.debuffIDs then ab.debuffSet = IDSet(ab.debuffIDs, ab.allIDs) end
    end
    local any = false
    for _, s in ipairs(SHIELDS) do
        local id, name = UC.FindInSpellbook(NamesOf(s))
        s.spellID, s.name, s.learned = id, name or s.names[1], name ~= nil
        s.idSet = IDSet(s.ids, { id })
        if s.learned then any = true end
    end
    for _, ab in ipairs(ABILITIES) do
        if ab.key == "shield" then ab.learned = any end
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
            if ab.shock then shockCastAt = now end
            if ab.kind == "dot" then
                local key = TargetKey()
                if key then
                    dotUntil[key] = now + (ab.duration or 12)
                    dotCastKey, dotCastAt = key, now
                end
            end
        end
    end
    -- Earth / Frost Shock also start the shared shock cooldown.
    local n = UC.GetSpellName(spellID)
    if n then
        for _, id in ipairs({ 8042, 8056 }) do
            if SameName(id, n) then shockCastAt = now end
        end
    end
    for _, s in ipairs(SHIELDS) do
        if s.idSet and (s.idSet[spellID] or SameName(spellID, s.name)) then
            lastShield, lastShieldAt = s.key, now
            M.db.lastShield = s.key
        end
    end
end

-- /ush check: which abilities were found, and how.
function M:Report()
    local Lt = L()
    for _, ab in ipairs(ABILITIES) do
        local label = LabelOf(ab)
        if ab.key == "shield" then
            for _, s in ipairs(SHIELDS) do
                if s.learned then
                    UC:Print(string.format(Lt.FOUND_VIA, s.name, Lt.VIA_SPELLBOOK, tostring(s.spellID)))
                else
                    UC:Print(string.format(Lt.NOT_FOUND, s.name))
                end
            end
        elseif ab.learned then
            UC:Print(string.format(Lt.FOUND_VIA, label,
                ab.via == "spellbook" and Lt.VIA_SPELLBOOK or Lt.VIA_SPELLID, tostring(ab.spellID or ab.id)))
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
        container = CreateFrame("Frame", "UltimateShamanAlerts", UIParent)
        for _, ab in ipairs(ABILITIES) do icons[#icons + 1] = CreateIcon(container, ab) end
        UC:MakeMovable(container, self.db, function() return M.moving end)
    end
    for _, ab in ipairs(ABILITIES) do
        if self.db.show[ab.key] == nil then self.db.show[ab.key] = false end
    end
    lastShield = self.db.lastShield
    self:ResolveSpells()
    for _, f in ipairs(icons) do f:SetSize(self.db.iconSize, self.db.iconSize) end

    if not self.watcher then
        self.watcher = CreateFrame("Frame")
        self.watcher:SetScript("OnEvent", function(_, event, unit, _, spellID)
            if event == "SPELLS_CHANGED" then
                M:ResolveSpells()
            elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
                M:OnSpellCast(spellID)
            elseif event == "PLAYER_DEAD" then
                lastShieldAt = -1000
            end
        end)
    end
    self.watcher:RegisterEvent("SPELLS_CHANGED")
    self.watcher:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    self.watcher:RegisterEvent("PLAYER_DEAD")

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

UC:RegisterModule("Alerts", M, "SHAMAN")
end)
