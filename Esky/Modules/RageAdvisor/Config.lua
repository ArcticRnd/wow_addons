local _, Esky = ... Esky:AddFile("RageAdvisor", function(...) -- Rage Advisor: config window + minimap button
-- Works on retail and WoW Forever (no Blizzard Settings API needed).
-- Open with /ra, the minimap button, or the AddOn compartment on retail.

local ADDON, ns = ...

local GOLD = "|cffffd100"
local ICON = "Interface\\Icons\\Ability_Warrior_InnerRage"

local configFrame
local widgets = {}

ns.OPTIONS = {
    { key = "enabled", type = "boolean", label = "Advisor on",
      tooltip = "Master switch. Off means you're trusting your own instincts. Bold." },
    { key = "showIcon", type = "boolean", label = "Show advisor icon",
      tooltip = "The big glowing 'press this' icon." },
    { key = "showNext", type = "boolean", label = "Show what's next",
      tooltip = "Two small icons beside the big one for the next best options." },
    { key = "showText", type = "boolean", label = "Show spell name and hints",
      tooltip = "Spell name under the icon, plus 'need rage' or 'Battle Stance first!'." },
    { key = "barGlow", type = "boolean", label = "Glow the action bar button",
      tooltip = "Pulse a glow over the matching button on your bars (Blizzard bars, Bartender4, Dominos)." },
    { key = "sound", type = "boolean", label = "Sound for big moments",
      tooltip = "A ping when Overpower, Execute or an interrupt becomes available." },
    { key = "stanceHints", type = "boolean", label = "Stance hints",
      tooltip = "Tell you when the only thing stopping you is being in the wrong stance (WoW Forever / classic)." },
    { key = "onlyInCombat", type = "boolean", label = "Hide out of combat",
      tooltip = "Only show suggestions in combat or while targeting something you can hit." },
    { key = "locked", type = "boolean", label = "Lock icon position",
      tooltip = "Untick to drag the advisor icon around. /ra reset puts it back in the middle." },
    { key = "showMinimap", type = "boolean", label = "Show minimap button",
      tooltip = "/ra minimap brings it back if you hide it." },
    { key = "iconSize", type = "number", label = "Icon size", min = 32, max = 120, step = 4,
      tooltip = "How big the advisor icon is. Size matters, apparently." },
    { key = "rageDump", type = "number", label = "Rage dump at (0 = off)", min = 0, max = 100, step = 5,
      tooltip = "Suggest Heroic Strike / Cleave once you have this much rage. " ..
                "Skipped when the game hides your rage in combat." },
}

-------------------------------------------------------------------------------
-- Small widget helpers (no templates that differ between clients)
-------------------------------------------------------------------------------

local function AddTooltip(frame, title, text)
    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 1, 1)
        if text then GameTooltip:AddLine(text, nil, nil, nil, true) end
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", GameTooltip_Hide)
end

local function CreateCheckbox(parent, label, tooltip, getter, setter)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(26, 26)
    local text = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    text:SetPoint("LEFT", cb, "RIGHT", 4, 1)
    text:SetText(label)
    if cb.Text then cb.Text:SetText("") end
    if cb.text then cb.text:SetText("") end
    cb:SetHitRectInsets(0, -text:GetStringWidth() - 6, 0, 0)
    cb:SetScript("OnClick", function(self) setter(self:GetChecked() and true or false) end)
    AddTooltip(cb, label, tooltip)
    cb.Refresh = function(self) self:SetChecked(getter()) end
    return cb
end

