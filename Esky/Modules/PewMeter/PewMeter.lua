local _, Esky = ... Esky:AddFile("PewMeter", function(...) -- Pew Meter
-- A tiny personal fight timer: how long the fight went and what you did in it.
-- Five views, one window. Click the header to flip between them, scroll on the
-- header to flick back through your last 5 fights.
--   Dmg    DPS by ability
--   Heal   HPS by ability
--   Mana   mana spent by ability (and what each point bought you)
--   Taken  what hit you, and who
--   Stats  kills, interrupts, purges, XP, downtime, your best DPS
-- Just you (and your pets / totems). No group meter.
--
-- Where the numbers come from:
--   * Damage, healing, damage taken, interrupts, dispels: Blizzard's own
--     damage meter (C_DamageMeter). The combat log is off limits on
--     Midnight-era clients, WoW Forever included (registering it throws the
--     "blocked" popup), so we never touch it.
--   * Mana: your own successful casts (UNIT_SPELLCAST_SUCCEEDED on "player")
--     times the spell's listed mana cost.
--   * Kills: hostile mobs that weren't someone else's tap, seen dying as your
--     target or as a nameplate vanishing, plus "X dies, you gain N experience"
--     messages. Whichever count is higher wins: both usually see the same mobs
--     and each misses a few.
--   * XP: PLAYER_XP_UPDATE deltas. Downtime: the gap since your last fight.
--
-- Secret values: while you're in combat Blizzard hands the meter numbers over
-- as "secrets". We may show them but not do maths on them. So in combat the
-- meter views show Blizzard's live numbers as-is, and the moment combat ends we
-- read the fight properly, merge ranks, add percentages and bars.
--
-- Cost: no OnUpdate. A 0.5 s ticker runs only while you're in combat, and the
-- meter is read once (or a couple of times) after each fight.

local ADDON, ns = ...
local issecret = issecretvalue or function() return false end
local DM = C_DamageMeter

local DEFAULTS = {
    shown = true,   -- window visible at all
    auto = false,   -- hide when out of combat (after a short linger)
    locked = false,
    pets = true,    -- count pet and totem damage / healing
    rows = 6,
    view = "damage",
    point = { "CENTER", "CENTER", 300, -100 },
    best = {},      -- best DPS per character
    showMinimap = true,
    scale = 1,
    alpha = 0.55,   -- window background
}
local db

local SESSION_CURRENT = 1
local T = { damage = 0, dps = 1, healing = 2, hps = 3, interrupts = 5, dispels = 6, taken = 7 }
if Enum and Enum.DamageMeterSessionType then
    SESSION_CURRENT = Enum.DamageMeterSessionType.Current or SESSION_CURRENT
end
if Enum and Enum.DamageMeterType then
    local e = Enum.DamageMeterType
    T.damage, T.dps = e.DamageDone or T.damage, e.Dps or T.dps
    T.healing, T.hps = e.HealingDone or T.healing, e.Hps or T.hps
    T.interrupts, T.dispels = e.Interrupts or T.interrupts, e.Dispels or T.dispels
    T.taken = e.DamageTaken or T.taken
end
local MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0

local VIEWS = {
    damage  = { label = "Dmg",   unit = "dps",    live = T.dps,   next = "healing", what = "Damage" },
    healing = { label = "Heal",  unit = "hps",    live = T.hps,   next = "mana",    what = "Healing", colour = { 0.2, 0.85, 0.3 } },
    mana    = { label = "Mana",  unit = "mana/s",                 next = "taken",   what = "Mana spent", colour = { 0.25, 0.5, 1 } },
    taken   = { label = "Taken", unit = "dtps",   live = T.taken, next = "stats",   what = "Damage taken", colour = { 0.85, 0.2, 0.2 } },
    stats   = { label = "Stats",                                  next = "damage" },
}

local WIDTH, ROW_H, MAX_ROWS = 220, 14, 12
local HISTORY = 5
local LINGER = 20   -- seconds the window hangs about after combat in auto mode
local PREPULL = 2.5 -- a cast this close before combat starts counts (the opener)
local GRACE = 2     -- killing blows and their XP often land just after combat drops
local BEST_MIN = 10 -- fights shorter than this can't set a best DPS (no one-shot brags)

-- State
local inCombat, startTime, endTime = false, nil, 0
local sessionStart, combatTotal, sessionXP = nil, 0, 0
local lastXP, lastXPMax
local history, viewing = {}, 1 -- history[1] is the newest fight
local live = {}                -- the fight in progress: kills, xp, downtime, mana
local recent = {}              -- out-of-combat casts, for the pre-pull opener

local function Say(text)
    print("|cffff7733Pew Meter:|r " .. text)
end

local function Plain(...)
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if v == nil or issecret(v) then return false end
    end
    return true
end

-------------------------------------------------------------------------------
-- Formatting
-------------------------------------------------------------------------------

local function Short(n)
    if n >= 1e6 then return string.format("%.1fm", n / 1e6) end
    if n >= 1e4 then return string.format("%.0fk", n / 1e3) end
    if n >= 1e3 then return string.format("%.1fk", n / 1e3) end
    if n > 0 and n < 10 then return string.format("%.1f", n) end
    return string.format("%.0f", n)
end

-- Works on secrets too: no comparisons or maths, just hand-offs.
-- Since 12.0 (and Forever 1.60.1) AbbreviateNumbers is a real game function
-- that takes secrets and custom breakpoints. Out of the box it leaves anything
-- under 1,000 untouched ("123.456789"), so we add our own breakpoints all the
-- way down to 1: 1234 -> 1.2k, 12345 -> 12k, 123.4 -> 123. Same style as
-- Short() below. If the game says no, string.format rounds instead.
local function BP(at, abbr, sig, frac)
    return { breakpoint = at, abbreviation = abbr, significandDivisor = sig,
             fractionDivisor = frac, abbreviationIsGlobal = false }
end
local BIG = { BP(1e7, "m", 1e6, 1), BP(1e6, "m", 1e5, 10),
              BP(1e4, "k", 1e3, 1), BP(1e3, "k", 1e2, 10) }
local function With(...)
    local t = {}
    for _, bp in ipairs(BIG) do table.insert(t, bp) end
    for i = 1, select("#", ...) do table.insert(t, (select(i, ...))) end
    return t
end

-- Try a few breakpoint sets on plain numbers at load time and keep the first
-- one that both rounds small numbers and shortens big ones. The game is fussy
-- about which breakpoints it accepts, so we check rather than hope.
local ABBREV
if AbbreviateNumbers then
    local candidates = {
        With(BP(1, "", 1, 1), BP(0, "", 1, 1)),
        With(BP(1, "", 1, 1)),
        With(BP(0, "", 1, 1)),
    }
    for _, data in ipairs(candidates) do
        local opts = { breakpointData = data }
        if CreateAbbreviateConfig then
            local ok, cfg = pcall(CreateAbbreviateConfig, data)
            if ok and cfg then opts.config = cfg end
        end
        local ok1, small = pcall(AbbreviateNumbers, 123.456, opts)
        local ok2, big = pcall(AbbreviateNumbers, 12345.6, opts)
        if ok1 and ok2 and small == "123" and type(big) == "string" and big:find("12") and big:find("k") then
            ABBREV = opts
            break
        end
    end
end

local function Num(v)
    if v == nil then return "?" end
    if issecret(v) then
        if ABBREV then
            local ok, s = pcall(AbbreviateNumbers, v, ABBREV)
            if ok and s then return s end
        end
        local ok, s = pcall(string.format, "%.0f", v)
        if ok and s then return s end
        return "..."
    end
    return Short(v)
end

local function Clock(sec)
    sec = math.floor(sec or 0)
    if sec >= 3600 then
        return string.format("%d:%02d:%02d", math.floor(sec / 3600), math.floor(sec / 60) % 60, sec % 60)
    end
    return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end

local GetName = (C_Spell and C_Spell.GetSpellName)
    or function(id) return (GetSpellInfo(id)) end

local function SpellName(id)
    if id == nil then return "?" end
    if issecret(id) then
        local ok, n = pcall(GetName, id)
        return ok and n or "..."
    end
    if id == 0 or id == 1 then return "Melee" end
    return GetName(id) or ("Spell " .. id)
end

-------------------------------------------------------------------------------
-- Mana: own casts x listed cost
-------------------------------------------------------------------------------

local GetCost = (C_Spell and C_Spell.GetSpellPowerCost) or GetSpellPowerCost
local costCache = {} -- per fight, since talents/gear can change costs

local function ManaCost(id)
    local c = costCache[id]
    if c then return c end
    c = 0
    if GetCost then
        local ok, costs = pcall(GetCost, id)
        if ok and type(costs) == "table" then
            for _, e in ipairs(costs) do
                local need = e.requiredAuraID
                local applies = not need or issecret(need) or need == 0 or e.hasRequiredAura ~= false
                if e.type == MANA and applies and Plain(e.cost) then c = c + e.cost end
            end
        end
    end
    costCache[id] = c
    return c
end

local function AddMana(id)
    local cost = ManaCost(id)
    if cost <= 0 then return end
    local name = SpellName(id)
    local row = live.mana[name]
    if not row then
        row = { name = name, amount = 0, casts = 0 }
        live.mana[name] = row
        table.insert(live.manaOrder, row)
    end
    row.amount = row.amount + cost
    row.casts = row.casts + 1
end

local function OnCast(spellID)
    if not Plain(spellID) then return end
    if inCombat then
        AddMana(spellID)
    else
        table.insert(recent, { id = spellID, t = GetTime() })
        if #recent > 5 then table.remove(recent, 1) end
    end
end

local function ManaFight(secs)
    local total, order, byName = 0, {}, {}
    for _, row in ipairs(live.manaOrder or {}) do
        total = total + row.amount
        row.rate = row.amount / secs
        table.insert(order, row)
        byName[row.name] = row
    end
    table.sort(order, function(a, b) return a.amount > b.amount end)
    return { total = total, rate = total / secs, spells = order, byName = byName }
end

-------------------------------------------------------------------------------
-- Kills and XP
-------------------------------------------------------------------------------

local function Counting()
    return inCombat or (startTime ~= nil and GetTime() - endTime <= GRACE)
end

local function Kills() return math.max(live.scanKills or 0, live.xpKills or 0) end

local Refresh -- set further down: push late kills/XP into the finished fight

-- A hostile, non-player mob that's dead and wasn't tapped by someone else.
local function CheckDead(unit)
    if not Counting() or not UnitExists(unit) then return end
    local dead, guid = UnitIsDead(unit), UnitGUID(unit)
    if issecret(dead) or not dead or not Plain(guid) or live.seenDead[guid] then return end
    local player, attack = UnitIsPlayer(unit), UnitCanAttack("player", unit)
    if issecret(player) or issecret(attack) or player or not attack then return end
    if UnitIsTapDenied then
        local denied = UnitIsTapDenied(unit)
        if issecret(denied) or denied then return end
    end
    live.seenDead[guid] = true
    live.scanKills = live.scanKills + 1
    Refresh()
end

local XP_DIES
do
    local fmt = COMBATLOG_XPGAIN_FIRSTPERSON or "%s dies, you gain %d experience."
    fmt = fmt:gsub("%%%d%$", "%%")                 -- drop positional args (%1$s)
    local head = fmt:match("^(.-),") or "%s dies" -- "%s dies"
    head = head:gsub("%%s", "\001")                -- park the name slot
    head = head:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
    head = head:gsub("\001", "(.+)")
    XP_DIES = "^" .. head
end

local function OnXPMessage(msg)
    if not Counting() or not Plain(msg) then return end
    if msg:match(XP_DIES) then
        live.xpKills = live.xpKills + 1
        Refresh()
    end
end

local function ReadXP()
    local cur, max = UnitXP("player"), UnitXPMax("player")
    if Plain(cur, max) and max > 0 then return cur, max end
end

local function OnXPUpdate()
    local cur, max = ReadXP()
    if not cur then return end
    if lastXP then
        local gain = cur - lastXP
        if gain < 0 then gain = (lastXPMax - lastXP) + cur end -- dinged
        if gain > 0 then
            sessionXP = sessionXP + gain
            if Counting() then
                live.xp = (live.xp or 0) + gain
                Refresh()
            end
        end
    end
    lastXP, lastXPMax = cur, max
end

-------------------------------------------------------------------------------
-- Reading Blizzard's meter
-------------------------------------------------------------------------------

local function Available()
    if not DM or not DM.GetCombatSessionSourceFromType then
        return false, "this client has no built-in damage meter"
    end
    if DM.IsDamageMeterAvailable then
        local ok, yes, why = pcall(DM.IsDamageMeterAvailable)
        if ok and yes == false then return false, why or "Blizzard's meter is unavailable" end
    end
    return true
end

local function MySource(meterType, sessionID)
    local guid = UnitGUID("player")
    local ok, src
    if sessionID and DM.GetCombatSessionSourceFromID then
        ok, src = pcall(DM.GetCombatSessionSourceFromID, sessionID, meterType, guid)
    else
        ok, src = pcall(DM.GetCombatSessionSourceFromType, SESSION_CURRENT, meterType, guid)
    end
    if ok and type(src) == "table" then return src end
end

-- Newest session Blizzard is tracking, as a fallback when "Current" is empty.
local function LatestSessionID()
    if not DM.GetAvailableCombatSessions then return end
    local ok, list = pcall(DM.GetAvailableCombatSessions)
    if not ok or type(list) ~= "table" then return end
    local best
    for _, s in ipairs(list) do
        local id = s.sessionID
        if Plain(id) and (not best or id > best) then best = id end
    end
    return best
end

local function Spells(meterType)
    local src = MySource(meterType)
    local spells = src and src.combatSpells
    if type(spells) ~= "table" or #spells == 0 then
        local id = LatestSessionID()
        local alt = id and MySource(meterType, id)
        if alt and type(alt.combatSpells) == "table" then src, spells = alt, alt.combatSpells end
    end
    return spells, src
end

-- One meter type as a clean, maths-able list. Returns nil if anything is
-- still secret (Blizzard sometimes takes a beat to unlock after combat).
-- "who" is the pet/totem for your stuff, or the attacker for damage taken.
local function ReadMeter(meterType, secs, isTaken)
    local spells = Spells(meterType)
    if spells ~= nil and type(spells) ~= "table" then return nil end
    local merged, order, total = {}, {}, 0
    for _, s in ipairs(spells or {}) do
        local amount = s.totalAmount
        if not Plain(amount, s.spellID) then return nil end
        local who = s.creatureName
        if (who == nil or who == "") and isTaken and type(s.combatSpellDetails) == "table" then
            who = s.combatSpellDetails.unitName
        end
        if who ~= nil and issecret(who) then who = nil end
        local hasWho = who ~= nil and who ~= ""
        if amount > 0 and (isTaken or db.pets or not hasWho) then
            local name = SpellName(s.spellID)
            if hasWho then name = name .. " (" .. who .. ")" end
            local row = merged[name]
            if not row then
                row = { name = name, amount = 0, pet = hasWho and not isTaken }
                merged[name] = row
                table.insert(order, row)
            end
            row.amount = row.amount + amount
            total = total + amount
        end
    end
    table.sort(order, function(a, b) return a.amount > b.amount end)
    for _, row in ipairs(order) do row.rate = row.amount / secs end
    return { total = total, rate = total / secs, spells = order, byName = merged }
end

-- Interrupts and dispels are counts, so we only want the total.
local function ReadCount(meterType)
    local spells, src = Spells(meterType)
    if src and src.totalAmount ~= nil then
        if not Plain(src.totalAmount) then return nil end
        if src.totalAmount > 0 or type(spells) ~= "table" then return src.totalAmount end
    end
    local n = 0
    for _, s in ipairs(type(spells) == "table" and spells or {}) do
        if not Plain(s.totalAmount) then return nil end
        n = n + s.totalAmount
    end
    return n
end

local function ReadFight(duration)
    local secs = math.max(duration, 1)
    local dmg = ReadMeter(T.damage, secs)
    local heal = ReadMeter(T.healing, secs)
    local taken = ReadMeter(T.taken, secs, true)
    local ints = ReadCount(T.interrupts)
    local disp = ReadCount(T.dispels)
    if not (dmg and heal and taken and ints and disp) then return nil end
    return {
        time = duration, ended = time and time() or 0,
        damage = dmg, healing = heal, taken = taken, mana = ManaFight(secs),
        interrupts = ints, dispels = disp,
    }
end

-------------------------------------------------------------------------------
-- Best DPS
-------------------------------------------------------------------------------

local function CharKey()
    local name, realm = UnitFullName and UnitFullName("player")
    if not Plain(name) then name = UnitName("player") end
    if not Plain(realm) or realm == "" then realm = GetRealmName and GetRealmName() or "?" end
    return tostring(name) .. "-" .. tostring(realm)
end

local function CheckBest(f)
    if f.time < BEST_MIN or f.damage.rate <= 0 then return end
    local key = CharKey()
    local old = db.best[key]
    if not old or f.damage.rate > old.dps then
        db.best[key] = { dps = f.damage.rate, time = f.time,
            date = date and date("%d/%m/%Y") or "" }
        if old then
            Say(string.format("new personal best: |cffffd100%s dps|r (old one was %s). Screenshot it before it fades.",
                Short(f.damage.rate), Short(old.dps)))
        end
    end
end

-------------------------------------------------------------------------------
-- The window
-------------------------------------------------------------------------------

local win, timerText, viewText, killText, rateText, rows, emptyText
local DrawFight -- forward

local function TipLine(left, right)
    GameTooltip:AddDoubleLine(left, right, 1, 1, 1, 1, 1, 1)
end

local function ShowTip(self)
    local d = self.data
    if not d or not d.amount then return end
    local v = db.view
    local f = history[viewing] and history[viewing][v]
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine(d.name)
    TipLine(VIEWS[v].what, Short(d.amount))
    TipLine(VIEWS[v].unit, Short(d.rate))
    if f and f.total > 0 then
        TipLine("Share", string.format("%.1f%%", d.amount / f.total * 100))
    end
    local fight = history[viewing]
    if v == "mana" then
        TipLine("Casts", d.casts)
        TipLine("Mana per cast", Short(d.amount / d.casts))
        -- what all that blue juice bought you
        local dmg = fight and fight.damage.byName[d.name]
        local heal = fight and fight.healing.byName[d.name]
        if dmg then TipLine("Damage per mana", string.format("%.2f", dmg.amount / d.amount)) end
        if heal then TipLine("Healing per mana", string.format("%.2f", heal.amount / d.amount)) end
    elseif v == "damage" or v == "healing" then
        local m = fight and fight.mana.byName[d.name]
        if m and m.amount > 0 then
            TipLine(VIEWS[v].what .. " per mana", string.format("%.2f", d.amount / m.amount))
        end
    end
    GameTooltip:Show()
end

local function DragStart() if not db.locked then win:StartMoving() end end
local function DragStop() win:StopMovingOrSizing(); win:SavePos() end

local function MakeRow(i)
    local r = CreateFrame("Frame", nil, win)
    r:SetSize(WIDTH - 8, ROW_H)
    r:SetPoint("TOPLEFT", 4, -20 - (i - 1) * (ROW_H + 1))

    local bar = r:CreateTexture(nil, "BORDER")
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("BOTTOMLEFT")
    bar:SetColorTexture(1, 1, 1, 1)
    r.bar = bar

    local name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    name:SetPoint("LEFT", 3, 0)
    name:SetPoint("RIGHT", -90, 0)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    r.name = name

    local val = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    val:SetPoint("RIGHT", -3, 0)
    val:SetJustifyH("RIGHT")
    r.val = val

    r:EnableMouse(true)
    r:SetScript("OnEnter", ShowTip)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:RegisterForDrag("LeftButton") -- let drags fall through to the window
    r:SetScript("OnDragStart", DragStart)
    r:SetScript("OnDragStop", DragStop)
    r:Hide()
    return r
end

local function ClassColour()
    local _, class = UnitClass("player")
    local c = (CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS or {})[class]
    if c then return c.r, c.g, c.b end
    return 0.9, 0.5, 0.2
end

local function Resize(n)
    win:SetHeight(24 + math.max(n, 1) * (ROW_H + 1))
end

local SKULL = "|TInterface\\TargetingFrame\\UI-TargetingFrame-Skull:12:12|t"

local function DrawHeader()
    local label = VIEWS[db.view].label
    if not inCombat and viewing > 1 then
        label = label .. " |cffaaaaaa(" .. (viewing - 1) .. " back)|r"
    end
    viewText:SetText(label)
    local kills = inCombat and Kills() or (history[viewing] and history[viewing].kills) or 0
    killText:SetText(kills > 0 and (SKULL .. kills) or "")
end

local function SetView(v)
    if not VIEWS[v] then return end
    db.view = v
    rateText:SetText("")
    DrawHeader()
    if not inCombat then DrawFight() end
end

local function Flick(delta)
    if inCombat then return end
    viewing = math.max(1, math.min(#history, viewing + delta))
    DrawFight()
end

local function BuildWindow()
    win = CreateFrame("Frame", "PewMeterFrame", UIParent)
    win:SetSize(WIDTH, 60)
    win:SetClampedToScreen(true)
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", DragStart)
    win:SetScript("OnDragStop", DragStop)
    function win:SavePos()
        local p, _, rp, x, y = self:GetPoint()
        db.point = { p, rp, x, y }
    end
    local pt = db.point
    win:SetPoint(pt[1], UIParent, pt[2], pt[3], pt[4])

    local bg = win:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, db.alpha)
    win.bg = bg
    win:SetScale(db.scale)

    -- Header: click flips the view, scroll flicks through old fights.
    local head = CreateFrame("Button", nil, win)
    head:SetPoint("TOPLEFT")
    head:SetPoint("TOPRIGHT")
    head:SetHeight(18)
    head:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    head:RegisterForDrag("LeftButton")
    head:SetScript("OnDragStart", DragStart)
    head:SetScript("OnDragStop", DragStop)
    head:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            for k, v in pairs(VIEWS) do
                if v.next == db.view then SetView(k) return end
            end
        else
            SetView(VIEWS[db.view].next)
        end
    end)
    head:EnableMouseWheel(true)
    head:SetScript("OnMouseWheel", function(_, delta) Flick(delta) end) -- up = older
    head:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Pew Meter")
        GameTooltip:AddLine("Click: Dmg > Heal > Mana > Taken > Stats", 1, 1, 1)
        GameTooltip:AddLine("Right-click: back one view", 1, 1, 1)
        GameTooltip:AddLine("Scroll: flick through your last " .. HISTORY .. " fights", 1, 1, 1)
        GameTooltip:Show()
    end)
    head:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local hbg = head:CreateTexture(nil, "BORDER")
    hbg:SetAllPoints()
    hbg:SetColorTexture(0, 0, 0, 0.5)

    timerText = head:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    timerText:SetPoint("LEFT", 6, 0)
    timerText:SetText("0:00")

    viewText = head:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    viewText:SetPoint("LEFT", timerText, "RIGHT", 6, 0)

    killText = head:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    killText:SetPoint("LEFT", viewText, "RIGHT", 6, 0)

    rateText = head:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    rateText:SetPoint("RIGHT", -6, 0)
    rateText:SetJustifyH("RIGHT")

    emptyText = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    emptyText:SetPoint("TOPLEFT", 8, -22)

    rows = {}
    for i = 1, MAX_ROWS do rows[i] = MakeRow(i) end
    Resize(1)
    DrawHeader()
