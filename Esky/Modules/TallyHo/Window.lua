local _, Esky = ... Esky:AddFile("TallyHo", function(...) -- Tally Ho: the window, the floating Target button and the minimap button.
-- Works on retail and WoW Forever (plain templates both clients have).

local ADDON, ns = ...

local GOLD = ns.GOLD
local Say = ns.Say

local win
local rows = {}
local lootRows = {}
local selected      -- mob name whose loot the bottom half shows
local ROWS = 10     -- ns.MAX_LIST

local OPTIONS = {
    { key = "showWorld", label = "X's on the world map" },
    { key = "showMini", label = "X's on the minimap" },
    { key = "showRoute", label = "Show the circuit" },
    { key = "alert", label = "Shout when one's in range",
      tooltip = "A red line mid-screen when a listed mob's nameplate turns up. Turn on enemy nameplates (V) or it can't see them." },
    { key = "sound", label = "...with a noise" },
    { key = "mark", label = "Skull what the key targets",
      tooltip = "Adds /tm 8 to the target key. Heads up: pressing it again on the same mob takes the skull off again, that's how /tm works." },
    { key = "showButton", label = "Floating Target button",
      tooltip = "A clickable button that does what the key does. Shows while hunting. Drag to move (out of combat)." },
    { key = "showMinimap", label = "Minimap button" },
}

-------------------------------------------------------------------------------
-- Widgets
-------------------------------------------------------------------------------

local function Tip(frame, title, text)
    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 1, 1)
        if text then GameTooltip:AddLine(text, nil, nil, nil, true) end
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", GameTooltip_Hide)
end

local function Button(parent, text, width, onClick, tip)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    if tip then Tip(b, text, tip) end
    return b
end

local function Check(parent, label, onClick, tip)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    if cb.Text then cb.Text:SetText("") end
    if cb.text then cb.text:SetText("") end
    cb.label = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    cb.label:SetPoint("LEFT", cb, "RIGHT", 2, 1)
    cb.label:SetText(label or "")
    cb:SetScript("OnClick", onClick)
    if tip then Tip(cb, label, tip) end
    return cb
end

local function Money(c)
    if GetCoinTextureString then return GetCoinTextureString(c) end
    return string.format("%dg %ds %dc", c / 10000, (c / 100) % 100, c % 100)
end

-------------------------------------------------------------------------------
-- Window
-------------------------------------------------------------------------------

local function SpotsHere(name)
    local mapID = ns.PlayerPos()
    local n = 0
    for _, s in ipairs((mapID and ns.db.spots[mapID]) or {}) do
        if not name or s.mob == name then n = n + 1 end
    end
    return n
end

