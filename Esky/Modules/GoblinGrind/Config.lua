local _, Esky = ... Esky:AddFile("GoblinGrind", function(...) -- Goblin Grind: settings window + minimap button
-- Works on retail and WoW Forever (no Blizzard Settings API needed).
-- Open with /grind config, right click the minimap button, or the Settings
-- button in the advisor window.

local ADDON, ns = ...

local GOLD = "|cffffd100"
local ICON = "Interface\\Icons\\INV_Misc_Coin_02"

local configFrame
local widgets = {}

ns.OPTIONS = {
    { key = "autoOpen", type = "boolean", label = "Open with my profession window",
      tooltip = "Pops the advisor up beside the profession window and closes it again when you're done." },
    { key = "ahCut", type = "boolean", label = "Take off the 5% AH cut",
      tooltip = "Sale prices are what you actually pocket, not the sticker price. The goblins always get theirs." },
    { key = "skillUseAH", type = "boolean", label = "Skill-ups: count AH value of what I make",
      tooltip = "Off (default): skill-up costs assume you vendor the results, which is honest when you're making 40 of something. " ..
                "On: assumes you can sell it all on the AH. Optimistic. Adorable, even." },
    { key = "hideMissing", type = "boolean", label = "Hide recipes with unpriced mats",
      tooltip = "Hide anything with a reagent nobody has a price for (shown with a red ?)." },
    { key = "hideLosers", type = "boolean", label = "Money makers: hide anything that loses money",
      tooltip = "Only show crafts that turn a profit." },
    { key = "craftableOnly", type = "boolean", label = "Only what I have mats for now",
      tooltip = "Only recipes you could click Create on right now. Updates when the profession window is open." },
    { key = "useTSM", type = "boolean", label = "Use TSM prices if no Auctionator",
      tooltip = "If TradeSkillMaster is installed and Auctionator isn't, use its minimum buyout instead." },
    { key = "showMinimap", type = "boolean", label = "Show minimap button",
      tooltip = "/grind minimap brings it back if you hide it." },
    { key = "chanceYellow", type = "number", label = "Yellow recipe skill-up chance %", min = 30, max = 100, step = 5,
      tooltip = "Yellow recipes start near 100% and slide to about 50% as they approach green. 75 is the average." },
    { key = "chanceGreen", type = "number", label = "Green recipe skill-up chance %", min = 0, max = 60, step = 5,
      tooltip = "Green recipes start near 50% and fade to nothing before grey. 25 is the average." },
}

function ns.SetOption(key, value)
    ns.db[key] = value
    if key == "showMinimap" and ns.UpdateMinimapButton then ns.UpdateMinimapButton() end
    if ns.RefreshWindow then ns.RefreshWindow() end
end

-------------------------------------------------------------------------------
-- Small widget helpers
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
    fill:SetColorTexture(1, 0.75, 0.1, 0.9) -- shiny gold

    slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    slider:GetThumbTexture():SetSize(32, 32)

    local updating = false
    local function Paint(value)
        valueText:SetText(value .. "%")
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

-------------------------------------------------------------------------------
-- Settings window
-------------------------------------------------------------------------------

local function BuildConfig()
    local f = CreateFrame("Frame", "GoblinGrindConfig", UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(380, 470)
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
    tinsert(UISpecialFrames, "GoblinGrindConfig")

    local pos = ns.db.configPos
    if pos then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else f:SetPoint("CENTER") end

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOP", 0, -5)
    title:SetText("Goblin Grind settings")

    local y = -34
    for _, opt in ipairs(ns.OPTIONS) do
        local w
        if opt.type == "boolean" then
            w = CreateCheckbox(f, opt)
            w:SetPoint("TOPLEFT", 16, y)
            y = y - 28
        else
            y = y - 6
            w = CreateSlider(f, opt, 340)
            w:SetPoint("TOPLEFT", 16, y)
            y = y - 46
        end
        widgets[#widgets + 1] = w
    end

    local note = f:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    note:SetPoint("TOPLEFT", 18, y - 6)
    note:SetWidth(340)
    note:SetJustifyH("LEFT")
    note:SetText("Prices come from Auctionator, so scan the AH every so often. Vendor prices for thread, vials " ..
                 "and friends are learnt each time you open a merchant.")

    f:SetScript("OnShow", function() for _, w in ipairs(widgets) do w:Refresh() end end)
    return f
end

function ns.ToggleConfig()
    if not ns.db then return end
    configFrame = configFrame or BuildConfig()
    configFrame:SetShown(not configFrame:IsShown())
end

-------------------------------------------------------------------------------
-- Minimap button, via LibDataBroker + LibDBIcon (embedded in Libs/)
-- Plays nicely with minimap button bags (MBB, Minimap Button Frame and
-- friends) and LDB displays like Titan Panel or ChocolateBar.
-------------------------------------------------------------------------------

local LDB = LibStub and LibStub("LibDataBroker-1.1", true)
local DBIcon = LibStub and LibStub("LibDBIcon-1.0", true)
local ICON_NAME = "GoblinGrind"

local function OnTooltipShow(tt)
    tt:AddLine("Goblin Grind", 1, 1, 1)
    tt:AddLine("Prices: " .. (ns.PriceSourceName() or "|cffff4040none|r"))
    tt:AddLine(" ")
    tt:AddLine(GOLD .. "Left click:|r open the advisor")
    tt:AddLine(GOLD .. "Right click:|r settings")
    tt:AddLine(GOLD .. "Drag:|r move this button")
end

function ns.UpdateMinimapButton()
    if not DBIcon or not ns.db.minimap then return end
    ns.db.minimap.hide = not ns.db.showMinimap
    if ns.db.showMinimap then DBIcon:Show(ICON_NAME) else DBIcon:Hide(ICON_NAME) end
end

function ns.InitMinimapButton()
    if not (LDB and DBIcon) or DBIcon:IsRegistered(ICON_NAME) then return end

    -- LibDBIcon keeps its own little table: { hide, minimapPos, lock }.
    -- Carry over where the old hand-rolled button sat so it doesn't jump.
    local db = ns.db
    if type(db.minimap) ~= "table" then
        db.minimap = { hide = db.showMinimap == false, minimapPos = (db.minimapAngle or 200) % 360 }
    end
    db.minimapAngle = nil

    local obj = LDB:NewDataObject(ICON_NAME, {
        type = "launcher",
        label = "Goblin Grind",
        icon = ICON,
        OnClick = function(_, button)
            if button == "RightButton" then ns.ToggleConfig() else ns.ToggleWindow() end
        end,
        OnTooltipShow = OnTooltipShow,
    })
    if not obj then return end
    DBIcon:Register(ICON_NAME, obj, db.minimap)
    ns.UpdateMinimapButton()
end

-------------------------------------------------------------------------------
-- Retail AddOn compartment (the puzzle piece button by the minimap)
function GoblinGrind_OnCompartmentClick(_, button)
    if button == "RightButton" then ns.ToggleConfig() else ns.ToggleWindow() end
end
end)
