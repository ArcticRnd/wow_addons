local _, Esky = ... Esky:AddFile("RageAdvisor", function(...) -- Rage Advisor: Core
-- Tells a warrior which button to smash right now: Overpower after a dodge,
-- Execute when the target is nearly dead, Revenge after a block/dodge/parry,
-- interrupts when the target starts casting, and so on.
--
-- How it knows (and what it deliberately does NOT use):
--  * NO combat log. Registering COMBAT_LOG_EVENT_UNFILTERED is forbidden on
--    Midnight-era clients (WoW Forever included) and pops the "blocked action"
--    error. Instead we ask the game the same question the action bar asks:
--    "is this spell usable right now?" (C_Spell.IsSpellUsable / IsUsableSpell).
--    On classic style clients Overpower, Revenge and Execute only light up when
--    their trigger has happened, which is exactly the signal we want.
--  * On retail, Overpower/Revenge are always usable, so there we only suggest
--    them while Blizzard's own spell alert glow is showing for them.
--  * Midnight "secret values": rage, target health and cooldowns can be hidden
--    from addons in combat. Every read goes through issecretvalue() and we just
--    skip a check we can't make, rather than guessing.
--  * Cooldowns: when the game won't tell us, we remember when YOU cast the
--    spell (your own casts are never secret) and use its normal cooldown.
--  * Target casting: UNIT_SPELLCAST_START/STOP events for "target". We don't
--    need to read the cast itself, just that it started.

local ADDON, ns = ...

local issecret = issecretvalue or function() return false end
local GOLD = "|cffffd100"
ns.GOLD = GOLD
ns.PREFIX = GOLD .. "Rage Advisor:|r "

local function Print(msg) print(ns.PREFIX .. msg) end
ns.Print = Print

local IS_RETAIL = WOW_PROJECT_ID == WOW_PROJECT_MAINLINE
ns.IS_RETAIL = IS_RETAIL

local db

local function Dbg(msg)
    if db and db.debug then print("|cff9d9d9d[Rage Advisor debug]|r " .. msg) end
end
ns.Dbg = Dbg

-------------------------------------------------------------------------------
-- Saved settings
-------------------------------------------------------------------------------

ns.DEFAULTS = {
    enabled        = true,
    showIcon       = true,     -- the big advisor icon
    iconSize       = 56,
    showNext       = true,     -- small icons for the 2nd and 3rd suggestion
    showText       = true,     -- spell name / hint under the icon
    locked         = false,
    barGlow        = true,     -- pulse the matching action bar button
    sound          = true,     -- ping when Overpower/Execute/interrupt pops
    onlyInCombat   = false,    -- hide unless in combat or targeting something hostile
    stanceHints    = true,     -- "Battle Stance!" when the stance is what's stopping you
    rageDump       = 60,       -- suggest Heroic Strike at this much rage or more (0 = never)
    executePct     = 20,
    showMinimap    = true,
    iconPos        = nil,      -- { point, relPoint, x, y }
    rules          = {},       -- [ruleKey] = false to switch a suggestion off
    debug          = false,
}

local function ApplyDefaults(target, defaults)
    for k, v in pairs(defaults) do
        if target[k] == nil and v ~= nil then
            target[k] = (type(v) == "table") and CopyTable(v) or v
        end
    end
end

-------------------------------------------------------------------------------
-- Safe API wrappers (new C_ APIs on retail/Forever, old globals as fallback)
-------------------------------------------------------------------------------

local function Readable(...)
    for i = 1, select("#", ...) do
        if issecret((select(i, ...))) then return false end
    end
    return true
end
ns.Readable = Readable

-- Returns false if the call errored or any return value is secret,
-- otherwise true followed by the real return values.
local function CheckResults(ok, ...)
    if not ok then return false end
    if not Readable(...) then return false end
    return true, ...
end

local function SafeCall(fn, ...)
    if type(fn) ~= "function" then return false end
    return CheckResults(pcall(fn, ...))
end
ns.SafeCall = SafeCall

-- name, icon, spellID for a spell the player knows (by name or id)
function ns.SpellInfo(spell)
    if not spell then return end
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, spell)
        if ok and type(info) == "table" and Readable(info.name, info.iconID) and info.name then
            return info.name, info.iconID, info.spellID
        end
    end
    if GetSpellInfo then
        local ok, name, _, icon, _, _, _, id = SafeCall(GetSpellInfo, spell)
        if ok and name then return name, icon, id end
    end
end

