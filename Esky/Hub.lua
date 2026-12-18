-- Esky: the hub window, the one minimap button, and /esky.

local ADDON, Esky = ...

local GOLD = "|cffffd100"
local GREY = "|cff9d9d9d"
local RED = "|cffff4040"
local ICON = "Interface\\Icons\\INV_Box_01"
local ROW_H = 50

-- Key binding names, so the Key Bindings screen reads nicely even when a
-- module is off (a module that loads sets the same names itself).
BINDING_HEADER_BUFFTHANKS = BINDING_HEADER_BUFFTHANKS or "Buff Thanks (Esky)"
BINDING_HEADER_EMOTEROULETTE = BINDING_HEADER_EMOTEROULETTE or "Emote Roulette (Esky)"

-------------------------------------------------------------------------------
-- Run a module's slash command as if it was typed
-------------------------------------------------------------------------------

function Esky.RunSlash(text, m)
    local cmd, rest = text:match("^(/%S+)%s*(.-)$")
    if not cmd then return false end
    cmd = cmd:lower()
    -- 1. what the module registered while it loaded (see MakeEnv in Core.lua)
    if m and m.slashKeys then
        local key = m.slashKeys[cmd]
        local handler = key and (m.slashFuncs[key] or SlashCmdList[key])
        if handler then handler(rest) return true end
    end
    -- 2. the game's lookup table, once the chat code has built it
    local hashed = hash_SlashCmdList and hash_SlashCmdList[cmd:upper()]
    if hashed then hashed(rest) return true end
    -- 3. the old-fashioned hunt through SLASH_ names
    for key, handler in pairs(SlashCmdList) do
        for i = 1, 9 do
            local s = _G["SLASH_" .. key .. i]
            if not s then break end
            if s:lower() == cmd then
                handler(rest)
                return true
            end
        end
    end
    -- 4. last resort: type it into the chat box for them
    if ChatFrame_OpenChat and ChatEdit_SendText then
        local eb = ChatEdit_ChooseBoxForSend and ChatEdit_ChooseBoxForSend() or (DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.editBox)
        if eb then
            ChatFrame_OpenChat("")
            eb:SetText(text)
            ChatEdit_SendText(eb, 0)
            return true
        end
    end
    return false
end

-------------------------------------------------------------------------------
-- Status words
-------------------------------------------------------------------------------

local function ClassName(class)
    return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]) or class
end

function Esky:StatusText(key)
    local m = self.modules[key]
    if self:IsPending(key) then
        if self:IsWanted(key) then return GOLD .. "Packed. Goes live after a /reload.|r" end
        if m.state == "running" then return GOLD .. "Still running until you /reload, then off.|r" end
        return GOLD .. "Off after a /reload.|r"
    end
    local s = m.state
    if s == "running" then return "|cff40ff40Running.|r" end
    if s == "off" then return GREY .. "Off. Tick it to pack it.|r" end
    if s == "standalone" and self:StaleStandalone(key) then
        return RED .. "Old standalone v" .. self:StaleStandalone(key) .. " is running, not this v" .. m.version ..
            ". Update it, or turn it off and /reload.|r"
    end
    if s == "standalone" then
        return "|cffff9933Napping: the standalone " .. m.title .. " addon is on, so it gets the job. " ..
            "Turn that one off to use this.|r"
    end
    if s == "nohost" then return "|cffff5555Needs " .. (m.hostLabel or table.concat(m.hosts, " or ")) .. ", which isn't on.|r" end
    if s == "class" then return GREY .. ClassName(m.class) .. " only. Sitting this character out.|r" end
    if s == "noclient" then return GREY .. "Not on this client: " .. tostring(m.checkWhy) .. ".|r" end
    if s == "error" then return "|cffff5555Broke while loading: " .. tostring(m.err):sub(1, 120) .. "|r" end
    return GREY .. "Waiting for the game to load.|r"
end

local function ShortStatus(key)
    local m = Esky.modules[key]
    if Esky:IsPending(key) then return GOLD .. "after /reload|r" end
    if Esky:StaleStandalone(key) then return RED .. "old standalone v" .. Esky:StaleStandalone(key) .. "|r" end
    local words = {
        running = "|cff40ff40running|r", off = GREY .. "off|r", standalone = "|cffff9933standalone|r",
        nohost = "|cffff5555needs " .. tostring(m.hostLabel) .. "|r", class = GREY .. "other class|r",
        noclient = GREY .. "not this client|r", error = "|cffff5555broke|r",
    }
    return words[m.state] or GREY .. "?|r"
end

-------------------------------------------------------------------------------
-- Little options window for the modules without their own settings
-------------------------------------------------------------------------------

local optFrame

local function AddTooltip(frame, title, text)
    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 1, 1)
        if text then GameTooltip:AddLine(text, nil, nil, nil, true) end
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", GameTooltip_Hide)
end

