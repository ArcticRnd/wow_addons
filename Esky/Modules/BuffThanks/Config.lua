local _, Esky = ... Esky:AddFile("BuffThanks", function(...) -- Buff Thanks: config window, minimap button, AddOn compartment, options panel entry
-- Works on retail and WoW Forever (no Blizzard Settings API needed for the window).
-- Open with /bth, the minimap button, or the AddOn compartment on retail.

local ADDON, ns = ...

local GOLD = ns.GOLD
local ICON = "Interface\\Icons\\Spell_Holy_WordFortitude"

local configFrame
local widgets = {}   -- things with a :Refresh()
local refreshList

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

local function MakeCheck(parent, label, tooltip, getter, onClick)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(26, 26)
    if cb.Text then cb.Text:SetText("") end
    if cb.text then cb.text:SetText("") end
    local fs = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    fs:SetPoint("LEFT", cb, "RIGHT", 4, 1)
    fs:SetText(label)
    cb:SetHitRectInsets(0, -fs:GetStringWidth() - 6, 0, 0)
    cb:SetScript("OnClick", function(self) onClick(self:GetChecked() and true or false) end)
    AddTooltip(cb, label, tooltip)
    cb.Refresh = function(self) self:SetChecked(getter()) end
    table.insert(widgets, cb)
    return cb
end

local function OptionCheck(parent, key, label, tooltip)
    return MakeCheck(parent, label, tooltip,
        function() return ns.db[key] end,
        function(v) ns.SetOption(key, v) end)
end

local function CreateSlider(parent, key, label, tooltip, min, max, step, width, suffix)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(width, 42)

    local fs = holder:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    fs:SetPoint("TOPLEFT", 4, 0)
    fs:SetText(label)

    local valueText = holder:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    valueText:SetPoint("TOPRIGHT", -4, 0)

    local slider = CreateFrame("Slider", nil, holder)
    slider:SetOrientation("HORIZONTAL")
    slider:SetPoint("TOPLEFT", 4, -18)
    slider:SetPoint("TOPRIGHT", -4, -18)
    slider:SetHeight(16)
    slider:SetMinMaxValues(min, max)
    slider:SetValueStep(step)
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
    slider:GetThumbTexture():SetSize(32, 32)

    local updating = false
    local function Paint(value)
        valueText:SetText(value .. (suffix or ""))
        fill:SetWidth(math.max(1, (slider:GetWidth() or width) * (value - min) / (max - min)))
    end

    slider:SetScript("OnValueChanged", function(_, value)
        value = math.floor(value / step + 0.5) * step
        Paint(value)
        if not updating and value ~= ns.db[key] then ns.SetOption(key, value) end
    end)
    slider:SetScript("OnMouseWheel", function(self, delta)
        self:SetValue(math.min(max, math.max(min, self:GetValue() + delta * step)))
    end)
    AddTooltip(slider, label, tooltip)

    holder.Refresh = function()
        updating = true
        slider:SetValue(ns.db[key])
        updating = false
        Paint(ns.db[key])
    end
    table.insert(widgets, holder)
    return holder
end

local function CreateButton(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

-- Edit box with grey hint text when it's empty
local function CreateEditBox(parent, width, hint)
    local eb = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    eb:SetSize(width, 20)
    eb:SetAutoFocus(false)
    eb:SetMaxLetters(255)
    eb:SetScript("OnEscapePressed", eb.ClearFocus)
    eb:SetScript("OnEnterPressed", eb.ClearFocus)

    eb.hint = eb:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    eb.hint:SetPoint("LEFT", 2, 0)
    eb.hint:SetPoint("RIGHT", -2, 0)
    eb.hint:SetJustifyH("LEFT")
    eb.hint:SetWordWrap(false)
    eb.hint:SetText(hint or "")

    eb.UpdateHint = function(self)
        self.hint:SetShown(self:GetText() == "" and not self:HasFocus())
    end
    eb:SetScript("OnEditFocusGained", eb.UpdateHint)
    eb:SetScript("OnEditFocusLost", eb.UpdateHint)
    return eb
end

-------------------------------------------------------------------------------
-- Per buff message list
-------------------------------------------------------------------------------

local ROW_HEIGHT = 30
local LIST_WIDTH = 318

local function CleanRule(spell)
    local r = ns.db.rules[spell]
    if r and not r.skip and strtrim(r.msg or "") == "" then
        ns.db.rules[spell] = nil
    end
end

local function CreateRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(LIST_WIDTH, ROW_HEIGHT)

    local stripe = row:CreateTexture(nil, "BACKGROUND")
    stripe:SetAllPoints()
    stripe:SetColorTexture(1, 1, 1, 0.04)
    row.stripe = stripe

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(22, 22)
    row.icon:SetPoint("LEFT", 4, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetWidth(96)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)

    row.remove = CreateFrame("Button", nil, row, "UIPanelCloseButton")
    row.remove:SetSize(22, 22)
    row.remove:SetPoint("RIGHT", -2, 0)
    AddTooltip(row.remove, "Forget this buff", "Removes its message and takes it off the list. It comes back if someone casts it on you again.")
    row.remove:SetScript("OnClick", function()
        ns.db.rules[row.spell] = nil
        ns.db.seen[row.spell] = nil
        refreshList()
    end)

    row.skip = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    row.skip:SetSize(22, 22)
    row.skip:SetPoint("RIGHT", row.remove, "LEFT", -2, 0)
    if row.skip.Text then row.skip.Text:SetText("") end
    if row.skip.text then row.skip.text:SetText("") end
    AddTooltip(row.skip, "Skip", "Never thank anyone for this buff.")
    row.skip:SetScript("OnClick", function(self)
        local r = ns.db.rules[row.spell] or {}
        r.skip = self:GetChecked() and true or false
        ns.db.rules[row.spell] = r
        CleanRule(row.spell)
        row.edit:SetAlpha(r.skip and 0.4 or 1)
    end)

    row.edit = CreateEditBox(row, 126, "(default)")
    row.edit:SetPoint("LEFT", row.name, "RIGHT", 8, 0)
    row.edit:SetScript("OnTextChanged", function(self, userInput)
        self:UpdateHint()
        if not userInput or not row.spell then return end
        local r = ns.db.rules[row.spell] or {}
        r.msg = self:GetText()
        ns.db.rules[row.spell] = r
        CleanRule(row.spell)
    end)
    row.edit:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(row.spell or "", 1, 1, 1)
        GameTooltip:AddLine("Message for this buff. Leave it empty to use the default.", nil, nil, nil, true)
        local s = ns.db.seen[row.spell]
        if s and s.count and s.count > 0 then
            GameTooltip:AddLine(("Strangers have given you this %d time%s."):format(s.count, s.count == 1 and "" or "s"), 0.6, 0.6, 0.6)
        end
        GameTooltip:Show()
    end)
    row.edit:SetScript("OnLeave", GameTooltip_Hide)

    return row
end

local function BuildList(parent, width, height)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetSize(width, height)

    local bg = scroll:CreateTexture(nil, "BACKGROUND")
    bg:SetPoint("TOPLEFT", -4, 4)
    bg:SetPoint("BOTTOMRIGHT", 4, -4)
    bg:SetColorTexture(0, 0, 0, 0.35)

    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(width, height)
    scroll:SetScrollChild(content)

    local empty = content:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    empty:SetPoint("TOPLEFT", 8, -10)
    empty:SetPoint("RIGHT", -8, 0)
    empty:SetJustifyH("LEFT")
    empty:SetText("No buffs yet. They turn up here once a stranger buffs you, or add one above.")

    local rows = {}

    local function refresh()
        local names, seenSet = {}, {}
        for spell in pairs(ns.db.seen) do
            seenSet[spell] = true
            table.insert(names, spell)
        end
        for spell in pairs(ns.db.rules) do
            if not seenSet[spell] then table.insert(names, spell) end
        end
        table.sort(names)

        for i, spell in ipairs(names) do
            local row = rows[i]
            if not row then
                row = CreateRow(content)
                row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
                rows[i] = row
            end
            local rule = ns.db.rules[spell] or {}
            local seen = ns.db.seen[spell]
            row.spell = spell
            row.icon:SetTexture((seen and seen.icon) or select(2, ns.SpellInfo(spell)) or 134400)
            row.name:SetText(spell)
            if not row.edit:HasFocus() then row.edit:SetText(rule.msg or "") end
            row.edit:SetCursorPosition(0)
            row.edit:UpdateHint()
            row.edit:SetAlpha(rule.skip and 0.4 or 1)
            row.skip:SetChecked(rule.skip and true or false)
            row.stripe:SetShown(i % 2 == 0)
            row:Show()
        end
        for i = #names + 1, #rows do rows[i]:Hide() end
        empty:SetShown(#names == 0)
        content:SetHeight(math.max(height, #names * ROW_HEIGHT))
    end
    return refresh, scroll
end

-------------------------------------------------------------------------------
-- Config window
-------------------------------------------------------------------------------

local MODES = {
    { key = "ask",  label = "Pop up a Thank button",
      tip = "Shows a popup with a Thank button. It's a secure button, so the game always allows it. Bind a key (Key Bindings > AddOns > Buff Thanks) for one tap thanks." },
    { key = "auto", label = "Emote automatically (outdoors, solo)",
      tip = "Does your emote all by itself, like BuffTap on WoW Forever. Emote messages only, outdoors only, never in combat; whispers and /say still use the popup. " ..
            "If the game blocks it (you'll see Blizzard's popup once), it switches itself off on this client and uses the Thank button instead. /bth unblock lets it try again." },
    { key = "note", label = "Just tell me in chat",
      tip = "Prints who buffed you. The thanking is up to you." },
}

local function BuildConfig()
    local f = CreateFrame("Frame", "BuffThanksConfig", UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(680, 520)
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
    tinsert(UISpecialFrames, "BuffThanksConfig") -- Esc closes it

    local pos = ns.db.configPos
    if pos then
        f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        f:SetPoint("CENTER")
    end

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOP", 0, -5)
    title:SetText("Buff Thanks")

    ---------------------------------------------------------------------------
    -- Left column: options
    ---------------------------------------------------------------------------
    local left = CreateFrame("Frame", nil, f)
    left:SetPoint("TOPLEFT", 16, -36)
    left:SetSize(290, 440)

    local h1 = left:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    h1:SetPoint("TOPLEFT")
    h1:SetText("Options")

    local y = -26
    local function Place(w, gap)
        w:SetPoint("TOPLEFT", 0, y)
        y = y - (gap or 28)
    end

    Place(OptionCheck(left, "enabled", "Thank people who buff me",
        "Watch for buffs from players outside your party or raid."), 34)

    local modeLabel = left:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    modeLabel:SetPoint("TOPLEFT", 4, y)
    modeLabel:SetText("When someone buffs me:")
    y = y - 20

    for _, m in ipairs(MODES) do
        local cb = MakeCheck(left, m.label, m.tip,
            function() return ns.db.mode == m.key end,
            function()
                ns.SetOption("mode", m.key)
                if m.key == "auto" and ns.db.autoBlocked then
                    ns.Print("heads up: this client blocked automatic emotes before, so you'll still get the popup. /bth unblock to try again.")
                end
            end)
        cb:SetPoint("TOPLEFT", 12, y)
        y = y - 26
    end
    y = y - 8

    Place(OptionCheck(left, "thankGroup", "Thank party and raid members too",
        "Normally only strangers get thanked. Tick this to thank your own group as well (prepare for a lot of thanking)."))
    Place(OptionCheck(left, "chatNote", "Tell me in chat when I thank someone",
        "Prints a little note like \"thanked Bob for Arcane Intellect\" that only you can see."))
    Place(OptionCheck(left, "toastSound", "Play a sound with the popup",
        "A little ding when the Thank popup appears."))
    Place(OptionCheck(left, "showMinimap", "Show minimap button",
        "/bth minimap brings it back if you hide it."), 36)

    Place(CreateSlider(left, "throttleMins", "Don't thank the same person again for",
        "Stops you thanking the same generous soul every time they rebuff you.",
        1, 60, 1, 270, " min"), 52)
    Place(CreateSlider(left, "toastSeconds", "Popup stays up for",
        "How long the Thank popup waits before giving up on you.",
        10, 120, 5, 270, " sec"), 52)

    ---------------------------------------------------------------------------
    -- Right column: messages
    ---------------------------------------------------------------------------
    local right = CreateFrame("Frame", nil, f)
    right:SetPoint("TOPLEFT", 326, -36)
    right:SetSize(340, 440)

    local h2 = right:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    h2:SetPoint("TOPLEFT")
    h2:SetText("Messages")

    local defLabel = right:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    defLabel:SetPoint("TOPLEFT", 0, -28)
    defLabel:SetText("Default message")

    local defBox = CreateEditBox(right, 324, "/thank <name>")
    defBox:SetPoint("TOPLEFT", 6, -44)
    defBox:SetScript("OnTextChanged", function(self, userInput)
        self:UpdateHint()
        if userInput then ns.db.defaultMessage = self:GetText() end
    end)
    defBox.Refresh = function(self)
        if not self:HasFocus() then self:SetText(ns.db.defaultMessage or "") end
        self:SetCursorPosition(0)
        self:UpdateHint()
    end
    table.insert(widgets, defBox)

    local help = right:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    help:SetPoint("TOPLEFT", 0, -70)
    help:SetWidth(334)
    help:SetJustifyH("LEFT")
    help:SetSpacing(2)
    help:SetText(
        GOLD .. "<name>|r is the caster, " .. GOLD .. "<spell>|r is the buff.\n" ..
        GOLD .. "/thank <name>|r or any emote (/bow, /cheer, /kiss...) does the emote.\n" ..
        GOLD .. "/w|r whispers the caster, " .. GOLD .. "/e|r is a custom emote, " ..
        GOLD .. "/s|r says it (asks first).\n" ..
        "No slash at all? It gets whispered.")

    local perLabel = right:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    perLabel:SetPoint("TOPLEFT", 0, -136)
    perLabel:SetText("Per buff")

    local addBox = CreateEditBox(right, 234, "Spell name or ID, e.g. Arcane Intellect")
    addBox:SetPoint("TOPLEFT", 6, -152)
    addBox:SetScript("OnTextChanged", function(self) self:UpdateHint() end)

    local function AddSpell()
        local text = strtrim(addBox:GetText() or "")
        if text == "" then return end
        local name, icon = ns.SpellInfo(tonumber(text) or text)
        name = name or text
        ns.db.seen[name] = ns.db.seen[name] or { count = 0 }
        ns.db.seen[name].icon = icon or ns.db.seen[name].icon
        addBox:SetText("")
        addBox:ClearFocus()
        refreshList()
    end
    addBox:SetScript("OnEnterPressed", AddSpell)

    local addBtn = CreateButton(right, "Add", 80, AddSpell)
    addBtn:SetPoint("LEFT", addBox, "RIGHT", 8, 0)

    local colSkip = right:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    colSkip:SetPoint("TOPRIGHT", -52, -178)
    colSkip:SetText("Skip")

    local list
    refreshList, list = BuildList(right, LIST_WIDTH, 240)
    list:SetPoint("TOPLEFT", 0, -194) -- the scroll bar hangs off the right edge

    ---------------------------------------------------------------------------
    -- Bottom buttons
    ---------------------------------------------------------------------------
    local testBtn = CreateButton(f, "Test", 90, function() ns.Test() end)
    testBtn:SetPoint("BOTTOMLEFT", 14, 12)
    AddTooltip(testBtn, "Test", "Pretends your target (or a made up stranger) just buffed you, and shows what would be sent. Nothing actually goes out.")

    local resetBtn = CreateButton(f, "Forget who I've thanked", 170, function()
        ns.ResetThrottle()
        ns.Print("forgot who I've already thanked, everyone's fair game again.")
    end)
    resetBtn:SetPoint("LEFT", testBtn, "RIGHT", 8, 0)

    local toastBtn = CreateButton(f, "Reset popup position", 150, function()
        ns.ResetToastPosition()
    end)
    toastBtn:SetPoint("LEFT", resetBtn, "RIGHT", 8, 0)

    f:SetScript("OnShow", function() ns.RefreshConfig() end)
    return f
end

function ns.RefreshConfig()
    if not configFrame or not configFrame:IsShown() then return end
    for _, w in ipairs(widgets) do w:Refresh() end
    if refreshList then refreshList() end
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
local ICON_NAME = "BuffThanks"

local function OnTooltipShow(tt)
    tt:AddLine("Buff Thanks", 1, 1, 1)
    tt:AddLine("Thanking: " .. (ns.db.enabled and "|cff20ff20on|r" or "|cffff2020off|r"))
    tt:AddLine("Mode: " .. (ns.MODE_NAMES[ns.db.mode] or ns.db.mode))
    tt:AddLine(" ")
    tt:AddLine(GOLD .. "Left click:|r open settings")
    tt:AddLine(GOLD .. "Right click:|r turn thanking on/off")
    tt:AddLine(GOLD .. "Shift + right click:|r change mode")
    tt:AddLine(GOLD .. "Drag:|r move this button")
end

function ns.UpdateMinimapButton()
    if not DBIcon or not ns.db.minimap then return end
    ns.db.minimap.hide = not ns.db.showMinimap
    if ns.db.showMinimap then DBIcon:Show(ICON_NAME) else DBIcon:Hide(ICON_NAME) end
    local b = DBIcon:GetMinimapButton(ICON_NAME)
    if b and b.icon then b.icon:SetDesaturated(not ns.db.enabled) end
end

local function OnRightClick()
    if IsShiftKeyDown() then
        ns.NextMode()
    else
        ns.SetOption("enabled", not ns.db.enabled)
        ns.Print(ns.db.enabled and "on. Generosity will be rewarded." or "off. Strangers get no love.")
    end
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
        label = "Buff Thanks",
        icon = ICON,
        OnClick = function(_, button)
            if button == "RightButton" then
                OnRightClick()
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
function BuffThanks_OnCompartmentClick(_, button)
    if button == "RightButton" then
        OnRightClick()
    else
        ns.ToggleConfig()
    end
end

-------------------------------------------------------------------------------
-- Entry in Esc > Options > AddOns, which just opens the window
-------------------------------------------------------------------------------

function ns.InitSettingsPanel()
    local panel = CreateFrame("Frame")
    panel.name = "Buff Thanks"

    local t = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    t:SetPoint("TOPLEFT", 16, -16)
    t:SetText("Buff Thanks")

    local d = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    d:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -8)
    d:SetWidth(520)
    d:SetJustifyH("LEFT")
    d:SetText("All the settings live in their own window. Type /bth, click the minimap button, or press this:")

    local b = CreateButton(panel, "Open Buff Thanks", 160, function() ns.ToggleConfig(true) end)
    b:SetPoint("TOPLEFT", d, "BOTTOMLEFT", 0, -12)

    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
        Settings.RegisterAddOnCategory(category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end
end
end)