end

local EMPTY = {
    damage = "Go hit something.",
    healing = "No heals. Living dangerously.",
    mana = "No mana spent. Rage monster?",
    taken = "Untouched. Smug.",
    stats = "No fights yet.",
}

local function ShowRows(n)
    for i = n + 1, MAX_ROWS do rows[i]:Hide(); rows[i].data = nil end
    Resize(n)
    emptyText:SetText(EMPTY[db.view])
    emptyText:SetShown(n == 0)
end

local function FillRows(list, total, colour)
    local r, g, b = ClassColour()
    if colour then r, g, b = colour[1], colour[2], colour[3] end
    local n = math.min(db.rows, #list)
    local top = list[1] and list[1].amount or 1
    for i = 1, n do
        local s, row = list[i], rows[i]
        row.data = s
        row.name:SetText(s.name)
        local pct = total > 0 and s.amount / total * 100 or 0
        row.val:SetText(string.format("%s  %.1f%%", Short(s.rate), pct))
        row.bar:SetWidth(math.max(1, (WIDTH - 8) * s.amount / top))
        if s.pet then row.bar:SetVertexColor(0.35, 0.6, 0.9, 0.45)
        else row.bar:SetVertexColor(r, g, b, 0.45) end
        row.bar:Show()
        row:Show()
    end
    ShowRows(n)
end

-- Plain label / value lines, no bars.
local function FillLines(lines)
    for i, l in ipairs(lines) do
        local row = rows[i]
        row.data = nil
        row.name:SetText(l[1])
        row.val:SetText(l[2])
        row.bar:Hide()
        row:Show()
    end
    ShowRows(#lines)
end

local function StatsLines(f, isLive)
    local L = {}
    local function add(a, b) table.insert(L, { a, b }) end
    local wait = "after the fight"
    add("Kills", tostring(isLive and Kills() or f.kills or 0))
    if isLive then
        add("Damage taken", wait)
        add("Interrupts", wait)
        add("Dispels / purges", wait)
    else
        add("Damage taken", Short(f.taken.total) .. " (" .. Short(f.taken.rate) .. " dtps)")
        add("Interrupts", tostring(f.interrupts))
        add("Dispels / purges", tostring(f.dispels))
    end
    local xp = isLive and live.xp or f.xp
    if ReadXP() or (xp or 0) > 0 then
        add("XP this fight", Short(xp or 0))
        local secs = sessionStart and (GetTime() - sessionStart) or 0
        if secs > 60 then add("XP / hour (session)", Short(sessionXP / secs * 3600)) end
    end
    local down
    if isLive then down = live.downtime else down = f.downtime end
    add("Downtime before pull", down and Clock(down) or "first fight")
    local secs = sessionStart and (GetTime() - sessionStart) or 0
    if secs > 0 then
        local inFight = combatTotal + (isLive and (GetTime() - startTime) or 0)
        add("In combat (session)", string.format("%.1f%%", math.min(100, inFight / secs * 100)))
    end
    local best = db.best[CharKey()]
    add("Best DPS", best and (Short(best.dps) .. " (" .. best.date .. ")") or "none yet")
    return L
end

-- After combat: real numbers, bars and percentages.
function DrawFight()
    if not win then return end
    local f = history[viewing]
    timerText:SetText(Clock(f and f.time or 0))
    DrawHeader()
    if not f then
        rateText:SetText("")
        ShowRows(0)
        return
    end
    if db.view == "stats" then
        rateText:SetText(Short(f.damage.rate) .. " dps")
        FillLines(StatsLines(f))
        return
    end
    local v = f[db.view]
    rateText:SetText(Short(v.rate) .. " " .. VIEWS[db.view].unit)
    FillRows(v.spells, v.total, VIEWS[db.view].colour)
end

-- Blizzard's per-source rate for the whole fight, pets included. Secret.
local function LiveRate(meterType, unit)
    local ok, sess = pcall(DM.GetCombatSessionFromType, SESSION_CURRENT, meterType)
    if ok and type(sess) == "table" and type(sess.combatSources) == "table" then
        for _, c in ipairs(sess.combatSources) do
            if c.isLocalPlayer == true then
                rateText:SetText(Num(c.amountPerSecond) .. " " .. unit)
                return
            end
        end
    end
end

-- In combat: secret numbers can be shown, not measured. No bars, no maths.
local function DrawLive()
    local secs = GetTime() - startTime
    timerText:SetText(Clock(secs))
    CheckDead("target")
    DrawHeader()
    local view = VIEWS[db.view]
    if db.view == "mana" then
        -- our own numbers, so the full treatment works mid-fight
        local m = ManaFight(math.max(secs, 1))
        rateText:SetText(Short(m.rate) .. " " .. view.unit)
        FillRows(m.spells, m.total, view.colour)
        return
    elseif db.view == "stats" then
        LiveRate(T.dps, "dps")
        FillLines(StatsLines(nil, true))
        return
    end
    local src = MySource(view.live)
    if not src then return end
    local spells = src.combatSpells
    local n = 0
    if type(spells) == "table" then
        for i, s in ipairs(spells) do
            if i > db.rows then break end
            local row = rows[i]
            row.data = nil
            row.name:SetText(SpellName(s.spellID))
            row.val:SetText(Num(s.amountPerSecond))
            row.bar:Hide()
            row:Show()
            n = i
        end
    end
    ShowRows(n)
    LiveRate(view.live, view.unit)
end

local function SafeLive()
    local ok, err = pcall(DrawLive)
    if not ok and db.debug then Say(tostring(err)) end
end

local function UpdateVisibility()
    if not win then return end
    local show = db.shown and (not db.auto or inCombat or (win.lingerUntil or 0) > GetTime())
    win:SetShown(show)
end

-------------------------------------------------------------------------------
-- Combat flow
-------------------------------------------------------------------------------

local ticker
local tries = 0
local pending -- { duration, live } for the fight waiting to be read
local lastFightLive -- the live table belonging to history[1]

-- Late kills and XP (inside GRACE) land on the fight they belong to.
Refresh = function()
    if not win then return end
    if inCombat then DrawHeader(); return end
    if lastFightLive == live and history[1] then
        history[1].kills = Kills()
        history[1].xp = live.xp or 0
        if viewing == 1 then DrawFight() end
    end
end

local function TryRead()
    if inCombat or not pending then return end
    local f = ReadFight(pending.duration)
    if f then
        local l = pending.live
        f.kills = math.max(l.scanKills, l.xpKills)
        f.xp = l.xp or 0
        f.downtime = l.downtime
        if pending.replace and history[1] then
            history[1] = f -- late meter update for the same fight
        else
            table.insert(history, 1, f)
            if #history > HISTORY then table.remove(history) end
            CheckBest(f)
        end
        lastFightLive = l
        pending.replace = true
        viewing = 1
        DrawFight()
    elseif tries < 5 then
        tries = tries + 1
        C_Timer.After(0.4, TryRead)
    end
end

local function NewLive()
    return { seenDead = {}, scanKills = 0, xpKills = 0, xp = 0, mana = {}, manaOrder = {} }
end

local function CombatStart()
    local prevEnd = startTime and endTime or nil
    inCombat, startTime = true, GetTime()
    win.lingerUntil = nil
    pending = nil
    live = NewLive()
    live.downtime = prevEnd and (startTime - prevEnd) or nil
    costCache = {}
    for _, c in ipairs(recent) do
        if startTime - c.t <= PREPULL then AddMana(c.id) end
    end
    recent = {}
    viewing = 1
    rateText:SetText("")
    UpdateVisibility()
    if not ticker then ticker = C_Timer.NewTicker(0.5, SafeLive) end
    SafeLive()
end

local function CombatEnd()
    if not inCombat then return end
    inCombat = false
    endTime = GetTime()
    local duration = endTime - startTime
    combatTotal = combatTotal + duration
    if ticker then ticker:Cancel(); ticker = nil end
    CheckDead("target")
    timerText:SetText(Clock(duration))
    pending = { duration = duration, live = live }
    tries = 0
    C_Timer.After(0.3, TryRead)
    if db.auto then
        win.lingerUntil = GetTime() + LINGER
        C_Timer.After(LINGER + 0.1, UpdateVisibility)
    end
end

-------------------------------------------------------------------------------
-- Bits the config window (Config.lua) uses
-------------------------------------------------------------------------------

ns.VIEW_ORDER = { "damage", "healing", "mana", "taken", "stats" }
ns.VIEWS = VIEWS
ns.MAX_ROWS = MAX_ROWS

local function ApplySettings()
    if not win then return end
    win:SetScale(db.scale)
    win.bg:SetColorTexture(0, 0, 0, db.alpha)
    UpdateVisibility()
    if not inCombat then DrawFight() end
end

function ns.SetOption(key, value)
    db[key] = value
    ApplySettings()
    if ns.UpdateMinimapButton then ns.UpdateMinimapButton() end
    if ns.RefreshConfig then ns.RefreshConfig() end
end

function ns.SetView(v)
    if win then SetView(v) end
    if ns.RefreshConfig then ns.RefreshConfig() end
end

function ns.ResetWindow()
    db.point = DEFAULTS.point
    db.shown = true
    if win then
        win:ClearAllPoints()
        win:SetPoint(db.point[1], UIParent, db.point[2], db.point[3], db.point[4])
    end
    ns.SetOption("shown", true)
end

function ns.ResetBest()
    db.best[CharKey()] = nil
    if ns.RefreshConfig then ns.RefreshConfig() end
    if not inCombat then DrawFight() end
end

function ns.BestText()
    local best = db.best[CharKey()]
    if not best then return "No best DPS yet. Go set one." end
    return string.format("Best DPS on this character: |cffffd100%s|r over %s (%s)",
        Short(best.dps), Clock(best.time), best.date)
end

function ns.Running() return win ~= nil end

-------------------------------------------------------------------------------
-- Setup
-------------------------------------------------------------------------------

live = NewLive()

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(_, event, arg1, _, arg3)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        OnCast(arg3)
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        CheckDead(arg1)
    elseif event == "CHAT_MSG_COMBAT_XP_GAIN" then
        OnXPMessage(arg1)
    elseif event == "PLAYER_XP_UPDATE" then
        OnXPUpdate()
    elseif event == "ADDON_LOADED" and arg1 == ADDON then
        PewMeterDB = PewMeterDB or {}
        db = PewMeterDB
        for k, v in pairs(DEFAULTS) do
            if db[k] == nil then db[k] = v end
        end
        db.rows = math.max(1, math.min(MAX_ROWS, tonumber(db.rows) or 6))
        if not VIEWS[db.view] then db.view = "damage" end
        ns.db = db
    elseif event == "PLAYER_LOGIN" then
        local ok, why = Available()
        if not ok then
            Say("can't run: " .. tostring(why) .. ". Sad pew.")
            return
        end
        sessionStart = GetTime()
        lastXP, lastXPMax = ReadXP()
        BuildWindow()
        f:RegisterEvent("PLAYER_REGEN_DISABLED")
        f:RegisterEvent("PLAYER_REGEN_ENABLED")
        f:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
        f:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
        f:RegisterEvent("CHAT_MSG_COMBAT_XP_GAIN")
        f:RegisterEvent("PLAYER_XP_UPDATE")
        pcall(f.RegisterEvent, f, "DAMAGE_METER_COMBAT_SESSION_UPDATED")
        if InCombatLockdown() then CombatStart() else DrawFight() end
        UpdateVisibility()
        if ns.InitMinimapButton then ns.InitMinimapButton() end
    elseif event == "PLAYER_REGEN_DISABLED" then
        CombatStart()
    elseif event == "PLAYER_REGEN_ENABLED" then
        CombatEnd()
    elseif event == "DAMAGE_METER_COMBAT_SESSION_UPDATED" then
        -- Late totals (a DoT or HoT ticking after combat dropped). Cheap re-read.
        if not inCombat and pending and pending.replace then
            tries = 5
            TryRead()
        end
    end
end)

local function OnOff(v) return v and "|cff00ff00on|r" or "|cffff5555off|r" end

local VIEW_ALIASES = { damage = "damage", dmg = "damage", dps = "damage",
    healing = "healing", heal = "healing", heals = "healing", hps = "healing",
    mana = "mana", taken = "taken", dtps = "taken", stats = "stats" }

SLASH_PEWMETER1 = "/pew"
SLASH_PEWMETER2 = "/pewmeter"
SlashCmdList.PEWMETER = function(arg)
    local first = (arg or ""):lower():match("^%s*(%S*)")
    if first == "" or first == "config" or first == "options" then
        if ns.ToggleConfig then ns.ToggleConfig(first ~= "") end
        return
    elseif first == "minimap" then
        ns.SetOption("showMinimap", not db.showMinimap)
        Say("minimap button " .. (db.showMinimap and "|cff00ff00on|r" or "|cffff5555off|r") .. ".")
        return
    end
    if not win then
        local _, why = Available()
        Say("not running: " .. tostring(why or "still loading") .. ".")
        return
    end
    local cmd, rest = (arg or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
    if VIEW_ALIASES[cmd] then
        ns.SetView(VIEW_ALIASES[cmd])
    elseif cmd == "back" or cmd == "older" then
        Flick(1)
    elseif cmd == "next" or cmd == "newer" then
        Flick(-1)
    elseif cmd == "show" or cmd == "hide" then
        ns.SetOption("shown", cmd == "show")
    elseif cmd == "toggle" then
        ns.SetOption("shown", not db.shown)
    elseif cmd == "auto" then
        ns.SetOption("auto", not db.auto)
        Say("hide out of combat: " .. OnOff(db.auto) .. ".")
    elseif cmd == "lock" then
        ns.SetOption("locked", not db.locked)
        Say("window " .. (db.locked and "locked. Stay." or "unlocked. Drag me about."))
    elseif cmd == "pets" then
        ns.SetOption("pets", not db.pets)
        Say("pet and totem damage and healing: " .. OnOff(db.pets) .. ". Counts from the next fight.")
    elseif cmd == "rows" then
        local n = tonumber(rest)
        if n then ns.SetOption("rows", math.max(1, math.min(MAX_ROWS, math.floor(n)))) end
        Say("showing " .. db.rows .. " abilities (1 to " .. MAX_ROWS .. ").")
    elseif cmd == "reset" then
        ns.ResetWindow()
        Say("window's back in the middle-ish.")
    elseif cmd == "best" and rest == "reset" then
        ns.ResetBest()
        Say("best DPS wiped. Fresh start, fresh glory.")
    elseif cmd == "report" then
        local fi = history[viewing]
        if not fi then Say("no fight yet. Go pew something."); return end
        local d, h, m, t = fi.damage, fi.healing, fi.mana, fi.taken
        Say(string.format("%s fight, %d kills: %s dps, %s hps, %s mana spent, %s damage taken, %d interrupts, %d dispels, %s XP",
            Clock(fi.time), fi.kills or 0, Short(d.rate), Short(h.rate), Short(m.total), Short(t.total),
            fi.interrupts, fi.dispels, Short(fi.xp or 0)))
        local v = db.view ~= "stats" and fi[db.view] or d
        local unit = VIEWS[db.view].unit or "dps"
        for i = 1, math.min(db.rows, #v.spells) do
            local s = v.spells[i]
            print(string.format("   %s: %s %s (%.1f%%)", s.name, Short(s.rate), unit,
                s.amount / v.total * 100))
        end
    elseif cmd == "debug" then
        db.debug = not db.debug
        Say("debug " .. OnOff(db.debug) .. ".")
    else
        Say("window " .. OnOff(db.shown) .. ", auto-hide " .. OnOff(db.auto) .. ", pets " .. OnOff(db.pets)
            .. ", locked " .. OnOff(db.locked) .. ", rows " .. db.rows .. ", view " .. db.view)
        Say("views: /pew damage | healing | mana | taken | stats")
        Say("/pew (settings) | help | minimap | back | next | show | hide | toggle | auto | lock | pets | rows N | report | reset | best reset")
    end
end
end)