-- usable, notEnoughRage. nil if the game won't say.
local function IsUsable(name)
    if C_Spell and C_Spell.IsSpellUsable then
        local ok, usable, noMana = SafeCall(C_Spell.IsSpellUsable, name)
        if ok then return usable and true or false, noMana and true or false end
    end
    if IsUsableSpell then
        local ok, usable, noMana = SafeCall(IsUsableSpell, name)
        if ok then return usable and true or false, noMana and true or false end
    end
    return nil
end
ns.IsUsable = IsUsable

-- Remaining cooldown in seconds (ignoring the global cooldown), or nil if secret.
local function CooldownLeft(name)
    local start, duration
    if C_Spell and C_Spell.GetSpellCooldown then
        local ok, info = pcall(C_Spell.GetSpellCooldown, name)
        if ok and type(info) == "table" and Readable(info.startTime, info.duration) then
            start, duration = info.startTime, info.duration
        end
    elseif GetSpellCooldown then
        local ok, s, d = SafeCall(GetSpellCooldown, name)
        if ok then start, duration = s, d end
    end
    if not start or not duration then return nil end
    if duration <= 1.5 then return 0 end -- just the GCD
    return math.max(0, start + duration - GetTime())
end

-- Blizzard's own "this just procced" spell alert (retail, maybe Forever)
local function IsOverlayed(spellID)
    if not spellID then return false end
    local fn = (C_SpellActivationOverlay and C_SpellActivationOverlay.IsSpellOverlayed) or IsSpellOverlayed
    local ok, on = SafeCall(fn, spellID)
    return ok and on and true or false
end

local function IsQueued(name)
    local fn = (C_Spell and C_Spell.IsCurrentSpell) or IsCurrentSpell
    local ok, on = SafeCall(fn, name)
    return ok and on and true or false
end

local function PlayerRage()
    local ok, rage = SafeCall(UnitPower, "player", 1) -- 1 = Rage
    if ok then return rage end
end
ns.PlayerRage = PlayerRage

local function TargetHealthPct()
    if not UnitExists("target") then return nil end
    local ok, hp, maxHp = SafeCall(function() return UnitHealth("target"), UnitHealthMax("target") end)
    if ok and hp and maxHp and maxHp > 0 then return hp / maxHp * 100 end
end
ns.TargetHealthPct = TargetHealthPct

local function HostileTarget()
    local ok, exists, canAttack, dead = SafeCall(function()
        return UnitExists("target"), UnitCanAttack("player", "target"), UnitIsDeadOrGhost("target")
    end)
    if not ok then return UnitExists("target") end -- best guess
    return exists and canAttack and not dead
end

local function InCombat()
    return InCombatLockdown() or UnitAffectingCombat("player")
end

local function HasBuff(name)
    if C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
        local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", name, "HELPFUL")
        if ok then
            if aura == nil then return false end
            if type(aura) == "table" then return true end
        end
    end
    if AuraUtil and AuraUtil.FindAuraByName then
        local ok, found = pcall(AuraUtil.FindAuraByName, name, "player", "HELPFUL")
        if ok and Readable(found) then return found ~= nil end
    end
    if UnitBuff then
        for i = 1, 40 do
            local ok, n = SafeCall(UnitBuff, "player", i)
            if not ok then return nil end
            if not n then return false end
            if n == name then return true end
        end
        return false
    end
    return nil
end

-------------------------------------------------------------------------------
-- Stances (classic style clients only care about these)
-------------------------------------------------------------------------------

ns.STANCE_ICONS = {
    Battle    = "Interface\\Icons\\Ability_Warrior_OffensiveStance",
    Defensive = "Interface\\Icons\\Ability_Warrior_DefensiveStance",
    Berserker = "Interface\\Icons\\Ability_Racial_Avatar",
}

-- "Battle", "Defensive", "Berserker" or nil
local function CurrentStance()
    if not GetShapeshiftForm then return nil end
    local ok, form = SafeCall(GetShapeshiftForm)
    if not ok or not form or form == 0 then return nil end
    local ok2, _, _, _, spellID = SafeCall(GetShapeshiftFormInfo, form)
    local name = ok2 and spellID and ns.SpellInfo(spellID)
    if name then
        for key in pairs(ns.STANCE_ICONS) do
            if name:find(key) then return key end
        end
    end
    -- Classic order fallback
    return ({ "Battle", "Defensive", "Berserker" })[form]
end
ns.CurrentStance = CurrentStance