local function CreateSlider(parent, opt, width)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(width, 42)

    local label = holder:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    label:SetPoint("TOPLEFT", 4, 0)
    label:SetText(opt.label)

    local valueText = holder:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    valueText:SetPoint("TOPRIGHT", -4, 0)

    local slider = CreateFrame("Slider", nil, holder)
    slider:SetOrientation("HORIZONTAL")
    slider:SetPoint("TOPLEFT", 4, -18)
    slider:SetPoint("TOPRIGHT", -4, -18)
    slider:SetHeight(16)
    slider:SetMinMaxValues(opt.min, opt.max)
    slider:SetValueStep(opt.step)
    if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
    slider:EnableMouseWheel(true)

    local track = slider:CreateTexture(nil, "BACKGROUND")
    track:SetPoint("LEFT")
    track:SetPoint("RIGHT")
    track:SetHeight(6)
    track:SetColorTexture(0.15, 0.15, 0.15, 1)

    local fill = slider:CreateTexture(nil, "BORDER")
    fill:SetPoint("LEFT", track, "LEFT")
    fill:SetHeight(6)
    fill:SetColorTexture(0.85, 0.15, 0.1, 0.9) -- rage red

    slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    slider:GetThumbTexture():SetSize(32, 32)

    local updating = false
    local function Paint(value)
        valueText:SetText(value)
        local pct = (value - opt.min) / (opt.max - opt.min)
        fill:SetWidth(math.max(1, (slider:GetWidth() or width) * pct))
    end

    slider:SetScript("OnValueChanged", function(_, value)
        value = math.floor(value / opt.step + 0.5) * opt.step
        Paint(value)
        if not updating and value ~= ns.db[opt.key] then ns.SetOption(opt.key, value) end
    end)
    slider:SetScript("OnMouseWheel", function(self, delta)
        self:SetValue(math.min(opt.max, math.max(opt.min, self:GetValue() + delta * opt.step)))
    end)
    AddTooltip(slider, opt.label, opt.tooltip)

    holder.Refresh = function()
        updating = true
        slider:SetValue(ns.db[opt.key])
        updating = false
        Paint(ns.db[opt.key])
    end
    return holder
end

