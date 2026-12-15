local _, Esky = ... Esky:AddFile("UltimateMage", function(...) local _, ns = ...
if ns.skip then return end
-- Ultimate Mage - shared helpers
-- What's in your bags that a mage conjured (water, food, mana gems), item
-- cooldowns, and a buff look-up that also finds the debuff-style auras mages
-- get on themselves (Arcane Blast stacks). Used by the alerts, the pantry and
-- the scroll-to-buff module.

local UC = UltimateCombat
local S = {}
ns.Stock = S

-- Conjured items by kind, lowest rank first. Forever can add its own ranks:
-- anything in your bags called "Conjured ..." is sorted into water or food
-- by what it does when used (Drink / Food), so new ranks count too.
S.KNOWN = {
    water = { 5350, 2288, 2136, 3772, 8077, 8078, 8079, 30703, 22018 },
    food  = { 5349, 1113, 1114, 1487, 8075, 8076, 22895, 22019 },
    -- Mana Agate, Jade, Citrine, Ruby (and the later Emerald / Sapphire, just in case)
    gem   = { 5514, 5513, 8007, 8008, 22044, 33312 },
}
S.GEM_NAMES = { "Mana Agate", "Mana Jade", "Mana Citrine", "Mana Ruby", "Mana Emerald", "Mana Sapphire" }

-- The spells that make each kind (the game casts your highest rank by name).
S.CONJURE = {
    water = { id = 5504, names = { "Conjure Water" } },
    food  = { id = 587,  names = { "Conjure Food" } },
    -- best gem first: the first one you know is the one to make
    gem   = { { id = 10054, names = { "Conjure Mana Ruby" },    item = 8008 },
              { id = 10053, names = { "Conjure Mana Citrine" }, item = 8007 },
              { id = 3552,  names = { "Conjure Mana Jade" },    item = 5513 },
              { id = 759,   names = { "Conjure Mana Agate" },   item = 5514 } },
}

local knownKind = {}
for kind, ids in pairs(S.KNOWN) do
    for _, id in ipairs(ids) do knownKind[id] = kind end
end
local gemNameSet = {}
for _, n in ipairs(S.GEM_NAMES) do gemNameSet[n:lower()] = true end

local function ItemName(id)
    if C_Item and C_Item.GetItemNameByID then
        local ok, n = pcall(C_Item.GetItemNameByID, id)
        if ok and UC.Clean(n) then return UC.Clean(n) end
    end
    if GetItemInfo then
        local ok, n = pcall(GetItemInfo, id)
        if ok then return UC.Clean(n) end
    end
end

local function ItemSpellName(id)
    local fn = (C_Item and C_Item.GetItemSpell) or GetItemSpell
    if not fn then return end
    local ok, n = pcall(fn, id)
    if ok then return UC.Clean(n) end
end

-- "water", "food", "gem" or nil for an item ID (cached).
local guessed = {}
function S.KindOf(id)
    if knownKind[id] then return knownKind[id] end
    if guessed[id] ~= nil then return guessed[id] or nil end
    local name = ItemName(id)
    if not name then return nil end -- not cached by the game yet: ask again later
    local kind = false
    local lname = name:lower()
    if gemNameSet[lname] then
        kind = "gem"
    elseif lname:find("^conjured") then
        local spell = ItemSpellName(id)
        spell = spell and spell:lower() or ""
        if spell:find("drink") or spell:find("refresh") then kind = "water"
        elseif spell:find("food") then kind = "food" end
    end
    guessed[id] = kind
    return kind or nil
end

local function NumSlots(bag)
    if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) or 0 end
    if GetContainerNumSlots then return GetContainerNumSlots(bag) or 0 end
    return 0
end