local function StanceOK(rule, stance)
    if IS_RETAIL or not rule.stances or not stance then return true end
    for _, s in ipairs(rule.stances) do
        if s == stance then return true end
    end
    return false
end

-------------------------------------------------------------------------------
-- Cast tracking (for cooldowns the game keeps secret)
-------------------------------------------------------------------------------

local lastCast = {}          -- [spellName] = GetTime()
local targetCasting = false  -- target has a cast or channel going
local targetCastInterruptible = true

local function TrackedCooldownLeft(rule, name)
    local real = CooldownLeft(name)
    if real then return real end
    local t = lastCast[name]
    if t and rule.cd then return math.max(0, t + rule.cd - GetTime()) end
    return 0
end

-------------------------------------------------------------------------------
-- The rules, highest priority first. Each rule can return:
--   nil                      nothing to suggest
--   "go"                     smash it now
--   "rage"                   it's up but you're short on rage (icon goes blue)
--   "stance", stanceKey      it's up but you're in the wrong stance
-------------------------------------------------------------------------------

local function Ready(rule, name)
    local usable, noMana = IsUsable(name)
    if usable == nil then return nil end
    if rule.cd and TrackedCooldownLeft(rule, name) > 0.3 then return nil end
    if usable then return "go" end
    if noMana then return "rage" end
    return nil
end

ns.RULES = {
    {
        key = "interrupt", label = "Interrupt (Pummel / Shield Bash)",
        tooltip = "Your target started casting. Shut it down.",
        spells = { "Pummel", "Shield Bash" },
        stancesBySpell = { ["Pummel"] = { "Berserker" }, ["Shield Bash"] = { "Battle", "Defensive" } },
        cdBySpell = { ["Pummel"] = 10, ["Shield Bash"] = 12 },
        icon = "Interface\\Icons\\INV_Gauntlets_04",
        alert = true,
        check = function(rule, ctx)
            if not targetCasting or not targetCastInterruptible or not ctx.hostile then return nil end
            local wrongStance
            for _, spell in ipairs(rule.spells) do
                local name = ns.SpellInfo(spell)
                if name then
                    local r = { cd = rule.cdBySpell[spell], stances = rule.stancesBySpell[spell] }
                    local state = Ready(r, name)
                    if state then return state, nil, name end
                    if not StanceOK(r, ctx.stance) and TrackedCooldownLeft(r, name) <= 0.3 then
                        wrongStance = wrongStance or { r.stances[1], name }
                    end
                end
            end
            if wrongStance then return "stance", wrongStance[1], wrongStance[2] end
        end,
    },
    {
        key = "execute", label = "Execute",
        tooltip = "Target is under 20% health (or Sudden Death procced on retail). Finish them.",
        spells = { "Execute" },
        stances = { "Battle", "Berserker" },
        icon = "Interface\\Icons\\INV_Sword_48",
        alert = true,
        check = function(rule, ctx, name)
            if not ctx.hostile then return nil end
            local state = Ready(rule, name)
            if state then
                -- Classic style clients only light Execute up under 20%. If we can
                -- read health, double check so a stale "usable" can't fool us.
                if not IS_RETAIL and ctx.hp and ctx.hp > db.executePct + 0.5 then return nil end
                return state
            end
            if ctx.hp and ctx.hp <= db.executePct and not StanceOK(rule, ctx.stance) then
                return "stance", rule.stances[1]
            end
        end,
    },
    {
        key = "overpower", label = "Overpower",
        tooltip = "Your target just dodged. Overpower can't be dodged, blocked or parried, and it's cheap.",
        spells = { "Overpower" },
        stances = { "Battle" },
        cd = 5,
        icon = "Interface\\Icons\\Ability_MeleeDamage",
        alert = true,
        check = function(rule, ctx, name, spellID)
            if not ctx.hostile then return nil end
            if IS_RETAIL and not IsOverlayed(spellID) then return nil end
            return Ready(rule, name)
        end,
    },
    {
        key = "revenge", label = "Revenge",
        tooltip = "You just blocked, dodged or parried. Revenge is cheap threat and damage.",
        spells = { "Revenge" },
        stances = { "Defensive" },
        cd = 5,
        icon = "Interface\\Icons\\Ability_Warrior_Revenge",
        check = function(rule, ctx, name, spellID)
            if not ctx.hostile then return nil end
            if IS_RETAIL and not IsOverlayed(spellID) then return nil end
            return Ready(rule, name)
        end,
    },
    {
        key = "victoryRush", label = "Victory Rush",
        tooltip = "You just killed something worth XP or honour. Free heal and hit.",
        spells = { "Victory Rush", "Impending Victory" },
        icon = "Interface\\Icons\\Ability_Warrior_Devastate",
        check = function(rule, ctx, name)
            if not ctx.hostile then return nil end
            local state = Ready(rule, name)
            if state == "go" then return state end
        end,
    },
    {
        key = "battleShout", label = "Battle Shout (when missing)",
        tooltip = "You're about to fight without your Battle Shout. Rookie move.",
        spells = { "Battle Shout" },
        icon = "Interface\\Icons\\Ability_Warrior_BattleShout",
        check = function(rule, ctx, name)
            if not (ctx.combat or ctx.hostile) then return nil end
            if HasBuff(name) ~= false then return nil end -- has it, or can't tell
            return Ready(rule, name)
        end,
    },
    {
        key = "rageDump", label = "Rage dump (Heroic Strike / Cleave)",
        tooltip = "You're sitting on lots of rage. Queue Heroic Strike so it isn't wasted.",
        spells = { "Heroic Strike", "Cleave" },
        icon = "Interface\\Icons\\Ability_Rogue_Ambush",
        check = function(rule, ctx, name)
            if not ctx.hostile or not ctx.combat then return nil end
            if (db.rageDump or 0) <= 0 or not ctx.rage or ctx.rage < db.rageDump then return nil end
            for _, spell in ipairs(rule.spells) do
                local n = ns.SpellInfo(spell)
                if n and IsQueued(n) then return nil end -- already queued for the next swing
            end
            local state = Ready(rule, name)
            if state == "go" then return state end
        end,
    },
}