local function Build()
    local f = CreateFrame("Frame", "TallyHoWindow", UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(460, 560)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        ns.db.windowPos = { p, rp, x, y }
    end)
    local pos = ns.db.windowPos
    if pos then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else f:SetPoint("CENTER") end
    tinsert(UISpecialFrames, "TallyHoWindow")

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.title:SetPoint("TOP", 0, -5)
    f.title:SetText("Tally Ho " .. ns.version)

    -- Top row: the four verbs
    f.add = Button(f, "Add target", 100, function() ns.AddTarget() end,
        "Puts your current target on the hunting list.")
    f.add:SetPoint("TOPLEFT", 14, -32)
    f.hunt = Button(f, "Hunt", 100, function() ns.SetHunting(not ns.db.hunting) end,
        "While on, every listed mob you kill leaves a red X where it died and its loot gets counted.")
    f.hunt:SetPoint("LEFT", f.add, "RIGHT", 6, 0)
    f.circuit = Button(f, "Circuit", 100, function() ns.Circuit() end,
        "Works out the shortest lap through the X's on the map you're on and draws it in yellow. The minimap star is your next stop.")
    f.circuit:SetPoint("LEFT", f.hunt, "RIGHT", 6, 0)
    f.clear = Button(f, "Rub out X's", 110, function() ns.ClearSpotsHere() end,
        "Clears the X's and the circuit on the map you're on. Loot tallies stay.")
    f.clear:SetPoint("LEFT", f.circuit, "RIGHT", 6, 0)

    f.status = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.status:SetPoint("TOPLEFT", f.add, "BOTTOMLEFT", 2, -8)
    f.status:SetPoint("RIGHT", f, "RIGHT", -14, 0)
    f.status:SetJustifyH("LEFT")

    -- Header for the list
    local hdr = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hdr:SetPoint("TOPLEFT", f.status, "BOTTOMLEFT", 0, -10)
    hdr:SetText("Hunt     Mob                                          Kills   Looted   X's here")

    -- List rows
    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, f)
        r:SetSize(430, 20)
        r:SetPoint("TOPLEFT", hdr, "BOTTOMLEFT", -4, -2 - (i - 1) * 20)
        r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        r.sel = r:CreateTexture(nil, "BACKGROUND")
        r.sel:SetAllPoints()
        r.sel:SetColorTexture(1, 0.82, 0, 0.12)
        r.on = Check(r, nil, function(self) ns.SetParked(r.name, not self:GetChecked()) end)
        r.on:SetPoint("LEFT", 2, 0)
        Tip(r.on, "Hunt this one", "Untick to park it: no X's, no counting, the target key skips it.")
        r.nameText = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        r.nameText:SetPoint("LEFT", 34, 0)
        r.nameText:SetWidth(200)
        r.nameText:SetJustifyH("LEFT")
        r.kills = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.kills:SetPoint("LEFT", 236, 0)
        r.looted = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.looted:SetPoint("LEFT", 284, 0)
        r.here = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.here:SetPoint("LEFT", 338, 0)
        r.up = CreateFrame("Button", nil, r)
        r.up:SetSize(18, 18)
        r.up:SetPoint("RIGHT", -22, 0)
        r.up:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollUp-Up")
        r.up:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollUp-Down")
        r.up:SetScript("OnClick", function() ns.MoveUp(r.name) end)
        Tip(r.up, "Higher priority", "The target key tries mobs top to bottom.")
        r.del = CreateFrame("Button", nil, r, "UIPanelCloseButton")
        r.del:SetSize(20, 20)
        r.del:SetPoint("RIGHT", 0, 0)
        r.del:SetScript("OnClick", function() ns.RemoveName(r.name) end)
        Tip(r.del, "Take off the list", "Its X's and loot are kept. /tally forget <name> bins them.")
        r:SetScript("OnClick", function()
            selected = r.name
            ns.RefreshWindow()
        end)
        rows[i] = r
    end
    f.empty = f:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    f.empty:SetPoint("TOPLEFT", hdr, "BOTTOMLEFT", 30, -8)
    f.empty:SetText("Nothing on the list. Target a mob and hit Add target.")

    -- Loot section
    f.lootTitle = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.lootTitle:SetPoint("TOPLEFT", hdr, "BOTTOMLEFT", 0, -4 - ROWS * 20 - 8)
    f.lootTitle:SetPoint("RIGHT", f, "RIGHT", -14, 0)
    f.lootTitle:SetJustifyH("LEFT")

    local sf = CreateFrame("ScrollFrame", "TallyHoLootScroll", f, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", f.lootTitle, "BOTTOMLEFT", -2, -4)
    sf:SetPoint("RIGHT", f, "RIGHT", -34, 0)
    sf:SetHeight(110)
    local child = CreateFrame("Frame", nil, sf)
    child:SetSize(400, 10)
    sf:SetScrollChild(child)
    f.lootChild = child

    -- Options
    local last
    for i, opt in ipairs(OPTIONS) do
        local cb = Check(f, opt.label, function(self) ns.SetOption(opt.key, self:GetChecked() and true or false) end, opt.tooltip)
        local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
        cb:SetPoint("TOPLEFT", sf, "BOTTOMLEFT", col * 215, -10 - row * 22)
        cb.key = opt.key
        f["opt" .. i] = cb
        last = cb
    end

    f.keyText = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.keyText:SetPoint("BOTTOMLEFT", 16, 12)
    f.keyText:SetPoint("RIGHT", f, "RIGHT", -14, 0)
    f.keyText:SetJustifyH("LEFT")
    return f
end

local function LootRow(i)
    local r = lootRows[i]
    if r then return r end
    r = CreateFrame("Button", nil, win.lootChild)
    r:SetSize(400, 16)
    r:SetPoint("TOPLEFT", 4, -(i - 1) * 16)
    r.item = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.item:SetPoint("LEFT", 0, 0)
    r.item:SetWidth(230)
    r.item:SetJustifyH("LEFT")
    r.pct = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.pct:SetPoint("LEFT", 236, 0)
    r.qty = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.qty:SetPoint("LEFT", 330, 0)
    r:SetScript("OnEnter", function(self)
        if not self.link then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        pcall(GameTooltip.SetHyperlink, GameTooltip, self.link)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", GameTooltip_Hide)
    r:SetScript("OnClick", function(self)
        if self.link and IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then
            ChatEdit_InsertLink(self.link)
        end
    end)
    lootRows[i] = r
    return r
end

function ns.RefreshWindow()
    if not (win and win:IsShown()) then return end
    local db = ns.db
    win.hunt:SetText(db.hunting and "|cff20ff20Hunting|r" or "Hunt: off")

    local mapID = ns.PlayerPos()
    local route = mapID and db.routes[mapID]
    local status = db.hunting and "|cff20ff20Hunting.|r Kill listed mobs, I'll keep score." or "Hunt is off: nothing gets counted."
    if route then
        status = status .. string.format("  Circuit here: %d stops, %d yards.", #route.stops, route.yards or 0)
    end
    win.status:SetText(status)

    if selected and not ns.IsListed(selected) and not db.mobs[selected] then selected = nil end
    if not selected then selected = db.list[1] end

    for i = 1, ROWS do
        local r, name = rows[i], db.list[i]
        r.name = name
        if name then
            local m = db.mobs[name] or { kills = 0, looted = 0 }
            r.on:SetChecked(not db.off[name])
            r.nameText:SetText(name)
            r.nameText:SetTextColor(db.off[name] and 0.5 or 1, db.off[name] and 0.5 or 1, db.off[name] and 0.5 or 1)
            r.kills:SetText(m.kills)
            r.looted:SetText(m.looted)
            r.here:SetText(SpotsHere(name))
            r.up:SetShown(i > 1)
            r.sel:SetShown(name == selected)
            r:Show()
        else
            r:Hide()
        end
    end
    win.empty:SetShown(#db.list == 0)

    -- Loot table for the selected mob
    local m = selected and db.mobs[selected]
    local n = 0
    if m then
        local coin = (m.money or 0) > 0 and m.looted > 0 and ("  avg coin " .. Money(math.floor(m.money / m.looted))) or ""
        win.lootTitle:SetText(string.format("%s loot: %d looted of %d killed%s", selected, m.looted, m.kills, coin))
        for _, row in ipairs(ns.LootRows(m)) do
            n = n + 1
            local r = LootRow(n)
            r.link = row.link
            r.item:SetText(row.link or row.name)
            r.pct:SetText(string.format("%d/%d  |cffffd100%d%%|r", row.drops, m.looted, row.pct))
            r.qty:SetText("x" .. row.qty)
            r:Show()
        end
        if n == 0 then
            n = 1
            local r = LootRow(1)
            r.link = nil
            r.item:SetText("|cff888888No loot yet. Kill, loot, repeat.|r")
            r.pct:SetText("")
            r.qty:SetText("")
            r:Show()
        end
    else
        win.lootTitle:SetText("Loot: click a mob above")
    end
    for i = n + 1, #lootRows do lootRows[i]:Hide() end
    win.lootChild:SetHeight(math.max(10, n * 16))

    for i = 1, #OPTIONS do
        local cb = win["opt" .. i]
        cb:SetChecked(db[cb.key])
    end

    local key = ns.BindingText()
    win.keyText:SetText(key and ("Target key: " .. GOLD .. key .. "|r  (Key Bindings > AddOns > Tally Ho)")
        or "No target key yet: Key Bindings > AddOns > Tally Ho > Target the next mob on the list")
end

function ns.ToggleWindow(forceShow)
    if not win then win = Build() end
    if win:IsShown() and not forceShow then win:Hide() else win:Show() end
    ns.RefreshWindow()
end

-------------------------------------------------------------------------------
-- Floating Target button: same secure macro as the key, for mouse folk.
-------------------------------------------------------------------------------

local tb = CreateFrame("Button", "TallyHoTargetClickButton", UIParent, "SecureActionButtonTemplate")
tb:SetSize(40, 40)
tb:SetPoint("CENTER", UIParent, "CENTER", 0, -180)
tb:SetMovable(true)
tb:SetClampedToScreen(true)
tb:RegisterForClicks("AnyUp")
tb:RegisterForDrag("LeftButton")
tb:SetAttribute("useOnKeyDown", false)
tb:SetAttribute("type", "macro")
ns.clickButton = tb -- Core's RebuildMacro gives it the same macro as the key
tb.icon = tb:CreateTexture(nil, "ARTWORK")
tb.icon:SetAllPoints()
tb.icon:SetTexture("Interface\\Icons\\Ability_Hunter_SniperShot")
tb:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
tb.glow = tb:CreateTexture(nil, "OVERLAY")
tb.glow:SetPoint("CENTER")
tb.glow:SetSize(66, 66)
tb.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
tb.glow:SetBlendMode("ADD")
tb.glow:SetVertexColor(1, 0.3, 0.2)
tb.glow:Hide()
tb.label = tb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
tb.label:SetPoint("TOP", tb, "BOTTOM", 0, -2)
tb.label:SetText("Tally ho!")
tb:Hide()
tb:SetScript("OnDragStart", function(self)
    if not InCombatLockdown() and IsShiftKeyDown() then self:StartMoving() end
end)
tb:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    if ns.db then ns.db.buttonPos = { p, rp, x, y } end
end)
tb:HookScript("PostClick", function() ns.AfterTargetClick() end)
tb:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Tally Ho: target next", 1, 1, 1)
    GameTooltip:AddLine("Targets the next mob on your hunting list, top of the list first.", nil, nil, nil, true)
    GameTooltip:AddLine("Shift-drag to move.", 0.7, 0.7, 0.7)
    GameTooltip:Show()
end)
tb:SetScript("OnLeave", GameTooltip_Hide)

local placed = false
function ns.UpdateTargetButton()
    if not ns.db or InCombatLockdown() then return end -- PLAYER_REGEN_ENABLED calls us again
    if not placed and ns.db.buttonPos then
        local p = ns.db.buttonPos
        tb:ClearAllPoints()
        tb:SetPoint(p[1], UIParent, p[2], p[3], p[4])
        placed = true
    end
    tb:SetShown(ns.db.showButton and ns.db.hunting and #ns.db.list > 0)
end

-- Glows while there's a listed mob in sight and you're not busy with one.
function ns.ShowInRange(n)
    tb.glow:SetShown(n > 0)
    tb.label:SetText(n > 0 and ("Tally ho! (" .. n .. ")") or "Tally ho!")
end

-------------------------------------------------------------------------------
-- Minimap button (LibDataBroker + LibDBIcon, embedded in Libs/)
-------------------------------------------------------------------------------

local LDB = LibStub and LibStub("LibDataBroker-1.1", true)
local DBIcon = LibStub and LibStub("LibDBIcon-1.0", true)
local ICON_NAME = "TallyHo"

local function OnTooltipShow(tt)
    tt:AddLine("Tally Ho", 1, 1, 1)
    tt:AddLine("Hunting: " .. (ns.db.hunting and "|cff20ff20on|r" or "|cffff2020off|r") ..
        "  (" .. #ns.db.list .. " on the list)")
    tt:AddLine(" ")
    tt:AddLine(GOLD .. "Left click:|r open the window")
    tt:AddLine(GOLD .. "Right click:|r hunting on / off")
    tt:AddLine(GOLD .. "Shift click:|r work out a circuit here")
    tt:AddLine(GOLD .. "Drag:|r move this button")
end

local function OnClick(_, button)
    if button == "RightButton" then
        ns.SetHunting(not ns.db.hunting)
    elseif IsShiftKeyDown() then
        ns.Circuit()
    else
        ns.ToggleWindow()
    end
end

function ns.UpdateMinimapButton()
    if not DBIcon or not ns.db.minimap then return end
    ns.db.minimap.hide = not ns.db.showMinimap
    if ns.db.showMinimap then DBIcon:Show(ICON_NAME) else DBIcon:Hide(ICON_NAME) end
    local b = DBIcon:GetMinimapButton(ICON_NAME)
    if b and b.icon then b.icon:SetDesaturated(not ns.db.hunting) end
end

function ns.InitMinimapButton()
    if not (LDB and DBIcon) or DBIcon:IsRegistered(ICON_NAME) then return end
    local db = ns.db
    if type(db.minimap) ~= "table" then db.minimap = { hide = db.showMinimap == false, minimapPos = 215 } end
    local obj = LDB:NewDataObject(ICON_NAME, {
        type = "launcher",
        label = "Tally Ho",
        icon = ns.ICON,
        OnClick = OnClick,
        OnTooltipShow = OnTooltipShow,
    })
    if not obj then return end
    DBIcon:Register(ICON_NAME, obj, db.minimap)
    ns.UpdateMinimapButton()
end

-- Retail AddOn compartment (the puzzle piece by the minimap)
function TallyHo_OnCompartmentClick(_, button)
    if ns.db then OnClick(nil, button) end
end
end)
