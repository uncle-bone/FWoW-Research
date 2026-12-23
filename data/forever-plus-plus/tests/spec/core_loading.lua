-- Core's login and profile switches when one module's saved values can't be read: it's reported,
-- that module stays off or as it was, and the others start.
local T = ...
local eq = T.eq

local c = T.Core()
local core = c.ns
local Store = core.Store

-- Reported and swallowed, as the client's securecallfunction does.
local reported = {}
function c.call(fn, ...)
    local ok, result = pcall(fn, ...)
    if ok then
        return result
    end
    reported[#reported + 1] = result
end

local first = core.NewModule("First", "test", { enabled = true })
local broken = core.NewModule("Broken", "test", { enabled = true, size = 3 })
local part = broken:NewPart({ key = "extra", name = "Extra", section = "S" })
local unchecked = core.NewModule("Unchecked", "test", { enabled = true, size = 1 })
unchecked.options = { { key = "size", name = "Size", choices = { { 1 }, { 2 } } } }
local last = core.NewModule("Last", "test", { enabled = true })

-- A linked setting is kept elsewhere, and what keeps it may not be ready at login: it isn't read.
local linked = core.NewModule("Linked", "test", { enabled = true, place = "a" })
local reads = 0
linked.options = { { key = "place", name = "Place", choices = { { "a" }, { "b" } },
    linked = { get = function() reads = reads + 1 return "gone" end, set = function() end } } }

local load, isChoice = Store.Load, core.IsChoice
function Store.Load(db, char, name, ...)
    if name == "Broken" then
        error("broken saved values")
    end
    return load(db, char, name, ...)
end
function core.IsChoice(option, value)
    if option.key == "size" then
        error("broken check")
    end
    return isChoice(option, value)
end

local db = { version = Store.VERSION, settings = { Broken = { size = 8 } } }
c.Login(db)
eq(#reported, 2, "loading: each error is reported")
eq(first.enabled and last.enabled, true, "loading: the modules around them turn on")
eq(broken.enabled, nil, "loading: one whose settings can't be read stays off")
eq(broken.unavailable, true, "loading: and out of Settings")
eq(broken.db.size .. "," .. part.db.size, "3,3", "loading: reading its defaults")
eq(db.settings.Broken.size, 8, "loading: what was saved is left alone")
core.SetEnabled("Broken", true)
eq(broken.enabled, nil, "loading: it can't be turned on")
eq(unchecked.enabled, true, "loading: one whose values can't be checked still turns on")
eq(reads, 0, "loading: a linked setting isn't read")

reported = {}
core.ChangeProfile(function() end)
eq(#reported, 1, "loading: a switch reports it again")
eq(first.enabled and unchecked.enabled and last.enabled, true, "loading: and every module is back on")
eq(core.switching, false, "loading: with the switch over")
