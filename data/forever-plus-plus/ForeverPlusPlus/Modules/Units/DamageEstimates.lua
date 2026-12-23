-- Estimates for player spell tooltips. Skip the entire line when any required read fails.
-- See docs/damage-estimates.md for the build pin, evidence and formula boundaries.
local _, ns = ...

local L = ns.L
local floor, huge, max, min = math.floor, math.huge, math.max, math.min
local pcall, type, tonumber, tostring = pcall, type, tonumber, tostring
local UnitDamage, UnitRangedDamage, UnitAttackPower = UnitDamage, UnitRangedDamage, UnitAttackPower
local GameTooltip, Enum, C_Item, C_UnitAuras = GameTooltip, Enum, C_Item, C_UnitAuras
local readable = ns.IsReadable
local spells = ns.GameData.New("damageEstimates", ns.TableData.damageEstimates, { kind = "spell" })

local module = ns.NewModule("DamageEstimates", L.DAMAGEESTIMATES_DESC, {
    enabled = false,
    schoolColors = false, -- the numbers in their damage school's color
})
module.title = L.DAMAGEESTIMATES_TITLE
module.group = "units"
module.hasBaseFeature = true -- formulas work without the optional damage meter listener
module.added = "2.0.0"
module.options = {
    { key = "schoolColors", name = L.DAMAGEESTIMATES_COLORS, description = L.DAMAGEESTIMATES_COLORS_DESC },
}

---@secret-guard value accessible
local function finite(value)
    return ns.IsNumber(value) and value > -huge and value < huge
end

local assert, ipairs = assert, ipairs
local C_Traits, C_ClassTalents = C_Traits, C_ClassTalents

-- All checks below run inside the protected call in append. A failed read drops
-- the whole estimate, including any components already calculated.
local function number(value)
    assert(finite(value))
    return value
end

local function object(value)
    assert(readable(value) and type(value) == "table")
    return value
end

local function buff(id)
    assert(not ns.AuraMaybeSecret(id))
    local aura = C_UnitAuras.GetPlayerAuraBySpellID(id)
    assert(readable(aura))
    if aura == nil then
        return false
    end
    assert(number(object(aura).spellId) == id)
    return true
end

-- Definition IDs are stable for this build. Cache their location, never the points spent.
-- The tree reports activeRank separately from points waiting for Apply.
local tree, locations
local function talent(definition)
    if number(UnitLevel("player")) < 10 then
        return 0
    end
    local config = number(C_ClassTalents.GetActiveConfigID())
    local info = object(C_Traits.GetConfigInfo(config))
    local current = number(object(info.treeIDs)[1])
    if current ~= tree or not locations[definition] then
        local index = {}
        for _, key in ipairs(object(C_Traits.GetTreeNodes(current))) do
            local node = object(C_Traits.GetNodeInfo(config, number(key)))
            for _, entry in ipairs(object(node.entryIDs)) do
                local record = object(C_Traits.GetEntryInfo(config, number(entry)))
                if finite(record.definitionID) then
                    index[record.definitionID] = { key, entry }
                end
            end
        end
        locations, tree = index, current
    end
    local at = assert(locations[definition])
    local node = object(C_Traits.GetNodeInfo(config, at[1]))
    local rank = number(node.activeRank)
    if rank > 0 and number(object(node.activeEntry).entryID) ~= at[2] then
        return 0
    end
    return rank
end

-- Modifier arrays hold a kind, a trait definition (or aura spell ID), then one
-- value per rank. Duration curves have already been converted to whole ticks.
local function modifiers(p, points)
    local factor, count, off, wind, ramp = 1, p.count or 1, 0.5, 1, 1
    if p.model == "rupture" then
        count = count + points
    end
    if p.mods then
        for _, m in ipairs(p.mods) do
            local kind, value = m[1], 0
            if kind == "b" then
                if buff(m[2]) then
                    local rank = talent(m[3])
                    assert(rank > 0)
                    value = assert(m[rank + 3])
                end
            elseif kind == "a" then
                if buff(m[2]) then
                    assert(m[3] ~= 0)
                    value = m[3]
                end
            else
                local rank = talent(m[2])
                if rank > 0 then
                    value = assert(m[rank + 2])
                end
            end
            if kind == "p" then
                assert(value > 0)
                factor = value / 100
            elseif kind == "d" then
                count = count + value
            elseif kind == "r" then
                ramp = 1 + value / 100
            elseif kind == "o" then
                off = off * (1 + value / 100)
            elseif kind == "w" then
                wind = 1 + value / 100
            else
                factor = factor * (1 + value / 100)
            end
        end
    end
    if ramp ~= 1 then
        count = (ramp ^ count - 1) / (ramp - 1)
    end
    return factor * count, off, wind
