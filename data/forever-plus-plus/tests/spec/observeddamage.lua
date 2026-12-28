-- Exercise both switches, unit event filters, delayed meter reads and Blizzard's post-call.
local T = ...
local eq, game, secret = T.eq, T.game, "<secret>"
game.secret = secret
BreakUpLargeNumbers = tostring
local c = T.Core()
local ns = c.ns
local rank, cp, ap, sp, ammo, points = 2, 3, 140, 80, 100, 1
local known, restricted, group, outside = true, false, false, true
local guid, player = "Creature-1-A", "Player-1-A"
local tip, primary, post, cleared, label, value = {}
local reads, amounts, available, sid, sessions = 0, 0, true, 7, { { sessionID = 7 } }
local sources, spells, total
Enum.TooltipDataType = { Spell = 1, Macro = 25 }
Enum.DamageMeterType = { DamageDone = 0 }
GetBuildInfo = function() return "1.60.1", "71619" end
UnitAffectingCombat = function() return c.inCombat end
IsInGroup = function() return group end
ns.Instances = { InWorld = function() return outside end }
UnitGUID = function(unit) if unit == "target" then return guid end return player end
UnitName = function() return "Boar" end
UnitLevel = function() return 60 end
GetShapeshiftForm = function() return 0 end
GetShieldBlock = function() return 28 end
GetComboPoints = function() return cp end
GetSpellBonusDamage = function() return sp end
UnitAttackPower = function() return ap, 0, 0 end
UnitRangedAttackPower = UnitAttackPower
UnitDamage = function() return 50, 60, 0, 0, 0, 0, 1 end
UnitRangedDamage = function() return 2.8, 91, 113, 0, 0, 1 end
C_Spell = { GetSpellSubtext = function() return "Rank " .. rank end }
C_SpellBook = { IsSpellKnown = function() return known end }
C_UnitAuras = { GetPlayerAuraBySpellID = function() end }
C_Secrets = { ShouldUnitSpellCastBeSecret = function() return restricted end,
    ShouldAurasBeSecret = function() return false end }
C_ClassTalents = { GetActiveConfigID = function() return 4 end }
C_Traits = {
    GetConfigInfo = function() return { treeIDs = { 1 } } end,
    GetTreeNodes = function() return { 1 } end,
    GetEntryInfo = function() return { definitionID = 135329 } end,
    GetNodeInfo = function() return { entryIDs = { 101 }, activeRank = points, activeEntry = { entryID = 100 } } end,
}
GetInventoryItemID = function(_, slot)
    if slot == 0 then return 2512 end
    if slot >= 16 then return slot end
end
GetInventoryItemCount = function() return ammo end
GetInventoryItemTexture = function() return 1 end
GetInventoryItemDurability = function() return 30, 50 end
game.cachedItems[2512] = { 2512, "", "", "", 1, 6, 2 }
for slot = 16, 18 do
    local link = "item:" .. slot
    game.worn[slot] = link
    game.cachedItems[link] = { slot, "", "", slot == 17 and "INVTYPE_SHIELD" or "INVTYPE_WEAPON", 1, 2, 2 }
end
C_DamageMeter = {
    IsDamageMeterAvailable = function() reads = reads + 1 return available end,
    GetAvailableCombatSessions = function()
        reads = reads + 1
        assert(not c.inCombat)
        return sessions
    end,
    GetCombatSessionFromID = function(session, kind)
        amounts = amounts + 1
        assert(not c.inCombat and session == sid and kind == 0)
        return { combatSources = sources }
    end,
    GetCombatSessionSourceFromID = function(session, kind, id, creature)
        assert(not c.inCombat and session == sid and kind == 0 and id == player and not creature)
        return { totalAmount = total, combatSpells = spells }
    end,
}
GameTooltip = tip
function tip:IsForbidden() return false end
function tip:IsShown() return true end
function tip:GetPrimaryTooltipData() return primary end
function tip:HookScript(_, fn) cleared = fn end
function tip:AddDoubleLine(left, right)
    assert(not label)
    label, value = left, right
end
TooltipDataProcessor = { AddTooltipPostCall = function(kind, fn)
    if kind == 1 then post = fn end
end }
function tip:RebuildFromTooltipInfo()
    cleared()
    label, value = nil, nil
    post(tip, primary)
    post(tip, primary)
end
for _, path in ipairs({ "Locales/enUS/Interface", "Lib/GameData", "Lib/Equipment", "Lib/Durability", "Lib/Ammo",
    "Lib/ActionButtons", "Lib/Spellbook", "Lib/Generated/DamageEstimates", "Modules/Interface/Tooltips/Tooltips",
    "Modules/Interface/Tooltips/DamageEstimates", "Modules/Interface/Tooltips/ObservedDamage" }) do
    T.load(path, ns)
