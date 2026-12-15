local _, Esky = ... Esky:AddFile("GoblinGrind", function(...) -- Goblin Grind: Core
-- Reads your professions, prices every recipe with Auctionator's price database
-- and tells you (a) what makes money and (b) the cheapest way to skill up.
--
-- How it gets its numbers:
--  * Recipes: the game only lets addons read a profession while its window is
--    open, so we scan when you open it and cache the result per character.
--    Modern clients (retail and WoW Forever's Professions window) use
--    C_TradeSkillUI. Older classic clients fall back to GetTradeSkillInfo.
--  * Auction prices: Auctionator.API.v1 (the public API, so no poking at its
--    internals). TradeSkillMaster's TSM_API is used if Auctionator is missing.
--  * Vendor prices for things like thread and vials: learnt every time you
--    open a merchant, plus Auctionator's own vendor memory, plus a tiny seed
--    list. Vendor is used when it's cheaper than the AH.
--  * Skill-up chance: from the recipe colour. Orange 100%, yellow ~75%,
--    green ~25%, grey nothing. The game doesn't give addons exact thresholds,
--    so yellow and green are averages. Close enough for picking a recipe.
--  * Never touches the combat log, never buys or posts anything, never
--    clicks Craft for you. All of that stays a human's job.

local ADDON, ns = ...

local GOLD = "|cffffd100"
ns.GOLD = GOLD
ns.PREFIX = GOLD .. "Goblin Grind:|r "
ns.CALLER = "Goblin Grind"

local function Print(msg) print(ns.PREFIX .. msg) end
ns.Print = Print

local db, cdb

local function Dbg(msg)
    if db and db.debug then print("|cff9d9d9d[Goblin Grind debug]|r " .. tostring(msg)) end
end
ns.Dbg = Dbg

-------------------------------------------------------------------------------
-- Saved settings
-------------------------------------------------------------------------------

ns.DEFAULTS = {
    autoOpen       = true,   -- pop the advisor beside the profession window
    ahCut          = true,   -- take the 5% auction house cut off sale prices
    skillUseAH     = false,  -- skill-up maths credits AH value of what you make (else vendor value)
    hideMissing    = false,  -- hide recipes with reagents we can't price
    hideLosers     = false,  -- profit tab: hide recipes that lose money
    craftableOnly  = false,  -- only recipes you have the mats for right now
    useTSM         = true,   -- fall back to TSM prices if Auctionator isn't there
    showMinimap    = true,
    winPos         = nil,    -- { point, relPoint, x, y }
    configPos      = nil,
    mode           = "profit", -- or "skill"
    chanceYellow   = 75,
    chanceGreen    = 25,
    vendor         = {},     -- [itemID] = copper per unit, learnt at merchants
    debug          = false,
}

-- A few vendor reagents everyone needs, so the numbers work before you've
-- visited a merchant. Real merchant prices overwrite these.
ns.SEED_VENDOR = {
    [2320]  = 10,    -- Coarse Thread
    [2321]  = 100,   -- Fine Thread
    [4291]  = 500,   -- Silken Thread
    [8343]  = 2000,  -- Heavy Silken Thread
    [14341] = 5000,  -- Rune Thread
}

local function ApplyDefaults(target, defaults)
    for k, v in pairs(defaults) do
        if target[k] == nil and v ~= nil then
            target[k] = (type(v) == "table") and CopyTable(v) or v
        end
    end
end

-------------------------------------------------------------------------------
-- Small helpers
-------------------------------------------------------------------------------

local function ItemIDFromLink(link)
    if type(link) ~= "string" then return end
    local id = link:match("item:(%d+)")
    return id and tonumber(id)
end
ns.ItemIDFromLink = ItemIDFromLink

local function GetItemInfoCompat(item)
    if C_Item and C_Item.GetItemInfo then
        return C_Item.GetItemInfo(item)
    elseif GetItemInfo then
        return GetItemInfo(item)
    end
end

function ns.ItemName(itemID)
    local name = GetItemInfoCompat(itemID)
    if not name then
        ns.waitingItems = true
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, itemID) end
    end
    return name
end

function ns.ItemLink(itemID)
    local _, link = GetItemInfoCompat(itemID)
    return link
end

-- Items the game hasn't loaded yet answer GetItemInfo with nil. Ask for them,
-- and GET_ITEM_INFO_RECEIVED triggers a refresh once they turn up.
local function RequestItem(itemID)
    ns.waitingItems = true
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, itemID) end
end

local function VendorSellPrice(itemID)
    local name, _, _, _, _, _, _, _, _, _, sell = GetItemInfoCompat(itemID)
    if not name then RequestItem(itemID) return end
    if type(sell) == "number" and sell > 0 then return sell end
