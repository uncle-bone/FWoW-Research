-- BagClicks: a set of overlays always hears combat start, whatever else goes wrong turning it on.
local T = ...
local ns, eq = T.ns, T.eq

ns.Frames = { Coalesce = function(fn) return fn end }
ns.OtherAddons = { OnChanged = function() end, On = function() return true end }
T.load("Lib/BagClicks", ns)

local module = { name = "Test", enabled = true, events = {} }
function module:On(event, fn) self.events[event] = fn end
function module:Hook() error("a frame changed") end
function module:HookScript() end
ns.ItemButtons = { Frames = function() return { {} } end }
ns.BagAddons = { Watch = function() end }

local set = ns.BagClicks.New(module, function() end, function() end)
T.raises(function() set:Enable() end, "a frame changed", "bagclicks: an error turning on")
eq(module.events.PLAYER_REGEN_DISABLED, set.clear, "bagclicks: the overlays still come off for combat")
