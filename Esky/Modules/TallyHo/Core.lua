local _, Esky = ... Esky:AddFile("TallyHo", function(...) -- Tally Ho: hunt a list of mobs.
--
--  * Add your target to the hunting list (button, keybind or /tally add).
--  * Switch Hunt on. Every listed mob you kill leaves a tiny red X where it
--    died, on the world map and the minimap, and its loot is tallied: how
--    many corpses you looted, how often each item dropped (%) and how many.
--  * Circuit works out the shortest lap through the X's on your current map
--    (nearest neighbour, then 2-opt untangling) and draws it on the maps.
--  * The "Target next" key is a secure macro built from the list, like a
--    hand written /targetexact macro, rebuilt whenever the list changes.
--    The game only lets addons change your target from a key press or a
--    click, so we can't target on our own; we shout when one is in range
--    and you press the key.
--
-- Works on retail (Midnight) and WoW Forever. No combat log (Midnight era
-- clients pop the "blocked action" box the moment an addon registers it).
-- Kills are spotted three ways and de-duplicated:
--    1. a listed mob you can see (target, mouseover, nameplates) turns dead
--    2. "Swoop dies, you gain 45 experience."
--    3. you loot a corpse of a listed mob we somehow missed
-- Values from units can be "secret" in combat or instances on Midnight; every
-- read is checked and quietly skipped when we can't see it.

local ADDON, ns = ...
_G.TallyHo = ns

ns.version = "1.1.1"
ns.GOLD = "|cffffd100"
ns.ICON = "Interface\\AddOns\\Esky\\Modules\\TallyHo\\Media\\Icon"

local issecret = issecretvalue or function() return false end
local function Plain(v) return v ~= nil and not issecret(v) end
ns.Plain = Plain

-- pcall a unit API and hand back its first value only if we're allowed to look.
local function Safe(fn, ...)
    if not fn then return nil end
    local ok, v = pcall(fn, ...)
    if not ok or not Plain(v) then return nil end
    return v
end
ns.Safe = Safe

function ns.Say(text) print("|cffff5533Tally Ho:|r " .. tostring(text)) end
local Say = ns.Say

local DEFAULTS = {
    hunting = false,
    list = {},          -- mob names, in priority order (the target key tries them in this order)
    off = {},           -- [name] = true when a listed mob is parked (not hunted, X's hidden)
    npc = {},           -- [npcID] = name, learnt from targets and kills (helps the loot fallback)
    mobs = {},          -- [name] = { kills, looted, money, items = { [key] = { link, name, drops, qty } } }
    spots = {},         -- [mapID] = { { x, y, mob, t, c, wx, wy }, ... }
    routes = {},        -- [mapID] = { stops = { {x, y, n} }, yards, t }
    showWorld = true, showMini = true, showRoute = true,
    alert = true, sound = true, mark = false, showButton = true,
    showMinimap = true,
    cluster = 35,       -- yards: X's closer than this become one stop on the circuit
    maxSpots = 400,     -- per map; oldest X's drop off past this
}

ns.MAX_LIST = 10

-------------------------------------------------------------------------------
-- Little helpers
-------------------------------------------------------------------------------

local function NpcID(guid)
    if not Plain(guid) or type(guid) ~= "string" then return nil end
    local kind, _, _, _, _, id = strsplit("-", guid)
    if kind == "Creature" or kind == "Vehicle" then return tonumber(id) end
    return nil
end
ns.NpcID = NpcID

function ns.IsListed(name)
    if not name or not ns.db then return false end
    for _, n in ipairs(ns.db.list) do if n == name then return true end end
    return false
end

function ns.IsHunted(name)
    return ns.IsListed(name) and not ns.db.off[name]
end

local function Mob(name)
    local m = ns.db.mobs[name]
    if not m then
        m = { kills = 0, looted = 0, money = 0, items = {} }
        ns.db.mobs[name] = m
    end
    return m
end
ns.Mob = Mob

local function Changed()
    if ns.RefreshWindow then ns.RefreshWindow() end
    if ns.RefreshPins then ns.RefreshPins() end
end
ns.Changed = Changed

-------------------------------------------------------------------------------
-- Where am I? Map position, and the same thing in world yards.
-------------------------------------------------------------------------------

function ns.PlayerPos()
    if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
    local mapID = Safe(C_Map.GetBestMapForUnit, "player")
    if not mapID then return nil end
    local pos = Safe(C_Map.GetPlayerMapPosition, mapID, "player")
    if not pos then return nil end
    local x, y = pos.x, pos.y
    if pos.GetXY then x, y = pos:GetXY() end
    if not (Plain(x) and Plain(y)) or (x == 0 and y == 0) then return nil end
    return mapID, x, y
end

-- How big is a map, in yards? Everything distance-y (minimap X's, the
-- circuit) works in map coordinates scaled by this, so we never need the
-- continent-wide world position, which some clients won't hand over.
-- Tried in order, first answer wins:
--   1. C_Map.GetMapWorldSize
--   2. the world position of the map's corners
--   3. learnt: how far UnitPosition moves against the map position as you
--      walk about (saved, so it only has to learn once per map)
local sizeCache = {}   -- [mapID] = { w, h, how }
ns.sizeCache = sizeCache

local vec
local function WorldXY(mapID, x, y)
    if not (C_Map and C_Map.GetWorldPosFromMapPos) then return nil end
    if CreateVector2D then
        vec = vec or CreateVector2D(0, 0)
        vec:SetXY(x, y)
    else
        vec = { x = x, y = y }
    end
    local ok, _, w = pcall(C_Map.GetWorldPosFromMapPos, mapID, vec)
    if not ok or type(w) ~= "table" then return nil end
    local wx, wy = w.x, w.y
    if w.GetXY then wx, wy = w:GetXY() end
    if not (Plain(wx) and Plain(wy)) then return nil end
    return wx, wy
end

local function Good(w, h) return Plain(w) and Plain(h) and type(w) == "number" and w > 10 and h > 10 end

function ns.MapSize(mapID)
    if not mapID then return nil end
    local c = sizeCache[mapID]
    if c then return c[1], c[2], c[3] end
    local w, h, how
    if C_Map and C_Map.GetMapWorldSize then
        local ok, a, b = pcall(C_Map.GetMapWorldSize, mapID)
        if ok and Good(a, b) then w, h, how = a, b, "GetMapWorldSize" end
    end
    if not w then
        local x1, y1 = WorldXY(mapID, 0, 0)
        local x2, y2 = WorldXY(mapID, 1, 1)
        if x1 and x2 and Good(math.abs(y1 - y2), math.abs(x1 - x2)) then
            w, h, how = math.abs(y1 - y2), math.abs(x1 - x2), "map corners"
        end
    end
    if not w and ns.db and ns.db.mapSize and ns.db.mapSize[mapID] then
        local l = ns.db.mapSize[mapID]
        if Good(l[1], l[2]) then w, h, how = l[1], l[2], "learnt as you walked" end
    end
    if not w then return nil end
    sizeCache[mapID] = { w, h, how }
    return w, h, how
end

-- Fallback 3: compare UnitPosition (yards) with the map position (0-1) as you move.
local sample
function ns.LearnMapSize()
    local mapID, x, y = ns.PlayerPos()
    if not mapID or sizeCache[mapID] or not UnitPosition then return end
    local ok, uy, ux = pcall(UnitPosition, "player")
    if not ok or not (Plain(uy) and Plain(ux)) or (uy == 0 and ux == 0) then return end
    if not sample or sample.map ~= mapID then
        sample = { map = mapID, x = x, y = y, ux = ux, uy = uy }
        return
    end
    local dx, dy = math.abs(x - sample.x), math.abs(y - sample.y)
    local dux, duy = math.abs(ux - sample.ux), math.abs(uy - sample.uy)
    -- need a decent move both ways or the ratio is noise
    if dx < 0.01 or dy < 0.01 or dux < 5 or duy < 5 then return end
    ns.db.mapSize = ns.db.mapSize or {}
    ns.db.mapSize[mapID] = { dux / dx, duy / dy }
    sample = nil
    ns.MapSize(mapID)
end

-- A point on a map, in yards from the map's top left: east, south.
function ns.Yards(mapID, x, y)
    local w, h = ns.MapSize(mapID)
    if not w then return nil end
    return x * w, y * h
end

-------------------------------------------------------------------------------
-- The hunting list
-------------------------------------------------------------------------------

function ns.AddName(name, npcID)
    name = name and strtrim(tostring(name))
    if not name or name == "" then return end
    if npcID then ns.db.npc[npcID] = name end
    if ns.IsListed(name) then
        ns.db.off[name] = nil
        Say(name .. " is already on the list. Keen.")
    elseif #ns.db.list >= ns.MAX_LIST then
        Say("the list is full (" .. ns.MAX_LIST .. " mobs). Even Hemet Nesingwary had limits.")
        return
    else
        table.insert(ns.db.list, name)
        Mob(name)
        Say("added |cffffff00" .. name .. "|r to the hunting list." ..
            (ns.db.hunting and "" or " Switch Hunt on to start counting."))
    end
    ns.RebuildMacro()
    Changed()
end

function ns.AddTarget()
    if not UnitExists("target") then return Say("target something first. Preferably something with feathers.") end
    if Safe(UnitIsPlayer, "target") then return Say("we hunt mobs here, not people. Put the pitchfork down.") end
    local name = Safe(UnitName, "target")
    if not name then return Say("the game won't tell me who that is right now. Try out of combat.") end
    ns.AddName(name, NpcID(Safe(UnitGUID, "target")))
end

function ns.RemoveName(name)
    for i, n in ipairs(ns.db.list) do
        if n == name then
            table.remove(ns.db.list, i)
            ns.db.off[name] = nil
            Say("dropped " .. name .. " from the list (its X's and loot are kept, /tally forget to bin them).")
            ns.RebuildMacro()
            Changed()
            return
        end
    end
end

function ns.MoveUp(name)
    local l = ns.db.list
    for i = 2, #l do
        if l[i] == name then
            l[i], l[i - 1] = l[i - 1], l[i]
            ns.RebuildMacro()
            Changed()
            return
        end
    end
end

function ns.SetParked(name, parked)
    ns.db.off[name] = parked and true or nil
    ns.RebuildMacro()
    Changed()
end

function ns.SetHunting(on)
    ns.db.hunting = on and true or false
    if on and #ns.db.list == 0 then
        Say("hunting... nothing. Target a mob and hit Add first.")
    else
        Say(on and "|cff20ff20Tally ho!|r Hunting is on." or "hunting is |cffff5555off|r. Have a cuppa.")
    end
    if on then ns.CheckNameplates(true) end
    if ns.UpdateTargetButton then ns.UpdateTargetButton() end
    if ns.UpdateMinimapButton then ns.UpdateMinimapButton() end
    ns.ScanRange()
    Changed()
end

-------------------------------------------------------------------------------
-- Kills
-------------------------------------------------------------------------------

local seen = {}       -- [guid] = true, kills already counted this session
local guidMob = {}    -- [guid] = name, corpses whose loot we want
local lastKill = {}   -- [name] = { t, guid, xp }, to stop counting one death twice
local SAME_DEATH = 4  -- seconds

local function AddSpot(name)
    local mapID, x, y = ns.PlayerPos()
    if not mapID then return end
    local list = ns.db.spots[mapID]
    if not list then
        list = {}
        ns.db.spots[mapID] = list
    end
    local s = { x = x, y = y, mob = name, t = time() }
    list[#list + 1] = s
    while #list > ns.db.maxSpots do table.remove(list, 1) end
    if ns.OnNewSpot then ns.OnNewSpot(mapID) end
end

local function RecordKill(name, guid, how)
    if not (ns.db and ns.db.hunting and ns.IsHunted(name)) then return end
    local now = GetTime()
    if guid then
        if seen[guid] then return end
        seen[guid] = true
        guidMob[guid] = name
        local id = NpcID(guid)
        if id then ns.db.npc[id] = name end
    end
    local last = lastKill[name]
    -- a corpse looted a while after a death we only heard about (XP line) is that death
    local window = (how == "loot") and 120 or SAME_DEATH
    if last and now - last.t < window then
        -- One death, two witnesses: the XP line and the dead unit.
        if how == "xp" and not last.xp then last.xp = true return end
        if how ~= "xp" and not last.guid and guid then last.guid = guid return end
    end
    lastKill[name] = { t = now, guid = guid, xp = (how == "xp") }
    Mob(name).kills = Mob(name).kills + 1
    AddSpot(name)
    Changed()
end

-- A listed, attackable mob that's dead and wasn't tapped by someone else.
local function CheckDead(unit)
    if not (ns.db and ns.db.hunting) or not UnitExists(unit) then return end
    local dead = Safe(UnitIsDead, unit)
    if not dead then return end
    local guid = Safe(UnitGUID, unit)
    if not guid or seen[guid] then return end
    local name = Safe(UnitName, unit)
    if not ns.IsHunted(name) then return end
    if Safe(UnitIsPlayer, unit) then return end
    if UnitIsTapDenied and Safe(UnitIsTapDenied, unit) then return end
    RecordKill(name, guid, "unit")
end

local XP_DIES
do
    local fmt = COMBATLOG_XPGAIN_FIRSTPERSON or "%s dies, you gain %d experience."
    fmt = fmt:gsub("%%%d%$", "%%")
    local head = fmt:match("^(.-),") or "%s dies"
    head = head:gsub("%%s", "\001")
    head = head:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
    head = head:gsub("\001", "(.+)")
    XP_DIES = "^" .. head
end

local function OnXP(msg)
    if not (ns.db and ns.db.hunting) or not Plain(msg) then return end
    local name = msg:match(XP_DIES)
    if name and ns.IsHunted(name) then RecordKill(name, nil, "xp") end
end

-------------------------------------------------------------------------------
-- Loot
-------------------------------------------------------------------------------

local looted = {}     -- [guid] = true, corpses already tallied

local MONEY_PATTERNS
local function Copper(text)
    if not Plain(text) then return 0 end
    if not MONEY_PATTERNS then
        MONEY_PATTERNS = {}
        for _, p in ipairs({ { GOLD_AMOUNT or "%d Gold", 10000 }, { SILVER_AMOUNT or "%d Silver", 100 },
                             { COPPER_AMOUNT or "%d Copper", 1 } }) do
            local pat = p[1]:gsub("([%^%$%(%)%.%[%]%*%+%-%?])", "%%%1"):gsub("%%d", "(%%d+)")
            MONEY_PATTERNS[#MONEY_PATTERNS + 1] = { pat, p[2] }
        end
    end
    local total = 0
    for _, p in ipairs(MONEY_PATTERNS) do
        local n = text:match(p[1])
        if n then total = total + tonumber(n) * p[2] end
    end
    return total
end

-- Who does this corpse belong to? A kill we saw, or a listed mob by NPC id.
local function CorpseMob(guid)
    if guidMob[guid] then return guidMob[guid] end
    if not (ns.db and ns.db.hunting) then return nil end
    local name = ns.db.npc[NpcID(guid) or 0]
    if not name and UnitExists("target") and Safe(UnitGUID, "target") == guid then
        name = Safe(UnitName, "target")
    end
    if name and ns.IsHunted(name) then
        RecordKill(name, guid, "loot") -- missed the death, the corpse will do
        return guidMob[guid]
    end
    return nil
end

local function ScanLoot()
    if not (ns.db and ns.db.hunting) then return end
    local n = GetNumLootItems and GetNumLootItems() or 0
    if n == 0 then return end
    local bodies = {}   -- [guid] = { items = { [key] = {link,name,qty} }, money }
    local single        -- fallback when the client can't say which corpse an item came from
    for slot = 1, n do
        local _, itemName, qty = GetLootSlotInfo(slot)
        local link = GetLootSlotLink and GetLootSlotLink(slot)
        local kind = GetLootSlotType and GetLootSlotType(slot)
        local isMoney = kind == ((Enum and Enum.LootSlotType and Enum.LootSlotType.Money) or LOOT_SLOT_MONEY or 2)
        local sources = GetLootSourceInfo and { pcall(GetLootSourceInfo, slot) } or { false }
        local pairsFound = false
        if sources[1] then
            for i = 2, #sources, 2 do
                local guid, q = sources[i], sources[i + 1]
                if Plain(guid) then
                    pairsFound = true
                    local b = bodies[guid] or { items = {}, money = 0 }
                    bodies[guid] = b
                    if isMoney then
                        b.money = b.money + ((Plain(q) and type(q) == "number" and q) or Copper(itemName))
                    elseif Plain(itemName) then
                        local key = link and tonumber(link:match("item:(%d+)")) or itemName
                        local it = b.items[key] or { link = link, name = itemName, qty = 0 }
                        it.qty = it.qty + ((Plain(q) and q) or qty or 1)
                        b.items[key] = it
                    end
                end
            end
        end
        if not pairsFound then
            single = single or { items = {}, money = 0 }
            if isMoney then
                single.money = single.money + Copper(itemName)
            elseif Plain(itemName) then
                local key = link and tonumber(link:match("item:(%d+)")) or itemName
                local it = single.items[key] or { link = link, name = itemName, qty = 0 }
                it.qty = it.qty + (qty or 1)
                single.items[key] = it
            end
        end
    end
    if single and next(bodies) == nil and UnitExists("target") and Safe(UnitIsDead, "target") then
        local guid = Safe(UnitGUID, "target")
        if guid then bodies[guid] = single end
    end
    local any = false
    for guid, b in pairs(bodies) do
        local name = not looted[guid] and CorpseMob(guid)
        if name then
            looted[guid] = true
            any = true
            local m = Mob(name)
            m.looted = m.looted + 1
            m.money = (m.money or 0) + b.money
            for key, it in pairs(b.items) do
                local rec = m.items[key]
                if not rec then
                    rec = { drops = 0, qty = 0 }
                    m.items[key] = rec
                end
                rec.link = it.link or rec.link
                rec.name = it.name or rec.name
                rec.drops = rec.drops + 1
                rec.qty = rec.qty + it.qty
            end
        end
    end
    if any then Changed() end
end

-------------------------------------------------------------------------------
-- Target next: a secure macro button built from the list
-------------------------------------------------------------------------------

local KEY = "TallyHoTargetButton"
local targetKey = CreateFrame("Button", KEY, UIParent, "SecureActionButtonTemplate")
targetKey:SetSize(1, 1)
targetKey:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -50, 50)
targetKey:RegisterForClicks("AnyUp", "AnyDown")
targetKey:SetAttribute("useOnKeyDown", false)
targetKey:SetAttribute("type", "macro")
ns.targetKeyName = KEY

BINDING_HEADER_TALLYHO = "Tally Ho"
_G["BINDING_NAME_CLICK " .. KEY .. ":LeftButton"] = "Target the next mob on the list"
BINDING_NAME_TALLYHO_ADD = "Add my target to the hunting list"
BINDING_NAME_TALLYHO_HUNT = "Hunt on / off"
BINDING_NAME_TALLYHO_WINDOW = "Open the Tally Ho window"

local macroPending = false

-- Same shape as a hand made swoop macro:
--   /cleartarget [noharm][dead]
--   /targetexact [noexists] Taloned Swoop
--   /cleartarget [dead]          (targetexact happily grabs corpses)
--   ... one pair per mob ...
--   /tm [exists,nodead] 8        (only if skull marking is on)
-- It never swaps off a live enemy you're already on.
function ns.MacroText()
    local lines = { "/cleartarget [noharm][dead]" }
    local tail = ns.db.mark and "/tm [exists,nodead] 8" or nil
    local budget = 255 - #lines[1] - (tail and (#tail + 1) or 0)
    for _, name in ipairs(ns.db.list) do
        if not ns.db.off[name] then
            local clean = name:gsub("[\r\n;]", "")
            local pair = "/targetexact [noexists] " .. clean .. "\n/cleartarget [dead]"
            if #pair + 1 > budget then break end -- macros top out at 255 characters
            lines[#lines + 1] = pair
            budget = budget - #pair - 1
        end
    end
    if #lines == 1 then return nil end
    if tail then lines[#lines + 1] = tail end
    return table.concat(lines, "\n")
end

function ns.RebuildMacro()
    if not ns.db then return end
    if InCombatLockdown() then macroPending = true return end
    macroPending = false
    local text = ns.MacroText()
    targetKey:SetAttribute("macrotext", text)
    if ns.clickButton then ns.clickButton:SetAttribute("macrotext", text) end
    if ns.UpdateTargetButton then ns.UpdateTargetButton() end
end

local lastPost = 0
local function AfterTargetClick()
    local now = GetTime()
    if now - lastPost < 0.2 then return end -- key down and key up both land here
    lastPost = now
    if not ns.MacroText() then
        Say("nothing on the hunting list to target. Add a mob first.")
    end
end
targetKey:SetScript("PostClick", AfterTargetClick)
ns.AfterTargetClick = AfterTargetClick

function ns.BindingText()
    local key = GetBindingKey and GetBindingKey("CLICK " .. KEY .. ":LeftButton")
    return key
end

-------------------------------------------------------------------------------
-- In range alert: a listed mob's nameplate turns up
-------------------------------------------------------------------------------

-- Twice a second while hunting we look over every nameplate (plus target and
-- mouseover) for live, untapped mobs from the list. Waiting for the
-- "nameplate added" event alone missed mobs that were already on screen when
-- you switched Hunt on, or whose name the game hid at that moment.
-- You get a shout when:
--   * one turns up that we haven't shouted about in the last minute, or
--   * your target just died and there are more about ("next!").
-- No shouting while you've got a live enemy targeted: you're busy.

local alerted = {}    -- [guid] = GetTime()
local lastAlert = 0
local wasBusy = true
ns.inRange = {}       -- names of listed mobs in sight right now (for the button and /tally debug)

local function Busy()
    return UnitExists("target") and not Safe(UnitIsDead, "target") and Safe(UnitCanAttack, "player", "target") and true or false
end

local function Candidate(unit, seenGuids, out)
    if not UnitExists(unit) then return end
    local guid = Safe(UnitGUID, unit)
    if guid and seenGuids[guid] then return end
    local name = Safe(UnitName, unit)
    if not ns.IsHunted(name) then return end
    if Safe(UnitIsDead, unit) or not Safe(UnitCanAttack, "player", unit) then return end
    if UnitIsTapDenied and Safe(UnitIsTapDenied, unit) then return end
    if guid then seenGuids[guid] = true end
    out[#out + 1] = { name = name, guid = guid }
end

local function PlateUnits()
    local units = {}
    if C_NamePlate and C_NamePlate.GetNamePlates then
        local ok, plates = pcall(C_NamePlate.GetNamePlates)
        if ok and type(plates) == "table" then
            for _, plate in ipairs(plates) do
                local u = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
                if Plain(u) and u then units[#units + 1] = u end
            end
        end
    end
    if #units == 0 then
        for i = 1, 40 do
            local u = "nameplate" .. i
            if UnitExists(u) then units[#units + 1] = u end
        end
    end
    return units
end

function ns.ScanRange()
    local found, seenGuids = {}, {}
    if not (ns.db and ns.db.hunting and #ns.db.list > 0) then
        ns.inRange = found
        if ns.ShowInRange then ns.ShowInRange(0) end
        return
    end
    for _, u in ipairs(PlateUnits()) do Candidate(u, seenGuids, found) end
    Candidate("target", seenGuids, found)
    Candidate("mouseover", seenGuids, found)
    ns.inRange = found

    local busy = Busy()
    if ns.ShowInRange then ns.ShowInRange(busy and 0 or #found) end
    local freed = wasBusy and not busy
    wasBusy = busy
    if busy or #found == 0 or not ns.db.alert then return end

    local now = GetTime()
    local fresh
    for _, c in ipairs(found) do
        if not c.guid or not alerted[c.guid] or now - alerted[c.guid] > 60 then fresh = c break end
    end
    local pick = fresh or (freed and found[1])
    if not pick or now - lastAlert < 2 then return end
    for _, c in ipairs(found) do if c.guid then alerted[c.guid] = now end end
    lastAlert = now

    local key = ns.BindingText()
    local msg = (#found > 1 and (#found .. " in range: " .. pick.name .. " and co.") or (pick.name .. " in range!"))
        .. (key and (" Press " .. key) or "")
    if UIErrorsFrame and UIErrorsFrame.AddMessage then UIErrorsFrame:AddMessage(msg, 1, 0.35, 0.2) end
    if ns.db.sound and PlaySound then
        pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master")
    end
end

-- Nameplates for enemies have to be on, or there's nothing to see.
function ns.CheckNameplates(loud)
    if not GetCVar then return true end
    local on = GetCVar("nameplateShowEnemies")
    if on == "0" then
        if loud then
            Say("|cffff5555enemy nameplates are off|r, so I can't spot anything coming. Press V (or Options > Nameplates).")
        end
        return false
    end
    return true
end

-------------------------------------------------------------------------------
-- Circuit: shortest lap through the X's on this map
-------------------------------------------------------------------------------

local function Dist(a, b)
    local dx, dy = a.wx - b.wx, a.wy - b.wy
    return math.sqrt(dx * dx + dy * dy)
end

local function TourLength(pts, order)
    local d = 0
    for i = 1, #order do
        d = d + Dist(pts[order[i]], pts[order[i % #order + 1]])
    end
    return d
end

-- Nearest neighbour from the start, then 2-opt until nothing improves.
local function SolveLoop(pts, start)
    local n = #pts
    local order, used = { start }, { [start] = true }
    for _ = 2, n do
        local cur, best, bestD = pts[order[#order]], nil, math.huge
        for j = 1, n do
            if not used[j] then
                local d = Dist(cur, pts[j])
                if d < bestD then best, bestD = j, d end
            end
        end
        order[#order + 1] = best
        used[best] = true
    end
    if n >= 4 then
        local improved, passes = true, 0
        while improved and passes < 60 do
            improved, passes = false, passes + 1
            for i = 1, n - 1 do
                for k = i + 1, n do
                    local a, b = pts[order[i]], pts[order[i % n + 1]]
                    local c, d = pts[order[k]], pts[order[k % n + 1]]
                    if b ~= c and a ~= d then
                        local delta = Dist(a, c) + Dist(b, d) - Dist(a, b) - Dist(c, d)
                        if delta < -0.01 then
                            -- reverse order[i+1 .. k]
                            local lo, hi = i + 1, k
                            while lo < hi do
                                order[lo], order[hi] = order[hi], order[lo]
                                lo, hi = lo + 1, hi - 1
                            end
                            improved = true
                        end
                    end
                end
            end
        end
    end
    -- start the lap at the start point
    for i, v in ipairs(order) do
        if v == start then
            local rot = {}
            for j = 0, n - 1 do rot[#rot + 1] = order[(i - 1 + j) % n + 1] end
            return rot
        end
    end
    return order
end
ns.SolveLoop, ns.TourLength = SolveLoop, TourLength

-- Group X's that sit within db.cluster yards into one stop.
local function Cluster(mapID, spots, radius)
    local stops = {}
    for _, s in ipairs(spots) do
        if ns.IsHunted(s.mob) then
            local wx, wy = ns.Yards(mapID, s.x, s.y)
            if not wx then wx, wy = s.x * 1000, s.y * 667 end -- size unknown: guess a zone is ~1000 yards wide
            local hit
            for _, st in ipairs(stops) do
                local dx, dy = st.wx - wx, st.wy - wy
                if dx * dx + dy * dy <= radius * radius then hit = st break end
            end
            if hit then
                local n = hit.n + 1
                hit.wx = hit.wx + (wx - hit.wx) / n
                hit.wy = hit.wy + (wy - hit.wy) / n
                hit.x = hit.x + (s.x - hit.x) / n
                hit.y = hit.y + (s.y - hit.y) / n
                hit.n = n
            else
                stops[#stops + 1] = { wx = wx, wy = wy, x = s.x, y = s.y, n = 1 }
            end
        end
    end
    return stops
end
ns.Cluster = Cluster

function ns.Circuit()
    local mapID, px, py = ns.PlayerPos()
    if not mapID then return Say("can't work out where you are. Circuits are an outdoors sport.") end
    local stops = Cluster(mapID, ns.db.spots[mapID] or {}, ns.db.cluster)
    if #stops < 2 then
        return Say("need X's in at least two spots on this map first. Go kill things, then ask again.")
    end
    -- start from the stop closest to you
    local wx, wy = ns.Yards(mapID, px, py)
    local me = wx and { wx = wx, wy = wy } or { wx = px * 1000, wy = py * 667 }
    local start, bestD = 1, math.huge
    for i, st in ipairs(stops) do
        local d = Dist(me, st)
        if d < bestD then start, bestD = i, d end
    end
    local order = SolveLoop(stops, start)
    local route = { stops = {}, t = time() }
    for _, i in ipairs(order) do
        local st = stops[i]
        route.stops[#route.stops + 1] = { x = st.x, y = st.y, n = st.n }
    end
    route.yards = math.floor(TourLength(stops, order) + 0.5)
    ns.db.routes[mapID] = route
    ns.routeNext = { map = mapID, i = 1 }
    local secs = route.yards / 7
    Say(string.format("circuit sorted: %d stops, %s yards a lap, about %d:%02d at a run. Follow the yellow line, start at stop 1 (the star on your minimap).",
        #route.stops, BreakUpLargeNumbers and BreakUpLargeNumbers(route.yards) or route.yards,
        math.floor(secs / 60), math.floor(secs % 60)))
    if not ns.db.showRoute then
        ns.db.showRoute = true
    end
    Changed()
end

function ns.ClearRoute(mapID)
    mapID = mapID or ns.PlayerPos()
    if mapID then ns.db.routes[mapID] = nil end
    ns.routeNext = nil
    Changed()
end

function ns.ClearSpotsHere()
    local mapID = ns.PlayerPos()
    if not mapID then return Say("can't tell which map you're on.") end
    local n = #(ns.db.spots[mapID] or {})
    ns.db.spots[mapID] = nil
    ns.db.routes[mapID] = nil
    ns.routeNext = nil
    Say("rubbed out " .. n .. " X's on this map.")
    Changed()
end

-- Forget one mob (or everything): its X's everywhere and its loot.
function ns.Forget(name)
    if name then
        ns.db.mobs[name] = nil
        for _, list in pairs(ns.db.spots) do
            for i = #list, 1, -1 do if list[i].mob == name then table.remove(list, i) end end
        end
        Say("forgot every " .. name .. " you ever killed. They'll never know.")
    else
        wipe(ns.db.mobs)
        wipe(ns.db.spots)
        wipe(ns.db.routes)
        ns.routeNext = nil
        Say("wiped every X and every loot tally. Clean slate.")
    end
    Changed()
end

-------------------------------------------------------------------------------
-- Events
-------------------------------------------------------------------------------

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:RegisterEvent("PLAYER_TARGET_CHANGED")
f:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
f:RegisterEvent("UNIT_HEALTH")
f:RegisterEvent("UNIT_FLAGS")
f:RegisterEvent("NAME_PLATE_UNIT_ADDED")
f:RegisterEvent("CHAT_MSG_COMBAT_XP_GAIN")
f:RegisterEvent("LOOT_READY")
f:RegisterEvent("LOOT_OPENED")
f:RegisterEvent("UPDATE_BINDINGS")

local tick = 0
f:SetScript("OnUpdate", function(_, elapsed)
    tick = tick + elapsed
    if tick < 0.5 then return end
    tick = 0
    if ns.db and ns.db.hunting then ns.ScanRange() end
end)

local function Watched(unit)
    return unit == "target" or unit == "mouseover" or (type(unit) == "string" and unit:find("^nameplate%d"))
end

f:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        TallyHoDB = TallyHoDB or {}
        local db = TallyHoDB
        for k, v in pairs(DEFAULTS) do
            if db[k] == nil then
                db[k] = type(v) == "table" and {} or v
            end
        end
        ns.db = db
        ns.RebuildMacro()
        if ns.InitMinimapButton then ns.InitMinimapButton() end
    elseif not ns.db then
        return
    elseif event == "PLAYER_LOGIN" then
        if ns.InitPins then ns.InitPins() end
        if ns.UpdateTargetButton then ns.UpdateTargetButton() end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if macroPending then ns.RebuildMacro() end
        if ns.UpdateTargetButton then ns.UpdateTargetButton() end
    elseif event == "UNIT_HEALTH" or event == "UNIT_FLAGS" then
        if Watched(arg1) then CheckDead(arg1) end
    elseif event == "PLAYER_TARGET_CHANGED" then
        CheckDead("target")
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        CheckDead("mouseover")
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        CheckDead(arg1)
        ns.ScanRange()
    elseif event == "CHAT_MSG_COMBAT_XP_GAIN" then
        OnXP(arg1)
    elseif event == "LOOT_READY" or event == "LOOT_OPENED" then
        ScanLoot()
    elseif event == "UPDATE_BINDINGS" then
        if ns.RefreshWindow then ns.RefreshWindow() end
    end
end)

-------------------------------------------------------------------------------
-- Keybind entry points (Bindings.xml) and slash commands
-------------------------------------------------------------------------------

function TallyHo_AddTarget() if ns.db then ns.AddTarget() end end
function TallyHo_ToggleHunt() if ns.db then ns.SetHunting(not ns.db.hunting) end end
function TallyHo_ToggleWindow() if ns.db and ns.ToggleWindow then ns.ToggleWindow() end end

function ns.Debug()
    local mapID, x, y = ns.PlayerPos()
    Say("debug (" .. ns.version .. ", interface " .. tostring(GetBuildInfo and select(4, GetBuildInfo()) or "?") .. ")")
    print(string.format("  map %s  pos %s", tostring(mapID), x and string.format("%.3f, %.3f", x, y) or "none"))
    local w, h, how = ns.MapSize(mapID)
    print("  map size: " .. (w and string.format("%d x %d yards (%s)", w, h, how) or "unknown"))
    print("  APIs: GetMapWorldSize " .. tostring(C_Map and C_Map.GetMapWorldSize ~= nil) ..
        ", GetWorldPosFromMapPos " .. tostring(C_Map and C_Map.GetWorldPosFromMapPos ~= nil) ..
        ", UnitPosition " .. tostring(UnitPosition ~= nil) ..
        ", Minimap:GetViewRadius " .. tostring(Minimap and Minimap.GetViewRadius ~= nil))
    print("  X's on this map: " .. #((mapID and ns.db.spots[mapID]) or {}) .. ", minimap X's " ..
        (ns.db.showMini and "on" or "off") .. ": " .. tostring(ns.miniStatus))
    print("  hunting " .. tostring(ns.db.hunting) .. ", enemy nameplates " ..
        tostring(GetCVar and GetCVar("nameplateShowEnemies")) .. ", nameplate range " ..
        tostring(GetCVar and GetCVar("nameplateMaxDistance")))
    local names = {}
    for _, c in ipairs(ns.inRange or {}) do names[#names + 1] = c.name end
    print("  listed mobs in sight: " .. (#names > 0 and table.concat(names, ", ") or "none"))
    print("  target key: " .. tostring(ns.BindingText() or "not bound"))
end

local function Help()
    local G = ns.GOLD
    Say("commands:")
    print("  " .. G .. "/tally|r opens the window")
    print("  " .. G .. "/tally add [name]|r adds your target (or a name) to the list")
    print("  " .. G .. "/tally remove <name>|r takes it off")
    print("  " .. G .. "/tally hunt|r hunting on / off")
    print("  " .. G .. "/tally circuit|r works out the fastest lap of the X's on this map")
    print("  " .. G .. "/tally loot [name]|r prints the drop table")
    print("  " .. G .. "/tally clear|r rubs out the X's on this map")
    print("  " .. G .. "/tally forget [name]|r bins a mob's X's and loot (no name: everything)")
    print("  " .. G .. "/tally mark|r skull your target when the key picks one (toggles)")
    print("  " .. G .. "/tally alert|r in range alert on / off,  " .. G .. "/tally sound|r its noise")
    print("  " .. G .. "/tally button|r the floating Target button,  " .. G .. "/tally minimap|r the minimap button")
    print("  " .. G .. "/tally stop|r stops the circuit,  " .. G .. "/tally debug|r what the game's telling me")
    print("  Bind " .. G .. "Key Bindings > AddOns > Tally Ho > Target the next mob|r for the targeting key.")
end

function ns.PrintLoot(name)
    local names = {}
    if name then names[1] = name else for _, n in ipairs(ns.db.list) do names[#names + 1] = n end end
    if #names == 0 then return Say("no mobs on the list yet.") end
    for _, n in ipairs(names) do
        local m = ns.db.mobs[n]
        if not m then
            Say(n .. ": nothing yet.")
        else
            Say(string.format("%s: %d killed, %d looted", n, m.kills, m.looted))
            for _, row in ipairs(ns.LootRows(m)) do
                print(string.format("   %s  %d/%d (%d%%)  x%d", row.link or row.name, row.drops, m.looted, row.pct, row.qty))
            end
            if (m.money or 0) > 0 and m.looted > 0 and GetCoinTextureString then
                print("   Coin: " .. GetCoinTextureString(math.floor(m.money / m.looted)) .. " a corpse on average")
            end
        end
    end
end

-- Loot of one mob, best drop rate first.
function ns.LootRows(m)
    local rows = {}
    for key, it in pairs(m.items) do
        rows[#rows + 1] = {
            key = key, link = it.link, name = it.name or tostring(key),
            drops = it.drops, qty = it.qty,
            pct = m.looted > 0 and math.floor(it.drops / m.looted * 100 + 0.5) or 0,
        }
    end
    table.sort(rows, function(a, b)
        if a.drops ~= b.drops then return a.drops > b.drops end
        return a.name < b.name
    end)
    return rows
end

local function Toggle(key, label)
    ns.db[key] = not ns.db[key]
    Say(label .. " " .. (ns.db[key] and "|cff20ff20on|r" or "|cffff5555off|r") .. ".")
    if key == "mark" then ns.RebuildMacro() end
    if key == "showButton" and ns.UpdateTargetButton then ns.UpdateTargetButton() end
    if key == "showMinimap" and ns.UpdateMinimapButton then ns.UpdateMinimapButton() end
    Changed()
end
ns.Toggle = Toggle

-- Settings checkboxes call this
function ns.SetOption(key, value)
    ns.db[key] = value
    if key == "mark" then ns.RebuildMacro() end
    if key == "showButton" and ns.UpdateTargetButton then ns.UpdateTargetButton() end
    if key == "showMinimap" and ns.UpdateMinimapButton then ns.UpdateMinimapButton() end
    Changed()
end

-- Name typed after a command, matched case-insensitively against the list.
local function ListName(rest)
    if not rest or rest == "" then return nil end
    for _, n in ipairs(ns.db.list) do if n:lower() == rest:lower() then return n end end
    for n in pairs(ns.db.mobs) do if n:lower() == rest:lower() then return n end end
    return rest
end

SLASH_TALLYHO1 = "/tally"
SLASH_TALLYHO2 = "/tallyho"
SlashCmdList.TALLYHO = function(msg)
    if not ns.db then return end
    msg = strtrim(msg or "")
    local cmd, rest = msg:match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()
    if cmd == "" or cmd == "config" or cmd == "show" then
        if ns.ToggleWindow then ns.ToggleWindow(cmd ~= "") end
    elseif cmd == "add" then
        if rest ~= "" then ns.AddName(rest) else ns.AddTarget() end
    elseif cmd == "remove" or cmd == "del" then
        local n = ListName(rest)
        if n and ns.IsListed(n) then ns.RemoveName(n) else Say("who? /tally remove <name>") end
    elseif cmd == "hunt" then
        if rest == "on" then ns.SetHunting(true) elseif rest == "off" then ns.SetHunting(false)
        else ns.SetHunting(not ns.db.hunting) end
    elseif cmd == "circuit" or cmd == "route" or cmd == "lap" then
        ns.Circuit()
    elseif cmd == "stop" then
        ns.ClearRoute()
        Say("circuit binned.")
    elseif cmd == "loot" then
        ns.PrintLoot(ListName(rest))
    elseif cmd == "clear" then
        ns.ClearSpotsHere()
    elseif cmd == "forget" then
        ns.Forget(ListName(rest))
    elseif cmd == "mark" then
        Toggle("mark", "skull marking")
    elseif cmd == "alert" then
        Toggle("alert", "in range alert")
    elseif cmd == "sound" then
        Toggle("sound", "alert sound")
    elseif cmd == "button" then
        Toggle("showButton", "floating Target button")
    elseif cmd == "minimap" then
        Toggle("showMinimap", "minimap button")
    elseif cmd == "cluster" then
        local n = tonumber(rest)
        if n and n >= 5 and n <= 200 then
            ns.db.cluster = n
            Say("X's within " .. n .. " yards now count as one stop. Run /tally circuit again.")
        else
            Say("/tally cluster <5-200> (yards, now " .. ns.db.cluster .. ")")
        end
    elseif cmd == "debug" then
        ns.Debug()
    elseif cmd == "macro" then
        Say("the target key runs:\n" .. (ns.MacroText() or "(nothing, the list is empty)"))
    else
        Help()
    end
end
end)
