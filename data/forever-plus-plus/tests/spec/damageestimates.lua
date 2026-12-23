-- Feed Blizzard's spell post-call through the real module toggle, gear and spellbook helpers.
local T = ...
local eq, game = T.eq, T.game
local path = package.path
package.path = "tools/datagen/?.lua;" .. path
local generator = dofile("tools/datagen/damage.lua")
package.path = path
eq(generator.Build({}, nil, "tools/datagen/generate.lua", "."), T.Read(generator.path),
    "damage: the reviewed snapshot reproduces the shipped file")
local tip, post, clear, calls, lines = {}, nil, nil, 0, {}
local secret = "<secret>"
game.secret = secret
local build, known, rank, primary = "71619", true, 1, nil
local main, off, ranged, ap, physical, aura = 41, 19, 91, 140, 1, nil
local durability, forbidden, restricted = 20, false, false
local macroPost, subtype, shown, slot = nil, "spell", 14251, 4
Enum.TooltipDataType = { Spell = 1, Macro = 25 }
GetActionInfo = function(action)
    assert(action == 4)
    return "macro", shown, subtype
end
function tip:GetOwner() return { action = slot } end
BreakUpLargeNumbers = tostring
GetBuildInfo = function() return "1.60.1", build, "", 16001 end
C_Spell = { GetSpellSubtext = function() return "Rank " .. rank end }
C_SpellBook = { IsSpellKnown = function() return known end }
local level, form, cp, power, mana, rap, sp, speed = 60, 1, 5, 60, 1000, 200, 100, "2.00"
local nodes, points = {}, { [135481] = 3 }
local ammo, damage, second = 100, "11 - 16 Damage", "20 - 30 Damage"
GetInventoryItemID = function(_, index) if index == 0 then return 2512 end end
GetInventoryItemCount = function() return ammo end
game.cachedItems[2512] = { 2512, "", "", "", 1, 6, 2 }
UnitLevel = function() return level end
UnitHealthMax = function() return 2500 end
UnitRangedAttackPower = function() return rap, 0, 0 end
GetSpellBonusDamage = function() return sp end
UnitPowerMax = function() return mana end
UnitPower = function() return power end
GetComboPoints = function() return cp end
GetShapeshiftFormID = function() return form end
GetShieldBlock = function() return 28 end
Enum.PowerType = { Mana = 0, Rage = 1, Energy = 3 }
C_Spell.GetSpellPowerCost = function()
    return { { type = 1, minCost = 15, cost = 60 }, { type = 3, minCost = 35, cost = 60 } }
end
C_TooltipInfo = { GetInventoryItem = function(_, index)
    return { lines = { { leftText = index == 17 and second or damage, rightText = speed and "Speed " .. speed } } }
end }
C_ClassTalents = { GetActiveConfigID = function() return 4 end }
C_Traits = {
    GetConfigInfo = function() return { treeIDs = { 1 } } end,
    GetTreeNodes = function() return nodes end,
    GetNodeInfo = function(_, key)
        return { entryIDs = { key }, activeRank = points[key] or 0, activeEntry = { entryID = key } }
    end,
    GetEntryInfo = function(_, key) return { definitionID = key } end,
}
C_Secrets = { ShouldAurasBeSecret = function() return restricted end }
C_UnitAuras = { GetPlayerAuraBySpellID = function(id)
    if aura == secret or aura and aura.spellId == id then return aura end
end }
GetInventoryItemDurability = function() return durability, 50 end
UnitDamage = function() return main, 59, off, 29, 0, 0, physical end
UnitRangedDamage = function() return 2.8, ranged, 113, 0, 0, 1 end
UnitAttackPower = function() return ap, 30, -20 end
for slot = 16, 18 do
    local link = "item:" .. slot
    game.worn[slot] = link
    game.cachedItems[link] = { slot, "", "", "", 1, 2, slot == 18 and 2 or 15 }
end
GameTooltip = tip
function tip:IsForbidden() return forbidden end
function tip:GetPrimaryTooltipData() return primary end
function tip:HookScript(script, fn)
    assert(script == "OnTooltipCleared" and not clear)
    clear = fn
