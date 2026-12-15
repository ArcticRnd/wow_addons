local _, Esky = ... Esky:AddFile("GoblinGrind", function(...) -- Goblin Grind: the advisor window
-- A list of your recipes, either sorted by profit or by cheapest skill-up.
-- Plain frames only (no dropdown or scroll templates that differ between
-- clients), so it behaves the same on retail and WoW Forever.

local ADDON, ns = ...

local GOLD = "|cffffd100"
local ROWS = 16
local ROW_H = 22
local WIDTH = 660

local win
local rows = {}
local data = {}
local offset = 0
local openedByProfession = false
local DEFAULT_DESC, CurrentSort -- defined with the sorting code below

local COLS = {
    -- key, header, width, justify
    { "name",    "Recipe",        170, "LEFT" },
    { "make",    "Can make",       56, "RIGHT" },
    { "cost",    "Mats cost",      86, "RIGHT" },
    { "sells",   "Sells for",      86, "RIGHT" },
    { "profit",  "Profit",         92, "RIGHT" },
    { "chance",  "Skill",          46, "RIGHT" },
    { "perPoint","Per point",      84, "RIGHT" },
}

local function ProfLabel(name)
    local p = ns.GetProfession(name)
    if p and p.maxSkill and p.maxSkill > 0 then
        return string.format("%s %d/%d", name, p.skill or 0, p.maxSkill)
    end
    return name
end

-------------------------------------------------------------------------------
-- Tooltip with the full breakdown
-------------------------------------------------------------------------------

local function SourceText(src)
    if src == "vendor" then return "|cff9999ffvendor|r" end
    if src == "ah" then return "|cff80ff80AH|r" end
    return "|cffff4040no price|r"
end

local function ShowRowTooltip(row)
    local e = row.entry
    if not e then return end
    local r = e.recipe
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetText((ns.DIFF_COLOUR[r.diff] or "") .. r.name .. "|r")
    for _, p in ipairs(e.parts) do
        local name = ns.ItemName(p.itemID) or ("item " .. p.itemID)
        local price = p.unit and ns.Money(p.unit * p.qty) or "|cff808080?|r"
        GameTooltip:AddDoubleLine(string.format("%dx %s (%s)", p.qty, name, SourceText(p.source)), price, 1, 1, 1)
    end
    GameTooltip:AddDoubleLine("Mats total", ns.Money(e.cost) .. (e.missing and " |cffff4040+ ?|r" or ""), 1, 0.82, 0)
    if r.output then
        local yieldText = (r.yield and r.yield ~= 1) and string.format(" (makes %.1f)", r.yield) or ""
        GameTooltip:AddDoubleLine("AH value" .. yieldText .. (ns.db.ahCut and ", after 5% cut" or ""),
            ns.Money(e.ahValue), 1, 0.82, 0)
        GameTooltip:AddDoubleLine("Vendor value", ns.Money(e.vendorValue), 1, 0.82, 0)
        local age = ns.AHAge(r.output)
        if age and age > 2 then
            GameTooltip:AddLine(string.format("AH price is %d days old. Rescan before you get excited.", age), 1, 0.5, 0.3, true)
        end
    else
        GameTooltip:AddLine("Nothing to sell (enchants and the like). Charge for the service, darl.", 0.7, 0.7, 0.7, true)
    end
    if e.profit then GameTooltip:AddDoubleLine("Profit per craft", ns.Money(e.profit, true), 1, 0.82, 0) end
    if e.chance > 0 then
        GameTooltip:AddDoubleLine("Skill-up chance", string.format("~%d%%", e.chance * 100), 1, 0.82, 0)
        if e.perPoint then
            local label = e.perPoint < 0 and "You get paid per point" or "Cost per skill point"
            GameTooltip:AddDoubleLine(label, ns.Money(math.abs(e.perPoint)), 1, 0.82, 0)
        end
    else
        GameTooltip:AddLine("Grey: no skill-ups left in this one.", 0.6, 0.6, 0.6)
    end
    -- What you're carrying
    GameTooltip:AddLine(" ")
    local bankNote = ns.BankKnown() and "" or " (bank not counted yet, open it once)"
    GameTooltip:AddLine("Mats on hand: bags / bank" .. bankNote, 1, 0.82, 0)
    for _, p in ipairs(e.parts) do
        local name = ns.ItemName(p.itemID) or ("item " .. p.itemID)
        -- any accepted choice (e.g. another quality) counts, same as Can make
        local bags, bank = 0, 0
        for _, id in ipairs(p.ids or { p.itemID }) do
            bags, bank = bags + ns.BagCount(id), bank + ns.BankCount(id)
        end
        local colour = (bags + bank >= p.qty) and "|cff40ff40" or "|cffff6060"
        GameTooltip:AddDoubleLine(string.format("%s (need %d)", name, p.qty),
            string.format("%s%d|r / %d", colour, bags, bank), 1, 1, 1, 1, 1, 1)
    end
    if (e.makeTotal or 0) > 0 then
        if e.makeTotal > e.makeBags then
            GameTooltip:AddLine(string.format("You can make %d now, or %d after a bank run.", e.makeBags, e.makeTotal), 0.4, 1, 0.4, true)
        else
            GameTooltip:AddLine(string.format("You can make %d right now.", e.makeBags), 0.4, 1, 0.4)
        end
    else
        GameTooltip:AddLine("Not enough mats for even one. Shopping time.", 1, 0.5, 0.5)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(GOLD .. "Click:|r show it in your profession window")
    GameTooltip:AddLine(GOLD .. "Shift-click:|r link it in chat")
    GameTooltip:AddLine(GOLD .. "Right-click:|r Auctionator shopping list (x1, ctrl for x5, alt for x20)")
    GameTooltip:Show()
end

-------------------------------------------------------------------------------
-- Rows
-------------------------------------------------------------------------------

local function PaintRow(row, e)
    row.entry = e
    if not e then row:Hide() return end
    local r = e.recipe
    row.icon:SetTexture(r.icon or 134400) -- question mark
    row.cells.name:SetText((ns.DIFF_COLOUR[r.diff] or "") .. r.name .. "|r")
    -- green = from your bags, blue +N = more once you raid the bank
    local mb, mt = e.makeBags or 0, e.makeTotal or 0
    if mt <= 0 then
        row.cells.make:SetText("|cff8080800|r")
    elseif mt > mb then
        row.cells.make:SetText(string.format("|cff40ff40%d|r |cff66aaff+%d|r", mb, mt - mb))
    else
        row.cells.make:SetText(string.format("|cff40ff40%d|r", mb))
    end
    row.cells.cost:SetText(ns.Money(e.cost) .. (e.missing and "|cffff4040?|r" or ""))
    row.cells.sells:SetText(r.output and ns.Money(e.saleValue) or "|cff808080n/a|r")
    row.cells.profit:SetText(e.profit and ns.Money(e.profit, true) or "|cff808080-|r")
    row.cells.chance:SetText(e.chance > 0 and string.format("%d%%", e.chance * 100) or "|cff808080grey|r")
    if e.perPoint then
        row.cells.perPoint:SetText(e.perPoint <= 0 and "|cff40ff40free|r" or ns.Money(e.perPoint))
    else
        row.cells.perPoint:SetText("|cff808080-|r")
    end
    row:Show()
end

local function OnRowClick(row, button)
    local e = row.entry
    if not e then return end
    if button == "RightButton" then
        local times = IsControlKeyDown() and 5 or IsAltKeyDown() and 20 or 1
        ns.MakeShoppingList(e, times)
    elseif IsShiftKeyDown() then
        local link = e.recipe.link or (e.recipe.output and ns.ItemLink(e.recipe.output))
        if link then
            if ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
        end
    else
        ns.OpenRecipe(e.recipe)
    end
end

local function CreateRow(parent, i)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(WIDTH - 40, ROW_H)
    row:SetPoint("TOPLEFT", 12, -80 - (i - 1) * ROW_H)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    if i % 2 == 0 then
        local stripe = row:CreateTexture(nil, "BACKGROUND")
        stripe:SetAllPoints()
        stripe:SetColorTexture(1, 1, 1, 0.04)
    end
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 0.82, 0, 0.12)

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(ROW_H - 4, ROW_H - 4)
    icon:SetPoint("LEFT", 2, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon = icon

    row.cells = {}
    local x = ROW_H + 2
    for _, col in ipairs(COLS) do
        local fs = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        fs:SetPoint("LEFT", x, 0)
        fs:SetWidth(col[3] - 6)
        fs:SetJustifyH(col[4])
        fs:SetWordWrap(false)
        row.cells[col[1]] = fs
        x = x + col[3]
    end

    row:SetScript("OnClick", OnRowClick)
    row:SetScript("OnEnter", ShowRowTooltip)
    row:SetScript("OnLeave", GameTooltip_Hide)
    return row
end

-------------------------------------------------------------------------------
-- Window
-------------------------------------------------------------------------------

local function MakeButton(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

local function Tip(frame, title, text)
    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(title, 1, 1, 1)
        if text then GameTooltip:AddLine(text, nil, nil, nil, true) end
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", GameTooltip_Hide)
end

-------------------------------------------------------------------------------
-- Sorting
-------------------------------------------------------------------------------

-- What each column sorts on, and which way it starts when first clicked
local SORT_VALUE = {
    name     = function(e) return e.recipe.name end,
    make     = function(e) return e.makeTotal end,
    cost     = function(e) return not e.missing and e.cost or nil end,
    sells    = function(e) return e.recipe.output and e.saleValue or nil end,
    profit   = function(e) return e.profit end,
    chance   = function(e) return e.chance > 0 and e.chance or nil end,
    perPoint = function(e) return e.perPoint end,
}
DEFAULT_DESC = { make = true, name = false, cost = false, sells = true, profit = true, chance = true, perPoint = false }

-- The mode buttons each have a natural sort; a header click overrides it.
CurrentSort = function()
    if ns.db.sortKey and SORT_VALUE[ns.db.sortKey] then return ns.db.sortKey, ns.db.sortDesc end
    if ns.db.mode == "profit" then return "profit", true end
    return "perPoint", false
end

local function SortRows(list)
    local key, desc = CurrentSort()
    local get = SORT_VALUE[key]
    table.sort(list, function(a, b)
        local va, vb = get(a), get(b)
        if va == nil or vb == nil then
            if va ~= vb then return va ~= nil end -- unknowns always at the bottom
        elseif va ~= vb then
            if desc then return va > vb end
            return va < vb
        end
        return a.recipe.name < b.recipe.name
    end)
end

local function PaintHeaders()
    local key, desc = CurrentSort()
    for k, h in pairs(win.headers) do
        if k == key then
            h.label:SetText("|cffffffff" .. h.title .. (desc and " v" or " ^") .. "|r")
        else
            h.label:SetText(h.title)
        end
    end
end

local function MaxOffset() return math.max(#data - ROWS, 0) end

local function UpdateScroll()
    offset = math.min(math.max(offset, 0), MaxOffset())
    for i = 1, ROWS do PaintRow(rows[i], data[offset + i]) end
    if win.scroll then
        win.scroll.updating = true
        win.scroll:SetMinMaxValues(0, MaxOffset())
        win.scroll:SetValue(offset)
        win.scroll.updating = false
        win.scroll:SetShown(MaxOffset() > 0)
    end
end

local function PositionWindow()
    win:ClearAllPoints()
    local pos = ns.db.winPos
    if pos then
        win:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
        return
    end
    local anchor = (ProfessionsFrame and ProfessionsFrame:IsShown() and ProfessionsFrame)
        or (TradeSkillFrame and TradeSkillFrame:IsShown() and TradeSkillFrame)
    if anchor then
        win:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 4, 0)
    else
        win:SetPoint("CENTER")
    end
end

function ns.ResetWindowPosition()
    if win then PositionWindow() end
end

local function Build()
    local f = CreateFrame("Frame", "GoblinGrindFrame", UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(WIDTH, 80 + ROWS * ROW_H + 50)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        ns.db.winPos = { point, relPoint, x, y }
    end)
    f:Hide()
    tinsert(UISpecialFrames, "GoblinGrindFrame")

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOP", 0, -5)
    title:SetText("Goblin Grind")

    -- Mode buttons
    f.profitBtn = MakeButton(f, "Money makers", 120, function()
        ns.db.mode = "profit"; ns.db.sortKey = nil; offset = 0; ns.RefreshWindow()
    end)
    f.profitBtn:SetPoint("TOPLEFT", 12, -30)
    Tip(f.profitBtn, "Money makers", "Sorted by profit per craft: what it sells for on the AH (after the cut) minus what the mats cost.")
    f.skillBtn = MakeButton(f, "Skill-ups", 90, function()
        ns.db.mode = "skill"; ns.db.sortKey = nil; offset = 0; ns.RefreshWindow()
    end)
    f.skillBtn:SetPoint("LEFT", f.profitBtn, "RIGHT", 4, 0)
    Tip(f.skillBtn, "Cheapest skill-ups", "Sorted by what each skill point costs you on average, after selling the result to a vendor " ..
        "(or the AH, if you tick that in settings). Anything that pays you to level shows as free.")

    -- Profession switcher (cycles through what you've opened on this character)
    f.profBtn = MakeButton(f, "No profession yet", 170, function(self, button)
        local list = ns.Professions()
        if #list == 0 then return end
        local idx = 1
        for i, name in ipairs(list) do if name == ns.currentProf then idx = i end end
        idx = (button == "RightButton") and (idx - 2) % #list + 1 or idx % #list + 1
        ns.currentProf = list[idx]
        offset = 0
        ns.RefreshWindow()
    end)
    f.profBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f.profBtn:SetPoint("LEFT", f.skillBtn, "RIGHT", 10, 0)
    Tip(f.profBtn, "Profession", "Click to flip between professions you've opened on this character. " ..
        "Opening a profession window refreshes its recipes.")

    local cfg = MakeButton(f, "Settings", 70, function() ns.ToggleConfig() end)
    cfg:SetPoint("TOPRIGHT", -12, -30)

    local refresh = MakeButton(f, "Refresh", 70, function() ns.Refresh(true) end)

    local ahList = MakeButton(f, "AH list", 70, function() ns.MakePriceCheckList(ns.currentProf) end)
    Tip(ahList, "Price check list", "Makes one Auctionator shopping list with every reagent and product of this " ..
        "profession. Search it at the AH (Auctionator's Shopping tab) and every price I use gets refreshed, " ..
        "no full scan needed. Vendor stuff like thread is left out.")
    refresh:SetPoint("RIGHT", cfg, "LEFT", -4, 0)
    ahList:SetPoint("RIGHT", refresh, "LEFT", -4, 0)
    Tip(refresh, "Refresh", "Re-reads the open profession window (if it's open) and reprices everything " ..
        "from Auctionator's latest scan.")

    -- Column headers
    -- Click a header to sort by it, click again to flip it.
    f.headers = {}
    local x = 12 + ROW_H + 2
    for _, col in ipairs(COLS) do
        local key = col[1]
        local h = CreateFrame("Button", nil, f)
        h:SetPoint("TOPLEFT", x - 2, -58)
        h:SetSize(col[3] - 2, 18)
        local fs = h:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        fs:SetPoint("TOPLEFT", 2, -4)
        fs:SetWidth(col[3] - 6)
        fs:SetJustifyH(col[4])
        h.label, h.title = fs, col[2]
        local hl = h:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 0.82, 0, 0.12)
        h:SetScript("OnClick", function()
            local cur, desc = CurrentSort()
            if cur == key then
                ns.db.sortDesc = not desc
            else
                ns.db.sortDesc = DEFAULT_DESC[key]
            end
            ns.db.sortKey = key
            offset = 0
            ns.RefreshWindow()
        end)
        Tip(h, "Sort by " .. col[2], "Click to sort, click again to flip it. The Money makers / " ..
            "Skill-ups buttons put the sort back to normal.")
        f.headers[key] = h
        x = x + col[3]
    end

    for i = 1, ROWS do rows[i] = CreateRow(f, i) end

    -- Scrollbar: a plain slider, because scroll templates differ between clients
    local s = CreateFrame("Slider", nil, f)
    s:SetOrientation("VERTICAL")
    s:SetSize(12, ROWS * ROW_H)
    s:SetPoint("TOPRIGHT", -10, -80)
    local track = s:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    track:SetColorTexture(0, 0, 0, 0.35)
    s:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
    s:SetValueStep(1)
    s:SetObeyStepOnDrag(true)
    s:SetScript("OnValueChanged", function(self, v)
        if self.updating then return end
        offset = math.floor(v + 0.5)
        UpdateScroll()
    end)
    f.scroll = s

    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, delta)
        offset = offset - delta * (IsShiftKeyDown() and ROWS or 3)
        UpdateScroll()
    end)

    -- Footer
    f.status = f:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    f.status:SetPoint("BOTTOMLEFT", 14, 12)
    f.status:SetPoint("BOTTOMRIGHT", -14, 12)
    f.status:SetJustifyH("LEFT")

    f.empty = f:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    f.empty:SetPoint("TOP", 0, -140)
    f.empty:SetWidth(WIDTH - 80)

    f:SetScript("OnShow", function() ns.RefreshWindow() end)
    f:SetScript("OnHide", function() openedByProfession = false end)
    win = f
    PositionWindow()
    return f
