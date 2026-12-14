local _, Esky = ... Esky:AddFile("GuildRankHighlight", function(...) -- Guild Rank Highlight: Core
-- Draws a coloured border and rank tag on the nameplates of nearby guild members.
--
-- Midnight (12.x) notes:
--  * Unit identity can be "secret" in combat and in instances. Every value we read
--    from a unit is checked with issecretvalue() before we compare it or use it as
--    a table key. If anything is secret we skip the plate and try again when
--    combat ends.
--  * Friendly nameplates inside dungeons/raids are forbidden frames. We check
--    IsForbidden() and leave them alone.
--  * We never modify Blizzard's frames. We parent our own plain frame to the
--    nameplate and anchor textures to it, which keeps us taint free.

local ADDON, ns = ...

local issecret = issecretvalue or function() return false end

-------------------------------------------------------------------------------
-- Saved settings
-------------------------------------------------------------------------------

ns.DEFAULTS = {
    enabled            = true,
    showBorder         = true,
    showLabel          = true,
    borderSize         = 2,
    labelSize          = 10,
    autoFriendlyPlates = false,
    showMinimap        = true,
    colours            = {}, -- [rankIndex] = { r, g, b }, rankIndex is 0 based (0 = Guild Master)
}

-- Up to 10 guild ranks. Index 0 is the Guild Master.
ns.DEFAULT_COLOURS = {
    [0] = { 1.00, 0.82, 0.00 }, -- gold
    [1] = { 0.64, 0.21, 0.93 }, -- purple
    [2] = { 0.00, 0.44, 0.87 }, -- blue
    [3] = { 0.12, 1.00, 0.00 }, -- green
    [4] = { 0.00, 0.80, 0.80 }, -- teal
    [5] = { 1.00, 0.50, 0.00 }, -- orange
    [6] = { 1.00, 0.41, 0.71 }, -- pink
    [7] = { 0.85, 0.85, 0.85 }, -- light grey
    [8] = { 0.62, 0.62, 0.62 }, -- grey
    [9] = { 0.45, 0.45, 0.45 }, -- dark grey
}

local db

local function ApplyDefaults(target, defaults)
    for k, v in pairs(defaults) do
        if target[k] == nil then
            target[k] = (type(v) == "table") and CopyTable(v) or v
        end
    end
end

function ns.GetRankColour(rankIndex)
    local c = (db and db.colours[rankIndex]) or ns.DEFAULT_COLOURS[rankIndex] or ns.DEFAULT_COLOURS[9]
    return c[1], c[2], c[3]
end

function ns.SetRankColour(rankIndex, r, g, b)
    db.colours[rankIndex] = { r, g, b }
    ns.RefreshAll()
end

function ns.ResetRankColour(rankIndex)
    db.colours[rankIndex] = nil
    ns.RefreshAll()
end

-------------------------------------------------------------------------------
-- Guild roster cache (fallback when GetGuildInfo(unit) gives us nothing)
-------------------------------------------------------------------------------

local myGuild
local roster = {}     -- ["Name-Realm"] = rankIndex
ns.rankNames = {}     -- [rankIndex] = "Officer"

local function NormaliseRealm(realm)
    if not realm or realm == "" then
        return GetNormalizedRealmName() or ""
    end
    return (realm:gsub("[%s%-]", ""))
end

-- Ask the server for a fresh roster (C_GuildInfo on modern clients, GuildRoster on older ones)
function ns.RequestRoster()
    if not IsInGuild() then return end
    local request = (C_GuildInfo and C_GuildInfo.GuildRoster) or GuildRoster
    if request then pcall(request) end
end

function ns.NumRanks()
    return (IsInGuild() and GuildControlGetNumRanks()) or 0
end

local function RebuildRoster()
    wipe(roster)
    wipe(ns.rankNames)
    if not IsInGuild() then
        myGuild = nil
        return
    end
    myGuild = GetGuildInfo("player")

    for i = 1, ns.NumRanks() do
        ns.rankNames[i - 1] = GuildControlGetRankName(i)
    end

    for i = 1, GetNumGuildMembers() do
        local name, _, rankIndex = GetGuildRosterInfo(i)
        if name and rankIndex then
            if not name:find("-", 1, true) then
                name = name .. "-" .. NormaliseRealm(nil)
            end
            roster[name] = rankIndex
        end
    end
end

-------------------------------------------------------------------------------
-- Work out a unit's guild rank, safely
-- Returns rankIndex, rankName, isSecret
-------------------------------------------------------------------------------

local testMode = false
local testCounter = 0

function ns.IsTestMode() return testMode end
function ns.SetTestMode(on)
    testMode = on
    print("|cffffd100Guild Rank Highlight:|r test mode " .. (testMode and "on (all players highlighted)" or "off"))
    ns.RefreshAll()
    if ns.RefreshConfig then ns.RefreshConfig() end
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
    return CheckResults(pcall(fn, ...))
end

local function GetUnitGuildRank(unit)
    local ok, isPlayer = SafeCall(UnitIsPlayer, unit)
    if not ok then return nil, nil, true end
    if not isPlayer then return nil end

    -- Skip the personal resource display
    local okSelf, isSelf = SafeCall(UnitIsUnit, unit, "player")
    if okSelf and isSelf then return nil end

    -- Preferred path: the server tells us the unit's guild and rank directly
    local okG, guildName, rankName, rankIndex = SafeCall(GetGuildInfo, unit)
    if okG and guildName and myGuild and guildName == myGuild and rankIndex then
        return rankIndex, rankName
    end

    -- Fallback: match the unit's name against our cached roster
    local okN, name, realm = SafeCall(UnitName, unit)
    if not okN then return nil, nil, true end
    if name then
        local r = roster[name .. "-" .. NormaliseRealm(realm)]
        if r then return r, ns.rankNames[r] end
    end

    -- Test mode: pretend every other player is a guildie so you can preview colours
    if testMode then
        local n = math.max(ns.NumRanks(), 1)
        testCounter = testCounter + 1
        local fake = testCounter % math.min(n, 10)
        return fake, ns.rankNames[fake] or ("Rank " .. (fake + 1))
    end
end

-------------------------------------------------------------------------------
-- Overlay frames
-------------------------------------------------------------------------------

local overlays = {}     -- [nameplate] = overlay frame
local needsRecheck = false

local function GetOverlay(plate)
    local o = overlays[plate]
    if o then return o end

    o = CreateFrame("Frame", nil, plate)
    o:SetAllPoints(plate)
    o:SetFrameLevel(plate:GetFrameLevel() + 20)
    o.edges = {}
    for i = 1, 4 do
        o.edges[i] = o:CreateTexture(nil, "OVERLAY")
    end
    o.label = o:CreateFontString(nil, "OVERLAY")
    o.label:SetShadowOffset(1, -1)
    o:Hide()
    overlays[plate] = o
    return o
end

local function FindAnchor(plate)
    local uf = plate.UnitFrame
    if uf and not uf:IsForbidden() then
        local bar = uf.healthBar
        if bar and bar:IsShown() and bar:GetWidth() > 0 then return bar end
        if uf.name and uf.name:IsShown() then return uf.name end
    end
    return plate
end

local function LayoutOverlay(o, anchor, size)
    local top, bottom, left, right = unpack(o.edges)

    top:ClearAllPoints()
    top:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", -size, 0)
    top:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", size, 0)
    top:SetHeight(size)

    bottom:ClearAllPoints()
    bottom:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", -size, 0)
    bottom:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", size, 0)
    bottom:SetHeight(size)

    left:ClearAllPoints()
    left:SetPoint("TOPRIGHT", anchor, "TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMLEFT", 0, 0)
    left:SetWidth(size)

    right:ClearAllPoints()
    right:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 0, 0)
    right:SetPoint("BOTTOMLEFT", anchor, "BOTTOMRIGHT", 0, 0)
    right:SetWidth(size)

    o.label:ClearAllPoints()
    o.label:SetPoint("TOP", anchor, "BOTTOM", 0, -(size + 1))