end

local function attackPower(ranged)
    local get = UnitAttackPower
    if ranged then
        get = UnitRangedAttackPower
    end
    local base, positive, negative = get("player")
    return max(0, number(base) + number(positive) + number(negative))
end

local function physical()
    local _, _, _, _, _, _, factor = UnitDamage("player")
    if not finite(factor) or factor <= 0 then return nil end
    return factor
end

-- UnitAttackSpeed includes haste. Only accept an unambiguous base speed beside the
-- weapon's damage range on the equipped item. Never open a second tooltip frame.
local function speed(slot)
    local info = object(C_TooltipInfo.GetInventoryItem("player", slot))
    local result, mean
    for _, row in ipairs(object(info.lines)) do
        local left, right = object(row).leftText, row.rightText
        if ns.IsText(left) and ns.IsText(right) and ns.Text.Plain(left):match("%d%s*%-%s*%d") then
            local text = ns.Text.Plain(right)
            local s = text:match("^%D*(%d[.,]%d%d?)%D*$")
            if s then
                assert(not result)
                result = tonumber((s:gsub(",", ".")))
                local a, b = ns.Text.Plain(left):match("^%D*(%d+)%s*%-%s*(%d+)%D*$")
                if a and b then
                    local low, high = number(tonumber(a)), number(tonumber(b))
                    if low > 0 and high >= low then
                        mean = (low + high) / 2
                    end
                end
            end
        end
    end
    assert(result and result > 0 and result < 10)
    return result, mean
end

local function gear(slot, p)
    local link = assert(ns.Equipment.Worn(slot))
    local _, _, _, equip, _, class, subclass = C_Item.GetItemInfoInstant(link)
    assert(ns.IsText(equip) and number(ns.Durability.Fraction(slot)) > 0)
    if p.model == "shield" then
        assert(equip == "INVTYPE_SHIELD")
        return
    end
    assert(number(class) == ns.Equipment.WEAPON and number(subclass) >= 0 and subclass < 32
        and subclass ~= ns.Equipment.FISHING_POLE)
    assert(not p.weapons or floor(p.weapons / 2 ^ subclass) % 2 == 1)
    return subclass, equip == "INVTYPE_2HWEAPON"
end

-- One fresh bleed, before any refresh. Either hand can crit. Use the raw
-- item means, without AP, the off-hand penalty or the sheet multiplier.
local function wound(p, factor)
    gear(16, p)
    local _, main = speed(16)
    local a = number(main) * factor
    local link = GetInventoryItemLink("player", 17)
    assert(readable(link))
    if link == nil then
        return a
    end
    local _, _, _, equip = C_Item.GetItemInfoInstant(link)
    assert(ns.IsText(equip))
    if equip == "INVTYPE_SHIELD" or equip == "INVTYPE_HOLDABLE" then
        return a
    end
    gear(17, p)
    local _, off = speed(17)
    local b = number(off) * factor
    return min(a, b), max(a, b)
end

local function powerLeft(id, kind)
    local costs = object(C_Spell.GetSpellPowerCost(id))
    local current = number(UnitPower("player", kind))
    for _, cost in ipairs(costs) do
        if number(object(cost).type) == kind then
            local amount = number(cost.minCost)
            assert(amount >= 0 and current >= amount)
            return current - amount
        end
    end
    error("missing cost")
end