local function SlotItem(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if type(info) == "table" then return UC.Clean(info.itemID), UC.Clean(info.stackCount) or 1 end
        return
    end
    if GetContainerItemInfo then
        local _, count, _, _, _, _, _, _, _, id = GetContainerItemInfo(bag, slot)
        return UC.Clean(id), UC.Clean(count) or 1
    end
end

-- Counts of conjured things in your bags: { water = n, food = n, gem = n },
-- plus the best gem's item ID (the highest rank you carry). Counted again
-- only after the bags change (or a new item name arrives from the server).
local counted, dirty = nil, true
local function CountNow()
    local out = { water = 0, food = 0, gem = 0 }
    local gemRank = {}
    for i, id in ipairs(S.KNOWN.gem) do gemRank[id] = i end
    local bestGem, bestRank = nil, 0
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, NumSlots(bag) do
            local ok, id, count = pcall(SlotItem, bag, slot)
            if ok and id then
                local kind = S.KindOf(id)
                if kind then
                    out[kind] = out[kind] + (count or 1)
                    if kind == "gem" then
                        local r = gemRank[id] or 1
                        if r >= bestRank then bestGem, bestRank = id, r end
                    end
                end
            end
        end
    end
    out.bestGem = bestGem
    return out
end

function S.Count()
    if dirty or not counted then counted = CountNow(); dirty = false end
    return counted
end

-- Highest-rank conjure spells, cached until the spellbook changes.
local spellCache = {}

local watcher = CreateFrame("Frame")
watcher:RegisterEvent("BAG_UPDATE")
pcall(watcher.RegisterEvent, watcher, "BAG_UPDATE_DELAYED")
pcall(watcher.RegisterEvent, watcher, "GET_ITEM_INFO_RECEIVED")
watcher:RegisterEvent("SPELLS_CHANGED")
watcher:SetScript("OnEvent", function(_, event)
    if event == "SPELLS_CHANGED" then
        spellCache = {}
    else
        if event == "GET_ITEM_INFO_RECEIVED" then guessed = {} end
        dirty = true
    end
end)

-- Seconds of cooldown left on an item (0 = ready, nil = the game hides it).
function S.ItemCooldownLeft(id)
    local fn = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
    if not fn then return 0 end
    local ok, start, duration = pcall(fn, id)
    if not ok then return 0 end
    start, duration = UC.Clean(start), UC.Clean(duration)
    if not start or not duration then return nil end
    if start == 0 or duration <= 1.5 then return 0 end
    return math.max(0, start + duration - GetTime())
end

-- An aura on you by any of these names / spell IDs, helpful or harmful.
-- Returns "found", aura | "absent" | "hidden" (like UC.FindPlayerAura).
function S.FindAura(names, ids, harmfulToo)
    local hidden = false
    for i, n in ipairs(names) do
        local state, aura = UC.FindPlayerAura(n, i == 1 and ids or nil)
        if state == "found" then return state, aura end
        if state == "hidden" then hidden = true end
    end
    if harmfulToo and C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        local idSet = {}
        for _, id in ipairs(ids or {}) do idSet[id] = true end
        local nameSet = {}
        for _, n in ipairs(names) do nameSet[n:lower()] = true end
        for i = 1, 40 do
            local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HARMFUL")
            if not ok or UC.IsSecret(a) then hidden = true; break end
            if a == nil then break end
            local okI, id = pcall(function() return a.spellId end)
            local okN, n = pcall(function() return a.name end)
            id, n = okI and UC.Clean(id) or nil, okN and UC.Clean(n) or nil
            if (id and idSet[id]) or (type(n) == "string" and nameSet[n:lower()]) then return "found", a end
        end
    end
    return hidden and "hidden" or "absent"
end

-- Stacks (applications) of an aura table, at least 1.
function S.Stacks(aura)
    if type(aura) ~= "table" then return 1 end
    local n = UC.Clean(aura.applications) or UC.Clean(aura.count) or UC.Clean(aura.charges)
    if not n or n < 1 then return 1 end
    return n
end

-- Seconds left on an aura table (nil if unknown or permanent).
function S.TimeLeft(aura)
    if type(aura) ~= "table" then return nil end
    local exp = UC.Clean(aura.expirationTime)
    if not exp or exp <= 0 then return nil end
    return math.max(0, exp - GetTime())
end

-- Names to look for: the English ones plus the client's own from the ID(s).
function S.NamesOf(def)
    local list = {}
    for _, n in ipairs(def.names or {}) do list[#list + 1] = n end
    for _, id in ipairs(def.ids or { def.id }) do
        local n = UC.GetSpellName(id)
        if n then list[#list + 1] = n end
    end
    if def.id and def.ids then
        local n = UC.GetSpellName(def.id)
        if n then list[#list + 1] = n end
    end
    return list
end

function S.ManaFraction()
    local cur = UC.Clean(UnitPower("player", 0))
    local max = UC.Clean(UnitPowerMax("player", 0))
    if not cur or not max or max <= 0 then return nil end
    return cur / max
end

function S.HealthFraction()
    local cur = UC.Clean(UnitHealth("player"))
    local max = UC.Clean(UnitHealthMax("player"))
    if not cur or not max or max <= 0 then return nil end
    return cur / max
end

-- The highest-rank conjure spell you know for a kind: def, name (or nil).
function S.ConjureSpell(kind)
    local hit = spellCache[kind]
    if hit then return hit[1], hit[2] end
    local list = S.CONJURE[kind]
    if not list then return end
    if list.names then list = { list } end
    for _, def in ipairs(list) do
        local _, name = UC.FindInSpellbook(S.NamesOf(def))
        if name then
            spellCache[kind] = { def, name }
            return def, name
        end
    end
    spellCache[kind] = { nil, nil }
end
end)
