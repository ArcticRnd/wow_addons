-- Esky: the loader.
-- Every one of Myst's addons rides along inside this one folder as a module.
-- A module's files are wrapped in a function by tools/build_esky.py, so nothing
-- in them runs at load time. Once our saved variables are in (ADDON_LOADED),
-- each module that is switched on, has its host addon, and isn't already
-- running as a standalone addon gets its files run. Everything else stays
-- asleep: no frames, no events, no slash commands.
--
-- How a module is made to feel at home without editing its code:
--  * Its files run in a little environment (setfenv) that reads and writes the
--    real globals, but hands it a CreateFrame that remembers its frames, a
--    LibStub with no LibDBIcon (so no extra minimap buttons, Esky has one) and
--    a Settings that files its options pages under Esky's.
--  * Its saved variables (PewMeterDB and friends) are kept inside EskyDB and
--    put back in the global before it runs, then collected again at logout.
--  * It never sees its own ADDON_LOADED (that's Esky's), so we hand its frames
--    one, straight after it loads.

local ADDON, Esky = ...
_G.Esky = Esky

Esky.title = "Esky"
Esky.version = "1.6.1"
Esky.modules = {}   -- key -> module
Esky.order = {}     -- keys, in the order the hub lists them

local PREFIX = "|cff4fc3f7Esky:|r "
function Esky.Print(text) print(PREFIX .. tostring(text)) end

-------------------------------------------------------------------------------
-- Small helpers
-------------------------------------------------------------------------------

local function DeepCopy(v, seen)
    if type(v) ~= "table" then return v end
    seen = seen or {}
    if seen[v] then return seen[v] end
    local out = {}
    seen[v] = out
    for k, val in pairs(v) do out[DeepCopy(k, seen)] = DeepCopy(val, seen) end
    return out
end
Esky.DeepCopy = DeepCopy

local function AddonLoaded(name)
    if C_AddOns and C_AddOns.IsAddOnLoaded then return C_AddOns.IsAddOnLoaded(name) end
    if IsAddOnLoaded then return IsAddOnLoaded(name) end
    return false
end

