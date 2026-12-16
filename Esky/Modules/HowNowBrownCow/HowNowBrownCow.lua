local _, Esky = ... Esky:AddFile("HowNowBrownCow", function(...) -- How Now Brown Cow
-- Somebody runs past and they're a Tauren? You /moo at them. Automatically.
-- Works on retail (Midnight) and WoW Forever. Each client loads its own .toc.
--
-- How it finds cows: every second it looks at nameplates, your target and your
-- mouseover, and asks UnitRace who's a Tauren. Friendly nameplates help a lot
-- (Shift+V, or Interface > Names > Friendly Player Nameplates).
--
-- How it moos: the same trick BuffTap and Buff Thanks use, PerformEmote (or
-- DoEmote on older clients) from a timer, aimed at the live unit token. Only
-- outdoors, out of town, out of combat, out of instances. If a client ever
-- throws the "only available to the Blizzard UI" popup at us, automatic moos
-- switch off on that client and you get a keybind instead: "Moo at the last
-- cow" clicks a hidden secure macro button, which is always allowed.
--
-- Moo back: if you're a Tauren yourself and someone /moos at you, you moo
-- back at them, once per cooldown, so two of us running this can't get stuck
-- in an endless moo-off. Replies are allowed in town (it'd be rude not to),
-- but not in combat or instances. The game only tells us "Bob moos at you."
-- as chat text, so this reads the English text; other locales won't spot it.
--
-- No combat log anywhere in here (it trips the Blizzard UI popup on Forever).
-- Anything Midnight marks "secret" is skipped rather than guessed at.

local ADDON = ...
local issecret = issecretvalue or function() return false end
local IS_RETAIL = WOW_PROJECT_ID ~= nil and WOW_PROJECT_ID == WOW_PROJECT_MAINLINE

local DEFAULTS = {
    enabled = true,
    dryRun = false,       -- print "would moo" locally instead of mooing
    enemies = false,      -- moo at the other faction's cows too
    highmountain = true,  -- Highmountain Tauren are cows with antlers
    cooldown = 10,        -- minutes before the same cow gets mooed again
    gap = 30,             -- seconds between any two moos
    chatty = false,       -- say in chat every time we moo
    debug = false,        -- explain every skipped cow
    mooBack = true,       -- if you're a Tauren, moo back at whoever moos at you
}

local db
local KEY_BUTTON = "HowNowBrownCowButton"
local SCAN_EVERY = 1      -- seconds
local DELAY = 0.4         -- seconds between spotting and mooing (timer, not event)
local REPLY_GAP = 3       -- seconds between moo-backs, whatever the global gap
local REPLY_HUNT = 3      -- seconds we keep looking for the mooer's unit

local function Say(text)
    print("|cffc8a165How Now Brown Cow:|r " .. text)
end

local function Debug(text)
    if db and db.debug then Say("|cff999999" .. text .. "|r") end
end

local function OnOff(v) return v and "|cff00ff00on|r" or "|cffff5555off|r" end

-- Safe calls: return nothing usable if the call errors or the answer is secret.
local function Safe(fn, ...)
    if not fn then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    for i = 2, #r do
        if issecret(r[i]) then return nil end
    end
    return unpack(r, 2)
end

-- Who counts as a cow ----------------------------------------------------------

local COWS = { Tauren = true }
local MOOSE = { HighmountainTauren = true }
local COW_IDS = { [6] = "Tauren", [28] = "HighmountainTauren" }

local function IsCow(unit)
    local _, raceFile, raceID = Safe(UnitRace, unit)
    if not raceFile and raceID then raceFile = COW_IDS[raceID] end
    if not raceFile then return false end
    if COWS[raceFile] then return true end
    if MOOSE[raceFile] and db.highmountain then return true end
    return false
end

-- When are we allowed to moo -----------------------------------------------------

local function ChatLocked()
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown then
        local locked = Safe(C_ChatInfo.InChatMessagingLockdown)
        if locked then return true end
    end
    return false
end

local function InCombat()
    return InCombatLockdown() or UnitAffectingCombat("player")
end

-- Returns nil when it's moo o'clock, otherwise why not.
local function WhyNotHere()
    if not db.enabled then return "switched off" end
    if IsResting() then return "you're in town (resting)" end
    local pvp = Safe(GetZonePVPInfo)
    if pvp == "sanctuary" then return "you're in a sanctuary" end
    if IsInInstance() then return "you're in an instance, battleground or arena" end
    if InCombat() then return "you're in combat" end
    if ChatLocked() then return "chat is locked" end
    if UnitIsDeadOrGhost("player") then return "you're dead, cows can wait" end
    if UnitOnTaxi and UnitOnTaxi("player") then return "you're on a flight path" end
    return nil
end

-- 28 yards (the follow range) on every client. If the game won't tell us, we
-- trust the nameplate.
local function Close(unit)
    if not CheckInteractDistance then return true end
    local ok, near = pcall(CheckInteractDistance, unit, 4)
    if not ok or issecret(near) then return true end
    return near and true or false
end

-- Cooldowns ------------------------------------------------------------------------

local mooed = {}     -- guid -> GetTime() of our last moo at them
local lastMoo = -1e9 -- GetTime() of our last moo at anyone
local lastAuto       -- GetTime() of the last automatic emote, to blame blocks fairly
local lastCow        -- { name = , guid = } for the keybind fallback
local skipped = {}   -- guid -> last debug reason, so debug doesn't spam
local playerGUID

local function OnCooldown(guid)
    local t = mooed[guid]
    return t and (GetTime() - t) < db.cooldown * 60
end

local function UnitFullName(unit)
    local name, realm = Safe(UnitName, unit)
    if not name then return nil end
    -- On Forever UnitName's second return is a surname, not a realm.
    if IS_RETAIL and realm and realm ~= "" then
        return name .. "-" .. realm:gsub("[%s%-]", "")
    end
    return name
end

-- Why this unit isn't getting mooed (nil means it is).
local function WhyNotCow(unit)
    if not Safe(UnitExists, unit) then return "gone" end
    if not Safe(UnitIsPlayer, unit) then return "not a player" end
    local guid = Safe(UnitGUID, unit)
    if not guid then return "can't read who they are" end
    if guid == playerGUID then return "that's you, you narcissist" end
    if not IsCow(unit) then return "not a cow" end
    if OnCooldown(guid) then return "mooed recently" end
    if Safe(UnitIsDeadOrGhost, unit) then return "dead cow" end
    if not db.enemies and not Safe(UnitIsFriend, "player", unit) then return "other faction (/cow enemies)" end
    if not Close(unit) then return "too far away" end
    return nil, guid
end

-- The keybind fallback ----------------------------------------------------------------

local keyButton = CreateFrame("Button", KEY_BUTTON, UIParent, "SecureActionButtonTemplate")
keyButton:SetSize(1, 1)
keyButton:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -50, 50)
keyButton:RegisterForClicks("AnyUp", "AnyDown")
keyButton:SetAttribute("useOnKeyDown", false)
keyButton:SetAttribute("type", "macro")

local lastPost = 0
keyButton:SetScript("PostClick", function()
    local now = GetTime()
    if now - lastPost < 0.2 then return end -- key down and key up both land here
    lastPost = now
    if lastCow then
        mooed[lastCow.guid] = now
        lastMoo = now
        lastCow = nil
        if not InCombatLockdown() then keyButton:SetAttribute("macrotext", nil) end
    else
        Say("no cows in sight. Go stand somewhere pastoral.")
    end
end)

BINDING_HEADER_HOWNOWBROWNCOW = "How Now Brown Cow"
_G["BINDING_NAME_CLICK " .. KEY_BUTTON .. ":LeftButton"] = "Moo at the last cow spotted"

local function OfferKey(name, guid)
    if InCombatLockdown() then return end
    lastCow = { name = name, guid = guid }
    keyButton:SetAttribute("macrotext", "/moo " .. name:gsub("[\r\n|]", ""))
    local key = GetBindingKey and GetBindingKey("CLICK " .. KEY_BUTTON .. ":LeftButton")
    Say("cow spotted: |cffffff00" .. name .. "|r. " ..
        (key and ("Press " .. key .. " to moo.") or "Bind \"Moo at the last cow spotted\" (Key Bindings > AddOns) to moo."))
end

-- Mooing ---------------------------------------------------------------------------

local function PerformEmote(token, target)
    local fn = (C_ChatInfo and C_ChatInfo.PerformEmote) or DoEmote
    if not fn then return false end
    local ok, restricted = pcall(fn, token, target)
    return ok, (restricted == true)
end

local busy = false

local function Moo(unit, guid)
    busy = true
    C_Timer.After(DELAY, function()
        busy = false
        -- Nameplate tokens get handed to someone else when plates come and go,
        -- so check it's still the same cow and still a good time.
        if Safe(UnitGUID, unit) ~= guid then return end
        if WhyNotHere() or WhyNotCow(unit) then return end
        if GetTime() - lastMoo < db.gap then return end
        local name = UnitFullName(unit) or "a cow"
        if db.dryRun then
            mooed[guid] = GetTime()
            lastMoo = GetTime()
            Say("|cff80c0ff(test)|r would /moo at " .. name .. ".")
            return
        end
        if db.autoBlocked then
            mooed[guid] = GetTime() -- one offer per cow per cooldown
            OfferKey(name, guid)
            return
        end
        lastAuto = GetTime()
        local ok, restricted = PerformEmote("MOO", unit)
        if ok and not restricted then
            mooed[guid] = GetTime()
            lastMoo = GetTime()
            if db.chatty then Say("mooed at " .. name .. ".") end
        else
            Debug("the game said no to mooing at " .. name .. ".")
            mooed[guid] = GetTime()
        end
    end)
end

-- Spotting -------------------------------------------------------------------------

local function Candidates()
    local units = { "target", "mouseover" }
    if C_NamePlate and C_NamePlate.GetNamePlates then
        local plates = Safe(C_NamePlate.GetNamePlates) or {}
        for _, plate in ipairs(plates) do
            local token = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
            if token and not issecret(token) then units[#units + 1] = token end
        end
    else
        for i = 1, 40 do units[#units + 1] = "nameplate" .. i end
    end
    return units
end

local function Scan()
    if not db or busy then return end
    if WhyNotHere() then return end
    if GetTime() - lastMoo < db.gap then return end
    local seen = {}
    for _, unit in ipairs(Candidates()) do
        local why, guid = WhyNotCow(unit)
        if not why and not seen[guid] then
            Moo(unit, guid)
            return
        end
        -- Only explain skips for actual cows, otherwise debug is a firehose
        if db.debug and why and why ~= "not a cow" and why ~= "not a player" and why ~= "gone" then
            local g = Safe(UnitGUID, unit)
            if g and skipped[g] ~= why then
                skipped[g] = why
                Debug((UnitFullName(unit) or unit) .. ": " .. why)
            end
        end
        if guid then seen[guid] = true end
    end
end

-- Moo back ------------------------------------------------------------------------------

local function IAmCow()
    local _, raceFile, raceID = Safe(UnitRace, "player")
    if not raceFile and raceID then raceFile = COW_IDS[raceID] end
    if not raceFile then return false end
    return COWS[raceFile] or (MOOSE[raceFile] and db.highmountain) or false
end

-- "%s moos at you. Mooooooooooo." (enUS EmotesTextData). Only the bit we need.
local function MoosAtMe(text)
    return type(text) == "string" and text:find(" moos at you", 1, true) ~= nil
end

-- Their unit token right now, if we can see them anywhere
local function FindUnit(guid)
    if UnitTokenFromGUID then
        local u = Safe(UnitTokenFromGUID, guid)
        if u then return u end
    end
    for _, unit in ipairs(Candidates()) do
        if Safe(UnitGUID, unit) == guid then return unit end
    end
    return nil
end

-- Why we're not replying (nil means moo back).
local function WhyNotReply(guid)
    if not db.mooBack then return "moo back is off" end
    if not IAmCow() then return "you're not a cow" end
    if IsInInstance() then return "you're in an instance" end
    if InCombat() then return "you're in combat" end
    if ChatLocked() then return "chat is locked" end
    if UnitIsDeadOrGhost("player") then return "you're dead" end
    if guid == playerGUID then return "that was you" end
    if OnCooldown(guid) then return "already mooed with them recently" end
    if GetTime() - lastMoo < REPLY_GAP then return "mooed a moment ago" end
    return nil
end

local function MooBack(name, guid, tries)
    local why = WhyNotReply(guid)
    if why then Debug("not mooing back at " .. name .. ": " .. why) return end
    local unit = FindUnit(guid)
    if not unit and tries > 0 then
        C_Timer.After(1, function() MooBack(name, guid, tries - 1) end)
        return
    end
    -- Claim the cooldown now, so a second moo from them can't queue a second reply
    mooed[guid] = GetTime()
    lastMoo = GetTime()
    if db.dryRun then
        Say("|cff80c0ff(test)|r would /moo back at " .. name .. ".")
        return
    end
    if db.autoBlocked then
        OfferKey(name, guid)
        return
    end
    lastAuto = GetTime()
    -- The live unit if we can see them, else their name (works within emote range)
    local ok, restricted = PerformEmote("MOO", unit or name)
    if ok and not restricted then
        if db.chatty then Say("mooed back at " .. name .. ".") end
    else
        Debug("the game said no to mooing back at " .. name .. ".")
    end
end

local function OnTextEmote(text, sender, guid)
    if not db or issecret(text) or issecret(sender) or issecret(guid) then return end
    if not MoosAtMe(text) or type(guid) ~= "string" or type(sender) ~= "string" then return end
    local name = sender
    -- Forever: no realms, keep the short name for the macro and the emote
    if not IS_RETAIL then name = sender:match("^[^-]+") or sender end
    -- A beat later, from a timer: feels natural, and never straight from the event
    C_Timer.After(0.8 + math.random() * 0.7, function() MooBack(name, guid, REPLY_HUNT) end)
end

-- Being told off by the game ----------------------------------------------------------

local function OnBlocked()
    if db.autoBlocked or not lastAuto or GetTime() - lastAuto > 1 then return end
    db.autoBlocked = true
    Say("this client won't let addons moo on their own, so automatic moos are off here. " ..
        "From now on you'll get a \"cow spotted\" line and a keybind to moo yourself " ..
        "(Key Bindings > AddOns > How Now Brown Cow). /cow unblock to try again.")
end

-- Events ------------------------------------------------------------------------------

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("ADDON_ACTION_FORBIDDEN")
f:RegisterEvent("ADDON_ACTION_BLOCKED")
f:RegisterEvent("PLAYER_TARGET_CHANGED")
f:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
f:RegisterEvent("CHAT_MSG_TEXT_EMOTE")
f:SetScript("OnEvent", function(_, event, arg1, ...)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        HowNowBrownCowDB = HowNowBrownCowDB or {}
        db = HowNowBrownCowDB
        for k, v in pairs(DEFAULTS) do
            if db[k] == nil then db[k] = v end
        end
        f:UnregisterEvent("ADDON_LOADED")
    elseif event == "PLAYER_LOGIN" then
        playerGUID = UnitGUID("player")
        C_Timer.NewTicker(SCAN_EVERY, Scan)
    elseif event == "CHAT_MSG_TEXT_EMOTE" then
        local guid = select(11, ...) -- 12th payload argument
        OnTextEmote(arg1, (...), guid)
    elseif event == "ADDON_ACTION_FORBIDDEN" or event == "ADDON_ACTION_BLOCKED" then
        if arg1 == ADDON and db then OnBlocked() end
    else
        -- Target or mouseover changed: look now rather than wait for the tick,
        -- but from a timer, never straight from the event.
        C_Timer.After(0, Scan)
    end
end)

-- Slash commands ------------------------------------------------------------------------
-- /moo is the game's own emote, so we live at /cow (and /hownow).

local function Status()
    Say("auto moo " .. OnOff(db.enabled) .. ", test mode " .. OnOff(db.dryRun) ..
        ", other faction " .. OnOff(db.enemies) .. ", Highmountain " .. OnOff(db.highmountain) ..
        ", moo back " .. OnOff(db.mooBack) ..
        ", same cow every " .. db.cooldown .. " min, any cow every " .. db.gap .. " s.")
    if db.autoBlocked then Say("this client blocked automatic moos, so you get the keybind instead (/cow unblock).") end
    local why = WhyNotHere()
    Say(why and ("not mooing right now: " .. why .. ".") or "moo o'clock: any passing cow is fair game.")
end

local function Help()
    Say("/cow  on | off | test | back | enemies | highmountain | chatty | debug")
    Say("/cow cd <minutes>  same cow cooldown,  /cow gap <seconds>  time between any moos")
    Say("/cow status | reset (forget who we've mooed) | unblock")
end

local function Toggle(key, label)
    db[key] = not db[key]
    Say(label .. " " .. OnOff(db[key]) .. ".")
end

SLASH_HOWNOWBROWNCOW1 = "/cow"
SLASH_HOWNOWBROWNCOW2 = "/hownow"
SlashCmdList.HOWNOWBROWNCOW = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    local cmd, rest = msg:match("^(%S*)%s*(.-)$")
    if cmd == "" then
        Toggle("enabled", "auto moo")
    elseif cmd == "on" or cmd == "off" then
        db.enabled = cmd == "on"
        Say("auto moo " .. OnOff(db.enabled) .. ".")
    elseif cmd == "test" or cmd == "dry" or cmd == "dryrun" then
        Toggle("dryRun", "test mode (prints instead of mooing)")
    elseif cmd == "enemies" or cmd == "horde" or cmd == "alliance" then
        Toggle("enemies", "mooing at the other faction")
    elseif cmd == "highmountain" or cmd == "moose" then
        Toggle("highmountain", "Highmountain Tauren count as cows")
    elseif cmd == "back" or cmd == "mooback" then
        Toggle("mooBack", "moo back when someone moos at you (Tauren only)")
    elseif cmd == "chatty" then
        Toggle("chatty", "chat line after every moo")
    elseif cmd == "debug" then
        Toggle("debug", "debug (why each cow got skipped)")
        wipe(skipped)
    elseif cmd == "cd" or cmd == "cooldown" then
        local n = tonumber(rest)
        if n and n >= 0 then
            db.cooldown = n
            Say("same cow gets mooed at most every " .. n .. " min.")
        else
            Say("same cow cooldown is " .. db.cooldown .. " min. /cow cd <minutes>")
        end
    elseif cmd == "gap" then
        local n = tonumber(rest)
        if n and n >= 2 then
            db.gap = n
            Say("at most one moo every " .. n .. " s.")
        else
            Say("gap between moos is " .. db.gap .. " s (2 at least). /cow gap <seconds>")
        end
    elseif cmd == "reset" then
        wipe(mooed)
        wipe(skipped)
        lastMoo = -1e9
        Say("forgot every cow. Fresh pasture.")
    elseif cmd == "unblock" then
        db.autoBlocked = nil
        Say("automatic moos are back on trial.")
    elseif cmd == "status" then
        Status()
    else
        Help()
    end
end
end)