ns.RULES_BY_KEY = {}
for _, r in ipairs(ns.RULES) do ns.RULES_BY_KEY[r.key] = r end

function ns.RuleEnabled(key)
    return not (db and db.rules[key] == false)
end

-- First spell of the rule the player actually knows
local function KnownSpell(rule)
    for _, spell in ipairs(rule.spells) do
        local name, icon, id = ns.SpellInfo(spell)
        if name then return name, icon, id end
    end
end

-------------------------------------------------------------------------------
-- Evaluate everything, hand the list to the display
-------------------------------------------------------------------------------

local isWarrior = false
ns.suggestions = {}
local testMode = false

local function BuildContext()
    return {
        combat  = InCombat(),
        hostile = HostileTarget(),
        hp      = TargetHealthPct(),
        rage    = PlayerRage(),
        stance  = CurrentStance(),
    }
end

function ns.Evaluate()
    if not db then return end
    local list = {}
    if testMode then
        list = ns.TestSuggestions()
    elseif db.enabled and isWarrior then
        local ctx = BuildContext()
        if not db.onlyInCombat or ctx.combat or ctx.hostile then
            for _, rule in ipairs(ns.RULES) do
                if ns.RuleEnabled(rule.key) then
                    local name, icon, id = KnownSpell(rule)
                    if name then
                        local ok, state, stance, altName = pcall(rule.check, rule, ctx, name, id)
                        if ok and state then
                            if state ~= "stance" or db.stanceHints then
                                local spellName = altName or name
                                local _, altIcon = ns.SpellInfo(spellName)
                                list[#list + 1] = {
                                    rule = rule, name = spellName, state = state, stance = stance,
                                    icon = altIcon or icon or rule.icon,
                                }
                            end
                        elseif not ok then
                            Dbg("rule " .. rule.key .. " errored: " .. tostring(state))
                        end
                    end
                end
            end
        end
    end
    ns.suggestions = list
    if ns.ShowSuggestions then ns.ShowSuggestions(list) end
end

-- Throttled re-evaluate: events can come in bursts
local pending = false
function ns.Queue()
    if pending then return end
    pending = true
    C_Timer.After(0.05, function()
        pending = false
        ns.Evaluate()
    end)
end

-------------------------------------------------------------------------------
-- Test mode: cycles through example suggestions so you can place the icon
-------------------------------------------------------------------------------

local TEST_STEPS = {
    { "overpower", "go" }, { "execute", "go" }, { "revenge", "rage" },
    { "interrupt", "stance", "Berserker" }, { "battleShout", "go" }, { "rageDump", "go" },
}
local testStep, testTicker = 1, nil