end
ns.VendorSellPrice = VendorSellPrice

-- Compact coloured money: 12g 34s, 5s 20c, 80c
function ns.Money(copper, signed)
    if copper == nil then return "|cff808080?|r" end
    local neg = copper < 0
    local c = math.floor(math.abs(copper) + 0.5)
    local g, s = math.floor(c / 10000), math.floor((c % 10000) / 100)
    c = c % 100
    local text
    if g > 0 then
        text = string.format("|cffffd700%dg|r |cffc7c7cf%ds|r", g, s)
    elseif s > 0 then
        text = string.format("|cffc7c7cf%ds|r |cffeda55f%dc|r", s, c)
    else
        text = string.format("|cffeda55f%dc|r", c)
    end
    if neg then return "|cffff4040-|r" .. text end
    if signed and copper > 0 then return "|cff40ff40+|r" .. text end
    return text
end

-------------------------------------------------------------------------------
-- Prices
-------------------------------------------------------------------------------

local function AuctionatorAPI()
    return Auctionator and Auctionator.API and Auctionator.API.v1
end

function ns.PriceSourceName()
    if AuctionatorAPI() and AuctionatorAPI().GetAuctionPriceByItemID then return "Auctionator" end
    if db and db.useTSM and TSM_API and TSM_API.GetCustomPriceValue then return "TradeSkillMaster" end
end

-- Auction price per unit (copper), or nil if nobody knows.
function ns.AHPrice(itemID)
    if not itemID then return end
    local api = AuctionatorAPI()
    if api and api.GetAuctionPriceByItemID then
        local ok, p = pcall(api.GetAuctionPriceByItemID, ns.CALLER, itemID)
        if ok and type(p) == "number" and p > 0 then return p, "ah" end
    end
    if db.useTSM and TSM_API and TSM_API.GetCustomPriceValue then
        local ok, p = pcall(TSM_API.GetCustomPriceValue, "dbminbuyout", "i:" .. itemID)
        if ok and type(p) == "number" and p > 0 then return p, "tsm" end
    end
end

-- How old (days) Auctionator's price for this item is, if it says.
function ns.AHAge(itemID)
    local api = AuctionatorAPI()
    if api and api.GetAuctionAgeByItemID then
        local ok, age = pcall(api.GetAuctionAgeByItemID, ns.CALLER, itemID)
        if ok and type(age) == "number" then return age end
    end
end

-- Price to BUY one from a vendor, if it's sold by one we know about.
function ns.VendorBuyPrice(itemID)
    local p = db.vendor[itemID]
    if p then return p end
    local api = AuctionatorAPI()
    if api and api.GetVendorPriceByItemID then
        local ok, v = pcall(api.GetVendorPriceByItemID, ns.CALLER, itemID)
        if ok and type(v) == "number" and v > 0 then return v end
    end
    return ns.SEED_VENDOR[itemID]
end

-- Cheapest way to get one of this reagent: unit price and where from.
function ns.ReagentPrice(itemID)
    local ah = ns.AHPrice(itemID)
    local vendor = ns.VendorBuyPrice(itemID)
    if vendor and (not ah or vendor <= ah) then return vendor, "vendor" end
    if ah then return ah, "ah" end
end

-- What one crafted item is worth: AH price (after the cut) and vendor value.
function ns.OutputValue(itemID)
    if not itemID then return end
    local ah = ns.AHPrice(itemID)
    if ah and db.ahCut then ah = ah * 0.95 end
    return ah, VendorSellPrice(itemID)
end

-------------------------------------------------------------------------------
-- What you're carrying: bags live, bank remembered from your last visit
-------------------------------------------------------------------------------
-- Bags are read live with GetItemCount. The bank can only be read while it's
-- open, so every visit we count it and keep the totals per character.

local function ContainerSlots(bag)
    if C_Container and C_Container.GetContainerNumSlots then
        local ok, n = pcall(C_Container.GetContainerNumSlots, bag)
        return ok and n or 0
    elseif GetContainerNumSlots then
        local ok, n = pcall(GetContainerNumSlots, bag)
        return ok and n or 0
    end
    return 0
end

