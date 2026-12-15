local _, Esky = ... Esky:AddFile("UltimateMage", function(...) local _, ns = ...
if ns.skip then return end
-- Ultimate Mage - Polymorph timer
-- A small bar with whoever you've turned into livestock and how long the
-- sheep has left. It flashes near the end so you can re-sheep in time, and
-- shouts "Broken!" when someone (it's always the warrior) breaks it early.
--
-- No combat log on Forever, so this works from your own casts:
--   UNIT_SPELLCAST_SENT tells us who you aimed at, UNIT_SPELLCAST_SUCCEEDED
--   that it landed. The time comes from the rank you cast; whenever the sheep
--   is your target, focus, mouseover or has a nameplate, the real debuff is
--   read instead (and its absence means it broke). If the game hides the
--   debuff, the timer just keeps counting.

local UC = UltimateCombat

-- Rank / variant -> seconds (classic numbers; the debuff corrects them when visible).
local DURATIONS = {
    [118] = 20, [12824] = 30, [12825] = 40, [12826] = 50,
    [28272] = 50, [28271] = 50, [28270] = 50, [61305] = 50, [61721] = 50, [61780] = 50,
}
local DEFAULT_DURATION = 50

local M = {
    defaults = {
        enabled = true,
        width = 200,
        height = 22,
        warnSeconds = 5,   -- flash this long before it runs out
        chatWarn = false,  -- also a line in your own chat at the warn time
        point = { "CENTER", "CENTER", 0, -90 },
    },
}

local frame
local preview, testUntil = false, nil
local accum = 0
local sheep          -- { name, guid, start, untilT, spell, icon, warned, brokenAt }
local pending        -- { name, guid, castGUID }
local polyNames = {}

local function IsPoly(spellID)
    if DURATIONS[spellID] then return true end
    local n = UC.GetSpellName(spellID)
    return n ~= nil and polyNames[n:lower()] == true
end

local function BuildNames()
    polyNames = {}
    for id in pairs(DURATIONS) do
        local n = UC.GetSpellName(id)
        if n then polyNames[n:lower()] = true end
    end
    polyNames["polymorph"] = true
    polyNames["polymorph: pig"] = true
    polyNames["polymorph: turtle"] = true
end

-- A unit token that is the sheep right now, if any.
local function FindUnit(guid)
    if not guid then return end
    local function Is(token)
        local g = UC.Clean(UnitGUID(token))
        return g ~= nil and g == guid
    end
    for _, t in ipairs({ "target", "focus", "mouseover" }) do
        local ok, yes = pcall(Is, t)
        if ok and yes then return t end
    end
    for i = 1, 40 do
        local t = "nameplate" .. i
        local ok, yes = pcall(Is, t)
        if ok and yes then return t end
    end
end

-- Your Polymorph on a unit: "found", aura | "absent" | "hidden".
local function ScanUnit(unit)
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return "hidden" end
    for i = 1, 40 do
        local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HARMFUL|PLAYER")
        if not ok or UC.IsSecret(a) then return "hidden" end
        if a == nil then return "absent" end
        local okI, id = pcall(function() return a.spellId end)
        local okN, n = pcall(function() return a.name end)
        id, n = okI and UC.Clean(id) or nil, okN and UC.Clean(n) or nil
        if (id and DURATIONS[id]) or (type(n) == "string" and polyNames[n:lower()]) then return "found", a end
    end
    return "absent"
end

---------------------------------------------------------------------------
-- Display
---------------------------------------------------------------------------

local function Create()
    frame = CreateFrame("Frame", "UltimateMagePolymorph", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    if frame.SetBackdrop then
        frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
        frame:SetBackdropColor(0, 0, 0, 0.55)
    end
    frame.icon = frame:CreateTexture(nil, "ARTWORK")
    frame.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    frame.bar = CreateFrame("StatusBar", nil, frame)
    frame.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    frame.bar:SetStatusBarColor(0.41, 0.80, 0.94)
    frame.bar:SetMinMaxValues(0, 1)
    frame.name = frame.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.name:SetPoint("LEFT", 4, 0)
    frame.name:SetJustifyH("LEFT")
    frame.time = frame.bar:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    frame.time:SetPoint("RIGHT", -4, 0)
    frame.name:SetPoint("RIGHT", frame.time, "LEFT", -4, 0)
    frame.flash = frame:CreateAnimationGroup()
    frame.flash:SetLooping("BOUNCE")
    local a = frame.flash:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(0.35)
    a:SetDuration(0.3)
    UC:MakeMovable(frame, M.db, function() return M.moving end)
    frame:Hide()
end

local function Layout()
    if not frame then return end
    local db = M.db
    frame:SetSize(db.width, db.height)
    frame.icon:ClearAllPoints()
    frame.icon:SetPoint("TOPLEFT", 0, 0)
    frame.icon:SetSize(db.height, db.height)
    frame.bar:ClearAllPoints()
    frame.bar:SetPoint("TOPLEFT", frame.icon, "TOPRIGHT", 2, 0)
    frame.bar:SetPoint("BOTTOMRIGHT", 0, 0)
end

local function Update()
    if not frame then return end
    local db, Lt = M.db, UC.L
    local now = GetTime()
    if testUntil and now >= testUntil then testUntil = nil end
    local showAll = preview or testUntil ~= nil

    if showAll and not sheep then
        frame.icon:SetTexture(UC.GetSpellIcon(118) or 136071)
        frame.name:SetText(Lt.POLY_SAMPLE)
        frame.time:SetText("12")
        frame.bar:SetValue(0.4)
        frame.bar:SetStatusBarColor(0.41, 0.80, 0.94)
        frame:Show()
        return
    end
    if not sheep then
        frame.flash:Stop(); frame:Hide()
        return
    end

    -- Broken: show it for a moment, then go.
    if sheep.brokenAt then
        if now - sheep.brokenAt > 3 then sheep = nil; frame.flash:Stop(); frame:Hide(); return end
        frame.time:SetText("")
        frame.name:SetText(string.format(Lt.POLY_BROKEN, sheep.name or "?"))
        frame.bar:SetValue(1)
        frame.bar:SetStatusBarColor(0.85, 0.15, 0.15)
        frame.flash:Stop()
        frame:Show()
        return
    end

    -- Look at the real debuff whenever the sheep is a unit we can see.
    local unit = FindUnit(sheep.guid)
    if unit then
        if UC.Clean(UnitIsDead(unit)) then sheep = nil; frame.flash:Stop(); frame:Hide(); return end
        local state, aura = ScanUnit(unit)
        if state == "found" then
            local exp = UC.Clean(aura.expirationTime)
            local dur = UC.Clean(aura.duration)
            if exp and exp > 0 then sheep.untilT = exp end
            if dur and dur > 0 then sheep.duration = dur end
        elseif state == "absent" and now - sheep.start > 0.7 then
            sheep.brokenAt = now
            return Update()
        end
    end

    local left = sheep.untilT - now
    if left <= 0 then sheep = nil; frame.flash:Stop(); frame:Hide(); return end
    frame.icon:SetTexture(sheep.icon or 136071)
    frame.name:SetText(sheep.name or "?")
    frame.time:SetText(string.format("%d", math.ceil(left)))
    frame.bar:SetValue(left / math.max(1, sheep.duration))
    if left <= db.warnSeconds then
        frame.bar:SetStatusBarColor(1, 0.82, 0)
        if not frame.flash:IsPlaying() then frame.flash:Play() end
        if db.chatWarn and not sheep.warned then
            sheep.warned = true
            UC:Print(string.format(Lt.POLY_WARN, sheep.name or "?", math.ceil(left)))
        end
    else
        frame.bar:SetStatusBarColor(0.41, 0.80, 0.94)
        frame.flash:Stop()
    end
    frame:Show()
end

local function OnUpdate(_, dt)
    accum = accum + dt
    if accum < 0.1 then return end
    accum = 0
    Update()
end

---------------------------------------------------------------------------
-- Casts
---------------------------------------------------------------------------

-- Who did you aim at? The name from the game, and its GUID if a unit we can
-- see has that name (your target first).
local function Aimed(targetName)
    targetName = UC.Clean(targetName)
    for _, t in ipairs({ "target", "focus", "mouseover" }) do
        local n = UC.Clean(UnitName(t))
        if n and (not targetName or targetName == "" or n == targetName) then
            return n, UC.Clean(UnitGUID(t))
        end
    end
    return targetName
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, ...)
    if event == "UNIT_SPELLCAST_SENT" then
        local _, targetName, castGUID, spellID = ...
        spellID = UC.Clean(spellID)
        if spellID and IsPoly(spellID) then
            local name, guid = Aimed(targetName)
            pending = { name = name, guid = guid, castGUID = UC.Clean(castGUID) }
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local _, castGUID, spellID = ...
        spellID = UC.Clean(spellID)
        if not spellID or not IsPoly(spellID) then return end
        castGUID = UC.Clean(castGUID)
        local p = pending
        if not p or (p.castGUID and castGUID and p.castGUID ~= castGUID) then
            local name, guid = Aimed(nil)
            p = { name = name, guid = guid }
        end
        pending = nil
        local now = GetTime()
        local dur = DURATIONS[spellID] or DEFAULT_DURATION
        sheep = { name = p.name, guid = p.guid, start = now, untilT = now + dur, duration = dur,
                  spell = spellID, icon = UC.GetSpellIcon(spellID) }
        Update()
    elseif event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_INTERRUPTED" then
        local _, castGUID = ...
        castGUID = UC.Clean(castGUID)
        if pending and (not castGUID or pending.castGUID == castGUID) then pending = nil end
    elseif event == "PLAYER_DEAD" then
        sheep = nil
        Update()
    end
end)

-- /umage poly
function M:Report()
    local Lt = UC.L
    if not sheep or sheep.brokenAt then UC:Print(Lt.POLY_NONE); return end
    UC:Print(string.format(Lt.POLY_NOW, sheep.name or "?", math.max(0, math.ceil(sheep.untilT - GetTime())),
        FindUnit(sheep.guid) and Lt.POLY_SEEN or Lt.POLY_GUESS))
end

function M:ApplySettings() Layout(); Update() end

function M:Enable()
    if not frame then Create() end
    BuildNames()
    Layout()
    frame:SetScript("OnUpdate", OnUpdate)
    events:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
    events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    events:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
    events:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
    events:RegisterEvent("PLAYER_DEAD")
    Update()
end

function M:Disable()
    events:UnregisterAllEvents()
    sheep, pending = nil, nil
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

UC:RegisterModule("Polymorph", M, "MAGE")
end)
