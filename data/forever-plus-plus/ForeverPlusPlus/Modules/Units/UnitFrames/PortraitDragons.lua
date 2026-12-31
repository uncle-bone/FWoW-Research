-- Unit Frames' Portrait Dragons (a module of its own, PlayerPortrait, up to 1.10.0): the dragon
-- the target frame puts around an elite or rare mob's portrait, around your own and around a
-- player you target or have as your focus. The level circle's size, once its option too, is Level
-- Size's (LevelSize.lua).
--
-- Forever's player frame is Mainline's (Blizzard_UnitFrame/Mainline/PlayerFrame.xml) with
-- Camelot's overrides (Camelot/PlayerFrame.lua): the portrait is 60x60 at TOPLEFT 24, -19 of
-- PlayerFrame.PlayerFrameContainer.
--
-- The target frame is its mirror (Mainline/TargetFrame.xml with Camelot/TargetFrame.lua). It draws
-- its dragon as TargetFrameContainer.BossPortraitFrameTexture at TOPRIGHT of its container, with the
-- atlas and offsets of Camelot/TargetFrameUtils.lua's GetBossPortraitFrameData, and only for a mob: a
-- player's classification is "normal", so ours and Blizzard's never show together (Gethe
-- `forever` branch, checked 2026-11-27). The focus frame is made from the same template.
--
-- The dragon is a texture of ours on the container. Nothing of Blizzard's is moved, sized, shown,
-- hidden, or reparented, so the secure frames are never touched. It's laid out out of combat
-- (ns.AfterCombat); in combat only its alpha changes, which is all a new target needs.
local _, ns = ...

local _G, ipairs, pairs = _G, ipairs, pairs
local C_Texture, UnitIsPlayer = C_Texture, UnitIsPlayer

local L = ns.L

local module = ns.modules.UnitFrames:NewPart({
    key = "portraitDragons", name = L.PORTRAITDRAGONS_TITLE, description = L.PLAYERPORTRAIT_DESC,
    section = L.PORTRAITDRAGONS_TITLE,
    frames = { player = true, target = false, focus = false }, -- on those two only around a player
}, {
    portraitDragons = false,
    chain = "elite",
})
module.added = "1.10.0"

-- The target frame's dragons, by the atlas names Blizzard's own code uses (Forever draws them
-- from its `-c60` sheet: Gold and Rare-Silver 100x100, Rare-Silver-Winged 110x89; wago.tools
-- UiTextureAtlasMember, build 1.60.1.71139). Camelot's target uses Gold for an elite and the winged
-- silver for a rare or rare elite; Mainline's plain silver, at Gold's place, is Rare here, as the
-- silver dragon without wings is Classic's rare.
local ATLAS = {
    elite = "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Gold",
    rare = "ui-hud-unitframe-target-portraiton-boss-rare-silver",
    rareelite = "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Rare-Silver-Winged",
}
-- Where each goes, { x, y }. On the target, TOPRIGHT of its container, as Camelot's code places
-- them. On the player, TOPLEFT of its container with those mirrored: x -1 - x and y - 1, since the
-- player's portrait sits 1 further in and 1 lower than the target's.
local TARGET_OFFSETS = { elite = { 0, 1 }, rare = { 0, 1 }, rareelite = { 8, -7 } }
local PLAYER_OFFSETS = { elite = { -1, 0 }, rare = { -1, 0 }, rareelite = { -9, -8 } }

-- One of the frames, by its key. Each holds the dragon once laid out (chain), what it was last laid
-- out as (chainStyle), so a change made in combat shows only once it's laid out, and on the target
-- and focus whether a player is on the frame (isPlayer): only then does it get our dragon.
local function newSide(key)
    return { key = key, isPlayer = false }
end
local player, target, focus = newSide("player"), newSide("target"), newSide("focus")
local SIDES = { player, target, focus }

-- Where the dragon goes on each kind of frame.
local PLAYER_PLACE = {
    offsets = PLAYER_OFFSETS, point = "TOPLEFT", mirrored = true,
    -- Above the frame art and the combat glow, as the target frame's dragon is.
    layer = "OVERLAY", sublevel = 2,
}
local TARGET_PLACE = {
    offsets = TARGET_OFFSETS, point = "TOPRIGHT",
    -- BossPortraitFrameTexture's own layer, over the threat glow.
    layer = "ARTWORK", sublevel = 2,
}
local function placeOf(side)
    return side.key == "player" and PLAYER_PLACE or TARGET_PLACE
end

-- The container of Blizzard's frame art, which our dragon sits in, or nil on a client without it.
function player.container()
    return PlayerFrame and PlayerFrame.PlayerFrameContainer
end

function target.container()
    return _G.TargetFrame and _G.TargetFrame.TargetFrameContainer
end

function focus.container()
    return _G.FocusFrame and _G.FocusFrame.TargetFrameContainer
end

-- Whether the frame shows the player's own art: in a vehicle Blizzard swaps it for the vehicle's
-- ring and portrait (PlayerFrame_ToVehicleArt), which the dragon doesn't fit.
function player.wanted()
    local frame = PlayerFrame
    return frame ~= nil and (frame.state == nil or frame.state == "player")
