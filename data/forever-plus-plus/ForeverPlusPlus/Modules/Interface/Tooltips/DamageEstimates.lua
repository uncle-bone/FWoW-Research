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
local heals = ns.GameData.New("healSpells", ns.TableData.healSpells, { kind = "spell" })

-- A module of its own in 2.0.0's test builds (layout 55, Tooltips.lua).
local module = ns.modules.Tooltips:NewPart({
    key = "damageEstimates", name = L.DAMAGEESTIMATES_TITLE, description = L.DAMAGEESTIMATES_DESC,
    section = L.DAMAGEESTIMATES_TITLE, added = "2.0.0",
}, {
    damageEstimates = false,
    -- "line", a line of its own; "after" the game's numbers in its description; or "replace", in
    -- place of them. The last two only where the place is certain, else a line of its own, as is
    -- what doesn't fit there (a proc, a bonus against some targets).
    damagePlace = "line",
    damageTicks = false, -- over-time damage in the game's text per tick instead of in total
    damageColors = false, -- the numbers in their damage school's color, a spell's own text too
    damageLearn = false, -- the last observed hit where there's no estimate (ObservedDamage.lua)
})

---Whether this client is the build the spell data was made from.
---@return boolean
function module:SupportsBuild()
    if not GetBuildInfo then return false end
    local version, build = GetBuildInfo()
    return ns.IsText(version) and ns.IsText(build) and version .. "." .. build == ns.TableData.damageBuild
end

module.notice = {
    text = L.DAMAGEESTIMATES_BUILD:format(ns.TableData.damageBuild),
    shown = function() return not module:SupportsBuild() end,
}

module:AddOptions({
    {
        key = "damagePlace",
        name = L.DAMAGEESTIMATES_PLACE,
        description = L.DAMAGEESTIMATES_PLACE_DESC,
        choices = {
            { "line", L.DAMAGEESTIMATES_PLACE_LINE },
            { "after", L.DAMAGEESTIMATES_PLACE_AFTER },
            { "replace", L.DAMAGEESTIMATES_PLACE_REPLACE },
        },
    },
    { key = "damageTicks", name = L.DAMAGEESTIMATES_TICK, description = L.DAMAGEESTIMATES_TICK_DESC },
    { key = "damageColors", name = L.DAMAGEESTIMATES_COLORS, description = L.DAMAGEESTIMATES_COLORS_DESC },
    {
        key = "damageLearn", name = L.DAMAGEESTIMATES_LEARN, description = L.DAMAGEESTIMATES_LEARN_DESC,
        available = function() return module:CanLearn() end, needs = L.SETTINGS_NEEDS_CLIENT,
    },
})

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

-- How many stacks of the buff `id` the player has, or false.
local function buff(id)
    assert(not ns.AuraMaybeSecret(id))
    local aura = C_UnitAuras.GetPlayerAuraBySpellID(id)
    assert(readable(aura))
    if aura == nil then
        return false
    end
    assert(number(object(aura).spellId) == id)
    return max(1, number(aura.applications or 1))
end

-- How many of the items from `m[from]` on the player wears.
local function worn(m, from)
    local count = 0
    for slot = 1, 18 do
        local link = ns.Equipment.Worn(slot)
        local id = link and number((C_Item.GetItemInfoInstant(link)))
        for i = from, id and #m or 0 do
            if m[i] == id then
                count = count + 1
                break
            end
        end
    end
    return count
end

-- Whether what a talent needs is so: a two-handed melee weapon ("h"), no pet ("l"), or a living one ("c").
local function meets(kind)
    if kind == "h" then
        local link = ns.Equipment.Worn(16)
        if not link then
            return false
        end
        local _, _, _, equip = C_Item.GetItemInfoInstant(link)
        assert(ns.IsText(equip))
        return equip == "INVTYPE_2HWEAPON"
    elseif kind == "l" or kind == "c" then
        local exists, dead = UnitExists("pet"), UnitIsDead("pet")
        assert(readable(exists) and readable(dead))
        local active = exists and not dead or false
        return active == (kind == "c")
    end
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

-- What `component` leaves out of its next result, for `fits` and `reference`: `power` (spell damage, attack power,
-- block, rage), `mana` (Arcane Wrath's share of it), or `mods` (talents, buffs, and the physical
-- multiplier).
local without = {}

