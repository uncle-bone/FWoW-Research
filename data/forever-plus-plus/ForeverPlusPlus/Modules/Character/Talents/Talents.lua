-- Talents: Talent Planner (plans talents ahead in the talent window) and Talent Gear Sets (puts on an
-- equipment set as the player switches between primary and secondary talents), each a part. The
-- planner is Planner.lua and the files after it in the TOC, the gear GearSets.lua; they share
-- nothing but this page.
--
-- Up to 1.10.0 the module was Talent Planner alone, and it keeps that name in the code and in saved
-- settings: every plan a character has is under it. Talent Gear Sets was a part of Small Helpers in
-- 2.0.0's test builds.
local _, ns = ...

local L = ns.L
local Store = ns.Store

local module = ns.NewModule("TalentPlanner", L.TALENTS_DESC, {
    enabled = true,
})
module.title = L.TALENTS_TITLE
module.group = "character"
-- No `added`: the planner is older than it.

-- Layout 55: what the module was is its first part, on by default as it was, and Talent Gear Sets
-- comes from Small Helpers with the sets each character picked.
Store.MovePart(55, { from = "TalentPlanner", to = "TalentPlanner", part = "planner", whole = true })
Store.MovePart(55, { from = "SmallHelpers", to = "TalentPlanner", part = "talentGear", default = false,
    keys = { "talentGearChat" } })
ns.MigrateCharacter(55, function(char)
    Store.MoveCharacterData(char, "SmallHelpers", "TalentPlanner", { "talentGearSets" })
end)
