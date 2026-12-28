-- General macro ownership and explicit adoption. No game macros touched.
local T = ...
local eq = T.eq
local name = "Buff - F++"
local list, deleted, edits, picked, combat = {}, 0, 0, 0, false
local ns, _, broken = T.Whole(function(e)
    e.InCombatLockdown = function() return combat end
    e.Constants.MacroConsts = { MAX_ACCOUNT_MACROS = 120 }
    e.GetNumMacros = function() return list[1] and 1 or 0, list[121] and 1 or 0 end
    e.GetMacroInfo = function(i) if list[i] then return name, 1, list[i] end end
    e.GetMacroIndexByName = function() return list[1] and 1 or list[121] and 121 or 0 end
    e.GetMacroBody = function(i) return list[i] end
    e.CreateMacro = function(_, _, body) list[1] = body return 1 end
    e.EditMacro = function(i, _, _, body) edits = edits + 1 list[i] = body end
    e.DeleteMacro = function() deleted = deleted + 1 end
    e.PickupMacro = function() picked = picked + 1 end
    e.StaticPopupDialogs, e.StaticPopup_Show = {}, function() end
    e.C_Spell.GetSpellName = function(id) return id == 587 and "Conjure Food" or "Conjure Water" end
    e.C_Timer.NewTimer = function() return { Cancel = function() end } end
end)
assert(#broken == 0, table.concat(broken))
local m = ns.modules.Macros
local a, accept = m.macros
m.enabled, m.On, ns.db = true, function() end, {}
local said = 0
ns.Frames.ErrorMessage = function() said = said + 1 end
ns.Confirm = function(_, _, fn) accept = fn end
a.Want(name)
local function make() a.Write(name, "first") end
a.Pickup(name, make)
eq(list[1], "first", "creates a new general macro")
eq(picked, 1, "picks up the managed macro")
eq(a.Write(name, "second"), true, "managed macro updates")
eq(edits, 1, "one edit")
list[1] = "player edit"
said = 0
eq(a.Write(name, "third"), false, "rejects external changes")
a.Write(name, "fourth")
eq(said, 1, "says so once")
eq(ns.db.macros.left[name], "player edit", "and remembers which text, for the next login")
list[1] = "another edit"
a.Write(name, "third")
eq(said, 2, "a new edit is said again")
list[1] = "player edit"
a.Pickup(name, make)
eq(picked, 1, "no pickup before adoption")
list[1] = "changed during confirmation"
accept()
eq(edits, 1, "stale confirmation cancelled")
a.Pickup(name, make)
accept()
eq(list[1], "first", "explicit adoption")
list[121] = "character"
eq(a.Write(name, "collision"), false, "does not change duplicate names")
a.Pickup(name, make)
eq(picked, 2, "ambiguous names stay off the cursor")
eq(list[121], "character", "character slot untouched")
list[121] = nil
combat = true
eq(a.Write(name, "in combat"), false, "no combat edits")
a.Release(name)
combat = false
eq(a.Write(name, "queued"), false, "no writes after release")
eq(deleted, 0, "release never deletes")
eq(list[1], "first", "retains general macro")

combat = false
list[1] = "owned by player"
a.Want(name)
a.Pickup(name, make)
a.Release(name)
a.Want(name)
accept()
eq(list[1], "owned by player", "adoption expires when maintenance stops, even if restarted")
list[1], list[121] = nil, "character only"
a.Pickup(name, make)
eq(list[1], nil, "a character-only collision cannot create a general macro")
eq(list[121], "character only", "character body unchanged")

-- What 1.0.0 to 1.10.0 wrote has no record: it's taken over as it is, and nothing else is.
local CLICK = "\n/click ForeverPlusPlusSmartBuffButton"
local ours = {
    "#showtooltip" .. CLICK,
    "#showtooltip Arcane Intellect" .. CLICK,
    "#showtooltip" .. CLICK .. "\n/cast [@player] Arcane Intellect(Rank 5)",
    "#showtooltip" .. CLICK .. "\n/cast [@raid12] Mark of the Wild(Rank 3)",
    "#showtooltip" .. CLICK .. "\n/cast [@target,help,nodead] Blessing of Kings",
    "#showtooltip" .. CLICK .. "\n/cast [@target,help,nodead] Thorns(Rank 2); [@party2] Thorns(Rank 6)",
}
local edited = {
    "", "#showtooltip", "/cast [@player] Thorns", ours[3] .. "\n/say Buffed!", "/startattack\n" .. ours[3],
    ours[3] .. "; [@focus] Thorns", "#showtooltip" .. CLICK .. "\n/cast [@focus] Thorns",
    "#showtooltip" .. CLICK .. "\n/cast [@target,help,nodead] Thorns; [@mouseover] Thorns",
    "#showtooltip" .. CLICK .. "\n/cast [mod:shift,@player] Thorns", ours[3] .. "\n/dance",
}
local function try(macro, body)
    name, list[1], list[121], ns.db.macros = macro, nil, nil, nil
    a.Want(name)
    a.Pickup(name, function() a.Write(name, "made") end) -- reads the list of names again
    list[1], ns.db.macros = body, nil
    return a.Write(name, "new") and list[1] == "new"
end
for i, body in ipairs(ours) do
    eq(try("Buff - F++", body), true, "Smart Buff's old macro " .. i .. " goes on updating")
end
for i, body in ipairs(edited) do
    eq(try("Buff - F++", body), false, "an edited one doesn't " .. i)
    eq(list[1], body, "and keeps its text " .. i)
end
list[1] = ours[3]
ns.db.macros = { managed = { ["Buff - F++"] = "written since" } }
a.Want("Buff - F++")
eq(a.Write("Buff - F++", "new"), false, "one with a record is never taken over by its shape")

-- After a relog the game may give the text back with a line break at its end.
for _, ending in ipairs({ "\n", "\r\n", " \n" }) do
    list[1], ns.db.macros = "ours" .. ending, { managed = { [name] = "ours" } }
    eq(ns.Macros.Managed(name), true, "still ours after a relog")
    eq(a.Write(name, "new") and list[1], "new", "and goes on updating")
    eq(try("Buff - F++", ours[3] .. ending), true, "an old release's too")
end

local use = "#showtooltip\n/use "
for i, body in ipairs({ "#showtooltip", use .. "[combat] item:1; item:2", use .. "[combat] item:1",
    use .. "[nocombat] item:2", use .. "[combat] item:1; item:2\n/use [combat] item:3",
    use .. "[combat] item:1\n/use [combat] item:3",
    "#showtooltip\n/castsequence [combat] reset=combat item:1, item:2",
    "#showtooltip\n/castsequence [combat] reset=combat item:1, item:2\n/use [nocombat] item:3",
    "#showtooltip\n/castsequence [combat] reset=combat item:1, item:2\n/use [nocombat] Conjure Water(Rank 7)",
    use .. "[combat] item:1; Conjure Food(Rank 7)\n/use [combat] item:2",
    use .. "[nocombat] Conjure Food" }) do
    eq(try("Health - F++", body), true, "Health's old macro " .. i .. " goes on updating")
    list[1], ns.db.macros = body .. "\n", { managed = { [name] = "behind" } }
    eq(a.Write(name, "new"), true, "with a record that's behind too " .. i)
    eq(try("Mana - F++", body), true, "and Mana's " .. i)
end
for i, body in ipairs({ "", use .. "Healing Potion", use .. "[combat] item:1\n/say Ouch",
    use .. "item:1", use .. "[combat] item:1; item:2; item:3", use .. "[mod:shift] item:1",
    use .. "[nocombat] item:2\n/use [combat] item:3", use .. "[nocombat] Conjure Food(Rank 7), item:1",
    use .. "[nocombat] Healing Potion", use .. "[nocombat] Conjure Foodstuffs",
    "#showtooltip\n/castsequence [combat] reset=combat item:1, item:2, item:3", "/stopcasting\n" .. use .. "[combat] item:1" }) do
    eq(try("Health - F++", body), false, "an edited Health macro doesn't " .. i)
    eq(list[1], body, "and keeps its text too " .. i)
end
