local _, Esky = ... Esky:AddFile("UltimateWarlock", function(...) local _, ns = ...
if ns.skip then return end
-- Ultimate Warlock - settings pages
-- The warlock modules' pages in Ultimate Combat's settings window (/uc config).

local UC = UltimateCombat
local UI = UC.SettingsUI
local ToggleModule = UI.ToggleModule
local S = ns.Stock

local SETTINGS_LABEL = {
    interrupt = "S_AB_INTERRUPT", healthstone = "S_AB_HEALTHSTONE",
    nightfall = "S_AB_NIGHTFALL", backlash = "S_AB_BACKLASH",
}

local function AbilityLabel(ab)
    local L = UC.L
    if SETTINGS_LABEL[ab.key] then return L[SETTINGS_LABEL[ab.key]] end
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
    local function Pct(text, key, lo, hi)
        return { kind = "stepper", text = text, display = db[key] .. "%",
                 change = function(d) db[key] = Clamp(db[key] + d * 5, lo, hi) end }
    end
    e[#e + 1] = { kind = "section", text = L.S_FINE_TUNING }
    e[#e + 1] = Pct(L.S_TAP_MANA, "tapManaPct", 5, 90)
    e[#e + 1] = Pct(L.S_TAP_HEALTH, "tapHealthPct", 10, 95)
    e[#e + 1] = Pct(L.S_STONE_PCT, "stonePct", 5, 90)
    e[#e + 1] = Pct(L.S_COIL_PCT, "coilPct", 5, 90)
    e[#e + 1] = Pct(L.S_FUNNEL_PCT, "funnelPct", 5, 90)
    e[#e + 1] = Pct(L.S_BURN_PCT, "burnPct", 5, 50)
    return e
end

local function BuffEntries()
    local L, b = UC.L, UC.modules.Buffs
    local function apply() if b.ApplySettings then b:ApplySettings() end end
    local db = b.db
    local armors = { { value = "auto", text = L.S_BUFF_AUTO } }
    for _, a in ipairs(b.armors) do
        armors[#armors + 1] = { value = a.key, text = a.name or UC.GetSpellName(a.id) or a.names[1] }
    end
    armors[#armors + 1] = { value = "none", text = L.S_BUFF_NO_ARMOR }
    local demons = { { value = "auto", text = L.S_BUFF_DEMON_AUTO } }
    for _, d in ipairs(S.KnownDemons()) do
        demons[#demons + 1] = { value = d.def.key, text = d.name }
    end
    demons[#demons + 1] = { value = "none", text = L.S_BUFF_NO_DEMON }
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
        { kind = "section", text = L.BUFF_ARMOR },
        { kind = "select", options = armors, value = db.armor, tip = L.S_BUFF_AUTO_TIP,
          func = function(v) db.armor = v; apply() end },
        { kind = "section", text = L.BUFF_DEMON },
        { kind = "select", options = demons, value = db.demon, tip = L.S_BUFF_DEMON_TIP,
          func = function(v) db.demon = v; apply() end },
        { kind = "section", text = L.BUFF_SOULSTONE },
        { kind = "check", text = L.S_BUFF_SOULSTONE, tip = L.S_BUFF_SOULSTONE_TIP, checked = db.soulstone,
          func = function() db.soulstone = not db.soulstone; apply() end },
        { kind = "check", text = L.S_BUFF_SOLO, tip = L.S_BUFF_SOLO_TIP, checked = db.soulstoneSolo,
          func = function() db.soulstoneSolo = not db.soulstoneSolo; apply() end },
    }
end

local function ShardEntries()
    local L, p = UC.L, UC.modules.Shards
    local function apply() if p.ApplySettings then p:ApplySettings() end end
    local db = p.db
    local e = {
        { kind = "label", text = L.S_SHARDS_INFO },
        { kind = "check", text = L.S_ENABLED, checked = p.enabled,
          func = function() ToggleModule("Shards", not p.enabled) end },
        UI.MoveButton(p),
        { kind = "button", text = L.S_TEST, func = function() p:Test() end },
        { kind = "stepper", text = L.S_ICON_SIZE, display = tostring(db.iconSize),
          change = function(d) db.iconSize = Clamp(db.iconSize + d * 4, 20, 80); apply() end },
        { kind = "check", text = L.S_SHARDS_ALWAYS, tip = L.S_SHARDS_ALWAYS_TIP, checked = db.always,
          func = function() db.always = not db.always; apply() end },
    }
    local caps = { shard = 30, healthstone = 5, soulstone = 3 }
    for _, kind in ipairs(p.kinds) do
        local K = kind:upper()
        e[#e + 1] = { kind = "section", text = L["SHARDS_" .. K] }
        e[#e + 1] = { kind = "check", text = L["S_SHARDS_SHOW_" .. K], checked = db.show[kind],
                      func = function() db.show[kind] = not db.show[kind]; apply() end }
        e[#e + 1] = { kind = "stepper", text = L.S_SHARDS_MIN, display = tostring(db.min[kind]),
                      change = function(d) db.min[kind] = Clamp(db.min[kind] + d, 1, caps[kind]); apply() end }
        if kind == "shard" then
            e[#e + 1] = { kind = "stepper", text = L.S_SHARDS_MAX, tip = L.S_SHARDS_MAX_TIP,
                          display = tostring(db.maxShards),
                          change = function(d) db.maxShards = Clamp(db.maxShards + d * 2, 0, 40); apply() end }
        end
    end
    return e
end

local function BarEntries()
    local L, m = UC.L, UC.modules.DemonBar
    local function apply() if m.ApplySettings then m:ApplySettings() end end
    local db = m.db
    return {
        { kind = "label", text = L.S_BAR_INFO },
        { kind = "check", text = L.S_ENABLED, checked = m.enabled,
          func = function() ToggleModule("DemonBar", not m.enabled) end },
        UI.MoveButton(m),
        { kind = "stepper", text = L.S_BAR_SIZE, display = tostring(db.size),
          change = function(d) db.size = Clamp(db.size + d * 2, 24, 56); apply() end },
        { kind = "check", text = L.S_BAR_HIDE_NO_PET, checked = db.hideWithoutPet,
          func = function() db.hideWithoutPet = not db.hideWithoutPet; apply() end },
        { kind = "check", text = L.S_BAR_PET_ABILITIES, checked = db.petAbilities,
          func = function() db.petAbilities = not db.petAbilities; apply() end },
        { kind = "check", text = L.S_BAR_SUMMONS, checked = db.summons,
          func = function() db.summons = not db.summons; apply() end },
        { kind = "check", text = L.S_BAR_SUMMONS_COMBAT, checked = db.summonsInCombat,
          func = function() db.summonsInCombat = not db.summonsInCombat; apply() end },
        { kind = "check", text = L.S_BAR_MOUSEOVER, tip = L.S_BAR_MOUSEOVER_TIP, checked = db.attackMouseover,
          func = function() db.attackMouseover = not db.attackMouseover; apply() end },
        { kind = "label", text = L.S_BAR_COMBAT_NOTE },
        { kind = "section", text = L.S_BAR_MACROS },
        { kind = "label", text = L.S_BAR_MACROS_INFO },
        { kind = "button", text = L.S_BAR_MAKE_MACROS, func = function() m:MakeMacros() end },
    }
end

local function DotEntries()
    local L, m = UC.L, UC.modules.Dots
    local function apply() if m.ApplySettings then m:ApplySettings() end end
    local db = m.db
    return {
        { kind = "label", text = L.S_DOTS_INFO },
        { kind = "check", text = L.S_ENABLED, checked = m.enabled,
          func = function() ToggleModule("Dots", not m.enabled) end },
        UI.MoveButton(m),
        { kind = "button", text = L.S_TEST, func = function() m:Test() end },
        { kind = "stepper", text = L.S_DOTS_WIDTH, display = tostring(db.width),
          change = function(d) db.width = Clamp(db.width + d * 20, 120, 400); apply() end },
        { kind = "stepper", text = L.S_DOTS_HEIGHT, display = tostring(db.height),
          change = function(d) db.height = Clamp(db.height + d * 2, 12, 32); apply() end },
        { kind = "stepper", text = L.S_DOTS_WARN, display = string.format(L.S_SECONDS_FMT, db.warnSeconds),
          change = function(d) db.warnSeconds = Clamp(db.warnSeconds + d, 0, 10) end },
        { kind = "check", text = L.S_DOTS_CURSES, tip = L.S_DOTS_CURSES_TIP, checked = db.curses,
          func = function() db.curses = not db.curses end },
    }
end

local function WheelEntries()
    local L, w = UC.L, UC.modules.WheelCast
    local function apply() if w.ApplySettings then w:ApplySettings() end end
    local now = w.Current and w:Current()
    local function Check(text, key, tip)
        return { kind = "check", text = text, tip = tip, checked = w.db[key],
                 func = function() w.db[key] = not w.db[key]; apply() end }
    end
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
        Check(L.S_WHEEL_ARMOR, "armor", L.S_WHEEL_BUFFS_TIP),
        Check(L.S_WHEEL_DEMON, "demon", L.S_WHEEL_BUFFS_TIP),
        Check(L.S_WHEEL_SOULSTONE, "soulstone", L.S_WHEEL_BUFFS_TIP),
        Check(L.S_WHEEL_CREATE, "create", L.S_WHEEL_CREATE_TIP),
        { kind = "section", text = L.S_FINE_TUNING },
        Check(L.S_WHEEL_MOUNTED, "whileMounted", L.S_WHEEL_MOUNTED_TIP),
        { kind = "check", text = L.S_WHEEL_ANNOUNCE, checked = w.db.announce,
          func = function() w.db.announce = not w.db.announce end },
    }
end

UC:RegisterSettingsPage({ key = "demonbar", title = "S_BAR", build = BarEntries,
                          order = 8, module = true, class = "WARLOCK" })
UC:RegisterSettingsPage({ key = "alerts", title = "S_ALERTS", build = AlertEntries,
                          order = 10, module = true, class = "WARLOCK" })
UC:RegisterSettingsPage({ key = "buffs", title = "S_BUFFS", build = BuffEntries,
                          order = 12, module = true, class = "WARLOCK" })
UC:RegisterSettingsPage({ key = "shards", title = "S_SHARDS", build = ShardEntries,
                          order = 14, module = true, class = "WARLOCK" })
UC:RegisterSettingsPage({ key = "dots", title = "S_DOTS", build = DotEntries,
                          order = 16, module = true, class = "WARLOCK" })
UC:RegisterSettingsPage({ key = "wheelcast", title = "S_WHEEL", build = WheelEntries,
                          order = 18, module = true, class = "WARLOCK" })
end)
