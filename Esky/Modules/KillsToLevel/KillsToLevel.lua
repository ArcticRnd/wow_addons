local _, Esky = ... Esky:AddFile("KillsToLevel", function(...) -- Kills To Level
-- Adds "Kills to level: N" to attackable mob tooltips.
-- Works on retail (Midnight) and WoW Forever. Each client loads its own .toc.
--
-- How it learns: when a mob dies and you get the "X dies, you gain N experience"
-- message, we remember N for that mob's name (rested and group bonus included,
-- because that's what you actually get). Mobs we haven't killed yet use the
-- average of your recent kills (retail) or the classic XP formula (Forever),
-- shown with a "~".
--
-- Midnight (12.x) notes: the combat log is off limits to addons now, and unit
-- names, GUIDs and chat text can be "secret" in combat or instances. We check
-- everything with issecretvalue() and quietly skip anything we can't read.

local issecret = issecretvalue or function() return false end
local function ok(...)
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if v == nil or issecret(v) then return false end
    end
    return true
end

local db
local RECENT = 10

local IS_RETAIL = WOW_PROJECT_ID == WOW_PROJECT_MAINLINE

-- Classic style XP estimate, used on WoW Forever (and other non retail clients)
-- for mobs you haven't killed yet. Vanilla maths: base = 5 x level + 45, plus 5%
-- per level the mob is above you (max +4), scaled down for lower mobs, zero
-- for grey mobs, double for elites, double again while rested.
local function ZeroDiff(lvl)
    if lvl < 8 then return 5 elseif lvl < 10 then return 6 elseif lvl < 12 then return 7
    elseif lvl < 16 then return 8 elseif lvl < 20 then return 9 elseif lvl < 30 then return 11
    elseif lvl < 40 then return 12 elseif lvl < 45 then return 13 elseif lvl < 50 then return 14
    elseif lvl < 55 then return 15 elseif lvl < 60 then return 16 end
    return 17
end

local function GreyLevel(lvl)
    if lvl <= 5 then return 0 elseif lvl < 40 then return lvl - math.floor(lvl / 10) - 5
    elseif lvl < 60 then return lvl - math.floor(lvl / 5) - 1 end
    return lvl - 9
end

local function FormulaXP(unit)
    local me, mob = UnitLevel("player"), UnitLevel(unit)
    if not ok(mob) then return nil end
    if mob < 0 then mob = me + 10 end -- skull mob
    if mob <= GreyLevel(me) then return 0 end
    local base = me * 5 + 45
    local xp
    if mob >= me then
        xp = base * (1 + 0.05 * math.min(mob - me, 4))
    else
        xp = base * (1 - (me - mob) / ZeroDiff(me))
    end
    local class = UnitClassification(unit)
    if class == "elite" or class == "rareelite" or class == "worldboss" then xp = xp * 2 end
    if (GetXPExhaustion() or 0) > 0 then xp = xp * 2 end
    return math.floor(xp)
end

local function AtMaxLevel()
    if IsXPUserDisabled and IsXPUserDisabled() then return true end
    if IsPlayerAtEffectiveMaxLevel then return IsPlayerAtEffectiveMaxLevel() end
    local cap = (GetMaxLevelForPlayerExpansion and GetMaxLevelForPlayerExpansion())
        or (GetMaxPlayerLevel and GetMaxPlayerLevel()) or 60
    return UnitLevel("player") >= cap
end

-- Build a matcher from the localised "%s dies, you gain %d experience." string.
local KILL_PATTERN
do
    local fmt = COMBATLOG_XPGAIN_FIRSTPERSON or "%s dies, you gain %d experience."
    local head = fmt:match("^(.-)%%s") or ""
    local tail = fmt:match("%%s(.-)%%d") or ""
    local function esc(s) return (s:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")) end
    KILL_PATTERN = "^" .. esc(head) .. "(.-)" .. esc(tail) .. "(.*)$"
end

local function Remember(name, xp)
    if not (name and xp and xp > 0) then return end
    db.mobs[name] = { xp = xp, lvl = UnitLevel("player") }
    table.insert(db.recent, xp)
    while #db.recent > RECENT do table.remove(db.recent, 1) end
end

local function RecentAverage()
    local n, sum = #db.recent, 0
    if n == 0 then return nil end
    for _, v in ipairs(db.recent) do sum = sum + v end
    return sum / n
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("CHAT_MSG_COMBAT_XP_GAIN")
f:RegisterEvent("PLAYER_LEVEL_UP")
f:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= "KillsToLevel" then return end
        KillsToLevelDB = KillsToLevelDB or {}
        db = KillsToLevelDB
        db.mobs = db.mobs or {}
        db.recent = db.recent or {}
    elseif event == "CHAT_MSG_COMBAT_XP_GAIN" then
        if not db or not ok(arg1) then return end
        local name, rest = arg1:match(KILL_PATTERN)
        if not name then return end -- quest/exploration XP, not a kill
        local total = 0
        for num in rest:gsub("[,%.%s]", ""):gmatch("%d+") do total = total + tonumber(num) end
        Remember(name, total)
    elseif event == "PLAYER_LEVEL_UP" and db then
        wipe(db.recent) -- new level, new maths
    end
end)

local function OnUnitTooltip(tooltip)
    if tooltip ~= GameTooltip or not db or AtMaxLevel() then return end
    local _, unit = tooltip:GetUnit()
    if not ok(unit) or UnitIsPlayer(unit) or UnitIsDead(unit) or not UnitCanAttack("player", unit) then return end
    local name = UnitName(unit)
    if not ok(name) then return end

    local need = UnitXPMax("player") - UnitXP("player")
    local known = db.mobs[name]
    local xp, guess = nil, false
    if known and known.lvl == UnitLevel("player") then
        xp = known.xp
    elseif known then
        xp, guess = known.xp, true
    elseif not IS_RETAIL then
        xp, guess = FormulaXP(unit), true
        if xp == 0 then
            tooltip:AddLine("Kills to level: grey mob, zero XP, why bother", 0.6, 0.6, 0.6)
            return tooltip:Show()
        end
    else
        xp, guess = RecentAverage(), true
    end

    if xp and xp > 0 then
        local kills = math.ceil(need / xp)
        tooltip:AddLine(("Kills to level: %s%s"):format(guess and "~" or "", BreakUpLargeNumbers(kills)), 1, 0.82, 0)
    else
        tooltip:AddLine("Kills to level: kill one and I'll tell ya", 0.6, 0.6, 0.6)
    end
    tooltip:Show() -- resize to fit our line
end

if TooltipDataProcessor and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, OnUnitTooltip)
else
    GameTooltip:HookScript("OnTooltipSetUnit", OnUnitTooltip)
end

SLASH_KILLSTOLEVEL1 = "/ktl"
SlashCmdList.KILLSTOLEVEL = function(msg)
    if msg == "reset" then
        wipe(db.mobs); wipe(db.recent)
        print("|cffffd100Kills To Level:|r forgot every mob. Fresh start.")
    else
        local avg = RecentAverage()
        print(("|cffffd100Kills To Level:|r %d mobs learned, recent avg %s XP per kill. /ktl reset to wipe."):format(
            (function() local c = 0 for _ in pairs(db.mobs) do c = c + 1 end return c end)(),
            avg and BreakUpLargeNumbers(math.floor(avg)) or "none yet"))
    end
end
end)
