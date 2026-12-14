local _, Esky = ... Esky:AddFile("EmoteRoulette", function(...) -- Emote Roulette: the button bar + keybind buttons
--
-- Each mood is a secure macro button, so clicking it (or its keybind) runs the
-- macro exactly as if you'd typed it, which the game always allows.
--
-- Secure buttons can't be changed in combat, so out of combat we deal each
-- button a shuffled "deck" of ready made macros and a tiny secure snippet
-- flips to the next one on every click. That keeps the randomness going mid
-- fight, without us touching anything the game has locked.

local ADDON, ns = ...

local SIZE, GAP, GRIP = 30, 3, 10
local DECK = 12

local holder, grip, wrapper
local buttons = {}   -- in ns.CATS order
local pending = false

-------------------------------------------------------------------------------
-- Dealing macros onto a button
-------------------------------------------------------------------------------

local function Deal(b)
    if InCombatLockdown() then pending = true return end
    -- start the new deck from whatever fired last, so no back to back repeats
    local current = b:GetAttribute("macrotext")
    ns.SetLastEmote(b.key, current and current:match("\n/(%S+)"))
    for i = 1, DECK do
        local emote, line = ns.Roll(b.key)
        b:SetAttribute("er-macro" .. i, ns.MacroText(emote, line))
    end
    b:SetAttribute("er-count", DECK)
    b:SetAttribute("er-index", 0)
    -- used as is if the snippet below couldn't be set up
    b:SetAttribute("macrotext", b:GetAttribute("er-macro1"))
end

function ns.PreRollAll()
    if InCombatLockdown() then return end
    for _, b in ipairs(buttons) do Deal(b) end
end

-------------------------------------------------------------------------------
-- Buttons (made at load time so keybinds find them by name)
-------------------------------------------------------------------------------

local function FirstPost(self)
    local now = GetTime()
    if self.lastPost and now - self.lastPost < 0.4 then return false end
    self.lastPost = now
    return true
end

local function ShowTooltip(self)
    local s = ns.db and ns.db.cats[self.key]
    local cat = ns.CAT_BY_KEY[self.key]
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(cat.label, 1, 1, 1)
    if s then
        local list = #s.emotes > 0 and ("/" .. table.concat(s.emotes, ", /")) or "nothing yet"
        GameTooltip:AddLine("Fires one of: " .. list, nil, nil, nil, true)
    end
    GameTooltip:AddLine("Needs a friendly target.", 0.6, 0.6, 0.6)
    local key = GetBindingKey and GetBindingKey("CLICK " .. self:GetName() .. ":LeftButton")
    if key then GameTooltip:AddLine("Keybind: " .. key, 0.6, 0.6, 0.6) end
    GameTooltip:Show()
end

holder = CreateFrame("Frame", "EmoteRouletteBar", UIParent)
holder:SetSize(SIZE, SIZE)
holder:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 180)
holder:SetMovable(true)
holder:SetClampedToScreen(true)
holder:Hide()

grip = CreateFrame("Frame", nil, holder)
grip:EnableMouse(true)
grip:RegisterForDrag("LeftButton")
local gripTex = grip:CreateTexture(nil, "ARTWORK")
gripTex:SetAllPoints()
gripTex:SetColorTexture(1, 0.82, 0, 0.35)
grip:SetScript("OnDragStart", function()
    if not InCombatLockdown() then holder:StartMoving() end
end)
grip:SetScript("OnDragStop", function()
    holder:StopMovingOrSizing()
    local point, _, relPoint, x, y = holder:GetPoint()
    ns.db.barPos = { point, relPoint, x, y }
end)
grip:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Emote Roulette", 1, 1, 1)
    GameTooltip:AddLine("Drag to move. /emo lock hides this handle.", nil, nil, nil, true)
    GameTooltip:Show()
end)
grip:SetScript("OnLeave", GameTooltip_Hide)

-- One secure snippet runner for every button. Needs SecureHandlerBaseTemplate;
-- if a client hasn't got it, buttons just repeat their last pick in combat.
do
    local ok, f = pcall(CreateFrame, "Frame", nil, UIParent, "SecureHandlerBaseTemplate")
    if ok and f and f.WrapScript then wrapper = f end
