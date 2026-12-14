-- Guild Nigerian Prince Scam Lotto: windows + minimap button
-- Main window (pool, punters, buttons, payouts), settings, history.
-- Plain frames and stock templates that exist on both retail and Forever.

local ADDON, ns = ...

local GOLD = ns.GOLD
local Money = ns.Money

-------------------------------------------------------------------------------
-- Widget helpers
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

local function Button(parent, text, width, onClick, height)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, height or 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

local function Text(parent, template, width)
    local fs = parent:CreateFontString(nil, "ARTWORK", template or "GameFontHighlight")
    fs:SetJustifyH("LEFT")
    if width then fs:SetWidth(width) end
    return fs
end

local function EditBox(parent, width, numeric)
    local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    e:SetSize(width, 20)
    e:SetAutoFocus(false)
    e:SetScript("OnEscapePressed", e.ClearFocus)
    if numeric then e:SetMaxLetters(8) end
    return e
end

local function Checkbox(parent, label, tip, get, set)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    local fs = Text(cb)
    fs:SetPoint("LEFT", cb, "RIGHT", 4, 1)
    fs:SetText(label)
    if cb.Text then cb.Text:SetText("") end
    if cb.text then cb.text:SetText("") end
    cb:SetHitRectInsets(0, -fs:GetStringWidth() - 6, 0, 0)
    cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
    AddTooltip(cb, label, tip)
    cb.Refresh = function(self) self:SetChecked(get()) end
    return cb
end

local function Window(name, title, w, h, posKey)
    local f = CreateFrame("Frame", name, UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(w, h)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        ns.db[posKey] = { point, relPoint, x, y }
    end)
    f:Hide()
    tinsert(UISpecialFrames, name) -- Esc closes it
    local pos = ns.db[posKey]
    if pos then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else f:SetPoint("CENTER") end
    local t = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t:SetPoint("TOP", 0, -5)
    t:SetText(title)
    return f
end

-------------------------------------------------------------------------------
-- Main window
-------------------------------------------------------------------------------

local main, settings, history
local ROW_H = 20
local LIST_W = 370