local function CreateButton(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

-------------------------------------------------------------------------------
-- Config window
-------------------------------------------------------------------------------

local function BuildConfig()
    local f = CreateFrame("Frame", "RageAdvisorConfig", UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(600, 470)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        ns.db.configPos = { point, relPoint, x, y }
    end)
    f:Hide()
    tinsert(UISpecialFrames, "RageAdvisorConfig") -- Esc closes it

    local pos = ns.db.configPos
    if pos then
        f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        f:SetPoint("CENTER")
    end

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOP", 0, -5)
    title:SetText("Rage Advisor")

    -- Left column: general options
    local left = CreateFrame("Frame", nil, f)
    left:SetPoint("TOPLEFT", 16, -36)
    left:SetSize(270, 380)

    local optHeader = left:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    optHeader:SetPoint("TOPLEFT")
    optHeader:SetText("Options")

    local y = -26
    for _, opt in ipairs(ns.OPTIONS) do
        local w
        if opt.type == "boolean" then
            w = CreateCheckbox(left, opt.label, opt.tooltip,
                function() return ns.db[opt.key] end,
                function(v) ns.SetOption(opt.key, v) end)
            w:SetPoint("TOPLEFT", 0, y)
            y = y - 26
        else
            w = CreateSlider(left, opt, 250)
            w:SetPoint("TOPLEFT", 0, y - 6)
            y = y - 48
        end
        widgets[#widgets + 1] = w
    end

    -- Right column: which suggestions
    local right = CreateFrame("Frame", nil, f)
    right:SetPoint("TOPLEFT", 310, -36)
    right:SetSize(270, 380)

    local ruleHeader = right:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    ruleHeader:SetPoint("TOPLEFT")
    ruleHeader:SetText("Suggestions")

    local ruleHint = right:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    ruleHint:SetPoint("TOPLEFT", ruleHeader, "BOTTOMLEFT", 0, -4)
    ruleHint:SetWidth(260)
    ruleHint:SetJustifyH("LEFT")
    ruleHint:SetText("Top of the list wins when two things are up at once. Spells you haven't learnt are skipped.")

    local ry = -54
    for _, rule in ipairs(ns.RULES) do
        local icon = right:CreateTexture(nil, "ARTWORK")
        icon:SetSize(20, 20)
        icon:SetPoint("TOPLEFT", 2, ry - 3)
        icon:SetTexture(rule.icon)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

        local cb = CreateCheckbox(right, rule.label, rule.tooltip,
            function() return ns.RuleEnabled(rule.key) end,
            function(v) ns.SetRule(rule.key, v) end)
        cb:SetPoint("TOPLEFT", 26, ry)
        widgets[#widgets + 1] = cb
        ry = ry - 28
    end

    local note = right:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    note:SetPoint("TOPLEFT", 0, ry - 10)
    note:SetWidth(260)
    note:SetJustifyH("LEFT")
    note:SetText("Blue icon = it's up but you're short on rage. Grey icon with a stance badge = swap stance first. " ..
                 "No combat log is used, so the game won't throw a tantrum.")

    -- Bottom buttons
    local testBtn = CreateButton(f, "Test mode: off", 130, function()
        ns.SetTestMode(not ns.IsTestMode())
    end)
    testBtn:SetPoint("BOTTOMLEFT", 14, 12)
    AddTooltip(testBtn, "Test mode", "Cycles example suggestions so you can see and place the icon without a punching bag.")
    f.testBtn = testBtn

    local resetBtn = CreateButton(f, "Reset icon position", 150, function()
        ns.db.iconPos = nil
        ns.OnOptionChanged("iconPos")
    end)
    resetBtn:SetPoint("LEFT", testBtn, "RIGHT", 8, 0)

    local statusBtn = CreateButton(f, "Print status", 110, function()
        SlashCmdList.RAGEADVISOR("status")
    end)
    statusBtn:SetPoint("BOTTOMRIGHT", -14, 12)
    AddTooltip(statusBtn, "Print status", "Dumps what the advisor can see right now into chat. Handy for bug reports.")

    f:SetScript("OnShow", function() ns.RefreshConfig() end)
    return f
end

function ns.RefreshConfig()
    if not configFrame or not configFrame:IsShown() then return end
    for _, w in ipairs(widgets) do w:Refresh() end
    configFrame.testBtn:SetText("Test mode: " .. (ns.IsTestMode() and "on" or "off"))
end

function ns.ToggleConfig(forceShow)
    if not ns.db then return end
    configFrame = configFrame or BuildConfig()
    if forceShow or not configFrame:IsShown() then
        configFrame:Show()
    else
        configFrame:Hide()
    end
end

-------------------------------------------------------------------------------
-- Minimap button, via LibDataBroker + LibDBIcon (embedded in Libs/)
-- Plays nicely with minimap button bags (MBB, Minimap Button Frame and
-- friends) and LDB displays like Titan Panel or ChocolateBar.
-------------------------------------------------------------------------------

local LDB = LibStub and LibStub("LibDataBroker-1.1", true)
local DBIcon = LibStub and LibStub("LibDBIcon-1.0", true)
local ICON_NAME = "RageAdvisor"

local function OnTooltipShow(tt)
    tt:AddLine("Rage Advisor", 1, 1, 1)
    tt:AddLine("Advisor: " .. (ns.db.enabled and "|cff20ff20on|r" or "|cffff2020off|r"))
    tt:AddLine(" ")
    tt:AddLine(GOLD .. "Left click:|r open settings")
    tt:AddLine(GOLD .. "Right click:|r turn the advisor on/off")
    tt:AddLine(GOLD .. "Drag:|r move this button")
end

function ns.UpdateMinimapButton()
    if not DBIcon or not ns.db.minimap then return end
    ns.db.minimap.hide = not ns.db.showMinimap
    if ns.db.showMinimap then DBIcon:Show(ICON_NAME) else DBIcon:Hide(ICON_NAME) end
    local b = DBIcon:GetMinimapButton(ICON_NAME)
    if b and b.icon then b.icon:SetDesaturated(not ns.db.enabled) end
end

function ns.InitMinimapButton()
    if not (LDB and DBIcon) or DBIcon:IsRegistered(ICON_NAME) then return end

    -- LibDBIcon keeps its own little table: { hide, minimapPos, lock }.
    -- Carry over where the old hand-rolled button sat so it doesn't jump.
    local db = ns.db
    if type(db.minimap) ~= "table" then
        db.minimap = { hide = db.showMinimap == false, minimapPos = (db.minimapAngle or 160) % 360 }
    end
    db.minimapAngle = nil

    local obj = LDB:NewDataObject(ICON_NAME, {
        type = "launcher",
        label = "Rage Advisor",
        icon = ICON,
        OnClick = function(_, button)
            if button == "RightButton" then
                ns.SetEnabled(not ns.db.enabled)
            else
                ns.ToggleConfig()
            end
        end,
        OnTooltipShow = OnTooltipShow,
    })
    if not obj then return end
    DBIcon:Register(ICON_NAME, obj, db.minimap)
    ns.UpdateMinimapButton()
end

-------------------------------------------------------------------------------
-- Retail AddOn compartment (the puzzle piece button by the minimap)
function RageAdvisor_OnCompartmentClick(_, button)
    if button == "RightButton" then
        ns.SetEnabled(not ns.db.enabled)
    else
        ns.ToggleConfig()
    end
end
end)
