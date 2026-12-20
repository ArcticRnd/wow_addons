local _, Esky = ... Esky:AddFile("UltimateWarlock", function(...) local _, ns = ...
if ns.skip then return end
-- Ultimate Warlock - Soul shards and stones
-- Counts the soul shards, healthstones and soulstones in your bags and shows
-- an icon with the number when you're running low (and, if you like, when
-- you're hoarding more shards than your bags can stand). Out of combat only.
-- Healthstones and soulstones only show once you know the spell that makes them.

local UC = UltimateCombat
local S = ns.Stock

local KINDS = { "shard", "healthstone", "soulstone" }
local ITEM_ICON = { shard = 134075, healthstone = 135230, soulstone = 136210 }

local M = {
    kinds = KINDS,
    defaults = {
        enabled = true,
        iconSize = 36,
        spacing = 6,
        always = false,  -- show the counts all the time (out of combat), not only when low
        show = { shard = true, healthstone = true, soulstone = true },
        min = { shard = 3, healthstone = 1, soulstone = 1 },  -- "low" means fewer than this
        maxShards = 0,   -- warn when carrying more shards than this (0 = never)
        point = { "CENTER", "CENTER", 0, -130 },
    },
}

local frame, buttons = nil, {}
local preview, testUntil = false, nil
local accum = 0

-- For the scroll-to-buff module: the "Create ..." spell for each stone
-- you're out of, in order. Returns a list of { name = spell, kind = kind }.
-- Making a stone costs a shard, so only while you have one.
function M:Needed()
    local out = {}
    local stock = S.Count()
    if stock.shard <= 0 then return out end
    for _, kind in ipairs(KINDS) do
        if kind ~= "shard" and self.db.show[kind] then
            local _, spell = S.CreateSpell(kind)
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
    border:SetColorTexture(0.58, 0.51, 0.79, 1)
    f.count = f:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    f.count:SetPoint("BOTTOMRIGHT", -2, 2)
    f.label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.label:SetPoint("TOP", f, "BOTTOM", 0, -3)
    f.kind = kind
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
    frame:SetSize(n * step - db.spacing, db.iconSize + 16)
    for i, b in ipairs(list) do
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", frame, "TOPLEFT", (i - 1) * step, 0)
    end
end

local function ItemIcon(id)
    local fn = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
    if not fn or not id then return nil end
    local ok, icon = pcall(fn, id)
    return ok and UC.Clean(icon) or nil
end

-- low (red), too many (yellow) or fine (white) for a kind and count
local function Mood(kind, n)
    local db = M.db
    if n < db.min[kind] then return "low" end
    if kind == "shard" and db.maxShards > 0 and n > db.maxShards then return "many" end
    return "fine"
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
        local known = kind == "shard" or S.CreateSpell(kind) ~= nil
        local show, n, mood = false, 0, "fine"
        if db.show[kind] and not quiet then
            n = stock[kind]
            mood = Mood(kind, n)
            if showAll then show = true
            elseif known then show = db.always or mood ~= "fine" end
        end
        if show then
            if not b:IsShown() then changed = true end
            local item = (kind == "healthstone" and stock.bestHealthstone) or (kind == "soulstone" and stock.bestSoulstone)
                or (kind == "shard" and 6265) or nil
            b.tex:SetTexture(ItemIcon(item) or ITEM_ICON[kind])
            b.count:SetText(tostring(n))
            if mood == "low" then b.count:SetTextColor(1, 0.25, 0.25)
            elseif mood == "many" then b.count:SetTextColor(1, 0.82, 0)
            else b.count:SetTextColor(1, 1, 1) end
            b.tex:SetDesaturated(n == 0)
            b.label:SetText(Lt["SHARDS_" .. kind:upper()])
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

-- /ulock shards
function M:Report()
    local Lt = UC.L
    local stock = S.Count()
    UC:Print(string.format(Lt.SHARDS_LINE_SHARD, stock.shard, self.db.min.shard))
    for _, kind in ipairs(KINDS) do
        if kind ~= "shard" then
            local _, spell = S.CreateSpell(kind)
            UC:Print(string.format(Lt.SHARDS_LINE, Lt["SHARDS_" .. kind:upper()], stock[kind], self.db.min[kind],
                spell or Lt.SHARDS_NOT_LEARNED))
        end
    end
end

function M:ApplySettings() Layout(); Update() end

function M:Enable()
    if not frame then
        frame = CreateFrame("Frame", "UltimateWarlockShards", UIParent)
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

UC:RegisterModule("Shards", M, "WARLOCK")
end)