local function BuildMain()
    local f = Window("GuildNigerianPrinceScamLottoMain", ns.TITLE, 430, 560, "mainPos")

    local stats = Text(f, "GameFontHighlight", 400)
    stats:SetPoint("TOPLEFT", 16, -34)
    stats:SetSpacing(3)
    f.stats = stats

    local announce = Button(f, "Announce", 96, function() ns.Announce() end)
    announce:SetPoint("TOPLEFT", 14, -108)
    AddTooltip(announce, "Announce / promote",
        "Posts the punter count, ticket count, pot and prizes to guild chat, plus how to enter.")
    local draw = Button(f, "Draw!", 96, function() ns.ConfirmDraw() end)
    draw:SetPoint("LEFT", announce, "RIGHT", 4, 0)
    AddTooltip(draw, "Draw the winners",
        "Weighted by tickets. Reveals 3rd, 2nd, then 1st in guild chat a few seconds apart. Then a new round opens.")
    f.drawBtn = draw
    local setBtn = Button(f, "Settings", 96, function() ns.ToggleSettings() end)
    setBtn:SetPoint("LEFT", draw, "RIGHT", 4, 0)
    local histBtn = Button(f, "History", 96, function() ns.ToggleHistory() end)
    histBtn:SetPoint("LEFT", setBtn, "RIGHT", 4, 0)

    -- Punter list
    local head = Text(f, "GameFontNormal")
    head:SetPoint("TOPLEFT", 18, -140)
    head:SetText("Punters                                  Tickets     Odds")

    local scroll = CreateFrame("ScrollFrame", "GuildNigerianPrinceScamLottoScroll", f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 14, -158)
    scroll:SetSize(LIST_W + 8, 206)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(LIST_W, 10)
    scroll:SetScrollChild(content)
    f.content = content
    f.rows = {}

    local empty = Text(content, "GameFontDisable", LIST_W)
    empty:SetPoint("TOPLEFT", 4, -6)
    empty:SetText("No punters yet. Hit Announce and wait for the suckers... sorry, investors.")
    f.empty = empty

    -- Manual add (paid by trade)
    local addLabel = Text(f, "GameFontNormal")
    addLabel:SetPoint("TOPLEFT", 18, -378)
    addLabel:SetText("Paid by trade:")
    local nameBox = EditBox(f, 120)
    nameBox:SetPoint("LEFT", addLabel, "RIGHT", 12, 0)
    local tixBox = EditBox(f, 36, true)
    tixBox:SetPoint("LEFT", nameBox, "RIGHT", 10, 0)
    tixBox:SetText("1")
    local tixLabel = Text(f, "GameFontHighlightSmall")
    tixLabel:SetPoint("LEFT", tixBox, "RIGHT", 4, 0)
    tixLabel:SetText("tickets")
    local function DoAdd()
        local name = nameBox:GetText()
        if (name == "" or not name) and UnitExists("target") and UnitIsPlayer("target") then
            name = UnitName("target")
        end
        ns.ManualAdd(name, tixBox:GetText())
        nameBox:SetText("")
        tixBox:SetText("1")
        nameBox:ClearFocus()
        tixBox:ClearFocus()
    end
    local addBtn = Button(f, "Add", 54, DoAdd)
    addBtn:SetPoint("LEFT", tixLabel, "RIGHT", 8, 0)
    AddTooltip(addBtn, "Add tickets by hand",
        "For people who paid you by trade. Leave the name blank to use your target. Costs them the ticket price each, " ..
        "so take the gold first!")
    nameBox:SetScript("OnEnterPressed", DoAdd)
    tixBox:SetScript("OnEnterPressed", DoAdd)

    -- Last draw / payouts
    local payHead = Text(f, "GameFontNormal", 400)
    payHead:SetPoint("TOPLEFT", 18, -410)
    f.payHead = payHead
    f.payRows = {}
    for place = 1, 3 do
        local row = CreateFrame("Frame", nil, f)
        row:SetSize(400, 24)
        row:SetPoint("TOPLEFT", 16, -428 - (place - 1) * 26)
        row.text = Text(row, "GameFontHighlight", 270)
        row.text:SetPoint("LEFT", 2, 0)
        row.pay = Button(row, "Pay", 60, function() ns.PayWinner(place) end)
        row.pay:SetPoint("RIGHT", -58, 0)
        AddTooltip(row.pay, "Pay this winner",
            "With a mailbox open, fills in the send form (name, subject, gold). You check it and click Send.")
        row.mark = Button(row, "Paid", 52, function()
            local r = ns.LastDraw()
            local w = r and r.winners[place]
            if w then ns.MarkPaid(place, not w.paid) end
        end)
        row.mark:SetPoint("RIGHT", 0, 0)
        AddTooltip(row.mark, "Mark paid / unpaid", "Flip it by hand, for when you paid them some other way.")
        f.payRows[place] = row
    end
    local guildLine = Text(f, "GameFontHighlightSmall", 400)
    guildLine:SetPoint("TOPLEFT", 18, -508)
    f.guildLine = guildLine

    local mailLine = Text(f, "GameFontDisableSmall", 400)
    mailLine:SetPoint("BOTTOMLEFT", 18, 12)
    f.mailLine = mailLine

    f:SetScript("OnShow", function() ns.RefreshUI() end)
    return f
end

local function GetRow(i)
    local rows = main.rows
    if rows[i] then return rows[i] end
    local r = CreateFrame("Frame", nil, main.content)
    r:SetSize(LIST_W, ROW_H)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.name = Text(r, "GameFontHighlight", 200)
    r.name:SetPoint("LEFT", 4, 0)
    r.name:SetWordWrap(false)
    r.tix = Text(r, "GameFontHighlight", 60)
    r.tix:SetPoint("LEFT", 210, 0)
    r.odds = Text(r, "GameFontHighlightSmall", 50)
    r.odds:SetPoint("LEFT", 268, 0)
    r.btnA = Button(r, "x", 22, nil, 18)
    r.btnA:SetPoint("RIGHT", -2, 0)
    r.btnB = Button(r, "Allow", 50, nil, 18)
    r.btnB:SetPoint("RIGHT", r.btnA, "LEFT", -2, 0)
    rows[i] = r
    return r
end