end

local function HidePlate(plate)
    local o = overlays[plate]
    if o then o:Hide() end
end

local function UpdatePlate(unit)
    local okPlate, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
    if not okPlate or not plate or plate:IsForbidden() then return end

    if not UnitExists(unit) then
        HidePlate(plate)
        return
    end

    if not db.enabled then
        HidePlate(plate)
        return
    end

    local rankIndex, rankName, secret = GetUnitGuildRank(unit)
    if secret then
        needsRecheck = true
        HidePlate(plate)
        return
    end
    if not rankIndex then
        HidePlate(plate)
        return
    end

    local o = GetOverlay(plate)
    local r, g, b = ns.GetRankColour(rankIndex)
    LayoutOverlay(o, FindAnchor(plate), db.borderSize)

    for _, edge in ipairs(o.edges) do
        edge:SetColorTexture(r, g, b, 1)
        edge:SetShown(db.showBorder)
    end

    if db.showLabel then
        o.label:SetFont(STANDARD_TEXT_FONT, db.labelSize, "OUTLINE")
        o.label:SetText("<" .. (rankName or ns.rankNames[rankIndex] or "Guild") .. ">")
        o.label:SetTextColor(r, g, b)
        o.label:Show()
    else
        o.label:Hide()
    end

    o:Show()