-- itemID, count for one slot (nil if empty)
local function ContainerItem(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
        if ok and type(info) == "table" and info.itemID then return info.itemID, info.stackCount or 1 end
        return
    end
    if GetContainerItemInfo then
        local ok, _, count, _, _, _, _, link, _, _, id = pcall(GetContainerItemInfo, bag, slot)
        if ok then
            id = id or ItemIDFromLink(link)
            if id then return id, count or 1 end
        end
    end
end

-- Every bank container this client has: the main bank, classic bank bags,
-- retail character bank tabs and the old reagent bank. Never warband tabs:
-- those belong to the account, and their mats aren't this character's.
local function BankBags()
    local bags, seen = {}, {}
    local function add(b) if b and not seen[b] then seen[b] = true; bags[#bags + 1] = b end end
    local BI = Enum and Enum.BagIndex
    add((BI and BI.Bank) or BANK_CONTAINER or -1)
    if BI and BI.Reagentbank then add(BI.Reagentbank) end
    if BI then
        for i = 1, 6 do add(BI["CharacterBankTab_" .. i]) end
    end
    if NUM_BAG_SLOTS and NUM_BANKBAGSLOTS then
        for b = NUM_BAG_SLOTS + 1, NUM_BAG_SLOTS + NUM_BANKBAGSLOTS do add(b) end
    end
    return bags
end

local function ScanBank()
    if not ns.bankOpen then return end
    local counts, slots = {}, 0
    for _, bag in ipairs(BankBags()) do
        local n = ContainerSlots(bag)
        slots = slots + n
        for slot = 1, n do
            local id, count = ContainerItem(bag, slot)
            if id then counts[id] = (counts[id] or 0) + count end
        end
    end
    if slots == 0 then return end -- not readable (yet); keep what we had
    cdb.bank = counts
    cdb.bankScanned = time()
    Dbg("bank counted: " .. slots .. " slots")
    if ns.RefreshWindow then ns.RefreshWindow() end
end

local bankScanQueued = false
local function QueueBankScan()
    if bankScanQueued then return end
    bankScanQueued = true
    C_Timer.After(0.3, function() bankScanQueued = false; ScanBank() end)
end

function ns.BagCount(itemID)
    local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not fn then return 0 end
    local ok, n = pcall(fn, itemID, false)
    return ok and n or 0
end

function ns.BankCount(itemID)
    return (cdb.bank and cdb.bank[itemID]) or 0
end

function ns.BankKnown() return cdb.bankScanned ~= nil end

-- How many times you can make a recipe from your bags, and from bags + bank.
function ns.MakeCounts(r)
    if not r.reagents or #r.reagents == 0 then return 0, 0 end
    local bags, total = math.huge, math.huge
    for _, reag in ipairs(r.reagents) do
        local inBags, inBank = 0, 0
        for _, id in ipairs(reag.ids) do -- any of the choices will do
            inBags = inBags + ns.BagCount(id)
            inBank = inBank + ns.BankCount(id)
        end
        local need = math.max(reag.qty or 1, 1)
        bags = math.min(bags, math.floor(inBags / need))
        total = math.min(total, math.floor((inBags + inBank) / need))
    end
    return bags, total
end

-------------------------------------------------------------------------------
-- Merchant learning (thread, vials, flux, spices...)
-------------------------------------------------------------------------------

local function LearnMerchant()
    local n = GetMerchantNumItems and GetMerchantNumItems() or 0
    local learnt = 0
    for i = 1, n do
        local itemID = GetMerchantItemID and GetMerchantItemID(i)
        local price, qty, extended
        if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
            local ok, info = pcall(C_MerchantFrame.GetItemInfo, i)
            if ok and type(info) == "table" then
                price, qty, extended = info.price, info.stackCount, info.hasExtendedCost
            end
        end
        if not price and GetMerchantItemInfo then
            local _, _, p, q, _, _, _, ext = GetMerchantItemInfo(i)
            price, qty, extended = p, q, ext
        end
        if itemID and price and price > 0 and not extended then
            db.vendor[itemID] = price / math.max(qty or 1, 1)
            learnt = learnt + 1
        end
    end
    Dbg("learnt " .. learnt .. " vendor prices")
    if learnt > 0 and ns.RefreshWindow then ns.RefreshWindow() end
end

-------------------------------------------------------------------------------
-- Reading your professions
-------------------------------------------------------------------------------

-- 0 optimal/orange, 1 medium/yellow, 2 easy/green, 3 trivial/grey
ns.DIFF = { ORANGE = 0, YELLOW = 1, GREEN = 2, GREY = 3 }
ns.DIFF_COLOUR = {
    [0] = "|cffff8040", [1] = "|cffffff00", [2] = "|cff40c040", [3] = "|cff808080",
}
local LEGACY_DIFF = { optimal = 0, medium = 1, easy = 2, trivial = 3, difficult = 0 }

local function ModernAvailable()
    return C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs and C_TradeSkillUI.GetRecipeInfo
        and C_TradeSkillUI.GetRecipeSchematic and true or false
end

local function CallTrue(fn)
    if type(fn) ~= "function" then return false end
    local ok, v = pcall(fn)
    return ok and v and true or false
end

-- Don't cache someone else's linked profession or the NPC crafting window.
local function LookingAtSomeoneElse()
    if not C_TradeSkillUI then return false end
    return CallTrue(C_TradeSkillUI.IsTradeSkillLinked) or CallTrue(C_TradeSkillUI.IsTradeSkillGuild)
        or CallTrue(C_TradeSkillUI.IsNPCCrafting)
end

local function ModernProfession()
    local info
    -- (named, not a list: ipairs would stop at the first missing function)
    for _, fnName in ipairs({ "GetChildProfessionInfo", "GetBaseProfessionInfo" }) do
        local fn = C_TradeSkillUI[fnName]
        if type(fn) == "function" then
            local ok, i = pcall(fn)
            if ok and type(i) == "table" and i.professionName and i.professionName ~= "" then
                info = i
                if (i.skillLevel or 0) > 0 then break end
            end
        end
    end
    if info then return info.professionName, info.skillLevel or 0, info.maxSkillLevel or 0 end
    if C_TradeSkillUI.GetTradeSkillLine then
        local ok, name, rank, max = pcall(C_TradeSkillUI.GetTradeSkillLine)
        if ok and name then return name, rank or 0, max or 0 end
    end
end

local BASIC = (Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic) or 1

local function ScanModern()
    if LookingAtSomeoneElse() then return end
    if C_TradeSkillUI.IsTradeSkillReady and not CallTrue(C_TradeSkillUI.IsTradeSkillReady) then return end
    local profName, skill, maxSkill = ModernProfession()
    if not profName then return end

    local ok, ids = pcall(C_TradeSkillUI.GetAllRecipeIDs)
    if not ok or type(ids) ~= "table" then return end

    local recipes = {}
    for _, id in ipairs(ids) do
        local iok, info = pcall(C_TradeSkillUI.GetRecipeInfo, id)
        if iok and type(info) == "table" and info.learned and not info.isDummyRecipe
            and not info.isRecraft and not info.isGatheringRecipe and not info.isSalvageRecipe then
            local sok, schem = pcall(C_TradeSkillUI.GetRecipeSchematic, id, false)
            if sok and type(schem) == "table" then
                local reagents = {}
                for _, slot in ipairs(schem.reagentSlotSchematics or {}) do
                    if (slot.reagentType == nil or slot.reagentType == BASIC) and slot.reagents then
                        local choices = {}
                        for _, r in ipairs(slot.reagents) do
                            if r.itemID then choices[#choices + 1] = r.itemID end
                        end
                        if #choices > 0 then
                            reagents[#reagents + 1] = { ids = choices, qty = slot.quantityRequired or 1 }
                        end
                    end
                end
                local qmin = schem.quantityMin or 1
                local qmax = schem.quantityMax or qmin
                recipes[#recipes + 1] = {
                    key = id,
                    recipeID = id,
                    name = info.name or schem.name or ("Recipe " .. id),
                    icon = info.icon,
                    link = info.hyperlink,
                    diff = info.relativeDifficulty or 3,
                    skillUps = math.max(info.numSkillUps or 1, 1),
                    canMake = info.numAvailable or 0,
                    output = schem.outputItemID,
                    yield = (qmin + qmax) / 2,
                    reagents = reagents,
                }
            end
        end
    end
    return profName, skill, maxSkill, recipes
end

local function ScanLegacy()
    if not GetNumTradeSkills or not GetTradeSkillInfo then return end
    local profName, skill, maxSkill = GetTradeSkillLine()
    if not profName or profName == "UNKNOWN" then return end

    local recipes = {}
    for i = 1, GetNumTradeSkills() do
        local name, kind, numAvailable = GetTradeSkillInfo(i)
        if name and kind ~= "header" and kind ~= "subheader" then
            local reagents = {}
            for j = 1, GetTradeSkillNumReagents(i) do
                local _, _, count = GetTradeSkillReagentInfo(i, j)
                local rid = ItemIDFromLink(GetTradeSkillReagentItemLink(i, j))
                if rid then reagents[#reagents + 1] = { ids = { rid }, qty = count or 1 } end
            end
            local qmin, qmax = 1, 1
            if GetTradeSkillNumMade then qmin, qmax = GetTradeSkillNumMade(i) end
            local itemLink = GetTradeSkillItemLink(i)
            recipes[#recipes + 1] = {
                key = name,
                index = i,
                name = name,
                icon = GetTradeSkillIcon and GetTradeSkillIcon(i),
                link = (GetTradeSkillRecipeLink and GetTradeSkillRecipeLink(i)) or itemLink,
                diff = LEGACY_DIFF[kind] or 3,
                skillUps = 1,
                canMake = numAvailable or 0,
                output = ItemIDFromLink(itemLink),
                yield = ((qmin or 1) + (qmax or qmin or 1)) / 2,
                reagents = reagents,
            }
        end
    end
    return profName, skill, maxSkill, recipes
end

local scanQueued = false
function ns.Scan()
    scanQueued = false
    local profName, skill, maxSkill, recipes
    if ModernAvailable() then
        profName, skill, maxSkill, recipes = ScanModern()
    end
    if not profName then
        local ok
        ok, profName, skill, maxSkill, recipes = pcall(ScanLegacy)
        if not ok then Dbg("legacy scan error: " .. tostring(profName)); profName = nil end
    end
    if not profName or not recipes or #recipes == 0 then
        Dbg("scan found nothing (window not ready, or someone else's profession)")
        return
    end
    cdb.professions[profName] = {
        skill = skill, maxSkill = maxSkill, scanned = time(), recipes = recipes,
    }
    ns.currentProf = profName
    Dbg(string.format("scanned %s %d/%d: %d recipes", profName, skill or 0, maxSkill or 0, #recipes))
    if ns.RefreshWindow then ns.RefreshWindow(profName) end
end

-- Profession lists fire several update events in a row. Scan once they settle.
local function QueueScan()
    if scanQueued then return end
    scanQueued = true
    if C_Timer and C_Timer.After then
        C_Timer.After(0.4, ns.Scan)
    else
        ns.Scan()
    end
end
ns.QueueScan = QueueScan

-------------------------------------------------------------------------------
-- The maths
-------------------------------------------------------------------------------

function ns.SkillChance(diff)
    if diff == 0 then return 1 end
    if diff == 1 then return (db.chanceYellow or 75) / 100 end
    if diff == 2 then return (db.chanceGreen or 25) / 100 end
    return 0
end

-- Works out everything about one recipe with today's prices.
function ns.Evaluate(r)
    local cost, missing = 0, false
    local parts = {}
    for _, reag in ipairs(r.reagents) do
        local best, bestSrc, bestID
        for _, id in ipairs(reag.ids) do
            local p, src = ns.ReagentPrice(id)
            if p and (not best or p < best) then best, bestSrc, bestID = p, src, id end
        end
        bestID = bestID or reag.ids[1]
        parts[#parts + 1] = { itemID = bestID, ids = reag.ids, qty = reag.qty, unit = best, source = bestSrc }
        if best then cost = cost + best * reag.qty else missing = true end
    end

    local ahUnit, vendorUnit = ns.OutputValue(r.output)
    local yield = r.yield or 1
    local ahValue = ahUnit and ahUnit * yield
    local vendorValue = vendorUnit and vendorUnit * yield
    -- Best you could realistically get for it: AH if anyone's selling, else the vendor.
    local saleValue = ahValue
    if vendorValue and (not saleValue or vendorValue > saleValue) then saleValue = vendorValue end

    local profit
    if saleValue and not missing then profit = saleValue - cost end

    -- Skill-up: what each skill point costs you on average.
    local chance = ns.SkillChance(r.diff)
    local points = chance * (r.skillUps or 1)
    local credit = (db.skillUseAH and saleValue) or vendorValue or 0
    local net = cost - credit
    local perPoint
    if points > 0 and not missing then perPoint = net / points end

    local makeBags, makeTotal = ns.MakeCounts(r)

    return {
        recipe = r, cost = cost, missing = missing, parts = parts,
        makeBags = makeBags, makeTotal = makeTotal,
        ahValue = ahValue, vendorValue = vendorValue, saleValue = saleValue,
        profit = profit, chance = chance, perPoint = perPoint,
        margin = (profit and cost > 0) and (profit / cost) or nil,
    }
end

-- Every recipe of a profession, filtered and sorted for the chosen mode.
function ns.Analyse(profName, mode)
    local prof = cdb.professions[profName]
    if not prof then return {} end
    mode = mode or db.mode
    local rows = {}
    for _, r in ipairs(prof.recipes) do
        local e = ns.Evaluate(r)
        local keep = true
        if db.hideMissing and e.missing then keep = false end
        if db.craftableOnly and (e.makeTotal or 0) <= 0 then keep = false end
        if mode == "profit" then
            if not r.output then keep = false end -- enchants etc: nothing to sell
            if db.hideLosers and (not e.profit or e.profit <= 0) then keep = false end
        else
            if e.chance <= 0 then keep = false end
        end
        if keep then rows[#rows + 1] = e end
    end

    if mode == "profit" then
        table.sort(rows, function(a, b)
            if (a.profit ~= nil) ~= (b.profit ~= nil) then return a.profit ~= nil end
            if a.profit and b.profit and a.profit ~= b.profit then return a.profit > b.profit end
            return a.recipe.name < b.recipe.name
        end)
    else
        table.sort(rows, function(a, b)
            if (a.perPoint ~= nil) ~= (b.perPoint ~= nil) then return a.perPoint ~= nil end
            if a.perPoint and b.perPoint and a.perPoint ~= b.perPoint then return a.perPoint < b.perPoint end
            if a.recipe.diff ~= b.recipe.diff then return a.recipe.diff < b.recipe.diff end
            return a.recipe.name < b.recipe.name
        end)
    end
    return rows
end

function ns.Professions()
    local list = {}
    for name in pairs(cdb.professions) do list[#list + 1] = name end
    table.sort(list)
    return list
end

function ns.GetProfession(name) return cdb.professions[name] end

-------------------------------------------------------------------------------
-- Actions from the list
-------------------------------------------------------------------------------

-- Jump the profession window to a recipe (if it's open).
function ns.OpenRecipe(r)
    if r.recipeID and C_TradeSkillUI and C_TradeSkillUI.OpenRecipe then
        pcall(C_TradeSkillUI.OpenRecipe, r.recipeID)
        return
    end
    if r.index and TradeSkillFrame and TradeSkillFrame:IsShown() and TradeSkillFrame_SetSelection then
        pcall(TradeSkillFrame_SetSelection, r.index)
        if TradeSkillFrame_Update then pcall(TradeSkillFrame_Update) end
    end
end

-- Exact-match Auctionator search term for an item name.
local function SearchTerm(api, name, qty)
    if api.ConvertToSearchString then
        local ok, s = pcall(api.ConvertToSearchString, ns.CALLER,
            { searchString = name, isExact = true, quantity = qty })
        if ok and type(s) == "string" then return s end
    end
    return name
end

-- "Refresh my profession": one Auctionator shopping list holding every
-- reagent and every product of a profession. Searching it at the AH reprices
-- exactly what Goblin Grind cares about, without waiting on a full scan.
-- Vendor-only reagents (thread, vials) are left out: nobody sells those on the AH.
function ns.MakePriceCheckList(profName)
    local api = AuctionatorAPI()
    if not (api and api.CreateShoppingList) then
        Print("price check lists need Auctionator. Install it and come back, champ.")
        return
    end
    profName = profName or ns.currentProf or ns.Professions()[1]
    local prof = profName and cdb.professions[profName]
    if not prof then
        Print("open a profession window first so I know what's in it.")
        return
    end

    local seen, ids = {}, {}
    local function add(id)
        if id and not seen[id] then seen[id] = true; ids[#ids + 1] = id end
    end
    for _, r in ipairs(prof.recipes) do
        add(r.output)
        for _, reag in ipairs(r.reagents) do
            for _, id in ipairs(reag.ids) do
                if not db.vendor[id] and not ns.SEED_VENDOR[id] then add(id) end
            end
        end
    end

    local terms, names, missing = {}, {}, 0
    for _, id in ipairs(ids) do
        local name = ns.ItemName(id)
        if name and not names[name] then
            names[name] = true
            terms[#terms + 1] = SearchTerm(api, name)
        elseif not name then
            missing = missing + 1
        end
    end
    if #terms == 0 then
        Print("couldn't name any items yet. The game's still loading them, try again in a few seconds.")
        return
    end
    table.sort(terms)

    local listName = "Goblin Grind: " .. profName
    local ok, err = pcall(api.CreateShoppingList, ns.CALLER, listName, terms)
    if not ok then
        Print("Auctionator said no: " .. tostring(err))
        return
    end
    Print(string.format("made the Auctionator list %s\"%s\"|r with %d items. At the AH, open Auctionator's " ..
        "Shopping tab and search that list to refresh every price I use.", GOLD, listName, #terms))
    if missing > 0 then
        print(string.format("  (%d items weren't loaded yet and got left out. Run it again in a few seconds to catch them.)", missing))
    end
end

-- Auctionator shopping list with every AH-bought reagent for `times` crafts.
function ns.MakeShoppingList(e, times)
    local api = AuctionatorAPI()
    if not (api and api.CreateShoppingList) then
        Print("Shopping lists need Auctionator. TSM users, you know where your own buttons are.")
        return
    end
    times = times or 1
    local terms = {}
    for _, p in ipairs(e.parts) do
        if p.source ~= "vendor" then
            local name = ns.ItemName(p.itemID)
            if name then terms[#terms + 1] = SearchTerm(api, name, p.qty * times) end
        end
    end
    if #terms == 0 then
        Print("Nothing to buy on the AH for that one. Off to a vendor with you.")
        return
    end
    local listName = "Goblin Grind: " .. e.recipe.name
    local ok, err = pcall(api.CreateShoppingList, ns.CALLER, listName, terms)
    if ok then
        Print(string.format("Made the Auctionator shopping list %s\"%s\"|r (%d items, for %d crafts). Search it at the AH.",
            GOLD, listName, #terms, times))
    else
        Print("Auctionator said no: " .. tostring(err))
    end
end

-------------------------------------------------------------------------------
-- Refreshing
-------------------------------------------------------------------------------

-- Rescan the profession (if its window is open) and reprice everything.
-- manual = the Refresh button or /grind refresh, so say something.
function ns.Refresh(manual)
    if ns.tradeOpen then ns.Scan() end
    if ns.RefreshWindow then ns.RefreshWindow() end
    if manual then
        local src = ns.PriceSourceName()
        Print(ns.tradeOpen and "re-read your recipes and repriced the lot." or
            ("repriced the lot" .. (src and (" from " .. src) or "") ..
             ". Open the profession window if you've learnt new recipes."))
    end
end

-- Lots of item info arrives in a burst, so refresh once it goes quiet.
local itemRefreshQueued = false
local function QueueItemRefresh()
    if itemRefreshQueued or not ns.waitingItems then return end
    itemRefreshQueued = true
    C_Timer.After(0.5, function()
        itemRefreshQueued = false
        ns.waitingItems = false
        if ns.RefreshWindow then ns.RefreshWindow() end
    end)
end

-- Bags change in bursts (looting, crafting a stack), so redraw once it settles.
local bagRefreshQueued = false
local function QueueBagRefresh()
    if bagRefreshQueued then return end
    bagRefreshQueued = true
    C_Timer.After(0.5, function()
        bagRefreshQueued = false
        if ns.RefreshWindow then ns.RefreshWindow() end
    end)
end

-- On login, Auctionator and the item cache are still waking up, so refresh a
-- few times as they settle, then once more after Auctionator's DB loads.
local function RefreshAfterLoad()
    for _, delay in ipairs({ 2, 6, 15 }) do
        C_Timer.After(delay, function() ns.Refresh(false) end)
    end
end

-------------------------------------------------------------------------------
-- Events
-------------------------------------------------------------------------------

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        GoblinGrindDB = GoblinGrindDB or {}
        GoblinGrindCharDB = GoblinGrindCharDB or {}
        db, cdb = GoblinGrindDB, GoblinGrindCharDB
        ApplyDefaults(db, ns.DEFAULTS)
        cdb.professions = cdb.professions or {}
        cdb.bank = cdb.bank or {}
        ns.db, ns.cdb = db, cdb
    elseif event == "PLAYER_LOGIN" then
        for _, ev in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE", "TRADE_SKILL_LIST_UPDATE",
                              "TRADE_SKILL_UPDATE", "SKILL_LINES_CHANGED", "MERCHANT_SHOW",
                              "BAG_UPDATE_DELAYED", "GET_ITEM_INFO_RECEIVED", "BANKFRAME_OPENED",
                              "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED", "PLAYERREAGENTBANKSLOTS_CHANGED",
                              "PLAYERBANKBAGSLOTS_CHANGED" }) do
            pcall(self.RegisterEvent, self, ev)
        end
        local api = AuctionatorAPI()
        if api and api.RegisterForDBUpdate then
            pcall(api.RegisterForDBUpdate, ns.CALLER, function()
                if ns.RefreshWindow then ns.RefreshWindow() end
            end)
        end
        if ns.InitMinimapButton then ns.InitMinimapButton() end
        -- Warm the item cache for every cached recipe so values aren't "?" on first look
        for _, prof in pairs(cdb.professions) do
            for _, r in ipairs(prof.recipes) do
                if r.output then ns.ItemName(r.output) end
                for _, reag in ipairs(r.reagents) do ns.ItemName(reag.ids[1]) end
            end
        end
        RefreshAfterLoad()
        if not ns.PriceSourceName() then
            Print("no price addon found. Install |cffffffffAuctionator|r and do a scan at the AH, " ..
                  "or I'm just guessing with vendor prices like a peasant.")
        end
    elseif event == "TRADE_SKILL_SHOW" then
        ns.tradeOpen = true
        QueueScan()
        if db.autoOpen and ns.ShowWindow then
            -- wait a beat so the profession window is on screen to sit beside
            if C_Timer and C_Timer.After then
                C_Timer.After(0.1, function() if ns.tradeOpen then ns.ShowWindow(true) end end)
            else
                ns.ShowWindow(true)
            end
        end
    elseif event == "TRADE_SKILL_CLOSE" then
        ns.tradeOpen = false
        if db.autoOpen and ns.HideWindowIfAuto then ns.HideWindowIfAuto() end
    elseif event == "TRADE_SKILL_LIST_UPDATE" or event == "TRADE_SKILL_UPDATE" or event == "SKILL_LINES_CHANGED" then
        if ns.tradeOpen then QueueScan() end
    elseif event == "BAG_UPDATE_DELAYED" then
        -- mats moved: recount what you can make, and the bank if it's open
        if ns.bankOpen then QueueBankScan() end
        QueueBagRefresh()
    elseif event == "BANKFRAME_OPENED" then
        ns.bankOpen = true
        QueueBankScan()
    elseif event == "BANKFRAME_CLOSED" then
        -- count once more right now, while it's still readable, so a quick
        -- grab-and-close isn't lost to the delayed scan
        ScanBank()
        ns.bankOpen = false
    elseif event == "PLAYERBANKSLOTS_CHANGED" or event == "PLAYERREAGENTBANKSLOTS_CHANGED"
        or event == "PLAYERBANKBAGSLOTS_CHANGED" then
        QueueBankScan()
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        QueueItemRefresh()
    elseif event == "MERCHANT_SHOW" then
        LearnMerchant()
    end
end)

-------------------------------------------------------------------------------
-- Slash commands
-------------------------------------------------------------------------------

local function Status()
    Print("status")
    print("  Price source: " .. (ns.PriceSourceName() or "|cffff4040none|r (install Auctionator)"))
    print("  Recipe API: " .. (ModernAvailable() and "C_TradeSkillUI" or "classic GetTradeSkillInfo"))
    local n = 0
    for _ in pairs(db.vendor) do n = n + 1 end
    print("  Vendor prices learnt: " .. n)
    if cdb.bankScanned then
        local kinds = 0
        for _ in pairs(cdb.bank) do kinds = kinds + 1 end
        print(string.format("  Bank: %d kinds of item, counted %s", kinds, date("%d/%m %H:%M", cdb.bankScanned)))
    else
        print("  Bank: not counted yet. Open your bank once.")
    end
    local profs = ns.Professions()
    if #profs == 0 then
        print("  No professions cached yet. Open your profession window once.")
    end
    for _, name in ipairs(profs) do
        local p = cdb.professions[name]
        print(string.format("  %s %d/%d, %d recipes, scanned %s", name, p.skill or 0, p.maxSkill or 0,
            #p.recipes, date("%d/%m %H:%M", p.scanned or 0)))
    end
end

local function Top(mode)
    local prof = ns.currentProf or ns.Professions()[1]
    if not prof then Print("open a profession window first, I'm good but I'm not psychic.") return end
    local rows = ns.Analyse(prof, mode)
    Print(string.format("top %s for %s:", mode == "profit" and "earners" or "skill-ups", prof))
    for i = 1, math.min(5, #rows) do
        local e = rows[i]
        if mode == "profit" then
            print(string.format("  %d. %s  cost %s, sells %s, profit %s", i, e.recipe.name,
                ns.Money(e.cost), ns.Money(e.saleValue), ns.Money(e.profit, true)))
        else
            print(string.format("  %d. %s%s|r  %s per point", i, ns.DIFF_COLOUR[e.recipe.diff] or "",
                e.recipe.name, ns.Money(e.perPoint)))
        end
    end
    if #rows == 0 then print("  Nothing. Either it's all grey or the AH has no prices yet.") end
end

SLASH_GOBLINGRIND1 = "/grind"
SLASH_GOBLINGRIND2 = "/goblin"
SlashCmdList.GOBLINGRIND = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "" or msg == "show" then
        ns.ToggleWindow()
    elseif msg == "config" or msg == "options" or msg == "settings" then
        ns.ToggleConfig()
    elseif msg == "profit" or msg == "skill" then
        Top(msg)
    elseif msg == "scan" or msg == "refresh" then
        ns.Refresh(true)
    elseif msg == "status" then
        Status()
    elseif msg == "forget" then
        wipe(cdb.professions)
        if ns.RefreshWindow then ns.RefreshWindow() end
        Print("forgot every cached recipe on this character. Open your professions to relearn them.")
    elseif msg == "pricelist" or msg == "list" or msg == "pricecheck" then
        ns.MakePriceCheckList()
    elseif msg == "minimap" then
        db.showMinimap = not db.showMinimap
        if ns.UpdateMinimapButton then ns.UpdateMinimapButton() end
    elseif msg == "reset" then
        db.winPos = nil
        if ns.ResetWindowPosition then ns.ResetWindowPosition() end
    elseif msg == "debug" then
        db.debug = not db.debug
        Print("debug " .. (db.debug and "on" or "off"))
    else
        Print("commands:")
        print("  /grind  open or close the advisor")
        print("  /grind profit  top 5 money makers in chat")
        print("  /grind skill  top 5 cheapest skill-ups in chat")
        print("  /grind config  settings")
        print("  /grind refresh  reread the open profession and reprice everything")
        print("  /grind pricelist  Auctionator list of every mat and product, to refresh their prices")
        print("  /grind forget  wipe cached recipes for this character")
        print("  /grind minimap, /grind reset, /grind status, /grind debug")
    end
end
end)
