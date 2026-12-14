local _, Esky = ... Esky:AddFile("UltimateShaman", function(...) local _, ns = ...
if ns.skip then return end
-- Ultimate Shaman - settings pages
-- The shaman modules' pages in Ultimate Combat's settings window (/uc config).

local UC = UltimateCombat
local UI = UC.SettingsUI
local ToggleModule = UI.ToggleModule

local FALLBACK_NAMES = {
    purge = "Purge", flameshock = "Flame Shock", stormstrike = "Stormstrike", lavaburst = "Lava Burst",
    maelstrom = "Maelstrom Weapon", riptide = "Riptide", farseer = "Rage of the Farseer",
    manatide = "Mana Tide Totem",
}

local function AbilityLabel(ab)
    local L = UC.L
    if ab.key == "interrupt" then return L.S_AB_INTERRUPT end
    if ab.key == "shield" then return L.S_AB_SHIELD end
    return ab.name or (ab.id and UC.GetSpellName(ab.id)) or FALLBACK_NAMES[ab.key] or ab.key
end

local function AbilityIcon(ab)
    return (ab.name and UC.GetSpellIcon(ab.name)) or (ab.id and UC.GetSpellIcon(ab.id)) or ab.iconID or 134400
end

local function AlertEntries()
    local L, alerts = UC.L, UC.modules.Alerts
    local function apply() if alerts.ApplySettings then alerts:ApplySettings() end end
    local e = {
        { kind = "label", text = L.S_ALERTS_INFO },
        { kind = "check", text = L.S_ENABLED, checked = alerts.enabled,
          func = function() ToggleModule("Alerts", not alerts.enabled) end },
        UI.MoveButton(alerts),
        { kind = "button", text = L.S_TEST, func = function() alerts:Test() end },
        { kind = "check", text = L.S_PULSE, tip = L.S_PULSE_TIP, checked = alerts.db.pulse,
          func = function() alerts.db.pulse = not alerts.db.pulse end },
        { kind = "check", text = L.S_ALWAYS_SHOW, tip = L.S_ALWAYS_SHOW_TIP, checked = alerts.db.alwaysShow,
          func = function() alerts.db.alwaysShow = not alerts.db.alwaysShow end },
        { kind = "check", text = L.S_HIDE_CD, tip = L.S_HIDE_CD_TIP, checked = alerts.db.hideOnCooldown,
          func = function() alerts.db.hideOnCooldown = not alerts.db.hideOnCooldown end },
        { kind = "check", text = L.S_SHOW_LABELS, checked = alerts.db.showLabels,
          func = function() alerts.db.showLabels = not alerts.db.showLabels; apply() end },
        { kind = "stepper", text = L.S_ICON_SIZE, display = tostring(alerts.db.iconSize),
          change = function(d)
              alerts.db.iconSize = math.max(32, math.min(96, alerts.db.iconSize + d * 4)); apply()
          end },
        { kind = "section", text = L.S_LAYOUT },
        { kind = "radio", text = L.S_HORIZONTAL, checked = not alerts.db.vertical,
          func = function() alerts.db.vertical = false; apply() end },
        { kind = "radio", text = L.S_VERTICAL, checked = alerts.db.vertical,
          func = function() alerts.db.vertical = true; apply() end },
        { kind = "section", text = L.S_ABILITIES },
    }
    for _, ab in ipairs(alerts.abilities) do
        e[#e + 1] = { kind = "check", text = AbilityLabel(ab), icon = AbilityIcon(ab),
                      spell = ab.id, tip = L["S_AB_TIP_" .. ab.key:upper()],
                      checked = alerts.db.show[ab.key],
                      func = function() alerts.db.show[ab.key] = not alerts.db.show[ab.key] end }
    end
    e[#e + 1] = { kind = "section", text = L.S_FINE_TUNING }
    e[#e + 1] = { kind = "check", text = L.S_SHIELD_COMBAT, tip = L.S_SHIELD_COMBAT_TIP,
                  checked = alerts.db.shieldInCombat,
                  func = function() alerts.db.shieldInCombat = not alerts.db.shieldInCombat end }
    e[#e + 1] = { kind = "stepper", text = L.S_FLAME_REFRESH, display = string.format(L.S_SECONDS_FMT, alerts.db.flameRefresh),
                  change = function(d) alerts.db.flameRefresh = math.max(0, math.min(6, alerts.db.flameRefresh + d)) end }
    e[#e + 1] = { kind = "stepper", text = L.S_MAELSTROM_STACKS, display = tostring(alerts.db.maelstromStacks),
                  change = function(d) alerts.db.maelstromStacks = math.max(1, math.min(5, alerts.db.maelstromStacks + d)) end }
    e[#e + 1] = { kind = "stepper", text = L.S_MANATIDE_PCT, display = alerts.db.manaTidePct .. "%",
                  change = function(d) alerts.db.manaTidePct = math.max(10, math.min(90, alerts.db.manaTidePct + d * 5)) end }
    return e
end

local function ImbueEntries()
    local L, im = UC.L, UC.modules.Imbues
    local function apply() if im.ApplySettings then im:ApplySettings() end end
    local function Options(withSame)
        local list = { { "auto", withSame and L.S_IMB_SAME or L.S_IMB_AUTO } }
        for _, x in ipairs(im.imbues) do
            list[#list + 1] = { x.key, x.name or UC.GetSpellName(x.id) or x.names[1] }
        end
        local out = {}
        for _, o in ipairs(list) do out[#out + 1] = { value = o[1], text = o[2] } end
        return out
    end
    return {
        { kind = "label", text = L.S_IMB_INFO },
        { kind = "check", text = L.S_ENABLED, checked = im.enabled,
          func = function() ToggleModule("Imbues", not im.enabled) end },
        UI.MoveButton(im),
        { kind = "button", text = L.S_TEST, func = function() im:Test() end },
        { kind = "stepper", text = L.S_ICON_SIZE, display = tostring(im.db.iconSize),
          change = function(d) im.db.iconSize = math.max(24, math.min(96, im.db.iconSize + d * 4)); apply() end },
        { kind = "stepper", text = L.S_IMB_WARN, display = string.format(L.S_MINUTES_FMT, im.db.warnMinutes),
          change = function(d) im.db.warnMinutes = math.max(0, math.min(30, im.db.warnMinutes + d)) end },
        { kind = "check", text = L.S_IMB_COMBAT, tip = L.S_IMB_COMBAT_TIP, checked = im.db.inCombat,
          func = function() im.db.inCombat = not im.db.inCombat end },
        { kind = "check", text = L.S_IMB_OFFHAND, checked = im.db.offHand,
          func = function() im.db.offHand = not im.db.offHand; apply() end },
        { kind = "section", text = L.IMB_MAIN },
        { kind = "select", options = Options(false), value = im.db.mainImbue, tip = L.S_IMB_AUTO_TIP,
          func = function(v) im.db.mainImbue = v; apply() end },
        { kind = "section", text = L.IMB_OFF },
        { kind = "select", options = Options(true), value = im.db.offImbue,
          func = function(v) im.db.offImbue = v; apply() end },
    }
end

local function TotemEntries()
    local L, t = UC.L, UC.modules.Totems
    local function apply() if t.ApplySettings then t:ApplySettings() end end
    return {
        { kind = "label", text = L.S_TOTEM_INFO },
        { kind = "check", text = L.S_ENABLED, checked = t.enabled,
          func = function() ToggleModule("Totems", not t.enabled) end },
        UI.MoveButton(t),
        { kind = "button", text = L.S_TEST, func = function() t:Test() end },
        { kind = "stepper", text = L.S_ICON_SIZE, display = tostring(t.db.iconSize),
          change = function(d) t.db.iconSize = math.max(20, math.min(80, t.db.iconSize + d * 4)); apply() end },
        { kind = "stepper", text = L.S_TOTEM_WARN, display = string.format(L.S_SECONDS_FMT, t.db.warnSeconds),
          change = function(d) t.db.warnSeconds = math.max(0, math.min(30, t.db.warnSeconds + d)) end },
        { kind = "check", text = L.S_TOTEM_EMPTY, tip = L.S_TOTEM_EMPTY_TIP, checked = t.db.showEmpty,
          func = function() t.db.showEmpty = not t.db.showEmpty; apply() end },
        { kind = "check", text = L.S_TOTEM_NAMES, checked = t.db.showNames,
          func = function() t.db.showNames = not t.db.showNames; apply() end },
        { kind = "section", text = L.S_LAYOUT },
        { kind = "radio", text = L.S_HORIZONTAL, checked = not t.db.vertical,
          func = function() t.db.vertical = false; apply() end },
        { kind = "radio", text = L.S_VERTICAL, checked = t.db.vertical,
          func = function() t.db.vertical = true; apply() end },
    }
end

local function WheelEntries()
    local L, w = UC.L, UC.modules.WheelCast
    local function apply() if w.ApplySettings then w:ApplySettings() end end
    local now = w.Current and w:Current()
    return {
        { kind = "label", text = L.S_WHEEL_INFO },
        { kind = "check", text = L.S_ENABLED, checked = w.enabled,
          func = function() ToggleModule("WheelCast", not w.enabled) end },
        { kind = "label", text = now and string.format(L.S_WHEEL_CASTS, now) or L.S_WHEEL_NOTHING },
        { kind = "section", text = L.S_WHEEL_DIRECTION },
        { kind = "radio", text = L.S_WHEEL_UP, checked = w.db.wheel == "up",
          func = function() w.db.wheel = "up"; apply() end },
        { kind = "radio", text = L.S_WHEEL_DOWN, checked = w.db.wheel == "down",
          func = function() w.db.wheel = "down"; apply() end },
        { kind = "radio", text = L.S_WHEEL_BOTH, checked = w.db.wheel ~= "up" and w.db.wheel ~= "down",
          func = function() w.db.wheel = "both"; apply() end },
        { kind = "section", text = L.S_WHEEL_WHAT },
        { kind = "check", text = L.S_WHEEL_SHIELD, checked = w.db.shield,
          func = function() w.db.shield = not w.db.shield; apply() end },
        { kind = "check", text = L.S_WHEEL_IMBUES, tip = L.S_WHEEL_IMBUES_TIP, checked = w.db.imbues,
          func = function() w.db.imbues = not w.db.imbues; apply() end },
        { kind = "section", text = L.S_FINE_TUNING },
        { kind = "check", text = L.S_WHEEL_MOUNTED, tip = L.S_WHEEL_MOUNTED_TIP, checked = w.db.whileMounted,
          func = function() w.db.whileMounted = not w.db.whileMounted; apply() end },
        { kind = "check", text = L.S_WHEEL_ANNOUNCE, checked = w.db.announce,
          func = function() w.db.announce = not w.db.announce end },
    }
end

UC:RegisterSettingsPage({ key = "alerts", title = "S_ALERTS", build = AlertEntries,
                          order = 10, module = true, class = "SHAMAN" })
UC:RegisterSettingsPage({ key = "imbues", title = "S_IMBUES", build = ImbueEntries,
                          order = 12, module = true, class = "SHAMAN" })
UC:RegisterSettingsPage({ key = "totems", title = "S_TOTEMS", build = TotemEntries,
                          order = 14, module = true, class = "SHAMAN" })
UC:RegisterSettingsPage({ key = "wheelcast", title = "S_WHEEL", build = WheelEntries,
                          order = 16, module = true, class = "SHAMAN" })
end)
