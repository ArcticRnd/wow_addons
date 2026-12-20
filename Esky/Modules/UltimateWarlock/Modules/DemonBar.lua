local _, Esky = ... Esky:AddFile("UltimateWarlock", function(...) local _, ns = ...
if ns.skip then return end
-- Ultimate Warlock - Demon bar and demon macros
-- A small bar for bossing your demon around:
--   top row (while a demon is out):
--     Attack   /petattack your target (shift: your focus; optional: your mouseover first)
--     Stop     /petfollow + /stopattack: call it off and bring it home (right-click: also passive)
--     Stay     /petstay
--     Mode     defensive (left), passive (right), aggressive (shift); shows the current one
--     Funnel   Health Funnel on your demon
--     then your demon's own abilities (its pet bar slots 4 to 7), whatever demon it is
--   bottom row: a summon button for every demon you know (shift: Fel Domination
--     first, for the instant summon). Greyed out when you have no soul shard.
-- "Make demon macros" writes the same commands as real character macros
-- (UL Attack, UL Stop, UL Stay, UL Mode, UL Funnel, UL Demon, UL Control)
-- that you can drag onto any action bar; they're kept up to date afterwards.
--
-- Everything here is a secure button: Blizzard lets addons build and change
-- them only out of combat, so the bar is laid out (and the macros written)
-- out of combat, and anything asked for mid-fight waits until it's over.
-- Clicking them works in combat as normal.

local UC = UltimateCombat
local S = ns.Stock

local PREFIX = "UltimateWarlockDemonBar"

local M = {
    defaults = {
        enabled = true,
        size = 34,
        spacing = 4,
        petAbilities = true,     -- show the demon's own abilities (pet bar slots 4-7)
        summons = true,          -- show the summon row
        summonsInCombat = false, -- keep the summon row in combat too
        hideWithoutPet = true,   -- top row only while a demon is out
        attackMouseover = false, -- Attack goes for your mouseover first
        point = { "CENTER", "CENTER", 0, -200 },
    },
}

local bar, cmdRow, summonRow
local cmdButtons, petButtons, summonButtons = {}, {}, {}
local built = false
local pending = {}          -- things to do once the fight is over
local events = CreateFrame("Frame")

local ICONS = {
    attack = "Interface\\Icons\\Ability_GhoulFrenzy",
    stop = "Interface\\Icons\\Ability_Tracking",
    stay = "Interface\\Icons\\Spell_Nature_TimeStop",
    passive = "Interface\\Icons\\Ability_Seal",
    defensive = "Interface\\Icons\\Ability_Defend",
    aggressive = "Interface\\Icons\\Ability_Racial_BloodRage",
    funnel = "Interface\\Icons\\Spell_Shadow_LifeDrain",
}

local function Locked()
    return InCombatLockdown and InCombatLockdown() or false
end

-- Run now if out of combat, else once the fight is over (once per key).
local function OutOfCombat(key, fn)
    if Locked() then pending[key] = fn; return false end
    fn()
    return true
end

---------------------------------------------------------------------------
-- The commands (shared by the buttons and the macros)
---------------------------------------------------------------------------

local function SpellName(def)
    local _, name = S.Known(def)
    return name
end

local FUNNEL = { id = 755, names = { "Health Funnel" } }

local function AttackText()
    if M.db.attackMouseover then
        return "/petattack [@mouseover,harm,nodead][mod:shift,@focus,harm,nodead][]"
    end
    return "/petattack [mod:shift,@focus,harm,nodead][]"
end

local STOP_TEXT = "/petpassive [btn:2]\n/petfollow\n/stopattack"
local STAY_TEXT = "/petstay"
local MODE_TEXT = "/petpassive [btn:2]\n/petaggressive [btn:1,mod:shift]\n/petdefensive [btn:1,nomod]"

local function FunnelText()
    local n = SpellName(FUNNEL)
    return n and ("/cast [@pet,exists,nodead] " .. n) or nil
end

-- "/cast [mod:shift] Fel Domination" + "/cast Summon X" for one demon.
local function SummonText(name)
    local dom = SpellName(S.FEL_DOMINATION)
    if dom then return "/cast [mod:shift] " .. dom .. "\n/cast " .. name end
    return "/cast " .. name
end

-- The demon the "UL Demon" macro summons: the one picked on the Armor &
-- Demon tab, or the one you summoned last.
local function FavouriteDemon()
    local buffs = UC.modules.Buffs
    if buffs and buffs.WantedDemon and buffs.db then
        local d = buffs.WantedDemon()
        if d then return d end
    end
    return S.KnownDemons()[1]
end

-- Each demon's "do your thing" ability, by family (English names: the
-- [pet:...] condition and these spell names are what an English client uses).
local CONTROL_TEXT = "#showtooltip\n"
    .. "/cast [pet:Succubus,@mouseover,harm,nodead][pet:Succubus] Seduction; "
    .. "[pet:Felhunter,@mouseover,harm,nodead][pet:Felhunter] Spell Lock; "
    .. "[pet:Voidwalker] Torment; [pet:Felguard] Intercept; [pet:Imp] Fire Shield"

