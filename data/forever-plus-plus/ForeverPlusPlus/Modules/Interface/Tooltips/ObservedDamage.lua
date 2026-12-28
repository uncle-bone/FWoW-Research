-- Damage Estimates' Learn Observed Damage: the last hit of a spell there's no estimate for.
--
-- DamageDone is a sum by source and spell, with no hit or tick count. Only a new
-- solo session containing exactly one independently witnessed single-hit cast can
-- supply a sample. Never divide the sum, estimate a coefficient or seed a formula.
local _, ns = ...
local L = ns.L
local module = ns.modules.Tooltips.partsByKey.damageEstimates

local singles = ns.GameData.New("damageSingles", ns.TableData.damageSingles, { kind = "spell" })
local timer = ns.Frames.Timer(module)
local meter, read = C_DamageMeter, ns.IsReadable
local assert, type, ipairs, pairs, pcall = assert, type, ipairs, pairs, pcall
local floor, huge, concat = math.floor, math.huge, table.concat
local previous, pull, recent
local listening = false
local LIMIT, LIFETIME = 32, 1800

local function active()
    return listening and module.enabled and module.db.damageLearn == true
end

---Whether this client has a damage meter to learn from, and is the build the spell data is for.
---@return boolean
function module:CanLearn()
    local types = Enum and Enum.DamageMeterType
    return module:SupportsBuild()
        and types and ns.IsNumber(types.DamageDone) and meter and meter.IsDamageMeterAvailable
        and meter.GetAvailableCombatSessions and meter.GetCombatSessionFromID
        and meter.GetCombatSessionSourceFromID and true or false
end

-- A secret or missing field vetoes the whole read. The event and tooltip paths
-- protect the reads, including APIs that throw instead of returning a value.
local function number(v)
    assert(ns.IsNumber(v) and v > -huge and v < huge)
    return v
end

local function positive(v)
    assert(number(v) > 0 and v == floor(v))
    return v
end

local function object(v)
    assert(read(v) and type(v) == "table")
    return v
end

local function array(v)
    local length, count = #object(v), 0
    for index in pairs(v) do
        assert(positive(index) <= length)
        count = count + 1
    end
    assert(count == length)
    return v
end

local function text(v)
    assert(ns.IsText(v, true))
    return v
end

local function no(v)
    return read(v) and v == false
end

local function solo()
    return no(IsInGroup()) and ns.Instances.InWorld()
end

local function idle()
    return not ns.IsTrueOrSecret(InCombatLockdown()) and no(UnitAffectingCombat("player"))
end

