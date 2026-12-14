local _, Esky = ... Esky:AddFile("GuildRankHighlight", function(...) -- Guild Rank Highlight: shared option definitions + Blizzard Settings panel
-- Esc > Options > AddOns > Guild Rank Highlight (when the client has the modern Settings API)
-- The standalone config window (Config.lua) uses the same option list, so both stay in sync.

local ADDON, ns = ...

local CATEGORY_NAME = "Guild Rank Highlight"
ns.MAX_RANKS = 10

local category
local settingObjs = {} -- [key] = Blizzard Setting object, when the Settings API exists

-------------------------------------------------------------------------------
-- Option list (used by the Settings panel and the config window)
-------------------------------------------------------------------------------

ns.OPTIONS = {
    { key = "enabled", type = "boolean", label = "Highlight guild members",
      tooltip = "Show a coloured border and rank tag on the nameplates of nearby guild members." },
    { key = "showBorder", type = "boolean", label = "Show coloured border",
      tooltip = "Draw a border in the rank colour around the guild member's nameplate." },
    { key = "showLabel", type = "boolean", label = "Show rank tag",
      tooltip = "Show the guild rank name under the nameplate, e.g. <Officer>." },
    { key = "borderSize", type = "number", label = "Border thickness", min = 1, max = 6, step = 1,
      tooltip = "Thickness of the highlight border in pixels." },
    { key = "labelSize", type = "number", label = "Rank tag text size", min = 8, max = 16, step = 1,
      tooltip = "Font size of the rank tag." },
    { key = "autoFriendlyPlates", type = "boolean", label = "Turn on friendly nameplates",
      tooltip = "Guild members only get highlighted when friendly player nameplates are visible. " ..
                "Tick this to switch them on automatically (your old setting comes back if you untick it)." },
    { key = "showMinimap", type = "boolean", label = "Show minimap button",
      tooltip = "Show the Guild Rank Highlight button on the minimap. /grh minimap brings it back." },
}

-- Called whenever any option changes, from any UI
function ns.OnOptionChanged(key)
    if key == "autoFriendlyPlates" then
        ns.ApplyFriendlyPlates()
    elseif key ~= "showMinimap" then
        ns.RefreshAll()
    end
    if ns.UpdateMinimapButton then ns.UpdateMinimapButton() end
    if ns.RefreshConfig then ns.RefreshConfig() end
end

function ns.SetOption(key, value)
    local setting = settingObjs[key]
    if setting then
        setting:SetValue(value) -- fires the value changed callback below
    else
        ns.db[key] = value
        ns.OnOptionChanged(key)
    end
end

function ns.SetEnabled(value)
    ns.SetOption("enabled", value)
end

-------------------------------------------------------------------------------
-- Colour picker (new API on retail, old field based API as a fallback)
-------------------------------------------------------------------------------

function ns.OpenColourPicker(rankIndex, onChange)
    local r, g, b = ns.GetRankColour(rankIndex)
    local function onPick()
        local nr, ng, nb = ColorPickerFrame:GetColorRGB()
        ns.SetRankColour(rankIndex, nr, ng, nb)
        onChange()
    end
    local function onCancel(previous)
        previous = previous or ColorPickerFrame.previousValues or { r = r, g = g, b = b }
        ns.SetRankColour(rankIndex, previous.r, previous.g, previous.b)
        onChange()
    end

    if ColorPickerFrame.SetupColorPickerAndShow then
        ColorPickerFrame:SetupColorPickerAndShow({
            r = r, g = g, b = b,
            hasOpacity = false,
            swatchFunc = onPick,
            cancelFunc = onCancel,
        })
    else
        ColorPickerFrame:Hide()
        ColorPickerFrame.hasOpacity = false
        ColorPickerFrame.previousValues = { r = r, g = g, b = b }
        ColorPickerFrame.func = onPick
        ColorPickerFrame.cancelFunc = onCancel
        ColorPickerFrame:SetColorRGB(r, g, b)
        ColorPickerFrame:Show()
    end
end

-------------------------------------------------------------------------------
-- Rank colour rows (shared by the Settings sub page and the config window)
-- Builds the rows under `anchor` and returns a refresh function.
-------------------------------------------------------------------------------

function ns.CreateRankRows(parent, anchor, rowWidth)
    local rows = {}
    rowWidth = rowWidth or 400

    local empty = parent:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    empty:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -12)
    empty:SetText("You are not in a guild, or the roster has not loaded yet.")

    local function Refresh()
        local numRanks = math.min(ns.NumRanks(), ns.MAX_RANKS)
        empty:SetShown(numRanks == 0)
        for i = 0, ns.MAX_RANKS - 1 do
            local row = rows[i]
            if i < numRanks then
                row.label:SetText(ns.rankNames[i] or ("Rank " .. (i + 1)))
                row.swatch.tex:SetColorTexture(ns.GetRankColour(i))
                row:Show()
            else
                row:Hide()
            end
        end
    end

    for i = 0, ns.MAX_RANKS - 1 do
        local row = CreateFrame("Frame", nil, parent)
        row:SetSize(rowWidth, 24)
        row:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -10 - i * 27)

        local swatch = CreateFrame("Button", nil, row)
        swatch:SetSize(20, 20)
        swatch:SetPoint("LEFT")
        local border = swatch:CreateTexture(nil, "BACKGROUND")
        border:SetAllPoints()
        border:SetColorTexture(0, 0, 0, 1)
        swatch.tex = swatch:CreateTexture(nil, "ARTWORK")
        swatch.tex:SetPoint("TOPLEFT", 2, -2)
        swatch.tex:SetPoint("BOTTOMRIGHT", -2, 2)
        swatch:SetScript("OnClick", function() ns.OpenColourPicker(i, Refresh) end)
        row.swatch = swatch

        local reset = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        reset:SetSize(60, 20)
        reset:SetPoint("RIGHT")
        reset:SetText("Reset")
        reset:SetScript("OnClick", function()
            ns.ResetRankColour(i)
            Refresh()
        end)

        row.label = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        row.label:SetPoint("LEFT", swatch, "RIGHT", 8, 0)
        row.label:SetPoint("RIGHT", reset, "LEFT", -8, 0)
        row.label:SetJustifyH("LEFT")

        rows[i] = row
    end

    return Refresh
