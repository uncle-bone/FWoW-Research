-- The real weight editor and arrow decision, with small item tables in place of the game.
local T = ...
local eq, same = T.eq, T.same
local ns = T.Whole(function(env)
    env.UnitClass = function() return "Druid", "DRUID" end
    env.UnitLevel = function() return 60 end
end)
local part = ns.modules.ItemMarks.partsByKey.upgradeArrows
local weights, stats, equipment = part.internal, ns.ItemStats, ns.Equipment
part.db = { gearProfiles = {}, weights = {}, upgradeThreshold = 0, upgradeDowngrades = true }
stats.PlayerRates = function() return {} end
local primary = weights.Profile("DRUID", 3)
weights.SetWeight(primary, "HEAL", 0)
weights.SetWeight(primary, "MP5", 2)
local regen = weights.NewProfile(primary, "  Sustain  ", true)
local throughput = weights.NewProfile(primary, "Throughput", false)
eq(regen.name, "Sustain", "profile trims the name")
eq(weights.NewProfile(primary, "sustain", false), nil, "names are unique ignoring case")
eq(weights.NewProfile(primary, "|", false), nil, "no empty name after cleaning")
eq(#weights.ActiveProfiles(primary), 1, "new profiles start off")
same(regen.weights, { HEAL = 0, MP5 = 2 }, "copy includes explicit zeroes")
same(throughput.weights, {}, "new profile starts with the tree defaults")
weights.NameProfile(regen, "Mana")
local edited = weights.Profile("DRUID", regen.index, regen.bear, regen)
weights.SetWeight(edited, "MP5", 3)
eq(primary.weights.MP5, 2, "editing a copy leaves the original alone")
local text = stats.WeightString(regen.name, "DRUID", "Restoration", edited.weights)
local imported, name = stats.ParseWeightString(text)
eq(name, "Mana", "renamed profile exports under its own name")
eq(imported.MP5, 3, "named weights round trip")
eq(imported.HEAL, nil, "zero not restored from the tree")
weights.ResetWeights(edited)
eq(edited.weights.HEAL, primary.defaults.HEAL, "reset to the tree without the primary overrides")
eq(part.db.weights[primary.key].HEAL, 0, "reset leaves the saved primary override alone")
weights.SetWeight(edited, "HEAL", 0)
weights.SetWeight(edited, "MP5", 1)
regen.enabled, throughput.enabled = true, true
weights.SetComparison(edited, "best")
throughput.compare = 0
local scales = weights.ActiveProfiles(primary)
eq(#scales, 3, "two enabled profiles for the same tree alongside the primary")
local links, worn = {}, {}
local function item(id, heal, mana, slot)
    local link = "item:" .. id
    links[link] = { id = id, slot = slot or "INVTYPE_HEAD", minLevel = 1, stats = { HEAL = heal, MP5 = mana } }
    return link
end
local hat, old, setHat = item(1, 1, 10), item(2, 30, 4), item(3, 10, 0)
local candidate = item(4, 15, 0)
stats.Get = function(link)
    if link == "item:99" then
        return nil, 99
    end
    return links[link]
end
equipment.Worn = function(slot) return worn[slot] end
equipment.CanUse = function() return true end
equipment.Rivals = function() return { { worn[1] } } end
local set, missing = { [1] = setHat }, nil
equipment.SetGear = function(id)
    eq(id, 0, "equipment set zero is valid")
    return set, missing
end
local waiting = {}
local function read()
    scales = weights.ActiveProfiles(primary)
    local sets = {}
    for _, scale in ipairs(scales) do
        weights.ReadGear(scale, waiting, sets)
    end
end
-- Use the real temporary-gear registrations, including a fishing pole that freed
-- the off hand and a riding trinket that borrowed a previously empty slot.
local mount = ns.modules.Mounts.partsByKey.mountGear
local fishing = ns.modules.FishingKey.partsByKey.modeKey
local pole, weapon, shield, carrot = item(20, 0, 50), item(21, 0, 5), item(22, 0, 1), item(23, 0, 10)
mount.db = { worn = { [14] = { put = equipment.ItemKey(carrot), back = false } } }
fishing.db = { worn = {
    [16] = { put = equipment.ItemKey(pole), back = equipment.ItemKey(weapon), link = weapon },
    [17] = { put = false, back = equipment.ItemKey(shield), link = shield },
} }
worn[14], worn[16] = carrot, pole
read()
same(regen.best, { [16] = weapon, [17] = shield }, "temporary mount and fishing items never enter best gear")
eq(equipment.Worn(16), pole, "live comparisons still see the fishing pole")
worn[16], worn[17] = old, hat
read()
same(regen.best, { [16] = old, [17] = hat }, "a talent set supersedes stale temporary slots")
worn, mount.db, fishing.db = {}, nil, nil
worn[1] = hat
read()
worn[1] = old
read()
eq(scales[2].gear[1], hat, "stronger mana hat still remembered when no longer worn")
eq(scales[3].gear[1], setHat, "another scale uses an unequipped set")
local best = weights.BestMark(candidate, scales)
eq(best.percent, 50, "upgrade for the unequipped set beats two downgrades")
eq(scales[1].results[candidate].rival, 8, "primary compares against worn gear")
eq(scales[2].results[candidate].rival, 10, "custom scale compares against its own best")
eq(scales[3].results[candidate].rival, 10, "third scale uses set stats")
eq(weights.BestMark(setHat, { scales[3] }), false, "no arrow on a set's own piece")
eq(weights.BestMark(setHat, scales), false, "other builds don't put a red arrow on a set's own gear")
links[setHat].stats.HIT, links[old].stats.HIT = 4, 1
eq(weights.GearHit(scales[3], "HIT", waiting), 3, "hit cap replaces the worn contribution with the set's")
weights.SetComparison(primary, 0)
read()
eq(scales[1].gear, scales[3].gear, "scales sharing a set read the same snapshot")
weights.SetComparison(primary, nil)
set, missing = {}, { [1] = 99 }
read()
eq(weights.BestMark(candidate, scales), nil, "no downgrade while a rival is unknown")
eq(waiting[99], true, "retry a missing set item when data arrives")
missing = { [6] = 99 }
read()
eq(weights.BestMark(candidate, scales).upgrade, true, "missing belt doesn't hide an empty head slot")
set = nil
read()
eq(weights.BestMark(candidate, { scales[3] }), nil, "deleted sets aren't empty slots")
local a, b, c = item(5, 0, 6), item(6, 0, 3), item(7, 0, 4)
local remembered = {}
weights.RememberGear(scales[2], { [11] = a, [12] = b, [16] = a, [17] = b }, remembered, waiting)
weights.RememberGear(scales[2], { [11] = c, [12] = a, [16] = hat }, remembered, waiting)
same(remembered, { [11] = a, [12] = c, [16] = hat }, "no duplicate ring or phantom off hand")
weights.RememberGear(scales[2], { [11] = a, [12] = a }, remembered, waiting)
eq(remembered[12], a, "two copies actually worn together count twice")
worn[5] = "item:99"
read()
eq(scales[2].missing[5], 99, "uncached best gear doesn't become a free slot")
eq(equipment.GearReady("INVTYPE_CHEST", scales[2].missing), false, "uncached chest blocks comparisons")
worn[5] = nil
weights.DeleteProfile(throughput)
eq(#weights.ActiveProfiles(primary), 2, "deleting one profile preserves the others")
eq(weights.NamedProfiles()[1], regen, "rename and delete preserve the other profile's identity")
local saved = part.db.gearProfiles
part.db.gearProfiles = {}
eq(#weights.ActiveProfiles(primary), 1, "another character has no named scales")
part.db.gearProfiles = saved
eq(weights.NamedProfiles()[1].best[1], hat, "tracked gear persists through reload")
