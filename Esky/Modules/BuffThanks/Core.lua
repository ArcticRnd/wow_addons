local _, Esky = ... Esky:AddFile("BuffThanks", function(...) -- Buff Thanks: Core
-- Notices when someone outside your party or raid buffs you, and thanks them.
--
-- How it spots the caster:
--  * UNIT_AURA on "player": each new helpful aura carries a sourceUnit (a unit
--    token such as "target" or "nameplate7"). If that unit is another player who
--    isn't in your group, they're a kind stranger.
--  * No combat log: registering it is forbidden on Midnight-era clients.
--
-- Midnight (12.x) notes:
--  * Aura contents and unit identity can be "secret" in combat. We check every
--    value with issecretvalue() and quietly skip anything we can't read.
--  * Some clients only let Blizzard's own code emote or chat, so the popup's
--    Thank button is a secure macro button (always allowed), and the opt in
--    automatic emote switches itself off the first time the game blocks it.
--  * Addons can't send chat during chat lockdown (M+ runs, PvP matches, boss
--    encounters). The popup stays up so you can thank them once it lifts.
--  * DoEmote is deprecated in 12.0, so we use C_ChatInfo.PerformEmote when it exists.

local ADDON, ns = ...

local issecret = issecretvalue or function() return false end
local GOLD = "|cffffd100"
ns.GOLD = GOLD
ns.PREFIX = GOLD .. "Buff Thanks:|r "

local function Print(msg) print(ns.PREFIX .. msg) end
ns.Print = Print

local db

-- /bth debug: chatter about everything the addon sees and decides
local function Dbg(msg)
    if db and db.debug then print("|cff9d9d9d[Buff Thanks debug]|r " .. msg) end
end
ns.Dbg = Dbg

local IS_RETAIL = WOW_PROJECT_ID == WOW_PROJECT_MAINLINE

-- "Bob" or "Bob-OtherRealm". WoW Forever hands back a surname where retail puts
-- the realm, and isn't cross realm, so there we just use the first name.
local function FullName(name, realm)
    if IS_RETAIL and realm and realm ~= "" then
        return name .. "-" .. realm:gsub("[%s%-]", "")
    end
    return name
end
ns.FullName = FullName

-------------------------------------------------------------------------------
-- Saved settings
-------------------------------------------------------------------------------

ns.DEFAULTS = {
    enabled        = true,
    mode           = "auto",          -- ask (popup with a Thank button) | auto (emote by itself) | note (just tell me)
    defaultMessage = "/thank <name>",
    throttleMins   = 5,               -- don't thank the same person again within this many minutes
    waitForCombat  = true,            -- hold thanks until you're out of combat
    thankGroup     = false,           -- also thank party/raid members
    chatNote       = true,            -- print "Thanked Bob for Fortitude" in your chat
    toastSound     = true,
    toastSeconds   = 30,
    showMinimap    = true,
    debug          = false,
    rules          = {},              -- [spellName] = { msg = "...", skip = true/false }
    seen           = {},              -- [spellName] = { icon = id, count = n, last = time() }
}

local function ApplyDefaults(target, defaults)
    for k, v in pairs(defaults) do
        if target[k] == nil then
            target[k] = (type(v) == "table") and CopyTable(v) or v
        end
    end
end

-- Returns false if the call errored or any return value is secret,
-- otherwise true followed by the real return values.
local function CheckResults(ok, ...)
    if not ok then return false end
    for i = 1, select("#", ...) do
        if issecret((select(i, ...))) then return false end
    end
    return true, ...
end

local function SafeCall(fn, ...)
    if not fn then return false end
    return CheckResults(pcall(fn, ...))
end

local function Readable(...)
    for i = 1, select("#", ...) do
        if issecret((select(i, ...))) then return false end
    end
    return true
end

-------------------------------------------------------------------------------
-- Spell helpers (C_Spell on new clients, GetSpellInfo on old ones)
-------------------------------------------------------------------------------

