-- Unit Frames' Taller Health Bar: use the player's name strip for health too. Camelot's
-- PlayerFrame.lua sets the bar and its shared mask on both art swaps. Mainline's PlayerFrame.xml
-- centers the texts on the container and anchors animated loss and predictions to the bar.
--
-- This file has the part and the player frame. The target and focus frames are TallTargetBar.lua's,
-- since Blizzard lays those out again on every new target.
local _, ns = ...

local C_Texture, InCombatLockdown, ipairs, pairs = C_Texture, InCombatLockdown, ipairs, pairs

local L = ns.L
local module = ns.modules.UnitFrames:NewPart({
    key = "tallHealthBar", name = L.TALLHEALTHBAR_TITLE, description = L.TALLHEALTHBAR_DESC,
    section = L.TALLHEALTHBAR_TITLE,
    frames = { player = true, target = true, focus = true },
}, {
    tallHealthBar = false,
})
module.added = "2.0.0"
local internal = ns.modules.UnitFrames.internal

-- What this file and TallTargetBar.lua share.
local Tall = { module = module }
internal.Tall = Tall

-- Every number below is from build 1.60.1.71619: Camelot's PlayerFrame.lua and Mainline's
-- PlayerFrame.xml (Gethe's `forever` branch), and the pixels of the client's own art, in the frame's
-- units down and right from its top left corner.
--
-- The art (UI-HUD-UnitFrame-Player-PortraitOn-c60, at 17, 14.5) is solid down to 28.5 at the top
-- and again from 59.5, the line over the mana bar. The health mask lets 13 units of its 32 through
-- from 9.5 down (9 in the 1x art), so Blizzard's fill shows from 46.5 to 59.5. The mask and the bar
-- are stretched until those 13 units reach from 28.5 to 59.5. The fill's own art is padded alike.
local OPEN_TOP, OPEN_BOTTOM, MASK_SHOWN = 28.5, 59.5, 13
local TALL = (OPEN_BOTTOM - OPEN_TOP) / MASK_SHOWN
local TOP = -28 -- the container's, half a unit over the opening as Blizzard's is

-- The divider over the health bar (41.5 to 47.5) is part of the frame art, opaque, over a
-- background that's see-through, so nothing can cover it and still look like the mana bar's
-- background. While the bar is tall, Blizzard's art is hidden and the same art is drawn in pieces
-- without the divider: each is { left, top, right, bottom } on the frame, then the top and bottom it
-- comes from in the art where that's somewhere else. The background is the short health bar's own,
-- the same as the mana bar's: its shadow (46.5 to 48.5), then the rest stretched. The borders beside
-- the divider come from lower down, where they're plain. With a third power bar Blizzard shows other
-- art, from the same corner, whose pieces are in the same places.
local ART, POWER_ART = "UI-HUD-UnitFrame-Player-PortraitOn", "UI-HUD-UnitFrame-Player-PortraitOn-ClassResource"
local ART_X, ART_Y, END = 17, 14.5, 215 -- the art's left, top, and right
local BORDER, INNER_LEFT, INNER_RIGHT = 86.5, 89.5, 209 -- the opening's borders and what's between
local PIECES = {
    { ART_X, ART_Y, BORDER }, -- no bottom: down to the art's own
    { BORDER, ART_Y, END, OPEN_TOP },
    { BORDER, OPEN_TOP, INNER_LEFT, 40 },
    { INNER_RIGHT, OPEN_TOP, END, 40 },
    { BORDER, 40, INNER_LEFT, 57.5, 49, 57.5 },
    { INNER_RIGHT, 40, END, 57.5, 49, 57.5 },
    { INNER_LEFT, OPEN_TOP, INNER_RIGHT, 30.5, 46.5, 48.5 },
    { INNER_LEFT, 30.5, INNER_RIGHT, 57.5, 48.5, 57.5 },
    { BORDER, 57.5, END },
}

-- The aggro glow (FrameFlash) and the rest and combat glow (StatusTexture) also light up the old
-- name strip and divider, which would show through the background. Each is cut off at the opening:
-- the first keeps the portrait and the left border, and a piece of ours adds its top border back,
-- the second keeps the portrait, the rest of it being the divider's. With a third power bar of its
-- own, Blizzard lights Mainline's frame, whose lines are elsewhere than those of Forever's art
-- (the client has no c60 one), so ours is always the first, which fits that art too.
local FLASH, POWER_FLASH = "UI-HUD-UnitFrame-Player-PortraitOn-InCombat",
    "UI-HUD-UnitFrame-Player-PortraitOn-ClassResource-InCombat"
local STATUS = "UI-HUD-UnitFrame-Player-PortraitOn-Status"
local FLASH_CUT, FLASH_BOTTOM, STATUS_CUT = 88.5, 29.5, 89
local CENTER_X, CENTER_Y = 116, 50 -- of the frame, where Camelot centers the aggro glow

-- By container: our pieces of the art and of the aggro glow, and whether each shows.
local drawn = setmetatable({}, { __mode = "k" })

function Tall.AtlasInfo(name)
    local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name)
    return info and info.file and info.leftTexCoord and info.width and info.width > 0 and info.height > 0
        and info or nil
