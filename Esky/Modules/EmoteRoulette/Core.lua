local _, Esky = ... Esky:AddFile("EmoteRoulette", function(...) -- Emote Roulette: Core
-- A button per mood. Click one and a random emote from that mood gets fired at
-- your target, as long as your target is friendly. Optionally tacks on a
-- cheeky /e line too.
--
-- How it stays on the right side of the game:
--  * The bar buttons (and their keybinds) are secure macro buttons. Clicking
--    one runs a line like "/bow" exactly as if you'd typed it, which the game
--    always allows, in combat or out.
--  * The macro starts with "/stopmacro [nohelp]", so nothing fires unless your
--    target is someone you could heal. The game checks that itself.
--  * Typed slash commands (/emo thanks) call the emote function straight from
--    your key press, which also counts as you doing it.
--  * No combat log, no timers firing emotes behind your back.
--  * DoEmote is deprecated in 12.0, so we use C_ChatInfo.PerformEmote when it exists.

local ADDON, ns = ...

local GOLD = "|cffffd100"
ns.GOLD = GOLD
ns.PREFIX = GOLD .. "Emote Roulette:|r "

local function Print(msg) print(ns.PREFIX .. msg) end
ns.Print = Print

ns.VERSION = 10000

-------------------------------------------------------------------------------
-- The moods. Emotes are the slash command words (no slash). Lines are /e
-- lines unless they start with "/s " (say). %t is your target's name.
-------------------------------------------------------------------------------

ns.CATS = {
    { key = "thanks", label = "Thanks", icon = "Interface\\Icons\\Spell_Holy_Heal",
      aliases = { "thank", "ty", "t" },
      emotes = { "thank", "bow", "applaud", "hug", "smile", "cheer" },
      lines = {
          "owes %t a cold one.",
          "would hug %t, but personal space is a thing.",
          "is officially in %t's debt. Terms and conditions apply.",
      } },
    { key = "rude", label = "Rude", icon = "Interface\\Icons\\Spell_Shadow_CurseOfTounges",
      aliases = { "r" },
      emotes = { "rude", "chicken", "raspberry", "moon", "insult", "spit", "fart", "taunt", "mock" },
      lines = {
          "pulls a face at %t. A really ugly one.",
          "has seen better gear on a kobold, %t.",
          "reckons %t got dressed in the dark.",
      } },
    { key = "respect", label = "Respect", icon = "Interface\\Icons\\INV_Sword_04",
      aliases = { "rs", "salute" },
      emotes = { "salute", "kneel", "praise", "commend", "nod", "bow" },
      lines = {
          "tips an imaginary hat to %t.",
          "nods at %t, legend to legend.",
          "would follow %t into Blackrock Depths. Probably.",
      } },
    { key = "hello", label = "Hello", icon = "Interface\\Icons\\INV_Misc_Head_Human_01",
      aliases = { "hi", "gday", "h" },
      emotes = { "wave", "hello", "greet", "welcome", "nod", "smile" },
      lines = {
          "waves at %t like a long lost cousin.",
          "says g'day to %t.",
          "spots %t and pretends not to have been waiting.",
      } },
    { key = "cheer", label = "Cheer", icon = "Interface\\Icons\\INV_Misc_MissileSmall_Red",
      aliases = { "c", "woo", "yay" },
      emotes = { "cheer", "dance", "victory", "congratulate", "roar", "flex" },
      lines = {
          "throws confetti all over %t.",
          "does a little victory jig for %t.",
          "declares %t champion of the known world.",
      } },
    { key = "flirt", label = "Flirt", icon = "Interface\\Icons\\Spell_Shadow_SoothingKiss",
      aliases = { "f", "kiss" },
      emotes = { "flirt", "kiss", "wink", "love", "blush", "shy", "giggle", "sexy" },
      lines = {
          "winks at %t. Smooth.",
          "thinks %t looks great in that armour.",
          "slides %t a love note written in Common.",
      } },
    { key = "silly", label = "Silly", icon = "Interface\\Icons\\Spell_Nature_Polymorph",
      aliases = { "s", "lol" },
      emotes = { "silly", "dance", "train", "joke", "giggle", "tickle", "poke", "bonk" },
      lines = {
          "challenges %t to a staring contest.",
          "pretends to be a murloc at %t. Mrrgglll!",
          "offers %t a slightly used fish.",
      } },
    { key = "sorry", label = "Sorry", icon = "Interface\\Icons\\INV_Misc_Bandage_08",
      aliases = { "soz", "oops", "sry" },
      emotes = { "sorry", "cry", "sigh", "shrug", "grovel", "beg", "oops" },
      lines = {
          "looks sheepishly at %t.",
          "apologises to %t. It was the lag, honest.",
          "would like %t to forget the last five minutes.",
      } },
}

ns.CAT_BY_KEY = {}
for _, c in ipairs(ns.CATS) do ns.CAT_BY_KEY[c.key] = c end

local function Copy(t)
    local r = {}
    for i, v in ipairs(t) do r[i] = v end
    return r
end

local DEFAULTS = {
    showBar = true,
    lockBar = false,
    vertical = false,
    barScale = 1,
    showMinimap = true,
    noRepeat = true,
    lineChance = 0,     -- 0..1, chance of adding a cheeky line
}

local db

local function InitDB()
    EmoteRouletteDB = EmoteRouletteDB or {}
    db = EmoteRouletteDB
    for k, v in pairs(DEFAULTS) do
        if db[k] == nil then db[k] = v end
    end
    db.cats = db.cats or {}
    for _, c in ipairs(ns.CATS) do
        local s = db.cats[c.key]
        if type(s) ~= "table" then s = {} db.cats[c.key] = s end
        if s.enabled == nil then s.enabled = true end
        if type(s.emotes) ~= "table" then s.emotes = Copy(c.emotes) end
        if type(s.lines) ~= "table" then s.lines = Copy(c.lines) end
    end
    db.version = ns.VERSION
    ns.db = db
end

function ns.ResetCategory(key)
    local c = ns.CAT_BY_KEY[key]
    if not c then return end
    local s = db.cats[key]
    s.emotes = Copy(c.emotes)
    s.lines = Copy(c.lines)
    s.enabled = true
    ns.OnCategoryChanged(key)
end

-------------------------------------------------------------------------------
-- Parsing what you type in the settings window
-------------------------------------------------------------------------------

-- "thank, /bow  applaud" -> { "thank", "bow", "applaud" }
function ns.ParseEmotes(text)
    local list, seen = {}, {}
    for word in tostring(text or ""):gmatch("[^%s,;]+") do
        word = word:gsub("^/+", ""):lower()
        if word ~= "" and not seen[word] then
            seen[word] = true
            list[#list + 1] = word
        end
    end
    return list
end

function ns.ParseLines(text)
    local list = {}
    for line in (tostring(text or "") .. "\n"):gmatch("([^\n]*)\n") do
        line = line:gsub("|", ""):gsub("^%s+", ""):gsub("%s+$", "")
        if line ~= "" then list[#list + 1] = line end
    end
    return list
end

-- A line is "/s text" (say) or "/e text" or plain text (emote)
function ns.SplitLine(line)
    local lower = line:lower()
    for _, p in ipairs({ { "/say ", "SAY" }, { "/s ", "SAY" }, { "/emote ", "EMOTE" }, { "/me ", "EMOTE" }, { "/e ", "EMOTE" } }) do
        if lower:sub(1, #p[1]) == p[1] then
            return p[2], (line:sub(#p[1] + 1):gsub("^%s+", ""))
        end
    end
    return "EMOTE", line
end

-------------------------------------------------------------------------------
-- Rolling the dice
-------------------------------------------------------------------------------

local last = {}  -- [catKey] = last emote, so you don't /chicken twice in a row
local lastLine = {}

local function Pick(list, avoid)
    local n = #list
    if n == 0 then return nil end
    if n == 1 or not db.noRepeat or not avoid then return list[math.random(n)] end
    local i = math.random(n - 1)
    -- skip over the one we used last time
    for idx, v in ipairs(list) do
        if v == avoid then
            if i >= idx then i = i + 1 end
            return list[i]
        end
    end
    return list[math.random(n)]
end

function ns.SetLastEmote(key, emote)
    if emote and emote ~= "e" and emote ~= "s" then last[key] = emote end
end

-- Returns emote word (or nil if the list is empty) and an optional line
function ns.Roll(key)
    local s = db.cats[key]
    if not s then return nil end
    local emote = Pick(s.emotes, last[key])
    last[key] = emote
    local line
    if #s.lines > 0 and db.lineChance > 0 and math.random() < db.lineChance then
        line = Pick(s.lines, lastLine[key])
        lastLine[key] = line
    end
    return emote, line
end

local function Clean(t) return (t:gsub("[\r\n|]", " ")) end

-- The secure button's macro. The game checks [nohelp] itself, so an unfriendly
-- or missing target means nothing happens. %t is left for the game to fill in.
function ns.MacroText(emote, line)
    local parts = { "/stopmacro [nohelp]" }
    if emote then parts[#parts + 1] = "/" .. emote end
    if line then
        local chatType, text = ns.SplitLine(line)
        parts[#parts + 1] = (chatType == "SAY" and "/s " or "/e ") .. Clean(text):sub(1, 200)
    end
    return table.concat(parts, "\n")
end

-------------------------------------------------------------------------------
-- Targets
-------------------------------------------------------------------------------

-- Same test as the macro's [help]: someone you could heal
function ns.HasFriendlyTarget()
    return UnitExists("target") and UnitCanAssist("player", "target") and true or false
end

-- Only the first return: on WoW Forever the second one is a surname, not a realm
function ns.TargetName()
    local name = UnitName("target")
    return name or "mate"
end

-------------------------------------------------------------------------------
-- Firing straight from a typed slash command (a key press, so it's allowed)
-------------------------------------------------------------------------------

-- "/bow" -> "BOW", built from the game's own emote tables so oddballs like
-- /lol -> LAUGH come out right
local tokenFor
local function EmoteToken(word)
    if not tokenFor then
        tokenFor = {}
        for i = 1, 1000 do
            local token = _G["EMOTE" .. i .. "_TOKEN"]
            if token then
                for j = 1, 12 do
                    local cmd = _G["EMOTE" .. i .. "_CMD" .. j]
                    if type(cmd) == "string" then
                        tokenFor[cmd:gsub("^/", ""):lower()] = token
                    end
                end
            end
        end
    end
    return tokenFor[word] or word:upper()
end
ns.EmoteToken = EmoteToken

local function PerformEmote(token)
    local fn = (C_ChatInfo and C_ChatInfo.PerformEmote) or DoEmote
    if not fn then return false end
    local ok, restricted = pcall(fn, token)
    return ok and restricted ~= true
end

local function SendChat(text, chatType)
    if C_ChatInfo and C_ChatInfo.SendChatMessage then
        return pcall(C_ChatInfo.SendChatMessage, text, chatType)
    end
    return pcall(SendChatMessage, text, chatType)
end

local function ChatLocked()
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown then
        local ok, locked = pcall(C_ChatInfo.InChatMessagingLockdown)
        if ok and locked then return true end
    end
    return false
end

function ns.NoTargetMessage()
    if UnitExists("target") then
        Print("that's not a friendly target. Save the sass for your mates.")
    else
        Print("target a friendly player first. Emoting at thin air is just sad.")
    end
end

function ns.FireDirect(key)
    local cat = ns.CAT_BY_KEY[key]
    if not cat then return end
    if not ns.HasFriendlyTarget() then return ns.NoTargetMessage() end
    local emote, line = ns.Roll(key)
    if not emote and not line then
        return Print(cat.label .. " has no emotes. Add some in /emo, you minimalist.")
    end
    if emote then PerformEmote(EmoteToken(emote)) end
    if line then
        if ChatLocked() then return end
        local chatType, text = ns.SplitLine(line)
        text = Clean(text):gsub("%%t", (ns.TargetName():gsub("%%", "%%%%")))
        SendChat(text:sub(1, 255), chatType)
    end
end

-------------------------------------------------------------------------------
-- Options
-------------------------------------------------------------------------------

function ns.SetOption(key, value)
    db[key] = value
    if key == "showMinimap" then
        if ns.UpdateMinimapButton then ns.UpdateMinimapButton() end
    else
        if ns.RefreshBar then ns.RefreshBar() end
    end
    if ns.RefreshConfig then ns.RefreshConfig() end
end

function ns.SetCategoryEmotes(key, list)
    db.cats[key].emotes = list
    ns.OnCategoryChanged(key)
end

function ns.SetCategoryLines(key, list)
    db.cats[key].lines = list
    ns.OnCategoryChanged(key)
end

function ns.SetCategoryEnabled(key, on)
    db.cats[key].enabled = on and true or false
    ns.OnCategoryChanged(key)
end

function ns.OnCategoryChanged(key)
    last[key], lastLine[key] = nil, nil
    if ns.RefreshBar then ns.RefreshBar() end
    if ns.RefreshConfig then ns.RefreshConfig() end
end

-------------------------------------------------------------------------------
-- Slash commands
-------------------------------------------------------------------------------

local function FindCategory(word)
    word = word:lower()
    for _, c in ipairs(ns.CATS) do
        if c.key == word or c.label:lower() == word then return c.key end
        for _, a in ipairs(c.aliases) do
            if a == word then return c.key end
        end
    end
end

local function Help()
    Print("random emotes at your friendly target.")
    print("  " .. GOLD .. "/emo|r opens the settings window")
    local names = {}
    for _, c in ipairs(ns.CATS) do names[#names + 1] = c.key end
    print("  " .. GOLD .. "/emo <mood>|r fires one: " .. table.concat(names, ", "))
    print("  " .. GOLD .. "/emo bar|r shows or hides the button bar")
    print("  " .. GOLD .. "/emo lock|r locks or unlocks the bar")
    print("  " .. GOLD .. "/emo reset|r puts the bar back where it started")
    print("  " .. GOLD .. "/emo minimap|r shows or hides the minimap button")
    print("  Keybinds: Options > Key Bindings > AddOns > Emote Roulette")
end

SLASH_EMOTEROULETTE1 = "/emo"
SLASH_EMOTEROULETTE2 = "/emoteroulette"
SlashCmdList.EMOTEROULETTE = function(msg)
    if not db then return end
    local cmd = (msg or ""):match("^%s*(%S*)") or ""
    cmd = cmd:lower()
    if cmd == "" or cmd == "config" or cmd == "options" then
        ns.ToggleConfig()
    elseif cmd == "help" or cmd == "?" then
        Help()
    elseif cmd == "bar" then
        ns.SetOption("showBar", not db.showBar)
        Print("button bar " .. (db.showBar and "on." or "off. /emo bar brings it back."))
    elseif cmd == "lock" or cmd == "unlock" then
        ns.SetOption("lockBar", not db.lockBar)
        Print("bar " .. (db.lockBar and "locked." or "unlocked. Drag the little handle on its left."))
    elseif cmd == "reset" then
        ns.ResetBar()
    elseif cmd == "minimap" then
        ns.SetOption("showMinimap", not db.showMinimap)
    else
        local key = FindCategory(cmd)
        if key then
            ns.FireDirect(key)
        else
            Print("no idea what '" .. cmd .. "' means. /emo help for the list.")
        end
    end
end

-------------------------------------------------------------------------------
-- Events
-------------------------------------------------------------------------------

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON then
            InitDB()
            self:UnregisterEvent("ADDON_LOADED")
        end
    elseif event == "PLAYER_LOGIN" then
        if not db then InitDB() end
        ns.InitBar()
        ns.InitMinimapButton()
    elseif event == "PLAYER_REGEN_DISABLED" then
        -- last chance to change secure buttons before combat locks them
        ns.PreRollAll()
    elseif event == "PLAYER_REGEN_ENABLED" then
        ns.RefreshBar()
    end
end)
end)