function ns.SpellInfo(spell)
    if not spell then return end
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, spell)
        if ok and type(info) == "table" and Readable(info.name) then
            return info.name, info.iconID
        end
    end
    if GetSpellInfo then
        local ok, name, _, icon = SafeCall(GetSpellInfo, spell)
        if ok and name then return name, icon end
    end
end

-------------------------------------------------------------------------------
-- Turning a message template into something we can send
--
--   /thank <name>          -> the THANK emote at the caster (any emote works: /bow, /cheer...)
--   /thank                 -> the emote with no target
--   /w Cheers for the <spell>!   -> whisper to the caster (whispers always go to the caster)
--   /e tips hat to <name>  -> custom emote
--   /s Ta <name>!          -> say (outside instances this needs a click, so it uses the popup)
--   anything without a /   -> whispered to the caster
--
-- <name> is the caster, <spell> is the buff.
-------------------------------------------------------------------------------

local WHISPER = { w = true, whisper = true, t = true, tell = true, send = true }
local SAY     = { s = true, say = true }
local YELL    = { y = true, yell = true, sh = true, shout = true }
local EMOTE   = { e = true, em = true, emote = true, me = true }

local emoteCache
local function LookupEmote(cmd)
    cmd = cmd:lower()
    if not emoteCache then
        emoteCache = {}
        -- Blizzard's localised emote slash commands: EMOTE12_CMD1 = "/thank", EMOTE12_TOKEN = "THANK"
        for i = 1, (MAXEMOTEINDEX or 1000) do
            local token = _G["EMOTE" .. i .. "_TOKEN"]
            if token then
                for j = 1, 10 do
                    local c = _G["EMOTE" .. i .. "_CMD" .. j]
                    if not c then break end
                    emoteCache[c:lower()] = token
                end
            end
        end
    end
    if emoteCache[cmd] then return emoteCache[cmd] end
    if hash_EmoteTokenList and hash_EmoteTokenList[cmd:upper()] then
        return hash_EmoteTokenList[cmd:upper()]
    end
    if cmd == "/thank" or cmd == "/thanks" or cmd == "/ty" or cmd == "/thankyou" then return "THANK" end
    return cmd:sub(2):upper() -- most tokens match the command anyway (/bow -> BOW)
end

local function Fill(text, name, spell)
    text = text:gsub("<[Nn][Aa][Mm][Ee]>", function() return name end)
    text = text:gsub("<[Ss][Pp][Ee][Ll][Ll]>", function() return spell end)
    return text
end

local function ShortName(fullName)
    return fullName:match("^([^%-]+)") or fullName
end
ns.ShortName = ShortName

function ns.BuildAction(template, fullName, spell)
    local short = ShortName(fullName)
    template = strtrim(template or "")
    if template == "" then template = strtrim(db.defaultMessage or "") end
    if template == "" then template = "/thank <name>" end

    local cmd, rest = template:match("^/(%S+)%s*(.*)$")
    if not cmd then
        return { kind = "chat", chatType = "WHISPER", target = fullName, text = Fill(template, short, spell) }
    end
    cmd = cmd:lower()

    local chatType
    if WHISPER[cmd] then
        chatType = "WHISPER"
        -- "/w <name> ta!" or "/w Bob ta!": whispers always go to the caster, so drop the name
        rest = rest:gsub("^<[Nn][Aa][Mm][Ee]>%s*", "")
    elseif SAY[cmd] then chatType = "SAY"
    elseif YELL[cmd] then chatType = "YELL"
    elseif EMOTE[cmd] then chatType = "EMOTE"
    end

    if chatType then
        local text = Fill(rest, short, spell)
        if text == "" then -- nothing to say, so fall back to a plain /thank
            return { kind = "emote", token = "THANK", target = fullName, label = "/thank" }
        end
        local a = { kind = "chat", chatType = chatType, target = (chatType == "WHISPER") and fullName or nil, text = text }
        a.needsClick = (chatType == "SAY" or chatType == "YELL") and not IsInInstance()
        return a
    end

    return { kind = "emote", token = LookupEmote("/" .. cmd), target = (rest ~= "") and fullName or nil, label = "/" .. cmd }
end

