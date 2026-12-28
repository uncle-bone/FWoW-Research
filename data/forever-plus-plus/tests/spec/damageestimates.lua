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
INT_SPELL_DURATION_SEC = "%d sec"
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
for _, path in ipairs({ "Locales/enUS/Interface", "Lib/GameData", "Lib/Equipment", "Lib/Durability", "Lib/Ammo",
    "Lib/ActionButtons", "Lib/Spellbook", "Lib/Generated/DamageEstimates", "Modules/Interface/Tooltips/Tooltips",
    "Modules/Interface/Tooltips/DamageEstimates", "Modules/Interface/Tooltips/ObservedDamage" }) do
    T.load(path, ns)
end
c.Login()
ns.Print = function() end
local function toggle() SlashCmdList.FOREVERPLUSPLUS("toggle Tooltips damageEstimates") end
eq(calls, 0, "damage: no post-call by default")
eq(macroPost, nil, "damage: macro hook also off by default")
eq(clear, nil, "damage: no scripts by default")
build = "71347"
local module = ns.modules.Tooltips.partsByKey.damageEstimates
local warning = module.notice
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
            if m[1] == "b" or m[1] == "s" then
                nodes[#nodes + 1] = m[3]
            elseif m[1] ~= "a" and m[1] ~= "f" then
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
module.db.damageColors = true
eq(macro(), "|cffffff0062 - 89|r", "damage: Physical in the combat log's yellow")
module.db.damageColors = nil

-- Estimate Placement: after the numbers it comes from, or in their place, or its own line when unsure.
local shownText
local font = { GetText = function() return shownText end, SetText = function(_, text) shownText = text end }
_G.TestTipTextLeft2 = font
function tip:GetName() return "TestTip" end
function tip:NumLines() return 2 end
local function described(id, text, changed)
    clear(tip)
    lines, shownText = {}, changed or text
    primary = { id = id, lines = { { leftText = "Ability", lineIndex = 1 }, { leftText = text, lineIndex = 2 } } }
    post(tip, primary)
    post(tip, primary)
    return shownText, #lines
end
local db = module.db
local function within(id, text, wanted, why)
    local now, rows = described(id, text)
    eq(now, wanted, "damage: in the description, " .. why)
    eq(rows, 0, "damage: no line of its own, " .. why)
end
local function apart(id, text, why, changed)
    local now, rows = described(id, text, changed)
    eq(now, changed or text, "damage: description left alone, " .. why)
    eq(rows, 1, "damage: its own line, " .. why)
end
rank = 1
apart(14251, riposte, "the option off")
db.damagePlace = "after"
within(14251, riposte, "Deals 150% (|cffffffff62 - 89|r) weapon damage.", "a percentage alone")
within(14251, "150\194\160% Waffenschaden", "150\194\160% (|cffffffff62 - 89|r) Waffenschaden", "a no-break space")
apart(14251, "Deals 150% weapon damage, or 150% more.", "the percentage twice")
within(14251, "Deals |cffffffff150%|r weapon damage.", "Deals |cffffffff150%|r (|cffffffff62 - 89|r) weapon damage.",
    "colors in the text")
apart(14251, "Deals 150% weapon damage. |Hspell:1|h[More]|h", "a link in the text")
apart(14251, riposte, "another addon's text", "Deals lots.")
known = false
eq(select(2, described(14251, riposte)), 0, "damage: nothing for a spell not learned")
known = true
local base = ns.TableData.damageEstimates[53].parts[1].base
local stab = "Causing 150%% weapon damage plus %s to the target. Awards 1 combo point."
local function with(n) return stab:format(n) end
eq(described(53, with(base)):match("plus " .. base .. " %(|cffffffff%d+ %- %d+|r%) to the") ~= nil, true,
    "damage: after the flat damage")
-- Combo point text has a plural escape, and talents or spell damage can change the flat number.
local combo = "Causing 150% weapon damage plus 99 to the target.  Awards 1 combo |4point:points;."
eq(described(53, combo):match("plus 99 %(|cffffffff%d+ %- %d+|r%) to the target%.  Awards 1 combo |4point:points;%.$")
    ~= nil, true, "damage: a plural escape, and a flat damage of any size")
eq(described(53, with("9 to 12")):match("plus 9 to 12 %(|c") ~= nil, true, "damage: a flat range")
apart(53, "Verursacht 150% Schaden und nochmal " .. base + 3 .. ".", "unknown words and an unexpected flat damage")
eq(described(53, "Inflige 150% des degats, plus " .. base .. "."):match("plus " .. base .. " %(|c") ~= nil, true,
    "damage: unknown words with the flat damage we expect")
apart(53, with(base .. "%"), "a percentage where the flat damage would be")
db.damageColors = true
within(14251, riposte, "Deals 150% (|cffffff0062 - 89|r) weapon damage.", "in its damage type's color")
db.damageColors = nil
db.damagePlace = "replace"
within(14251, riposte, "Deals |cffffffff62 - 89|r damage.", "replacing a percentage alone")
eq(described(53, with(base)):match("^Causing |cffffffff%d+ %- %d+|r damage to the target%.") ~= nil, true,
    "damage: the flat damage goes too")
within(14278, "Deals 125% (180% if a Dagger is equipped in your Main Hand) weapon damage, and more.",
    "Deals |cffffffff68 - 100|r damage, and more.", "replacing both weapons' percentages")
apart(14251, "Deals 150% of a weapon's damage.", "words we don't know")
apart(53, "Causing 150% weapon damage, then " .. base .. " more.", "a flat damage apart from the percentage")
within(14251, "Deals |cffffffff150%|r weapon damage.", "Deals |cffffffff62 - 89|r damage.", "a color around the number")
within(14251, "|cffff0000Deals 150% weapon damage.|r", "|cffff0000Deals |cffffffff62 - 89|r damage.|r", "a color around it all")
apart(14251, "|cffff0000Deals 150%|r weapon damage.", "a color that ends inside the phrase")
eq(described(53, combo):match("^Causing |cffffffff%d+ %- %d+|r damage to the target%.  Awards 1 combo |4point:points;%.$")
    ~= nil, true, "damage: replacing before a plural escape")
eq(described(53, with("9 to 12")):match("^Causing |cffffffff%d+ %- %d+|r damage to the target") ~= nil, true,
    "damage: replacing a flat range")
db.damagePlace = nil

-- Damage Type Colors on the game's own numbers in a spell's text.
local fireball = "Hurls a fiery ball that causes 14 to 22 Fire damage and an additional 2 Fire damage over 4 sec."
eq((described(133, fireball)), fireball, "damage: spell text left alone with the colors off")
db.damageColors = true
eq((described(133, fireball)), "Hurls a fiery ball that causes |cffff800014 to 22 Fire damage|r and an additional "
    .. "|cffff80002 Fire damage|r over 4 sec.", "damage: both of a spell's numbers colored, once")
eq((described(133, "Deals 1,234 Fire damage, 5 additional damage, 3% more Fire damage, and 7 Frost damage. 9 yards.")),
    "Deals |cffff80001,234 Fire damage|r, |cffff80005 additional damage|r, 3% more Fire damage, and "
    .. "|cff80ffff7 Frost damage|r. 9 yards.", "damage: only damage numbers, each in its own type")
eq((described(133, "Causes |cffffffff14|r Fire damage and |cffff000014 to|r 22 Fire damage.")),
    "Causes |cffffffff14|r Fire damage and |cffff000014 to|r 22 Fire damage.", "damage: numbers with a color keep it")
eq((described(401502, "Causes 20 Frostfire damage.")), "Causes 20 Frostfire damage.", "damage: two types stay as they are")
eq((described(133, fireball, "Changed 14 Fire damage.")), "Changed 14 Fire damage.", "damage: another addon's words stay")
eq((described(999999, fireball)), fireball, "damage: a spell we don't know stays")
-- Healing, only in the spells that heal.
eq((described(139, "Heals the target of 1,045 damage over 15 sec.")),
    "Heals the target of |cff1aff1a1,045|r damage over 15 sec.", "damage: a heal's number")
eq((described(8936, "Heals a friendly target for 100 to 120 and another 98 over 21 sec.")),
    "Heals a friendly target for |cff1aff1a100 to 120|r and another |cff1aff1a98|r over 21 sec.", "damage: both of a heal's")
eq((described(133, "Heals the target of 45 damage over 15 sec.")):find("|cff1aff1a", 1, true), nil,
    "damage: a heal's words in a spell that isn't one")
db.damageColors = nil

-- The estimate in a spell's own numbers. The game's already have spell damage in them, so ours takes
-- their place and is never added to them.
rank, sp, level, aura = 1, 0, 60, nil
db.damagePlace = "replace"
local function numbers(id, text)
    local now, rows = described(id, text)
    local found = {}
    for shown in now:gmatch("|cffffffff(.-)|r") do
        found[#found + 1] = shown
    end
    return table.concat(found, ";"), rows, now
end
db.damagePlace = "line"
described(133, fireball)
local alone = lines[1][2]
db.damagePlace = "replace"
local FIRE = "Causes %s Fire damage and an additional 2 Fire damage over 4 sec."
local shown, rows, now = numbers(133, FIRE:format("190 to 270"))
eq(rows, 1, "damage: numbers too far from ours keep the line")
eq(shown, "", "damage: and stay as they are")
do
    -- What the estimate is, then a text that says the same.
    local rule = ns.TableData.damageEstimates[133]
    local direct = rule.parts[1]
    local mean = direct.base + math.max(0, math.min(direct.cap, level) - direct.start) * direct.gain
    local text = FIRE:format(math.floor(mean + 0.5))
    shown, rows, now = numbers(133, text)
    eq(rows, 0, "damage: both of Fireball's numbers in the text")
    eq(now:match("^Causes |cffffffff%d+ %- %d+|r Fire damage and an additional |cffffffff2|r Fire damage over 4 sec%.$") ~= nil,
        true, "damage: only the numbers change")
    eq(alone:match("%(total%)") ~= nil, true, "damage: the line of its own is the total")
    db.damagePlace = "after"
    eq(described(133, text):match(" %(|cffffffff%d+ %- %d+|r%) Fire damage and an additional 2 %(|cffffffff2|r%) Fire damage") ~= nil,
        true, "damage: after both numbers")
    db.damageColors = true
    eq(described(133, text):match("^Causes |cffff8000%d+ %(%d+ %- %d+%) Fire damage|r") ~= nil, true,
        "damage: one color for the number, the estimate, and the words")
    db.damageColors = nil
    db.damagePlace = "replace"
    eq(select(2, numbers(133, text .. " Then " .. math.floor(mean) .. " Fire damage.")), 1,
        "damage: a number more than we have parts")
end
-- A bonus to a whole damage type is in the game's own numbers, so without it ours doesn't fit there. A
-- player's Starfire (2026-12-28): 802 to 889, which 291 spell damage gives with 10% more, and ours 705 - 832.
do
    local STARFIRE = "Causes %s Arcane damage to the target."
    local theirs = STARFIRE:format("802 to 889")
    rank, sp, level, form = 6, 291, 60, nil
    eq(select(3, numbers(9876, STARFIRE:format("729 to 808"))), STARFIRE:format("|cffffffff705 - 832|r"),
        "damage: Starfire with no bonus")
    eq(select(3, numbers(9876, theirs)), STARFIRE:format("|cffffffff776 - 915|r"),
        "damage: a bonus we don't know, from the game's own number")
    db.damagePlace = "line"
    described(9876, theirs)
    eq(lines[1][2], "776 - 915", "damage: and on a line of its own")
    described(9876, STARFIRE:format("8020 to 8890"))
    eq(lines[1][2], "705 - 832", "damage: but not from a number that can't be the same thing")
    db.damagePlace = "replace"
    form = 31
    eq(select(3, numbers(9876, theirs)), STARFIRE:format("|cffffffff776 - 915|r"), "damage: Moonkin Form's Arcane bonus")
    eq(#lines, 0, "damage: and no line of its own")
    form, points[134383] = nil, 5
    eq(select(3, numbers(9876, theirs)), STARFIRE:format("|cffffffff776 - 915|r"), "damage: Naturalist's, to all damage")
    form = 31
    eq(select(3, numbers(9876, STARFIRE:format("882 to 977"))), STARFIRE:format("|cffffffff853 - 1006|r"), "damage: both")
    form = secret
    eq(select(3, numbers(9876, theirs)), theirs, "damage: a form we can't read")
    eq(#lines, 0, "damage: makes no estimate")
    form, points[134383], rank, sp = 5, 0, 1, 0
    db.damagePlace = "line"
    described(8921, "Burns the enemy.")
    local bear = lines[1][2]
    form = 31
    described(8921, "Burns the enemy.")
    eq(lines[1][2] ~= bear, true, "damage: only in Moonkin Form, not every form")
    -- A warlock's come from buffs, some as strong as a talent's rank.
    sp = 100
    described(686, "Sends a shadowy bolt.")
    eq(lines[1][2], "53 - 71", "damage: Shadow Bolt with no bonus")
    aura = { spellId = 18789 }
    described(686, "Sends a shadowy bolt.")
    eq(lines[1][2], "62 - 82", "damage: a sacrificed Imp's Shadow damage")
    aura, points[135406] = { spellId = 1293816 }, 5
    described(686, "Sends a shadowy bolt.")
    eq(lines[1][2], "64 - 86", "damage: Shadow and Flame's by its rank")
    aura, points[135406] = nil, 0
    -- Buffs that count for each stack, talents that need something, gear, and a buff from the world.
    local pet, dead = false, false
    UnitExists = function() return pet end
    UnitIsDead = function() return dead end
    local function amount(id)
        rank = ns.TableData.damageEstimates[id].rank
        described(id, "Strikes the enemy for 25% of it.")
        return tonumber((lines[1][2]:match("^%d+")))
    end
    local function raised(id, percent, message, before)
        local after = amount(id)
        eq(math.abs(after - before * (1 + percent / 100)) <= 1.7, true,
            "damage: " .. message .. ", " .. before .. " to " .. after)
    end
    local plain = amount(10314)
    aura, points[135223] = { spellId = 20050, applications = 5 }, 3
    raised(10314, 15, "Vengeance's five stacks", plain)
    aura.applications = 0
    raised(10314, 3, "Vengeance, a buff that shows no stacks", plain)
    aura, points[135223], points[135227] = nil, 0, 3
    raised(10314, 0, "Two-Handed Weapon Specialization with a dagger", plain)
    game.cachedItems["item:16"][4] = "INVTYPE_2HWEAPON"
    raised(10314, 6, "and with a two-handed weapon", plain)
    game.cachedItems["item:16"][4], points[135227] = "", 0
    aura = { spellId = 1327737, applications = 5 }
    raised(10314, 15, "Elixir of Endless Power's five stacks", plain)
    aura = nil
    plain = amount(15208)
    aura, points[134202] = { spellId = 408505, applications = 5 }, 5
    raised(15208, 75, "Maelstrom Weapon", plain)
    aura, points[134202] = nil, 0
    plain = amount(14287)
    points[134472], points[134437] = 1, 2
    raised(14287, 15, "Lone Wolf with no pet", plain)
    pet = true
    raised(14287, 2, "Focused Fire with one", plain)
    dead = true
    raised(14287, 15, "Lone Wolf with a dead one", plain)
    pet, dead, points[134472], points[134437] = false, false, 0, 0
    -- Conqueror's Battlegear, five pieces.
    plain = amount(11581)
    for i = 1, 5 do
        if i == 5 then raised(11581, 0, "four pieces of a set that takes five", plain) end
        game.worn[i] = "item:" .. 21328 + i
        game.cachedItems[game.worn[i]] = { 21328 + i, "", "", "", 1, 4, 4 }
    end
    raised(11581, 50, "all five", plain)
    for i = 1, 5 do game.worn[i] = nil end
    -- Holy Strike takes the weapon's damage without the sheet's Physical multiplier.
    local strike, swing = amount(679), main
    physical, main = 1.2, main * 1.2
    raised(679, 0, "Holy Strike without the Physical bonus", strike)
    physical, main = 1, swing
    form, sp = 1, 0
    db.damagePlace = "replace"
end
-- Damage per Tick: a total over time in the game's text written for each tick.
do
    local saved = points
    points = {}
    db.damagePlace, db.damageTicks = "line", true
    local function ticks(id, text, want, message)
        rank = ns.TableData.damageEstimates[id].rank
        local now, rows = described(id, text)
        eq(now, want, "damage per tick: " .. message)
        eq(rows, 1, "damage per tick: " .. message .. ", the line keeps the total")
    end
    local PAIN = "causes %s Shadow damage over %s."
    ticks(589, PAIN:format("30", "18 sec"), "causes 5 Shadow damage every 3 sec over 18 sec.", "each of the ticks")
    ticks(589, PAIN:format("32", "18 sec"), "causes 5 Shadow damage every 3 sec over 18 sec.", "rounded")
    ticks(589, PAIN:format("30", "24 sec"), PAIN:format("30", "24 sec"), "another duration leaves the total")
    ticks(589, PAIN:format("300", "18 sec"), PAIN:format("300", "18 sec"), "a number that isn't ours stays")
    ticks(589, "over 18 sec it takes 30 Shadow damage.", "over 18 sec it takes 30 Shadow damage.", "unknown words stay")
    ticks(589, "causes 30 |cffff0000Shadow|r damage over 18 sec.", "causes 30 |cffff0000Shadow|r damage over 18 sec.",
        "a color in the words leaves them")
    ticks(980, "causing 84 Shadow damage over 24 sec.", "causing 84 Shadow damage over 24 sec.", "ticks that grow stay a total")
    db.damageColors = true
    ticks(589, PAIN:format("30", "18 sec"), "causes " .. ns.Colors.Text(ns.Colors.SCHOOLS[6], "5 Shadow damage")
        .. " every 3 sec over 18 sec.", "in its color")
    db.damageColors = nil
    db.damagePlace, rank = "after", 1
    eq((described(589, PAIN:format("30", "18 sec"))), "causes 5 (|cffffffff5|r) Shadow damage every 3 sec over 18 sec.",
        "damage per tick: the estimate is for a tick too")
    db.damagePlace = "replace"
    eq((described(589, PAIN:format("30", "18 sec"))), "causes |cffffffff5|r Shadow damage every 3 sec over 18 sec.",
        "damage per tick: and in its place")
    db.damageTicks, points = nil, saved
end
-- Missiles say what each one does, ours is all of them.
rank = ns.TableData.damageEstimates[5143].rank
db.damagePlace = "line"
described(5143, "Causing 1 Arcane damage each second for 3 sec.")
local total = tonumber((lines[1][2]:match("^%d+")))
db.damagePlace = "replace"
local count = ns.TableData.damageEstimates[5143].parts[1].count
eq((numbers(5143, ("Causing %d Arcane damage each second."):format(total / count))), tostring(math.floor(total / count + 0.5)),
    "damage: one of the ticks where the text says one")
-- A flat amount on top of a weapon's damage.
rank, form = 1, 1
eq(described(78, "A strong attack that increases melee damage by 11 and causes a high amount of threat.")
    :match("^A strong attack that deals |cffffffff%d+ %- %d+|r damage and causes a high amount of threat%.$") ~= nil, true,
    "damage: weapon damage and a flat amount")
-- The row of a finisher the combo points are for.
rank, cp = ns.TableData.damageEstimates[1079].rank, 2
local rip = "Damage increases per combo point:\n 1 point: 57 damage over 12 sec.\n 2 points: 90 damage over 12 sec.\n"
    .. " 3 points: 123 damage over 12 sec.\n 4 points: 156 damage over 12 sec.\n 5 points: 189 damage over 12 sec."
eq(select(3, numbers(1079, rip)):match("1 point: 57 damage.-2 points: |cffffffff%d+|r damage.-3 points: 123 damage") ~= nil,
    true, "damage: a finisher's row")
cp, rank, sp = 5, 1, 100
-- Each number has a known place: Hellfire says the same amount for the warlock and for the rest.
do
    rank, points = ns.TableData.damageEstimates[1949].rank, {}
    local text = "causing 86 Fire damage to himself and 86 Fire damage to all nearby enemies every 1 sec."
    eq(select(3, numbers(1949, text)):match("^causing 86 Fire damage to himself and |cffffffff%d+|r Fire damage") ~= nil, true,
        "damage: Hellfire's to the rest")
    rank = 1
end
db.damagePlace = nil
for id, rule in pairs(ns.TableData.damageEstimates) do
    for _, p in ipairs(rule.parts) do
        eq(p.school, rule.parts[1].school, "damage: one school, so one color, for " .. id)
        eq(p.school == 35 or ns.Colors.SCHOOLS[p.school] ~= nil, true, "damage: a school we know " .. id)
    end
end
toggle()
eq(macro(), nil, "damage: macro disabled")