function ns.RefreshUI()
    if not main or not main:IsShown() then
        if ns.UpdateMinimapButton then ns.UpdateMinimapButton() end
        return
    end
    local db = ns.db
    local punters, tickets, pool = ns.Totals()
    local prizes, guild = ns.CurrentSplit()
    local leftover = 100 - db.pct1 - db.pct2 - db.pct3 - db.pctGuild

    main.stats:SetText(string.format(
        "%s%d|r punter%s, %s%d|r ticket%s at %s each. Pot: %s%s|r\n" ..
        "1st %s (%d%%)   2nd %s (%d%%)   3rd %s (%d%%)\n" ..
        "Guild bank %s (%d%%%s%s)\nPosting to: %s",
        GOLD, punters, punters == 1 and "" or "s", GOLD, tickets, tickets == 1 and "" or "s", Money(db.price),
        GOLD, Money(pool),
        Money(prizes[1]), db.pct1, Money(prizes[2]), db.pct2, Money(prizes[3]), db.pct3,
        Money(guild), db.pctGuild, leftover > 0 and (" + " .. leftover .. "% leftover") or "",
        db.round.extraGuild > 0 and (", " .. Money(db.round.extraGuild) .. " odd change") or "",
        db.toGuild and "|cff20ff20guild chat|r" or "|cffff9020just you (test mode)|r"))

    -- Rows: entries, then flagged mail
    local list = ns.EntryList()
    local flags = ns.FlagList()
    local i = 0
    for _, e in ipairs(list) do
        i = i + 1
        local r = GetRow(i)
        r.bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.04 or 0)
        r.name:SetText(e.name)
        r.tix:SetText(e.tickets)
        r.odds:SetText(tickets > 0 and string.format("%.1f%%", e.tickets / tickets * 100) or "")
        r.btnB:Hide()
        r.btnA:SetText("x")
        r.btnA:SetScript("OnClick", function() ns.RemoveEntry(e.name) end)
        AddTooltip(r.btnA, "Remove " .. e.name,
            "Takes them out of this round. Doesn't refund anything: you'd need to mail back " .. Money(e.copper) .. ".")
        r:Show()
    end
    for _, fl in ipairs(flags) do
        i = i + 1
        local r = GetRow(i)
        r.bg:SetColorTexture(1, 0.1, 0.1, 0.12)
        r.name:SetText("|cffff5555" .. fl.name .. "|r (not guild)")
        r.tix:SetText(Money(fl.money))
        r.odds:SetText("")
        r.btnB:Show()
        r.btnB:SetScript("OnClick", function() ns.Allow(fl.name) end)
        AddTooltip(r.btnB, "Allow " .. fl.name, "Counts their lotto mail anyway. The gold gets taken next scan.")
        r.btnA:SetText("x")
        r.btnA:SetScript("OnClick", function() ns.Dismiss(fl.key) end)
        AddTooltip(r.btnA, "Dismiss", "Hides this flag. The mail stays in your inbox for you to return.")
        r:Show()
    end
    for j = i + 1, #main.rows do main.rows[j]:Hide() end
    main.content:SetHeight(math.max(10, i * ROW_H))
    if i == 0 then main.empty:Show() else main.empty:Hide() end

    if ns.IsDrawing() then main.drawBtn:Disable() else main.drawBtn:Enable() end

    -- Last draw
    local r = ns.LastDraw()
    if r then
        main.payHead:SetText(string.format("Last draw: %s, pot %s", date("%d/%m %H:%M", r.drawn), Money(r.pool)))
        for place = 1, 3 do
            local row = main.payRows[place]
            local w = r.winners[place]
            if w then
                row.text:SetText(string.format("%s  %s  %s  %s", ns.PLACES[place], w.name, Money(w.prize),
                    w.paid and "|cff20ff20paid|r" or "|cffff5555unpaid|r"))
                if w.paid or not ns.MailOpen() then row.pay:Disable() else row.pay:Enable() end
                row.mark:SetText(w.paid and "Undo" or "Paid")
                row:Show()
            else
                row:Hide()
            end
        end
        main.guildLine:SetText(string.format("Guild bank cut: %s. Pop it in the guild bank yourself, honest.", Money(r.guild)))
    else
        main.payHead:SetText("Last draw: none yet")
        for place = 1, 3 do main.payRows[place]:Hide() end
        main.guildLine:SetText("")
    end

    if ns.MailOpen() then
        main.mailLine:SetText(db.autoTake and "Mailbox open: taking gold from lotto mail." or
            "Mailbox open (auto take is off in settings).")
    else
        main.mailLine:SetText("Open a mailbox to collect entries and pay winners.")
    end

    if settings and settings:IsShown() then settings.Refresh() end
    if history and history:IsShown() then history.Refresh() end
    if ns.UpdateMinimapButton then ns.UpdateMinimapButton() end
