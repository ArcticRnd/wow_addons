local _, Esky = ... Esky:AddFile("UltimateWarlock", function(...) local _, ns = ...
if ns.skip then return end
-- Ultimate Warlock - DoT and curse timers
-- A short stack of bars, one for each of your DoTs, curses and crowd control
-- on your target (Corruption, Immolate, Curse of Agony, Siphon Life, Fear,
-- Banish...), longest at the bottom, so you can see what's about to drop off.
-- A bar turns red in its last few seconds ("refresh me").
--
-- It reads your debuffs from the target whenever the game lets it. When the
-- game hides them (Forever can, in combat), it falls back to timers from
-- your own casts on that target, with the usual durations below.

local UC = UltimateCombat
local S = ns.Stock

-- Fallback durations (seconds), by English name and first-rank spell ID.
local SPELLS = {
    { id = 172,   names = { "Corruption" },            duration = 18 },
    { id = 348,   names = { "Immolate" },              duration = 15 },
    { id = 980,   names = { "Curse of Agony" },        duration = 24 },
    { id = 18265, names = { "Siphon Life" },           duration = 30 },
    { id = 30108, names = { "Unstable Affliction" },   duration = 18 },
    { id = 603,   names = { "Curse of Doom" },         duration = 60 },
    { id = 702,   names = { "Curse of Weakness" },     duration = 120 },
    { id = 704,   names = { "Curse of Recklessness" }, duration = 120 },
    { id = 1714,  names = { "Curse of Tongues" },      duration = 30 },
    { id = 1490,  names = { "Curse of the Elements" }, duration = 300 },
    { id = 17862, names = { "Curse of Shadow" },       duration = 300 },
    { id = 18223, names = { "Curse of Exhaustion" },   duration = 12 },
    { id = 5782,  names = { "Fear" },                  duration = 20 },
    { id = 710,   names = { "Banish" },                duration = 30 },
    { id = 1098,  names = { "Enslave Demon" },         duration = 300 },
    { id = 6789,  names = { "Death Coil" },            duration = 3 },
    { id = 5484,  names = { "Howl of Terror" },        duration = 15 },
    { id = 6358,  names = { "Seduction" },             duration = 15 },
}

local MAX_BARS = 8

local M = {
    defaults = {
        enabled = true,
        width = 200,
        height = 18,
        warnSeconds = 3,     -- red bar in the last few seconds
        curses = true,       -- also the long curses (Weakness, Elements, Shadow...)
        point = { "CENTER", "CENTER", 220, -60 },
    },
}

local frame, bars = nil, {}
local preview, testUntil = false, nil
local accum = 0
local byName = {}    -- lowercase spell name -> def
local casts = {}     -- target GUID -> { lowercase name -> { start, duration, icon, name } }
local LONG = 60      -- a curse lasting longer than this counts as a "long curse"

local function Resolve()
    byName = {}
    for _, d in ipairs(SPELLS) do
        for _, n in ipairs(S.NamesOf(d)) do byName[n:lower()] = d end
    end
end

---------------------------------------------------------------------------
-- What's on the target
---------------------------------------------------------------------------

-- Your debuffs on the target from the game: list of { name, icon, left, duration },
-- or nil when the game hides them.
local function ReadTarget()
    local out = {}
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 40 do
            local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "target", i, "HARMFUL|PLAYER")
            if not ok or UC.IsSecret(a) then return nil end
            if a == nil then break end
            local okN, n = pcall(function() return a.name end)
            n = okN and UC.Clean(n) or nil
            if type(n) ~= "string" then return nil end
            local exp, dur = UC.Clean(a.expirationTime), UC.Clean(a.duration)
            out[#out + 1] = { name = n, icon = UC.Clean(a.icon), duration = dur,
                              left = (exp and exp > 0) and math.max(0, exp - GetTime()) or nil }
        end
        return out
    end
    if UnitDebuff then
        for i = 1, 40 do
            local ok, n, icon, _, _, dur, exp = pcall(UnitDebuff, "target", i, "PLAYER")
            if not ok or UC.IsSecret(n) then return nil end
            if n == nil then break end
            -- some old clients return a rank string second
            if type(icon) == "string" and not icon:find("\\") and type(exp) ~= "number" then return nil end
            dur, exp = UC.Clean(dur), UC.Clean(exp)
            out[#out + 1] = { name = n, icon = UC.Clean(icon), duration = dur,
                              left = (exp and exp > 0) and math.max(0, exp - GetTime()) or nil }
        end
        return out
    end
    return nil
end

-- Your casts on this target that should still be running.
local function FromCasts(guid)
    local out, now = {}, GetTime()
    for key, c in pairs(casts[guid] or {}) do
        local left = c.start + c.duration - now
        if left > 0 then
            out[#out + 1] = { name = c.name, icon = c.icon, duration = c.duration, left = left }
        else
            casts[guid][key] = nil
        end
    end
    return out
end

local function Wanted(list)
    local out = {}
    for _, d in ipairs(list) do
        local def = byName[d.name:lower()]
        local long = (def and def.duration > LONG) or (d.duration and d.duration > LONG)
        if not long or M.db.curses then out[#out + 1] = d end
    end
    table.sort(out, function(a, b) return (a.left or 9999) < (b.left or 9999) end)
    return out
end

---------------------------------------------------------------------------
-- Display
---------------------------------------------------------------------------

local function CreateBar(i)
    local f = CreateFrame("Frame", nil, frame)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetPoint("LEFT")
    f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    f.bar = CreateFrame("StatusBar", nil, f)
    f.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    f.bar:SetMinMaxValues(0, 1)
    local bg = f.bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.5)
    f.name = f.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.name:SetPoint("LEFT", 4, 0)
    f.time = f.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.time:SetPoint("RIGHT", -4, 0)
    f:Hide()
    return f
end

local function Layout()
    if not frame then return end
    local db = M.db
    frame:SetSize(db.width, MAX_BARS * (db.height + 2))
    for i, f in ipairs(bars) do
        f:SetSize(db.width, db.height)
        f.icon:SetSize(db.height, db.height)
        f.bar:ClearAllPoints()
        f.bar:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 2, 0)
        f.bar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
        f:ClearAllPoints()
        -- soonest to drop off on top
        f:SetPoint("TOP", frame, "TOP", 0, -(i - 1) * (db.height + 2))
    end
