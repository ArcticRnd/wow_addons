local _, Esky = ... Esky:AddFile("BuffThanks", function(...) -- Buff Thanks: popup toasts + the keybind button
-- "Bob gave you Arcane Intellect  [Thank] [x]"
--
-- The Thank button is a secure macro button: clicking it runs a line like
-- "/thank Bob" exactly as if you'd typed it into chat, which the game always
-- allows. Addon code calling the emote or chat functions itself can be blocked.
--
-- Secure buttons can't be changed during combat, and neither can the frames
-- holding them. So popups only appear out of combat, and any closing that
-- happens mid fight waits until the fight's over.

local ADDON, ns = ...

local MAX_TOASTS = 4
local WIDTH, HEIGHT = 320, 48
local KEY_BUTTON = "BuffThanksKeyButton"

local holder, keyButton
local toasts = {}   -- frames, newest first
local pool = {}

-- Retail fires secure buttons on key down or key up depending on a CVar.
-- Register both and tell the button to use the up press, and ignore a
-- second PostClick that arrives straight after the first.
local function SetupSecure(b)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("useOnKeyDown", false)
    b:SetAttribute("type", "macro")
end

local function FirstPost(self)
    local now = GetTime()
    if self.lastPost and now - self.lastPost < 0.4 then return false end
    self.lastPost = now
    return true
end

local function UpdateKeyButton()
    if not keyButton or InCombatLockdown() then return end
    local t = toasts[1]
    local entry = t and t.entry
    if entry and not entry.test then
        keyButton:SetAttribute("type", "macro")
        keyButton:SetAttribute("macrotext", ns.MacroText(entry.action))
    else
        keyButton:SetAttribute("type", nil)
        keyButton:SetAttribute("macrotext", nil)
    end
end

local function SavePosition()
    local point, _, relPoint, x, y = holder:GetPoint()
    ns.db.toastPos = { point, relPoint, x, y }
end

local function CreateHolder()
    holder = CreateFrame("Frame", "BuffThanksToastHolder", UIParent)
    holder:SetSize(WIDTH, HEIGHT)
    holder:SetMovable(true)
    holder:SetClampedToScreen(true)
    local pos = ns.db.toastPos
    if pos then
        holder:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        holder:SetPoint("TOP", UIParent, "TOP", 0, -140)
    end
end

local function Layout()
    if InCombatLockdown() then return end
    for i, t in ipairs(toasts) do
        t:ClearAllPoints()
        t:SetPoint("TOP", holder, "TOP", 0, -(i - 1) * (HEIGHT + 6))
    end
end

local function RemoveToast(t)
    if InCombatLockdown() then
        -- can't hide it mid fight, so grey it out and tidy up after combat
        t.closing = true
        t:SetAlpha(0.35)
        return
    end
    for i, other in ipairs(toasts) do
        if other == t then
            table.remove(toasts, i)
            break
        end
    end
    t:Hide()
    t:SetAlpha(1)
    t.entry = nil
    t.closing = nil
    t.inUse = false
    Layout()
    UpdateKeyButton()
end

-- After the Thank button (or the keybind) has run its macro
local function AfterThanks(t)
    local entry = t and t.entry
    if not entry or t.closing then return end
    if entry.test then
        ns.Print("|cff80c0ff(test)|r would " .. ns.DescribeAction(entry.action))
    else
        ns.NoteThanked(entry)
    end
    RemoveToast(t)
end

local function CreateToast()
    local t = CreateFrame("Frame", nil, holder, BackdropTemplateMixin and "BackdropTemplate" or nil)
    t:SetSize(WIDTH, HEIGHT)
    t:SetFrameStrata("HIGH")
    if t.SetBackdrop then
        t:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 14,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        t:SetBackdropColor(0.05, 0.05, 0.08, 0.92)
        t:SetBackdropBorderColor(1, 0.82, 0, 0.9)
    end

    -- Drag any toast to move the whole stack (not in combat)
    t:EnableMouse(true)
    t:RegisterForDrag("LeftButton")
    t:SetScript("OnDragStart", function()
        if not InCombatLockdown() then holder:StartMoving() end
    end)
    t:SetScript("OnDragStop", function()
        holder:StopMovingOrSizing()
        SavePosition()
    end)

    t.icon = t:CreateTexture(nil, "ARTWORK")
    t.icon:SetSize(34, 34)
    t.icon:SetPoint("LEFT", 8, 0)
    t.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    t.close = CreateFrame("Button", nil, t, "UIPanelCloseButton")
    t.close:SetSize(22, 22)
    t.close:SetPoint("TOPRIGHT", -2, -2)
    t.close:SetScript("OnClick", function() RemoveToast(t) end)

    t.thank = CreateFrame("Button", nil, t, "SecureActionButtonTemplate,UIPanelButtonTemplate")
    t.thank:SetSize(64, 22)
    t.thank:SetPoint("RIGHT", t.close, "LEFT", -2, -10)
    t.thank:SetText("Thank")
    SetupSecure(t.thank)
    t.thank:SetScript("PostClick", function(self)
        if FirstPost(self) then AfterThanks(t) end
    end)

    t.title = t:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    t.title:SetPoint("TOPLEFT", t.icon, "TOPRIGHT", 8, -2)
    t.title:SetPoint("RIGHT", t.thank, "LEFT", -6, 0)
    t.title:SetJustifyH("LEFT")
    t.title:SetWordWrap(false)

    t.sub = t:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    t.sub:SetPoint("BOTTOMLEFT", t.icon, "BOTTOMRIGHT", 8, 2)
    t.sub:SetPoint("RIGHT", t.thank, "LEFT", -6, 0)
    t.sub:SetJustifyH("LEFT")
    t.sub:SetWordWrap(false)
    t.sub:SetTextColor(0.75, 0.75, 0.75)

    -- Thin bar that shrinks as the toast times out
    t.bar = t:CreateTexture(nil, "OVERLAY")
    t.bar:SetPoint("BOTTOMLEFT", 4, 4)
    t.bar:SetHeight(2)
    t.bar:SetColorTexture(1, 0.82, 0, 0.8)

    t:SetScript("OnUpdate", function(self)
        if not self.expires or self.closing then return end
        local left = self.expires - GetTime()
        if left <= 0 then
            RemoveToast(self)
            return
        end
        self.bar:SetWidth(math.max(1, (WIDTH - 8) * left / self.duration))
    end)

    t:SetScript("OnEnter", function(self)
        if not self.entry then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(ns.ShortName(self.entry.name) .. " buffed you", 1, 1, 1)
        GameTooltip:AddLine("Click Thank to send:", nil, nil, nil, true)
        GameTooltip:AddLine(ns.MacroText(self.entry.action), 1, 0.82, 0, true)
        GameTooltip:AddLine("Drag to move the popups.", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    t:SetScript("OnLeave", GameTooltip_Hide)

    return t
end

local function GetToast()
    for _, t in ipairs(pool) do
        if not t.inUse then return t end
    end
    local t = CreateToast()
    table.insert(pool, t)
    return t
end

local waiting = {} -- popups asked for while in combat

function ns.ShowToast(entry)
    if InCombatLockdown() then
        table.insert(waiting, entry)
        return
    end
    if not holder then CreateHolder() end

    -- Already showing one for this person? Swap in the newer buff.
    for _, t in ipairs(toasts) do
        if t.entry and t.entry.name == entry.name then
            RemoveToast(t)
            break
        end
    end
    if #toasts >= MAX_TOASTS then RemoveToast(toasts[#toasts]) end

    local t = GetToast()
    t.inUse = true
    t.entry = entry
    t.icon:SetTexture(entry.icon or 135987)
    t.title:SetText(ns.ShortName(entry.name) .. " gave you |cffffffff" .. entry.spell .. "|r")
    t.sub:SetText(ns.DescribeAction(entry.action))
    if entry.test then
        t.thank:SetAttribute("type", nil) -- tests only print what would happen
        t.thank:SetAttribute("macrotext", nil)
    else
        t.thank:SetAttribute("type", "macro")
        t.thank:SetAttribute("macrotext", ns.MacroText(entry.action))
    end
    t.duration = math.max(5, ns.db.toastSeconds or 30)
    t.expires = GetTime() + t.duration
    table.insert(toasts, 1, t)
    Layout()
    t:Show()
    UpdateKeyButton()

    if ns.db.toastSound and PlaySound then
        pcall(PlaySound, (SOUNDKIT and SOUNDKIT.TELL_MESSAGE) or 3081)
    end
end

-- Tidy up anything that wanted to close or open during combat
function ns.OnCombatEnded()
    for i = #toasts, 1, -1 do
        if toasts[i].closing then RemoveToast(toasts[i]) end
    end
    Layout()
    UpdateKeyButton()
    local list = waiting
    waiting = {}
    for _, entry in ipairs(list) do ns.ShowToast(entry) end
end

function ns.ResetToastPosition()
    ns.db.toastPos = nil
    if holder and not InCombatLockdown() then
        holder:ClearAllPoints()
        holder:SetPoint("TOP", UIParent, "TOP", 0, -140)
    end
end

-------------------------------------------------------------------------------
-- Keybind: Key Bindings > AddOns > Buff Thanks > "Thank the newest buffer"
-- (or a macro with /click BuffThanksKeyButton). It clicks a hidden secure
-- button whose macro is always the newest popup's message.
-------------------------------------------------------------------------------

keyButton = CreateFrame("Button", KEY_BUTTON, UIParent, "SecureActionButtonTemplate")
keyButton:SetSize(1, 1)
keyButton:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -50, 50)
SetupSecure(keyButton)
keyButton:SetAttribute("type", nil)
keyButton:SetScript("PostClick", function(self)
    if not FirstPost(self) then return end
    local t = toasts[1]
    if t and t.entry then
        AfterThanks(t)
    else
        ns.Print("nobody to thank right now. Go stand somewhere generous.")
    end
end)

BINDING_HEADER_BUFFTHANKS = "Buff Thanks"
_G["BINDING_NAME_CLICK " .. KEY_BUTTON .. ":LeftButton"] = "Thank the newest buffer"
end)
