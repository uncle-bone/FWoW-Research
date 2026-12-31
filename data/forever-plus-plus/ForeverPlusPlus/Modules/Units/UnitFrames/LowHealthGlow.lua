-- Unit Frames' Low Health Glow: a glow around the player, target, or focus frame while whoever is on
-- it has little health left: time to heal or run, or to finish it off.
--
-- Health is secret, so nothing here knows whether a glow shows. UnitHealthPercent puts the health
-- through a step curve of ours in the client, and the alpha that comes back, which may be secret too,
-- goes straight to SetAlpha. So the glow is steady: an animation would set the alpha over that one.
--
-- It has the shape of Blizzard's aggro glow, the client's own art in another color, and lies over it,
-- since an enemy that's nearly dead is on somebody. While Taller Health Bar is on, it's cut as that
-- part cuts the aggro glow (TallHealthBar.lua's Tall.PlayerGlow, TallTargetBar.lua's Tall.TargetGlow).
-- Everything drawn is a texture of ours on the frame's container, which isn't protected, so all of it
-- works in combat.
local _, ns = ...

local _G, ipairs, pairs, setmetatable = _G, ipairs, pairs, setmetatable
local UnitExists, UnitIsDeadOrGhost, UnitHealthPercent = UnitExists, UnitIsDeadOrGhost, UnitHealthPercent

local L = ns.L
local Colors = ns.Colors
local internal = ns.modules.UnitFrames.internal
local Tall = internal.Tall

local module = ns.modules.UnitFrames:NewPart({
    key = "lowHealthGlow", name = L.LOWHEALTHGLOW_TITLE, description = L.LOWHEALTHGLOW_DESC,
    section = L.LOWHEALTHGLOW_TITLE,
    frames = { player = true, target = true, focus = true },
}, {
    lowHealthGlow = false,
    glowBelow = 20, -- percent of the health: Execute's and Hammer of Wrath's
    glowColor = "white", -- none of the aggro glow's own three
})
module.added = "2.0.0"

local COLORS = {
    { "white", L.LOWHEALTHGLOW_COLOR_WHITE, 1, 1, 1 },
    { "gold", L.LOWHEALTHGLOW_COLOR_GOLD, Colors.GOLD[1], Colors.GOLD[2], Colors.GOLD[3] },
    { "red", L.LOWHEALTHGLOW_COLOR_RED, 1, 0, 0 },
}
module:AddOptions({
    { key = "glowBelow", name = L.LOWHEALTHGLOW_BELOW, description = L.LOWHEALTHGLOW_BELOW_DESC,
        min = 5, max = 50, step = 5, format = "%d%%" },
    Colors.Option("glowColor", COLORS, { name = L.LOWHEALTHGLOW_COLOR, description = L.LOWHEALTHGLOW_COLOR_DESC }),
})

function module:IsAvailable()
    return UnitHealthPercent ~= nil and _G.C_CurveUtil ~= nil
end

local FRAMES = { player = "PlayerFrame", target = "TargetFrame", focus = "FocusFrame" }
-- Where Blizzard has its aggro glow on each kind of frame, and where ours goes over it, under the
-- dragons (PortraitDragons.lua).
local PLAYER_LAYER = { "OVERLAY", 0, 1 }
-- The dragon Blizzard puts on an elite is one above the aggro glow, with no room between them, so that
-- one goes a level down while ours can show. Nothing else on the container is there.
local TARGET_LAYER = { "ARTWORK", 1, 1, 0 }

local glows = setmetatable({}, { __mode = "k" }) -- one of Blizzard's frames, or a sample -> our glow
local byContainer = setmetatable({}, { __mode = "k" }) -- the same, by the frame's container
local curves = {} -- a share of the health in percent -> the step curve for it; false without curves
local sampleOn = false -- whether the module's page shows the part on

-- What's ours on a frame: `pieces`, its two textures, the second only round a tall bar.
local function glowOf(frame, key)
    local container = frame and (frame.PlayerFrameContainer or frame.TargetFrameContainer)
    if not container then
        return nil
    end
    local glow = glows[frame]
    if not glow then
        local layer = frame.PlayerFrameContainer and PLAYER_LAYER or TARGET_LAYER
        glow = { frame = frame, container = container, layer = layer, key = key, minus = false, pieces = {
            Tall.NewPiece(container, layer[1], layer[3]), Tall.NewPiece(container, layer[1], layer[3]),
        } }
        glows[frame], byContainer[container] = glow, glow
    end
    return glow
end

local function isOn(glow)
    if glow.frame.sample and not sampleOn or not module:Covers(glow.key) then
        return false
    end
    -- In a vehicle the frame is Blizzard's other art, which this glow doesn't fit.
    return glow.frame.state ~= "vehicle"