-- Modifier arrays hold a kind, a trait definition (or aura spell ID, or shapeshift form), then one
-- value per rank. Duration curves have already been converted to whole ticks. "s" is an aura whose
-- value counts for each stack, "h", "l", and "c" talents that need something (`meets`), and "i" and "g"
-- a percent and a flat amount from gear: the amount, how many pieces it takes, then the items.
local function modifiers(p, points)
    local factor, count, off, wind, ramp, flat = 1, p.count or 1, 0.5, 1, 1, 0
    if p.model == "rupture" then
        count = count + points
    end
    if p.mods and not without.mods then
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
            elseif kind == "s" then
                local stacks = buff(m[2])
                if stacks then
                    local rank = talent(m[3])
                    assert(rank > 0)
                    value = assert(m[rank + 3]) * stacks
                end
            elseif kind == "i" or kind == "g" then
                if worn(m, 4) >= m[3] then
                    value = m[2]
                end
            elseif kind == "f" then
                local form = GetShapeshiftFormID() -- nil in none
                assert(readable(form))
                if form == m[2] then
                    value = m[3]
                end
            else
                local rank = talent(m[2])
                if rank > 0 and meets(kind) then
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
            elseif kind == "g" then
                flat = flat + value
            else
                factor = factor * (1 + value / 100)
            end
        end
    end
    if p.school ~= 1 and not without.mods then
        for id, percent in pairs(ns.TableData.damageBuffs) do
            factor = factor * (1 + percent * (buff(id) or 0) / 100)
        end
    end
    if ramp ~= 1 then
        count = (ramp ^ count - 1) / (ramp - 1)
    end
    return factor * count, off, wind, count, flat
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
    if p.school == 2 then
        -- The sheet's multiplier is for Physical damage. Holy damage has its own bonuses (`modifiers`).
        a, b, mult = a / mult, b / mult, 1
    end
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
    local factor, off, wind, count, flat = modifiers(p, cp)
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
        power = power + (without.mana and 0 or mana * p.extra)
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
    if without.power then
        bonus = cp and cp * p.combo or 0
    end
    local mean = base + gain + bonus + flat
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
        local mult = without.mods and 1 or physical()
        if not finite(mult) then return nil end
        factor = factor * mult
    end
    if model == "floor" then
        return floor(low * factor), floor(high * factor), count
    end
    return low * factor, high * factor, count
end

-- The primary TooltipData is still Blizzard's text when a different post-call has
-- edited the displayed font strings. Never deduce a missing effect from translated prose.
-- True comes with the line that has the checked percentage.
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
                    or plain:find("%f[%d]" .. first.base .. "%f[%D]") ~= nil), lines[i]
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
    local color = module.db.damageColors and ns.Colors.SCHOOLS[school]
    local text = range(low, high)
    return color and ns.Colors.Text(color, text) or text
end

-- The attacks whose damage the game's text gives as a percentage, "150% weapon damage plus 15".
-- FLAT's say only what they add to a weapon's damage, "weapon damage plus 15".
local INLINE = { norm = true, main = true, ranged = true, form = true, off = true, holy = true, holynorm = true, ap = true }
local FLAT = { norm = true, main = true, form = true, shot = true }
-- The models whose own amount the game's text gives as a number. Not rage and energy finishers, whose
-- text prices the extra apart, nor the ones that take a share of something ("drain", "health").
local NUMBERED = { spell = true, ice = true, icezero = true, floor = true, trap = true, mana = true, fire = true,
    seal = true, shield = true, finish = true, rupture = true, rip = true }

-- What `text` shows, without its escape codes, and where each byte of that starts and ends in
-- `text`. The odd spaces and the wide percent sign some languages use come out plain. A plural
-- escape ("|4point:points;") stays as it is, since it's never in the words we look for. Nil for
-- text with a link or an icon in it.
local WIDE = { ["\194\160"] = " ", ["\226\128\175"] = " ", ["\239\188\133"] = "%" }
local function visible(text)
    if text:find("|[HTA]") then
        return nil
    end
    local bytes, starts, ends = {}, {}, {}
    local i = 1
    while i <= #text do
        local code = text:match("^|[cC]%x%x%x%x%x%x%x%x", i) or text:match("^|cn[^:|]*:", i) or text:match("^|[rR]", i)
        if code then
            i = i + #code
        else
            local wide = text:sub(i, i + 1)
            if not WIDE[wide] then
                wide = text:sub(i, i + 2)
            end
            local size = WIDE[wide] and #wide or 1
            local n = #bytes + 1
            bytes[n], starts[n], ends[n] = WIDE[wide] or text:sub(i, i), i, i + size - 1
            i = i + size
        end
    end
    return table.concat(bytes), starts, ends
