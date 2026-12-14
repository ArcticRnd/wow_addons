local _, Esky = ... Esky:AddFile("EmoteRoulette", function(...) -- Emote Roulette: settings window + minimap button
-- Works on retail and WoW Forever (no Blizzard Settings API needed).
-- Open with /emo, the minimap button, or the AddOn compartment on retail.

local ADDON, ns = ...

local GOLD = "|cffffd100"
local ICON = "Interface\\Icons\\Spell_Magic_PolymorphChicken"

local configFrame
local widgets = {}
local selected = "thanks"

local OPTIONS = {
    { key = "showBar", type = "boolean", label = "Show the button bar",
      tooltip = "One button per mood. /emo bar brings it back if you hide it." },
    { key = "lockBar", type = "boolean", label = "Lock the bar",
      tooltip = "Hides the yellow drag handle so you can't move it by accident." },
    { key = "vertical", type = "boolean", label = "Stack the bar vertically",
      tooltip = "For people who like their buttons in a tower." },
    { key = "noRepeat", type = "boolean", label = "No repeats back to back",
      tooltip = "Never fires the same emote twice in a row from one button. Variety is the spice of rudeness." },
    { key = "showMinimap", type = "boolean", label = "Show minimap button",
      tooltip = "/emo minimap brings it back if you hide it." },
    { key = "barScale", type = "number", label = "Bar size", min = 0.6, max = 2, step = 0.1, fmt = "%.1fx",
      tooltip = "Tiny and tasteful, or big enough to land planes on." },
    { key = "lineChance", type = "number", label = "Cheeky line chance", min = 0, max = 1, step = 0.05, fmt = "%d%%", pct = true,
      tooltip = "How often a random line from the mood's list goes out after the emote. 0 means emotes only, 100 means every time (your mates may tire of you)." },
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
    cb.label = text
    cb:SetScript("OnClick", function(self)
        local v = self:GetChecked() and true or false
        if opt.set then opt.set(v) else ns.SetOption(opt.key, v) end
    end)
    AddTooltip(cb, opt.label, opt.tooltip)
    cb.Refresh = function(self)
        if opt.get then self:SetChecked(opt.get()) else self:SetChecked(ns.db[opt.key]) end
    end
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
    fill:SetColorTexture(1, 0.82, 0, 0.9)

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

local function CreateLabel(parent, text, font)
    local fs = parent:CreateFontString(nil, "ARTWORK", font or "GameFontNormal")
    fs:SetJustifyH("LEFT")
    fs:SetText(text)
    return fs
end

local function Backdrop(frame)
    local bg = frame:CreateTexture(nil, "BACKGROUND")
    bg:SetPoint("TOPLEFT", -4, 4)
    bg:SetPoint("BOTTOMRIGHT", 4, -4)
    bg:SetColorTexture(0, 0, 0, 0.5)
end

-------------------------------------------------------------------------------
-- Settings window
-------------------------------------------------------------------------------

local function BuildConfig()
    local f = CreateFrame("Frame", "EmoteRouletteConfig", UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(620, 430)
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
    tinsert(UISpecialFrames, "EmoteRouletteConfig") -- Esc closes it

    local pos = ns.db.configPos
    if pos then
        f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        f:SetPoint("CENTER")
    end

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOP", 0, -5)
    title:SetText("Emote Roulette")

    -- Left column: options
    local left = CreateFrame("Frame", nil, f)
    left:SetPoint("TOPLEFT", 16, -36)
    left:SetSize(240, 340)

    local optHeader = CreateLabel(left, "Options", "GameFontNormalLarge")
    optHeader:SetPoint("TOPLEFT")

    local y = -26
    for _, opt in ipairs(OPTIONS) do
        local w
        if opt.type == "boolean" then
            w = CreateCheckbox(left, opt)
            w:SetPoint("TOPLEFT", 0, y)
            y = y - 26
        else
            w = CreateSlider(left, opt, 230)
            w:SetPoint("TOPLEFT", 0, y - 6)
            y = y - 48
        end
        widgets[#widgets + 1] = w
    end

    local tip = CreateLabel(left, "Every button needs a friendly target. Keybinds live in Options > Key Bindings > AddOns > Emote Roulette.", "GameFontDisableSmall")
    tip:SetPoint("TOPLEFT", 4, y - 10)
    tip:SetWidth(230)

    -- Right column: the moods
    local right = CreateFrame("Frame", nil, f)
    right:SetPoint("TOPLEFT", 280, -36)
    right:SetSize(320, 340)

    local moodHeader = CreateLabel(right, "Moods", "GameFontNormalLarge")
    moodHeader:SetPoint("TOPLEFT")

    -- one icon per mood to pick which one you're editing
    for i, cat in ipairs(ns.CATS) do
        local b = CreateFrame("Button", nil, right)
        b:SetSize(28, 28)
        b:SetPoint("TOPLEFT", (i - 1) * 34, -24)
        local icon = b:CreateTexture(nil, "ARTWORK")
        icon:SetAllPoints()
        icon:SetTexture(cat.icon)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        local ring = b:CreateTexture(nil, "OVERLAY")
        ring:SetPoint("TOPLEFT", -3, 3)
        ring:SetPoint("BOTTOMRIGHT", 3, -3)
        ring:SetTexture("Interface\\Buttons\\CheckButtonHilight")
        ring:SetBlendMode("ADD")
        b:SetScript("OnClick", function()
            if configFrame.ClearEditFocus then configFrame.ClearEditFocus() end
            selected = cat.key
            ns.RefreshConfig()
        end)
        AddTooltip(b, cat.label, "Click to edit this mood.")
        b.Refresh = function()
            ring:SetShown(selected == cat.key)
            icon:SetDesaturated(not ns.db.cats[cat.key].enabled)
        end
        widgets[#widgets + 1] = b
    end

    local moodName = CreateLabel(right, "", "GameFontHighlightLarge")
    moodName:SetPoint("TOPLEFT", 0, -62)
    moodName.Refresh = function(self) self:SetText(ns.CAT_BY_KEY[selected].label) end
    widgets[#widgets + 1] = moodName

    local enabled = CreateCheckbox(right, {
        label = "Button on the bar",
        tooltip = "Untick to hide this mood's button. Its keybind and /emo still work.",
        get = function() return ns.db.cats[selected].enabled end,
        set = function(v) ns.SetCategoryEnabled(selected, v) end,
    })
    enabled:SetPoint("TOPLEFT", 150, -56)
    widgets[#widgets + 1] = enabled

    -- Emotes: one line, words separated by spaces or commas
    local emLabel = CreateLabel(right, "Emotes", "GameFontNormal")
    emLabel:SetPoint("TOPLEFT", 0, -92)
    local emHint = CreateLabel(right, "slash words, spaces or commas", "GameFontDisableSmall")
    emHint:SetPoint("LEFT", emLabel, "RIGHT", 8, 0)

    local emotes = CreateFrame("EditBox", nil, right, "InputBoxTemplate")
    emotes:SetSize(310, 22)
    emotes:SetPoint("TOPLEFT", 6, -108)
    emotes:SetAutoFocus(false)
    emotes:SetMaxLetters(400)
    local function SaveEmotes(self)
        ns.SetCategoryEmotes(selected, ns.ParseEmotes(self:GetText()))
    end
    emotes:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    emotes:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    emotes:SetScript("OnEditFocusLost", SaveEmotes)
    emotes.Refresh = function(self)
        if not self:HasFocus() then self:SetText(table.concat(ns.db.cats[selected].emotes, ", ")) self:SetCursorPosition(0) end
    end
    AddTooltip(emotes, "Emotes", "The emotes this button picks from, like: thank, bow, cheer. Leave off the slash. " ..
        "Any emote the game knows works. Typos get a polite shrug from the game.")
    widgets[#widgets + 1] = emotes

    -- Cheeky lines: multi line, one per line
    local lnLabel = CreateLabel(right, "Cheeky lines", "GameFontNormal")
    lnLabel:SetPoint("TOPLEFT", 0, -140)
    local lnHint = CreateLabel(right, "one per line, %t = target", "GameFontDisableSmall")
    lnHint:SetPoint("LEFT", lnLabel, "RIGHT", 8, 0)

    local scroll = CreateFrame("ScrollFrame", nil, right, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 4, -160)
    scroll:SetSize(290, 120)
    Backdrop(scroll)

    local lines = CreateFrame("EditBox", nil, scroll)
    lines:SetMultiLine(true)
    lines:SetAutoFocus(false)
    lines:SetFontObject(ChatFontNormal)
    lines:SetWidth(285)
    lines:SetMaxLetters(2000)
    scroll:SetScrollChild(lines)
    scroll:EnableMouse(true)
    scroll:SetScript("OnMouseDown", function() lines:SetFocus() end)
    lines:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    lines:SetScript("OnEditFocusLost", function(self)
        ns.SetCategoryLines(selected, ns.ParseLines(self:GetText()))
    end)
    lines:SetScript("OnCursorChanged", function(self, _, cy, _, ch)
        -- keep the cursor in view while typing
        local top = scroll:GetVerticalScroll()
        local h = scroll:GetHeight()
        cy = -cy
        if cy < top then scroll:SetVerticalScroll(cy)
        elseif cy + ch > top + h then scroll:SetVerticalScroll(cy + ch - h) end
    end)
    lines.Refresh = function(self)
        if not self:HasFocus() then self:SetText(table.concat(ns.db.cats[selected].lines, "\n")) end
    end
    AddTooltip(scroll, "Cheeky lines", "Sometimes sent after the emote (see Cheeky line chance). Plain lines go out as /e, " ..
        "so write them like \"tips their hat to %t.\" Start a line with /s to say it out loud instead.")
    widgets[#widgets + 1] = lines

    f.ClearEditFocus = function()
        emotes:ClearFocus()
        lines:ClearFocus()
    end

    local tryBtn = CreateButton(right, "Try it", 80, function()
        f.ClearEditFocus()
        ns.FireDirect(selected)
    end)
    tryBtn:SetPoint("TOPLEFT", 0, -294)
    AddTooltip(tryBtn, "Try it", "Fires a random emote from this mood at your target, right now. Needs a friendly target, so no testing on the boar.")

    local resetMood = CreateButton(right, "Reset this mood", 120, function()
        f.ClearEditFocus()
        ns.ResetCategory(selected)
    end)
    resetMood:SetPoint("LEFT", tryBtn, "RIGHT", 8, 0)
    AddTooltip(resetMood, "Reset this mood", "Puts this mood's emotes and lines back the way they came. Your other moods stay as they are.")

    -- Bottom buttons
    local resetBtn = CreateButton(f, "Reset bar position", 140, function()
        ns.ResetBar()
    end)
    resetBtn:SetPoint("BOTTOMLEFT", 14, 12)
    AddTooltip(resetBtn, "Reset bar position", "Puts the bar back near the bottom middle of the screen and shows it.")

    f:SetScript("OnShow", function() ns.RefreshConfig() end)
    f:SetScript("OnHide", function() f.ClearEditFocus() end)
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
local ICON_NAME = "EmoteRoulette"

local function OnTooltipShow(tt)
    tt:AddLine("Emote Roulette", 1, 1, 1)
    tt:AddLine("Bar: " .. (ns.db.showBar and "|cff20ff20showing|r" or "|cffff2020hidden|r"))
    tt:AddLine(" ")
    tt:AddLine(GOLD .. "Left click:|r open settings")
    tt:AddLine(GOLD .. "Right click:|r show or hide the button bar")
    tt:AddLine(GOLD .. "Drag:|r move this button")
end

function ns.UpdateMinimapButton()
    if not DBIcon or not ns.db.minimap then return end
    ns.db.minimap.hide = not ns.db.showMinimap
    if ns.db.showMinimap then DBIcon:Show(ICON_NAME) else DBIcon:Hide(ICON_NAME) end
    local b = DBIcon:GetMinimapButton(ICON_NAME)
    if b and b.icon then b.icon:SetDesaturated(not ns.db.showBar) end
end

function ns.InitMinimapButton()
    if not (LDB and DBIcon) or DBIcon:IsRegistered(ICON_NAME) then return end

    -- LibDBIcon keeps its own little table: { hide, minimapPos, lock }.
    -- Carry over where the old hand-rolled button sat so it doesn't jump.
    local db = ns.db
    if type(db.minimap) ~= "table" then
        db.minimap = { hide = db.showMinimap == false, minimapPos = (db.minimapAngle or 220) % 360 }
    end
    db.minimapAngle = nil

    local obj = LDB:NewDataObject(ICON_NAME, {
        type = "launcher",
        label = "Emote Roulette",
        icon = ICON,
        OnClick = function(_, button)
            if button == "RightButton" then
                ns.SetOption("showBar", not ns.db.showBar)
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
function EmoteRoulette_OnCompartmentClick(_, button)
    if not ns.db then return end
    if button == "RightButton" then
        ns.SetOption("showBar", not ns.db.showBar)
    else
        ns.ToggleConfig()
    end
end
end)
