-- Bar Text: the numbers' colors, sizes, outlines, and places on the player, target, focus, party, and
-- pet frames, a frame's own look beside the others', and all of it put back as it was when the part, a
-- frame, or the choice is off, with health and power that may be hidden.
local T = ...
local eq = T.eq

local units = {
    player = { health = 1, power = 1, kind = 0 },
    target = { health = 0.2, power = 0.5, kind = 1 },
    party1 = { health = 0.6, power = 0.7, kind = 0 },
    pet = { health = 0.9, power = 0.4, kind = 2 },
}
local HIDDEN = "hidden" -- a color the client worked out, which our code may only pass on
UnitExists = function(unit) return units[unit] ~= nil end
UnitPowerType = function(unit) return units[unit].kind end
local function color(value)
    return { GetRGB = function() return HIDDEN, value, 0 end }
end
UnitHealthPercent = function(unit) return color(units[unit].health) end
UnitPowerPercent = function(unit, kind)
    eq(kind, 0, "only mana is asked for")
    return color(units[unit].power)
end
CreateColor = function(r, g, b) return { r, g, b } end
C_CurveUtil = { CreateColorCurve = function() return { AddPoint = function() end } end }
Enum = {}

local function newText()
    local text = { color = { 1, 1, 1, 1 }, scale = 1, up = 0 }
    function text:GetTextColor() return unpack(self.color) end
    function text:SetTextColor(r, g, b, a) self.color = { r, g, b, a or 1 } end
    function text:SetPoint(_, _, _, x, y) self.x, self.up = x, y end
    function text:GetTextScale() return self.scale end
    function text:SetTextScale(scale) self.scale = scale end
    return text
end
local function newBar(middle, left, right)
    local bar = { LeftText = newText(), RightText = newText(), [middle] = newText() }
    bar.LeftText.x, bar.RightText.x = left, right
    return bar
end
local own = { health = newBar("HealthBarText", 2, -2), mana = newBar("ManaBarText", 2, -2) }
local druid = newBar("Text", 2, -2)
local target = { health = newBar("HealthBarText", 2, -3), mana = newBar("ManaBarText", 6, -7) }
PlayerFrame = { unit = "player", PlayerFrameContainer = {}, PlayerFrameContent = { PlayerFrameContentMain = {
    HealthBarsContainer = own.health, ManaBarArea = { ManaBar = own.mana },
} } }
TargetFrame = { unit = "target", TargetFrameContent = { TargetFrameContentMain = {
    HealthBarsContainer = target.health, ManaBar = target.mana,
} } }
local member = { unit = "party1", state = "player", HealthBarContainer = newBar("CenterText", 0, 0),
    ManaBar = newBar("CenterText", 4, 0) }
PartyFrame = {} -- its members come later
PetFrame = { unit = "pet", healthbar = newBar("TextString", 0, 0), manabar = newBar("TextString", 4, 0) }

local c = T.Core()
local ns = c.ns
ns.Colors, ns.CVars = T.ns.Colors, { OffNotice = function() end }
ns.Frames = { ScaleOption = function(key, extra)
    extra.key, extra.min, extra.max, extra.step = key, 50, 200, 10
    return extra
end }
ns.Fonts = { KEEP = "default", TextOptions = function(prefix)
    return ns.Options({ { key = prefix .. "Outline", name = "O", choices = { { "global", "G" }, { "default", "D" },
        { "OUTLINE", "O" } } }, { key = prefix .. "Smooth", name = "S", choices = { { "global", "G" }, { "off", "O" } } } })
end, Changes = function(_, outline) return outline == "OUTLINE" end,
    Set = function(text, _, _, outline) text.outline = outline end,
    Restore = function(text) text.outline = nil end, Follow = function() end }
T.load("Locales/enUS/Units", ns)
T.load("Modules/Units/UnitFrames/UnitFrames", ns)
local internal = ns.modules.UnitFrames.internal
local hung = {}
internal.Tall = { PlaceTexts = function(frame) hung[frame] = (hung[frame] or 0) + 1 end }
-- Class Colors' own, which keeps a text's first color to put it back in.
local old = {}
function internal.ColorText(text, on, r, g, b)
    if on then
        old[text] = old[text] or text.color
        text:SetTextColor(r, g, b)
    elseif old[text] then
        text.color, old[text] = old[text], nil
    end
end
T.load("Modules/Units/UnitFrames/BarText", ns)
local onTarget, onArt, onParty
local part = ns.modules.UnitFrames.partsByKey.barText
function part:Hook(frame, method, fn)
    if method == "UpdateHealthBarVisuals" and frame == TargetFrame then
        onTarget = function() if self.enabled then fn(frame) end end
    elseif method == "UpdateHealthBarTextAnchors" and frame then
        onArt = function() if self.enabled then fn(frame) end end
    end
end
function part:HookScript(_, _, fn) onParty = fn end
c.Login()

local function shade(text) return text.color[1] == HIDDEN and text.color[2] or "own" end
eq(shade(own.health.LeftText), "own", "off to start: the game's color")
eq(own.health.LeftText.x, 2, "and its place")