function ns.DescribeAction(a)
    if a.kind == "emote" then
        return a.label .. (a.target and (" " .. ShortName(a.target)) or "")
    elseif a.chatType == "WHISPER" then
        return "whisper " .. ShortName(a.target) .. ": " .. a.text
    elseif a.chatType == "EMOTE" then
        return "/e " .. a.text
    end
    return "/" .. a.chatType:lower() .. " " .. a.text
end

-------------------------------------------------------------------------------
-- Sending
-------------------------------------------------------------------------------

local function ChatLocked()
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown then
        local ok, locked = pcall(C_ChatInfo.InChatMessagingLockdown)
        if ok and locked then return true end
    end
    return false
end

local function InCombat()
    return InCombatLockdown() or UnitAffectingCombat("player")
end

function ns.CanSendNow()
    if ChatLocked() then return false end
    if db.waitForCombat and InCombat() then return false end
    return true
end

local function SendChat(text, chatType, target)
    if C_ChatInfo and C_ChatInfo.SendChatMessage then
        return pcall(C_ChatInfo.SendChatMessage, text, chatType, nil, target)
    end
    return pcall(SendChatMessage, text, chatType, nil, target)
end

-- Returns ok (the call didn't error) and restricted (the client said no)
local function PerformEmote(token, target)
    local fn = (C_ChatInfo and C_ChatInfo.PerformEmote) or DoEmote
    if not fn then return false end
    local ok, restricted = pcall(fn, token, target)
    return ok, (restricted == true)
end

local function Execute(entry)
    local a = entry.action
    if entry.test then
        Print("|cff80c0ff(test)|r would " .. ns.DescribeAction(a))
        return
    end
    local ok, restricted
    if a.kind == "emote" then
        ok, restricted = PerformEmote(a.token, entry.emoteTarget or a.target)
    else
        ok = SendChat(a.text, a.chatType, a.target)
    end
    if ok and not restricted then ns.NoteThanked(entry) end
    return ok and not restricted
end

function ns.NoteThanked(entry)
    if db.chatNote and not entry.test then
        Print("thanked " .. ShortName(entry.name) .. " for " .. entry.spell .. ".")
    end
end

-- The same message as a macro line, for the secure Thank button. The game runs
-- it exactly as if you'd typed it, which is always allowed.
function ns.MacroText(a)
    local function clean(t) return (t:gsub("[\r\n|]", " ")) end
    local line
    if a.kind == "emote" then
        line = a.label .. (a.target and (" " .. a.target) or "")
    elseif a.chatType == "WHISPER" then
        line = "/w " .. a.target .. " " .. clean(a.text)
    elseif a.chatType == "EMOTE" then
        line = "/e " .. clean(a.text)
    elseif a.chatType == "YELL" then
        line = "/y " .. clean(a.text)
    else
        line = "/s " .. clean(a.text)
    end
    return line:sub(1, 255)
end

-- Automatic emotes (opt in)
--
-- Plain addon code calling PerformEmote/DoEmote works on some clients (WoW
-- Forever addons such as BuffTap do it outdoors, solo, out of combat), but other
-- clients treat it as a Blizzard-only action and throw the "blocked from an
-- action only available to the Blizzard UI" popup. So automatic thanks are
-- emote only, outdoors only, never in combat, and the first time the game
-- blocks us we switch them off for good on this client and fall back to the
-- popup, whose Thank button is a secure macro button and always allowed.

local lastAuto -- the entry we just tried, so a block can hand it to the popup

function ns.AutoAllowed(entry)
    if db.mode ~= "auto" then return false, "mode is " .. tostring(db.mode) end
    if db.autoBlocked then return false, "the game blocked automatic emotes earlier (/bth unblock)" end
    if entry.action.kind ~= "emote" then return false, "message isn't an emote (whispers and /say use the button)" end
    if IsInInstance() then return false, "you're in an instance" end
    if InCombat() then return false, "you're in combat" end
    if ChatLocked() then return false, "chat is locked" end
    if not entry.unit then return false, "no live unit for the caster, so the emote might miss" end
    return true
end

-- Aim the emote at the live unit when we still have one that matches, like
-- BuffTap does; otherwise use the name.
local function EmoteTarget(entry)
    if not entry.action.target then return nil end
    local unit = entry.unit
    if unit then
        local ok, name, realm = SafeCall(UnitName, unit)
        if ok and name and FullName(name, realm) == entry.name then return unit end
    end
    return entry.action.target
end

-- Only blame the automatic emote if we'd just tried one
function ns.OnActionBlocked(fn)
    if db.autoBlocked or not lastAuto then return end
    db.autoBlocked = true
    db.autoBlockedBy = tostring(fn or "?")
    if db.mode == "auto" then db.mode = "ask" end
    Print("this client doesn't let addons emote on their own, so automatic thanks are off for good here. " ..
        "You'll get the Thank button popup instead (it's always allowed). Sorry about Blizzard's popup!")
    if lastAuto then ns.ShowToast(lastAuto) lastAuto = nil end
    if ns.RefreshConfig then ns.RefreshConfig() end
end

-- Popups held back while you're in combat, shown when it ends
local held = {}
local HOLD_EXPIRE = 300 -- "thanks for that buff ten minutes ago" is just weird

local function Route(entry)
    if db.mode == "note" then
        Print(ShortName(entry.name) .. " buffed you with " .. entry.spell .. ". Say ta! (" .. ns.DescribeAction(entry.action) .. ")")
        return
    end
    if not entry.test and (InCombatLockdown() or (db.waitForCombat and InCombat())) then
        entry.held = GetTime()
        table.insert(held, entry)
        return
    end
    if entry.test and db.mode == "auto" and entry.action.kind == "emote" then
        Print("|cff80c0ff(test)|r would automatically " .. ns.DescribeAction(entry.action))
        return
    end
    local allowed, why = ns.AutoAllowed(entry)
    if db.mode == "auto" and not allowed then Dbg("no auto emote: " .. why .. ". Showing the popup.") end
    if allowed then
        entry.emoteTarget = EmoteTarget(entry)
        Dbg("auto emote " .. entry.action.token .. " at " .. tostring(entry.emoteTarget))
        lastAuto = entry
        local sent = Execute(entry)
        C_Timer.After(1, function() if lastAuto == entry then lastAuto = nil end end)
        if sent then return end
        Dbg("the game refused the emote, showing the popup instead")
    end
    ns.ShowToast(entry)
end

local function ShowHeld()
    local now, list = GetTime(), held
    held = {}
    for _, entry in ipairs(list) do
        if now - entry.held <= HOLD_EXPIRE then Route(entry) end
    end
end

-------------------------------------------------------------------------------
-- Deciding whether to thank someone
-------------------------------------------------------------------------------

local lastThanked = {}  -- [fullName] = GetTime() of the last thanks (or prompt)
local pending = {}      -- [fullName] = { spells = { {name, icon}, ... } }, collected for a moment

function ns.GetRule(spell)
    return db.rules[spell]
end

local function NoteSeen(spell, icon)
    local s = db.seen[spell]
    if not s then
        s = { count = 0 }
        db.seen[spell] = s
    end
    s.icon = icon or s.icon
    s.count = s.count + 1
    s.last = time()
end

local function Decide(fullName)
    local p = pending[fullName]
    pending[fullName] = nil
    if not p or not db.enabled then return end

    -- Pick the buff to thank for: one with its own message wins, skipped ones never count
    local chosen, chosenRule
    for _, s in ipairs(p.spells) do
        if not p.test then NoteSeen(s.name, s.icon) end
        local rule = db.rules[s.name]
        if not (rule and rule.skip) then
            if rule and rule.msg and strtrim(rule.msg) ~= "" and not (chosenRule and chosenRule.msg) then
                chosen, chosenRule = s, rule
            elseif not chosen then
                chosen = s
            end
        end
    end
    if ns.RefreshConfig then ns.RefreshConfig() end
    if not chosen then Dbg("every buff from " .. ShortName(fullName) .. " is set to Skip") return end

    local now = GetTime()
    if lastThanked[fullName] and now - lastThanked[fullName] < db.throttleMins * 60 then
        Dbg(ShortName(fullName) .. " was thanked recently, skipping")
        return
    end
    lastThanked[fullName] = now

    local entry = {
        name   = fullName,
        spell  = chosen.name,
        icon   = chosen.icon,
        action = ns.BuildAction(chosenRule and chosenRule.msg, fullName, chosen.name),
        test   = p.test,
        unit   = p.unit,
    }

    Route(entry)
end

-- Several buffs from one person often land together (Fort + Shadow Prot, say),
-- so collect for a moment and thank once.
function ns.OnBuff(name, realm, spell, icon, test, unit)
    if not db or not db.enabled or not name or not spell then return end
    local fullName = FullName(name, realm)
    local p = pending[fullName]
    if p and unit and not p.unit then p.unit = unit end
    if not p then
        p = { spells = {}, test = test, unit = unit }
        if not test then Dbg("kind stranger: " .. fullName .. " (" .. (unit or "no live unit") .. ") gave you " .. spell) end
        pending[fullName] = p
        C_Timer.After(0.5, function() Decide(fullName) end)
    end
    for _, s in ipairs(p.spells) do
        if s.name == spell then return end
    end
    table.insert(p.spells, { name = spell, icon = icon })
end

function ns.ResetThrottle()
    wipe(lastThanked)
end

-------------------------------------------------------------------------------
-- Is this unit a kind stranger?
-------------------------------------------------------------------------------

local function UnitInMyGroup(unit)
    local ok1, inParty = SafeCall(UnitInParty, unit)
    local ok2, inRaid = SafeCall(UnitInRaid, unit)
    return (ok1 and inParty) or (ok2 and inRaid ~= nil and inRaid ~= false)
end

-- Returns true if it passed the buff on, or false plus a reason
local function CheckCaster(unit, spell, icon)
    local ok, exists = SafeCall(UnitExists, unit)
    if not ok or not exists then return false, unit .. " isn't around any more" end
    local okP, isPlayer = SafeCall(UnitIsPlayer, unit)
    if not okP then return false, "caster details hidden (secret)" end
    if not isPlayer then return false, "caster isn't a player" end
    local okSelf, isSelf = SafeCall(UnitIsUnit, unit, "player")
    if not okSelf or isSelf then return false, "you cast it yourself" end
    if not db.thankGroup and UnitInMyGroup(unit) then return false, "caster is in your group" end
    local okN, name, realm = SafeCall(UnitName, unit)
    if not okN or not name or name == UNKNOWNOBJECT then return false, "caster's name not readable yet" end
    ns.OnBuff(name, realm, spell, icon, nil, unit)
    return true
end

-------------------------------------------------------------------------------
-- When the buff doesn't say who cast it (no target, mouseover or nameplate on
-- them), ask for the caster's GUID and go looking for a unit that matches.
-- Same trick BuffTap uses. We keep looking for 10 seconds, then fall back to
-- the name and the popup.
-------------------------------------------------------------------------------

