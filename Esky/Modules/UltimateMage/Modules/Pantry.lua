local _, Esky = ... Esky:AddFile("UltimateMage", function(...) local _, ns = ...
if ns.skip then return end
-- Ultimate Mage - Pantry (conjured stock)
-- Counts the conjured water, food and mana gems in your bags and shows an
-- icon with the number when you run low, so you never sit down after a pull
-- with nothing to drink. Out of combat only (nobody conjures mid-fight).
-- Each kind only shows once you know the spell that makes it.
-- On Forever max-rank Conjure Water makes a stack of 150, so "low" is
-- whatever you say it is.

local UC = UltimateCombat
local S = ns.Stock

local KINDS = { "water", "food", "gem" }

local M = {
    kinds = KINDS,
    defaults = {
        enabled = true,
        iconSize = 36,
        spacing = 6,
        always = false,  -- show the counts all the time (out of combat), not only when low
        show = { water = true, food = false, gem = true },
        min = { water = 20, food = 10, gem = 1 },  -- "low" means fewer than this
        point = { "CENTER", "CENTER", 0, -130 },
    },
}

local frame, buttons = nil, {}
local preview, testUntil = false, nil
local accum = 0

-- For the scroll-to-buff module: the conjure spell for each kind you're low
-- on, in order (water, food, gem). Returns a list of { name = spell, kind = kind }.
function M:Needed()
    local out = {}
    local stock = S.Count()
    for _, kind in ipairs(KINDS) do
        if self.db.show[kind] then
            local _, spell = S.ConjureSpell(kind)
            if spell and stock[kind] < self.db.min[kind] then
                out[#out + 1] = { name = spell, kind = kind }
            end
        end
    end
    return out
end

local function CreateButton(kind)
    local f = CreateFrame("Frame", nil, frame)
    f.tex = f:CreateTexture(nil, "ARTWORK")
    f.tex:SetAllPoints()
    f.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local border = f:CreateTexture(nil, "BACKGROUND")
    border:SetPoint("TOPLEFT", -2, 2)
    border:SetPoint("BOTTOMRIGHT", 2, -2)
    border:SetColorTexture(0.41, 0.80, 0.94, 1)
    f.count = f:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    f.count:SetPoint("BOTTOMRIGHT", -2, 2)
    f.label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.label:SetPoint("TOP", f, "BOTTOM", 0, -3)
    f.kind = kind
    f:Hide()
    return f
end

local FALLBACK_ICON = { water = 132794, food = 133989, gem = 134104 }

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
    frame:SetSize(n * step - db.spacing, db.iconSize + 16)
    for i, b in ipairs(list) do
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", frame, "TOPLEFT", (i - 1) * step, 0)
    end
end

local function Update()
    if not frame then return end
    local db, Lt = M.db, UC.L
    local now = GetTime()
    if testUntil and now >= testUntil then testUntil = nil end
    local showAll = preview or testUntil ~= nil
    local quiet = not showAll and (UC.InCombat() or UC.Clean(UnitIsDeadOrGhost("player")))
    local stock = (not quiet) and S.Count() or nil

    local changed = false
    for _, b in ipairs(buttons) do
        local kind = b.kind
        local def, spell = S.ConjureSpell(kind)
        local show, n = false, 0
        if db.show[kind] and not quiet then
            if showAll then
                show, n = true, stock[kind]
            elseif spell then
                n = stock[kind]
                show = db.always or n < db.min[kind]
            end
        end
        if show then
            if not b:IsShown() then changed = true end
            local icon = spell and UC.GetSpellIcon(spell) or (def and UC.GetSpellIcon(def.id))
            b.tex:SetTexture(icon or FALLBACK_ICON[kind])
            b.count:SetText(tostring(n))
            local low = n < db.min[kind]
            if low then b.count:SetTextColor(1, 0.25, 0.25) else b.count:SetTextColor(1, 1, 1) end
            b.tex:SetDesaturated(n == 0)
            b.label:SetText(Lt["PANTRY_" .. kind:upper()])
            b:Show()
        else
            if b:IsShown() then changed = true end
            b:Hide()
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

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function() Update() end)

-- /umage pantry
function M:Report()
    local Lt = UC.L
    local stock = S.Count()
    for _, kind in ipairs(KINDS) do
        local _, spell = S.ConjureSpell(kind)
        UC:Print(string.format(Lt.PANTRY_LINE, Lt["PANTRY_" .. kind:upper()], stock[kind], self.db.min[kind],
            spell or Lt.PANTRY_NOT_LEARNED))
    end
end

function M:ApplySettings() Layout(); Update() end

function M:Enable()
    if not frame then
        frame = CreateFrame("Frame", "UltimateMagePantry", UIParent)
        for _, kind in ipairs(KINDS) do buttons[#buttons + 1] = CreateButton(kind) end
        UC:MakeMovable(frame, self.db, function() return M.moving end)
    end
    for _, kind in ipairs(KINDS) do
        if self.db.show[kind] == nil then self.db.show[kind] = false end
        if self.db.min[kind] == nil then self.db.min[kind] = M.defaults.min[kind] end
    end
    frame:Show()
    frame:SetScript("OnUpdate", OnUpdate)
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:RegisterEvent("PLAYER_REGEN_DISABLED")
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

UC:RegisterModule("Pantry", M, "MAGE")
end)