ns.SetOption("UnitFrames", "barText", true)
eq(shade(own.health.LeftText), 1, "health by amount left: the client's color, passed on")
eq(shade(own.health.HealthBarText), 1, "the middle text too")
eq(shade(target.health.RightText), 0.2, "the target's")
eq(shade(own.mana.LeftText), "own", "power stays the game's own")
eq(own.health.LeftText.x, 5, "moved in on the left")
eq(own.health.RightText.x, -5, "and on the right")
eq(target.mana.RightText.x, -10, "from where each text was")
eq(shade(PetFrame.healthbar.TextString), 0.9, "the pet's")
eq(PetFrame.manabar.LeftText.x, 7, "and its places")

PartyFrame.MemberFrame1 = member
onParty()
eq(shade(member.HealthBarContainer.CenterText), 0.6, "a party member's, once there is one")
eq(member.HealthBarContainer.RightText.x, -3, "and its places")
units.party1.health = 0.5
c.fire("UNIT_HEALTH", "party1")
eq(shade(member.HealthBarContainer.LeftText), 0.5, "its health follows its event")
member.HealthBarContainer.LeftText.x = 0 -- as Blizzard does with its art
onArt()
eq(member.HealthBarContainer.LeftText.x, 3, "and it's moved in again after Blizzard")
LOCALE_zhCN = true
onArt()
eq(member.HealthBarContainer.LeftText.up, 2, "as high as Blizzard has it in the client's language")
LOCALE_zhCN = nil
onArt()

-- One frame's own look, and one frame off.
ns.SetOption("UnitFrames", "textSize", 120)
ns.SetOption("UnitFrames", "textSize_target", 80)
ns.SetOption("UnitFrames", "healthTextColor_target", "gold")
ns.SetOption("UnitFrames", "barTextOutline", "OUTLINE")
eq(own.health.LeftText.scale, 1.2, "every frame's size")
eq(member.ManaBar.CenterText.scale, 1.2, "the party's too")
eq(target.health.LeftText.scale, 0.8, "but the target's own")
eq(target.health.LeftText.color[1], 1, "and its own color")
eq(target.mana.LeftText.outline, "OUTLINE", "with the outline it shares")
eq(hung[TargetFrame] ~= nil, true, "Taller Health Bar places the target's again at the new size")
units.target.health = 0.3
c.fire("UNIT_HEALTH", "target")
eq(target.health.LeftText.color[1], 1, "its health isn't heard for a color that stays")
ns.SetOption("UnitFrames", "barText_party", false)
eq(member.ManaBar.CenterText.scale, 1, "off for the party: the game's size")
eq(member.HealthBarContainer.LeftText.x, 0, "place")
eq(shade(member.HealthBarContainer.LeftText), "own", "color")
eq(member.HealthBarContainer.LeftText.outline, nil, "and outline")
eq(own.health.LeftText.scale, 1.2, "with the others left as they are")
ns.SetOption("UnitFrames", "barText_party", true)
eq(member.ManaBar.CenterText.scale, 1.2, "and back on")
for _, key in ipairs({ "textSize", "textSize_target", "healthTextColor_target", "barTextOutline" }) do
    ns.SetOption("UnitFrames", key, nil)
end
eq(target.health.LeftText.scale, 1, "reset: the game's size")
eq(shade(target.health.LeftText), 0.3, "and every frame's color")

units.target.health = 0.1
c.fire("UNIT_HEALTH", "target")
eq(shade(target.health.LeftText), 0.1, "health follows its event")
target.health.RightText.x = -3 -- as Blizzard does on every new target
onTarget()
eq(target.health.RightText.x, -6, "a new target's text is moved in again")

ns.SetOption("UnitFrames", "powerTextColor", "left")
eq(shade(own.mana.LeftText), 1, "mana by amount left")
eq(shade(target.mana.LeftText), "own", "not rage")
units.player.power = 0.3
c.fire("UNIT_POWER_UPDATE", "player")
eq(shade(own.mana.LeftText), 0.3, "mana follows its event")

internal.druidBar[PlayerFrame.PlayerFrameContainer] = druid
internal.StyleBarText(PlayerFrame)
eq(shade(druid.LeftText), 0.3, "Druid Mana Bar's own text")
eq(druid.LeftText.x, 5, "and its place")

ns.SetOption("UnitFrames", "healthTextColor", "#ff8000")
eq(own.health.LeftText.color[1], 1, "a color of the player's own")
eq(math.floor(own.health.LeftText.color[2] * 255 + 0.5), 128, "all of it")
eq(c.registered("UNIT_HEALTH"), false, "a color that doesn't change hears no health")
units.target = nil
onTarget()

ns.SetOption("UnitFrames", "healthTextColor", "default")
eq(own.health.LeftText.color[2], 1, "Default puts the game's color back")
ns.SetOption("UnitFrames", "barText", false)
eq(member.HealthBarContainer.LeftText.x, 0, "turned off: the party's place")
for name, text in pairs({ health = own.health.LeftText, mana = own.mana.LeftText, druid = druid.LeftText }) do
    eq(shade(text), "own", "turned off: the game's color, " .. name)
    eq(text.x, 2, "turned off: the game's place, " .. name)
end
eq(target.mana.RightText.x, -7, "turned off: the target's too")
eq(c.registered("UNIT_POWER_UPDATE"), false, "turned off: nothing heard")
