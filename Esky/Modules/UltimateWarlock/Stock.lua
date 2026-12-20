local _, Esky = ... Esky:AddFile("UltimateWarlock", function(...) local _, ns = ...
if ns.skip then return end
-- Ultimate Warlock - shared helpers
-- What's in your bags that a warlock cares about (soul shards, healthstones,
-- soulstones), item cooldowns, the demon's spellbook, and buff look-ups.
-- Used by the alerts, the shard counter, the demon bar and scroll to buff.

local UC = UltimateCombat
local S = {}
ns.Stock = S

-- Items by kind. Forever can add its own ranks: anything in your bags called
-- "... Healthstone" or "... Soulstone" counts too.
S.KNOWN = {
    shard = { 6265 },
    -- Minor, Lesser, plain, Greater, Major, Master (and the talented versions)
    healthstone = { 5512, 19004, 19005, 5511, 19006, 19007, 5509, 19008, 19009,
                    5510, 19010, 19011, 9421, 19012, 19013, 22103, 22104, 22105 },
    soulstone = { 5232, 16892, 16893, 16895, 16896, 22116 },
}
S.NAME_WORDS = { healthstone = "healthstone", soulstone = "soulstone" }

-- The spells that make each kind, best rank first (Classic names each rank
-- "Create Healthstone (Major)" and so on; newer clients just one name).
local function Ranks(base, list)
    local out = {}
    for _, r in ipairs(list) do
        local names = r[2] and { base .. " (" .. r[2] .. ")" } or { base }
        out[#out + 1] = { id = r[1], names = names }
    end
    return out
end
S.CREATE = {
    healthstone = Ranks("Create Healthstone", {
        { 27230, "Master" }, { 11730, "Major" }, { 11729, "Greater" }, { 5699 }, { 6202, "Lesser" }, { 6201, "Minor" },
    }),
    soulstone = Ranks("Create Soulstone", {
        { 27238, "Master" }, { 20757, "Major" }, { 20756, "Greater" }, { 20755 }, { 20752, "Lesser" }, { 693, "Minor" },
    }),
}

-- The demons, in the order the bar shows them.
S.DEMONS = {
    { key = "imp",       id = 688,   names = { "Summon Imp" },       shard = false },
    { key = "voidwalker", id = 697,  names = { "Summon Voidwalker" }, shard = true },
    { key = "succubus",  id = 712,   names = { "Summon Succubus" },  shard = true },
    { key = "felhunter", id = 691,   names = { "Summon Felhunter" }, shard = true },
    { key = "felguard",  id = 30146, names = { "Summon Felguard" },  shard = true },
}
S.FEL_DOMINATION = { id = 18708, names = { "Fel Domination" } }

local knownKind = {}
for kind, ids in pairs(S.KNOWN) do
    for _, id in ipairs(ids) do knownKind[id] = kind end
end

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
S.ItemName = ItemName

-- "shard", "healthstone", "soulstone" or nil for an item ID (cached).
local guessed = {}
function S.KindOf(id)
    if knownKind[id] then return knownKind[id] end
    if guessed[id] ~= nil then return guessed[id] or nil end
    local name = ItemName(id)
    if not name then return nil end -- not cached by the game yet: ask again later
    local kind = false
    local lname = name:lower()
    for k, word in pairs(S.NAME_WORDS) do
        if lname:find(word, 1, true) then kind = k end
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

-- Counts in your bags: { shard = n, healthstone = n, soulstone = n }, plus
-- the item ID of a healthstone and a soulstone you carry (the best rank).
-- Counted again only after the bags change.
local counted, dirty = nil, true
local function CountNow()
    local out = { shard = 0, healthstone = 0, soulstone = 0 }
    local rank = {}
    for kind, ids in pairs(S.KNOWN) do for i, id in ipairs(ids) do rank[id] = i end end
    local best, bestRank = {}, {}
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, NumSlots(bag) do
            local ok, id, count = pcall(SlotItem, bag, slot)
            if ok and id then
                local kind = S.KindOf(id)
                if kind then
                    out[kind] = out[kind] + (count or 1)
                    local r = rank[id] or 100 -- unknown new ranks: probably the newest
                    if r >= (bestRank[kind] or 0) then best[kind], bestRank[kind] = id, r end
                end
            end
        end
    end
    out.bestHealthstone = best.healthstone
    out.bestSoulstone = best.soulstone
    return out
end

function S.Count()
    if dirty or not counted then counted = CountNow(); dirty = false end
    return counted
end

-- Spell look-ups, cached until the spellbook changes.
local spellCache = {}
local petCache = nil

local watcher = CreateFrame("Frame")
watcher:RegisterEvent("BAG_UPDATE")
pcall(watcher.RegisterEvent, watcher, "BAG_UPDATE_DELAYED")
pcall(watcher.RegisterEvent, watcher, "GET_ITEM_INFO_RECEIVED")
watcher:RegisterEvent("SPELLS_CHANGED")
pcall(watcher.RegisterUnitEvent, watcher, "UNIT_PET", "player")
pcall(watcher.RegisterEvent, watcher, "PET_BAR_UPDATE")
watcher:SetScript("OnEvent", function(_, event)
    if event == "SPELLS_CHANGED" then
        spellCache = {}
        petCache = nil
    elseif event == "UNIT_PET" or event == "PET_BAR_UPDATE" then
        petCache = nil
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

-- An aura on you by any of these names / spell IDs.
-- Returns "found", aura | "absent" | "hidden" (like UC.FindPlayerAura).
function S.FindAura(names, ids)
    local hidden = false
    for i, n in ipairs(names) do
        local state, aura = UC.FindPlayerAura(n, i == 1 and ids or nil)
        if state == "found" then return state, aura end
        if state == "hidden" then hidden = true end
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

local function Fraction(cur, max)
    cur, max = UC.Clean(cur), UC.Clean(max)
    if not cur or not max or max <= 0 then return nil end
    return cur / max
end

function S.ManaFraction() return Fraction(UnitPower("player", 0), UnitPowerMax("player", 0)) end
function S.HealthFraction() return Fraction(UnitHealth("player"), UnitHealthMax("player")) end
function S.TargetHealthFraction() return Fraction(UnitHealth("target"), UnitHealthMax("target")) end
function S.PetHealthFraction()
    if not S.HasPet() then return nil end
    return Fraction(UnitHealth("pet"), UnitHealthMax("pet"))
end

-- A living demon at your side?
function S.HasPet()
    if not UC.Clean(UnitExists("pet")) then return false end
    return not UC.Clean(UnitIsDead("pet"))
end

-- A spell you know by any of a def's names: def's spellID, name, icon (cached).
function S.Known(def)
    local key = def.names and def.names[1] or tostring(def.id)
    local hit = spellCache[key]
    if hit then return hit[1], hit[2], hit[3] end
    local id, name, icon = UC.FindInSpellbook(S.NamesOf(def))
    spellCache[key] = { id, name, icon }
    return id, name, icon
end

-- The best "Create ..." spell you know for a kind: def, name (or nil).
function S.CreateSpell(kind)
    local list = S.CREATE[kind]
    if not list then return end
    for _, def in ipairs(list) do
        local _, name = S.Known(def)
        if name then return def, name end
    end
end

-- The demons you can summon, in bar order: list of { def, name, icon }.
function S.KnownDemons()
    local out = {}
    for _, d in ipairs(S.DEMONS) do
        local _, name, icon = S.Known(d)
        if name then out[#out + 1] = { def = d, name = name, icon = icon or UC.GetSpellIcon(d.id) } end
    end
    return out
end

function S.DemonByKey(key)
    for _, d in ipairs(S.DEMONS) do if d.key == key then return d end end
end

---------------------------------------------------------------------------
-- The demon's own spells (its spellbook tab), name -> { name, id, icon }
---------------------------------------------------------------------------

local function ScanPet()
    local out = {}
    if C_SpellBook and C_SpellBook.HasPetSpells and C_SpellBook.GetSpellBookItemInfo and Enum and Enum.SpellBookSpellBank then
        local ok, n = pcall(C_SpellBook.HasPetSpells)
        n = ok and UC.Clean(n) or 0
        for i = 1, n do
            local okI, item = pcall(C_SpellBook.GetSpellBookItemInfo, i, Enum.SpellBookSpellBank.Pet)
            local name = okI and item and UC.Clean(item.name)
            if name then
                out[name:lower()] = { name = name, id = UC.Clean(item.spellID) or UC.Clean(item.actionID),
                                      icon = UC.Clean(item.iconID) }
            end
        end
    elseif HasPetSpells and GetSpellBookItemName then
        local ok, n = pcall(HasPetSpells)
        n = ok and UC.Clean(n) or 0
        for i = 1, n do
            local okN, name, _, id = pcall(GetSpellBookItemName, i, "pet")
            name = okN and UC.Clean(name)
            if name then
                local icon = GetSpellBookItemTexture and UC.Clean(GetSpellBookItemTexture(i, "pet"))
                out[name:lower()] = { name = name, id = UC.Clean(id), icon = icon }
            end
        end
    end
    return out
end

function S.PetSpells()
    if not petCache then petCache = ScanPet() end
    return petCache
end

-- Your demon's spell by any of these names (English or the client's from
-- the IDs): { name, id, icon } or nil.
function S.PetSpell(names, ids)
    local book = S.PetSpells()
    for _, n in ipairs(names or {}) do
        local hit = book[n:lower()]
        if hit then return hit end
    end
    for _, id in ipairs(ids or {}) do
        local n = UC.GetSpellName(id)
        local hit = n and book[n:lower()]
        if hit then return hit end
    end
end
end)
