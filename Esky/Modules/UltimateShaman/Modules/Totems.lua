local _, Esky = ... Esky:AddFile("UltimateShaman", function(...) local _, ns = ...
if ns.skip then return end
-- Ultimate Shaman - Totem timers
-- One icon per element (fire, earth, water, air) with the time your totem
-- has left, in the element's colour. In its last seconds the icon flashes so
-- you can drop a new one before the buff falls off. Totems from Call of the
-- Elements and friends show up the same way.
-- WoW: Forever has its own totem tracker too; this one sits wherever you
-- drag it, matches the other Ultimate Combat frames, and can be switched off
-- if you'd rather keep the game's.

local UC = UltimateCombat

-- The game's totem slots: 1 fire, 2 earth, 3 water, 4 air.
local ELEMENTS = {
    { slot = 2, key = "earth", rgb = { 0.62, 0.45, 0.22 } },
    { slot = 1, key = "fire",  rgb = { 0.95, 0.35, 0.10 } },
    { slot = 3, key = "water", rgb = { 0.20, 0.55, 1.00 } },
    { slot = 4, key = "air",   rgb = { 0.85, 0.90, 1.00 } },
}

local M = {
    defaults = {
        enabled = true,
        iconSize = 36,
        spacing = 6,
        vertical = false,
        showEmpty = false,  -- keep a dim spot for an element without a totem
        warnSeconds = 10,   -- flash this many seconds before the totem goes
        showNames = false,  -- totem name under the icon
        point = { "CENTER", "CENTER", 0, -180 },
    },
}

local frame, buttons = nil, {}
local preview, testUntil = false, nil
local accum = 0

-- haveTotem, name, secondsLeft, icon for one slot (nil when hidden or empty).
local function TotemInfo(slot)
    if not GetTotemInfo then return end
    local ok, have, name, start, duration, icon = pcall(GetTotemInfo, slot)
    if not ok then return end
    if UC.IsSecret(have) then return "hidden" end
    if not have then return end
    start, duration = UC.Clean(start), UC.Clean(duration)
    local left
    if start and duration and duration > 0 then left = math.max(0, start + duration - GetTime()) end
    return true, UC.Clean(name), left, UC.Clean(icon)
end

local function FormatTime(s)
    if not s then return "" end
    s = math.ceil(s)
    if s >= 60 then return string.format("%d:%02d", math.floor(s / 60), s % 60) end
    return string.format("%d", math.ceil(s))
end

local function CreateButton(el)
    local f = CreateFrame("Frame", nil, frame)
    f.tex = f:CreateTexture(nil, "ARTWORK")
    f.tex:SetAllPoints()
    f.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local border = f:CreateTexture(nil, "BACKGROUND")
    border:SetPoint("TOPLEFT", -2, 2)
    border:SetPoint("BOTTOMRIGHT", 2, -2)
    border:SetColorTexture(el.rgb[1], el.rgb[2], el.rgb[3], 1)
    f.time = f:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    f.time:SetPoint("BOTTOM", 0, 2)
    f.name = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.name:SetPoint("TOP", f, "BOTTOM", 0, -3)
    f.flash = f:CreateAnimationGroup()
    f.flash:SetLooping("BOUNCE")
    local a = f.flash:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(0.3)
    a:SetDuration(0.35)
    f.el = el
    f:Hide()
    return f
end

local function Layout()
    if not frame then return end
    local db = M.db
    local list = {}
    for _, b in ipairs(buttons) do
        b:SetSize(db.iconSize, db.iconSize)
        if b:IsShown() then list[#list + 1] = b end
    end
    local step = db.iconSize + db.spacing
    local n = math.max(1, #list)
    if db.vertical then
        frame:SetSize(db.iconSize, n * step - db.spacing)
    else
        frame:SetSize(n * step - db.spacing, db.iconSize)
    end
    for i, b in ipairs(list) do
        b:ClearAllPoints()
        if db.vertical then
            b:SetPoint("TOP", frame, "TOP", 0, -(i - 1) * step)
            b.name:ClearAllPoints()
            b.name:SetPoint("LEFT", b, "RIGHT", 6, 0)
        else
            b:SetPoint("LEFT", frame, "LEFT", (i - 1) * step, 0)
            b.name:ClearAllPoints()
            b.name:SetPoint("TOP", b, "BOTTOM", 0, -3)
        end
    end
end

local SAMPLE = { [1] = { "Searing Totem", 135825, 41 }, [2] = { "Strength of Earth Totem", 136023, 280 },
                 [3] = { "Mana Spring Totem", 136053, 7 }, [4] = { "Windfury Totem", 136114, 155 } }

local function Update()
    if not frame then return end
    local db = M.db
    local now = GetTime()
    if testUntil and now >= testUntil then testUntil = nil end
    local showAll = preview or testUntil ~= nil
    local changed = false
    for _, b in ipairs(buttons) do
        local slot = b.el.slot
        local have, name, left, icon
        if showAll then
            have, name, icon, left = true, SAMPLE[slot][1], SAMPLE[slot][2], SAMPLE[slot][3]
        else
            have, name, left, icon = TotemInfo(slot)
        end
        local show = (have == true) or (db.showEmpty and have ~= "hidden")
        if show then
            if not b:IsShown() then changed = true end
            b:Show()
            if have == true then
                b.tex:SetTexture(icon or 136232)
                b.tex:SetDesaturated(false)
                b:SetAlpha(1)
                b.time:SetText(FormatTime(left))
                b.name:SetText(db.showNames and (name or "") or "")
                local warn = left and left <= db.warnSeconds
                b.time:SetTextColor(1, warn and 0.3 or 1, warn and 0.3 or 1)
                if warn then
                    if not b.flash:IsPlaying() then b.flash:Play() end
                else
                    b.flash:Stop()
                end
            else
                -- empty element: a dim spot in its colour
                b.tex:SetColorTexture(b.el.rgb[1] * 0.3, b.el.rgb[2] * 0.3, b.el.rgb[3] * 0.3, 1)
                b.time:SetText("")
                b.name:SetText("")
                b:SetAlpha(0.5)
                b.flash:Stop()
            end
        else
            if b:IsShown() then changed = true end
            b.flash:Stop()
            b:Hide()
        end
    end
    if changed then Layout() end
end

local function OnUpdate(_, dt)
    accum = accum + dt
    if accum < 0.2 then return end
    accum = 0
    Update()
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function() Update() end)

-- /ush totems
function M:Report()
    local Lt = UC.L
    for _, el in ipairs(ELEMENTS) do
        local have, name, left = TotemInfo(el.slot)
        local label = Lt["TOTEM_" .. el.key:upper()]
        if have == "hidden" then
            UC:Print(label .. ": " .. Lt.HIDDEN_BY_GAME)
        elseif have then
            UC:Print(string.format("%s: %s (%s)", label, name or "?", FormatTime(left)))
        else
            UC:Print(label .. ": " .. Lt.TOTEM_NONE)
        end
    end
end

function M:ApplySettings() Layout(); Update() end

function M:Enable()
    if not frame then
        frame = CreateFrame("Frame", "UltimateShamanTotems", UIParent)
        for _, el in ipairs(ELEMENTS) do buttons[#buttons + 1] = CreateButton(el) end
        UC:MakeMovable(frame, self.db, function() return M.moving end)
    end
    frame:Show()
    frame:SetScript("OnUpdate", OnUpdate)
    pcall(events.RegisterEvent, events, "PLAYER_TOTEM_UPDATE")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    Layout()
    Update()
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

UC:RegisterModule("Totems", M, "SHAMAN")
end)