end
function tip:AddDoubleLine(label, value)
    lines[#lines + 1] = { label, value }
end
TooltipDataProcessor = { AddTooltipPostCall = function(kind, fn)
    if kind == Enum.TooltipDataType.Macro then
        assert(not macroPost)
        macroPost = fn
        return
    end
    assert(kind == Enum.TooltipDataType.Spell)
    post, calls = fn, calls + 1
end }
local c = T.Core()
local ns = c.ns
for _, path in ipairs({ "Locales/enUS/Units", "Lib/GameData", "Lib/Equipment", "Lib/Durability", "Lib/Ammo",
    "Lib/ActionButtons", "Lib/Spellbook", "Lib/Generated/DamageEstimates", "Modules/Units/DamageEstimates" }) do
    T.load(path, ns)
end
c.Login()
ns.Print = function() end
local function toggle() SlashCmdList.FOREVERPLUSPLUS("toggle DamageEstimates") end
eq(calls, 0, "damage: no post-call by default")
eq(macroPost, nil, "damage: macro hook also off by default")
eq(clear, nil, "damage: no scripts by default")
build = "71347"
local warning = ns.modules.DamageEstimates.notice[1]
eq(warning.shown(), true, "damage: explain why estimates cannot run on this build")
toggle()
eq(calls, 0, "damage: no hook for an unreviewed build")
toggle()
build = "71619"
eq(warning.shown(), false, "damage: no build warning on supported clients")
toggle()
eq(calls, 1, "damage: registered after opt-in")

local function hover(id, text, appended)
    clear(tip)
    lines = {}
    local data = { id = id, lines = { { leftText = "Ability" }, { leftText = text } } }
    primary = appended and {} or data
    post(tip, data)
    post(tip, data)
    assert(#lines <= 1 and data.lines[2].leftText == text)
    if lines[1] then
        assert(lines[1][1] == ns.L.DAMAGEESTIMATES_LINE)
        return lines[1][2]
    end
end
local riposte = "Deals 150% weapon damage."
eq(hover(14251, riposte), "62 - 89", "damage: Riposte rounds each endpoint once")
main = 48
eq(hover(14251, "150 % Waffenschaden"), "72 - 89", "damage: new gear, translated wording")
aura = { spellId = 1259812 }
eq(hover(14251, riposte), "79 - 97", "damage: applicable Eureka before rounding")
aura = secret
eq(hover(14251, riposte), nil, "damage: secret aura")
aura, restricted = nil, true
eq(hover(14251, riposte), nil, "damage: unknown aura state")
eq(hover(1329283, "50% weapon damage"), "10 - 15", "damage: Shank off hand, no extra penalty")
restricted, rank = false, 2
eq(hover(1329549, "50% weapon damage"), "10 - 15", "damage: Shank rank two")
eq(hover(1329283, "50% weapon damage"), nil, "damage: mismatched rank")
eq(hover(19503, "50% weapon damage"), "46 - 57", "damage: Scatter Shot uses ranged endpoints")
game.cachedItems["item:18"][7] = 15
eq(hover(19503, "50% weapon damage"), nil, "damage: wrong weapon subclass")
game.cachedItems["item:18"][7] = 2
aura = { spellId = 415407 }
eq(hover(19503, "50% weapon damage"), nil, "damage: unverified Rapid Killing rank")
aura, physical = nil, 1.2
for i, id in ipairs({ 23881, 23892, 23893, 23894 }) do
    rank = i
    local flat = ({ 30, 37, 43, 48 })[i]
    eq(hover(id, "45% AP plus " .. flat .. " and 10% speed"), ({ "117", "125", "133", "139" })[i],
        "damage: Bloodthirst rank " .. i .. " includes positive and negative AP buffs and physical modifier")
end
aura = { spellId = 1259813 }
eq(hover(23894, "45% AP plus 48"), "152", "damage: Bloodthirst with Eureka")
aura = nil
ap = secret
eq(hover(23894, "45% AP plus 48"), nil, "damage: secret AP")
ap, physical = 140, secret
eq(hover(23894, "45% AP plus 48"), nil, "damage: secret multiplier")
physical = 1
eq(hover(23894, "45% AP plus 50"), nil, "damage: unknown tuning")
physical, main = 1, secret
eq(hover(14251, riposte), nil, "damage: secret endpoint")
main, durability = 41, 0
eq(hover(14251, riposte), nil, "damage: broken weapon")
durability, game.worn[16] = 20, nil
eq(hover(14251, riposte), nil, "damage: empty hand")
game.worn[16], known = "item:16", false
eq(hover(14251, riposte), nil, "damage: unknown ability")
known, forbidden = true, true
eq(hover(14251, riposte), nil, "damage: forbidden tooltip")
forbidden = false
eq(hover(14251, riposte, true), nil, "damage: appended spell")
eq(hover(14251, secret), nil, "damage: secret description")
eq(hover(secret, riposte), nil, "damage: secret ID")
eq(hover(123456, riposte), nil, "damage: unsupported spell")
eq(hover(14251, "151% weapon damage"), nil, "damage: changed coefficient")
eq(hover(14251, "0.150% weapon damage"), nil, "damage: decimal coefficient")
eq(hover(14251, "150\194\160%"), "62 - 89", "damage: nonbreaking space")
eq(hover(14251, "150\239\188\133"), "62 - 89", "damage: full-width percent")
-- (roll + 160 flat - 0.3 s of 150 AP / 14) at 150%.
rank = 4
eq(hover(21553, "150% weapon damage plus 160"), "297 - 324", "damage: Mortal Strike's percent scales its flat amount")
rank = 1
for id, rule in pairs(ns.TableData.damageEstimates) do
    for _, part in ipairs(rule.parts) do
        local seen = {}
        for _, m in ipairs(part.mods or {}) do
            assert(m[1] ~= "a" or not seen[m[2]], "damage: one bonus for each aura, spell " .. id)
            seen[m[2]] = m[1] == "a"
        end
    end
end
toggle()
eq(hover(14251, riposte), nil, "damage: disabled")
toggle()
eq(calls, 1, "damage: re-enabling does not stack hooks")
eq(hover(14251, riposte), "62 - 89", "damage: re-enabled")

-- Each generated cast enters through the enabled tooltip callback, including every
-- ranked spell and each seal alternative. The curve IDs come from the shipped seed.
local total = 0
for _, rule in pairs(ns.TableData.damageEstimates) do
    for _, part in ipairs(rule.parts) do
        if part.model == "overload" or part.model == "bleed" then
            nodes[#nodes + 1] = part.extra
        end
        for _, m in ipairs(part.mods or {}) do
            if m[1] == "b" then
                nodes[#nodes + 1] = m[3]
            elseif m[1] ~= "a" then
                nodes[#nodes + 1] = m[2]
            end
        end
    end
end
local shield = { 17, "", "", "INVTYPE_SHIELD", 1, 4, 6 }
local dagger = game.cachedItems["item:17"]
for id, rule in pairs(ns.TableData.damageEstimates) do
    total = total + 1
    local first = rule.parts[1]
    game.cachedItems["item:16"][7] = (first.model == "sword" or first.model == "axe") and 7 or 15
    sp = first.model == "icezero" and 0 or 100
    rank, form = rule.rank, first.form == 144 and 5 or 1
    game.cachedItems["item:17"] = first.model == "shield" and shield or dagger
    local text = (rule.check or 0) .. "% plus " .. (first.base or 0)
    if first.model == "judge" then
        for _, seal in ipairs(rule.parts) do
            aura = { spellId = seal.extra }
            eq(hover(id, text) ~= nil, true, "damage: seal " .. seal.extra)
        end
        aura = nil
        eq(hover(id, text), nil, "damage: no damaging seal")
    else
        eq(hover(id, text) ~= nil, true, "damage: cast " .. id .. " rank " .. rule.rank)
    end
    if rank > 0 then
        rank = rank + 1
        eq(hover(id, text), nil, "damage: wrong rank " .. id)
    end
end
game.cachedItems["item:16"][7] = 15
sp = 100
eq(total, 653, "damage: coverage reconciled with the pinned audit")
game.cachedItems["item:17"] = dagger
rank, form, main, level = 1, 1, 41, 60
eq(hover(53, "150%"), "72 - 99", "damage: normalized dagger with flat scaled inside percent")
points[135290] = 5
eq(hover(53, "150%"), "86 - 118", "damage: Opportunity rank five")
points[135290] = 0
speed = "2,00"
eq(hover(53, "150 %"), "72 - 99", "damage: decimal comma")
speed = nil
eq(hover(53, "150%"), nil, "damage: no fallback to haste-adjusted speed")
speed = "2.00"
eq(hover(14278, "125% (180%)"), "68 - 100", "damage: Ghostly Strike dagger override")
eq(hover(399956, "100% and 50%"), "143 - 171  (+50%) 215 - 257", "damage: both Mutilate hits")
eq(hover(1082, "140%"), "95 - 120", "damage: cat weapon and flat")
form = 5
eq(hover(1082, "140%"), nil, "damage: wrong form")
form, rank = 8, 3
eq(hover(414644, "20%"), "58 - 62 (first)", "damage: Lacerate first hit and bleed")
form, rank = 1, 1
eq(hover(1079, "5 points"), "230 (total)", "damage: Rip caps only the AP part at four points")
cp = 0
eq(hover(1079, "5 points"), nil, "damage: no combo points")
cp = 5
eq(hover(5308, "Rage"), "260", "damage: Execute uses minimum cost")
power = secret
eq(hover(5308, "Rage"), nil, "damage: no secret power arithmetic")
power = 60
eq(hover(1978, "Sting"), "65 (total)", "damage: Serpent Sting uses ranged AP")
rap = secret
eq(hover(1978, "Sting"), nil, "damage: secret ranged AP")
rap = 200
eq(hover(589, "Pain"), "150 (total)", "damage: six ticks")
points[135360] = 2
eq(hover(589, "Pain"), "200 (total)", "damage: extra duration")
points[135355] = 1
eq(hover(15407, "Pain"), "135 (total)", "damage: geometric Mind Flay ramp")
points[135355] = secret
eq(hover(15407, "Pain"), nil, "damage: secret trait rank")
points[135355] = 0
eq(hover(133, "Fireball"), "52 - 80 (total)", "damage: capped level, school power, direct and burn")
level = 1
eq(hover(133, "Fireball"), "51 - 79 (total)", "damage: low level")
level = 60
eq(hover(1326079, "5%"), "279 - 341", "damage: additional SP from mana")
mana = secret
eq(hover(1326079, "5%"), nil, "damage: secret maximum mana")
mana = 1000
eq(hover(324, "Shield"), "40 (per proc)", "damage: referenced shield hit")
eq(hover(402174, "Penance"), "191 (total)", "damage: first bolt plus two ticks")
sp = secret
eq(hover(133, "Fireball"), nil, "damage: secret spell power")
sp = 100
rank = 2
eq(hover(400640, "300%"), "46 - 52  (+300%) 184 - 208", "damage: Ice Lance frozen alternative")
rank = 1
eq(hover(412758, "25%"), "165 - 192  (+25%) 206 - 240", "damage: Incinerate alternative")
eq(hover(23922, "Shield"), nil, "damage: no shield")
game.cachedItems["item:17"] = shield
eq(hover(23922, "Shield"), "477 - 495", "damage: measured block value")
eq(hover(1680, "Whirlwind"), "38 - 56", "damage: no off hand when shield equipped")
eq(hover(19434, "Aimed Shot"), "142 - 164 (base only)", "damage: only shot base, no arbitrary residual")
speed = "3.50"
eq(hover(19434, "Aimed Shot"), "121 - 143 (base only)", "damage: subtract excess RAP, no second ammo")
points[134466] = 2
eq(hover(2643, "Multi-Shot"), "89 - 113 (base only)", "damage: Barrage on one arrow")
points[134466], speed = 0, "2.80"
eq(hover(2643, "Multi-Shot"), "91 - 113 (base only)", "damage: unchanged at normalized speed")
ammo = 0
eq(hover(19434, "Shot"), nil, "damage: empty ammo slot")
ammo = secret
eq(hover(2643, "Shot"), nil, "damage: unreadable ammo")
ammo, game.cachedItems[2512][7] = 100, 3
eq(hover(2643, "Shot"), nil, "damage: bullet with bow")
game.cachedItems["item:18"][7] = 3
eq(hover(2643, "Shot"), "91 - 113 (base only)", "damage: gun with bullet")
game.cachedItems["item:18"][7], game.cachedItems[2512][7] = 2, 2
speed = "2.00"
eq(hover(1310687, "Shot"), nil, "damage: no Sniper Shot extrapolation")
eq(hover(13795, "Trap"), nil, "damage: conflicting trap reports")
eq(hover(1766, "Kick"), nil, "damage: numeric only")

eq(hover(1260189, "4%"), "100 (max)", "damage: max health racial")
eq(hover(8129, "Drain"), "99 - 105 (max)", "damage: full mana drain")
points[134220] = 2
eq(hover(403, "Bolt"), "55 - 64 + 28 - 32 (per proc)", "damage: overload shown separately")
points[134449] = 1
eq(hover(1495, "Bite"), "53 - 71 + 21 - 28 (per proc)", "damage: optional Lacerating Strikes")
points[134470], aura = 2, { spellId = 415407 }
eq(hover(19503, "50%"), "55 - 68", "damage: Rapid Killing active rank")
aura = nil
points[134225] = 2
eq(hover(8190, "Magma"), "466 (total)", "damage: Magma Totem includes last pulse and Trial by Fire")
eq(hover(467, "Thorns"), "9 (per proc)", "damage: Thorns includes the caster's Nature bonus")
eq(hover(7294, "Aura"), "11 (per proc)", "damage: Retribution Aura includes six percent of Holy power")
eq(hover(20375, "70%"), "49 - 62 (per proc)", "damage: Seal of Command scales the SP term")
aura = { spellId = 20162 }
eq(hover(20375, "70%"), nil, "damage: no mixed Holy estimate under Seal of the Crusader")
aura = { spellId = 20375 }
eq(hover(20271, "Judgement"), "89 - 96  (+100%) 177 - 192", "damage: Judgement reads active seal")
aura = nil
eq(hover(21084, "Righteousness"), "14 (per proc)", "damage: Seal of Righteousness one hand")
game.cachedItems["item:16"][4] = "INVTYPE_2HWEAPON"
game.cachedItems["item:16"][7] = 8
eq(hover(21084, "Righteousness"), "17 (per proc)", "damage: Seal of Righteousness two hands")
eq(hover(17364, "100%"), "55 - 73", "damage: normalized two-handed weapon")
game.cachedItems["item:16"][4] = "INVTYPE_WEAPON"
game.cachedItems["item:16"][7] = 15
eq(hover(8024, "Fire"), "17 (per proc)", "damage: fire proc includes speed and spell power")
eq(hover(8232, "Wind"), "95 - 131 (per proc)", "damage: two Windfury weapon swings")
points[134211] = 3
eq(hover(8232, "Wind"), "100 - 136 (per proc)", "damage: Windfury AP curve")
eq(hover(13960, "Sword"), nil, "damage: no eligible Hack and Slash weapon")
eq(hover(5740, "Rain"), "199 (total)", "damage: Rain of Fire linked rank")
eq(hover(10, "Blizzard"), "230 (total)", "damage: Blizzard waves")
eq(hover(772, "Rend"), "24 (total)", "damage: AP per tick")
rank = 8
eq(hover(11300, "Finisher"), "918 - 1025", "damage: Eviscerate per point")
rank = 2
eq(hover(22568, "Bite"), "300 - 320", "damage: Ferocious Bite energy plus combo points")
eq(hover(23923, "Shield Slam"), nil, "damage: unmeasured rank skipped")

rank = 6
eq(hover(11290, "Garrote"), "685 (total)", "damage: six ticks")
points[135248], points[135290] = 1, 5
eq(hover(11290, "Garrote"), "1233 (total)", "damage: Blood Splatter and Opportunity")
points[135248], points[135290] = 0, 0
for i, value in ipairs({ 193, 278, 378, 480, 593 }) do
    cp = i
    eq(hover(11275, "Rupture"), value .. " (total)", "damage: Rupture point " .. i)
end
points[135248], points[135282] = 1, 3
eq(hover(11275, "Rupture"), "1061 (total)", "damage: Serrated Blades and extended ticks")
cp = secret
eq(hover(11275, "Rupture"), nil, "damage: unreadable combo points")
cp, points[135248], points[135282] = 5, 0, 0
rank = 5
eq(hover(11274, "Rupture"), nil, "damage: unknown rank AP slope")
eq(hover(11289, "Garrote"), nil, "damage: no cross-rank bleed guess")
eq(hover(9894, "Rip"), "800 (total)", "damage: Rip five")
eq(hover(22829, "Bite"), "961 - 1023", "damage: Bite five uses 3.1 extra energy")
rank = 4
eq(hover(9904, "Rake"), "241 (total)", "damage: rank four hit and three ticks")
rank = 3
points[134385] = 5
eq(hover(9827, "Pounce"), "229 (total)", "damage: Pounce Bleed three with Genesis")
points[134385] = 0
eq(hover(1240044, "300%"), nil, "damage: unmeasured nonzero SP")
sp = 0
eq(hover(1240044, "300%"), "44 - 52  (+300%) 177 - 207", "damage: zero power removes hidden Ice Lance term")
sp = secret
eq(hover(1240044, "300%"), nil, "damage: zero SP must be established")
sp, rank, level, speed = 50, 4, 30, "1.80"
eq(hover(20289, "Seal"), "15 (per proc)", "damage: EV-0059 Stock Shortsword")
rank, level, speed, sp = 6, 48, "1.90", 12
eq(hover(20291, "Seal"), "22 (per proc)", "damage: EV-0059 fast one-hand segment")
rank, level, speed, sp = 8, 60, "2.00", 100
eq(hover(20293, "Seal"), nil, "damage: no hidden Holy share guessed")
eq(hover(9799, "50%"), "1250 (max)", "damage: native reflection ceiling")
physical = 2
damage, second = "80 - 149 Damage", "73 - 136 Damage"
eq(hover(12834, "Bleed"), "69 (per proc)", "damage: shield cannot crit for Deep Wounds")
game.cachedItems["item:17"] = dagger
eq(hover(12834, "Bleed"), "63 - 69 (per proc)", "damage: either hand, no AP, modifiers or hand penalty")
for i, value in ipairs({ "21 - 23", "42 - 46", "63 - 69" }) do
    points[135481] = i
    eq(hover(12834, "Bleed"), value .. " (per proc)", "damage: Deep Wounds active rank " .. i)
end
points[135481] = 0
eq(hover(12834, "Bleed"), nil, "damage: unlearned passive")
points[135481], second = 1, secret
eq(hover(12834, "Bleed"), nil, "damage: unreadable off hand")
physical, damage, second = 1, "11 - 16 Damage", "20 - 30 Damage"

local function macro()
    clear(tip)
    lines = {}
    primary = { id = 7, lines = { { leftText = "Macro" }, { leftText = riposte } } }
    macroPost(tip, primary)
    macroPost(tip, primary)
    assert(#lines <= 1)
    return lines[1] and lines[1][2]
end
eq(macro(), "62 - 89", "damage: macro uses the slot's displayed spell")
subtype = "item"
eq(macro(), nil, "damage: item macro")
subtype = secret
eq(macro(), nil, "damage: secret macro subtype")
subtype, slot = "spell", secret
eq(macro(), nil, "damage: secret macro slot")
slot, shown = 4, secret
eq(macro(), nil, "damage: secret macro spell")
shown = 14251
T.load("Lib/Colors", ns)
ns.modules.DamageEstimates.db.schoolColors = true
eq(macro(), "|cffffff0062 - 89|r", "damage: Physical in the combat log's yellow")
ns.modules.DamageEstimates.db.schoolColors = nil
for id, rule in pairs(ns.TableData.damageEstimates) do
    for _, p in ipairs(rule.parts) do
        eq(p.school, rule.parts[1].school, "damage: one school, so one color, for " .. id)
        eq(p.school == 35 or ns.Colors.SCHOOLS[p.school] ~= nil, true, "damage: a school we know " .. id)
    end
end
toggle()
eq(macro(), nil, "damage: macro disabled")