end

function ns.ToggleMain(forceShow)
    if not ns.db then return end
    main = main or BuildMain()
    if forceShow or not main:IsShown() then main:Show() else main:Hide() end
end

-------------------------------------------------------------------------------
-- Settings window
-------------------------------------------------------------------------------

local FIELDS = {
    { key = "price", label = "Gold per ticket", get = function(db) return db.price / 10000 end },
    { key = "pct1", label = "1st place %" },
    { key = "pct2", label = "2nd place %" },
    { key = "pct3", label = "3rd place %" },
    { key = "pctGuild", label = "Guild bank %" },
    { key = "cap", label = "Max tickets each (0 = no cap)" },
    { key = "revealDelay", label = "Seconds between reveals" },
    { key = "keyword", label = "Subject must contain", text = true },
}

local function BuildSettings()
    local f = Window("GuildNigerianPrinceScamLottoSettings", "Lotto settings", 320, 446, "settingsPos")
    local boxes = {}
    local y = -34
    for _, fd in ipairs(FIELDS) do
        local l = Text(f, "GameFontHighlight", 200)
        l:SetPoint("TOPLEFT", 18, y)
        l:SetText(fd.label)
        local e = EditBox(f, fd.text and 90 or 60, not fd.text)
        e:SetPoint("TOPRIGHT", -20, y + 3)
        e:SetScript("OnEnterPressed", function() f.Save() end)
        boxes[fd.key] = e
        y = y - 26
    end

    local note = Text(f, "GameFontDisableSmall", 284)
    note:SetPoint("TOPLEFT", 18, y - 2)
    note:SetText("Prize percentages plus guild % must be 100 or less. Anything left over goes to the guild bank too. " ..
        "A new ticket price only applies to tickets bought after you change it.")
    y = y - 40

    local save = Button(f, "Save", 80, function() f.Save() end)
    save:SetPoint("TOPRIGHT", -18, y)

    local checks = {}
    local function Add(label, tip, key)
        local cb = Checkbox(f, label, tip, function() return ns.db[key] end, function(v) ns.SetOption(key, v) end)
        cb:SetPoint("TOPLEFT", 16, y - 28 - #checks * 26)
        checks[#checks + 1] = cb
    end
    Add("Post to guild chat", "Off = test mode: announcements and draws only print in your own chat.", "toGuild")
    Add("Guildies only", "Lotto mail from outside the guild gets flagged and left in the inbox, not counted.", "guildOnly")
    Add("Take the gold automatically", "When you open a mailbox, take the gold out of lotto mail and hand out tickets.", "autoTake")
    Add("Show minimap button", "/lotto minimap brings it back if you hide it.", "showMinimap")

    function f.Save()
        local db = ns.db
        local v = {}
        for _, fd in ipairs(FIELDS) do v[fd.key] = boxes[fd.key]:GetText() end
        local price = tonumber(v.price)
        if not price or price <= 0 then ns.Say("Gold per ticket needs to be more than 0.") return end
        if not ns.SetPercents(v.pct1, v.pct2, v.pct3, v.pctGuild) then return end
        db.price = math.floor(price * 10000 + 0.5)
        db.cap = math.max(0, math.floor(tonumber(v.cap) or 0))
        db.revealDelay = math.max(1, math.min(30, tonumber(v.revealDelay) or 4))
        local kw = (v.keyword or ""):gsub("^%s+", ""):gsub("%s+$", "")
        if kw ~= "" then db.keyword = kw end
        ns.Say("Settings saved.")
        for _, b in pairs(boxes) do b:ClearFocus() end
        ns.RefreshUI()
        f.Refresh()
    end

    function f.Refresh()
        local db = ns.db
        for _, fd in ipairs(FIELDS) do
            local box = boxes[fd.key]
            if not box:HasFocus() then
                local val = fd.get and fd.get(db) or db[fd.key]
                box:SetText(tostring(val))
                box:SetCursorPosition(0)
            end
        end
        for _, cb in ipairs(checks) do cb:Refresh() end
    end

    f:SetScript("OnShow", f.Refresh)
    return f
end

function ns.ToggleSettings()
    if not ns.db then return end
    settings = settings or BuildSettings()
    if settings:IsShown() then settings:Hide() else settings:Show() end
end

-------------------------------------------------------------------------------
-- History window
-------------------------------------------------------------------------------

local function BuildHistory()
    local f = Window("GuildNigerianPrinceScamLottoHistory", "Lotto history (proof it wasn't rigged)", 480, 380, "historyPos")
    local scroll = CreateFrame("ScrollFrame", "GuildNigerianPrinceScamLottoHistoryScroll", f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 14, -32)
    scroll:SetPoint("BOTTOMRIGHT", -34, 14)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(420, 10)
    scroll:SetScrollChild(content)
    local text = Text(content, "GameFontHighlightSmall", 420)
    text:SetPoint("TOPLEFT", 2, -2)
    text:SetSpacing(2)

    function f.Refresh()
        local parts = {}
        for i = 1, #ns.db.history do parts[#parts + 1] = ns.HistoryText(i) end
        if #parts == 0 then parts[1] = "No draws yet. History starts with your first draw." end
        text:SetText(table.concat(parts, "\n\n"))
        content:SetHeight(text:GetStringHeight() + 8)
    end
    f:SetScript("OnShow", f.Refresh)
    return f
end

function ns.ToggleHistory()
    if not ns.db then return end
    history = history or BuildHistory()
    if history:IsShown() then history:Hide() else history:Show() end
end

-------------------------------------------------------------------------------
-- Minimap button, via LibDataBroker + LibDBIcon (embedded in Libs/)
-------------------------------------------------------------------------------

local LDB = LibStub and LibStub("LibDataBroker-1.1", true)
local DBIcon = LibStub and LibStub("LibDBIcon-1.0", true)
local ICON_NAME = "GuildNigerianPrinceScamLotto"

local function OnTooltipShow(tt)
    local punters, tickets, pool = ns.Totals()
    tt:AddLine(ns.TITLE, 1, 1, 1)
    tt:AddLine(string.format("%d punters, %d tickets, pot %s", punters, tickets, Money(pool)))
    local unpaid = ns.UnpaidCount()
    if unpaid > 0 then tt:AddLine("|cffff5555" .. unpaid .. " winner(s) still unpaid|r") end
    if not ns.db.toGuild then tt:AddLine("|cffff9020Test mode: posts only go to you|r") end
    tt:AddLine(" ")
    tt:AddLine(GOLD .. "Left click:|r open the lotto")
    tt:AddLine(GOLD .. "Right click:|r settings")
    tt:AddLine(GOLD .. "Drag:|r move this button")
end

function ns.UpdateMinimapButton()
    if not DBIcon or not ns.db or not ns.db.minimap then return end
    ns.db.minimap.hide = not ns.db.showMinimap
    if ns.db.showMinimap then DBIcon:Show(ICON_NAME) else DBIcon:Hide(ICON_NAME) end
end

function ns.InitMinimapButton()
    if not (LDB and DBIcon) or DBIcon:IsRegistered(ICON_NAME) then return end
    local db = ns.db
    if type(db.minimap) ~= "table" then
        db.minimap = { hide = db.showMinimap == false, minimapPos = 160 }
    end
    local obj = LDB:NewDataObject(ICON_NAME, {
        type = "launcher",
        label = "Lotto",
        icon = ns.ICON,
        OnClick = function(_, button)
            if button == "RightButton" then ns.ToggleSettings() else ns.ToggleMain() end
        end,
        OnTooltipShow = OnTooltipShow,
    })
    if not obj then return end
    DBIcon:Register(ICON_NAME, obj, db.minimap)
    ns.UpdateMinimapButton()
end

-- Retail AddOn compartment (the puzzle piece button by the minimap)
function GuildNigerianPrinceScamLotto_OnCompartmentClick(_, button)
    if not ns.db then return end
    if button == "RightButton" then ns.ToggleSettings() else ns.ToggleMain() end
end