end

local function onPlayer(side)
    return side.isPlayer
end
target.wanted, focus.wanted = onPlayer, onPlayer

function module:IsAvailable()
    return player.container() ~= nil
end

module:AddOptions({
    {
        key = "chain",
        name = L.PLAYERPORTRAIT_CHAIN,
        description = L.PLAYERPORTRAIT_CHAIN_DESC,
        choices = {
            { "elite", L.PLAYERPORTRAIT_CHAIN_ELITE },
            { "rare", L.PLAYERPORTRAIT_CHAIN_RARE },
            { "rareelite", L.PLAYERPORTRAIT_CHAIN_RAREELITE },
        },
    },
})

local function atlasInfo(atlas)
    return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
end

-- The module's page draws on two sample frames (ns.Previews' unit frames stage), each a side
-- like the ones above with `sample` set. They show only while `sampleOn`, which the page's Hold to
-- Compare turns off.
local sampleOn = false

local function sideOn(side)
    return (sampleOn or not side.sample) and module:Covers(side.key)
end

local function styleOf(side)
    return module:For(side.key).chain
end

-- Draws one of the dragons on a frame's own texture. The target's as Blizzard's code does, at the
-- atlas's size. The player's left to right, through the atlas's file and coordinates, so it
-- doesn't depend on how this client treats tex coords set over an atlas. False when the client
-- hasn't the atlas.
local function drawChain(side, atlas)
    local info = atlasInfo(atlas)
    if not info then
        return false
    end
    if not placeOf(side).mirrored then
        side.chain:SetAtlas(atlas, true)
        return true
    end
    local file = info.file or info.filename
    if not file then
        return false
    end
    side.chain:SetTexture(file)
    side.chain:SetTexCoord(info.rightTexCoord, info.leftTexCoord, info.topTexCoord, info.bottomTexCoord)
    side.chain:SetSize(info.width, info.height)
    return true
end

-- Alpha only, so this is safe in combat.
local function updateShown(side)
    if side.chain then
        local wanted = sideOn(side) and side.chainStyle ~= nil
            and side.chainStyle == styleOf(side) and side:wanted()
        side.chain:SetAlpha(wanted and 1 or 0)
    end
end

-- Draws and places the dragon, made the first time. Out of combat only, though it's our own: it sits
-- on a secure frame.
local function layout(side)
    local container = side.container()
    if not (sideOn(side) and container) then
        return
    end
    local place = placeOf(side)
    if not side.chain then
        side.chain = container:CreateTexture(nil, place.layer, nil, place.sublevel)
        side.chain:SetAlpha(0)
    end
    local style = styleOf(side)
    local offset = place.offsets[style]
    if offset and drawChain(side, ATLAS[style]) then
        side.chain:ClearAllPoints()
        side.chain:SetPoint(place.point, container, place.point, offset[1], offset[2])
        side.chainStyle = style
    else
        side.chainStyle = nil
    end
    updateShown(side)
end

local function layoutAll()
    for _, side in ipairs(SIDES) do
        layout(side)
    end
end

local function updateAll()
    for _, side in ipairs(SIDES) do
        updateShown(side)
    end
end

local function updatePlayer()
    updateShown(player)
end

-- The module's page: the dragons on the sample player and target frames, laid out by the same code as
-- the real ones. Each is a side as the real ones are; nothing here is secure, so they're laid out at
-- once. A sample with a class is a player.
local samplePlayer, sampleTarget

local function sampleSide(key, container)
    local side = newSide(key)
    side.sample, side.wanted = true, onPlayer
    function side.container()
        return container
    end
    return side
end

module.preview = {
    stage = "unitframes",
    situations = { "target" },
    paint = function(stage, on)
        if not samplePlayer then
            samplePlayer = sampleSide("player", stage.player.PlayerFrameContainer)
            sampleTarget = sampleSide("target", stage.target.TargetFrameContainer)
            samplePlayer.isPlayer = true
        end
        sampleOn = on
        sampleTarget.key, sampleTarget.isPlayer = stage.target.sample.part, stage.target.sample.class ~= nil
        for _, side in ipairs({ samplePlayer, sampleTarget }) do
            layout(side)
            updateShown(side)
        end
    end,
}

-- Someone else on the target or focus frame.
local EVENTS = { PLAYER_TARGET_CHANGED = target, PLAYER_FOCUS_CHANGED = focus }
local function onUnit(event)
    local side = EVENTS[event]
    side.isPlayer = ns.IsTrue(UnitIsPlayer(side.key))
    updateShown(side)
end

function module:OnEnable()
    -- Vehicle art in and out.
    self:Hook("PlayerFrame_UpdateArt", updatePlayer)
    for event in pairs(EVENTS) do
        self:On(event, onUnit)
        onUnit(event)
    end
    ns.AfterCombat(layoutAll)
end

-- What was turned off goes at once; what was turned on shows once laid out.
function module:OnOptionChanged()
    updateAll()
    ns.AfterCombat(layoutAll)
end

-- module.enabled is already false, so the dragons fade out.
function module:OnDisable()
    updateAll()
end
