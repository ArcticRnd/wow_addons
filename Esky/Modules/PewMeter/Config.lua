local _, Esky = ... Esky:AddFile("PewMeter", function(...) -- Pew Meter: settings window + minimap button
-- Works on retail and WoW Forever (no Blizzard Settings API needed).
-- Open with /pew, the minimap button, or the AddOn compartment on retail.

local ADDON, ns = ...

local GOLD = "|cffffd100"
local ICON = "Interface\\Icons\\Spell_Nature_Lightning"

local configFrame
local widgets = {}

local OPTIONS = {
    { key = "shown", type = "boolean", label = "Show the meter",
      tooltip = "Hide it if you're feeling modest. /pew show brings it back." },
    { key = "auto", type = "boolean", label = "Hide out of combat",
      tooltip = "Pops up when you pull and hangs about for 20 seconds after, so you can bask." },
    { key = "locked", type = "boolean", label = "Lock the window",
      tooltip = "Stops it moving when you drag it by accident mid-fight." },
    { key = "pets", type = "boolean", label = "Count pets and totems",
      tooltip = "Totems, pets and summons get their own rows with blue bars. Applies from the next fight." },
    { key = "showMinimap", type = "boolean", label = "Show minimap button",
      tooltip = "/pew minimap brings it back if you hide it." },
    { key = "rows", type = "number", label = "Abilities to list", min = 1, max = 12, step = 1,
      tooltip = "How many rows the meter shows. More rows, more bragging, more screen." },
    { key = "scale", type = "number", label = "Window size", min = 0.6, max = 2, step = 0.1, fmt = "%.1fx",
      tooltip = "Make it tiny or make it a billboard." },
    { key = "alpha", type = "number", label = "Background darkness", min = 0, max = 1, step = 0.05, fmt = "%d%%", pct = true,
      tooltip = "0 is see-through, 100 is a black slab." },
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

local function CreateCheckbox(parent, opt)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(26, 26)
    local text = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    text:SetPoint("LEFT", cb, "RIGHT", 4, 1)
    text:SetText(opt.label)
    if cb.Text then cb.Text:SetText("") end
    if cb.text then cb.text:SetText("") end
    cb:SetHitRectInsets(0, -text:GetStringWidth() - 6, 0, 0)
    cb:SetScript("OnClick", function(self) ns.SetOption(opt.key, self:GetChecked() and true or false) end)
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
    fill:SetColorTexture(1, 0.47, 0.2, 0.9) -- pew orange

    slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    slider:GetThumbTexture():SetSize(32, 32)

    local function Snap(v)
        v = opt.min + math.floor((v - opt.min) / opt.step + 0.5) * opt.step
        return math.max(opt.min, math.min(opt.max, v))
    end

    local updating = false
    local function Paint(value)
        if opt.pct then valueText:SetText(string.format(opt.fmt, value * 100 + 0.5))
        elseif opt.fmt then valueText:SetText(string.format(opt.fmt, value))
        else valueText:SetText(value) end
        local pct = (value - opt.min) / (opt.max - opt.min)
        fill:SetWidth(math.max(1, (slider:GetWidth() or width) * pct))
    end

    slider:SetScript("OnValueChanged", function(_, value)
        value = Snap(value)
        Paint(value)
        if not updating and math.abs(value - (ns.db[opt.key] or 0)) > 1e-6 then
            ns.SetOption(opt.key, value)
        end
    end)
    slider:SetScript("OnMouseWheel", function(self, delta)
        self:SetValue(Snap(self:GetValue() + delta * opt.step))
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
-- Settings window
-------------------------------------------------------------------------------

local VIEW_HELP = {
    damage = "DPS by ability.",
    healing = "HPS by ability, totems included.",
    mana = "Mana spent by ability. Hover rows for damage per mana.",
    taken = "What hit you, and who.",
    stats = "Kills, interrupts, purges, XP, downtime, best DPS.",
}

local function BuildConfig()
    local f = CreateFrame("Frame", "PewMeterConfig", UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(560, 400)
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
    tinsert(UISpecialFrames, "PewMeterConfig") -- Esc closes it

    local pos = ns.db.configPos
    if pos then
        f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        f:SetPoint("CENTER")
    end

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOP", 0, -5)
    title:SetText("Pew Meter")

    -- Left column: options
    local left = CreateFrame("Frame", nil, f)
    left:SetPoint("TOPLEFT", 16, -36)
    left:SetSize(250, 320)

    local optHeader = left:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    optHeader:SetPoint("TOPLEFT")
    optHeader:SetText("Options")

    local y = -26
    for _, opt in ipairs(OPTIONS) do
        local w
        if opt.type == "boolean" then
            w = CreateCheckbox(left, opt)
            w:SetPoint("TOPLEFT", 0, y)
            y = y - 26
        else
            w = CreateSlider(left, opt, 240)
            w:SetPoint("TOPLEFT", 0, y - 6)
            y = y - 48
        end
        widgets[#widgets + 1] = w
    end

    -- Right column: views
    local right = CreateFrame("Frame", nil, f)
    right:SetPoint("TOPLEFT", 290, -36)
    right:SetSize(250, 320)

    local viewHeader = right:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    viewHeader:SetPoint("TOPLEFT")
    viewHeader:SetText("Meter shows")

    local viewHint = right:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    viewHint:SetPoint("TOPLEFT", viewHeader, "BOTTOMLEFT", 0, -4)
    viewHint:SetWidth(245)
    viewHint:SetJustifyH("LEFT")
    viewHint:SetText("Or just click the meter's header to flip views, and scroll on it for your last 5 fights.")

    local ry = -54
    for _, key in ipairs(ns.VIEW_ORDER) do
        local view = ns.VIEWS[key]
        local b = CreateButton(right, view.label, 64, function() ns.SetView(key) end)
        b:SetPoint("TOPLEFT", 0, ry)
        local help = right:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        help:SetPoint("LEFT", b, "RIGHT", 8, 0)
        help:SetWidth(175)
        help:SetJustifyH("LEFT")
        help:SetText(VIEW_HELP[key])
        b.Refresh = function(self)
            if ns.db.view == key then self:LockHighlight() else self:UnlockHighlight() end
        end
        widgets[#widgets + 1] = b
        ry = ry - 28
    end

    local best = right:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    best:SetPoint("TOPLEFT", 0, ry - 14)
    best:SetWidth(245)
    best:SetJustifyH("LEFT")
    best.Refresh = function(self) self:SetText(ns.BestText()) end
    widgets[#widgets + 1] = best

    local note = right:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    note:SetPoint("TOPLEFT", best, "BOTTOMLEFT", 0, -12)
    note:SetWidth(245)
    note:SetJustifyH("LEFT")
    note:SetText("Numbers come from Blizzard's own meter, never the combat log, so the game won't throw a tantrum. " ..
                 "In combat it only shows live numbers; the full breakdown lands when the fight ends.")

    -- Bottom buttons
    local resetBtn = CreateButton(f, "Reset window position", 160, function()
        ns.ResetWindow()
    end)
    resetBtn:SetPoint("BOTTOMLEFT", 14, 12)
    AddTooltip(resetBtn, "Reset window position", "Puts the meter back near the middle of the screen and shows it.")

    local bestBtn = CreateButton(f, "Reset best DPS", 120, function()
        ns.ResetBest()
    end)
    bestBtn:SetPoint("LEFT", resetBtn, "RIGHT", 8, 0)
    AddTooltip(bestBtn, "Reset best DPS", "Wipes the record for this character. New gear, new glory.")

    local reportBtn = CreateButton(f, "Print last fight", 120, function()
        SlashCmdList.PEWMETER("report")
    end)
    reportBtn:SetPoint("BOTTOMRIGHT", -14, 12)
    AddTooltip(reportBtn, "Print last fight", "Dumps the fight you're looking at into your chat window. Only you see it.")

    f:SetScript("OnShow", function() ns.RefreshConfig() end)
    return f
end

function ns.RefreshConfig()
    if not configFrame or not configFrame:IsShown() then return end
    for _, w in ipairs(widgets) do w:Refresh() end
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
local ICON_NAME = "PewMeter"

local function OnTooltipShow(tt)
    tt:AddLine("Pew Meter", 1, 1, 1)
    tt:AddLine("Meter: " .. (ns.db.shown and "|cff20ff20showing|r" or "|cffff2020hidden|r"))
    tt:AddLine(" ")
    tt:AddLine(GOLD .. "Left click:|r open settings")
    tt:AddLine(GOLD .. "Right click:|r show or hide the meter")
    tt:AddLine(GOLD .. "Drag:|r move this button")
end

function ns.UpdateMinimapButton()
    if not DBIcon or not ns.db.minimap then return end
    ns.db.minimap.hide = not ns.db.showMinimap
    if ns.db.showMinimap then DBIcon:Show(ICON_NAME) else DBIcon:Hide(ICON_NAME) end
    local b = DBIcon:GetMinimapButton(ICON_NAME)
    if b and b.icon then b.icon:SetDesaturated(not ns.db.shown) end
end

function ns.InitMinimapButton()
    if not (LDB and DBIcon) or DBIcon:IsRegistered(ICON_NAME) then return end

    -- LibDBIcon keeps its own little table: { hide, minimapPos, lock }.
    -- Carry over where 1.2.x had the button so it doesn't jump.
    local db = ns.db
    if type(db.minimap) ~= "table" then
        db.minimap = { hide = db.showMinimap == false, minimapPos = (db.minimapAngle or 200) % 360 }
    end
    db.minimapAngle = nil

    local obj = LDB:NewDataObject(ICON_NAME, {
        type = "launcher",
        label = "Pew Meter",
        icon = ICON,
        OnClick = function(_, button)
            if button == "RightButton" then
                ns.SetOption("shown", not ns.db.shown)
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

-- Retail AddOn compartment (the puzzle piece button by the minimap)
function PewMeter_OnCompartmentClick(_, button)
    if not ns.db then return end
    if button == "RightButton" then
        ns.SetOption("shown", not ns.db.shown)
    else
        ns.ToggleConfig()
    end
end
end)