end

local SAMPLE = {
    { name = "Corruption", id = 172, left = 2.4, duration = 18 },
    { name = "Immolate", id = 348, left = 9, duration = 15 },
    { name = "Curse of Agony", id = 980, left = 17, duration = 24 },
}

local function Update()
    if not frame then return end
    local db = M.db
    local now = GetTime()
    if testUntil and now >= testUntil then testUntil = nil end
    local list
    if preview or testUntil then
        list = {}
        for _, s in ipairs(SAMPLE) do
            list[#list + 1] = { name = UC.GetSpellName(s.id) or s.name, icon = UC.GetSpellIcon(s.id),
                                left = s.left, duration = s.duration }
        end
    elseif UC.Clean(UnitExists("target")) and not UC.Clean(UnitIsDead("target")) then
        local seen = ReadTarget()
        if seen == nil then
            local guid = UC.Clean(UnitGUID("target"))
            seen = guid and FromCasts(guid) or {}
        end
        list = Wanted(seen)
    else
        list = {}
    end
    for i, f in ipairs(bars) do
        local d = list[i]
        if d then
            f.icon:SetTexture(d.icon or 136197)
            f.name:SetText(d.name)
            local left, dur = d.left, d.duration
            if left and dur and dur > 0 then
                f.bar:SetValue(math.min(1, left / dur))
                f.time:SetText(left >= 60 and string.format("%dm", math.ceil(left / 60)) or string.format("%.0f", math.ceil(left)))
            else
                f.bar:SetValue(1)
                f.time:SetText("")
            end
            if left and left <= db.warnSeconds then f.bar:SetStatusBarColor(0.9, 0.15, 0.15)
            else f.bar:SetStatusBarColor(0.58, 0.51, 0.79) end
            f:Show()
        else
            f:Hide()
        end
    end
end

local function OnUpdate(_, dt)
    accum = accum + dt
    if accum < 0.1 then return end
    accum = 0
    Update()
end

---------------------------------------------------------------------------
-- Your casts (the fallback when the target's debuffs are hidden)
---------------------------------------------------------------------------

local sentTarget = {}   -- cast GUID -> target GUID when the cast started

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, unit, a2, a3, a4)
    if event == "SPELLS_CHANGED" then
        Resolve()
    elseif event == "PLAYER_TARGET_CHANGED" then
        Update()
    elseif event == "UNIT_SPELLCAST_SENT" then
        -- unit, target name, castGUID, spellID (newer clients)
        local castGUID = UC.Clean(a3)
        if castGUID then sentTarget[castGUID] = UC.Clean(UnitGUID("target")) end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        -- unit, castGUID, spellID
        local castGUID, spellID = UC.Clean(a2), UC.Clean(a3)
        if not spellID then return end
        local n = UC.GetSpellName(spellID)
        local def = n and byName[n:lower()]
        if not def then return end
        local guid = (castGUID and sentTarget[castGUID]) or UC.Clean(UnitGUID("target"))
        if castGUID then sentTarget[castGUID] = nil end
        if not guid then return end
        casts[guid] = casts[guid] or {}
        casts[guid][n:lower()] = { start = GetTime(), duration = def.duration, name = n,
                                   icon = UC.GetSpellIcon(spellID) }
    elseif event == "PLAYER_REGEN_ENABLED" then
        -- forget timers that ran out (and targets we'll never see again)
        local now = GetTime()
        for guid, list in pairs(casts) do
            local any = false
            for _, c in pairs(list) do if c.start + c.duration > now then any = true end end
            if not any then casts[guid] = nil end
        end
        sentTarget = {}
    end
end)

-- /ulock dots
function M:Report()
    local Lt = UC.L
    if not UC.Clean(UnitExists("target")) then UC:Print(Lt.DOTS_NO_TARGET); return end
    local seen = ReadTarget()
    local how = Lt.DOTS_SEEN
    if seen == nil then
        local guid = UC.Clean(UnitGUID("target"))
        seen, how = guid and FromCasts(guid) or {}, Lt.DOTS_GUESS
    end
    if #seen == 0 then UC:Print(Lt.DOTS_NONE); return end
    for _, d in ipairs(Wanted(seen)) do
        UC:Print(string.format(Lt.DOTS_LINE, d.name, d.left and math.ceil(d.left) or 0, how))
    end
end

function M:ApplySettings() Layout(); Update() end

function M:Enable()
    if not frame then
        frame = CreateFrame("Frame", "UltimateWarlockDots", UIParent)
        for i = 1, MAX_BARS do bars[i] = CreateBar(i) end
        UC:MakeMovable(frame, self.db, function() return M.moving end)
        UC:AddMoverBackground(frame)
    end
    Resolve()
    events:RegisterEvent("SPELLS_CHANGED")
    events:RegisterEvent("PLAYER_TARGET_CHANGED")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
    events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    Layout()
    frame:Show()
    frame:SetScript("OnUpdate", OnUpdate)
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
    UC:ApplyLock(frame, locked)
    Update()
end

UC:RegisterModule("Dots", M, "WARLOCK")
end)
