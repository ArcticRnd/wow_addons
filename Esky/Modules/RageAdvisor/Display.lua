local _, Esky = ... Esky:AddFile("RageAdvisor", function(...) -- Rage Advisor: Display
-- The big "press this" icon (plus two small ones for what's next), and a
-- pulsing glow on the matching action bar button.
--
-- Taint notes: we never touch Blizzard's action buttons. The bar glow is our own
-- plain frame that we anchor ON TOP of a button. Anchoring our frame to a
-- protected one is fine, and showing/hiding our own frame is allowed in combat.

local ADDON, ns = ...

local db
local holder, main, nexts = nil, nil, {}

local STATE_HINTS = {
    rage = "need rage",
}

-------------------------------------------------------------------------------
-- Icon widgets
-------------------------------------------------------------------------------

local function CreateIcon(parent, size, withGlow)
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(size, size)

    local tex = b:CreateTexture(nil, "ARTWORK")
    tex:SetAllPoints()
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.tex = tex

    local border = b:CreateTexture(nil, "BACKGROUND")
    border:SetPoint("TOPLEFT", -2, 2)
    border:SetPoint("BOTTOMRIGHT", 2, -2)
    border:SetColorTexture(0, 0, 0, 0.85)
    b.border = border

    local badge = b:CreateTexture(nil, "OVERLAY")
    badge:SetSize(size * 0.45, size * 0.45)
    badge:SetPoint("BOTTOMRIGHT", 4, -4)
    badge:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    badge:Hide()
    b.badge = badge

    if withGlow then
        local glow = b:CreateTexture(nil, "OVERLAY")
        glow:SetPoint("TOPLEFT", -size * 0.3, size * 0.3)
        glow:SetPoint("BOTTOMRIGHT", size * 0.3, -size * 0.3)
        glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
        glow:SetBlendMode("ADD")
        glow:SetVertexColor(1, 0.85, 0.2)
        b.glow = glow

        local ag = glow:CreateAnimationGroup()
        ag:SetLooping("BOUNCE")
        local a = ag:CreateAnimation("Alpha")
        a:SetFromAlpha(1)
        a:SetToAlpha(0.25)
        a:SetDuration(0.45)
        ag:Play()
        b.glowAnim = ag

        local label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        label:SetPoint("TOP", b, "BOTTOM", 0, -6)
        b.label = label

        local hint = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        hint:SetPoint("TOP", label, "BOTTOM", 0, -2)
        b.hint = hint
    end
    return b
end

local function PaintIcon(b, s)
    b.tex:SetTexture(s.icon)
    b.tex:SetDesaturated(s.state == "stance")
    if s.state == "rage" then
        b.tex:SetVertexColor(0.45, 0.55, 1)
    else
        b.tex:SetVertexColor(1, 1, 1)
    end
    if s.state == "stance" and s.stance then
        b.badge:SetTexture(ns.STANCE_ICONS[s.stance])
        b.badge:Show()
    else
        b.badge:Hide()
    end
    if b.label then
        b.label:SetText(db.showText and s.name or "")
        local hint = ""
        if db.showText then
            if s.state == "stance" and s.stance then
                hint = "|cffff8040" .. s.stance .. " Stance first!|r"
            elseif STATE_HINTS[s.state] then
                hint = "|cff8090ff" .. STATE_HINTS[s.state] .. "|r"
            elseif s.test then
                hint = "|cff9d9d9dtest mode|r"
            end
        end
        b.hint:SetText(hint)
        if s.state == "go" then
            b.glow:Show()
            b.glow:SetVertexColor(1, 0.85, 0.2)
        elseif s.state == "rage" then
            b.glow:Show()
            b.glow:SetVertexColor(0.4, 0.5, 1)
        else
            b.glow:Hide()
        end
    end
end

-------------------------------------------------------------------------------
-- Main advisor frame
-------------------------------------------------------------------------------

local function SavePosition()
    local point, _, relPoint, x, y = holder:GetPoint()
    db.iconPos = { point, relPoint, x, y }
end

function ns.ApplyDisplaySettings()
    if not holder then return end
    local size = db.iconSize
    holder:SetSize(size, size)
    main:SetSize(size, size)
    main.badge:SetSize(size * 0.45, size * 0.45)
    main.glow:ClearAllPoints()
    main.glow:SetPoint("TOPLEFT", -size * 0.3, size * 0.3)
    main.glow:SetPoint("BOTTOMRIGHT", size * 0.3, -size * 0.3)
    for i, n in ipairs(nexts) do
        local s = math.floor(size * 0.55)
        n:SetSize(s, s)
        n.badge:SetSize(s * 0.45, s * 0.45)
        n:ClearAllPoints()
        if i == 1 then
            n:SetPoint("BOTTOMLEFT", main, "BOTTOMRIGHT", 8, 0)
        else
            n:SetPoint("LEFT", nexts[i - 1], "RIGHT", 4, 0)
        end
    end

    holder:ClearAllPoints()
    local pos = db.iconPos
    if pos then
        holder:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        holder:SetPoint("CENTER", UIParent, "CENTER", 0, -140)
    end
    holder:EnableMouse(not db.locked)
    holder.unlockBg:SetShown(not db.locked)
    if ns.suggestions then ns.ShowSuggestions(ns.suggestions) end
end

function ns.InitDisplay()
    db = ns.db
    if holder then return end

    holder = CreateFrame("Frame", "RageAdvisorFrame", UIParent)
    holder:SetFrameStrata("MEDIUM")
    holder:SetClampedToScreen(true)
    holder:SetMovable(true)
    holder:RegisterForDrag("LeftButton")
    holder:SetScript("OnDragStart", function(self)
        if not db.locked then self:StartMoving() end
    end)
    holder:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SavePosition()
    end)
    holder:SetScript("OnEnter", function(self)
        if db.locked then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Rage Advisor", 1, 1, 1)
        GameTooltip:AddLine("Drag me somewhere sensible. Lock me in /ra when you're done.", nil, nil, nil, true)
        GameTooltip:Show()
    end)
    holder:SetScript("OnLeave", GameTooltip_Hide)

    local bg = holder:CreateTexture(nil, "BACKGROUND")
    bg:SetPoint("TOPLEFT", -6, 6)
    bg:SetPoint("BOTTOMRIGHT", 6, -6)
    bg:SetColorTexture(1, 0.82, 0, 0.15)
    holder.unlockBg = bg

    main = CreateIcon(holder, db.iconSize, true)
    main:SetPoint("CENTER")
    for i = 1, 2 do nexts[i] = CreateIcon(holder, math.floor(db.iconSize * 0.55), false) end

    ns.ApplyDisplaySettings()
end

-------------------------------------------------------------------------------
-- Action bar glow
-------------------------------------------------------------------------------

local BUTTON_PREFIXES = {
    { "ActionButton", 12 }, { "MultiBarBottomLeftButton", 12 }, { "MultiBarBottomRightButton", 12 },
    { "MultiBarRightButton", 12 }, { "MultiBarLeftButton", 12 }, { "MultiBar5Button", 12 },
    { "MultiBar6Button", 12 }, { "MultiBar7Button", 12 },
    { "BT4Button", 180 },             -- Bartender4
    { "DominosActionButton", 168 },   -- Dominos
}

local glows = {}       -- [button] = our glow frame
local activeGlows = {}

local function ButtonAction(button)
    local action = button.action
    if not action and button.GetAttribute then
        local ok, a = pcall(button.GetAttribute, button, "action")
        if ok then action = a end
    end
    if ns.Readable(action) and type(action) == "number" then return action end
end

local function ActionSpellName(action)
    local ok, kind, id = ns.SafeCall(GetActionInfo, action)
    if not ok or not kind then return end
    if kind == "spell" then
        return (ns.SpellInfo(id))
    elseif kind == "macro" then
        local ok2, spellID = ns.SafeCall(GetMacroSpell, id)
        if ok2 and spellID then return (ns.SpellInfo(spellID)) end
    end
end

local function GetGlow(button)
    local g = glows[button]
    if g then return g end
    g = CreateFrame("Frame", nil, UIParent)
    g:SetFrameStrata("HIGH")
    local tex = g:CreateTexture(nil, "OVERLAY")
    tex:SetAllPoints()
    tex:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    tex:SetBlendMode("ADD")
    g.tex = tex
    local ag = tex:CreateAnimationGroup()
    ag:SetLooping("BOUNCE")
    local a = ag:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(0.2)
    a:SetDuration(0.4)
    g.anim = ag
    g:Hide()
    glows[button] = g
    return g
end

local function ClearBarGlows()
    for button, g in pairs(activeGlows) do
        g:Hide()
        g.anim:Stop()
        activeGlows[button] = nil
    end
end

local function GlowSpell(name, r, gr, b)
    for _, def in ipairs(BUTTON_PREFIXES) do
        for i = 1, def[2] do
            local button = _G[def[1] .. i]
            if button and button.IsVisible and button:IsVisible() then
                local action = ButtonAction(button)
                if action and ActionSpellName(action) == name then
                    local g = GetGlow(button)
                    local w = button:GetWidth() or 36
                    g:ClearAllPoints()
                    g:SetPoint("CENTER", button, "CENTER")
                    g:SetSize(w * 1.9, w * 1.9)
                    g.tex:SetVertexColor(r, gr, b)
                    g:Show()
                    if not g.anim:IsPlaying() then g.anim:Play() end
                    activeGlows[button] = g
                end
            end
        end
    end
end

-------------------------------------------------------------------------------
-- Showing a list of suggestions
-------------------------------------------------------------------------------

local lastTopKey, lastSound = nil, 0
local lastGlowKey, barsDirty = nil, true

-- Bars changed (new page, stance swap, dragged a spell): rescan next time.
local barWatch = CreateFrame("Frame")
for _, ev in ipairs({ "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR",
                      "UPDATE_SHAPESHIFT_FORM", "PLAYER_ENTERING_WORLD" }) do
    pcall(barWatch.RegisterEvent, barWatch, ev)
end
barWatch:SetScript("OnEvent", function()
    barsDirty = true
    if ns.Queue then ns.Queue() end
end)

function ns.ShowSuggestions(list)
    if not holder then return end
    local top = list[1]

    if top and db.showIcon then
        PaintIcon(main, top)
        main:Show()
        for i, n in ipairs(nexts) do
            local s = list[i + 1]
            if s and db.showNext then
                PaintIcon(n, s)
                n:Show()
            else
                n:Hide()
            end
        end
        holder:Show()
    else
        main:Hide()
        for _, n in ipairs(nexts) do n:Hide() end
        holder:SetShown(not db.locked) -- keep an empty handle to drag while unlocked
    end

    -- Bar glow on the top suggestion only (one thing to look at, not a disco).
    -- Only rescan the bars when the suggestion or the bars change.
    local glowKey = (top and db.barGlow and top.state ~= "stance") and (top.name .. ":" .. top.state) or nil
    if glowKey ~= lastGlowKey or barsDirty then
        lastGlowKey, barsDirty = glowKey, false
        ClearBarGlows()
        if glowKey then
            if top.state == "rage" then
                GlowSpell(top.name, 0.4, 0.5, 1)
            else
                GlowSpell(top.name, 1, 0.85, 0.2)
            end
        end
    end

    -- Sound when a fresh, important suggestion pops
    local key = top and (top.rule.key .. ":" .. top.state) or nil
    if key ~= lastTopKey then
        lastTopKey = key
        if top and top.state == "go" and top.rule.alert and db.sound and not top.test
            and GetTime() - lastSound > 1.5 then
            lastSound = GetTime()
            local kit = SOUNDKIT and (SOUNDKIT.RAID_WARNING or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
            if kit then pcall(PlaySound, kit, "Master") end
        end
    end
end
end)