-- Keep the sheet endpoints. For a normalized attack replace only the current
-- weapon speed's contribution to AP, including the hand's multiplier exactly once.
local hands = { sword = 16, axe = 16, bleed = 16, main = 16, norm = 16, off = 17, offnorm = 17, optional = 17,
    ranged = 18, shot = 18, form = 16, holy = 16, holynorm = 16, wind = 16 }
local function weapon(p, low, high, off, wind)
    local model = p.model
    local slot = hands[model]
    local a, b, c, d, _, _, mult = UnitDamage("player")
    if model == "optional" then
        local link = GetInventoryItemLink("player", 17)
        assert(readable(link))
        if link == nil then
            return 0, 0
        end
        local _, _, _, equip = C_Item.GetItemInfoInstant(link)
        if ns.IsText(equip) and equip == "INVTYPE_SHIELD" then
            return 0, 0
        end
    end
    local subclass, two
    if model ~= "form" then
        subclass, two = gear(slot, p)
    end
    if model == "sword" or model == "axe" then
        local function eligible(sub)
            return sub == 7 or sub == 8 or (model == "axe" and (sub == 0 or sub == 1))
        end
        assert(eligible(subclass) or eligible(gear(17, p)))
    end
    if slot == 17 then
        a, b = c, d
    elseif slot == 18 then
        local _, rmin, rmax, _, _, ranged = UnitRangedDamage("player")
        a, b, mult = rmin, rmax, ranged
    end
    if not finite(a) or not finite(b) or not finite(mult) then return nil end
    assert(a > 0 and b >= a and mult > 0)
    local percent = (subclass == 15 and p.dagger or p.percent or 100) / 100
    local delta = 0
    if model == "norm" or model == "bleed" or model == "offnorm" or model == "optional" or model == "holynorm" then
        local normal = subclass == 15 and 1.7 or two and 3.3 or 2.4
        delta = (normal - speed(slot)) * attackPower(false) / 14
        if slot == 17 then
            delta = delta * off
        end
    elseif model == "shot" then
        -- Keep the equipped ammo contribution in the sheet exactly once.
        -- Only RAP changes speed. The unresolved shot residual is excluded.
        local count, item = ns.Ammo.Count()
        assert(number(count) > 0 and finite(item))
        local _, _, _, _, _, class, projectile = C_Item.GetItemInfoInstant(item)
        assert(number(class) == 6 and number(projectile) == (subclass == 3 and 3 or 2))
        delta = (2.8 - speed(slot)) * attackPower(true) / 14
    elseif model == "wind" then
        delta = speed(slot) * p.extra * wind / 14
    end
    -- A physical-only multiplier cannot be applied to Holy damage.
    assert(p.school ~= 2 or mult == 1)
    return (a + (low + delta) * mult) * percent, (b + (high + delta) * mult) * percent
end

local function spellPower(school)
    if school == 35 then
        return max(number(GetSpellBonusDamage(3)), number(GetSpellBonusDamage(5)))
    end
    return number(GetSpellBonusDamage(school))
end

