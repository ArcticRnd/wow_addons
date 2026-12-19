-- EskyBeacon: lets a standalone addon answer Esky's "who's running it?" check.
--
-- Every standalone addon in this collection carries an identical copy of this
-- file, kept the same across them all. Esky itself leaves it out:
-- when Esky is loaded it answers for everything, standalones included, so this
-- file stays quiet.
--
-- What it does: when someone asks "who's running Esky?" with a hidden addon
-- message ("Q1") in guild or group chat, it whispers them back, as a hidden
-- addon message, which of these addons you have loaded and their versions:
--   B1:<client interface>:<part>/<parts>:<Name=version,...>
-- One answer per player however many of the addons are loaded, after a short
-- random wait, never twice to the same person within 30 seconds and never more
-- than 5 answers a minute. It never speaks first and puts nothing in chat.
--
-- /eskyshare off stops it answering (saved); /eskyshare on turns it back on.
--
-- Several addons load a copy each. They share one table (EskyBeacon): every
-- copy adds its addon to the list, and only the newest copy's code runs.

local ADDON = ...
local REVISION = 1          -- bump when this file changes

local B = _G.EskyBeacon
if type(B) ~= "table" then
    B = { addons = {} }
    _G.EskyBeacon = B
end
B.addons = B.addons or {}
B.addons[ADDON] = true

if (B.revision or 0) >= REVISION then return end
B.revision = REVISION

local COMM = "Esky"
local PROTO = "1"
local MAX_LEN = 250
local ASK_CHANNELS = { GUILD = true, PARTY = true, RAID = true, INSTANCE_CHAT = true, WHISPER = true }

local register = (C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or RegisterAddonMessagePrefix
local sendRaw = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata

local function Loaded(name)
    if C_AddOns and C_AddOns.IsAddOnLoaded then return C_AddOns.IsAddOnLoaded(name) end
    if IsAddOnLoaded then return IsAddOnLoaded(name) end
    return false
end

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

local function Sharing() return not (type(EskyBeaconDB) == "table" and EskyBeaconDB.share == false) end

function B.Entries()
    local names = {}
    for name in pairs(B.addons) do
        if Loaded(name) then names[#names + 1] = name end
    end
    table.sort(names)
    local list = {}
    for _, name in ipairs(names) do
        local v = getMeta and getMeta(name, "Version")
        if type(v) ~= "string" or not v:match("^%d+[%.%d]*$") then v = "" end
        list[#list + 1] = name .. "=S" .. v
    end
    return list
end

function B.Messages()
    local iface = GetBuildInfo and tonumber((select(4, GetBuildInfo()))) or 0
    local head = "B" .. PROTO .. ":" .. iface .. ":"
    local entries = Sharing() and B.Entries() or { "-" }
    local chunks, cur = {}, ""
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

local answeredAt = {}
local recent = {}

function B.Answer(asker)
    if not sendRaw or Loaded("Esky") then return end
    local now = GetTime()
    if answeredAt[asker] and now - answeredAt[asker] < 30 then return end
    local n = 0
    for _, t in ipairs(recent) do if now - t < 60 then n = n + 1 end end
    if n >= 5 then return end
    answeredAt[asker] = now
    table.insert(recent, 1, now)
    recent[6] = nil
    After(0.5 + math.random() * 4, function()
        if Loaded("Esky") then return end
        for i, body in ipairs(B.Messages()) do
            After((i - 1) * 0.4, function() pcall(sendRaw, COMM, body, "WHISPER", asker) end)
        end
    end)
end

function B.OnEvent(_, event, prefix, text, channel, sender)
    if event ~= "CHAT_MSG_ADDON" or prefix ~= COMM then return end
    if type(text) ~= "string" or type(sender) ~= "string" then return end
    if sender:match("^[^%-]+") == UnitName("player") then return end
    if text:match("^Q(%d+)") == PROTO and ASK_CHANNELS[channel] then B.Answer(sender) end
end

if register then pcall(register, COMM) end
if not B.frame then
    B.frame = CreateFrame("Frame")
    B.frame:RegisterEvent("CHAT_MSG_ADDON")
end
B.frame:SetScript("OnEvent", function(...) B.OnEvent(...) end)

SLASH_ESKYSHARE1 = "/eskyshare"
SlashCmdList.ESKYSHARE = function(msg)
    msg = (msg or ""):lower():match("^%s*(%S*)")
    if msg == "off" or msg == "on" then
        EskyBeaconDB = type(EskyBeaconDB) == "table" and EskyBeaconDB or {}
        EskyBeaconDB.share = (msg == "on")
    end
    local state = Sharing() and "|cff40ff40on|r" or "|cffff4040off|r"
    print("|cff33ccffEsky check|r: answering is " .. state .. ". /eskyshare on or off." ..
        (Loaded("Esky") and " Esky is loaded and answers for itself: use /esky share." or ""))
end
