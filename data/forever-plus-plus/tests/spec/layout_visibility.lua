local T = ...
local c = T.Core()
local ns, eq = c.ns, T.eq
T.load("Locales/enUS/Interface", ns)
Enum = {
    EditModeSystem = { SwingTimer = 1, CooldownViewer = 2 },
    EditModeSwingTimerSetting = { Visibility = 1 },
    EditModeSwingTimerVisibility = { Always = 0, InCombat = 1, Hidden = 2 },
    EditModeCooldownViewerSetting = { VisibleSetting = 1 },
    CooldownViewerVisibleSetting = { Always = 0, InCombat = 1, Hidden = 2 },
}
local now = 1
GetTime = function() return now end
C_EditMode = { GetLayouts = function() end }
local layout, own, editing, writes = { layoutName = "A", 0, 1, 2 }, true, false, 0
ns.EditMode = {
    ActiveLayout = function() return layout, own end,
    Setting = function(source, _, index) return source[index] end,
    IsActive = function() return editing end,
    SaveSettings = function(_, values, indices)
        writes = writes + 1
        eq(values[1], 2, "layout: correct value")
        eq(table.concat(indices, ","), "1,2,3", "layout: only existing frames")
    end,
}
local parent = ns.NewModule("HideAndFade", "test", { enabled = true })
parent.internal = { barFader = { Bar = function() end, Frame = function() end, Release = function() end }, sketch = {} }
T.load("Modules/Interface/HideAndFade/LayoutVisibility", ns)
c.Login({ version = 50, settings = { HideAndFade = { layoutVisibility = true } } })
local part = parent.partsByKey.layoutVisibility
eq(parent.db.layoutCooldowns, "mixed", "cooldown groups differ")
eq(parent.db.layoutSwing, "mixed", "swing timers differ")
local function queue()
    c.inCombat = true
    ns.SetOption("HideAndFade", "layoutSwing", "hidden")
end
local function flush()
    c.inCombat = false
    c.fire("PLAYER_REGEN_ENABLED")
end
queue()
layout = { layoutName = "B", 0, 1, 2 }
flush()
queue()
editing = true
flush()
editing = false
queue()
layout = { layoutName = "B", 0, 1 }
flush()
queue()
own = false
flush()
own = true
layout = { layoutName = "B", 0, 0, 0 }
part:OnDisable()
eq(parent.db.layoutSwing, "always", "matching timers show their shared value")
queue()
ns.SetOption("HideAndFade", "layoutVisibility", false)
ns.SetOption("HideAndFade", "layoutVisibility", true)
flush()
queue()
ns.Store.profile = "p1"
flush()
ns.Store.profile = nil
eq(writes, 0, "no stale write across layout, editability, frames, owner or profile")
queue()
flush()
eq(writes, 1, "a valid deferred edit still applies")

-- Edit Mode's own Save may send no event: the rows read the layout again all the same.
layout = { layoutName = "B", 0, 0, 0 }
now = 2
eq(parent.db.layoutSwing, "always", "layout: read")
layout = { layoutName = "B", 2, 2, 2 }
now = 3
eq(parent.db.layoutSwing, "hidden", "layout: what Edit Mode saved shows")
