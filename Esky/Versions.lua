-- Esky: keeping up to date.
--
-- Addons can't go online, so Esky can't ask CurseForge what the latest version
-- is. It does what the big raid addons do instead: it quietly swaps version
-- numbers with other people running Esky, over hidden addon messages in guild
-- and group chat. Nobody sees these messages; they're for addons only.
--
--  * At login (and when you join a group) Esky says hello with its version.
--  * Anyone with a NEWER Esky answers, after a short random wait, unless
--    someone else answers first. So a guild of fifty doesn't all shout back.
--  * The newest version heard is saved. After every login or /reload, while
--    you're behind, Esky reminds you in chat, and the hub says so up top.
--
-- It also checks the standalone addons. If a standalone copy of a module is
-- the one running (the Esky module naps) and it's OLDER than the copy inside
-- Esky, the hub shows that row in red and chat says so after each /reload.
--
-- And it notices when Esky itself has been updated, and lists which modules
-- changed version since last time.
--
-- It also answers a "who's running Esky?" check, so the person who makes Esky
-- can see which versions and modules are out there. See "Who's on Esky" below.

local ADDON, Esky = ...

local COMM = "Esky"   -- addon message prefix (16 characters at most)
local PROTO = "1"     -- bump if the message format ever changes
local RED = "|cffff4040"
local GOLD = "|cffffd100"
local GREEN = "|cff40ff40"
local GREY = "|cff9d9d9d"

-- A heard version that's never heard again stops nagging after this long, so
-- a typo (or a prankster) can't leave you with a reminder forever.
local FORGET_AFTER = 30 * 24 * 60 * 60

-------------------------------------------------------------------------------
-- Version numbers
-------------------------------------------------------------------------------

