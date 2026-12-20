local _, Esky = ... Esky:AddFile("UltimateWarlock", function(...) -- Ultimate Warlock: first file. Decides whether the rest of this addon runs.
--  * Ultimate Combat is not loaded (not installed or disabled): shows a window
--    that says where to download it, and nothing else of this addon runs.
--  * Another class than WARLOCK: nothing to do, the other files do nothing.
--  * Otherwise: the other files load normally and register with Ultimate Combat.
-- (The addon is not "load on demand": one that is could never tell the player
-- that the core is missing, because nothing would ever load it.)

local ADDON_NAME, ns = ...

local CLASS = "WARLOCK"
local TITLE = "Ultimate Warlock"
local URL = "https://www.curseforge.com/wow/addons/ultimate-combat"

local TEXT = {
    enUS = "%s: the addon \"Ultimate Combat\" is required. Please download it from CurseForge:",
    deDE = "%s: Das Addon „Ultimate Combat“ wird benötigt. Bitte lade es von CurseForge herunter:",
    frFR = "%s : l'addon « Ultimate Combat » est requis. Veuillez le télécharger sur CurseForge :",
    esES = "%s: se necesita el addon «Ultimate Combat». Descárgalo desde CurseForge:",
    esMX = "%s: se necesita el addon «Ultimate Combat». Descárgalo desde CurseForge:",
    itIT = "%s: è necessario l'addon «Ultimate Combat». Scaricalo da CurseForge:",
    ptBR = "%s: o addon \"Ultimate Combat\" é necessário. Baixe-o no CurseForge:",
    ruRU = "%s: требуется аддон «Ultimate Combat». Скачайте его на CurseForge:",
    koKR = "%s: \"Ultimate Combat\" 애드온이 필요합니다. CurseForge에서 다운로드하세요:",
    zhCN = "%s：需要“Ultimate Combat”插件。请从 CurseForge 下载：",
    zhTW = "%s：需要「Ultimate Combat」插件。請從 CurseForge 下載：",
    caES = "%s: cal l'addon «Ultimate Combat». Baixa'l de CurseForge:",
}

local function Notice()
    -- One window for all class modules (each adds its name to the list).
    local list = _G.UltimateCombatMissingCore
    if list then
        list[#list + 1] = TITLE
        if list.refresh then list.refresh() end
        return
    end
    list = { TITLE }
    _G.UltimateCombatMissingCore = list

    local f = CreateFrame("Frame", "UltimateCombatMissingCoreWindow", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(460, 190)
    f:SetPoint("CENTER", 0, 140)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    if f.SetBackdrop then
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                        edgeSize = 18, insets = { left = 4, right = 4, top = 4, bottom = 4 } })
        f:SetBackdropColor(0.07, 0.065, 0.06, 0.98)
        f:SetBackdropBorderColor(1, 0.80, 0.32, 1)
    end
    f:Hide()

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -14)
    title:SetText("Ultimate Combat")

    local text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("TOPLEFT", 24, -44)
    text:SetPoint("TOPRIGHT", -24, -44)
    text:SetJustifyH("CENTER")
    text:SetWordWrap(true)

    -- The address, ready to copy (Ctrl+C); the game can't open links itself.
    local box = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    box:SetSize(380, 24)
    box:SetPoint("TOP", text, "BOTTOM", 0, -14)
    box:SetAutoFocus(false)
    box:SetText(URL)
    box:SetCursorPosition(0)
    box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    box:SetScript("OnTextChanged", function(self, user) if user then self:SetText(URL); self:HighlightText() end end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    local close = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    close:SetSize(120, 24)
    close:SetPoint("BOTTOM", 0, 16)
    close:SetText(CLOSE or "Close")
    close:SetScript("OnClick", function() f:Hide() end)

    list.refresh = function()
        local words = TEXT[GetLocale()] or TEXT.enUS
        text:SetText(string.format(words, table.concat(list, ", ")))
    end
    list.refresh()

    -- shown once the player is in the world (a window at load time is easy to miss)
    local waiter = CreateFrame("Frame")
    waiter:RegisterEvent("PLAYER_ENTERING_WORLD")
    waiter:SetScript("OnEvent", function(self)
        self:UnregisterAllEvents()
        list.refresh()
        f:Show()
    end)
end

if not _G.UltimateCombat then
    ns.skip = true
    Notice()
    return
end

-- Ultimate Combat only knows the class modules it ships a list entry for
-- (UC.CLASS_ADDONS: warrior and rogue). Add ours, so at login it treats this
-- addon as the warlock module (and on other characters shows its card in the
-- settings, like it does for the other installed class modules).
-- Done before PLAYER_LOGIN, which is when Ultimate Combat reads the list.
local UC = _G.UltimateCombat
if type(UC.CLASS_ADDONS) == "table" and not UC.CLASS_ADDONS[CLASS] then
    UC.CLASS_ADDONS[CLASS] = ADDON_NAME
end

local _, class = UnitClass("player")
if class ~= CLASS then
    ns.skip = true
end
end)