-- Is this addon loaded already, or about to be (enabled, loadable, not load on
-- demand)? Addons that load after us aren't "loaded" yet at ADDON_LOADED, so
-- the enabled/loadable check is what catches a standalone copy loading later.
function Esky.AddonActive(name)
    if AddonLoaded(name) then return true end
    local getInfo = (C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo
    if not getInfo then return false end
    local ok, _, _, _, loadable = pcall(getInfo, name)
    if not ok or not loadable then return false end
    local lod = (C_AddOns and C_AddOns.IsAddOnLoadOnDemand) or IsAddOnLoadOnDemand
    if lod and lod(name) then return false end
    local who = UnitName("player")
    local state
    if C_AddOns and C_AddOns.GetAddOnEnableState then
        local okState, s = pcall(C_AddOns.GetAddOnEnableState, name, who)
        if okState then state = s end
    elseif GetAddOnEnableState then
        local okState, s = pcall(GetAddOnEnableState, who, name)
        if okState then state = s end
    end
    if type(state) == "number" then return state > 0 end
    if type(state) == "boolean" then return state end
    return true -- client can't tell us more; loadable will have to do
end

-------------------------------------------------------------------------------
-- Module registry (Modules.lua describes them, the wrapped files add code)
-------------------------------------------------------------------------------

local function Get(key)
    local m = Esky.modules[key]
    if not m then
        m = { key = key, files = {} }
        Esky.modules[key] = m
    end
    return m
end

function Esky:Define(key, def)
    local m = Get(key)
    for k, v in pairs(def) do m[k] = v end
    m.standalone = m.standalone or key
    m.sv = m.sv or {}
    m.svChar = m.svChar or {}
    self.order[#self.order + 1] = key
end

-- Called by each wrapped module file as it loads. Stores the code, runs nothing.
function Esky:AddFile(key, fn)
    local m = Get(key)
    m.files[#m.files + 1] = fn
end

function Esky:IsWanted(key)
    local v = EskyDB and EskyDB.enabled[key]
    if v == nil then return Esky.modules[key].defaultOn ~= false end
    return v and true or false
end

function Esky:SetWanted(key, on)
    EskyDB.enabled[key] = on and true or false
    if Esky.OnStateChanged then Esky.OnStateChanged() end
end

-- Toggles land at the next /reload. Is this one waiting for it?
function Esky:IsPending(key)
    local m = self.modules[key]
    return m.wantedAtLoad ~= nil and m.wantedAtLoad ~= self:IsWanted(key)
end

function Esky:AnyPending()
    for _, key in ipairs(self.order) do
        if self:IsPending(key) then return true end
    end
    return false
end

-- Why a module can't run here, if it can't. nil means good to go.
local function Blocker(m)
    if m.class then
        local _, class = UnitClass("player")
        if class ~= m.class then return "class" end
    end
    if m.hosts and #m.hosts > 0 then
        local found = false
        for _, host in ipairs(m.hosts) do
            if Esky.AddonActive(host) then found = true break end
        end
        if not found then return "nohost" end
    end
    if m.check then
        local ok, why = m.check()
        if not ok then
            m.checkWhy = why
            return "noclient"
        end
    end
    return nil
end

-------------------------------------------------------------------------------
-- The environment a module runs in
-------------------------------------------------------------------------------

local function MakeEnv(m)
    -- The overrides live in this table itself; anything else the module reads
    -- comes from _G, and anything it writes goes straight to _G.
    local env = {}
    m.frames = {}

    env.CreateFrame = function(...)
        local f = CreateFrame(...)
        if m.loading then m.frames[#m.frames + 1] = f end
        return f
    end

    -- Esky owns the only minimap button. A module asking for LibDBIcon gets
    -- nothing, which every one of them already copes with (no button).
    if LibStub then
        env.LibStub = setmetatable({}, {
            __index = LibStub,
            __call = function(_, major, silent)
                if major == "LibDBIcon-1.0" then return nil end
                return LibStub(major, silent)
            end,
        })
    end

    -- Options pages go under Esky in the game's AddOns settings list.
    if Settings and Settings.RegisterCanvasLayoutSubcategory and Esky.category then
        local S = setmetatable({}, { __index = Settings })
        S.RegisterVerticalLayoutCategory = function(name)
            return Settings.RegisterVerticalLayoutSubcategory(Esky.category, name)
        end
        S.RegisterCanvasLayoutCategory = function(frame, name)
            return Settings.RegisterCanvasLayoutSubcategory(Esky.category, frame, name)
        end
        S.RegisterAddOnCategory = function() end -- Esky's own category is registered already
        env.Settings = S
    end
    if InterfaceOptions_AddCategory then
        env.InterfaceOptions_AddCategory = function(panel, ...)
            if panel and not panel.parent then panel.parent = Esky.title end
            return InterfaceOptions_AddCategory(panel, ...)
        end
    end
    -- Slash commands: remember which command words and handlers this module
    -- registers, so the hub's Settings button can call them directly instead of
    -- hunting through the game's slash tables (which the chat code reshuffles).
    m.slashKeys, m.slashFuncs = {}, {}
    env.SlashCmdList = setmetatable({}, {
        __index = SlashCmdList,
        __newindex = function(_, k, v)
            SlashCmdList[k] = v
            m.slashFuncs[k] = v
        end,
    })

    -- Only now: with __newindex set, the assignments above would land in _G.
    return setmetatable(env, {
        __index = _G,
        __newindex = function(_, k, v)
            if type(k) == "string" and type(v) == "string" then
                local key = k:match("^SLASH_(.-)%d+$")
                if key then m.slashKeys[v:lower()] = key end
            end
            _G[k] = v
        end,
    })
end

-------------------------------------------------------------------------------
-- Saved variables: kept in EskyDB.store / EskyCharDB.store under their own names
-------------------------------------------------------------------------------

local function Stores(m)
    return { { names = m.sv, store = EskyDB.store }, { names = m.svChar, store = EskyCharDB.store } }
end

-- Copy a running standalone's settings into Esky. Only ever done while the
-- standalone is the one doing the job (the Esky module is napping), so Esky's
-- copy can't be newer: the standalone's settings always win.
function Esky:Import(key)
    local m = self.modules[key]
    if m.state == "running" then return false end -- the globals are Esky's own then
    local any = false
    for _, s in ipairs(Stores(m)) do
        for _, name in ipairs(s.names) do
            if type(_G[name]) == "table" then
                s.store[name] = DeepCopy(_G[name])
                any = true
            end
        end
    end
    if any then EskyDB.imported[key] = time() end
    return any
end

-- Every standalone that's actually loaded gets mirrored into Esky, at login
-- and again at logout (to catch changes made this session). Per-character
-- settings (Kills To Level, Goblin Grind's recipes) come across for each
-- character that logs in while the standalone is on.
local function MirrorStandalones()
    for _, key in ipairs(Esky.order) do
        local m = Esky.modules[key]
        if m.state ~= "running" and AddonLoaded(m.standalone) and m.standalone ~= ADDON then
            if Esky:Import(key) then m.mirrored = true end
        end
    end
end

local function HandOverSavedVariables(m)
    for _, s in ipairs(Stores(m)) do
        for _, name in ipairs(s.names) do
            _G[name] = s.store[name] -- nil is fine, the module makes a fresh one
        end
    end
end

local function CollectSavedVariables()
    for _, key in ipairs(Esky.order) do
        local m = Esky.modules[key]
        if m.state == "running" then
            for _, s in ipairs(Stores(m)) do
                for _, name in ipairs(s.names) do
                    s.store[name] = _G[name]
                end
            end
        end
    end
end

-------------------------------------------------------------------------------
-- Running a module
-------------------------------------------------------------------------------

local function Fail(m, err)
    m.state = "error"
    m.err = tostring(err)
    -- Shut up whatever it managed to set up, so a half-loaded module doesn't
    -- throw errors at every event for the rest of the session.
    for _, f in ipairs(m.frames or {}) do
        if f.UnregisterAllEvents then pcall(f.UnregisterAllEvents, f) end
        if f.SetScript and f.HasScript and f:HasScript("OnUpdate") then pcall(f.SetScript, f, "OnUpdate", nil) end
    end
    Esky.Print(("%s fell out of the esky: %s"):format(m.title or m.key, m.err))
end

local function Run(m)
    if #m.files == 0 then
        Fail(m, "no files packed (build problem)")
        return
    end
    HandOverSavedVariables(m)
    local env = MakeEnv(m)
    local ns = {}
    m.ns = ns
    m.loading = true
    for _, fn in ipairs(m.files) do
        setfenv(fn, env)
        local ok, err = pcall(fn, ADDON, ns)
        if not ok then
            m.loading = false
            Fail(m, err)
            return
        end
    end
    m.loading = false

    -- Its own ADDON_LOADED. Modules check for their addon name; inside Esky
    -- that's "Esky" (passed in as ...). One old-timer (Kills To Level) checks
    -- its folder name, so it gets that too.
    local names = { ADDON }
    if m.standalone ~= ADDON then names[2] = m.standalone end
    for _, f in ipairs(m.frames) do
        for _, name in ipairs(names) do
            if f.IsEventRegistered and f:IsEventRegistered("ADDON_LOADED") then
                local handler = f:GetScript("OnEvent")
                if handler then
                    local ok, err = pcall(handler, f, "ADDON_LOADED", name)
                    if not ok then
                        Fail(m, err)
                        return
                    end
                end
            end
        end
    end
    m.state = "running"
    EskyDB.ran[m.key] = true
end

local function LoadModules()
    for _, key in ipairs(Esky.order) do
        local m = Esky.modules[key]
        m.wantedAtLoad = Esky:IsWanted(key)
        if not m.wantedAtLoad then
            m.state = "off"
        elseif Esky.AddonActive(m.standalone) then
            m.state = "standalone" -- the real one is here, it wins
        else
            local why = Blocker(m)
            if why then
                m.state = why
            else
                Run(m)
            end
        end
    end
end

-------------------------------------------------------------------------------
-- Settings category (the parent for module pages) and events
-------------------------------------------------------------------------------

local function RegisterCategory()
    local panel = CreateFrame("Frame")
    panel.name = Esky.title
    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Esky")
    local text = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    text:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    text:SetWidth(560)
    text:SetJustifyH("LEFT")
    text:SetText("All of Myst's addons, packed on ice. Switch modules on and off in the Esky window " ..
        "(/esky or the minimap button). Some modules keep their own pages just below this one.")
    local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    open:SetSize(160, 24)
    open:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -12)
    open:SetText("Open the Esky")
    open:SetScript("OnClick", function()
        if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
        if InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() then InterfaceOptionsFrame:Hide() end
        Esky:ShowHub(true)
    end)

    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local cat = Settings.RegisterCanvasLayoutCategory(panel, Esky.title)
        Settings.RegisterAddOnCategory(cat)
        Esky.category = cat
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_LOGOUT")
ev:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        self:UnregisterEvent("ADDON_LOADED")
        EskyDB = EskyDB or {}
        EskyCharDB = EskyCharDB or {}
        EskyDB.enabled = EskyDB.enabled or {}
        EskyDB.store = EskyDB.store or {}
        EskyDB.ran = EskyDB.ran or {}
        EskyDB.imported = EskyDB.imported or {}
        EskyDB.minimap = EskyDB.minimap or {}
        EskyCharDB.store = EskyCharDB.store or {}
        pcall(RegisterCategory)
        LoadModules()

    elseif event == "PLAYER_LOGIN" then
        -- Every addon is in by now, standalones included. Keep a fresh copy of
        -- any running standalone's settings, so turning it off carries them across.
        MirrorStandalones()
        if Esky.InitHub then Esky.InitHub() end

    elseif event == "PLAYER_LOGOUT" then
        CollectSavedVariables()
        MirrorStandalones()
    end
end)