local function Parts(v)
    if type(v) ~= "string" then return nil end
    local t = {}
    for n in v:gmatch("%d+") do t[#t + 1] = tonumber(n) end
    if #t == 0 then return nil end
    return t
end

-- 1 if a is newer than b, -1 if older, 0 if the same (or either is nonsense).
function Esky.CompareVersions(a, b)
    local pa, pb = Parts(a), Parts(b)
    if not pa or not pb then return 0 end
    for i = 1, math.max(#pa, #pb) do
        local x, y = pa[i] or 0, pb[i] or 0
        if x ~= y then return x > y and 1 or -1 end
    end
    return 0
end

local function Newer(a, b) return Esky.CompareVersions(a, b) > 0 end
Esky.IsNewer = Newer

-- Only plain numbers like 1.4.0 count. Anything else from another player is
-- ignored.
local function Sane(v)
    if type(v) ~= "string" or #v > 16 or not v:match("^%d+%.%d+[%.%d]*$") then return false end
    local p = Parts(v)
    if #p > 4 then return false end
    for _, n in ipairs(p) do
        if n > 999 then return false end
    end
    return true
end
Esky.SaneVersion = Sane

-- An installed addon's version from its TOC, loaded or not. nil if it isn't
-- installed or the client won't say.
function Esky.AddonVersion(name)
    local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    if not getMeta then return nil end
    local ok, v = pcall(getMeta, name, "Version")
    if ok and type(v) == "string" and v ~= "" then return v end
    return nil
end

-------------------------------------------------------------------------------
-- Standalone addons older than their Esky module
-------------------------------------------------------------------------------

-- The standalone copy's version, read once per load.
function Esky:StandaloneVersion(key)
    local m = self.modules[key]
    if m.standaloneVersion == nil then
        m.standaloneVersion = (m.standalone ~= ADDON and Esky.AddonVersion(m.standalone)) or false
    end
    return m.standaloneVersion or nil
end

-- The standalone is the one doing the job, and it's older than Esky's copy.
-- Returns its version if so, nil if all's well.
function Esky:StaleStandalone(key)
    local m = self.modules[key]
    if m.state ~= "standalone" then return nil end
    local sv = self:StandaloneVersion(key)
    if sv and m.version and Newer(m.version, sv) then return sv end
    return nil
end

function Esky:StaleStandalones()
    local list = {}
    for _, key in ipairs(self.order) do
        if self:StaleStandalone(key) then list[#list + 1] = key end
    end
    return list
end

-------------------------------------------------------------------------------
-- Newer Esky heard from other players
-------------------------------------------------------------------------------

-- The newest Esky anyone has told us about, if it's newer than ours.
function Esky:NewerEsky()
    local n = EskyDB and EskyDB.newest
    if n and Sane(n.version) and Newer(n.version, self.version) then return n.version end
    return nil
end

local function Refresh()
    if Esky.OnStateChanged then Esky.OnStateChanged() end
end

local toldThisSession = false

local function UpdateLine(v)
    return ("a newer Esky (%s) is out. You've got %s. Grab the latest (the CurseForge app " ..
        "will do it), then /reload."):format(v, Esky.version)
end

local function Heard(v)
    if not Sane(v) or not Newer(v, Esky.version) then return end
    local n = EskyDB.newest
    if n and Sane(n.version) and Newer(n.version, v) then return end
    if n and n.version == v then
        n.seen = time()
        return
    end
    EskyDB.newest = { version = v, seen = time() }
    if not toldThisSession then
        toldThisSession = true
        Esky.Print(UpdateLine(v))
    end
    Refresh()
end

-------------------------------------------------------------------------------
-- Talking to other Esky users (hidden addon messages)
-------------------------------------------------------------------------------

local function After(seconds, fn)
    if C_Timer and C_Timer.After then return C_Timer.After(seconds, fn) end
    local f = CreateFrame("Frame")
    local waited = 0
    f:SetScript("OnUpdate", function(self, elapsed)
        waited = waited + elapsed
        if waited >= seconds then
            self:SetScript("OnUpdate", nil)
            fn()
        end
    end)
end

local register = (C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or RegisterAddonMessagePrefix
local sendRaw = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
if register then pcall(register, COMM) end

local lastSent = {}   -- channel -> GetTime() of our last message there
local waiting = {}    -- channel -> true while an answer of ours is queued

-- "H" says hello, "V" answers one. Both carry our version: H1:1.4.0
local function Send(kind, channel)
    if not sendRaw or not channel then return end
    lastSent[channel] = GetTime()
    pcall(sendRaw, COMM, kind .. PROTO .. ":" .. Esky.version, channel)
end

-- Which group channel to use right now, if any. Inside an instance the game
-- can be fussy about addon messages, so we leave groups alone there.
local function GroupChannel()
    if IsInInstance and select(1, IsInInstance()) then return nil end
    if LE_PARTY_CATEGORY_INSTANCE and IsInGroup and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then
        return "INSTANCE_CHAT"
    end
    if IsInRaid and IsInRaid() then return "RAID" end
    if IsInGroup and IsInGroup() then return "PARTY" end
    if GetNumRaidMembers and GetNumRaidMembers() > 0 then return "RAID" end   -- older clients
    if GetNumPartyMembers and GetNumPartyMembers() > 0 then return "PARTY" end
    return nil
end

local function Hello(channel)
    if not channel then return end
    if InCombatLockdown and InCombatLockdown() then return end
    if lastSent[channel] and GetTime() - lastSent[channel] < 60 then return end
    Send("H", channel)
end

-------------------------------------------------------------------------------
-- Who's on Esky: answering a version check
-------------------------------------------------------------------------------
-- Anyone can ask "who's running Esky?" in guild or group chat with a hidden
-- "Q1" message. Every Esky answers the asker alone, by hidden whisper, after a
-- short random wait so a big guild doesn't all answer at once:
--   W1:<Esky version>:<client interface>:<part>/<parts>:<Key=State,...>
-- States: R running, S the standalone is running instead (then its version
-- follows, S1.0.0), O off, N needs its host addon, C other class, X not on
-- this client, E broke while loading. Long lists are split into parts so each
-- message stays under the game's 255 character limit.
-- /esky share off answers with the version only; the module list is then "-".

local STATE_CODE = { running = "R", standalone = "S", off = "O", nohost = "N",
    class = "C", noclient = "X", error = "E" }

function Esky.Sharing() return not (EskyDB and EskyDB.share == false) end

-- This character's modules, as the who-check answer lists them.
function Esky.WhoEntries()
    local list = {}
    for _, key in ipairs(Esky.order) do
        local m = Esky.modules[key]
        local code = STATE_CODE[m.state] or "?"
        if code == "S" then code = "S" .. (Esky:StandaloneVersion(key) or "") end
        list[#list + 1] = key .. "=" .. code
    end
    return list
end

local MAX_LEN = 250

function Esky.WhoMessages()
    local iface = GetBuildInfo and tonumber((select(4, GetBuildInfo()))) or 0
    local head = "W" .. PROTO .. ":" .. Esky.version .. ":" .. iface .. ":"
    local chunks, cur = {}, ""
    local entries = Esky.Sharing() and Esky.WhoEntries() or { "-" }
    for _, e in ipairs(entries) do
        if cur ~= "" and #head + 6 + #cur + 1 + #e > MAX_LEN then
            chunks[#chunks + 1] = cur
            cur = ""
        end
        cur = (cur == "" and e) or (cur .. "," .. e)
    end
    chunks[#chunks + 1] = cur
    local out = {}
    for i, c in ipairs(chunks) do out[i] = head .. i .. "/" .. #chunks .. ":" .. c end
    return out
end

local answeredAt = {}   -- asker -> GetTime() we last answered them
local recent = {}       -- GetTime() of our last few answers, to anyone

local function AnswerWho(asker)
    if not sendRaw then return end
    local now = GetTime()
    if answeredAt[asker] and now - answeredAt[asker] < 30 then return end
    -- Never more than 5 answers a minute, however many people ask.
    local n = 0
    for _, t in ipairs(recent) do if now - t < 60 then n = n + 1 end end
    if n >= 5 then return end
    answeredAt[asker] = now
    table.insert(recent, 1, now)
    recent[6] = nil
    After(0.5 + math.random() * 4, function()
        for i, body in ipairs(Esky.WhoMessages()) do
            After((i - 1) * 0.4, function() pcall(sendRaw, COMM, body, "WHISPER", asker) end)
        end
    end)
end

local ASK_CHANNELS = { GUILD = true, PARTY = true, RAID = true, INSTANCE_CHAT = true, WHISPER = true }

local function OnMessage(text, channel, sender)
    if type(text) ~= "string" or type(sender) ~= "string" then return end
    local me = UnitName("player")
    if sender:match("^[^%-]+") == me then return end
    local q = text:match("^Q(%d+)")
    if q then
        if q == PROTO and ASK_CHANNELS[channel] then AnswerWho(sender) end
        return
    end
    local kind, proto, v = text:match("^([HV])(%d+):(%S+)$")
    if not kind or proto ~= PROTO or not Sane(v) then return end

    Heard(v)

    -- Someone on this channel is already as new as us: no need to answer.
    if not Newer(Esky.version, v) then
        waiting[channel] = nil
        return
    end
    -- An older Esky said hello: answer, after a random wait so that only
    -- one or two of us do. Whoever answers first cancels the rest.
    if kind == "H" and not waiting[channel] then
        if lastSent[channel] and GetTime() - lastSent[channel] < 30 then return end
        waiting[channel] = true
        After(2 + math.random() * 6, function()
            if waiting[channel] then
                waiting[channel] = nil
                Send("V", channel)
            end
        end)
    end
end

-------------------------------------------------------------------------------
-- After every login and /reload
-------------------------------------------------------------------------------

local function ModuleVersions()
    local t = {}
    for _, key in ipairs(Esky.order) do t[key] = Esky.modules[key].version end
    return t
end

-- Esky itself was updated since last time: say so, and which modules moved.
local function NoteUpdate()
    local last = EskyDB.lastVersion
    if last and last ~= Esky.version then
        local changed = {}
        local before = EskyDB.lastModules or {}
        for _, key in ipairs(Esky.order) do
            local m = Esky.modules[key]
            if before[key] ~= m.version then
                changed[#changed + 1] = m.title .. " " .. tostring(m.version)
            end
        end
        local word = Newer(Esky.version, last) and "updated" or "changed"
        local line = ("Esky %s to %s (was %s)."):format(word, Esky.version, last)
        if #changed > 0 then line = line .. " New in this one: " .. table.concat(changed, ", ") .. "." end
        Esky.Print(line)
    end
    EskyDB.lastVersion = Esky.version
    EskyDB.lastModules = ModuleVersions()

    -- Caught up, or the news is too old to trust: forget it.
    local n = EskyDB.newest
    if n and (not Sane(n.version) or not Newer(n.version, Esky.version)
        or (n.seen and time() - n.seen > FORGET_AFTER)) then
        EskyDB.newest = nil
    end
end

local function Remind()
    local v = Esky:NewerEsky()
    if v then
        toldThisSession = true
        Esky.Print(RED .. UpdateLine(v) .. "|r")
    end
    for _, key in ipairs(Esky:StaleStandalones()) do
        local m = Esky.modules[key]
        Esky.Print(RED .. ("your standalone %s addon is v%s, older than the v%s inside Esky, and it's " ..
            "the one running. Update it, or turn it off in the AddOns list and /reload to use Esky's.|r")
            :format(m.title, Esky:StaleStandalone(key), m.version))
    end
end

-- /esky version
function Esky.PrintVersions(arg)
    if arg == "forget" then
        EskyDB.newest = nil
        Esky.Print("forgot any newer version I'd heard about.")
        Refresh()
        return
    end
    local v = Esky:NewerEsky()
    if v then
        Esky.Print(("Esky %s. %sNewer one heard: %s (on %s).|r"):format(Esky.version, RED, v,
            date("%d/%m/%Y", EskyDB.newest.seen or time())))
    else
        Esky.Print(("Esky %s. %sNobody's said they've got a newer one.|r"):format(Esky.version, GREEN))
    end
    for _, key in ipairs(Esky.order) do
        local m = Esky.modules[key]
        local line = m.title .. " " .. tostring(m.version)
        local sv = Esky:StandaloneVersion(key)
        if Esky:StaleStandalone(key) then
            line = line .. RED .. ", standalone v" .. sv .. " is older and is the one running|r"
        elseif sv then
            line = line .. GREY .. ", standalone v" .. sv .. (m.state == "standalone" and " running" or " installed") .. "|r"
        end
        Esky.Print(line)
    end
    Esky.Print(GREY .. "Esky learns about newer versions from other Esky users in your guild and group. " ..
        "/esky version forget clears a reminder.|r")
end

-- /esky share on|off: whether a version check gets your module list too.
function Esky.SetSharing(arg)
    if arg == "on" or arg == "off" then EskyDB.share = (arg == "on") end
    if Esky.Sharing() then
        Esky.Print("when someone checks who's running Esky, you answer with your version and which " ..
            "modules you have on. /esky share off to send the version only.")
    else
        Esky.Print("when someone checks who's running Esky, you answer with your version only. " ..
            "/esky share on to include your modules.")
    end
end

-------------------------------------------------------------------------------
-- Events
-------------------------------------------------------------------------------

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("CHAT_MSG_ADDON")
ev:RegisterEvent("GROUP_ROSTER_UPDATE")
ev:RegisterEvent("PARTY_MEMBERS_CHANGED")   -- older clients
local reminded = false
local groupChannel

ev:SetScript("OnEvent", function(self, event, a1, a2, a3, a4)
    if not EskyDB then return end
    if event == "CHAT_MSG_ADDON" then
        if a1 == COMM then pcall(OnMessage, a2, a3, a4) end

    elseif event == "PLAYER_LOGIN" then
        NoteUpdate()
        groupChannel = GroupChannel()
        After(10 + math.random() * 10, function()
            if IsInGuild and IsInGuild() then Hello("GUILD") end
            Hello(GroupChannel())
        end)

    elseif event == "PLAYER_ENTERING_WORLD" then
        -- The first one after a login or /reload: every addon is in by now.
        if reminded then return end
        reminded = true
        After(4, function()
            Remind()
            Refresh()
        end)

    else -- the group changed
        local now = GroupChannel()
        if now and now ~= groupChannel then
            After(3 + math.random() * 4, function() Hello(GroupChannel()) end)
        end
        groupChannel = now
    end
end)