end

-- Where the percentage `wanted` ends in `plain`, when it's there exactly once.
local function percentEnd(plain, wanted)
    local found
    for shown, last in plain:gmatch("(%d[%d.,]*) ?%%()") do
        if tonumber(shown) == wanted then
            if found then
                return nil
            end
            found = last - 1
        end
    end
    return found
end

-- The flat damage as a phrase can show it: one number, or a range in any language's words ("14 to
-- 18"). Which number isn't checked: the client may work talents, level, or spell damage into it.
local NUMBERS = { "%d[%d.,]*[^%d%%]?[^%d%%]?[^%d%%]?[^%d%%]?[^%d%%]?[^%d%%]?%d[%d.,]*%d", "%d[%d.,]*%d", "%d" }

-- Where `plain` has the words that give the damage, "150% weapon damage plus 15", where the flat
-- damage in them ends, and what we say instead. The language file lists each way the client words
-- it, "what it says => what we say": {p} is the percentage, {d} the one with a dagger, {f} the flat
-- damage, and {v} the estimate. Nil when none of them is there exactly once, as in a language we
-- have no phrases for.
local function findPhrase(p, check, plain)
    for from, to in L.DAMAGEESTIMATES_PHRASES:gmatch("([^\n]+) => ([^\n]+)") do
        -- A phrase without the flat or dagger number the attack has is another attack's.
        if (from:find("{p}", 1, true) ~= nil) == (check ~= nil)
            and (from:find("{f}", 1, true) ~= nil) == (p.base ~= nil)
            and (from:find("{d}", 1, true) ~= nil) == (p.dagger ~= nil) then
            for i = 1, p.base and #NUMBERS or 1 do
                local with = {
                    p = check and "%f[%d.,]" .. check .. " ?%%",
                    d = p.dagger and "%f[%d.,]" .. p.dagger .. " ?%%",
                    f = "%f[%d.,]" .. NUMBERS[i] .. "()",
                }
                local pattern = from:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("{(%a)}", with)
                local first, last, flat = plain:find(pattern)
                if first and not plain:find("^[.,]?%d", last + 1) and not plain:find("^ ?%%", last + 1)
                    and not plain:find(pattern, last + 1) then
                    return first, last, p.base and flat - 1 or nil, to
                end
            end
        end
    end
end