-- Full item links distinguish enchants and random suffixes. Active trait ranks
-- distinguish builds even when an existing config is edited in place.
local function context(id, rule)
    assert(ns.IsTrue(ns.Spellbook.IsKnown(id)) and ns.Spellbook.Rank(id) == rule.rank)
    local level = positive(UnitLevel("player"))
    local key = { level, number(GetShapeshiftForm()) }
    for slot = 1, 18 do
        local link, item = GetInventoryItemLink("player", slot), GetInventoryItemID("player", slot)
        assert(read(link) and read(item))
        if item == nil then
            assert(link == nil)
            key[#key + 1] = "-"
        else
            local itemID, _, _, equip = C_Item.GetItemInfoInstant(text(link))
            assert(positive(item) == positive(itemID))
            if slot == 17 and rule.kind == "block" then
                assert(text(equip) == "INVTYPE_SHIELD")
            end
            key[#key + 1] = link
        end
    end
    if level >= 10 then
        local config = positive(C_ClassTalents.GetActiveConfigID())
        local trees = array(object(C_Traits.GetConfigInfo(config)).treeIDs)
        assert(#trees == 1)
        local tree = positive(trees[1])
        local nodes = array(C_Traits.GetTreeNodes(tree))
        assert(#nodes > 0)
        key[#key + 1] = tree
        for _, nodeID in ipairs(nodes) do
            local node = object(C_Traits.GetNodeInfo(config, positive(nodeID)))
            local rank = number(node.activeRank)
            assert(rank >= 0 and rank == floor(rank))
            if rank > 0 then
                key[#key + 1] = positive(object(node.activeEntry).entryID)
                key[#key + 1] = rank
            end
        end
    end
    local kind = rule.kind
    if kind == "frost" then
        local sp = number(GetSpellBonusDamage(5))
        assert(sp > 0) -- At zero the client formula takes precedence.
        key[#key + 1] = sp
    else
        local slot = rule.kind == "block" and 17 or rule.kind == "ranged" and 18 or 16
        assert(key[slot + 2] ~= "-" and number(ns.Durability.Fraction(slot)) > 0)
        local ap, plus, minus, low, high, mult
        if kind == "ranged" then
            local count, ammo = ns.Ammo.Count()
            assert(positive(count) > 0)
            key[#key + 1] = positive(ammo)
            ap, plus, minus = UnitRangedAttackPower("player")
            local _, a, b, _, _, m = UnitRangedDamage("player")
            low, high, mult = a, b, m
        else
            ap, plus, minus = UnitAttackPower("player")
            local a, b, _, _, _, _, m = UnitDamage("player")
            low, high, mult = a, b, m
            if kind == "block" then
                key[#key + 1] = positive(GetShieldBlock())
            end
        end
        assert(number(low) > 0 and number(high) >= low and number(mult) > 0)
        key[#key + 1] = number(ap) + number(plus) + number(minus)
        key[#key + 1] = low
        key[#key + 1] = high
        key[#key + 1] = mult
    end
    return concat(key, "\031")
end

local function points(rule)
    if rule.kind == "combo" then
        assert(text(UnitGUID("target")):match("^Creature%-"))
        local cp = positive(GetComboPoints("player", "target"))
        assert(cp <= 5)
        return cp
    end
    return 0
end

-- This session only. The displayed number is the last actual outcome including
-- mitigation and possible crits. Never combine different outcomes into a hit.
function module:Observed(id)
    if not active() or not recent or #recent == 0 then return end
    local rule = singles:Get(id)
    if not rule or not rule.eligible then return end
    local now, key, cp, count, last = number(GetTime()), nil, nil, 0, nil
    for i = #recent, 1, -1 do
        local entry = recent[i]
        if entry.id == id and now >= entry.at and now - entry.at < LIFETIME then
            if not key then
                key, cp = context(id, rule), points(rule)
            end
            if entry.key == key and entry.points == cp then
                count = count + 1
                last = last or entry.amount
            end
        end
    end
    if last then
        return { value = tostring(ns.Text.Number(last)), label = L.DAMAGEESTIMATES_OBSERVED:format(count) }
    end
end

local function sessions(started)
    assert(idle() and ns.IsTrue(meter.IsDamageMeterAvailable()))
    local available = {}
    for _, row in ipairs(array(meter.GetAvailableCombatSessions())) do
        local id = positive(object(row).sessionID)
        if started and not previous[id] then
            local duration = row.durationSeconds
            assert(read(duration))
            if duration ~= nil then
                assert(number(duration) >= 0 and duration <= number(GetTime()) - started + 1)
            end
        end
        assert(not available[id])
        available[id] = true
    end
    return available
end

local function baseline()
    timer:Cancel()
    pull, previous = nil, nil
    if active() then
        local ok, available = pcall(sessions)
        if ok then previous = available end
    end
end

local function invalidate()
    pull, previous = nil, nil
end

local function reset()
    if not active() then return end
    recent = {}
    module:RefreshObserved()
    baseline()
end

module.actions = { {
    name = L.DAMAGEESTIMATES_CLEAR, button = L.DAMAGEESTIMATES_CLEAR,
    fn = function() if active() then reset() end end,
} }

-- Use only a fresh positive session ID witnessed in this combat. Session 0 is
-- the overall aggregate. Never request a meter amount until combat has ended.
local function sample(fight)
    local id, sid = fight.id, positive(fight.session)
    local delay = number(GetTime()) - fight.done
    assert(delay >= 0 and delay <= 6 and fight.done >= fight.sent and fight.done - fight.sent < LIFETIME)
    local available = sessions(fight.started)
    assert(solo() and available[sid] and not previous[sid])
    for key in pairs(available) do
        assert(previous[key] or key == sid)
    end
    local kind = Enum.DamageMeterType.DamageDone
    local session = object(meter.GetCombatSessionFromID(sid, kind))
    local guid = text(UnitGUID("player"))
    local source
    for _, row in ipairs(array(session.combatSources)) do
        local player = object(row).isLocalPlayer
        assert(read(player) and type(player) == "boolean")
        if player then
            assert(not source and text(row.sourceGUID) == guid)
            local creature = row.sourceCreatureID
            assert(read(creature) and (creature == nil or creature == 0))
            source = row
        else
            assert(read(row.sourceGUID) and row.sourceGUID ~= guid)
        end
    end
    assert(source)
    local info = object(meter.GetCombatSessionSourceFromID(sid, kind, guid, source.sourceCreatureID))
    local total = positive(info.totalAmount)
    assert(positive(source.totalAmount) == total)
    local amount, sum = nil, 0
    for _, row in ipairs(array(info.combatSpells)) do
        local spell = number(object(row).spellID)
        assert(spell >= 0 and spell == floor(spell))
        local subtotal = positive(row.totalAmount)
        sum = sum + subtotal
        local rule = singles:Get(spell)
        if rule and rule.kind == fight.rule.kind then
            assert(not amount and spell == id and number(row.overkillAmount) == 0)
            assert(ns.IsText(row.creatureName) and row.creatureName == "")
            local details = object(row.combatSpellDetails)
            assert(no(details.isPet))
            amount = subtotal
            assert(amount <= total and (number(details.amount) == 0 or details.amount == amount))
            assert(ns.IsText(details.unitName) and (details.unitName == "" or details.unitName == fight.target))
        end
    end
    assert(amount and sum == total and context(id, fight.rule) == fight.key)
    return amount, total
end

-- Two matching out-of-combat reads. A new pull, meter reset, zone transition
-- or option change cancels the pending read. A late update restarts settling.
local function settle()
    local fight = pull
    if not active() then return end
    if fight and fight.done and fight.success and fight.session then
        local ok, amount, total = pcall(sample, fight)
        if ok and not fight.amount then
            fight.amount, fight.total = amount, total
            timer:Start(1, settle)
            return
        end
        if ok and amount == fight.amount and total == fight.total then
            if #recent >= LIMIT then table.remove(recent, 1) end
            recent[#recent + 1] = { id = fight.id, at = fight.done, amount = amount, session = fight.session,
                key = fight.key, points = fight.points }
        end
    end
    baseline()
end

local function record(event, unit, a, b, c)
    if event == "PLAYER_REGEN_DISABLED" then
        if timer:IsPending() or pull or not previous or not solo() then
            timer:Cancel()
            invalidate()
        else
            pull = { started = number(GetTime()) }
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if pull then pull.done = number(GetTime()) end
        timer:Start(1, settle)
    elseif event == "DAMAGE_METER_COMBAT_SESSION_UPDATED" then
        if number(unit) ~= Enum.DamageMeterType.DamageDone or number(a) == 0 then return end
        local sid = positive(a)
        -- A later update can invalidate even a pair of equal reads.
        for i = #recent, 1, -1 do
            if recent[i].session == sid then
                table.remove(recent, i)
                module:RefreshObserved()
            end
        end
        if not pull then
            baseline()
            return
        end
        assert(not previous[sid] and (not pull.session or pull.session == sid))
        pull.session = sid
        if pull.done then
            assert(number(GetTime()) - pull.done <= 3)
            pull.amount = nil
            timer:Start(1, settle)
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        if pull and pull.id and not pull.success then invalidate() end
    else
        local sent = event == "UNIT_SPELLCAST_SENT"
        local id, cast
        if sent then id, cast = c, b else id, cast = b, a end
        local rule = singles:Get(number(id))
        if not rule then
            if pull and pull.id and not pull.success and not sent then invalidate() end
            return
        end
        -- An opener sent before the combat boundary could be in this sum.
        assert(pull and not pull.done and not pull.success and rule.eligible)
        assert(text(unit) == "player" and text(cast) and solo())
        if C_Secrets and C_Secrets.ShouldUnitSpellCastBeSecret then
            assert(no(C_Secrets.ShouldUnitSpellCastBeSecret("player", id)))
        end
        local guid = text(UnitGUID("target"))
        assert(guid:match("^Creature%-"))
        if sent then
            assert(not pull.id and text(a) == text(UnitName("target")))
            pull.id, pull.cast, pull.rule, pull.guid, pull.target = id, cast, rule, guid, a
            pull.key, pull.points = context(id, rule), points(rule)
            pull.sent = number(GetTime())
        else
            assert(id == pull.id and cast == pull.cast and guid == pull.guid)
            local delay = number(GetTime()) - pull.sent
            assert(delay >= 0 and delay < 10 and context(id, rule) == pull.key)
            pull.success = true
        end
    end
end

local function handle(...)
    if active() and not pcall(record, ...) then invalidate() end
end

local UNIT_EVENTS = { "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_SUCCEEDED" }
local EVENTS = { "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "DAMAGE_METER_COMBAT_SESSION_UPDATED",
    "PLAYER_TARGET_CHANGED" }
local RESETS = { "DAMAGE_METER_RESET", "PLAYER_ENTERING_WORLD", "PLAYER_EQUIPMENT_CHANGED",
    "TRAIT_CONFIG_UPDATED", "PLAYER_LEVEL_UP", "GROUP_ROSTER_UPDATE" }

---Starts listening to the damage meter while the part and its option are on, and stops and forgets
---every hit once either is off.
function module:SyncLearning()
    local on = self.enabled and self.db.damageLearn == true and self:CanLearn()
    if on == listening then
        return
    end
    listening = on
    if on then
        reset()
        for _, event in ipairs(UNIT_EVENTS) do
            self:OnUnit(event, { "player" }, handle)
        end
        for _, event in ipairs(EVENTS) do
            self:On(event, handle)
        end
        for _, event in ipairs(RESETS) do
            self:On(event, reset)
        end
        return
    end
    for _, event in ipairs(UNIT_EVENTS) do
        self:Off(event, handle)
    end
    for _, event in ipairs(EVENTS) do
        self:Off(event, handle)
    end
    for _, event in ipairs(RESETS) do
        self:Off(event, reset)
    end
    timer:Cancel()
    invalidate()
    recent = nil
    self:RefreshObserved()
end