end

local function BuildColourPanel()
    local panel = CreateFrame("Frame")

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightHuge")
    title:SetPoint("TOPLEFT", 10, -15)
    title:SetText("Rank Colours")

    local desc = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    desc:SetWidth(560)
    desc:SetJustifyH("LEFT")
    desc:SetText("Click a swatch to choose the colour for that guild rank. Rank names come from your guild's settings.")

    local refresh = ns.CreateRankRows(panel, desc, 400)
    panel:SetScript("OnShow", function()
        ns.RequestRoster()
        refresh()
    end)
    return panel
end

-------------------------------------------------------------------------------
-- Blizzard Settings panel
-------------------------------------------------------------------------------

function ns.InitSettings(db)
    if not (Settings and Settings.RegisterVerticalLayoutCategory) then
        return -- no modern Settings API on this client; the config window covers it
    end

    category = Settings.RegisterVerticalLayoutCategory(CATEGORY_NAME)

    for _, opt in ipairs(ns.OPTIONS) do
        local key = opt.key
        local setting = Settings.RegisterAddOnSetting(
            category, "GRH_" .. key, key, db, opt.type, opt.label, ns.DEFAULTS[key])
        setting:SetValueChangedCallback(function() ns.OnOptionChanged(key) end)
        settingObjs[key] = setting

        if opt.type == "boolean" then
            Settings.CreateCheckbox(category, setting, opt.tooltip)
        else
            local options = Settings.CreateSliderOptions(opt.min, opt.max, opt.step)
            if MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label then
                options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right)
            end
            Settings.CreateSlider(category, setting, options, opt.tooltip)
        end
    end

    Settings.RegisterCanvasLayoutSubcategory(category, BuildColourPanel(), "Rank Colours")
    Settings.RegisterAddOnCategory(category)
end

-- Opens the Blizzard panel if there is one, otherwise the config window
function ns.OpenSettings()
    if category then
        Settings.OpenToCategory(category:GetID())
    elseif ns.ToggleConfig then
        ns.ToggleConfig(true)
    end
end
end)