end

function ns.RefreshWindow(profName)
    if profName and (not ns.currentProf or ns.tradeOpen) then ns.currentProf = profName end
    if not win or not win:IsShown() then return end
    if not ns.currentProf or not ns.GetProfession(ns.currentProf) then
        ns.currentProf = ns.Professions()[1]
    end

    local mode = ns.db.mode
    -- The active mode's button stays clickable while a header sort is on, so it can reset it
    local custom = ns.db.sortKey ~= nil
    win.profitBtn:SetEnabled(mode ~= "profit" or custom)
    win.skillBtn:SetEnabled(mode ~= "skill" or custom)
    win.profBtn:SetText(ns.currentProf and ProfLabel(ns.currentProf) or "No profession yet")

    data = ns.currentProf and ns.Analyse(ns.currentProf, mode) or {}
    SortRows(data)
    PaintHeaders()
    UpdateScroll()

    if not ns.currentProf then
        win.empty:SetText("Open one of your profession windows and I'll read the recipes.\n\n" ..
            "Then do a scan at the auction house with Auctionator so I know what things are worth.")
    elseif #data == 0 then
        win.empty:SetText(mode == "profit"
            and "Nothing to show. Either the AH has no prices for your stuff yet, or your filters are being picky."
            or "No skill-ups left. Everything's grey. Go find a trainer, champ.")
    else
        win.empty:SetText("")
    end

    local src = ns.PriceSourceName()
    local p = ns.currentProf and ns.GetProfession(ns.currentProf)
    local when = p and p.scanned and date("%d/%m %H:%M", p.scanned) or "never"
    win.status:SetText(string.format("Prices: %s.   Recipes read: %s.   Can make: green from bags, blue +N with the bank.",
        src and ("|cff80ff80" .. src .. "|r") or "|cffff4040no price addon, vendor prices only|r", when))
end

function ns.ShowWindow(fromProfession)
    if not ns.db then return end
    win = win or Build()
    if fromProfession then
        if win:IsShown() then ns.RefreshWindow() return end
        openedByProfession = true
        if not ns.db.winPos then PositionWindow() end
    end
    win:Show()
end

function ns.HideWindowIfAuto()
    if win and win:IsShown() and openedByProfession then win:Hide() end
end

function ns.ToggleWindow()
    if win and win:IsShown() then win:Hide() else ns.ShowWindow(false) end
end
end)
