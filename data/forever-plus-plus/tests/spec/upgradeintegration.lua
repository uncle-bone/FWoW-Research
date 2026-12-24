-- Run the real upgrade provider, tooltip decision, Pawn stand-in and v1 API together.
-- Capture registration callbacks instead of building windows or item buttons.
local T = ...
local eq, same = T.eq, T.same
local timers, events, rows = {}, {}, {}
local function noop() end
local walk, tooltip
local ns, env = T.Whole(function(e)
    e.UnitClass = function() return "Druid", "DRUID", 11 end
    e.UnitLevel = function() return 60 end
    e.UnitName = function() return "Moss" end
    e.QuestInfoFrame = false
    e.C_Timer = { NewTimer = function(_, run)
        timers[#timers + 1] = run
        return { Cancel = noop }
    end }
    local old = getmetatable(e).__index
    getmetatable(e).__index = function(t, key)
        if key:match("^Pawn") then return nil end
        return old(t, key)
    end
end, function(path, state, loaded)
    if path:match("/UpgradeArrows%.lua$") then
        if loaded == nil then
            walk = state.ItemButtons.Walk
            state.ItemButtons.Walk = function()
                return { Hook = noop, Stop = noop, Refresh = noop, Preview = noop }
            end
        else
            state.ItemButtons.Walk = walk
        end
    end
end)
local function flush()
    local queued = timers
    timers = {}
    for _, run in ipairs(queued) do run() end
end
ns.Call = function(fn, ...) return fn(...) end
ns.RefreshSetting, ns.Frames.HasAtlas = noop, noop
ns.HasEvent = function() return true end
ns.ItemTooltip.ReplaceLine = noop
ns.ItemTooltip.OnInfo = function(fn) tooltip = fn end
ns.ItemTooltip.AddInfo = function(_, label, value) rows[label] = value end
ns.ItemStats.PlayerRates = function() return {} end
ns.Talents.Tabs = function() return { [3] = { name = "Restoration" } } end
local group = 1
ns.Talents.Group = function() return group end
local external, scans, changes = { HEAL = 1 }, 0, 0
ns.LevelingBiS.Weights = function() return external end
local items = {
    ["item:1"] = { HEAL = 20, MP5 = 2 }, -- worn
    ["item:2"] = { HEAL = 5, MP5 = 1 }, -- saved set
    ["item:3"] = { HEAL = 10, MP5 = 4 }, -- candidate
}
ns.ItemStats.Get = function(link)
    return { slot = "INVTYPE_HEAD", minLevel = 1, stats = items[link] }
end
local equipment = ns.Equipment
equipment.HeaviestArmor = noop
equipment.CanUse = function() return true end
equipment.IsWorn = function(link) return link == "item:1" end
equipment.Rivals = function() return { { "item:1" } } end
equipment.SetGear = function()
    scans = scans + 1
    return { [1] = "item:2" }
end
local arrows = ns.modules.ItemMarks.partsByKey.upgradeArrows
local pawn = ns.modules.APICompatibility.partsByKey.pawn
local weights = arrows.internal
arrows.db = { trees = { DRUID = "3" }, weights = { ["DRUID:3"] = { HEAL = 0, MP5 = 2 } },
    gearProfiles = { ["DRUID:3"] = { compare = 0 } }, upgradeTooltip = "name", upgradeThreshold = 0 }
arrows.On = function(_, event, fn) events[event] = fn end
arrows.Hook = noop
local source = weights.Profile("DRUID", 3)
local other = weights.NewProfile(source, "Mana", true)
other.enabled = true
local edited = weights.Profile("DRUID", 3, nil, other)
arrows.enabled, pawn.enabled = true, true
arrows:OnEnable()
pawn:OnEnable()
local api = env.ForeverPlusPlusAPI.v1
local function compare()
    rows = {}
    tooltip({}, { hyperlink = "item:3" })
    return rows
end
same(compare(), { Restoration = "+100%", Mana = "+100%" }, "set and named comparisons together")
eq(api.GetItemUpgradeInfo("item:3").percent, -50, "v1 uses worn gear despite an active set")
eq(env.PawnShouldItemLinkHaveUpgradeArrow("item:3"), false, "Pawn stand-in follows v1")
eq(api.GetItemScore("item:3"), 10, "external weights apply to the primary tree only")
ns.Providers.OnChanged("upgrades", function() changes = changes + 1 end)
local before = scans
weights.SetWeight(edited, "MP5", 3)
weights.SetWeight(edited, "MP5", 4)
weights.SetWeight(edited, "HEAL", 2)
flush()
eq(changes, 0, "named changes do not invalidate Pawn or the public API")
eq(scans - before <= 1, true, "one refresh for a burst of edits")
same(compare(), { Restoration = "+100%" }, "named changes affect only their comparison")
external = nil
weights.WeightsChanged()
eq(api.GetItemScore("item:3"), 8, "disabling external weights restores the original tree")
eq(env.PawnShouldItemLinkHaveUpgradeArrow("item:3"), true, "Pawn sees updated tree")
eq(api.GetItemUpgradeInfo("item:3").percent, 100, "the API still uses worn gear")
same(compare(), { Restoration = "+300%" }, "primary UI still uses the saved set")
weights.SetComparison(source, nil)
eq(api.GetItemUpgradeInfo("item:3").percent, 100, "pending comparison edit cannot leak a set result to v1")
flush()
eq(weights.CurrentProfile().gear, nil, "returning to worn gear clears saved hand and hit context")
same(compare(), { Restoration = "+100%" }, "worn result after switching back")
-- One hand item against a saved set's two-hander: worse alone, but it may win as a pair.
items["item:4"], items["item:5"], items["item:6"] = { MP5 = 20 }, { MP5 = 10 }, { MP5 = 30 }
local slotOf = { ["item:4"] = "INVTYPE_2HWEAPON", ["item:5"] = "INVTYPE_WEAPONMAINHAND", ["item:6"] = "INVTYPE_WEAPONMAINHAND" }
local get, setGear = ns.ItemStats.Get, equipment.SetGear
ns.ItemStats.Get = function(link)
    local info = get(link)
    info.slot = slotOf[link] or info.slot
    return info
end
env.C_Item.GetItemInfoInstant = function(link) return nil, nil, nil, slotOf[link] or "INVTYPE_HEAD" end
equipment.SetGear = function() return { [16] = "item:4" } end
arrows.db.upgradeDowngrades = true
weights.SetComparison(source, 0)
flush()
local scale = weights.CurrentProfile()
eq(weights.BestMark("item:5", { scale }), false, "no red arrow on half a pair")
eq(weights.BestMark("item:6", { scale }).upgrade, true, "one that wins alone is an upgrade")
ns.ItemStats.Get, equipment.SetGear, arrows.db.upgradeDowngrades = get, setGear, nil
weights.SetComparison(source, nil)
flush()
local menu = ns.Providers.Get("upgrades")
group = 2
arrows.db.trees["DRUID:2"] = "bear"
events.ACTIVE_TALENT_GROUP_CHANGED()
flush()
eq(api.GetUpgradeProfile().bear, true, "secondary group switches the API to Bear")
eq(menu.Tree(), "bear", "minimap shows the active group's tree")
menu.SetTree("1")
eq(weights.CurrentProfile().key, "DRUID:1", "minimap selection reaches the weights page")
eq(arrows.db.trees.DRUID, "3", "primary group keeps its tree")
eq(other.weights.MP5, 4, "named weights survive a primary tree change")
group = 1
events.PLAYER_TALENT_UPDATE()
flush()
eq(api.GetUpgradeProfile().key, "DRUID:3", "returning to primary restores its tree")
eq(api.GetItemScore("item:3"), 8, "returning to primary restores its weights")
arrows.enabled = false
arrows:OnDisable()
eq(api.HasUpgradeScores(), false, "provider removed on disable")
eq(env.PawnShouldItemLinkHaveUpgradeArrow("item:3"), nil, "no stale Pawn score after disable")
pawn:OnDisable()
-- Tank Damage: a tank's own weights judge gear through a compared named profile too, whatever
-- another addon's do for the tree.
external = nil
arrows.db.trees.DRUID = "bear"
eq(weights.TankWeights(), true, "tank damage: the Bear tree's own weights")
external = { HEAL = 1 }
eq(weights.TankWeights(), false, "tank damage: not while another addon's stand in for them")
local bear = weights.NewProfile(weights.Profile("DRUID", 1, true), "Bear", true)
eq(weights.TankWeights(), false, "tank damage: nor for a named tank profile that isn't compared")
bear.enabled = true
eq(weights.TankWeights(), true, "tank damage: but for one that is")
