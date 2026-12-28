-- Only a change of talent group should put on gear. A rename must keep the selection,
-- and a manual gear swap must survive unrelated talent changes.
local T = ...
local group, timer, deferred
local equipped, names = {}, { [0] = "Questing", [3] = "Healing" }
local ns = T.Whole(function(e)
    e.C_EquipmentSet = {
        GetEquipmentSetIDs = function() return { 0, 3 } end,
        GetEquipmentSetInfo = function(id) return names[id], 1, id, false end,
        UseEquipmentSet = function(id)
            equipped[#equipped + 1] = id
            return true
        end,
    }
    e.C_SpecializationInfo = { GetActiveSpecGroup = function() return group end }
    e.C_Timer = { NewTimer = function(_, fn)
        timer = fn
        return { Cancel = function() timer = nil end }
    end }
end)
local m = ns.modules.TalentPlanner
local part = m.partsByKey.talentGear
local events, options = {}, {}
part.db, part.enabled = m.defaults, true
part.On = function(_, event, fn) events[event] = fn end
part.Print = function() end
ns.HasEvent = function() return true end
ns.AfterCombat = function(fn) if deferred then deferred[#deferred + 1] = fn else fn() end end
for _, opt in ipairs(m.options) do options[opt.key] = opt.linked end
local primary, secondary = options.talentGearPrimary, options.talentGearSecondary
primary.set("set:0")
secondary.set("set:3")
part:OnEnable()
events.PLAYER_ENTERING_WORLD()
group = 2
events.PLAYER_TALENT_UPDATE()
timer()
T.eq(#equipped, 0, "talent gear: initial answer is not a switch")
names[0] = "Solo"
T.eq(primary.get(), "set:0", "talent gear: keep ID on rename")
events.ACTIVE_TALENT_GROUP_CHANGED()
group = 1
timer()
T.same(equipped, { 0 }, "talent gear: delayed primary switch after a rename")
events.TRAIT_CONFIG_UPDATED()
timer()
T.eq(#equipped, 1, "talent gear: manual swaps survive a talent edit")
group = 2
events.ACTIVE_TALENT_GROUP_CHANGED()
timer()
T.same(equipped, { 0, 3 }, "talent gear: secondary once")
group = nil
events.PLAYER_TALENT_UPDATE()
timer()
T.eq(#equipped, 2, "talent gear: unknown group never puts on primary")
deferred = {}
for _, g in ipairs({ 1, 2, 1 }) do
    group = g
    events.ACTIVE_TALENT_GROUP_CHANGED()
end
T.eq(#equipped, 2, "talent gear: never during combat")
for _, fn in ipairs(deferred) do fn() end
T.same(equipped, { 0, 3, 0 }, "talent gear: only final switch survives combat")
group = 2
events.ACTIVE_TALENT_GROUP_CHANGED()
secondary.set("set:0")
deferred[#deferred]()
T.eq(#equipped, 3, "talent gear: changing the pick during combat cancels the old switch")
primary.set("none")
local queued = #deferred
group = 1
events.ACTIVE_TALENT_GROUP_CHANGED()
primary.set("set:0")
T.eq(#deferred, queued, "talent gear: an unassigned group never queues a change")
T.eq(#equipped, 3, "talent gear: assigning gear later is not a switch")
group = 2
events.ACTIVE_TALENT_GROUP_CHANGED()
part.enabled = false
deferred[#deferred]()
T.eq(#equipped, 3, "talent gear: cancel pending work when disabled")
primary.set("none")
T.eq(primary.get(), "none", "talent gear: deselect a set")
T.eq(part.db.talentGearSets[1], nil, "talent gear: no lingering ID after deselecting")
