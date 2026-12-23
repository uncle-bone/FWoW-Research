local T = ...
local c = T.Core()
local ns = c.ns
ns.Print = function() end
ns.Gamepad = { On = function() return true end }
T.load("Locales/enUS/Tools", ns)
T.load("Modules/Tools/ControllerMode", ns)
c.Login({ version = 50, settings = { ControllerMode = { enabled = true } },
    profiles = { p1 = { name = "Destination", settings = { ControllerMode = { enabled = false } } } } })
local controller = ns.modules.ControllerMode
controller.db.modes.gamepad.profile = "p1"
c.fire("PLAYER_ENTERING_WORLD")
T.eq(ns.Profiles.Current(), "p1", "controller: the configured destination is used")
T.eq(controller.db.enabled, false, "controller: its explicit off survives")
T.eq(controller.enabled, false, "controller: stays off at destination")