local LOOK_FOR = 10
local hunting = {}  -- [guid] = { spell, icon, expires }
local huntTicker

local function UnitForGUID(guid)
    if UnitTokenFromGUID then
        local ok, token = SafeCall(UnitTokenFromGUID, guid)
        if ok and token then return token end
    end
    for _, u in ipairs({ "target", "mouseover", "focus", "softfriend" }) do
        local ok, g = SafeCall(UnitGUID, u)
        if ok and g == guid then return u end
    end
    if C_NamePlate and C_NamePlate.GetNamePlates then
        local okP, plates = pcall(C_NamePlate.GetNamePlates)
        if okP and type(plates) == "table" then
            for _, plate in ipairs(plates) do
                local u = plate.namePlateUnitToken
                if u then
                    local ok, g = SafeCall(UnitGUID, u)
                    if ok and g == guid then return u end
                end
            end
        end
    end
end

local function GUIDInGroup(guid)
    if IsGUIDInGroup then
        local ok, inGroup = SafeCall(IsGUIDInGroup, guid)
        if ok then return inGroup end
    end
    return false
end

local function GiveUpHunt(guid, h)
    hunting[guid] = nil
    if not GetPlayerInfoByGUID then
        Dbg("couldn't find who cast " .. h.spell .. " (no live unit, no name lookup)")
        return
    end
    local ok, _, _, _, _, _, name, realm = SafeCall(GetPlayerInfoByGUID, guid)
    if not ok or not name or name == "" then
        Dbg("couldn't find who cast " .. h.spell .. " (name unknown)")
        return
    end
    Dbg("never spotted " .. name .. " in person, going by name")
    ns.OnBuff(name, realm, h.spell, h.icon)