end
local atlasInfo = Tall.AtlasInfo

-- Shows on `texture`, which has the atlas's file (SetTexture), the part of the atlas between two
-- points of it, in its own units.
local function crop(texture, info, left, top, right, bottom)
    local across = (info.rightTexCoord - info.leftTexCoord) / info.width
    local down = (info.bottomTexCoord - info.topTexCoord) / info.height
    texture:SetTexCoord(info.leftTexCoord + left * across, info.leftTexCoord + right * across,
        info.topTexCoord + top * down, info.topTexCoord + bottom * down)
end

function Tall.NewPiece(container, layer, level)
    local piece = container:CreateTexture(nil, layer, nil, level)
    piece:SetSnapToPixelGrid(false) -- as the art itself is drawn
    piece:SetTexelSnappingBias(0)
    piece:Hide()
    return piece
end
local newPiece = Tall.NewPiece

-- Draws on `piece` its part of the art of `info`, whose top left corner is at `artX`, `artY` on the
-- frame: `place` is { left, top, right, bottom, from top, from bottom, from left }, where a missing
-- bottom is the art's own and a missing "from" is where the piece itself is.
function Tall.Place(piece, container, info, place, artX, artY)
    local left, top, right, bottom = place[1], place[2], place[3], place[4] or artY + info.height
    local from = (place[7] or left) - artX
    piece:SetTexture(info.file)
    piece:SetSize(right - left, bottom - top)
    piece:SetPoint("TOPLEFT", container, "TOPLEFT", left, -top)
    crop(piece, info, from, (place[5] or top) - artY, from + right - left, (place[6] or bottom) - artY)
end

-- Whether the art with a third power bar is the one to draw: Blizzard's bar, or Druid Mana Bar's.
local function hasPower(container)
    local state = internal.art[container]
    return drawn[container].power or (state and state.druid) or false
end

-- Draws the pieces from the art the frame shows now. False on a client without it.
local function drawArt(container)
    local info = atlasInfo(hasPower(container) and POWER_ART or ART)
    if not info then
        return false
    end
    for i, place in ipairs(PIECES) do
        local piece = drawn[container].art[i]
        Tall.Place(piece, container, info, place, ART_X, ART_Y)
        piece:Show()
    end
    return true
end
internal.DrawTallArt = drawArt

local function hideArt(container)
    for _, piece in ipairs(drawn[container].art) do
        piece:Hide()
    end
    drawn[container].glow:Hide()
    drawn[container].tall = false
    internal.SetArt(container, "tall", false)
end

