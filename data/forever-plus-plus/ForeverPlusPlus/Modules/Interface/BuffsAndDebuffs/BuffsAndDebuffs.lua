-- Buffs and Debuffs: what Forever++ does to Blizzard's buff bar, in parts: Buff Timers (Timers.lua),
-- and Sort Buffs and Hide Tracking Buffs, which lay the same buttons out and share Order.lua.
--
-- Up to 1.10.0 the module was Buff Timers, with the other two its options, and it keeps that name in
-- the code and in saved settings.
local _, ns = ...

local L = ns.L
local Store = ns.Store

local module = ns.NewModule("BuffTimers", L.BUFFTIMERS_MODULE_DESC, {
    enabled = true,
})
module.title = L.BUFFTIMERS_MODULE_TITLE
module.group = "interface"
-- No `added`: the clocks are older than it.
-- Shared by the parts' files: PaintClocks(stage, on) (Timers.lua) and PaintOrder(stage) (Order.lua).
local internal = {}
module.internal = internal

-- Layout 55: what the module was is its first part. Sort Buffs was a dropdown with an Off, and is a
-- checkbox with the side under it; Hide Tracking Buffs was a checkbox and keeps its key.
Store.Move(55, function(root)
    Store.ChoiceToCheckbox(root, "BuffTimers", "sort", "sortSide")
end)
Store.MovePart(55, { from = "BuffTimers", to = "BuffTimers", part = "timers", whole = true })

-- The sample buffs on the module's page, with what every part does to them.
module.preview = {
    stage = "buffs",
    paint = function(stage, on)
        internal.PaintClocks(stage, on and ns.PartOn(module, "timers"))
        if on then
            internal.PaintOrder(stage)
        end
    end,
}