end

local function Hunt()
    local now = GetTime()
    for guid, h in pairs(hunting) do
        local unit = UnitForGUID(guid)
        if unit then
            hunting[guid] = nil
            Dbg("found the caster of " .. h.spell .. " as " .. unit)
            local passed, why = CheckCaster(unit, h.spell, h.icon)
            if not passed then Dbg("not thanking: " .. why) end
        elseif now > h.expires then
            GiveUpHunt(guid, h)
        end
    end
    if not next(hunting) and huntTicker then
        huntTicker:Cancel()
        huntTicker = nil
    end
end
ns.Hunt = Hunt

local function CasterGUID(aura)
    if not (C_UnitAuras and C_UnitAuras.GetAuraCasterGUID) then return nil end
    if not aura.auraInstanceID or not Readable(aura.auraInstanceID) then return nil end
    local ok, guid = SafeCall(C_UnitAuras.GetAuraCasterGUID, "player", aura.auraInstanceID)
    if ok and type(guid) == "string" and guid ~= "" then return guid end
end

local function HandleAura(aura)
    if type(aura) ~= "table" then return end
    local ok, err = pcall(function()
        if not Readable(aura.isHelpful, aura.name) then
            Dbg("a buff arrived but its details are hidden (secret)")
            return
        end
        if aura.isHelpful == false or not aura.name then return end
        local spell = aura.name
        local icon = Readable(aura.icon) and aura.icon or nil
        local src = Readable(aura.sourceUnit) and aura.sourceUnit or nil
        if src == "player" or src == "pet" or src == "vehicle" then return end -- your own

        local guid = CasterGUID(aura)
        local myGUID = UnitGUID("player")
        if guid and guid == myGUID then return end
        Dbg("new buff " .. spell .. ", source unit: " .. (src or "none") .. ", caster GUID: " .. (guid and "yes" or "none"))

        if src then
            local passed, why = CheckCaster(src, spell, icon)
            if passed or not guid then
                if not passed then Dbg("not thanking: " .. why) end
                return
            end
        end
        if not guid then
            Dbg("no idea who cast " .. spell .. ", can't thank them")
            return
        end
        if not guid:match("^Player%-") then
            Dbg("caster isn't a player")
            return
        end
        if not db.thankGroup and GUIDInGroup(guid) then
            Dbg("caster is in your group")
            return
        end
        local unit = UnitForGUID(guid)
        if unit then
            local passed, why = CheckCaster(unit, spell, icon)
            if not passed then Dbg("not thanking: " .. why) end
            return
        end
        Dbg("looking for the caster of " .. spell .. " for " .. LOOK_FOR .. "s (target, mouseover or nameplate them to help)")
        hunting[guid] = { spell = spell, icon = icon, expires = GetTime() + LOOK_FOR }
        if not huntTicker then huntTicker = C_Timer.NewTicker(1, Hunt) end
    end)
    if not ok then Dbg("error reading a buff: " .. tostring(err)) end
    return ok