local function component(id, p)
    local model = p.model
    if p.form then
        local form = number(GetShapeshiftFormID())
        assert(form > 0 and form <= 32 and floor(p.form / 2 ^ (form - 1)) % 2 == 1)
    end
    if model == "health" or model == "reflect" then
        local cap = number(UnitHealthMax("player")) * p.extra
        return model == "reflect" and floor(cap) or cap
    end
    if model == "icezero" then
        assert(spellPower(p.school) == 0)
    end
    local cp
    if p.combo then
        cp = number(GetComboPoints("player", "target"))
        assert(cp >= 1 and cp <= 5 and cp == floor(cp))
    end
    local factor, off, wind = modifiers(p, cp)
    if model == "wound" then
        return wound(p, factor)
    end
    if model == "drain" then
        factor = factor * p.extra
    end
    local base, gain = p.base or 0, 0
    if p.gain then
        local level = number(UnitLevel("player"))
        assert(level > 0)
        gain = max(0, min(p.cap or level, level) - (p.start or 0)) * p.gain
    end
    local power = p.sp and spellPower(p.school) or 0
    if model == "mana" then
        local mana = number(UnitPowerMax("player", Enum.PowerType.Mana))
        assert(mana > 0)
        power = power + mana * p.extra
    end
    local bonus = power * (p.sp or 0)
    if p.rap then
        bonus = bonus + p.rap * attackPower(true)
    end
    if cp then
        local scaled = model == "rip" and min(4, cp) or model == "rupture" and min(3, cp) or cp
        bonus = bonus + cp * p.combo + attackPower(false) * p.ap * scaled
        if model == "bite" then
            bonus = bonus + p.extra * powerLeft(id, Enum.PowerType.Energy)
        end
    elseif p.ap then
        bonus = bonus + attackPower(false) * p.ap
    elseif model == "rage" then
        bonus = bonus + p.extra * powerLeft(id, Enum.PowerType.Rage)
    elseif model == "shield" then
        gear(17, p)
        bonus = bonus + number(GetShieldBlock()) * p.extra
    elseif model == "fire" or model == "seal" then
        local _, two = gear(16, p)
        local swing = speed(16)
        if model == "seal" then
            local hand = two and 1.2 or 0.85 - 0.17 * max(0, 2 - swing)
            return ((base + gain) * swing * hand / 100 + power * (two and 0.12 or p.sp)) * factor
        end
        bonus = bonus + swing * p.extra
    end
    local mean = base + gain + bonus
    local rolled = mean
    if hands[model] or p.school == 1 or model == "ice" or model == "icezero" then
        rolled = base
    elseif model == "trap" then
        rolled = base + gain
    end
    local spread = (p.spread or 0) * rolled
    local low, high = mean - spread, mean + spread
    if hands[model] then
        low, high = weapon(p, low, high, off, wind)
    elseif p.school == 1 then
        local mult = physical()
        if not finite(mult) then return nil end
        factor = factor * mult
    end
    if model == "floor" then
        return floor(low * factor), floor(high * factor)
    end
    return low * factor, high * factor
end

-- The primary TooltipData is still Blizzard's text when a different post-call has
-- edited the displayed font strings. Never deduce a missing effect from translated prose.
local function matches(lines, rule)
    object(lines)
    for i = 2, #lines do
        local text = object(lines[i]).leftText
        if ns.IsText(text, true) then
            if not rule.check then
                return true
            end
            local plain = ns.Text.Plain(text):gsub("\194\160", " "):gsub("\226\128\175", " "):gsub("\239\188\133", "%%")
            local percent = plain:match("([%d.,]+)%s*%%")
            if percent then
                local first = rule.parts[1]
                return tonumber(percent) == rule.check and (first.model ~= "ap"
                    or plain:find("%f[%d]" .. first.base .. "%f[%D]") ~= nil)
            end
        end
    end
    return false
end

local function range(low, high)
    assert(finite(low) and finite(high) and low > 0 and high >= low)
    low, high = floor(low + 0.5), floor(high + 0.5)
    assert(low > 0)
    local first = tostring(ns.Text.Number(low))
    return low == high and first or first .. " - " .. ns.Text.Number(high)
end

-- The same, in the school's color with Damage Type Colors on. No rule mixes schools.
local function colored(low, high, school)
    local color = module.db.schoolColors and ns.Colors.SCHOOLS[school]
    local text = range(low, high)
    return color and ns.Colors.Text(color, text) or text
end

