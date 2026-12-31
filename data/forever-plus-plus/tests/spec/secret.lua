-- Secret: what counts as readable, text, a number, or true while values can be secret.
local T = ...
local ns, eq, game = T.ns, T.eq, T.game

eq(ns.IsReadable(5), true, "a plain value is readable")
eq(ns.IsReadable(nil), true, "nil is readable: nothing there isn't a secret")
game.secret = "secret"
eq(ns.IsReadable("secret"), false, "secret is unreadable")
eq(ns.IsText("a"), true, "text")
eq(ns.IsText(""), true, "empty text")
eq(ns.IsText("", true), false, "empty text when it must not be")
eq(ns.IsText(5), false, "a number isn't text")
eq(ns.IsText(nil), false, "nil isn't text")
eq(ns.IsText("secret"), false, "secret isn't text")
eq(ns.IsNumber(5), true, "a number")
eq(ns.IsNumber("5"), false, "text isn't a number")
game.secret = 7
eq(ns.IsNumber(7), false, "a secret number isn't readable")
game.secret = "secret"
eq(ns.IsTrue(true), true, "true is true")
eq(ns.IsTrue(false), false, "false isn't true")
eq(ns.IsTrue("secret"), false, "secret isn't surely true")
eq(ns.IsTrueOrSecret(false), false, "false is off")
eq(ns.IsTrueOrSecret(nil), false, "nil is off")
eq(ns.IsTrueOrSecret("secret"), true, "secret may be true")
game.secret = nil

-- The curve that gives a color by how full a bar is.
eq(ns.ColorCurve({ { 0, { 1, 0, 0 } } }), nil, "no color curve on a client without them")
local points, kind = {}, nil
C_CurveUtil = { CreateColorCurve = function()
    return { SetType = function(_, value) kind = value end, AddPoint = function(_, at, color)
        points[#points + 1] = { at, color }
    end }
end }
UnitHealthPercent = function() end
CreateColor = function(r, g, b) return r .. " " .. g .. " " .. b end
Enum = { LuaCurveType = { Linear = "linear" } }
T.load("Lib/Secret", ns)
eq(type(ns.ColorCurve({ { 0, { 1, 0, 0 } }, { 1, { 1, 1, 1 } } })), "table", "a color curve")
eq(kind, "linear", "blended between its points")
T.same(points, { { 0, "1 0 0" }, { 1, "1 1 1" } }, "its points in order")

-- The curve that says whether someone is low, as an alpha: a step holds its value up to the next point.
local steps = {}
C_CurveUtil.CreateCurve = function()
    return { SetType = function(_, value) kind = value end, AddPoint = function(_, at, value)
        steps[#steps + 1] = { at, value }
    end }
end
Enum.LuaCurveType.Step = "step"
local function at(share)
    local value
    for _, step in ipairs(steps) do
        value = step[1] <= share and step[2] or value
    end
    return value
end
eq(type(ns.LowStepCurve(0.2)), "table", "low: a curve")
eq(kind, "step", "low: in steps, on or off")
eq(at(0), 0, "low: nothing on the dead")
eq(at(0.01), 1, "low: on from the first health")
eq(at(0.2), 1, "low: on at the edge itself")
eq(at(0.21), 0, "low: off over it")
eq(at(1), 0, "low: off at full health")
C_CurveUtil = nil
T.load("Lib/Secret", ns)
eq(ns.LowStepCurve(0.2), nil, "low: none on a client without curves")
