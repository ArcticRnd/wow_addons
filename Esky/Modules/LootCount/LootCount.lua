local _, Esky = ... Esky:AddFile("LootCount", function(...) -- Loot Count
-- Adds how many of an item you now own to your own loot messages:
--   You receive loot: [Light Leather]x2 (22)
-- Works on retail (Midnight) and WoW Forever. Each client loads its own .toc.
--
-- The tricky bit is timing. CHAT_MSG_LOOT and the bag update race each other,
-- so when the message arrives your bags may or may not hold the new item yet.
-- We keep a snapshot of bag counts (refreshed on BAG_UPDATE_DELAYED) and a
-- little ledger of "announced but not seen in bags yet" and "seen in bags but
-- not announced yet" amounts, so the number is right whichever wins the race.
--
-- No combat log anywhere in here. Chat text that Midnight marks "secret" is
-- left alone rather than guessed at.

local ADDON = ...
local issecret = issecretvalue or function() return false end

local DEFAULTS = { enabled = true, bank = false, gear = false }
local db

-- Item counts ----------------------------------------------------------------

local GetCount = (C_Item and C_Item.GetItemCount) or GetItemCount
local GetInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo

local function BagCount(id)
    return GetCount(id) or 0
end

local function BankExtra(id)
    -- includeBank, includeUses, includeReagentBank, includeAccountBank
    local all = GetCount(id, true, false, true, true) or 0
    return math.max(0, all - BagCount(id))
end

local NUM_BAGS = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4

local function SlotItemID(bag, slot)
    if C_Container and C_Container.GetContainerItemID then
        return C_Container.GetContainerItemID(bag, slot)
    end
    local link = GetContainerItemLink and GetContainerItemLink(bag, slot)
    return link and tonumber(link:match("item:(%d+)"))
end

local function NumSlots(bag)
    if C_Container and C_Container.GetContainerNumSlots then
        return C_Container.GetContainerNumSlots(bag) or 0
    end
    return GetContainerNumSlots and GetContainerNumSlots(bag) or 0
end

-- snap[id]     = bag count at the last BAG_UPDATE_DELAYED
-- pending[id]  = amount announced in chat that the snapshot hasn't caught up with
-- unclaimed[id]= amount the bags grew by that chat hasn't announced yet
local snap, pending, unclaimed = {}, {}, {}
local HOLD = 3 -- seconds a ledger entry stays believable
local primed = false -- the very first scan isn't "new loot", it's your bags

local function Fresh(entry)
    return entry and entry.n > 0 and (GetTime() - entry.t) <= HOLD
end

local function Rescan()
    local now = {}
    for bag = 0, NUM_BAGS do
        for slot = 1, NumSlots(bag) do
            local id = SlotItemID(bag, slot)
            if id and not now[id] then now[id] = BagCount(id) end
        end
    end
    local t = GetTime()
    for id, n in pairs(now) do
        local gain = n - (snap[id] or 0)
        if gain > 0 then
            local p = Fresh(pending[id]) and pending[id].n or 0
            local absorbed = math.min(gain, p)
            if p > 0 then
                pending[id].n = p - absorbed
            end
            if primed and gain > absorbed then
                unclaimed[id] = { n = gain - absorbed, t = t }
            end
        end
    end
    snap = now
    primed = true
end

-- Message parsing --------------------------------------------------------------

-- Turn a GlobalString like "You receive loot: %sx%d." into a Lua pattern.
local function ToPattern(fmt)
    fmt = fmt:gsub("%%%d%$", "%%") -- drop positional args (%1$s)
    fmt = fmt:gsub("([%^%$%(%)%.%[%]%*%+%-%?])", "%%%1")
    fmt = fmt:gsub("%%s", "(.+)")
    fmt = fmt:gsub("%%d", "(%%d+)")
    return "^" .. fmt .. "$"
end

local PATTERNS = {}
for _, key in ipairs({
    -- multiples first, so "x2" isn't swallowed by the single item patterns
    "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF_MULTIPLE",
    "LOOT_ITEM_CREATED_SELF_MULTIPLE", "LOOT_ITEM_BONUS_ROLL_SELF_MULTIPLE",
    "LOOT_ITEM_SELF", "LOOT_ITEM_PUSHED_SELF", "LOOT_ITEM_CREATED_SELF",
    "LOOT_ITEM_BONUS_ROLL_SELF", "LOOT_ITEM_REFUND",
}) do
    local s = _G[key]
    if type(s) == "string" then table.insert(PATTERNS, ToPattern(s)) end
end

local function Parse(msg)
    for _, pat in ipairs(PATTERNS) do
        local link, qty = msg:match(pat)
        if link then
            local id = tonumber(link:match("|Hitem:(%d+)"))
            if id then return id, tonumber(qty) or 1 end
        end
    end
end

-- Working out the total ----------------------------------------------------------

local function Total(id, qty)
    local now = BagCount(id)
    local total
    if Fresh(unclaimed[id]) and unclaimed[id].n >= qty then
        -- Bags already updated and the snapshot saw it arrive: trust the bags.
        unclaimed[id].n = unclaimed[id].n - qty
        total = now
    else
        -- Bags may not have it yet. Snapshot + anything announced since + this.
        local p = Fresh(pending[id]) and pending[id].n or 0
        total = math.max(now, (snap[id] or 0) + p + qty)
        pending[id] = { n = p + qty, t = GetTime() }
    end
    if db.bank then total = total + BankExtra(id) end
    return total
end

-- One loot line can hit the filter once per chat window, so remember answers
-- by line id and only do the maths once.
local done, doneOrder = {}, {}

local function Filter(self, event, msg, ...)
    if not db or not db.enabled then return false end
    if issecret(msg) then return false end
    local lineID = select(10, ...)
    if lineID ~= nil and issecret(lineID) then lineID = nil end
    local cached = lineID and done[lineID]
    if cached == nil then
        local id, qty = Parse(msg)
        cached = false
        if id then
            local maxStack = select(8, GetInfo(id))
            if db.gear or not maxStack or maxStack > 1 then
                cached = string.format("%s (%d)", msg, Total(id, qty))
            end
        end
        if lineID then
            done[lineID] = cached
            table.insert(doneOrder, lineID)
            if #doneOrder > 50 then done[table.remove(doneOrder, 1)] = nil end
        end
    end
    if cached then return false, cached, ... end
    return false
end

-- Setup -------------------------------------------------------------------------

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("BAG_UPDATE_DELAYED")
f:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        LootCountDB = LootCountDB or {}
        db = LootCountDB
        for k, v in pairs(DEFAULTS) do
            if db[k] == nil then db[k] = v end
        end
    elseif event == "PLAYER_LOGIN" then
        Rescan()
        local add = ChatFrame_AddMessageEventFilter
            or (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter)
        if add then add("CHAT_MSG_LOOT", Filter) end
    elseif event == "BAG_UPDATE_DELAYED" then
        Rescan()
    end
end)

local function Say(text)
    print("|cff33ff99Loot Count:|r " .. text)
end

local function OnOff(v) return v and "|cff00ff00on|r" or "|cffff5555off|r" end

SLASH_LOOTCOUNT1 = "/lootcount"
SLASH_LOOTCOUNT2 = "/lcount"
SlashCmdList.LOOTCOUNT = function(arg)
    arg = (arg or ""):lower():match("^%s*(.-)%s*$")
    if arg == "on" or arg == "off" then
        db.enabled = arg == "on"
        Say("counts are " .. OnOff(db.enabled) .. ".")
    elseif arg == "bank" then
        db.bank = not db.bank
        Say("include bank: " .. OnOff(db.bank) .. ". (Bank totals only update after you've opened your bank this session.)")
    elseif arg == "gear" then
        db.gear = not db.gear
        Say("counts on gear and other one-per-slot items: " .. OnOff(db.gear) .. ".")
    else
        Say("counts " .. OnOff(db.enabled) .. ", bank " .. OnOff(db.bank) .. ", gear " .. OnOff(db.gear))
        Say("/lcount on | off | bank | gear")
    end
end
end)