local function estimate(id, lines)
    local rule = spells:Get(id)
    if not rule then
        if module.Observed and module.db.learn and matches(lines, {}) then
            return module:Observed(id)
        end
        return nil
    end
    if not ns.IsTrue(ns.Spellbook.IsKnown(id)) or not matches(lines, rule) then
        return nil
    end
    if rule.rank > 0 and ns.Spellbook.Rank(id) ~= rule.rank then
        return nil
    end
    if rule.parts[1].model == "icezero" and module.Observed and module.db.learn and spellPower(5) > 0 then
        return module:Observed(id)
    end
    local proc
    local school = rule.parts[1].school
    local low, high, bonus, selected = 0, 0, rule.bonus, false
    for _, p in ipairs(rule.parts) do
        local judge = p.model == "judge" or p.model == "command"
        if p.model == "overload" or p.model == "bleed" then
            if talent(p.extra) > 0 then
                local a, b = component(id, p)
                proc = colored(a, b, p.school)
            end
        elseif not judge or buff(p.extra) then
            assert(not judge or not selected)
            local a, b = component(id, p)
            if p.model == "command" then
                a, b, bonus = a / 2, b / 2, 100
            end
            low, high = low + a, high + (b or a)
            selected = true
        end
    end
    if not selected then
        return nil
    end
    local value = colored(low, high, school)
    if proc then
        return value .. " + " .. proc .. " " .. L.DAMAGEESTIMATES_PROC
    elseif rule.tag == "limit" then
        return value .. " " .. L.DAMAGEESTIMATES_LIMIT
    elseif bonus then
        local factor = 1 + bonus / 100
        return value .. "  (+" .. bonus .. "%) " .. colored(low * factor, high * factor, school)
    elseif rule.tag == "proc" then
        return value .. " " .. L.DAMAGEESTIMATES_PROC
    elseif rule.tag == "total" then
        return value .. " " .. L.DAMAGEESTIMATES_TOTAL
    elseif rule.tag == "base" then
        return value .. " " .. L.DAMAGEESTIMATES_BASE
    elseif rule.tag == "first" then
        return value .. " " .. L.DAMAGEESTIMATES_FIRST
    end
    return value
end

-- One primary spell per GameTooltip fill. Blizzard also posts spells appended to items.
local added
local function cleared()
    added = nil
end

-- Only ask Blizzard to refresh a still-visible observed row. Its own rebuild
-- runs the usual clear and post-calls for all tooltip contributors.
function module:RefreshObserved()
    if added == "observed" then
        cleared()
        if GameTooltip:IsShown() and not GameTooltip:IsForbidden() then
            pcall(GameTooltip.RebuildFromTooltipInfo, GameTooltip)
        end
    end
end

-- Camelot macro tooltip IDs are not spell IDs. Only the action slot's explicit
-- spell subtype is usable. Do not fall back to a name, an item ID or macro text.
local function forTooltip(tooltip, data, macro)
    local id = data.id
    if macro then
        local owner = object(tooltip:GetOwner())
        if not finite(owner.action) then
            return nil
        end
        local kind, shown, sub = ns.ActionButtons.Content(owner)
        if not ns.IsText(kind) or kind ~= "macro" or not ns.IsText(sub) or sub ~= "spell" then
            return nil
        end
        id = shown
    end
    if ns.IsNumber(id) then
        return estimate(id, data.lines)
    end
end

local function append(tooltip, data, macro)
    if tooltip ~= GameTooltip or added or tooltip:IsForbidden() or not readable(data)
        or type(data) ~= "table" then
        return
    end
    local primary = tooltip:GetPrimaryTooltipData()
    if not readable(primary) or primary ~= data then
        return
    end
    -- Restricted stat and aura APIs can refuse the read altogether.
    local ok, value = pcall(forTooltip, tooltip, data, macro)
    if ok and value then
        local label
        if type(value) == "table" then label, value = value.label, value.value end
        tooltip:AddDoubleLine(label or L.DAMAGEESTIMATES_LINE, value, 1, 1, 1, 1, 1, 1)
        added = label and "observed" or true
    end
end

local function onSpell(tooltip, data)
    append(tooltip, data, false)
end

local function onMacro(tooltip, data)
    append(tooltip, data, true)
end

function module:SupportsBuild()
    if not GetBuildInfo then return false end
    local version, build = GetBuildInfo()
    return ns.IsText(version) and ns.IsText(build) and version .. "." .. build == ns.TableData.damageBuild
end

module.notice = {
    text = L.DAMAGEESTIMATES_BUILD:format(ns.TableData.damageBuild),
    shown = function() return not module:SupportsBuild() end,
}

function module:OnEnable()
    if not self:SupportsBuild() then
        return
    end
    self:HookScript(GameTooltip, "OnTooltipCleared", cleared)
    self:TooltipPostCall(Enum.TooltipDataType.Spell, onSpell)
    if Enum.TooltipDataType.Macro then
        self:TooltipPostCall(Enum.TooltipDataType.Macro, onMacro)
    end
end

function module:OnDisable()
    cleared()
end
