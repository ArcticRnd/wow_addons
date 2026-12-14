local _, Esky = ... Esky:AddFile("GuildRankHighlight", function(...) -- Guild Rank Highlight: standalone config window + minimap button
-- Works on retail and WoW Forever (no Blizzard Settings API needed).
-- Open with /grh, the minimap button, or the AddOn compartment on retail.

local ADDON, ns = ...

local GOLD = "|cffffd100"
local ICON = (WOW_PROJECT_ID == WOW_PROJECT_MAINLINE)
    and "Interface\\Icons\\Achievement_GuildPerk_EverybodysFriend"
    or "Interface\\Icons\\Ability_Warrior_BattleShout"

local configFrame
local widgets = {}   -- [key] = checkbox or slider
local refreshRanks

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

local function CreateCheckbox(parent, opt)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(26, 26)
    local label = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    label:SetPoint("LEFT", cb, "RIGHT", 4, 1)
    label:SetText(opt.label)
    if cb.Text then cb.Text:SetText("") end
    if cb.text then cb.text:SetText("") end
    cb:SetHitRectInsets(0, -label:GetStringWidth() - 6, 0, 0)

    cb:SetScript("OnClick", function(self)
        ns.SetOption(opt.key, self:GetChecked() and true or false)
    end)
    AddTooltip(cb, opt.label, opt.tooltip)
    cb.Refresh = function(self) self:SetChecked(ns.db[opt.key]) end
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
    fill:SetColorTexture(1, 0.82, 0, 0.8)

    slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    local thumb = slider:GetThumbTexture()
    thumb:SetSize(32, 32)

    local updating = false
    local function Paint(value)
        valueText:SetText(value)
        local pct = (value - opt.min) / (opt.max - opt.min)
        fill:SetWidth(math.max(1, (slider:GetWidth() or width) * pct))
    end

    slider:SetScript("OnValueChanged", function(_, value)
        value = math.floor(value / opt.step + 0.5) * opt.step
        Paint(value)
        if not updating and value ~= ns.db[opt.key] then
            ns.SetOption(opt.key, value)
        end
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
    local f = CreateFrame("Frame", "GuildRankHighlightConfig", UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(640, 430)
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
    tinsert(UISpecialFrames, "GuildRankHighlightConfig") -- Esc closes it

    local pos = ns.db.configPos
    if pos then
        f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        f:SetPoint("CENTER")
    end

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOP", 0, -5)
    title:SetText("Guild Rank Highlight")

    -- Left column: options
    local left = CreateFrame("Frame", nil, f)
    left:SetPoint("TOPLEFT", 16, -36)
    left:SetSize(280, 340)

    local optHeader = left:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    optHeader:SetPoint("TOPLEFT")
    optHeader:SetText("Options")

    local y = -28
    for _, opt in ipairs(ns.OPTIONS) do
        local w
        if opt.type == "boolean" then
            w = CreateCheckbox(left, opt)
            w:SetPoint("TOPLEFT", 0, y)
            y = y - 30
        else
            w = CreateSlider(left, opt, 260)
            w:SetPoint("TOPLEFT", 0, y - 4)
            y = y - 50
        end
        widgets[opt.key] = w
    end

    -- Right column: rank colours
    local right = CreateFrame("Frame", nil, f)
    right:SetPoint("TOPLEFT", 330, -36)
    right:SetSize(290, 340)

    local rankHeader = right:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    rankHeader:SetPoint("TOPLEFT")
    rankHeader:SetText("Rank Colours")

    local rankHint = right:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    rankHint:SetPoint("TOPLEFT", rankHeader, "BOTTOMLEFT", 0, -4)
    rankHint:SetText("Click a swatch to change a rank's colour.")

    refreshRanks = ns.CreateRankRows(right, rankHint, 280)

    -- Bottom buttons
    local testBtn = CreateButton(f, "Test mode: off", 130, function()
        ns.SetTestMode(not ns.IsTestMode())
    end)
    testBtn:SetPoint("BOTTOMLEFT", 14, 12)
    AddTooltip(testBtn, "Test mode", "Pretend every visible player is a guildie so you can preview the colours.")
    f.testBtn = testBtn

    local resetBtn = CreateButton(f, "Reset all colours", 130, function()
        for i = 0, ns.MAX_RANKS - 1 do ns.db.colours[i] = nil end
        ns.RefreshAll()
        ns.RefreshConfig()
    end)
    resetBtn:SetPoint("LEFT", testBtn, "RIGHT", 8, 0)

    if Settings and Settings.OpenToCategory then
        local blizzBtn = CreateButton(f, "Game options panel", 150, function()
            f:Hide()
            ns.OpenSettings()
        end)
        blizzBtn:SetPoint("BOTTOMRIGHT", -14, 12)
    end

    f:SetScript("OnShow", function()
        ns.RequestRoster()
        ns.RefreshConfig()
    end)

    return f
end

function ns.RefreshConfig()
    if not configFrame or not configFrame:IsShown() then return end
    for _, w in pairs(widgets) do w:Refresh() end
    if refreshRanks then refreshRanks() end
    configFrame.testBtn:SetText("Test mode: " .. (ns.IsTestMode() and "on" or "off"))
end

function ns.ToggleConfig(forceShow)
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
local ICON_NAME = "GuildRankHighlight"

local function OnTooltipShow(tt)
    tt:AddLine("Guild Rank Highlight", 1, 1, 1)
    tt:AddLine("Highlighting: " .. (ns.db.enabled and "|cff20ff20on|r" or "|cffff2020off|r"))
    tt:AddLine(" ")
    tt:AddLine(GOLD .. "Left click:|r open settings")
    tt:AddLine(GOLD .. "Right click:|r turn highlighting on/off")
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
        db.minimap = { hide = db.showMinimap == false, minimapPos = (db.minimapAngle or 225) % 360 }
    end
    db.minimapAngle = nil

    local obj = LDB:NewDataObject(ICON_NAME, {
        type = "launcher",
        label = "Guild Rank Highlight",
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
function GuildRankHighlight_OnCompartmentClick(_, button)
    if button == "RightButton" then
        ns.SetEnabled(not ns.db.enabled)
    else
        ns.ToggleConfig()
    end
end
end)
