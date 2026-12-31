-- Unit Frames' Smart Aggro Glow: Blizzard's red glow around the player, target, and focus frames,
-- only when it says something. Blizzard shows it whenever an enemy is on you, which alone is every
-- enemy you fight, and for a tank is the job done. So it can stay hidden while you have no group and
-- no pet, and for a tank show how close the next player is to taking the enemy instead, which is what
-- Blizzard's own nameplates show a tank.
--
-- UnitFrame_UpdateThreatIndicator shows, colors, or hides each glow from scratch every time, so this
-- runs after it and changes only what it just did. A threat reading may be secret and can't be
-- compared then: the glow stays as Blizzard has it.
local _, ns = ...

local _G, ipairs, pairs, setmetatable = _G, ipairs, pairs, setmetatable
local IsInGroup, UnitExists, UnitIsDead, UnitCanAttack = IsInGroup, UnitExists, UnitIsDead, UnitCanAttack
local UnitAffectingCombat, UnitIsTapDenied = UnitAffectingCombat, UnitIsTapDenied
local UnitThreatSituation, UnitThreatLeadSituation = UnitThreatSituation, UnitThreatLeadSituation
local GetThreatStatusColor, IsThreatWarningEnabled = GetThreatStatusColor, IsThreatWarningEnabled

local L = ns.L

local module = ns.modules.UnitFrames:NewPart({
    key = "aggroGlow", name = L.AGGROGLOW_TITLE, description = L.AGGROGLOW_DESC, section = L.AGGROGLOW_TITLE,
    frames = { player = true, target = true, focus = true },
}, {
    aggroGlow = false,
    glowAlone = true,
    glowTank = true,
})
module.added = "2.0.0"

module:AddOptions({
    { key = "glowAlone", name = L.AGGROGLOW_ALONE, description = L.AGGROGLOW_ALONE_DESC },
    { key = "glowTank", name = L.AGGROGLOW_TANK, description = L.AGGROGLOW_TANK_DESC },
})

local unitOf = setmetatable({}, { __mode = "k" }) -- Blizzard's glow -> "player", "target", or "focus"

local function isAlone()
    return not IsInGroup() and not UnitExists("pet")
end

-- A threat status as a number, 0 for none, or nil for one the game hides.
local function status(value)
    if not ns.IsReadable(value) then
        return nil
    end
    return value or 0
end

-- How much a tank should worry about losing `unit`, as `status`. An enemy that isn't fighting, or is
-- someone else's, isn't the tank's to hold.
local function losing(unit)
    if not (ns.IsTrue(UnitAffectingCombat(unit)) and ns.IsTrue(UnitCanAttack("player", unit)))
        or ns.IsTrue(UnitIsTapDenied(unit)) or ns.IsTrue(UnitIsDead(unit)) then
        return 0
    end
    return status(UnitThreatLeadSituation("player", unit))
end

local function show(glow, level)
    if level > 0 then
        glow:SetVertexColor(GetThreatStatusColor(level))
        glow:Show()
    else
        glow:Hide()
    end
end

-- Changes what Blizzard has just made of the glow, if there's anything to change. True when it did.
local function change(glow, unit)
    -- The game's own setting can turn the glow off (its threatWarning CVar), and off it stays.
    if not (module:Covers(unit) and IsThreatWarningEnabled()) then
        return false
    end
    local settings = module:For(unit)
    if settings.glowAlone and isAlone() then
        glow:Hide()
        return true
    elseif settings.glowTank and UnitThreatLeadSituation and ns.Units.PlayerTanks() then
        -- Your own frame's glow says an enemy is on you, whichever that is: no news to a tank.
        local level = unit == "player" and 0 or losing(unit)
        if level then
            show(glow, level)
            return true
        end
    end
    return false
end

local function onThreat(glow)
    local unit = glow and unitOf[glow]
    if unit then
        change(glow, unit)
    end
end

-- The glow from the start, without Blizzard's function, whose call from here would taint what it
-- touches: Blizzard's own rule, then ours.
local function refresh(glow, unit)
    if change(glow, unit) then
        return
    end
    local level = 0
    if IsThreatWarningEnabled() and not ns.IsTrue(UnitIsDead(unit)) then
        if unit == "player" then
            level = status(UnitThreatSituation("player"))
        else
            level = status(UnitThreatSituation("player", unit))
        end
    end
    if level then -- else it's hidden, and Blizzard's next update has it right
        show(glow, level)
    end
end

local function update()
    for glow, unit in pairs(unitOf) do
        if UnitExists(unit) then
            refresh(glow, unit)
        end
    end
end

-- A group forming, a stance, and a role each send several events at once.
local updateSoon, cancelUpdate = ns.Frames.Coalesce(update, nil, module)

-- The next player catching up changes nothing about the tank's own threat, so Blizzard doesn't update
-- the glow for it.
local function onThreatList(_, unit)
    if not (module:Covers(unit) and module:For(unit).glowTank) then
        return
    end
    for glow, on in pairs(unitOf) do
        if on == unit then
            refresh(glow, unit)
        end
    end
end

-- Blizzard hangs the focus frame's glow on the target frame (Camelot's TargetFrame.lua names
-- TargetFrame where it means the frame itself), so it lights the wrong one. While the part is on for
-- the focus, it's around the focus frame, in the same place.
local function placeFocusGlow()
    local target, focus = _G.TargetFrame, _G.FocusFrame
    local own, blizzards = focus and focus.TargetFrameContainer, target and target.TargetFrameContainer
    if own and own.Flash and blizzards then
        own.Flash:SetPoint("CENTER", module:Covers("focus") and own or blizzards, "CENTER", -1, 1)
    end
end

local EVENTS = { "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED", "UPDATE_SHAPESHIFT_FORM" }

function module:OnEnable()
    local player, target, focus = _G.PlayerFrame, _G.TargetFrame, _G.FocusFrame
    for unit, glow in pairs({
        player = player and player.PlayerFrameContainer and player.PlayerFrameContainer.FrameFlash,
        target = target and target.TargetFrameContainer and target.TargetFrameContainer.Flash,
        focus = focus and focus.TargetFrameContainer and focus.TargetFrameContainer.Flash,
    }) do
        unitOf[glow] = unit
    end
    placeFocusGlow()
    self:Hook("UnitFrame_UpdateThreatIndicator", onThreat)
    for _, event in ipairs(EVENTS) do
        if ns.HasEvent(event) then
            self:On(event, updateSoon)
        end
    end
    self:OnUnit("UNIT_PET", { "player" }, updateSoon)
    self:OnUnit("UNIT_THREAT_LIST_UPDATE", { "target", "focus" }, onThreatList)
    update()
end

function module:OnOptionChanged()
    placeFocusGlow()
    update()
end

-- module.enabled is already false here, so each glow goes back to Blizzard's rule.
function module:OnDisable()
    cancelUpdate()
    placeFocusGlow()
    update()
end