end

function ns.RefreshAll()
    if not db then return end
    testCounter = 0
    needsRecheck = false
    for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
        local unit = plate.namePlateUnitToken
        if unit then
            UpdatePlate(unit)
        else
            HidePlate(plate)
        end
    end
end

-------------------------------------------------------------------------------
-- Friendly nameplates CVar helper
-------------------------------------------------------------------------------

function ns.ApplyFriendlyPlates()
    if InCombatLockdown() then
        ns.pendingCVar = true
        return
    end
    ns.pendingCVar = false
    if db.autoFriendlyPlates then
        if db.savedShowFriends == nil then
            db.savedShowFriends = C_CVar.GetCVar("nameplateShowFriends")
        end
        pcall(C_CVar.SetCVar, "nameplateShowFriends", "1")
    elseif db.savedShowFriends ~= nil then
        pcall(C_CVar.SetCVar, "nameplateShowFriends", db.savedShowFriends)
        db.savedShowFriends = nil
    end
end

-------------------------------------------------------------------------------
-- Events
-------------------------------------------------------------------------------

local rosterTimer
local function QueueRosterRebuild()
    if rosterTimer then return end
    rosterTimer = C_Timer.NewTimer(1, function()
        rosterTimer = nil
        RebuildRoster()
        ns.RefreshAll()
        if ns.RefreshConfig then ns.RefreshConfig() end
    end)
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("PLAYER_GUILD_UPDATE")
f:RegisterEvent("GUILD_ROSTER_UPDATE")
f:RegisterEvent("GUILD_RANKS_UPDATE")
f:RegisterEvent("NAME_PLATE_UNIT_ADDED")
f:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
f:RegisterEvent("PLAYER_REGEN_ENABLED")

f:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        GuildRankHighlightDB = GuildRankHighlightDB or {}
        db = GuildRankHighlightDB
        ApplyDefaults(db, ns.DEFAULTS)
        ns.db = db
        ns.InitSettings(db)
        f:UnregisterEvent("ADDON_LOADED")

    elseif event == "PLAYER_LOGIN" then
        ns.RequestRoster()
        ns.ApplyFriendlyPlates()
        ns.InitMinimapButton()

    elseif event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_GUILD_UPDATE"
        or event == "GUILD_ROSTER_UPDATE" or event == "GUILD_RANKS_UPDATE" then
        QueueRosterRebuild()

    elseif event == "NAME_PLATE_UNIT_ADDED" then
        if db then
            UpdatePlate(arg1)
            -- On WoW Forever this event can fire before the unit is populated,
            -- so check the plate again a moment later.
            C_Timer.After(0.2, function() UpdatePlate(arg1) end)
        end

    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, arg1)
        if ok and plate then HidePlate(plate) end

    elseif event == "PLAYER_REGEN_ENABLED" then
        if ns.pendingCVar then ns.ApplyFriendlyPlates() end
        if needsRecheck then ns.RefreshAll() end
    end
end)

-------------------------------------------------------------------------------
-- Slash commands: /grh, /grh test, /grh toggle, /grh minimap, /grh options
-------------------------------------------------------------------------------

SLASH_GUILDRANKHIGHLIGHT1 = "/grh"
SLASH_GUILDRANKHIGHLIGHT2 = "/guildrankhighlight"
SlashCmdList.GUILDRANKHIGHLIGHT = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "test" then
        ns.SetTestMode(not testMode)
    elseif msg == "minimap" then
        ns.SetOption("showMinimap", not db.showMinimap)
    elseif msg == "options" then
        ns.OpenSettings()
    elseif msg == "toggle" then
        ns.SetEnabled(not db.enabled)
        print("|cffffd100Guild Rank Highlight:|r " .. (db.enabled and "enabled" or "disabled"))
    else
        ns.ToggleConfig()
    end
end
end)