-- `text` with `new` in place of its bytes `from` to `to`. A color that starts or ends inside them
-- goes with them, when its other half is right beside. Nil when it isn't, rather than leave one open.
local function splice(text, from, to, new)
    local before, cut, after = text:sub(1, from - 1), text:sub(from, to), text:sub(to + 1)
    local _, opened = cut:gsub("|[cC][%xn]", "")
    local _, closed = cut:gsub("|[rR]", "")
    if closed == opened + 1 then
        local code = before:match("|[cC]%x%x%x%x%x%x%x%x$") or before:match("|cn[^:|]*:$")
        if not code then
            return nil
        end
        before = before:sub(1, -#code - 1)
    elseif opened == closed + 1 then
        local code = after:match("^|[rR]")
        if not code then
            return nil
        end
        after = after:sub(#code + 1)
    elseif opened ~= closed then
        return nil
    end
    return before .. new .. after
end

-- Whether the estimate goes in the words that give `rule`'s share of weapon damage, "150% weapon
-- damage plus 15" or "weapon damage plus 15" (`describe`).
local function inWords(rule)
    local p, second = rule.parts[1], rule.parts[2]
    if rule.check then
        return not second and INLINE[p.model] or false
    end
    return p.base ~= nil and FLAT[p.model] and (not second or second.model == "bleed") or false
end

-- The game's description with the estimate in it: after the last number it's worked out from (the
-- percentage, or the flat damage added to it), or in place of the whole phrase, since with just the
-- number swapped "90 - 120 weapon damage plus 15" would be wrong. In a language we have no phrases
-- for it can still go after the numbers, when the flat damage is the one we expect. Nil when any of
-- it isn't as expected, and the estimate gets its own line.
local function describe(rule, text, value)
    local plain, starts, ends = visible(text)
    if not plain then
        return nil
    end
    local p = rule.parts[1]
    local at = rule.check and percentEnd(plain, p.dagger and gear(16, p) == 15 and p.dagger or rule.check)
    if rule.check and not at then
        return nil
    end
    if not value:find("|c", 1, true) then
        value = "|cffffffff" .. value .. "|r"
    end
    local first, last, flat, to = findPhrase(p, rule.check, plain)
    if module.db.damagePlace == "replace" then
        return first and splice(text, starts[first], ends[last], (to:gsub("{v}", function() return value end)))
    end
    if first then
        at = flat or at
    elseif not at then
        return nil
    elseif p.base then
        local _, stop, shown = plain:find("(%d+)", at + 1)
        -- A decimal, a thousand, or another percentage isn't the flat damage.
        if not stop or plain:find("^[.,]%d", stop + 1) or plain:find("^ ?%%", stop + 1)
            or math.abs(tonumber(shown) - p.base) >= 1 then
            return nil
        end
        at = stop
    end
    local after = ends[at]
    local close = text:match("^|[rR]", after + 1) -- after a color that ends with the number
    after = after + (close and #close or 0)
    return text:sub(1, after) .. " (" .. value .. ")" .. text:sub(after + 1)
end

-- Where the number that ends right at `stop` in `plain` starts, or nil.
local function numberStart(plain, stop)
    local first = plain:find("^%d", stop) and plain:sub(1, stop):match("()%d[%d.,]*$")
    -- "1 234", as some languages group thousands.
    while first and plain:find("^%d%d%d", first) and plain:find("^%d ", first - 2) do
        first = plain:sub(1, first - 2):match("()%d[%d.,]*$")
    end
    return first
end

-- `text` up to `stop` without the spaces at its end, and without `ending` before them. Nil when it
-- doesn't end so.
local function before(plain, stop, ending)
    stop = #plain:sub(1, stop):gsub(" +$", "")
    if plain:sub(stop - #ending + 1, stop) ~= ending then
        return nil
    end
    return #plain:sub(1, stop - #ending):gsub(" +$", "")
end

-- The damage numbers a spell's text names a damage type for, "14 to 22 Fire damage", from first to
-- last: where each starts and ends, a range as one, its school, and where the words end. The language
-- file has the words (L.DAMAGEESTIMATES_SPELLS), and a number counts only right before them.
local function spellNumbers(plain, own)
    local found, between, to = {}, { "" }, {}
    for kind, words in L.DAMAGEESTIMATES_SPELLS:gmatch("([+~]) ([^\n]+)") do
        local list = kind == "+" and between or to
        list[#list + 1] = words
    end
    for school, words in L.DAMAGEESTIMATES_SPELLS:gmatch("(%d) ([^\n]+)") do
        school = tonumber(school)
        local at = plain:find(words, 1, true)
        while at do
            for _, more in ipairs(between) do
                local stop = before(plain, at - 1, more)
                local first = stop and numberStart(plain, stop)
                if first then
                    for _, word in ipairs(to) do
                        local low = before(plain, first - 1, word)
                        low = low and numberStart(plain, low)
                        if low then
                            first = low
                            break
                        end
                    end
                    found[#found + 1] = { first, stop, school == 0 and own or school, at + #words - 1 }
                    break
                end
            end
            at = plain:find(words, at + #words, true)
        end
    end
    -- The longest words first, so "damage" with no type doesn't count again where a type follows it.
    table.sort(found, function(a, b) return a[1] < b[1] or a[1] == b[1] and a[4] > b[4] end)
    for i = #found, 2, -1 do
        if found[i][1] == found[i - 1][1] then
            table.remove(found, i)
        end
    end
    return found
end

-- Where the number that starts at `first` in `plain` ends.
local function numberEnd(plain, first)
    local last = first + #plain:match("^%d[%d.,]*", first):gsub("[.,]+$", "") - 1
    while plain:find("^ %d%d%d%f[%D]", last + 1) do
        last = last + 4
    end
    return last
end

-- Adds the numbers `plain` heals for to `found`, as `spellNumbers` has its own. The language file has
-- each way the client words one (L.DAMAGEESTIMATES_HEALS, {n} the number), and only the spells in
-- `heals` are asked: the same words can say what a totem's health is.
local function healNumbers(plain, found)
    local at = 1
    while true do
        local first = plain:find("%d", at)
        if not first then
            return
        end
        local last = numberEnd(plain, first)
        for word in L.DAMAGEESTIMATES_SPELLS:gmatch("~ ([^\n]+)") do
            local _, stop = plain:find("^ *" .. word:gsub("%p", "%%%0") .. " *%f[%d]", last + 1)
            if stop then
                last = numberEnd(plain, stop + 1)
                break
            end
        end
        for left, right in L.DAMAGEESTIMATES_HEALS:gmatch("([^\n]-){n}([^\n]*)") do
            if plain:sub(max(1, first - #left), first - 1) == left
                and plain:sub(last + 1, last + #right) == right and not plain:find("^ ?%%", last + 1) then
                found[#found + 1] = { first, last, "heal", last }
                break
            end
        end
        at = last + 1
    end
end

-- A number as the game writes it, "1,234", "1.234", "1 234", or "0,5".
local function parse(text)
    text = text:gsub("[., ](%d%d%d)%f[%D]", "%1"):gsub(",", ".")
    return tonumber(text)
end

-- The lowest and highest of a number or range `spellNumbers` found.
local function bounds(plain, n)
    local text = plain:sub(n[1], n[2])
    local high = numberStart(text, #text)
    return parse(text:match("^%d[%d.,]*%d") or text:match("^%d")), parse(text:sub(high))
end

-- Where `n`'s words for a total go from and to in `plain`, "12 Fire damage over 8 sec", and what goes
-- before and after the number and its damage type instead, "3 Fire damage every 2 sec over 8 sec". The
-- language file lists each way the client words it and ours (L.DAMAGEESTIMATES_TICKS): {n} is the
-- number with its type, {d} the duration, and {e} how often. The duration has to be the ticks' own, so
-- anything that changed one of them leaves the total. `from` is where the number before it ends.
local function perTick(plain, n, from)
    local seconds = n.period / 1000
    local lasts = INT_SPELL_DURATION_SEC:format(seconds * n.ticks)
    local with = {
        d = lasts,
        e = seconds == 1 and L.DAMAGEESTIMATES_EACH
            or L.DAMAGEESTIMATES_EVERY:format(INT_SPELL_DURATION_SEC:format(seconds)),
    }
    for theirs, ours in L.DAMAGEESTIMATES_TICKS:gmatch("([^\n]+) => ([^\n]+)") do
        local left, right = theirs:gsub("{([de])}", with):match("^(.*){n}(.*)$")
        local first, last = n[1] - #left, n[4] + #right
        if first > from and plain:sub(first, n[1] - 1) == left and plain:sub(n[4] + 1, last) == right
            and not (first > 1 and plain:find("^%d", first) and plain:find("^[%d.,]", first - 1)) then
            return first, last, ours:gsub("{([de])}", with):match("^(.*){n}(.*)$")
        end
    end
end

-- The game's text with its own damage numbers and their damage type in that type's color, and healing
-- in its own, with Damage Type Colors on. A number with an estimate (`low` to `high`) gets that too, by
-- Estimate Placement, and one that's the total of `ticks` is written per tick. One with a color code in
-- it, or right before it, already has a color and keeps it. Nil when an estimate can't go in its place.
local function dress(id, text, plain, starts, ends, found)
    if module.db.damageColors and heals:Get(id) then
        healNumbers(plain, found)
        table.sort(found, function(a, b) return a[1] < b[1] end)
    end
    for i = #found, 1, -1 do
        local n = found[i]
        local ticks, from, to, left, right = 1, nil, nil, nil, nil
        if n.ticks then
            from, to, left, right = perTick(plain, n, i > 1 and found[i - 1][4] or 0)
            if from and not text:sub(starts[from], ends[to]):find("|", 1, true) then
                ticks = n.ticks
            end
        end
        local value = n.low and module.db.damagePlace ~= "line" and range(n.low / ticks, n.high / ticks)
        local first, last, stop = starts[n[1]], ends[n[2]], ends[n[4]]
        local shown, rest = text:sub(first, last), text:sub(last + 1, stop)
        if ticks > 1 then
            local low, high = bounds(plain, n)
            shown = range(low / ticks, high / ticks)
            first, stop = starts[from], ends[to]
        else
            left, right = "", ""
        end
        local color = module.db.damageColors and (value or n[3] ~= 1)
            and (n[3] == "heal" and ns.Colors.HEALING or ns.Colors.SCHOOLS[n[3]])
        local bare = not text:sub(first, stop):find("|", 1, true)
            and not text:sub(1, first - 1):find("|c%x%x%x%x%x%x%x%x$")
        local replace = module.db.damagePlace == "replace"
        if color and bare then
            if value then
                shown = replace and value or shown .. " (" .. value .. ")"
            end
            text = text:sub(1, first - 1) .. left .. ns.Colors.Text(color, shown .. rest) .. right .. text:sub(stop + 1)
        elseif ticks > 1 then
            if value then
                value = color and ns.Colors.Text(color, value) or "|cffffffff" .. value .. "|r"
                shown = replace and value or shown .. " (" .. value .. ")"
            end
            text = text:sub(1, first - 1) .. left .. shown .. rest .. right .. text:sub(stop + 1)
        elseif value then
            value = color and ns.Colors.Text(color, value) or "|cffffffff" .. value .. "|r"
            if replace then
                text = splice(text, first, last, value)
                if not text then
                    return nil
                end
            else
                local close = text:match("^|[rR]", last + 1)
                last = last + (close and #close or 0)
                text = text:sub(1, last) .. " (" .. value .. ")" .. text:sub(last + 1)
            end
        end
    end
    return text
end

-- Whether the game's number `low` to `high` is about what we work out for a part, or for one tick of it
-- (`each`). The game works spell damage and bonuses into its numbers (docs/damage-estimates.md), but
-- maybe not all of them, so what it could have left out counts too.
local function fits(id, p, low, high)
    local mean = (low + high) / 2
    for i = 0, p.model == "mana" and 5 or 3 do
        without.power, without.mana, without.mods = i == 2 or i == 3, i > 3, i % 2 == 1
        local ok, a, b, count = pcall(component, id, p)
        without.power, without.mana, without.mods = nil, nil, nil
        if not ok or not a or not b then
            return false
        end
        local ours, ticks = (a + b) / 2, count or 1
        if p.each then
            ours, ticks = ours / ticks, 1
        end
        -- Each tick is rounded, and each end of a range.
        if math.abs(mean - ours) <= 1 + ticks / 2 + ours / 50 then
            return true
        end
    end
    return false
end

-- Tells `n`, a total, how many ticks it's of and how long each takes, when Damage per Tick is on. Not
-- where they grow (a ramp isn't a whole number of them), or one would show as nothing.
local function split(n, plain, item, ticks)
    local low = bounds(plain, n)
    if module.db.damageTicks and item.part.period and ticks and ticks > 1 and ticks == floor(ticks)
        and low and low / ticks >= 0.5 and (not n.low or n.low / ticks >= 0.5) then
        n.ticks, n.period = ticks, item.part.period
    end
end

-- The numbers in the game's text for `rule`'s parts, when it has as many as it should. Which of them is a
-- part's is known (`at`, `of`), from the client's own descriptions. A possible proc has none.
local function ownNumbers(rule, plain)
    for _, p in ipairs(rule.parts) do
        if not p.at and p.model ~= "overload" and p.model ~= "bleed" then
            return nil
        end
    end
    local found = spellNumbers(plain, rule.parts[1].school)
    return #found == rule.parts[1].of and found or nil
end

-- What the game's own number is about, worked out as it does: all of a part's damage or one tick of it.
local function reference(id, p, power)
    without.power, without.mana = not power or p.value == "flat" or nil, true
    local ok, low, high, count = pcall(component, id, p)
    without.power, without.mana = nil, nil
    if ok and low and high then
        return (low + high) / 2 / (p.each and count or 1)
    end
end

-- How far off the game's number may be and still be the same thing.
local LEAST, MOST = 0.4, 2.5

-- Makes each estimate agree with the game's own number, where that is all the client works out for it:
-- its bonuses are in there, so what ours lacks is one we don't know, and counts for ours too, and for
-- the same spell's `proc`.
local function calibrate(id, rule, items, proc, lines)
    for i = 2, #lines do
        local text = object(lines[i]).leftText
        local plain = ns.IsText(text, true) and visible(text)
        local found = plain and ownNumbers(rule, plain)
        if found then
            for _, item in ipairs(items) do
                local p = item.part
                local low, high = bounds(plain, found[p.at])
                if p.value and low and high and not fits(id, p, low, high) then
                    local mean = reference(id, p, true)
                    local off = mean and mean > 0 and (low + high) / 2 / mean
                    if off and off >= LEAST and off <= MOST then
                        item.low, item.high = item.low * off, item.high * off
                        if proc then
                            proc.low, proc.high = proc.low * off, proc.high * off
                        end
                    end
                end
            end
            return
        end
    end
end

-- Whether a number of the game's could be the one for `item`: about its size, with or without power.
local function likely(id, item, low, high)
    local p, mean = item.part, (low + high) / 2
    local most = (item.low + item.high) / 2 / (p.each and item.count or 1)
    if p.model == "fire" or p.model == "seal" then
        return true -- the game's range is for the fastest to the slowest weapon, ours for the one worn
    end
    local least = reference(id, p, false)
    return least and mean >= min(least, most) * LEAST and mean <= max(least, most) * MOST or false
end

-- Gives each estimate to the game's number it goes with, as its `low` and `high`. False unless every
-- one has a number of its own.
local function places(id, items, plain, found)
    local only = items[1]
    if #items == 1 and only.part.combo then
        -- A line for each combo point, each more than the one before.
        local last = 0
        for i = 1, #found do
            local low, high = bounds(plain, found[i])
            if not low or not high or low + high <= last then
                return false
            end
            last = low + high
        end
        if #found ~= 5 then
            return false
        end
        local points = number(GetComboPoints("player", "target"))
        found[points].low, found[points].high = only.low, only.high
        for i = 1, #found do
            -- Rupture has one more tick for each point.
            split(found[i], plain, only, only.count and only.count + (only.part.model == "rupture" and i - points or 0))
        end
        return true
    end
    for _, item in ipairs(items) do
        local n = item.part.at and #found == item.part.of and found[item.part.at]
        if not n then
            return false
        end
        local low, high = bounds(plain, n)
        if not low or not high or not likely(id, item, low, high) then
            return false
        end
        local count = item.part.each and item.count or 1
        n.low, n.high = item.low / count, item.high / count
        if count == 1 then
            split(n, plain, item, item.count)
        end
    end
    return true
end

-- The value for the estimate's own line, then, when it may go in the description instead, what that
-- needs: `words`, the value for the words that give a share of weapon damage, or `items`, each part's
-- low and high for the game's own numbers; and `rest`, what still needs a line of its own.
local function estimate(id, lines)
    local rule = spells:Get(id)
    if not rule then
        if module.db.damageLearn and matches(lines, {}) then
            return module:Observed(id)
        end
        return nil
    end
    if not ns.IsTrue(ns.Spellbook.IsKnown(id)) then
        return nil
    end
    local ok = matches(lines, rule)
    if not ok then
        return nil
    end
    if rule.rank > 0 and ns.Spellbook.Rank(id) ~= rule.rank then
        return nil
    end
    if rule.parts[1].model == "icezero" and module.db.damageLearn and spellPower(5) > 0 then
        return module:Observed(id)
    end
    local proc
    local school = rule.parts[1].school
    local low, high, bonus, selected = 0, 0, rule.bonus, false
    local items, numbered = {}, true
    for _, p in ipairs(rule.parts) do
        local judge = p.model == "judge" or p.model == "command"
        if p.model == "overload" or p.model == "bleed" then
            if talent(p.extra) > 0 then
                local a, b = component(id, p)
                proc = { low = a, high = b, school = p.school }
            end
        elseif not judge or buff(p.extra) then
            assert(not judge or not selected)
            local a, b, count = component(id, p)
            if p.model == "command" then
                a, b, bonus = a / 2, b / 2, 100
            end
            selected = true
            items[#items + 1] = { part = p, low = a, high = b or a, count = count }
            numbered = numbered and NUMBERED[p.model] or false
        end
    end
    if not selected then
        return nil
    end
    if numbered and school ~= 1 then
        calibrate(id, rule, items, proc, lines)
    end
    for _, item in ipairs(items) do
        low, high = low + item.low, high + item.high
    end
    local value = colored(low, high, school)
    local place
    if rule.tag ~= "limit" then
        if inWords(rule) then
            place = module.db.damagePlace ~= "line" and { rule = rule, words = value } or nil
        elseif numbered and (module.db.damagePlace ~= "line" or module.db.damageTicks) then
            place = { items = items, school = school }
        end
    end
    if proc then
        proc = colored(proc.low, proc.high, proc.school) .. " " .. L.DAMAGEESTIMATES_PROC
        if place then
            place.rest = proc
        end
        return value .. " + " .. proc, place
    elseif rule.tag == "limit" then
        return value .. " " .. L.DAMAGEESTIMATES_LIMIT
    elseif bonus then
        local factor = 1 + bonus / 100
        local more = "(+" .. bonus .. "%) " .. colored(low * factor, high * factor, school)
        if place then
            place.rest = more
        end
        return value .. "  " .. more, place
    elseif rule.tag == "proc" then
        return value .. " " .. L.DAMAGEESTIMATES_PROC, place
    elseif rule.tag == "total" then
        return value .. " " .. L.DAMAGEESTIMATES_TOTAL, place
    elseif rule.tag == "base" then
        value = value .. " " .. L.DAMAGEESTIMATES_BASE
        if place then
            place.words = value
        end
        return value, place
    elseif rule.tag == "first" then
        return value .. " " .. L.DAMAGEESTIMATES_FIRST, place
    end
    return value, place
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
local function spellOf(tooltip, data, macro)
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
    return ns.IsNumber(id) and id or nil
end

-- What a line says, whatever its colors and spaces.
local function words(text)
    return (ns.Text.Plain(text):gsub("%s+", ""))
end

-- The tooltip's font string for `line`, and its text as shown. Nil when no line says what the game
-- gave us, as when another addon changed it first.
local function shownLine(tooltip, line)
    local wanted = words(line.leftText)
    for i = 2, tooltip:NumLines() do
        local left = ns.Text.LeftLine(tooltip, i)
        local now = left and left:GetText()
        if ns.IsText(now, true) and words(now) == wanted then
            return left, now
        end
    end
end

-- Puts what `change` makes of the text in the tooltip's line it's for, and says whether it did. It
-- works on the text as shown, so a color another addon gave it stays.
local function rewrite(tooltip, lines, change)
    for i = 2, #object(lines) do
        local line = object(lines[i])
        if ns.IsText(line.leftText, true) then
            local left, now = shownLine(tooltip, line)
            local text = left and change(now)
            if text and text ~= now then
                left:SetText(text) -- the tooltip sizes itself after its post-calls
                return true
            end
        end
    end
    return false
end

-- The estimate in the game's own text. False when it has no certain place there.
local function putInText(tooltip, id, lines, place)
    return rewrite(tooltip, lines, function(now)
        if place.words then
            return describe(place.rule, now, place.words)
        end
        local plain, starts, stops = visible(now)
        local found = plain and spellNumbers(plain, place.school) or {}
        return found[1] and places(id, place.items, plain, found) and dress(id, now, plain, starts, stops, found)
    end)
end

-- Damage Type Colors on the game's own numbers, for a heal, or a spell we know the damage type of. It
-- needs no estimate, so it works where one can't be made. An attack given as a share of weapon damage
-- is left alone: the numbers in its words aren't damage by themselves. A seal's judgement is.
local function colorText(tooltip, id, lines)
    local rule = spells:Get(id)
    local school = rule and rule.parts[1].school
    if (not rule or school == 1 or inWords(rule) and not rule.tag) and not heals:Get(id) then
        return
    end
    rewrite(tooltip, lines, function(now)
        local plain, starts, stops = visible(now)
        return plain and dress(id, now, plain, starts, stops, school and spellNumbers(plain, school) or {})
    end)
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
    local found, id = pcall(spellOf, tooltip, data, macro)
    if not found or type(id) ~= "number" then
        return
    end
    -- Restricted stat and aura APIs can refuse the read altogether.
    local ok, value, place = pcall(estimate, id, data.lines)
    if not ok then
        value, place = nil, nil
    end
    local done, placed = false, false
    if place then
        done, placed = pcall(putInText, tooltip, id, data.lines, place)
    end
    if done and placed then
        if module.db.damagePlace ~= "line" then
            value = place.rest
        end
        added = true
    elseif module.db.damageColors then
        pcall(colorText, tooltip, id, data.lines)
    end
    if value then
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

function module:OnEnable()
    if not self:SupportsBuild() then
        return
    end
    self:SyncLearning()
    self:HookScript(GameTooltip, "OnTooltipCleared", cleared)
    self:TooltipPostCall(Enum.TooltipDataType.Spell, onSpell)
    if Enum.TooltipDataType.Macro then
        self:TooltipPostCall(Enum.TooltipDataType.Macro, onMacro)
    end
end

function module:OnDisable()
    self:SyncLearning()
    cleared()
end

function module:OnOptionChanged(key)
    if key == "damageLearn" then
        self:SyncLearning()
    end
end
