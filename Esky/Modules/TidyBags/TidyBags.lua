local _, Esky = ... Esky:AddFile("TidyBags", function(...) -- Tidy Bags (was Bagnon Auto Sort)
-- Sorts your bags (and bank) every time you open them, then lines up junk
-- cheapest stack first and food & drink weakest first.
-- Works with Bagnon or Baganator, on retail (Midnight) and WoW Forever. Each
-- client loads its own .toc.
--
-- It's a companion addon, so a bag addon update can't wipe it. It never edits
-- the bag addon; it presses that addon's own sort for you:
--   Bagnon:    frame:SortItems(), exactly what the broom button calls, so the
--              broom's right-click options (server sort, reverse...) apply.
--   Baganator: the backpack/bank view's CombineStacksAndSort(), exactly what
--              its sort button calls, so your Baganator sort settings apply.
--              If Baganator's own "Auto sort on open" is ticked we leave the
--              sorting to it and only do the junk and food tidy.
--
-- Junk and food order: bag sorts group grey items and food together but don't
-- care which comes first. After any sort (ours or a button click) we wait for it
-- to properly finish, then swap items among the slots their group already sits
-- in, in bag/slot order:
--   junk: cheapest stack (vendor price x stack size) first, so the bin fodder
--         is up front;
--   food & drink: lowest required level first, then item level, then vendor
--         price, so you eat the old stuff before it embarrasses you.
-- Baganator's category view lays items out by its own rules rather than by
-- slot, so there the tidy has nothing visible to do; use the single bag view.

local ADDON = ...

local DEFAULTS = {
    enabled = true,
    inventory = true,  -- your bags
    bank = true,       -- your bank, only when you're actually at the bank
    cooldown = 10,     -- seconds between auto sorts of the same window
    shops = true,      -- skip bag sorts while a vendor / mailbox / AH / trade is open
    chatty = false,    -- print a line every time we sort
    junk = true,       -- after any sort, line junk up cheapest stack first
    food = true,       -- ...and food & drink weakest (lowest level) first
}

-- Windows whose presence means "you're mid-shopping, don't move my stuff".
local SHOP_FRAMES = {
    "MerchantFrame", "MailFrame", "SendMailFrame", "TradeFrame",
    "AuctionFrame", "AuctionHouseFrame", "GuildBankFrame",
}

local db
local warned = false -- said the "something keeps moving things back" line this session
local lastSort = {}  -- [id] = GetTime() of our last auto sort
local DELAY = 0.3    -- give the bag addon a moment to lay out its items first
local atBank = false

local function Say(text)
    print("|cff33ff99Tidy Bags:|r " .. text)
end

local function OnOff(v) return v and "|cff00ff00on|r" or "|cffff5555off|r" end

local function ShopOpen()
    for _, name in ipairs(SHOP_FRAMES) do
        local f = _G[name]
        if f and f.IsShown and f:IsShown() then return true end
    end
    return false
end

local function Label(id) return id == "inventory" and "bags" or id end

-- Junk ordering -------------------------------------------------------------------

local Container = C_Container or {}
local GetItemInfoAny = (C_Item and C_Item.GetItemInfo) or GetItemInfo

local function SlotInfo(bag, slot)
    if Container.GetContainerItemInfo then
        local info = Container.GetContainerItemInfo(bag, slot)
        if info then
            return info.itemID, info.quality, info.stackCount or 1, info.isLocked
        end
        return nil
    end
    -- Old style API: texture, count, locked, quality, readable, lootable, link, filtered, noValue, itemID
    local _, count, locked, quality, _, _, link, _, _, itemID = GetContainerItemInfo(bag, slot)
    if not itemID and link then itemID = tonumber(link:match("item:(%d+)")) end
    if itemID and (quality == nil or quality < 0) then
        quality = select(3, GetItemInfoAny(itemID))
    end
    return itemID, quality, count or 1, locked
end

local function NumSlots(bag)
    if Container.GetContainerNumSlots then return Container.GetContainerNumSlots(bag) or 0 end
    return GetContainerNumSlots and GetContainerNumSlots(bag) or 0
end

local function Pickup(bag, slot)
    if Container.PickupContainerItem then
        Container.PickupContainerItem(bag, slot)
    else
        PickupContainerItem(bag, slot)
    end
end

local POOR = (Enum and Enum.ItemQuality and Enum.ItemQuality.Poor) or 0
local CONSUMABLE = (Enum and Enum.ItemClass and Enum.ItemClass.Consumable) or 0
local FOOD_SUBCLASS = 5 -- Consumable > Food & Drink
local GetItemSpellAny = (C_Item and C_Item.GetItemSpell) or GetItemSpell

-- Food and drink. Retail (and some Classic builds) tag it as subclass 5; older
-- builds lump it in with every other consumable, so fall back to the spell it
-- casts when you use it ("Food", "Drink", "Refreshment" and friends).
local foodCache = {}
local function IsFood(id, quality)
    if quality == POOR then return false end -- grey stuff belongs to the junk pile
    local known = foodCache[id]
    if known ~= nil then return known end
    local _, _, _, _, _, _, _, _, _, _, _, classID, subclassID = GetItemInfoAny(id)
    if not classID then return false end -- not cached yet, try again next pass
    local yes = false
    if classID == CONSUMABLE then
        if subclassID == FOOD_SUBCLASS then
            yes = true
        else
            local spell = GetItemSpellAny and GetItemSpellAny(id)
            if type(spell) == "string" then
                spell = spell:lower()
                yes = (spell:find("food") or spell:find("drink") or spell:find("refreshment")) ~= nil
            end
        end
    end
    foodCache[id] = yes
    return yes
end

-- Each group shuffles only among the slots its own items already sit in, so
-- the bag addon's overall layout stays put; we just reorder inside the pile.
local GROUPS = {
    {
        key = "junk",
        match = function(id, quality) return quality == POOR end,
        -- cheapest stack (vendor price x stack size) first
        score = function(id, count)
            local price = select(11, GetItemInfoAny(id)) or 0
            return price * count, 0, 0
        end,
    },
    {
        key = "food",
        match = IsFood,
        -- weakest first: required level, then item level, then vendor price
        score = function(id, count)
            local _, _, _, ilvl, minLevel, _, _, _, _, _, price = GetItemInfoAny(id)
            return minLevel or 0, ilvl or 0, price or 0
        end,
    },
}

-- Which kind of bag this is. Items only swap between bags of the same kind:
-- the reagent bag (and reagent bank) only take reagents, and Classic profession
-- bags (herb, mining, soul shard, quiver...) only take their own stuff. Food
-- that is also a crafting reagent, like Winter Veil's Ice Cold Milk, can sit in
-- the reagent bag, and swapping a cookie into its place gets "Only Reagents can
-- be placed in Reagent Bags".
local BagIndex = Enum and Enum.BagIndex or {}
local REAGENT_BAGS = {}
for _, key in ipairs({ "ReagentBag", "Reagentbank", "ReagentBank" }) do
    if BagIndex[key] then REAGENT_BAGS[BagIndex[key]] = true end
end

local function BagKind(bag)
    if REAGENT_BAGS[bag] then return "reagent" end
    local family
    if Container.GetContainerNumFreeSlots then
        family = select(2, Container.GetContainerNumFreeSlots(bag))
    elseif GetContainerNumFreeSlots then
        family = select(2, GetContainerNumFreeSlots(bag))
    end
    if family and family ~= 0 then return "family" .. family end
    return "normal"
end

-- Every slot in the window that belongs to a group, in bag/slot order, split
-- up by kind of bag ([kind] = list of slots).
local function GroupSlots(frame, group)
    local pools, order = {}, {}
    for _, bag in ipairs(frame.Bags or {}) do
        local cached = frame.IsCached and frame:IsCached(bag)
        if not cached and (not frame.IsShowingBag or frame:IsShowingBag(bag)) then
            local kind
            for slot = 1, NumSlots(bag) do
                local id, quality, count, locked = SlotInfo(bag, slot)
                if id and group.match(id, quality) then
                    kind = kind or BagKind(bag)
                    local slots = pools[kind]
                    if not slots then
                        slots = {}
                        pools[kind] = slots
                        order[#order + 1] = kind
                    end
                    local s1, s2, s3 = group.score(id, count)
                    slots[#slots + 1] = { bag = bag, slot = slot, id = id, count = count,
                                          s1 = s1, s2 = s2, s3 = s3, locked = locked }
                end
            end
        end
    end
    local list = {}
    for i, kind in ipairs(order) do list[i] = pools[kind] end
    return list
end

-- Ties keep the order they're already in (pos = where the slot sits in the
-- list). Equal-price junk never gets shuffled for the sake of it, so there's
-- nothing for us and the bag addon's own sort to argue about.
local function Before(a, b)
    if a.s1 ~= b.s1 then return a.s1 < b.s1 end
    if a.s2 ~= b.s2 then return a.s2 < b.s2 end
    if a.s3 ~= b.s3 then return a.s3 < b.s3 end
    return a.pos < b.pos
end

local lastBagEvent = 0 -- GetTime() of the latest BAG_UPDATE
local jobs = {}        -- [id] = ticker while a tidy pass is waiting or moving

local function StopTidy(id)
    if jobs[id] then jobs[id]:Cancel() end
    jobs[id] = nil
end

-- One step: find the first slot (in any switched-on group) holding the wrong
-- item and swap the right one into it. Returns "busy", "moved", "done",
-- "refused" when the game wouldn't take the swap, or "loop" when the swap it
-- wants is one it already made this pass (someone moved it back).
local function Step(target, seen)
    for _, group in ipairs(GROUPS) do
        if db[group.key] then
            for _, slots in ipairs(GroupSlots(target, group)) do
                for _, s in ipairs(slots) do
                    if s.locked then return "busy" end -- previous swap still landing
                end

                local want = {}
                for i, s in ipairs(slots) do
                    s.pos = i
                    want[i] = s
                end
                table.sort(want, Before)

                for i, s in ipairs(slots) do
                    local w = want[i]
                    -- Same item, different stack size: leave it. Dropping one stack of
                    -- an item onto another of the same item merges them, not swaps.
                    if s.id ~= w.id then
                        local swap = w.bag .. ":" .. w.slot .. ">" .. s.bag .. ":" .. s.slot
                        if seen and seen[swap] then return "loop" end
                        Pickup(w.bag, w.slot)
                        Pickup(s.bag, s.slot) -- drop onto a different item = swap
                        if CursorHasItem and CursorHasItem() then
                            ClearCursor() -- the game said no; give up politely
                            return "refused"
                        end
                        return "moved", swap, #slots
                    end
                end
            end
        end
    end
    return "done"
end

local QUIET = 1.5      -- seconds with no bag changes before we call a sort "settled"
local START_WAIT = 4   -- how long to wait for a sort to start moving things

-- driver: the active bag addon driver (see below). It hands us the target
-- (something with .Bags and optionally :IsCached(bag) / :IsShowingBag(bag)),
-- whether its sorter is still busy, and whether the sort moves things later
-- (server sort, or Baganator's step-by-step sorter) so we should wait for the
-- first move before trusting a quiet spell.
local function StartTidy(driver, id)
    if not db or not (db.junk or db.food) then return end
    StopTidy(id)
    if not driver.Target(id) then return end

    local started, moves = GetTime(), 0
    local seen, limit = {}, 20
    local sawMove = not driver.MovesLater(id)
    local needQuiet = true

    jobs[id] = C_Timer.NewTicker(0.2, function()
        local target = driver.Target(id)
        if not target then return StopTidy(id) end
        local now = GetTime()
        if InCombatLockdown() or (CursorHasItem and CursorHasItem())
           or (target.IsCached and target:IsCached())
           or now - started > 45 or moves > 300 then
            return StopTidy(id)
        end
        if driver.Busy(id) then needQuiet = true return end
        if not sawMove then
            if lastBagEvent > started then sawMove = true
            elseif now - started < START_WAIT then return
            else sawMove = true end -- nothing happened; maybe it was already tidy
        end
        if needQuiet then
            if now - lastBagEvent < QUIET then return end
            needQuiet = false
        end

        local result, swap, size = Step(target, seen)
        -- A tidy never needs the same swap twice, or more swaps than there are
        -- slots in the piles. If either happens, something else (the bag addon's
        -- own sorter, usually) is moving things back: stop rather than play tug
        -- of war with it.
        if result == "moved" then
            moves = moves + 1
            seen[swap] = true
            limit = math.max(limit, (size or 0) * 2)
        end
        if result == "loop" or moves > limit then
            StopTidy(id)
            if not warned then
                warned = true
                Say("something keeps moving your junk/food back (the bag addon's own sort?), so I've stopped tidying this time.")
            end
        elseif result == "refused" then
            -- Stop for this sort rather than trying the same swap again and
            -- filling the screen with red error text.
            StopTidy(id)
        elseif result == "done" then
            -- Only finish once the bags have been still for a while, in case the
            -- sort had another burst left in it. Otherwise look again.
            if now - lastBagEvent >= QUIET then
                StopTidy(id)
            else
                needQuiet = true
            end
        end
    end)
end

-- Shared guard for automatic and manual sorts. Returns nil when it's fine.
local function Blocked(id, manual)
    if InCombatLockdown() then return "you're in combat" end
    if UnitIsDeadOrGhost("player") then return "you're dead, mate" end
    if CursorHasItem and CursorHasItem() then return "you're holding an item" end
    if not manual then
        if not db.enabled or not db[id] then return "switched off" end
        if id == "inventory" and db.shops and ShopOpen() then return "a vendor/mail/AH/trade window is open" end
        local last = lastSort[id]
        if last and (GetTime() - last) < db.cooldown then return "cooldown" end
    end
end

-- Bagnon driver --------------------------------------------------------------------
-- Bagnon creates its windows lazily the first time Bagnon.Frames:Show(id) runs.
-- After that first show we hook the window's own OnShow, which only fires when it
-- really goes from hidden to shown. Guild bank and void storage are left alone
-- on purpose: shuffling shared guild stuff uninvited is rude.

local Bagnon = { name = "Bagnon", hooked = {} }

function Bagnon.Frame(id)
    local B = _G.Bagnon
    local frame = B and B.Frames and B.Frames:Get(id)
    if frame and frame[0] then return frame end
end

function Bagnon.Target(id)
    local frame = Bagnon.Frame(id)
    if frame and not (frame.IsCached and frame:IsCached()) then return frame end
end

function Bagnon.Busy()
    local B = _G.Bagnon
    return B and B.Sorting and B.Sorting.target ~= nil
end

function Bagnon.MovesLater(id)
    local frame = Bagnon.Frame(id)
    return frame and frame.ServerSort and frame.profile and frame.profile.serverSort
end

function Bagnon.IsOpen(id)
    local frame = Bagnon.Frame(id)
    return frame and frame:IsShown()
end

function Bagnon.Sort(id, manual)
    local frame = Bagnon.Frame(id)
    if not (frame and frame:IsShown()) then return "that window isn't open" end
    if not frame.SortItems then return "this Bagnon can't sort that window" end
    if frame.IsCached and frame:IsCached() then return "you're looking at an offline copy (alt, or not at the bank)" end
    if Bagnon.Busy() then return "a sort is already running" end
    local why = Blocked(id, manual)
    if why then return why end
    lastSort[id] = GetTime()
    local ok, err = pcall(frame.SortItems, frame) -- the hook below starts the tidy
    if not ok then return "Bagnon didn't like that: " .. tostring(err) end
    if db.chatty and not manual then Say("tidied your " .. Label(id) .. ".") end
end

function Bagnon.AfterShow(_, id)
    if id ~= "inventory" and id ~= "bank" then return end
    local frame = Bagnon.Frame(id)
    if not frame or Bagnon.hooked[frame] then return end
    Bagnon.hooked[frame] = true
    local function queue() C_Timer.After(DELAY, function() Bagnon.Sort(id) end) end
    frame:HookScript("OnShow", queue)
    -- Any sort of this window (ours or the broom button) gets a tidy after.
    if frame.SortItems then
        hooksecurefunc(frame, "SortItems", function() StartTidy(Bagnon, id) end)
    end
    if frame:IsShown() then queue() end -- the hook missed this first opening
end

function Bagnon.Init()
    local B = _G.Bagnon
    if not (B and B.Frames and B.Frames.Show) then return false end
    hooksecurefunc(B.Frames, "Show", Bagnon.AfterShow)
    Bagnon.AfterShow(B.Frames, "inventory")
    Bagnon.AfterShow(B.Frames, "bank")
    return true
end

-- Baganator driver -----------------------------------------------------------------
-- Baganator doesn't share its internals, but it does list its windows and
-- buttons for skins (Baganator.API.Skins). The bags window is the ButtonFrame
-- tagged "backpack" and the bank the one tagged "bank"; their sort button calls
-- view:CombineStacksAndSort(), so we hook that and call it ourselves.

local Baganator = { name = "Baganator", views = { inventory = {}, bank = {} }, hooked = {} }

local function BagList(id)
    local S = _G.Syndicator and Syndicator.Constants
    if id == "inventory" then
        if S and S.AllBagIndexes then return S.AllBagIndexes end
        local list = {}
        for b = 0, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) do list[#list + 1] = b end
        return list
    end
    if S and S.AllBankIndexes then return S.AllBankIndexes end
    local list = { BANK_CONTAINER or -1 }
    local first = (NUM_BAG_SLOTS or 4) + 1
    for b = first, first + (NUM_BANKBAGSLOTS or 6) - 1 do list[#list + 1] = b end
    return list
end

local bagTargets = {
    inventory = { Bags = BagList("inventory") },
    bank = { Bags = BagList("bank"), IsCached = function() return not atBank end },
}

-- A shown view that actually sorts: the backpack frame itself, or the bank
-- frame's current tab.
local function Sortable(frame)
    if frame.CombineStacksAndSort then return frame end
    local tab = frame.currentTab
    if tab and tab.CombineStacksAndSort then return tab end
end

function Baganator.ShownView(id)
    for frame in pairs(Baganator.views[id]) do
        if frame:IsShown() then return frame end
    end
end

function Baganator.IsOpen(id) return Baganator.ShownView(id) ~= nil end

function Baganator.Target(id)
    if id == "bank" and not atBank then return nil end
    bagTargets[id].Bags = BagList(id) -- Syndicator may load after us
    return bagTargets[id]
end

-- Baganator sorts in steps: its view's sortManager has a timer or an OnUpdate
-- set while it's waiting to take the next step. Don't touch anything until
-- it's finished, or it moves our swaps straight back.
function Baganator.Busy(id)
    local frame = Baganator.ShownView(id)
    local view = frame and Sortable(frame)
    local sm = view and view.sortManager
    if not sm then return false end
    return sm.timer ~= nil or (sm.GetScript and sm:GetScript("OnUpdate") ~= nil)
end
function Baganator.MovesLater() return true end -- it sorts step by step on bag events

-- Baganator's own "Auto sort on open" setting, read straight from its saved
-- settings. If it's on, Baganator already sorts the bags on open.
local function BaganatorSortsOnOpen()
    local cfg = _G.BAGANATOR_CONFIG
    local profile = cfg and cfg.Profiles and cfg.Profiles[_G.BAGANATOR_CURRENT_PROFILE or "DEFAULT"]
    return profile and profile.auto_sort_on_open == true
end

function Baganator.Sort(id, manual)
    local frame = Baganator.ShownView(id)
    if not frame then return "that window isn't open" end
    local view = Sortable(frame)
    if not view then return "this Baganator can't sort that window" end
    if frame.isLive == false or (id == "bank" and not atBank) then
        return "you're looking at an offline copy (alt, or not at the bank)"
    end
    local why = Blocked(id, manual)
    if why then return why end
    lastSort[id] = GetTime()
    local ok, err = pcall(view.CombineStacksAndSort, view) -- the hook starts the tidy
    if not ok then return "Baganator didn't like that: " .. tostring(err) end
    if db.chatty and not manual then Say("tidied your " .. Label(id) .. ".") end
end

local function HookView(id, view)
    if Baganator.hooked[view] then return end
    Baganator.hooked[view] = true
    hooksecurefunc(view, "CombineStacksAndSort", function() StartTidy(Baganator, id) end)
end

local function OnBaganatorShow(id, frame)
    local view = Sortable(frame)
    if view then HookView(id, view) end
    C_Timer.After(DELAY, function()
        if not frame:IsShown() then return end
        if id == "inventory" and BaganatorSortsOnOpen() then
            -- Baganator's own sort on open beat us to it (and our hook on
            -- CombineStacksAndSort has already started the tidy).
            return
        end
        Baganator.Sort(id)
    end)
end

local function AddBaganatorFrame(details)
    if type(details) ~= "table" or details.regionType ~= "ButtonFrame" or type(details.tags) ~= "table" then return end
    local frame = details.region
    local id
    for _, tag in ipairs(details.tags) do
        if tag == "backpack" then id = "inventory" elseif tag == "bank" then id = "bank" end
    end
    if not (id and frame and frame.HookScript) or Baganator.views[id][frame] then return end
    Baganator.views[id][frame] = true
    local view = Sortable(frame)
    if view then HookView(id, view) end
    frame:HookScript("OnShow", function() OnBaganatorShow(id, frame) end)
end

function Baganator.Init()
    local api = _G.Baganator and _G.Baganator.API
    if not (api and api.Skins and api.Skins.GetAllFrames) then return false end
    for _, details in ipairs(api.Skins.GetAllFrames() or {}) do AddBaganatorFrame(details) end
    if api.Skins.RegisterListener then api.Skins.RegisterListener(AddBaganatorFrame) end
    return true
end

-- Setup ------------------------------------------------------------------------------

local driver

local function Init()
    TidyBagsDB = TidyBagsDB or BagnonAutoSortDB or {} -- keep settings from Bagnon Auto Sort
    db = TidyBagsDB
    for k, v in pairs(DEFAULTS) do
        if db[k] == nil then db[k] = v end
    end
end

local function PickDriver()
    if Baganator.Init() then driver = Baganator
    elseif Bagnon.Init() then driver = Bagnon end
    if not driver then
        Say("couldn't find Bagnon or Baganator, so I'm having a nap.")
    end
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("BAG_UPDATE")
f:RegisterEvent("BANKFRAME_OPENED")
f:RegisterEvent("BANKFRAME_CLOSED")
f:SetScript("OnEvent", function(self, event, arg1)
    if event == "BAG_UPDATE" then
        lastBagEvent = GetTime()
    elseif event == "BANKFRAME_OPENED" then
        atBank = true
    elseif event == "BANKFRAME_CLOSED" then
        atBank = false
    elseif event == "ADDON_LOADED" and arg1 == ADDON then
        Init()
        -- Switched on mid-session (Esky can do that): login has been and gone.
        if IsLoggedIn and IsLoggedIn() and not driver then
            self:UnregisterEvent("ADDON_LOADED")
            PickDriver()
        end
    elseif event == "PLAYER_LOGIN" and not driver then
        -- Both bag addons have built their windows by now.
        self:UnregisterEvent("ADDON_LOADED")
        PickDriver()
    end
end)

-- Slash commands ------------------------------------------------------------------

local function Status()
    Say("using " .. (driver and driver.name or "nothing")
        .. ". Auto sort " .. OnOff(db.enabled) .. ", bags " .. OnOff(db.inventory)
        .. ", bank " .. OnOff(db.bank) .. ", skip at shops " .. OnOff(db.shops)
        .. ", cooldown " .. db.cooldown .. "s, junk cheapest first " .. OnOff(db.junk)
        .. ", food weakest first " .. OnOff(db.food) .. ", chatty " .. OnOff(db.chatty))
    if driver == Baganator and BaganatorSortsOnOpen() then
        Say("Baganator's own \"Auto sort on open\" is ticked, so it does the sorting and I just tidy junk and food.")
    end
    Say("/tidy on | off | bags | bank | shops | junk | food | chatty | cd <seconds> | now")
end

SLASH_TIDYBAGS1 = "/tidy"
SLASH_TIDYBAGS2 = "/bas"
SLASH_TIDYBAGS3 = "/tidybags"
SlashCmdList.TIDYBAGS = function(arg)
    if not db then return end
    arg = (arg or ""):lower():match("^%s*(.-)%s*$")
    local cmd, rest = arg:match("^(%S*)%s*(.-)$")

    if cmd == "on" or cmd == "off" then
        db.enabled = cmd == "on"
        Say("auto sort is " .. OnOff(db.enabled) .. (db.enabled and ". Neat freak mode engaged." or ". Embrace the chaos."))
    elseif cmd == "bags" then
        db.inventory = not db.inventory
        Say("auto sort bags: " .. OnOff(db.inventory) .. ".")
    elseif cmd == "bank" then
        db.bank = not db.bank
        Say("auto sort bank: " .. OnOff(db.bank) .. ".")
    elseif cmd == "shops" then
        db.shops = not db.shops
        Say("skip bag sorts at vendors, mail, AH and trade: " .. OnOff(db.shops) .. ".")
    elseif cmd == "junk" then
        db.junk = not db.junk
        Say("line junk up cheapest stack first: " .. OnOff(db.junk) .. (db.junk and ". Bin fodder up front." or "."))
    elseif cmd == "food" then
        db.food = not db.food
        Say("line food & drink up weakest first: " .. OnOff(db.food) .. (db.food and ". Stale bread goes first." or "."))
    elseif cmd == "chatty" then
        db.chatty = not db.chatty
        Say("announce every sort: " .. OnOff(db.chatty) .. ".")
    elseif cmd == "cd" or cmd == "cooldown" then
        local n = tonumber(rest)
        if n and n >= 0 and n <= 3600 then
            db.cooldown = math.floor(n)
            Say("cooldown set to " .. db.cooldown .. "s" .. (db.cooldown == 0 and ". Every. Single. Time." or "."))
        else
            Say("give me a number of seconds, e.g. /tidy cd 30")
        end
    elseif cmd == "now" or cmd == "sort" then
        if not driver then return Say("no Bagnon or Baganator to drive.") end
        local any = false
        for _, id in ipairs({ "inventory", "bank" }) do
            if driver.IsOpen(id) then
                any = true
                local why = driver.Sort(id, true)
                Say(why and ("not sorting your " .. Label(id) .. ": " .. why .. ".") or ("tidied your " .. Label(id) .. "."))
            end
        end
        if not any then Say("open your bags first, I'm good but I'm not psychic.") end
    else
        Status()
    end
end
end)