-- Cuts Blizzard's glows, or puts them back as Camelot's PlayerFrame.lua sets them. Blizzard's own
-- SetAtlas on every art swap undoes the cut too. These keep their atlas, so SetTexCoord counts from 0
-- to 1 across the atlas, not the file, as Blizzard's BuilderSpenderFrame.lua uses it.
local function cutGlows(container, main, tall)
    local ours, flash, status = drawn[container], container.FrameFlash, main.StatusTexture
    local name = ours.power and not tall and POWER_FLASH or FLASH
    local info = flash and atlasInfo(name)
    if info then
        flash:SetAtlas(name, true)
        flash:SetTexCoord(0, 1, 0, 1)
        flash:SetPoint("CENTER", container, "CENTER", 0, 0)
        if tall then
            local left, top = CENTER_X - info.width / 2, CENTER_Y - info.height / 2
            local right = left + info.width
            flash:SetTexCoord(0, (FLASH_CUT - left) / info.width, 0, 1)
            flash:SetWidth(FLASH_CUT - left)
            flash:SetPoint("CENTER", container, "CENTER", (left + FLASH_CUT) / 2 - CENTER_X, 0)
            local glow = ours.glow
            glow:SetTexture(info.file)
            glow:SetSize(right - FLASH_CUT, FLASH_BOTTOM - top)
            glow:SetPoint("TOPLEFT", container, "TOPLEFT", FLASH_CUT, -top)
            crop(glow, info, FLASH_CUT - left, 0, info.width, FLASH_BOTTOM - top)
            glow:SetShown(ours.aggro)
        end
    end
    info = status and atlasInfo(STATUS)
    if info then
        status:SetAtlas(STATUS, true)
        status:SetTexCoord(0, 1, 0, 1)
        if tall then
            status:SetTexCoord(0, (STATUS_CUT - ART_X) / info.width, 0, 1)
            status:SetWidth(STATUS_CUT - ART_X)
        end
    end
end

---The shape of a glow around the player frame as it is now: Blizzard's own, or cut for the tall bar.
---@param frame table PlayerFrame or the preview's sample player
---@return table? info the atlas's, or nil on a client without it
---@return table? shape pieces for Tall.Place, with `x` and `y`, the art's own corner
function Tall.PlayerGlow(frame)
    local container = frame.PlayerFrameContainer
    local ours = drawn[container]
    local info = atlasInfo(FLASH)
    if not info then
        return nil
    end
    local left, top = CENTER_X - info.width / 2, CENTER_Y - info.height / 2
    local right = left + info.width
    if ours and ours.tall then
        return info, { x = left, y = top, { left, top, FLASH_CUT }, { FLASH_CUT, top, right, FLASH_BOTTOM } }
    end
    return info, { x = left, y = top, { left, top, right } }
end

local function layout(frame, tall)
    local content = frame and frame.PlayerFrameContent
    local main = content and content.PlayerFrameContentMain
    local health = main and main.HealthBarsContainer
    local bar = health and health.HealthBar
    local mask = health and health.HealthBarMask
    local name = frame and frame.name
    local container = frame and frame.PlayerFrameContainer
    if not (bar and mask and name and container and container.FrameTexture) then
        return
    end

    local ours = drawn[container]
    if not tall and not ours then
        return
    end
    if not ours then
        ours = { art = {}, tall = false, aggro = false }
        drawn[container] = ours
        for i in ipairs(PIECES) do
            ours.art[i] = newPiece(container, "BACKGROUND", 2) -- Blizzard's frame art's layer
        end
        ours.glow = newPiece(container, "OVERLAY", 0) -- the aggro glow's
        if container.FrameFlash and not frame.sample then
            ours.aggro = ns.IsTrue(container.FrameFlash:IsShown())
            ours.glow:SetVertexColor(container.FrameFlash:GetVertexColor())
        end
    end
    ours.power = frame.activeAlternatePowerBar ~= nil
    if tall and drawArt(container) then
        ours.tall = true
        internal.SetArt(container, "tall", true)
    else
        hideArt(container)
    end
    if frame.state ~= "vehicle" then
        cutGlows(container, main, ours.tall)
    end

    -- Vehicle art already reset the points, heights and mask, but not the name width.
    name:SetWidth(tall and 96 or 116)
    if frame.state == "vehicle" then
        return
    end

    -- Keep the bottom at -61, where mana starts. Grow the vertical padding of the texture and mask
    -- along with their heights: the fill starts 3.5 of the bar's 20 units down, half a unit under
    -- the container's top, and the bar 6 of the mask's 32. At 1 these are Blizzard's own numbers.
    -- Neither width nor the unit button changes.
    local scale = tall and TALL or 1
    local top = tall and TOP or -46
    health:SetHeight(61 + top)
    health:SetPoint("TOPLEFT", main, "TOPLEFT", 87, top)
    bar:SetHeight(20 * scale)
    bar:SetPoint("TOPLEFT", health, "TOPLEFT", 0, 3.5 * scale - 0.5)
    mask:SetHeight(32 * scale)
    mask:SetPoint("TOPLEFT", bar, "TOPLEFT", -2, 6 * scale)

    -- Leave the left end for the leader/guide icon and the portrait dragon. Move the
    -- raid group label up a row, even when hidden, so a combat roster change needs no work.
    name:SetPoint("CENTER", main, "TOPLEFT", tall and 158 or 149, tall and -19 or -37)
    local contextual = content.PlayerFrameContentContextual
    local group = contextual and contextual.GroupIndicator
    if group then
        group:SetPoint("BOTTOMRIGHT", frame, "TOPLEFT", 210, tall and -11 or -29)
    end
