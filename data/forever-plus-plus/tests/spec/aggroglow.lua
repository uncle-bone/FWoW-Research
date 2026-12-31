-- Smart Aggro Glow: Blizzard's glow is hidden while you're alone, follows a tank's lead instead of
-- its threat, and stays Blizzard's with a hidden reading, the options off, or the part off.
local T = ...
local eq = T.eq
local c = T.Core()
local ns = c.ns

local world = { group = false, pet = false, warn = true, tank = false, threat = {}, lead = {}, combat = true,
    attack = true, tapped = false, dead = false }
IsInGroup = function() return world.group end
UnitExists = function(unit) return unit ~= "pet" or world.pet end
UnitIsDead = function() return world.dead end
UnitCanAttack = function() return world.attack end
UnitAffectingCombat = function() return world.combat end
UnitIsTapDenied = function() return world.tapped end
UnitThreatSituation = function(_, mob) return world.threat[mob or "player"] end
UnitThreatLeadSituation = function(_, mob) return world.lead[mob] end
IsThreatWarningEnabled = function() return world.warn end
GetThreatStatusColor = function(status)
    assert(status ~= T.game.secret, "a hidden status never goes to GetThreatStatusColor")
    return status, 0, 0
end
ns.Units = { PlayerTanks = function() return world.tank end }

local function newGlow()
    local glow = { shown = false }
    function glow:Show() self.shown = true end
    function glow:Hide() self.shown = false end
    function glow:SetVertexColor(r) self.level = r end
    function glow:SetPoint(_, frame) self.on = frame end
    return glow
end
local own, target, focus = newGlow(), newGlow(), newGlow()
PlayerFrame = { PlayerFrameContainer = { FrameFlash = own } }
TargetFrame = { TargetFrameContainer = { Flash = target } }
FocusFrame = { TargetFrameContainer = { Flash = focus } }

T.load("Locales/enUS/Units", ns)
T.load("Modules/Units/UnitFrames/UnitFrames", ns)
T.load("Modules/Units/UnitFrames/AggroGlow", ns)
local hook
function ns.modules.UnitFrames.partsByKey.aggroGlow:Hook(_, fn)
    hook = function(glow, unit)
        if self.enabled then
            fn(glow, nil, unit)
        end
    end
end
c.Login()

-- What Blizzard's UnitFrame_UpdateThreatIndicator does, then what the part does after it.
local function blizzard()
    for unit, glow in pairs({ player = own, target = target, focus = focus }) do
        local status = world.threat[unit]
        if world.warn and not world.dead and status and status ~= T.game.secret and status > 0 then
            glow:SetVertexColor(status)
            glow:Show()
        else
            glow:Hide()
        end
        if hook then
            hook(glow, unit)
        end
    end
end
local function look(glow)
    return glow.shown and glow.level or 0
end

world.threat = { player = 3, target = 3 }
blizzard()
eq(look(target), 3, "off to start: Blizzard's glow")
ns.SetOption("UnitFrames", "aggroGlow", true)
eq(look(own) + look(target), 0, "turned on alone: both glows hide at once")
blizzard()
eq(look(own) + look(target), 0, "alone: they stay hidden after Blizzard's update")
eq(focus.on, FocusFrame.TargetFrameContainer, "the focus's glow is on the focus frame")
world.pet = true
c.fire("UNIT_PET", "player")
c.wait(1)
eq(look(target), 3, "a pet is company: Blizzard's glow is back")
world.pet = false
ns.SetOption("UnitFrames", "glowAlone", false)
eq(look(own), 3, "Hide While Alone off")
ns.SetOption("UnitFrames", "glowAlone", true)
world.group = true
c.fire("GROUP_ROSTER_UPDATE")
c.wait(1)
eq(look(own) + look(target), 6, "in a group: Blizzard's glow")

-- A tank: quiet while it's safely theirs, and louder the closer the next one is.
world.tank, world.lead = true, { target = 0, focus = 3 }
blizzard()
eq(look(own) + look(target), 0, "a tank holding the target: no glow")
eq(look(focus), 3, "a tank's focus on someone else: red")
world.lead.target = 1
c.fire("UNIT_THREAT_LIST_UPDATE", "target")
eq(look(target), 1, "someone catching up shows without Blizzard's update")
world.combat = false
blizzard()
eq(look(target), 0, "not for an enemy that isn't fighting")
world.combat, world.tapped = true, true
blizzard()
eq(look(target), 0, "nor one that's someone else's")
world.tapped, world.attack = false, false
blizzard()
eq(look(target), 0, "nor one you can't attack")
world.attack = true

T.game.secret = "secret"
world.lead.target = "secret"
blizzard()
eq(look(target), 3, "a hidden lead leaves Blizzard's glow")
world.threat.target = "secret"
target:Hide()
ns.SetOption("UnitFrames", "glowTank", false)
eq(look(target), 0, "a hidden threat is never compared")
world.threat.target = 3
ns.SetOption("UnitFrames", "glowTank", true)
world.lead.target = 2
blizzard()
eq(look(target), 2, "read again once it can be")

world.warn = false
blizzard()
eq(look(own) + look(target) + look(focus), 0, "the game's own setting off: no glow, a tank's neither")
world.warn = true
ns.SetOption("UnitFrames", "aggroGlow", false)
eq(look(own) + look(target), 6, "turned off: Blizzard's rule at once")
eq(focus.on, TargetFrame.TargetFrameContainer, "and Blizzard's place for the focus's")
world.lead.target = 1
blizzard()
eq(look(target), 3, "and the part leaves it alone")