local function ShowOptions(key)
    local m = Esky.modules[key]
    optFrame = optFrame or {}
    local f = optFrame[key]
    if not f then
        f = CreateFrame("Frame", nil, Esky.hub, "BasicFrameTemplateWithInset")
        f:SetSize(320, 60)
        f:SetFrameStrata("DIALOG")
        f:SetPoint("TOPLEFT", Esky.hub, "TOPRIGHT", 4, 0)
        f:EnableMouse(true)
        local title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        title:SetPoint("TOP", 0, -5)
        title:SetText(m.title)
        local y = -34
        f.checks = {}
        for _, opt in ipairs(m.options) do
            if opt.type == "toggle" then
                local cb = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
                cb:SetSize(26, 26)
                cb:SetPoint("TOPLEFT", 14, y)
                local text = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
                text:SetPoint("LEFT", cb, "RIGHT", 4, 1)
                text:SetWidth(260)
                text:SetJustifyH("LEFT")
                text:SetText(opt.label)
                if cb.Text then cb.Text:SetText("") end
                if cb.text then cb.text:SetText("") end
                cb:SetHitRectInsets(0, -260, 0, 0)
                cb:SetScript("OnClick", function(self)
                    local db = _G[m.sv[1] or m.svChar[1]]
                    if db then db[opt.key] = self:GetChecked() and true or false end
                end)
                cb.Refresh = function(self)
                    local db = _G[m.sv[1] or m.svChar[1]]
                    self:SetChecked(db and db[opt.key])
                end
                if opt.tooltip then AddTooltip(cb, opt.label, opt.tooltip) end
                f.checks[#f.checks + 1] = cb
                y = y - 28
            elseif opt.type == "button" then
                local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
                b:SetSize(220, 22)
                b:SetPoint("TOPLEFT", 18, y - 2)
                b:SetText(opt.label)
                b:SetScript("OnClick", function()
                    Esky.RunSlash(opt.slash, m)
                    for _, cb in ipairs(f.checks) do cb:Refresh() end
                end)
                y = y - 28
            elseif opt.type == "note" then
                local t = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
                t:SetPoint("TOPLEFT", 18, y - 4)
                t:SetWidth(290)
                t:SetJustifyH("LEFT")
                t:SetText(GREY .. opt.text .. "|r")
                y = y - 22
            end
        end
        local more = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        more:SetPoint("TOPLEFT", 18, y - 6)
        more:SetText(GREY .. "Everything else: " .. m.slash .. " in chat.|r")
        f:SetHeight(-y + 34)
        optFrame[key] = f
    end
    for _, cb in ipairs(f.checks) do cb:Refresh() end
    for k, other in pairs(optFrame) do
        if k ~= key then other:Hide() end
    end
    f:Show()
end

local function OpenModuleSettings(key)
    local m = Esky.modules[key]
    if m.options then
        ShowOptions(key)
    elseif m.settings then
        -- Its own window can open underneath ours, so get out of the way.
        if Esky.hub then Esky.hub:Hide() end
        if not Esky.RunSlash(m.settings, m) then
            Esky.Print("couldn't find " .. m.settings .. ". Is " .. m.title .. " running?")
        end
    end
end

-------------------------------------------------------------------------------
-- The hub
-------------------------------------------------------------------------------

local rows = {}

local function RefreshHub()
    local hub = Esky.hub
    if not hub then return end
    for _, row in ipairs(rows) do
        local key, m = row.key, Esky.modules[row.key]
        row.check:SetChecked(Esky:IsWanted(key))
        row.status:SetText(Esky:StatusText(key))
        row.icon:SetDesaturated(m.state ~= "running")
        local stale = Esky:StaleStandalone(key)
        local line = m.title .. "  " .. GREY .. "v" .. m.version .. "  " .. m.slash .. "|r"
        if stale then line = line .. "  " .. RED .. "standalone v" .. stale .. " is older!|r" end
        row.name:SetText(line)
        if stale then
            row.bg:SetColorTexture(1, 0.15, 0.15, 0.22)
        else
            row.bg:SetColorTexture(1, 1, 1, row.shade)
        end
        if m.state == "standalone" then
            row.button:SetText("Grab settings")
            row.button:Enable()
        else
            row.button:SetText("Settings")
            if m.state == "running" and (m.options or m.settings) then row.button:Enable() else row.button:Disable() end
        end
    end
    if Esky:AnyPending() then
        hub.footer:SetText(GOLD .. "You've repacked the esky. /reload to make it so.|r")
    else
        hub.footer:SetText(GREY .. "Ticks take effect after a /reload (the game can't unload code).|r")
    end
    hub.minimap:SetChecked(not EskyDB.minimap.hide)

    -- Up top: a newer Esky, or old standalones, beat the usual welcome line.
    local newer = Esky:NewerEsky()
    local stale = #Esky:StaleStandalones()
    if newer then
        hub.sub:SetText(RED .. "A newer Esky (" .. newer .. ") is out. You've got " .. Esky.version ..
            ". Grab the latest, then /reload.|r")
    elseif stale > 0 then
        hub.sub:SetText(RED .. (stale == 1 and "1 standalone addon is" or stale .. " standalone addons are") ..
            " older than Esky's copy and running instead of it. See the red rows.|r")
    else
        hub.sub:SetText("All of Myst's addons, packed on ice. Tick the ones you want along for the ride.")
    end
end
Esky.OnStateChanged = RefreshHub

local function BuildHub()
    local f = CreateFrame("Frame", "EskyHub", UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(620, 104 + ROW_H * #Esky.order)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        EskyDB.hubPos = { point, relPoint, x, y }
    end)
    f:SetScript("OnHide", function()
        if optFrame then for _, o in pairs(optFrame) do o:Hide() end end
    end)
    f:Hide()
    tinsert(UISpecialFrames, "EskyHub")
    local pos = EskyDB.hubPos
    if pos then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else f:SetPoint("CENTER") end

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOP", 0, -5)
    title:SetText("Esky " .. GREY .. Esky.version .. "|r")

    local sub = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    sub:SetPoint("TOPLEFT", 16, -32)
    sub:SetPoint("RIGHT", f, "RIGHT", -16, 0)
    sub:SetJustifyH("LEFT")
    sub:SetWordWrap(false)
    sub:SetText("All of Myst's addons, packed on ice. Tick the ones you want along for the ride.")
    f.sub = sub

    for i, key in ipairs(Esky.order) do
        local m = Esky.modules[key]
        local row = CreateFrame("Frame", nil, f)
        row:SetSize(588, ROW_H - 2)
        row:SetPoint("TOPLEFT", 14, -52 - (i - 1) * ROW_H)
        row.key = key

        local bg = row:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        row.shade = i % 2 == 0 and 0.03 or 0.06
        bg:SetColorTexture(1, 1, 1, row.shade)
        row.bg = bg

        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(32, 32)
        row.icon:SetPoint("LEFT", 6, 0)
        row.icon:SetTexture(m.icon or ICON)

        row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
        row.check:SetSize(26, 26)
        row.check:SetPoint("LEFT", 42, 0)
        if row.check.Text then row.check.Text:SetText("") end
        if row.check.text then row.check.text:SetText("") end
        row.check:SetScript("OnClick", function(self)
            Esky:SetWanted(key, self:GetChecked())
        end)
        AddTooltip(row.check, m.title, "Tick to pack it, untick to leave it home. Takes a /reload either way.")

        local name = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        name:SetPoint("TOPLEFT", 74, -4)
        name:SetText(m.title .. "  " .. GREY .. "v" .. m.version .. "  " .. m.slash .. "|r")
        row.name = name

        local blurb = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        blurb:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -2)
        blurb:SetWidth(400)
        blurb:SetJustifyH("LEFT")
        blurb:SetText(m.blurb)

        row.status = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        row.status:SetPoint("TOPLEFT", blurb, "BOTTOMLEFT", 0, -2)
        row.status:SetWidth(400)
        row.status:SetJustifyH("LEFT")
        row.status:SetWordWrap(false)

        row.button = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        row.button:SetSize(104, 22)
        row.button:SetPoint("RIGHT", -6, 0)
        row.button:SetScript("OnClick", function()
            if m.state == "standalone" then
                if Esky:Import(key) then
                    Esky.Print("copied " .. m.title .. "'s settings into the esky. Turn the standalone " ..
                        m.title .. " off and /reload, and they come along.")
                else
                    Esky.Print(m.title .. " has no settings to copy yet.")
                end
            else
                OpenModuleSettings(key)
            end
        end)
        row:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(m.title, 1, 1, 1)
            GameTooltip:AddLine(Esky:StatusText(key), nil, nil, nil, true)
            if EskyDB.imported[key] then
                GameTooltip:AddLine(GREY .. "Settings copied from the standalone on " ..
                    date("%d/%m/%Y", EskyDB.imported[key]) .. ".|r", nil, nil, nil, true)
            end
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", GameTooltip_Hide)
        rows[i] = row
    end

    local bottom = -52 - #Esky.order * ROW_H - 6

    f.minimap = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    f.minimap:SetSize(26, 26)
    f.minimap:SetPoint("TOPLEFT", 16, bottom)
    if f.minimap.Text then f.minimap.Text:SetText("") end
    if f.minimap.text then f.minimap.text:SetText("") end
    local mmText = f.minimap:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    mmText:SetPoint("LEFT", f.minimap, "RIGHT", 4, 1)
    mmText:SetText("Minimap button")
    f.minimap:SetHitRectInsets(0, -110, 0, 0)
    f.minimap:SetScript("OnClick", function(self) Esky.SetMinimap(self:GetChecked()) end)

    local reload = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    reload:SetSize(110, 22)
    reload:SetPoint("TOPRIGHT", -20, bottom - 2)
    reload:SetText("Reload UI")
    reload:SetScript("OnClick", function() ReloadUI() end)

    f.footer = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.footer:SetPoint("LEFT", mmText, "RIGHT", 16, 0)
    f.footer:SetPoint("RIGHT", reload, "LEFT", -10, 0)
    f.footer:SetJustifyH("LEFT")

    f:SetScript("OnShow", RefreshHub)
    Esky.hub = f
    return f
end

function Esky:ShowHub(show)
    if not EskyDB then return end
    local hub = self.hub or BuildHub()
    if show == nil then show = not hub:IsShown() end
    if show then hub:Show() RefreshHub() else hub:Hide() end
end

-------------------------------------------------------------------------------
-- Minimap button (LibDataBroker + LibDBIcon)
-------------------------------------------------------------------------------

local LDB = LibStub and LibStub("LibDataBroker-1.1", true)
local DBIcon = LibStub and LibStub("LibDBIcon-1.0", true)

function Esky.SetMinimap(show)
    EskyDB.minimap.hide = not show
    if DBIcon and DBIcon:IsRegistered(ADDON) then
        if show then DBIcon:Show(ADDON) else DBIcon:Hide(ADDON) end
    end
    RefreshHub()
end

local function OnTooltipShow(tt)
    tt:AddLine("Esky " .. GREY .. Esky.version .. "|r", 1, 1, 1)
    local newer = Esky:NewerEsky()
    if newer then tt:AddLine(RED .. "Esky " .. newer .. " is out. Grab the latest, then /reload.|r") end
    for _, key in ipairs(Esky.order) do
        tt:AddDoubleLine(Esky.modules[key].title, ShortStatus(key), 0.9, 0.9, 0.9)
    end
    tt:AddLine(" ")
    tt:AddLine(GOLD .. "Click:|r open the esky")
    tt:AddLine(GOLD .. "Drag:|r move this button")
end

function Esky.InitHub()
    if not (LDB and DBIcon) or DBIcon:IsRegistered(ADDON) then return end
    local obj = LDB:NewDataObject(ADDON, {
        type = "launcher",
        label = "Esky",
        icon = ICON,
        OnClick = function() Esky:ShowHub() end,
        OnTooltipShow = OnTooltipShow,
    })
    if obj then DBIcon:Register(ADDON, obj, EskyDB.minimap) end
end

-- Retail AddOn compartment (the puzzle piece by the minimap)
function Esky_OnCompartmentClick()
    Esky:ShowHub()
end

-------------------------------------------------------------------------------
-- /esky
-------------------------------------------------------------------------------

local function FindModule(word)
    word = word:lower():gsub("[%s_%-]", "")
    for _, key in ipairs(Esky.order) do
        local m = Esky.modules[key]
        if key:lower() == word or m.title:lower():gsub("%s", "") == word or m.slash:sub(2):lower() == word then
            return key
        end
    end
end

SLASH_ESKY1 = "/esky"
SlashCmdList.ESKY = function(msg)
    if not EskyDB then return end
    local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = cmd:lower()
    if cmd == "" then
        Esky:ShowHub()
    elseif cmd == "list" then
        for _, key in ipairs(Esky.order) do
            Esky.Print(Esky.modules[key].title .. ": " .. ShortStatus(key))
        end
    elseif cmd == "on" or cmd == "off" or cmd == "import" then
        local key = FindModule(rest)
        if not key then
            Esky.Print("which one? Try a name like pewmeter, or its slash like pew.")
        elseif cmd == "import" then
            if Esky:Import(key) then
                Esky.Print("copied " .. Esky.modules[key].title .. "'s settings into the esky.")
            else
                Esky.Print("nothing to copy. The standalone " .. Esky.modules[key].title .. " has to be on for this.")
            end
        else
            Esky:SetWanted(key, cmd == "on")
            Esky.Print(Esky.modules[key].title .. " " .. (cmd == "on" and "packed" or "left at home") ..
                ". /reload to make it so.")
        end
    elseif cmd == "version" or cmd == "versions" or cmd == "v" then
        Esky.PrintVersions(rest:lower())
    elseif cmd == "share" then
        Esky.SetSharing(rest:lower())
    elseif cmd == "minimap" then
        Esky.SetMinimap(EskyDB.minimap.hide)
    elseif cmd == "reload" then
        ReloadUI()
    else
        Esky.Print("/esky (the window), /esky list, /esky on|off <module>, /esky import <module>, /esky version, /esky share on|off, /esky minimap, /esky reload")
    end
end