end

-- The shape for the art the frame shows now, or nothing while it's off.
local function draw(glow)
    local on = isOn(glow)
    local info, shape
    if on and glow.layer == PLAYER_LAYER then
        info, shape = Tall.PlayerGlow(glow.frame)
    elseif on then
        info, shape = Tall.TargetGlow(glow.frame, glow.minus)
    end
    for i, piece in ipairs(glow.pieces) do
        local place = info and shape[i]
        if place then
            Tall.Place(piece, glow.container, info, place, shape.x, shape.y)
        end
        piece:SetShown(place ~= nil)
    end
    local flash = glow.container.Flash
    if flash then
        flash:SetDrawLayer(glow.layer[1], on and glow.layer[4] or glow.layer[2])
    end
end

-- Gives the glow the alpha for the health there is.
local function light(glow)
    if not isOn(glow) then
        return
    end
    local frame = glow.frame
    local below = module:For(glow.key).glowBelow
    local alpha = 0
    if frame.sample then
        local health = frame.bars[1]
        alpha = health.value * 100 <= health.max * below and 1 or 0
    elseif UnitExists(frame.unit) and not ns.IsTrue(UnitIsDeadOrGhost(frame.unit)) then
        if curves[below] == nil then
            curves[below] = ns.LowStepCurve(below / 100) or false
        end
        if curves[below] then
            alpha = UnitHealthPercent(frame.unit, true, curves[below])
        end
    end
    for _, piece in ipairs(glow.pieces) do
        piece:SetAlpha(alpha)
    end
end

-- All of it. A color sets an alpha of its own, so the alpha is after it.
local function refresh(glow)
    draw(glow)
    if isOn(glow) then
        local r, g, b = Colors.Read(COLORS, module:For(glow.key).glowColor)
        for _, piece in ipairs(glow.pieces) do
            piece:SetVertexColor(r or 1, g or 1, b or 1)
        end
        light(glow)
    end
end

-- Druid Mana Bar or Taller Health Bar has just changed the art of a container.
function internal.OnArt(container)
    local glow = byContainer[container]
    if glow and (module.enabled or glow.frame.sample) then
        draw(glow)
    end
end

module.preview = {
    stage = "unitframes",
    situations = { "target", "low" },
    paint = function(stage, on)
        sampleOn = on
        for _, frame in ipairs({ stage.player, stage.target }) do
            local glow = glowOf(frame)
            glow.key = frame.sample.part
            refresh(glow)
        end
    end,
}

local function eachGlow(fn)
    for key, name in pairs(FRAMES) do
        local glow = glowOf(_G[name], key)
        if glow then
            fn(glow)
        end
    end
end

-- Into a vehicle or out of it, or Blizzard's own third bar came or went.
local function onPlayerArt()
    local glow = glows[_G.PlayerFrame]
    if glow then
        refresh(glow)
    end
end

-- A new target. A mob of the weakest kind has a glow of its own.
local function onTarget(frame, classification)
    local glow = glows[frame]
    if glow then
        glow.minus = ns.IsReadable(classification) and classification == "minus"
        draw(glow)
    end
end

-- Someone else on the frame, which no health event may follow.
local function onUnit(frame)
    local glow = glows[frame]
    if glow then
        light(glow)
    end
end

local function onHealth(_, unit)
    local glow = glows[_G[FRAMES[unit]]]
    if glow then
        light(glow)
    end
end

-- Dead, a ghost, or alive again.
local function onLife()
    onHealth(nil, "player")
end

local EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH" }
local function listen()
    for _, event in ipairs(EVENTS) do
        module:Off(event, onHealth)
        for key in pairs(FRAMES) do
            if module:Covers(key) then
                module:OnUnit(event, { key }, onHealth)
            end
        end
    end
end

function module:OnEnable()
    self:Hook("PlayerFrame_UpdateArt", onPlayerArt)
    self:Hook(_G.TargetFrame, "UpdateHealthBarVisuals", onTarget)
    self:Hook(_G.FocusFrame, "UpdateHealthBarVisuals", onTarget)
    self:Hook("UnitFrame_Update", onUnit)
    for _, event in ipairs({ "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST" }) do
        self:On(event, onLife)
    end
    for _, key in ipairs({ "target", "focus" }) do
        local glow = glowOf(_G[FRAMES[key]], key)
        if glow then
            local kind = UnitExists(key) and _G.UnitClassification(key)
            glow.minus = ns.IsReadable(kind) and kind == "minus"
        end
    end
    listen()
    eachGlow(refresh)
end

function module:OnOptionChanged()
    listen()
    eachGlow(refresh)
end

-- module.enabled is already false here, so each glow goes.
function module:OnDisable()
    eachGlow(refresh)
end
