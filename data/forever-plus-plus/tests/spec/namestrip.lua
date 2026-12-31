-- Class Colors' names and the strips behind the target's and focus's: hidden with Hide Name Backgrounds
-- or under a taller health bar, the strip's color then on the name, and both put back after.
local T = ...
local eq, same = T.eq, T.same

local units = { target = { selection = { 1, 0, 0 } }, focus = { selection = { 0, 1, 0 } } }
UnitExists = function(unit) return units[unit] ~= nil end
UnitIsPlayer = function(unit) return units[unit].class ~= nil end
UnitIsConnected = function() return true end
UnitPlayerControlled = function(unit) return units[unit].class ~= nil end
UnitIsTapDenied = function(unit) return units[unit].tapped or false end
UnitReaction = function() return 2 end
UnitSelectionColor = function(unit) return unpack(units[unit].selection) end
CreateColor = function(r, g, b) return { GetRGB = function() return r, g, b end } end

local GOLD = { 1, 0.82, 0, 1 }
local function newFrame(unit)
    local name = { color = GOLD }
    function name:GetTextColor() return unpack(self.color) end
    function name:SetTextColor(r, g, b, a) self.color = { r, g, b, a or 1 } end
    local strip = { shown = true, color = { 0, 0, 1, 1 } }
    function strip:SetShown(shown) self.shown = shown end
    function strip:GetVertexColor() return unpack(self.color) end
    function strip:SetVertexColor(r, g, b, a)
        self.color = { r, g, b, a or 1 }
        if self.hook then
            self.hook(self, r, g, b, a)
        end
    end
    return { unit = unit, name = name, TargetFrameContainer = {},
        TargetFrameContent = { TargetFrameContentMain = { ReputationColor = strip } } }
end
TargetFrame, FocusFrame = newFrame("target"), newFrame("focus")
local name, strip = TargetFrame.name, TargetFrame.TargetFrameContent.TargetFrameContentMain.ReputationColor

local c = T.Core()
local ns = c.ns
ns.Colors, ns.CVars = T.ns.Colors, { OffNotice = function() return {} end }
ns.Colors.Class = function(unit)
    return units[unit].class
end
ns.Frames = { Coalesce = function(fn) return fn, function() end end }
T.load("Locales/enUS/Units", ns)
T.load("Modules/Units/UnitFrames/UnitFrames", ns)
local internal = ns.modules.UnitFrames.internal
local tall = false
internal.Tall = { IsTall = function(frame) return tall and frame == TargetFrame end }
T.load("Modules/Units/UnitFrames/ClassColors", ns)
ns.modules.UnitFrames.partsByKey.classColors.Hook = function(_, target, method, fn)
    if method == "SetVertexColor" then
        target.hook = fn
    end
end
c.Login()

local function shows(shown, r, g, b, what)
    eq(strip.shown, shown, what .. ": the strip")
    same({ name.color[1], name.color[2], name.color[3] }, { r, g, b }, what .. ": the name")
end
shows(true, 1, 0.82, 0, "as it comes, Blizzard's")

ns.SetOption("UnitFrames", "hideNameBackgrounds", true)
shows(false, 1, 0, 0, "hidden, a hostile target")
same({ FocusFrame.name.color[1], FocusFrame.name.color[2] }, { 0, 1 }, "hidden, the focus has its own color")
units.target.selection = { 1, 1, 0 }
strip:SetVertexColor(1, 1, 0)
shows(false, 1, 1, 0, "hidden, the target turned neutral")
units.target.tapped = true
strip:SetVertexColor(0.5, 0.5, 0.5)
shows(false, 0.5, 0.5, 0.5, "hidden, someone else's kill")
units.target = { selection = { 0, 0, 1 }, class = CreateColor(0.78, 0.61, 0.43) }
strip:SetVertexColor(0, 0, 1)
shows(false, 0.78, 0.61, 0.43, "hidden, a player: the class color the strip has")
ns.SetOption("UnitFrames", "nameBackgrounds", false)
shows(false, 0, 0, 1, "hidden, a player with the strip in Blizzard's color")
ns.SetOption("UnitFrames", "nameColor", "white")
shows(false, 1, 1, 1, "hidden, Name Color picks")
ns.SetOption("UnitFrames", "nameColor", "default")

ns.SetOption("UnitFrames", "classColors_target", false)
shows(true, 1, 0.82, 0, "the target's frame left out")
tall = true
internal.PaintName(TargetFrame)
shows(false, 0, 0, 1, "a taller bar hides it on its own")
ns.SetOption("UnitFrames", "classColors", false)
shows(false, 0, 0, 1, "a taller bar, Class Colors off")
eq(FocusFrame.TargetFrameContent.TargetFrameContentMain.ReputationColor.shown, true, "the focus's is back with it off")
tall = false
internal.PaintName(TargetFrame)
shows(true, 1, 0.82, 0, "the bar back at its height")
