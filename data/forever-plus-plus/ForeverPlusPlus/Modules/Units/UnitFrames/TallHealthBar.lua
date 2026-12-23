-- Unit Frames' Taller Health Bar: use the player's name strip for health too. Camelot's
-- PlayerFrame.lua sets the bar and its shared mask on both art swaps. Mainline's PlayerFrame.xml
-- centers the texts on the container and anchors animated loss and predictions to the bar.
local _, ns = ...

local C_Texture, InCombatLockdown, ipairs = C_Texture, InCombatLockdown, ipairs

local L = ns.L
local module = ns.modules.UnitFrames:NewPart({
    key = "tallHealthBar", name = L.TALLHEALTHBAR_TITLE, description = L.TALLHEALTHBAR_DESC,
    section = L.TALLHEALTHBAR_TITLE,
}, { tallHealthBar = false })
module.added = "2.0.0"

-- Cover the divider in the frame art even where the bar is empty. Keep it below the fill
-- and animated loss, clipped by the same mask, without changing Blizzard's own Background.
local backgrounds = setmetatable({}, { __mode = "k" })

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

-- The old divider (41.5 to 47.5) joins the border past the bar's ends (88.5 and 208.5), where the
-- background can't reach. Each join is covered with the same strip of the art from 10 units lower,
-- where the border is plain. With a third power bar Blizzard shows other art, a little different
-- there but at the same corner (its 74 units centered 1.5 lower).
local ART, ART_HEIGHT = "UI-HUD-UnitFrame-Player-PortraitOn", 71
local POWER_ART, POWER_HEIGHT = "UI-HUD-UnitFrame-Player-PortraitOn-ClassResource", 74
local ART_X, ART_Y, ART_WIDTH = 17, 14.5, 198
local ENDS = { { 86.5, 89.5 }, { 208.5, 212 } } -- left and right of each strip
local END_TOP, END_HEIGHT, LOWER = 40, 8, 10

-- The strips over the divider's ends, on `health`, placed from the frame's corner.
local function newEnds(frame, health)
    local ends = {}
    for i, x in ipairs(ENDS) do
        local strip = health:CreateTexture(nil, "BACKGROUND", nil, -7)
        strip:SetSnapToPixelGrid(false) -- as the art itself is drawn
        strip:SetTexelSnappingBias(0)
        strip:SetSize(x[2] - x[1], END_HEIGHT)
        strip:SetPoint("TOPLEFT", frame, "TOPLEFT", x[1], -END_TOP)
        ends[i] = strip
    end
    return ends
end

-- Draws the strips from the art the frame shows now, or hides them.
local function drawEnds(ends, tall, power)
    local info = tall and C_Texture and C_Texture.GetAtlasInfo
        and C_Texture.GetAtlasInfo(power and POWER_ART or ART)
    local shown = info and info.file and info.leftTexCoord and true or false
    for i, strip in ipairs(ends) do
        if shown then
            local across, down = info.rightTexCoord - info.leftTexCoord, info.bottomTexCoord - info.topTexCoord
            local x, height = ENDS[i], power and POWER_HEIGHT or ART_HEIGHT
            local top = END_TOP + LOWER - ART_Y
            strip:SetTexture(info.file)
            strip:SetTexCoord(info.leftTexCoord + (x[1] - ART_X) / ART_WIDTH * across,
                info.leftTexCoord + (x[2] - ART_X) / ART_WIDTH * across,
                info.topTexCoord + top / height * down,
                info.topTexCoord + (top + END_HEIGHT) / height * down)
        end
        strip:SetShown(shown)
    end
end

local function layout(frame, tall)
    local content = frame and frame.PlayerFrameContent
    local main = content and content.PlayerFrameContentMain
    local health = main and main.HealthBarsContainer
    local bar = health and health.HealthBar
    local mask = health and health.HealthBarMask
    local name = frame and frame.name
    if not (bar and mask and name) then
        return
    end

    local background = backgrounds[health]
    if not tall and not background then
        return
    end
    if not background then
        background = health:CreateTexture(nil, "BACKGROUND", nil, -6)
        background:SetColorTexture(0.08, 0.07, 0.06, 1)
        background:SetAllPoints(health)
        background:AddMaskTexture(mask)
        backgrounds[health] = background
        background.ends = newEnds(frame, health)
    end
    background:SetShown(tall)
    drawEnds(background.ends, tall, frame.activeAlternatePowerBar ~= nil)

    -- The rest/combat flash spans the portrait and the old name strip. Keep the portrait
    -- flashing, with the strip behind the new background and the health numbers.
    if main.StatusTexture then
        main.StatusTexture:SetDrawLayer(tall and "BACKGROUND" or "OVERLAY", tall and -8 or 2)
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
        layout(stage.player, on)
    end,
}

-- In combat the frames can't be moved, but Blizzard may redraw its art (a vehicle, a loading
-- screen) with the short bar and its divider. Our own cover goes at once, and is back after combat.
local function uncover()
    local content = _G.PlayerFrame and _G.PlayerFrame.PlayerFrameContent
    local main = content and content.PlayerFrameContentMain
    local background = main and backgrounds[main.HealthBarsContainer]
    if background then
        background:Hide()
        drawEnds(background.ends, false)
    end
end

local pending
local function apply()
    pending = false
    local frame = _G.PlayerFrame
    layout(frame, module.enabled and frame and frame.state ~= "vehicle")
end

local function queue()
    if InCombatLockdown() then
        uncover()
    end
    if not pending then
        pending = true
        ns.AfterCombat(apply)
    end
end

function module:OnEnable()
    self:Hook("PlayerFrame_UpdateArt", queue)
    queue()
end

function module:OnDisable()
    queue()
end