function ns.TestSuggestions()
    local list = {}
    for i = 0, 2 do
        local step = TEST_STEPS[((testStep - 1 + i) % #TEST_STEPS) + 1]
        local rule = ns.RULES_BY_KEY[step[1]]
        local name, icon = KnownSpell(rule)
        list[#list + 1] = {
            rule = rule, name = name or rule.spells[1], state = step[2], stance = step[3],
            icon = icon or rule.icon, test = true,
        }
    end
    return list
end

function ns.IsTestMode() return testMode end

function ns.SetTestMode(on)
    testMode = on and true or false
    if testTicker then testTicker:Cancel(); testTicker = nil end
    if testMode then
        testStep = 1
        testTicker = C_Timer.NewTicker(2.5, function()
            testStep = (testStep % #TEST_STEPS) + 1
            ns.Evaluate()
        end)
        Print("Test mode on. Watch the icon cycle, drag it where you like. Run it again to stop.")
    end
    ns.Evaluate()
    if ns.RefreshConfig then ns.RefreshConfig() end
end

-------------------------------------------------------------------------------
-- Options
-------------------------------------------------------------------------------

function ns.OnOptionChanged(key)
    if ns.ApplyDisplaySettings then ns.ApplyDisplaySettings() end
    if ns.UpdateMinimapButton then ns.UpdateMinimapButton() end
    if ns.RefreshConfig then ns.RefreshConfig() end
    ns.Evaluate()
end

function ns.SetOption(key, value)
    db[key] = value
    ns.OnOptionChanged(key)
end

function ns.SetRule(key, on)
    if on then db.rules[key] = nil else db.rules[key] = false end
    ns.OnOptionChanged("rules")
end

function ns.SetEnabled(on)
    ns.SetOption("enabled", on and true or false)
end

-------------------------------------------------------------------------------
-- Events
-------------------------------------------------------------------------------

local f = CreateFrame("Frame")
ns.eventFrame = f

local UNIT_EVENTS_TARGET = {
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START",
    "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_CHANNEL_STOP",
    "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
}

local function SafeRegister(event, ...)
    -- Only plain events here; never the combat log.
    if select("#", ...) > 0 and f.RegisterUnitEvent then
        pcall(f.RegisterUnitEvent, f, event, ...)
    else
        pcall(f.RegisterEvent, f, event)
    end
end

-- Is the target casting right now? Asked once when we change target.
local function ReadTargetCast()
    targetCasting, targetCastInterruptible = false, true
    if not UnitExists("target") then return end
    for _, fn in ipairs({ UnitCastingInfo, UnitChannelInfo }) do
        if type(fn) == "function" then
            local ok, name, _, _, _, _, _, _, notInterruptible = pcall(fn, "target")
            if ok then
                if issecret(name) then
                    targetCasting = true -- something is there, we just can't read it
                    return
                elseif name then
                    targetCasting = true
                    -- UnitChannelInfo has notInterruptible one slot earlier on some
                    -- clients; only trust a plain boolean
                    if type(notInterruptible) == "boolean" and not issecret(notInterruptible) then
                        targetCastInterruptible = not notInterruptible
                    end
                    return
                end
            end
        end
    end
end

local function StartWatching()
    SafeRegister("SPELL_UPDATE_USABLE")
    SafeRegister("SPELL_UPDATE_COOLDOWN")
    SafeRegister("ACTIONBAR_UPDATE_USABLE")
    SafeRegister("PLAYER_TARGET_CHANGED")
    SafeRegister("PLAYER_REGEN_DISABLED")
    SafeRegister("PLAYER_REGEN_ENABLED")
    SafeRegister("UPDATE_SHAPESHIFT_FORM")
    SafeRegister("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW")
    SafeRegister("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE")
    SafeRegister("UNIT_POWER_UPDATE", "player")
    SafeRegister("UNIT_AURA", "player")
    SafeRegister("UNIT_SPELLCAST_SUCCEEDED", "player")
    SafeRegister("UNIT_HEALTH", "target")
    for _, ev in ipairs(UNIT_EVENTS_TARGET) do SafeRegister(ev, "target") end

    -- Safety net: some states (like Overpower's 5 second window running out)
    -- don't always fire an event, so take a cheap look a few times a second.
    local elapsed = 0
    f:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed >= 0.2 then
            elapsed = 0
            if db.enabled and (InCombat() or UnitExists("target")) then ns.Evaluate() end
        end
    end)
end

f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")

f:SetScript("OnEvent", function(_, event, arg1, arg2, arg3)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        RageAdvisorDB = RageAdvisorDB or {}
        db = RageAdvisorDB
        ApplyDefaults(db, ns.DEFAULTS)
        ns.db = db
        f:UnregisterEvent("ADDON_LOADED")

    elseif event == "PLAYER_LOGIN" then
        local _, class = UnitClass("player")
        isWarrior = (class == "WARRIOR")
        if ns.InitDisplay then ns.InitDisplay() end
        if ns.InitMinimapButton then ns.InitMinimapButton() end
        if isWarrior then
            StartWatching()
        else
            Print("You're not a warrior, so I'll just sit here looking pretty. " ..
                  "/ra test still works if you want to admire me.")
        end
        ns.Evaluate()

    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        -- arg1 unit, arg2 castGUID, arg3 spellID. Your own casts are never secret.
        if arg1 == "player" and arg3 and not issecret(arg3) then
            local name = ns.SpellInfo(arg3)
            if name then lastCast[name] = GetTime() end
        end
        ns.Queue()

    elseif event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START" then
        if arg1 == "target" then ReadTargetCast() end
        ns.Queue()

    elseif event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_CHANNEL_STOP"
        or event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_FAILED" then
        if arg1 == "target" then
            targetCasting = false
            C_Timer.After(0.05, function() ReadTargetCast(); ns.Queue() end) -- chained casts
        end
        ns.Queue()

    elseif event == "UNIT_SPELLCAST_INTERRUPTIBLE" then
        if arg1 == "target" then targetCastInterruptible = true end
        ns.Queue()

    elseif event == "UNIT_SPELLCAST_NOT_INTERRUPTIBLE" then
        if arg1 == "target" then targetCastInterruptible = false end
        ns.Queue()

    elseif event == "PLAYER_TARGET_CHANGED" then
        ReadTargetCast()
        ns.Queue()

    else
        ns.Queue()
    end
end)

-- Catch anyone blaming us for a blocked action, so a bug report is easy.
local blockWatch = CreateFrame("Frame")
blockWatch:RegisterEvent("ADDON_ACTION_FORBIDDEN")
blockWatch:RegisterEvent("ADDON_ACTION_BLOCKED")
blockWatch:SetScript("OnEvent", function(_, event, who, what)
    if who == ADDON then
        Print("The game blocked something I tried (" .. tostring(what) .. "). " ..
              "Please report it on GitHub so it gets fixed. Embarrassing.")
    end
end)

-------------------------------------------------------------------------------
-- Slash commands
-------------------------------------------------------------------------------

local function Status()
    local ctx = BuildContext()
    Print("Status:")
    print(("  enabled=%s warrior=%s combat=%s hostile=%s"):format(
        tostring(db.enabled), tostring(isWarrior), tostring(ctx.combat), tostring(ctx.hostile)))
    print(("  rage=%s targetHP=%s stance=%s targetCasting=%s"):format(
        ctx.rage and tostring(ctx.rage) or "secret", ctx.hp and ("%.0f%%"):format(ctx.hp) or "secret/none",
        tostring(ctx.stance), tostring(targetCasting)))
    for _, rule in ipairs(ns.RULES) do
        local name = KnownSpell(rule)
        local usable, noMana
        if name then usable, noMana = IsUsable(name) end
        print(("  %s: known=%s usable=%s noRage=%s on=%s"):format(rule.key, name and "yes" or "no",
            tostring(usable), tostring(noMana), tostring(ns.RuleEnabled(rule.key))))
    end
end

SLASH_RAGEADVISOR1 = "/ra"
SLASH_RAGEADVISOR2 = "/rageadvisor"
SlashCmdList.RAGEADVISOR = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "test" then
        ns.SetTestMode(not testMode)
    elseif msg == "toggle" then
        ns.SetEnabled(not db.enabled)
        Print(db.enabled and "Back on duty. Try to keep up." or "Off. You're on your own, champ.")
    elseif msg == "lock" then
        ns.SetOption("locked", not db.locked)
        Print(db.locked and "Icon locked." or "Icon unlocked. Drag it wherever you fancy.")
    elseif msg == "minimap" then
        ns.SetOption("showMinimap", not db.showMinimap)
    elseif msg == "reset" then
        db.iconPos = nil
        ns.OnOptionChanged("iconPos")
        Print("Icon is back in the middle where everyone can see it.")
    elseif msg == "status" then
        Status()
    elseif msg == "debug" then
        db.debug = not db.debug
        Print("Debug chatter " .. (db.debug and "on." or "off."))
    elseif msg == "help" then
        Print("/ra (settings), /ra test, /ra toggle, /ra lock, /ra reset, /ra minimap, /ra status, /ra debug")
    else
        if ns.ToggleConfig then ns.ToggleConfig() end
    end
end
end)