end

-------------------------------------------------------------------------------
-- Aura scanning, for clients whose UNIT_AURA has no update info
-------------------------------------------------------------------------------

local known = {} -- [aura key] = true

local function GetBuff(i)
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
        return ok and a or nil
    end
    if UnitBuff then
        local name, icon, _, _, _, expires, source = UnitBuff("player", i)
        if name then
            return { name = name, icon = icon, expirationTime = expires, sourceUnit = source, isHelpful = true }
        end
    end
end

local function AuraKey(a)
    if a.auraInstanceID and Readable(a.auraInstanceID) then return a.auraInstanceID end
    if Readable(a.name, a.sourceUnit, a.expirationTime) then
        return tostring(a.name) .. ":" .. tostring(a.sourceUnit) .. ":" .. tostring(a.expirationTime)
    end
end

local function FullScan(seedOnly)
    local fresh = {}
    for i = 1, 40 do
        local a = GetBuff(i)
        if not a then break end
        local key = AuraKey(a)
        if key then
            fresh[key] = true
            if not seedOnly and not known[key] then HandleAura(a) end
        end
    end
    known = fresh
end

local function OnUnitAura(unit, info)
    if unit ~= "player" or not db or not db.enabled then return end
    if type(info) == "table" then
        if info.isFullUpdate then
            FullScan(true) -- a full refresh isn't anyone buffing us, just resync
        elseif info.addedAuras then
            for _, a in ipairs(info.addedAuras) do HandleAura(a) end
        end
    else
        FullScan(false)
    end