end

module.preview = {
    stage = "unitframes",
    situations = {},
    paint = function(stage, on)
        layout(stage.player, on and module:Covers("player"))
        Tall.LayoutTarget(stage.target, on and module:Covers(stage.target.sample.part))
    end,
}

-- In combat the frames can't be moved, but Blizzard may redraw its art (a vehicle, a loading
-- screen) with the short bar. Its own art, divider and all, is back at once, and ours after combat.
local function uncover()
    local container = _G.PlayerFrame and _G.PlayerFrame.PlayerFrameContainer
    if container and drawn[container] then
        hideArt(container)
    end
end

-- Blizzard shows, hides, and colors its aggro glow; our piece of it does the same.
local function followFlash(aggro)
    local ours = drawn[_G.PlayerFrame.PlayerFrameContainer]
    if ours then
        ours.aggro = aggro
        ours.glow:SetShown(aggro and ours.tall)
    end
end

local function onFlashShow()
    followFlash(true)
end

local function onFlashHide()
    followFlash(false)
end

-- Straight on, in case the color is secret.
local function onFlashColor(_, ...)
    local ours = drawn[_G.PlayerFrame.PlayerFrameContainer]
    if ours then
        ours.glow:SetVertexColor(...)
    end
end

local pending
local function apply()
    pending = false
    local frame = _G.PlayerFrame
    layout(frame, module:Covers("player") and frame and frame.state ~= "vehicle")
    for unit, name in pairs(Tall.TARGETS) do
        Tall.LayoutTarget(_G[name], module:Covers(unit), unit)
    end
end

local function later()
    if not pending then
        pending = true
        ns.AfterCombat(apply)
    end
end

local function queue()
    if InCombatLockdown() then
        uncover()
    end
    later()
end

-- Blizzard has just set its glows' atlases and sizes, so each shows whole again until ours is laid
-- out, which in combat isn't until it ends.
local function onArt()
    local frame = _G.PlayerFrame
    local container = frame and frame.PlayerFrameContainer
    if container and drawn[container] then
        local status = frame.PlayerFrameContent.PlayerFrameContentMain.StatusTexture
        for _, glow in ipairs({ container.FrameFlash, status }) do
            glow:SetTexCoord(0, 1, 0, 1)
        end
    end
    queue()
end

function module:OnEnable()
    self:Hook("PlayerFrame_UpdateArt", onArt)
    local container = _G.PlayerFrame and _G.PlayerFrame.PlayerFrameContainer
    local flash = container and container.FrameFlash
    self:Hook(flash, "Show", onFlashShow)
    self:Hook(flash, "Hide", onFlashHide)
    self:Hook(flash, "SetVertexColor", onFlashColor)
    Tall.HookTargets(self)
    queue()
end

function module:OnOptionChanged()
    later()
end

function module:OnDisable()
    local ours = drawn[_G.PlayerFrame and _G.PlayerFrame.PlayerFrameContainer or module]
    if ours then
        ours.aggro = false -- not followed from here on
    end
    Tall.ForgetAggro()
    queue()
end