end
c.Login()
ns.Print = function() end
local parent = ns.modules.Tooltips
local module = parent.partsByKey.damageEstimates
local function toggle(key) SlashCmdList.FOREVERPLUSPLUS("toggle Tooltips " .. (key or "damageEstimates")) end
local function learn() toggle("damageLearn") end
local function hover(id, text)
    primary = { id = id or 23923, lines = { {}, { leftText = text or "300%" } } }
    tip:RebuildFromTooltipInfo()
    return value
end
local function start()
    c.inCombat = true
    c.fire("PLAYER_REGEN_DISABLED")
end
local function sent(id)
    c.fire("UNIT_SPELLCAST_SENT", "player", "Boar", "Cast-1", id or 23923)
end
local function cast(id)
    sent(id)
    c.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", id or 23923)
end
local function update(session)
    c.fire("DAMAGE_METER_COMBAT_SESSION_UPDATED", 0, session)
end
local function finish(id, amount)
    total = 1000
    sources = { { isLocalPlayer = true, sourceGUID = player, totalAmount = total } }
    spells = { { spellID = id or 23923, totalAmount = amount or 400, creatureName = "", overkillAmount = 0,
        combatSpellDetails = { isPet = false, unitName = "", amount = 0 } },
        { spellID = 6603, totalAmount = total - (amount or 400) } }
    sid = sid + 1
    sessions[#sessions + 1] = { sessionID = sid }
    update(0)
    update(sid)
    c.inCombat = false
    c.fire("PLAYER_REGEN_ENABLED")
end
local function wait()
    game.now = game.now + 1
    c.wait(1)
end
local function fight(id, amount)
    start()
    cast(id)
    finish(id, amount)
    wait()
    wait()
end
local event = "DAMAGE_METER_COMBAT_SESSION_UPDATED"
eq(module.db.damageEstimates, false, "estimates default off")
eq(module.db.damageLearn, false, "learning default off")
eq(post, nil, "no hook")
fight()
eq(reads, 0, "neither switch")
toggle()
eq(module.enabled, true, "the part switch enables formulas with learning off")
eq(module.db.damageLearn, false, "formula opt-in preserves learning off")
fight()
eq(c.registered(event), false, "no meter listener for formulas")
eq(reads, 0, "no reads for formulas")
eq(hover(), nil, "no observation")
learn()
eq(c.registered(event), true, "registered after opt-in")
start()
cast()
eq(amounts, 0, "no combat query")
finish()
wait()
eq(hover(), nil, "one snapshot insufficient")
wait()
eq(amounts, 2, "two post-combat checks")
eq(hover(), "400", "isolated hit")
eq(label, "Last observed hit (n=1)", "explicit label")
fight(nil, 601)
eq(hover(), "601", "latest, never average")
eq(label, "Last observed hit (n=2)", "matching count")
learn()
eq(label, nil, "visible row removed on disable")
eq(c.registered(event), false, "meter detached")
local before = reads
fight()
eq(reads, before, "no more reads")
learn()
eq(hover(), nil, "forget on disable")
local clear = module.actions[1].fn
start()
cast()
finish()
update(sid)
wait()
update(sid)
wait()
eq(hover(), nil, "new update restarts settling")
wait()
eq(hover(), "400", "stable late read")
clear()
eq(ns.db.gameData and ns.db.gameData.damageSingles or nil, nil, "no saved observations")
local covered = 0
for id, rule in pairs(ns.TableData.damageSingles) do
    if rule.eligible then
        rank = rule.rank
        fight(id)
        eq(hover(id), "400", "observed spell " .. id)
        eq(label, "Last observed hit (n=1)", "separate ranks " .. id)
        covered = covered + 1
    end
end
eq(covered, 17, "audited direct ranks")
rank, cp = 1, 2
eq(hover(2098), nil, "other combo count")
cp = 3
eq(hover(2098), "400", "same combo count")
ammo = 0
eq(hover(1310687), nil, "out of ammo")
ammo, rank = 100, 3
eq(hover(1240044, "250%"), nil, "native percent changed")
sp = 0
eq(hover(1240044), "44 - 52  (+300%) 177 - 207", "verified formula first")
eq(label, ns.L.DAMAGEESTIMATES_LINE, "formula label")
sp, rank = 80, 2
for _, key in ipairs({ "damageEstimates", "damageLearn" }) do eq(module.db[key], true, key) end
for k in pairs(module.db) do eq(k == "damageEstimates" or k == "damageLearn", true, "only settings persist") end
ap = 150
eq(hover(), nil, "changed AP")
ap, points = 140, 2
eq(hover(), nil, "talent changed in place")
points, known = 1, false
eq(hover(), nil, "unknown spell")
known, rank = true, 1
eq(hover(), nil, "rank mismatch")
rank = 2
game.worn[16] = "item:16:101"
game.cachedItems[game.worn[16]] = game.cachedItems["item:16"]
eq(hover(), nil, "different enchant")
game.worn[16] = "item:16"
eq(hover(), "400", "restored gear")
clear()
eq(label, nil, "clear action removes visible observation")
eq(hover(), nil, "cleared")
local function reject(reason, alter)
    start()
    cast()
    finish()
    alter(spells[1], sources[1])
    wait()
    wait()
    eq(hover(), nil, reason)
    clear()
end
reject("zero", function(row) row.totalAmount = 0 end)
reject("fraction", function(row) row.totalAmount = 45.5 end)
reject("invalid amount", function(row) row.totalAmount = 0/0 end)
reject("secret amount", function(row) row.totalAmount = secret end)
reject("overkill", function(row) row.overkillAmount = 1 end)
reject("secret spell", function(row) row.spellID = secret end)
reject("other spell", function(row) row.spellID = 23924 end)
reject("duplicate", function(row) spells[2] = row end)
reject("another rank", function() spells[2].spellID = 23922 end)
reject("sparse", function(row) spells[4] = row end)
reject("secret owner", function(_, source) source.sourceGUID = secret end)
reject("different owner", function(_, source) source.sourceGUID = "Player-2" end)
reject("two owners", function(_, source) sources[2] = source end)
reject("creature", function(_, source) source.sourceCreatureID = 22 end)
reject("source totals disagree", function() total = total + 1 end)
reject("impossible subtotal", function(row) row.totalAmount = total + 1 end)
reject("pet", function(row) row.creatureName = "Cat" end)
reject("pet flag", function(row) row.combatSpellDetails.isPet = true end)
reject("wrong target", function(row) row.combatSpellDetails.unitName = "Rat" end)
reject("partial hit", function(row) row.combatSpellDetails.amount = 50 end)
reject("secret details", function(row) row.combatSpellDetails = secret end)
reject("two sessions", function() sessions[#sessions + 1] = { sessionID = sid + 5000 } end)
reject("reused session", function() update(7) end)
reject("inconsistent sum", function(row) row.totalAmount = 300 end)
reject("old duration", function() sessions[#sessions].durationSeconds = 500 end)
reject("late disagreement", function(row) wait() row.totalAmount = 300 spells[2].totalAmount = 700 end)
reject("stale", function() game.now = game.now + 7 end)
reject("context shifted", function() ap = 200 wait() ap = 140 end)
reject("meter unavailable", function() available = false wait() available = true end)
reject("throwing API", function()
    local original = C_DamageMeter.GetCombatSessionFromID
    C_DamageMeter.GetCombatSessionFromID = function() error("restricted") end
    wait()
    C_DamageMeter.GetCombatSessionFromID = original
end)
reject("reset during settlement", function() wait() c.fire("DAMAGE_METER_RESET") end)
reject("clear during settlement", function() wait() clear() end)
local function badCast(reason, fn)
    start()
    fn()
    finish()
    wait()
    wait()
    eq(hover(), nil, reason)
    clear()
end
badCast("no success", sent)
badCast("no sent", function() c.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 23923) end)
badCast("double cast", function() cast() cast() end)
badCast("different cast", function() sent() c.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-2", 23923) end)
badCast("mixed rank", function() cast() cast(23922) end)
badCast("secret id", function() cast(secret) cast() end)
badCast("secret cast", function() restricted = true cast() restricted = false end)
badCast("wrong target", function() guid = "Player-2" cast() guid = "Creature-1-A" end)
badCast("unknown stats", function() ap = secret cast() ap = 140 end)
badCast("secret link", function() game.worn[17] = secret cast() game.worn[17] = "item:17" end)
group = true
badCast("in group", cast)
group, outside = false, false
badCast("in instance", cast)
outside = true
sent()
fight()
eq(hover(), nil, "cast before combat boundary")
rank = 1
fight(13795)
eq(hover(13795), nil, "never infer a trap tick")
rank = 2
fight()
eq(hover(), "400", "recover after invalid data")
update(sid)
eq(hover(), nil, "late correction retracts hit")
for i = 1, 33 do fight(nil, i) end
eq(hover(), "33", "bounded last hit")
eq(label, "Last observed hit (n=32)", "bounded count")
game.now = game.now + 1800
eq(hover(), nil, "expired")
for _, name in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "TRAIT_CONFIG_UPDATED", "PLAYER_ENTERING_WORLD",
    "DAMAGE_METER_RESET", "PLAYER_LEVEL_UP", "GROUP_ROSTER_UPDATE" }) do
    fight()
    eq(hover(), "400", name .. " before")
    c.fire(name)
    eq(hover(), nil, name .. " resets")
end
fight()
eq(hover(), "400", "before module off")
start()
cast()
finish()
wait()
before = reads
toggle()
wait()
eq(label, nil, "module off refreshes")
eq(c.registered(event), false, "module off detaches")
fight()
eq(reads, before, "module off cancels pending read")
toggle()
eq(hover(), nil, "module off purges")
start()
cast()
finish()
wait()
before = reads
learn()
wait()
eq(reads, before, "part off cancels timer")
learn()
eq(hover(), nil, "part off purges pending sample")