end

-- No combat log. Midnight-era clients (WoW Forever included) throw Blizzard's
-- "blocked from an action only available to the Blizzard UI" popup the moment
-- an addon even registers COMBAT_LOG_EVENT_UNFILTERED, and pcall can't stop it.
-- That's what bit version 1.0.0. Buffs are spotted from UNIT_AURA only.

local playerGUID

-------------------------------------------------------------------------------
-- Test: pretend your target (or a made up stranger) just buffed you
-------------------------------------------------------------------------------

function ns.Test()
    local name, realm = "Testy McBuffface", nil
    if UnitExists("target") and UnitIsPlayer("target") and not UnitIsUnit("target", "player") then
        local ok, n, r = SafeCall(UnitName, "target")
        if ok and n then name, realm = n, r end
    end
    local spell, icon
    for s, rule in pairs(db.rules) do
        if not rule.skip then spell = s break end
    end
    spell = spell or ns.SpellInfo(1243) or "Power Word: Fortitude"
    icon = (db.seen[spell] and db.seen[spell].icon) or select(2, ns.SpellInfo(spell)) or 135987
    local full = realm and realm ~= "" and (name .. "-" .. realm) or name
    lastThanked[full] = nil
    Print("|cff80c0ff(test)|r pretending " .. name .. " just gave you " .. spell .. ". Nothing actually gets sent.")
    ns.OnBuff(name, realm, spell, icon, true)
    -- tests shouldn't eat the real throttle
    C_Timer.After(1, function() lastThanked[full] = nil end)
end

-------------------------------------------------------------------------------
-- Options
-------------------------------------------------------------------------------

function ns.SetOption(key, value)
    db[key] = value
    if key == "enabled" or key == "showMinimap" then
        if ns.UpdateMinimapButton then ns.UpdateMinimapButton() end
    end
    if key == "enabled" and value then FullScan(true) end
    if ns.RefreshConfig then ns.RefreshConfig() end
end

-------------------------------------------------------------------------------
-- Events
-------------------------------------------------------------------------------

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("UNIT_AURA")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:RegisterEvent("ADDON_ACTION_FORBIDDEN")
f:RegisterEvent("ADDON_ACTION_BLOCKED")
f:RegisterEvent("NAME_PLATE_UNIT_ADDED")
f:RegisterEvent("PLAYER_TARGET_CHANGED")
f:RegisterEvent("UPDATE_MOUSEOVER_UNIT")

f:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "UNIT_AURA" then
        OnUnitAura(arg1, arg2)

    elseif event == "NAME_PLATE_UNIT_ADDED" or event == "PLAYER_TARGET_CHANGED" or event == "UPDATE_MOUSEOVER_UNIT" then
        if next(hunting) then Hunt() end

    elseif event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        BuffThanksDB = BuffThanksDB or {}
        db = BuffThanksDB
        ApplyDefaults(db, ns.DEFAULTS)
        if db.mode ~= "ask" and db.mode ~= "note" and db.mode ~= "auto" then db.mode = "ask" end
        -- 1.2.0 could wrongly blame the emote for a block; only trust 1.2.1+ verdicts
        if db.autoBlocked and db.autoBlockedBy == nil then db.autoBlocked = nil end
        -- 1.1.0 forced everyone onto the popup; auto is back, so switch once
        if (db.version or 0) < 10202 and db.mode == "ask" then db.mode = "auto" end
        db.version = 10202
        if db.mode == "auto" and db.autoBlocked then db.mode = "ask" end
        ns.db = db
        f:UnregisterEvent("ADDON_LOADED")

    elseif event == "PLAYER_LOGIN" then
        playerGUID = UnitGUID("player")
        ns.InitMinimapButton()
        ns.InitSettingsPanel()

    elseif event == "PLAYER_ENTERING_WORLD" then
        playerGUID = UnitGUID("player")
        -- Buffs you already have aren't new, so don't thank anyone for them
        if db then FullScan(true) end

    elseif event == "PLAYER_REGEN_ENABLED" then
        if ns.OnCombatEnded then ns.OnCombatEnded() end
        if #held > 0 then ShowHeld() end

    elseif event == "ADDON_ACTION_FORBIDDEN" or event == "ADDON_ACTION_BLOCKED" then
        if arg1 == ADDON and db then ns.OnActionBlocked(arg2) end
    end
end)

-------------------------------------------------------------------------------
-- Slash commands: /bth, /bth unblock, /bth test, /bth toggle, /bth mode, /bth minimap, /bth reset
-------------------------------------------------------------------------------

local MODE_NAMES = { ask = "popup with a Thank button", auto = "automatic emote", note = "just tell me in chat" }
ns.MODE_ORDER = { "ask", "auto", "note" }

function ns.NextMode()
    local order, i = ns.MODE_ORDER, 1
    for k, m in ipairs(order) do if m == db.mode then i = k end end
    local nextMode = order[i % #order + 1]
    if nextMode == "auto" and db.autoBlocked then nextMode = order[(i + 1) % #order + 1] end
    ns.SetOption("mode", nextMode)
    Print("mode: " .. MODE_NAMES[nextMode])
end
ns.MODE_NAMES = MODE_NAMES

SLASH_BUFFTHANKS1 = "/bth"
SLASH_BUFFTHANKS2 = "/buffthanks"
SlashCmdList.BUFFTHANKS = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "test" then
        ns.Test()
    elseif msg == "toggle" then
        ns.SetOption("enabled", not db.enabled)
        Print(db.enabled and "on. Generosity will be rewarded." or "off. Strangers get no love.")
    elseif msg == "mode" then
        ns.NextMode()
    elseif msg == "unblock" then
        db.autoBlocked = nil
        db.autoBlockedBy = nil
        Print("automatic emotes allowed again. If Blizzard's popup comes back, they'll switch off again.")
        if ns.RefreshConfig then ns.RefreshConfig() end
    elseif msg == "minimap" then
        ns.SetOption("showMinimap", not db.showMinimap)
    elseif msg == "debug" then
        ns.SetOption("debug", not db.debug)
        Print("debug chatter " .. (db.debug and "on. Get someone to buff you and watch chat." or "off."))
    elseif msg == "status" then
        local inInst, instType = IsInInstance()
        Print("on: " .. tostring(db.enabled) .. ", mode: " .. MODE_NAMES[db.mode] ..
            ", auto blocked: " .. tostring(db.autoBlocked or false) ..
            ", in instance: " .. tostring(inInst) .. ", in combat: " .. tostring(InCombat()) ..
            ", chat locked: " .. tostring(ChatLocked()) ..
            ", caster GUID API: " .. tostring(C_UnitAuras and C_UnitAuras.GetAuraCasterGUID ~= nil) ..
            ", friendly nameplates: " .. tostring(GetCVar and GetCVar("nameplateShowFriends")))
    elseif msg == "reset" then
        ns.ResetThrottle()
        Print("forgot who I've already thanked, everyone's fair game again.")
    elseif msg == "help" then
        Print("/bth (settings), /bth status, /bth debug, /bth test, /bth toggle, /bth mode, /bth minimap, /bth reset, /bth unblock")
    else
        ns.ToggleConfig()
    end
end
end)