end

local NEXT_MACRO = [[
    if down then return end
    local n = self:GetAttribute("er-count") or 0
    if n > 0 then
        local i = (self:GetAttribute("er-index") or 0) % n + 1
        self:SetAttribute("er-index", i)
        self:SetAttribute("macrotext", self:GetAttribute("er-macro" .. i))
    end
]]

for _, cat in ipairs(ns.CATS) do
    local b = CreateFrame("Button", "EmoteRouletteButton_" .. cat.key, holder, "SecureActionButtonTemplate")
    b.key = cat.key
    b:SetSize(SIZE, SIZE)
    -- Retail fires secure buttons on key down or up depending on a CVar.
    -- Register both, use the up press, ignore the extra PostClick.
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("useOnKeyDown", false)
    b:SetAttribute("type", "macro")

    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexture(cat.icon)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.icon = icon
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")

    if wrapper then
        local ok = pcall(wrapper.WrapScript, wrapper, b, "OnClick", NEXT_MACRO)
        b.wrapped = ok
    end

    b:SetScript("PostClick", function(self, button, down)
        if down or not FirstPost(self) then return end
        if not ns.HasFriendlyTarget() then
            ns.NoTargetMessage()
        elseif ns.db and #ns.db.cats[self.key].emotes == 0 then
            ns.Print(cat.label .. " has no emotes. Add some in /emo, you minimalist.")
        end
        -- fresh shuffle for next time (out of combat only)
        if not InCombatLockdown() then Deal(self) end
    end)
    b:SetScript("OnEnter", ShowTooltip)
    b:SetScript("OnLeave", GameTooltip_Hide)

    buttons[#buttons + 1] = b
    _G["BINDING_NAME_CLICK EmoteRouletteButton_" .. cat.key .. ":LeftButton"] = "Random " .. cat.label .. " emote"
end

BINDING_HEADER_EMOTEROULETTE = "Emote Roulette"

-------------------------------------------------------------------------------
-- Layout
-------------------------------------------------------------------------------

function ns.RefreshBar()
    if not ns.db then return end
    if InCombatLockdown() then pending = true return end
    pending = false
    local db = ns.db

    holder:SetScale(db.barScale or 1)

    local n = 0
    local prev = nil
    local showGrip = not db.lockBar
    grip:ClearAllPoints()
    if db.vertical then
        grip:SetSize(SIZE, GRIP)
        grip:SetPoint("TOP", holder, "TOP", 0, 0)
    else
        grip:SetSize(GRIP, SIZE)
        grip:SetPoint("LEFT", holder, "LEFT", 0, 0)
    end
    grip:SetShown(showGrip)
    local offset = showGrip and (GRIP + GAP) or 0

    for _, b in ipairs(buttons) do
        b:ClearAllPoints()
        if db.cats[b.key].enabled then
            if db.vertical then
                b:SetPoint("TOP", holder, "TOP", 0, -(offset + n * (SIZE + GAP)))
            else
                b:SetPoint("LEFT", holder, "LEFT", offset + n * (SIZE + GAP), 0)
            end
            b:Show()
            n = n + 1
        else
            b:Hide()
        end
        Deal(b)
    end

    local length = offset + math.max(n, 1) * (SIZE + GAP) - GAP
    if db.vertical then holder:SetSize(SIZE, length) else holder:SetSize(length, SIZE) end
    holder:SetShown(db.showBar and n > 0)
end

function ns.ResetBar()
    if InCombatLockdown() then
        return ns.Print("can't move the bar mid fight. Try again after.")
    end
    ns.db.barPos = nil
    holder:ClearAllPoints()
    holder:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 180)
    ns.SetOption("showBar", true)
    ns.Print("bar's back near the bottom middle of your screen.")
end

function ns.InitBar()
    local pos = ns.db.barPos
    if pos then
        holder:ClearAllPoints()
        holder:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    end
    ns.RefreshBar()
end

function ns.BarPending() return pending end
end)
