local _, Esky = ... Esky:AddFile("UltimateMage", function(...) local _, ns = ...
if ns.skip then return end
-- Ultimate Mage - settings pages
-- The mage modules' pages in Ultimate Combat's settings window (/uc config).

local UC = UltimateCombat
local UI = UC.SettingsUI
local ToggleModule = UI.ToggleModule

local function AbilityLabel(ab)
    local L = UC.L
    if ab.key == "interrupt" then return L.S_AB_INTERRUPT end
    if ab.key == "managem" then return L.S_AB_MANAGEM end
    if ab.key == "heatingup" then return L.S_AB_HEATINGUP end
    local alerts = UC.modules.Alerts
    return alerts.LabelOf and alerts.LabelOf(ab) or ab.key
end

local function AbilityIcon(ab)
    local alerts = UC.modules.Alerts
    return alerts.IconOf and alerts.IconOf(ab) or ab.iconID or 134400
end

local function Clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

local function AlertEntries()
    local L, alerts = UC.L, UC.modules.Alerts
    local function apply() if alerts.ApplySettings then alerts:ApplySettings() end end
    local db = alerts.db
    local e = {
        { kind = "label", text = L.S_ALERTS_INFO },
        { kind = "check", text = L.S_ENABLED, checked = alerts.enabled,
          func = function() ToggleModule("Alerts", not alerts.enabled) end },
        UI.MoveButton(alerts),
        { kind = "button", text = L.S_TEST, func = function() alerts:Test() end },
        { kind = "check", text = L.S_PULSE, tip = L.S_PULSE_TIP, checked = db.pulse,
          func = function() db.pulse = not db.pulse end },
        { kind = "check", text = L.S_ALWAYS_SHOW, tip = L.S_ALWAYS_SHOW_TIP, checked = db.alwaysShow,
          func = function() db.alwaysShow = not db.alwaysShow end },
        { kind = "check", text = L.S_HIDE_CD, tip = L.S_HIDE_CD_TIP, checked = db.hideOnCooldown,
          func = function() db.hideOnCooldown = not db.hideOnCooldown end },
        { kind = "check", text = L.S_SHOW_LABELS, checked = db.showLabels,
          func = function() db.showLabels = not db.showLabels; apply() end },
        { kind = "stepper", text = L.S_ICON_SIZE, display = tostring(db.iconSize),
          change = function(d) db.iconSize = Clamp(db.iconSize + d * 4, 32, 96); apply() end },
        { kind = "section", text = L.S_LAYOUT },
        { kind = "radio", text = L.S_HORIZONTAL, checked = not db.vertical,
          func = function() db.vertical = false; apply() end },
        { kind = "radio", text = L.S_VERTICAL, checked = db.vertical,
          func = function() db.vertical = true; apply() end },
        { kind = "section", text = L.S_ABILITIES },
    }
    for _, ab in ipairs(alerts.abilities) do
        e[#e + 1] = { kind = "check", text = AbilityLabel(ab), icon = AbilityIcon(ab),
                      spell = ab.id, tip = L["S_AB_TIP_" .. ab.key:upper()],
                      checked = db.show[ab.key],
                      func = function() db.show[ab.key] = not db.show[ab.key] end }
    end
    e[#e + 1] = { kind = "section", text = L.S_FINE_TUNING }
    e[#e + 1] = { kind = "stepper", text = L.S_HEAT_STACKS, display = tostring(db.heatStacks),
                  change = function(d) db.heatStacks = Clamp(db.heatStacks + d, 1, 3) end }
    e[#e + 1] = { kind = "stepper", text = L.S_BLAST_STACKS, display = tostring(db.blastStacks),
                  change = function(d) db.blastStacks = Clamp(db.blastStacks + d, 1, 4) end }
    e[#e + 1] = { kind = "stepper", text = L.S_EVO_PCT, display = db.evoPct .. "%",
                  change = function(d) db.evoPct = Clamp(db.evoPct + d * 5, 5, 90) end }
    e[#e + 1] = { kind = "stepper", text = L.S_GEM_PCT, display = db.gemPct .. "%",
                  change = function(d) db.gemPct = Clamp(db.gemPct + d * 5, 5, 95) end }
    e[#e + 1] = { kind = "stepper", text = L.S_BLOCK_PCT, display = db.blockPct .. "%",
                  change = function(d) db.blockPct = Clamp(db.blockPct + d * 5, 5, 90) end }
    return e
end

local function BuffEntries()
    local L, b = UC.L, UC.modules.Buffs
    local function apply() if b.ApplySettings then b:ApplySettings() end end
    local db = b.db
    local options = { { value = "auto", text = L.S_BUFF_AUTO } }
    for _, a in ipairs(b.armors) do
        options[#options + 1] = { value = a.key, text = a.name or UC.GetSpellName(a.id) or a.names[1] }
    end
    options[#options + 1] = { value = "none", text = L.S_BUFF_NO_ARMOR }
    return {
        { kind = "label", text = L.S_BUFF_INFO },
        { kind = "check", text = L.S_ENABLED, checked = b.enabled,
          func = function() ToggleModule("Buffs", not b.enabled) end },
        UI.MoveButton(b),
        { kind = "button", text = L.S_TEST, func = function() b:Test() end },
        { kind = "stepper", text = L.S_ICON_SIZE, display = tostring(db.iconSize),
          change = function(d) db.iconSize = Clamp(db.iconSize + d * 4, 24, 96); apply() end },
        { kind = "stepper", text = L.S_BUFF_WARN, display = string.format(L.S_MINUTES_FMT, db.warnMinutes),
          change = function(d) db.warnMinutes = Clamp(db.warnMinutes + d, 0, 20) end },
        { kind = "check", text = L.S_BUFF_COMBAT, tip = L.S_BUFF_COMBAT_TIP, checked = db.inCombat,
          func = function() db.inCombat = not db.inCombat end },
        { kind = "check", text = L.S_BUFF_INTELLECT, checked = db.intellect,
          func = function() db.intellect = not db.intellect; apply() end },
        { kind = "section", text = L.BUFF_ARMOR },
        { kind = "select", options = options, value = db.armor, tip = L.S_BUFF_AUTO_TIP,
          func = function(v) db.armor = v; apply() end },
    }
end

local function PantryEntries()
    local L, p = UC.L, UC.modules.Pantry
    local function apply() if p.ApplySettings then p:ApplySettings() end end
    local db = p.db
    local e = {
        { kind = "label", text = L.S_PANTRY_INFO },
        { kind = "check", text = L.S_ENABLED, checked = p.enabled,
          func = function() ToggleModule("Pantry", not p.enabled) end },
        UI.MoveButton(p),
        { kind = "button", text = L.S_TEST, func = function() p:Test() end },
        { kind = "stepper", text = L.S_ICON_SIZE, display = tostring(db.iconSize),
          change = function(d) db.iconSize = Clamp(db.iconSize + d * 4, 20, 80); apply() end },
        { kind = "check", text = L.S_PANTRY_ALWAYS, tip = L.S_PANTRY_ALWAYS_TIP, checked = db.always,
          func = function() db.always = not db.always; apply() end },
    }
    local steps = { water = 10, food = 5, gem = 1 }
    local caps = { water = 300, food = 200, gem = 3 }
    for _, kind in ipairs(p.kinds) do
        local K = kind:upper()
        e[#e + 1] = { kind = "section", text = L["PANTRY_" .. K] }
        e[#e + 1] = { kind = "check", text = L["S_PANTRY_SHOW_" .. K], checked = db.show[kind],
                      func = function() db.show[kind] = not db.show[kind]; apply() end }
        e[#e + 1] = { kind = "stepper", text = L.S_PANTRY_MIN, display = tostring(db.min[kind]),
                      change = function(d) db.min[kind] = Clamp(db.min[kind] + d * steps[kind], 1, caps[kind]); apply() end }
    end
    return e
end

local function PolyEntries()
    local L, p = UC.L, UC.modules.Polymorph
    local function apply() if p.ApplySettings then p:ApplySettings() end end
    local db = p.db
    return {
        { kind = "label", text = L.S_POLY_INFO },
        { kind = "check", text = L.S_ENABLED, checked = p.enabled,
          func = function() ToggleModule("Polymorph", not p.enabled) end },
        UI.MoveButton(p),
        { kind = "button", text = L.S_TEST, func = function() p:Test() end },
        { kind = "stepper", text = L.S_POLY_WIDTH, display = tostring(db.width),
          change = function(d) db.width = Clamp(db.width + d * 20, 120, 400); apply() end },
        { kind = "stepper", text = L.S_POLY_WARN, display = string.format(L.S_SECONDS_FMT, db.warnSeconds),
          change = function(d) db.warnSeconds = Clamp(db.warnSeconds + d, 0, 15) end },
        { kind = "check", text = L.S_POLY_CHAT, tip = L.S_POLY_CHAT_TIP, checked = db.chatWarn,
          func = function() db.chatWarn = not db.chatWarn end },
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
        { kind = "check", text = L.S_WHEEL_ARMOR, tip = L.S_WHEEL_BUFFS_TIP, checked = w.db.armor,
          func = function() w.db.armor = not w.db.armor; apply() end },
        { kind = "check", text = L.S_WHEEL_INTELLECT, tip = L.S_WHEEL_BUFFS_TIP, checked = w.db.intellect,
          func = function() w.db.intellect = not w.db.intellect; apply() end },
        { kind = "check", text = L.S_WHEEL_CONJURE, tip = L.S_WHEEL_CONJURE_TIP, checked = w.db.conjure,
          func = function() w.db.conjure = not w.db.conjure; apply() end },
        { kind = "section", text = L.S_FINE_TUNING },
        { kind = "check", text = L.S_WHEEL_MOUNTED, tip = L.S_WHEEL_MOUNTED_TIP, checked = w.db.whileMounted,
          func = function() w.db.whileMounted = not w.db.whileMounted; apply() end },
        { kind = "check", text = L.S_WHEEL_ANNOUNCE, checked = w.db.announce,
          func = function() w.db.announce = not w.db.announce end },
    }
end

UC:RegisterSettingsPage({ key = "alerts", title = "S_ALERTS", build = AlertEntries,
                          order = 10, module = true, class = "MAGE" })
UC:RegisterSettingsPage({ key = "buffs", title = "S_BUFFS", build = BuffEntries,
                          order = 12, module = true, class = "MAGE" })
UC:RegisterSettingsPage({ key = "pantry", title = "S_PANTRY", build = PantryEntries,
                          order = 14, module = true, class = "MAGE" })
UC:RegisterSettingsPage({ key = "polymorph", title = "S_POLY", build = PolyEntries,
                          order = 16, module = true, class = "MAGE" })
UC:RegisterSettingsPage({ key = "wheelcast", title = "S_WHEEL", build = WheelEntries,
                          order = 18, module = true, class = "MAGE" })
end)