---------------------------------------------------------------------------
-- Buttons
---------------------------------------------------------------------------

local function Tooltip(self)
    if not self.tip and not self.petSlot and not self.spellID then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if self.petSlot then
        GameTooltip:SetPetAction(self.petSlot)
    elseif self.spellID and GameTooltip.SetSpellByID then
        GameTooltip:SetSpellByID(self.spellID)
        if self.extra then GameTooltip:AddLine(self.extra, 0.6, 0.85, 1, true) end
    else
        GameTooltip:AddLine(self.tipTitle or "", 1, 1, 1)
        if self.tip then GameTooltip:AddLine(self.tip, 1, 0.82, 0, true) end
    end
    GameTooltip:Show()
end

local function MakeButton(parent, name)
    local b = CreateFrame("Button", name, parent, "SecureActionButtonTemplate")
    b:RegisterForClicks("AnyUp", "AnyDown")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local border = b:CreateTexture(nil, "BACKGROUND")
    border:SetPoint("TOPLEFT", -2, 2)
    border:SetPoint("BOTTOMRIGHT", 2, -2)
    border:SetColorTexture(0.58, 0.51, 0.79, 1)
    b.border = border
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.label:SetPoint("BOTTOM", b, "BOTTOM", 0, 2)
    b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.count:SetPoint("BOTTOMRIGHT", -2, 2)
    -- a gold frame: "this one is active" (the current mode, the demon that's out)
    b.active = b:CreateTexture(nil, "OVERLAY")
    b.active:SetPoint("TOPLEFT", -3, 3)
    b.active:SetPoint("BOTTOMRIGHT", 3, -3)
    b.active:SetTexture("Interface\\Buttons\\CheckButtonHilight")
    b.active:SetBlendMode("ADD")
    b.active:Hide()
    b:SetScript("OnEnter", Tooltip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

local COMMANDS = { "attack", "stop", "stay", "mode", "funnel" }

local function CreateBar()
    bar = CreateFrame("Frame", PREFIX, UIParent)
    UC:MakeMovable(bar, M.db, function() return M.moving end)
    UC:AddMoverBackground(bar)
    cmdRow = CreateFrame("Frame", PREFIX .. "Commands", bar, "SecureHandlerStateTemplate")
    summonRow = CreateFrame("Frame", PREFIX .. "Summons", bar, "SecureHandlerStateTemplate")
    for _, key in ipairs(COMMANDS) do
        local b = MakeButton(cmdRow, PREFIX .. key:gsub("^%l", string.upper))
        b.key = key
        b:SetAttribute("type", "macro")
        cmdButtons[#cmdButtons + 1] = b
    end
    for slot = 4, 7 do
        local b = MakeButton(cmdRow, PREFIX .. "Pet" .. slot)
        b.petSlot = slot
        b:SetAttribute("type", "pet")
        b:SetAttribute("action", slot)
        petButtons[#petButtons + 1] = b
    end
    for i, d in ipairs(S.DEMONS) do
        local b = MakeButton(summonRow, PREFIX .. "Summon" .. i)
        b.demon = d
        b.spellID = d.id
        b:SetAttribute("type", "macro")
        summonButtons[#summonButtons + 1] = b
    end
end

-- What the pet bar says about a slot: name, texture, isActive, token name.
-- Two return orders are about:
--   new: name, texture, isToken, isActive, autoCastAllowed, autoCastEnabled, spellID
--   old: name, subtext, texture, isToken, isActive, autoCastAllowed, autoCastEnabled
-- (Forever's client hands back nil instead of false for isToken, so the order
-- is told apart by what the second value looks like, not by booleans.)
local function IsPath(v)
    return type(v) == "number" or (type(v) == "string" and v:find("\\", 1, true) ~= nil)
end

local function PetAction(slot)
    if not GetPetActionInfo then return end
    local r = { pcall(GetPetActionInfo, slot) }
    if not r[1] then return end
    local name = UC.Clean(r[2])
    if not name then return end -- empty slot
    local texture, isToken, isActive, spellID
    local a2, a3 = UC.Clean(r[3]), UC.Clean(r[4])
    if IsPath(a2) or a3 == true then
        -- new order (a2 is an icon, or a token like "PET_ATTACK_TEXTURE" with isToken = true)
        texture, isToken, isActive, spellID = a2, a3, r[5], r[8]
    else
        -- old order (a2 is the rank text, "" or "Rank 1")
        texture, isToken, isActive = a3, r[5], r[6]
    end
    texture, isActive, spellID = UC.Clean(texture), UC.Clean(isActive), UC.Clean(spellID)
    if isToken then
        return _G[name] or name, (type(texture) == "string" and _G[texture]) or texture, isActive, name
    end
    if not IsPath(texture) then
        -- no usable icon: ask the game by spell ID, then by name, then the demon's spellbook
        texture = (spellID and UC.GetSpellIcon(spellID)) or UC.GetSpellIcon(name)
        if not texture then
            local book = S.PetSpell({ name })
            texture = book and book.icon
        end
    end
    return name, texture, isActive, name
end

-- Which stance the demon is in: "passive", "defensive", "aggressive" or nil.
local function CurrentMode()
    for slot = 1, (NUM_PET_ACTION_SLOTS or 10) do
        local _, _, active, token = PetAction(slot)
        if active and token then
            if token == "PET_MODE_PASSIVE" then return "passive" end
            if token == "PET_MODE_DEFENSIVE" or token == "PET_MODE_DEFENSIVEASSIST" then return "defensive" end
            if token == "PET_MODE_AGGRESSIVE" or token == "PET_MODE_ASSIST" then return "aggressive" end
        end
    end
end

-- Secure part: attributes, which buttons exist, where they sit. Out of combat only.
local function Build()
    if Locked() then pending.build = Build; return end
    if not bar then CreateBar() end
    local db, Lt = M.db, UC.L
    local size, gap = db.size, db.spacing

    -- top row
    local x = 0
    local function Place(b, show)
        b:SetSize(size, size)
        b:ClearAllPoints()
        if show then
            b:SetPoint("TOPLEFT", cmdRow, "TOPLEFT", x, 0)
            b:Show()
            x = x + size + gap
        else
            b:Hide()
        end
    end
    for _, b in ipairs(cmdButtons) do
        local text
        if b.key == "attack" then text = AttackText()
        elseif b.key == "stop" then text = STOP_TEXT
        elseif b.key == "stay" then text = STAY_TEXT
        elseif b.key == "mode" then text = MODE_TEXT
        elseif b.key == "funnel" then text = FunnelText() end
        b:SetAttribute("macrotext", text)
        b.tipTitle = Lt["BAR_" .. b.key:upper()]
        b.tip = Lt["BAR_TIP_" .. b.key:upper()]
        if b.key == "funnel" then b.spellID, b.tip = 755, nil end
        Place(b, text ~= nil)
    end
    -- only the slots that hold something (the Imp starts with two abilities)
    for _, b in ipairs(petButtons) do Place(b, db.petAbilities and PetAction(b.petSlot) ~= nil) end
    local topWidth = math.max(size, x - gap)
    cmdRow:SetSize(topWidth, size)

    -- bottom row
    x = 0
    local known = {}
    for _, d in ipairs(S.KnownDemons()) do known[d.def.key] = d end
    for _, b in ipairs(summonButtons) do
        local d = known[b.demon.key]
        b:SetSize(size, size)
        b:ClearAllPoints()
        if d and db.summons then
            b:SetAttribute("macrotext", SummonText(d.name))
            b.icon:SetTexture(d.icon or UC.GetSpellIcon(b.demon.id))
            b.summonName = d.name
            b.extra = SpellName(S.FEL_DOMINATION) and Lt.BAR_TIP_FELDOM or nil
            b:SetPoint("TOPLEFT", summonRow, "TOPLEFT", x, 0)
            b:Show()
            x = x + size + gap
        else
            b:SetAttribute("macrotext", nil)
            b.summonName = nil
            b:Hide()
        end
    end
    local bottomWidth = math.max(size, x - gap)
    summonRow:SetSize(bottomWidth, size)

    -- who shows when (the game's own secure "visibility" drivers)
    UnregisterStateDriver(cmdRow, "visibility")
    UnregisterStateDriver(summonRow, "visibility")
    if db.hideWithoutPet then RegisterStateDriver(cmdRow, "visibility", "[nopet] hide; show")
    else cmdRow:Show() end
    if not db.summons or x == 0 then
        summonRow:Hide()
    elseif not db.summonsInCombat then
        RegisterStateDriver(summonRow, "visibility", "[combat] hide; show")
    else
        summonRow:Show()
    end

    cmdRow:ClearAllPoints()
    cmdRow:SetPoint("TOP", bar, "TOP", 0, 0)
    summonRow:ClearAllPoints()
    summonRow:SetPoint("TOP", cmdRow, "BOTTOM", 0, -gap - 4)
    bar:SetSize(math.max(topWidth, bottomWidth), size * 2 + gap + 4)
    built = true
    M:Refresh()
end

-- Looks only (icons, counts, the active frame): fine in combat too.
function M:Refresh()
    if not built then return end
    local Lt = UC.L
    local mode = CurrentMode()
    for _, b in ipairs(cmdButtons) do
        if b.key == "mode" then
            b.icon:SetTexture(ICONS[mode or "defensive"])
            b.active:SetShown(false)
            b.label:SetText(mode and Lt["BAR_MODE_" .. mode:upper()] or "")
        elseif b.key == "funnel" then
            b.icon:SetTexture(UC.GetSpellIcon(755) or ICONS.funnel)
        else
            b.icon:SetTexture(ICONS[b.key])
        end
        b.icon:SetDesaturated(not S.HasPet())
    end
    for _, b in ipairs(petButtons) do
        -- (an ability's "active" flag is just its autocast; no gold frame for that)
        local name, texture = PetAction(b.petSlot)
        b.icon:SetTexture(texture or nil)
        b.icon:SetAlpha(texture and 1 or 0)
        b.border:SetAlpha(name and 1 or 0.2) -- emptied mid-fight: a faint outline until it's over
        b.active:Hide()
        b.petName = name
    end
    local shards = S.Count().shard
    local family = UC.Clean(UnitCreatureFamily and UnitCreatureFamily("pet"))
    for _, b in ipairs(summonButtons) do
        if b.summonName then
            local noShard = b.demon.shard and shards <= 0
            b.icon:SetDesaturated(noShard)
            b.count:SetText(b.demon.shard and tostring(shards) or "")
            local out = S.HasPet() and family and b.summonName:lower():find(family:lower(), 1, true) ~= nil
            b.active:SetShown(out and true or false)
        end
    end
end

---------------------------------------------------------------------------
-- Real macros you can drag onto your bars
---------------------------------------------------------------------------

local MACRO_ICON = {
    ["UL Attack"] = "Ability_GhoulFrenzy", ["UL Stop"] = "Ability_Tracking",
    ["UL Stay"] = "Spell_Nature_TimeStop", ["UL Mode"] = "Ability_Defend",
    ["UL Funnel"] = "INV_Misc_QuestionMark", ["UL Demon"] = "INV_Misc_QuestionMark",
    ["UL Control"] = "INV_Misc_QuestionMark",
}

-- name -> body, in order. Leaves out what you can't cast yet.
local function MacroList()
    local list = {
        { "UL Attack", AttackText() },
        { "UL Stop", STOP_TEXT },
        { "UL Stay", STAY_TEXT },
        { "UL Mode", MODE_TEXT },
    }
    local funnel = FunnelText()
    if funnel then list[#list + 1] = { "UL Funnel", "#showtooltip\n" .. funnel } end
    local demon = FavouriteDemon()
    if demon then list[#list + 1] = { "UL Demon", "#showtooltip " .. demon.name .. "\n" .. SummonText(demon.name) } end
    list[#list + 1] = { "UL Control", CONTROL_TEXT }
    return list
end
M.MacroList = MacroList

local function WriteMacro(name, body, create)
    local index = GetMacroIndexByName and GetMacroIndexByName(name) or 0
    local icon = MACRO_ICON[name] or "INV_Misc_QuestionMark"
    if index and index > 0 then
        local _, _, oldBody = GetMacroInfo(index)
        if oldBody ~= body then
            if not pcall(EditMacro, index, name, icon, body) then pcall(EditMacro, index, name, 134400, body) end
        end
        return "kept"
    end
    if not create then return end
    local _, perChar = GetNumMacros()
    if (perChar or 0) >= (MAX_CHARACTER_MACROS or 18) then return "full" end
    local ok = pcall(CreateMacro, name, icon, body, true)
    if not ok then ok = pcall(CreateMacro, name, 134400, body, true) end
    return ok and "made" or "failed"
end

-- "Make demon macros" button and /ulock macros.
function M:MakeMacros()
    local Lt = UC.L
    if Locked() then UC:Print(Lt.MACROS_COMBAT); return end
    if not CreateMacro then return end
    local made, kept, full = 0, 0, false
    for _, m in ipairs(MacroList()) do
        local r = WriteMacro(m[1], m[2], true)
        if r == "made" then made = made + 1
        elseif r == "kept" then kept = kept + 1
        elseif r == "full" then full = true end
    end
    UC:Print(string.format(Lt.MACROS_DONE, made, kept))
    if full then UC:Print(Lt.MACROS_FULL) end
    if ShowMacroFrame and (made > 0 or kept > 0) then pcall(ShowMacroFrame) end
end

-- Keep the macros you already made in step (new demon learned, Fel
-- Domination learned, another favourite demon...). Never makes new ones.
local function UpdateMacros()
    if not GetMacroIndexByName then return end
    for _, m in ipairs(MacroList()) do WriteMacro(m[1], m[2], false) end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local accum = 0
local function OnUpdate(_, dt)
    accum = accum + dt
    if accum < 0.5 then return end
    accum = 0
    M:Refresh()
end

events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
        local jobs = pending
        pending = {}
        for _, fn in pairs(jobs) do fn() end
    elseif event == "SPELLS_CHANGED" or event == "LEARNED_SPELL_IN_TAB" then
        OutOfCombat("build", Build)
        OutOfCombat("macros", UpdateMacros)
    elseif event == "UNIT_PET" or event == "PET_BAR_UPDATE" then
        -- another demon, other abilities: lay the top row out again
        OutOfCombat("build", Build)
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        -- a summon changes the favourite demon for "UL Demon"
        OutOfCombat("macros", UpdateMacros)
    end
    M:Refresh()
end)

-- /ulock bar
function M:Report()
    local Lt = UC.L
    if not self.enabled then UC:Print(Lt.BAR_OFF); return end
    local names = {}
    for _, d in ipairs(S.KnownDemons()) do names[#names + 1] = d.name end
    UC:Print(string.format(Lt.BAR_REPORT, #names > 0 and table.concat(names, ", ") or Lt.BUFF_NONE_KNOWN))
    UC:Print(Lt.BAR_MACRO_HINT)
end

function M:ApplySettings() OutOfCombat("build", Build) end

function M:Enable()
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:RegisterEvent("SPELLS_CHANGED")
    pcall(events.RegisterEvent, events, "PET_BAR_UPDATE")
    pcall(events.RegisterUnitEvent, events, "UNIT_PET", "player")
    pcall(events.RegisterEvent, events, "BAG_UPDATE_DELAYED")
    events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    OutOfCombat("build", function()
        Build()
        bar:Show()
        bar:SetScript("OnUpdate", OnUpdate)
    end)
end

function M:Disable()
    events:UnregisterAllEvents()
    pending = {}
    local function Off()
        if bar then
            bar:SetScript("OnUpdate", nil)
            bar:Hide()
        end
    end
    if Locked() then
        -- the bar holds secure buttons: hide it once the fight is over
        local f = CreateFrame("Frame")
        f:RegisterEvent("PLAYER_REGEN_ENABLED")
        f:SetScript("OnEvent", function(self)
            self:UnregisterAllEvents()
            if not M.enabled then Off() end
        end)
    else
        Off()
    end
end

function M:SetMoving(on)
    if not self.enabled then self.moving = false; return end
    self.moving = on and true or false
    self:SetLocked(UC.db.locked)
end

function M:SetLocked(locked)
    if not bar then return end
    locked = locked and not self.moving
    if Locked() then return end
    UC:ApplyLock(bar, locked)
end

UC:RegisterModule("DemonBar", M, "WARLOCK")
end)
