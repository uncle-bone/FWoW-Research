-- Unit Frames' Taller Health Bar on the target and focus frames (TallHealthBar.lua has the part).
-- Both are the player frame's mirror, made from one template.
--
-- Blizzard lays these bars out again on every new target, in combat too, when nothing of ours may
-- move them. Camelot's TargetFrameMixin:UpdateHealthBarVisuals sets the bars' container's height
-- and BOTTOMRIGHT, the bar's TOPLEFT, and the mask's size and TOPLEFT, and TargetFrameMixin's
-- CheckClassification the size of the frame art and of the aggro glow. So the tall layout is made
-- once, out of combat, from what none of that touches: a region held by its top and its bottom
-- keeps its height whatever size it's given, the bar's own height is never set again, and a mask of
-- ours stands in for Blizzard's. After that a new target only changes textures and text of ours and
-- Blizzard's, which aren't protected, so it works in combat.
local _, ns = ...

local ipairs, pairs, select, setmetatable = ipairs, pairs, select, setmetatable
local UnitClassification = UnitClassification

local internal = ns.modules.UnitFrames.internal
local Tall = internal.Tall

-- Blizzard's frames, by their unit, which is their key in the module's frames too.
Tall.TARGETS = { target = "TargetFrame", focus = "FocusFrame" }

-- Every number below is from build 1.60.1.71619: Camelot's TargetFrame.lua and Mainline's
-- TargetFrame.xml and TargetFrame.lua (Gethe's `forever` branch), and the pixels of the client's own
-- art, in the frame's units down and right from its top left corner.
--
-- The art is open from 26.5, under the top border, to 57.5, over the line above the mana bar. The
-- mask lets 13 rows of its 32 through from 9.5 down, and the fill's art is solid for the same 13 of
-- its 20 from 3.5 down, with its shading on the first and the last of them. Both are stretched
-- until those rows are the opening, as TallHealthBar.lua's are, so the two frames' bars look alike.
local OPEN_TOP, OPEN_BOTTOM = 26.5, 57.5
local SCALE = (OPEN_BOTTOM - OPEN_TOP) / 13
local MASK, MASK_FIRST, MASK_WIDTH, MASK_ROWS = "UI-HUD-UnitFrame-Target-PortraitOn-Bar-Health-Mask", 9.5, 128, 32
local FILL_FIRST, FILL_ROWS = 3.5, 20
-- Where Blizzard puts these every time: the container's bottom and its right, the bar's top over the
-- container's, and the mask's left. They say where the container's top has to be for the bar. Blizzard
-- hangs its mask from the container too, but higher than the bar, so it can't open in the right
-- place for both, and it's ours that cuts the bar while it's tall.
local BOTTOM, RIGHT, BAR_OVER, MASK_LEFT = 59, 147, 3, 20
local TOP = OPEN_TOP - FILL_FIRST * SCALE + BAR_OVER
-- The texts are centered in the container, half a unit under the middle of what shows. The tall
-- container reaches far over the opening, so they hang this much lower in it.
local TEXT_DROP = (OPEN_TOP + OPEN_BOTTOM) / 2 + 0.5 - (TOP + BOTTOM) / 2
local TEXTS = { "HealthBarText", "LeftText", "RightText", "DeadText", "UnconsciousText" }
-- How far up the name goes, over the top border. The strip behind it, with the color of the target's
-- reaction, goes along but is hidden: out of the frame it's a block of its own beside the portrait.
local RAISE = 17.5

-- What Blizzard's mask cuts, from the container: TargetFrame.xml's list, and the two its OnLoad adds.
local MASKED = {
    { "HealthBar", "HealthBarTexture" },
    { "TempMaxHealthLoss", "TempMaxHealthLossTexture" },
    { "HealthBar", "MyHealPredictionBar", "Fill" },
    { "HealthBar", "OtherHealPredictionBar", "Fill" },
    { "HealthBar", "TotalAbsorbBar", "Fill" },
    { "HealthBar", "TotalAbsorbBar", "TiledFillOverlay" },
    { "HealthBar", "OverAbsorbGlow" },
    { "HealthBar", "OverHealAbsorbGlow" },
    { "HealthBar", "HealAbsorbBar", "Fill" },
    { "HealthBar", "HealAbsorbBar", "LeftShadow" },
    { "HealthBar", "HealAbsorbBar", "RightShadow" },
}

-- The art without the divider over the health bar, in pieces as TallHealthBar.lua's are. A minus mob's
-- art is the same as any other's. A rare's is silver and flatter: it has no top border, so the
-- divider is drawn there, and its name strip runs on to the portrait's ring behind the divider's
-- end. The ring is cut out of it in four steps, a little left of its edge, and the health bar's
-- background fills the rest.
local NORMAL_X, NORMAL_Y, NORMAL_WIDTH, NORMAL_HEIGHT = 19, 16, 194, 68
local ARTS = {
    normal = {
        atlas = "UI-HUD-UnitFrame-Target-PortraitOn", x = NORMAL_X, y = NORMAL_Y,
        { 146.5, 16, 213 }, -- no bottom: down to the art's own
        { 19, 16, 146.5, 26.5 },
        { 19, 26.5, 24.5, 38 },
        { 143.5, 26.5, 146.5, 38 },
        { 19, 38, 24.5, 55.5, 47, 55.5 },
        { 143.5, 38, 146.5, 55.5, 47, 55.5 },
        { 24.5, 26.5, 143.5, 28.5, 44.5, 46.5 },
        { 24.5, 28.5, 143.5, 55.5, 46.5, 55.5 },
        { 19, 55.5, 146.5 },
    },
    rare = {
        atlas = "UI-HUD-UnitFrame-Target-Rare-PortraitOn", x = 20, y = 16.5,
        { 146.5, 42.5, 212 },
        { 155.5, 16.5, 212, 26.5 },
        { 20, 24, 146.5, 26.5, 39, 41.5 },
        { 146.5, 24, 155.5, 26.5, 39, 41.5, 100 },
        { 20, 26.5, 146.5, 57.5, 41.5, 57.5 },
        { 20, 57.5, 146.5 },
    },
}
local BACK_TOP, BACK_BOTTOM = 41.5, 57.5 -- the rare art's own health bar background
local BACK_SCALE = (BACK_BOTTOM - BACK_TOP) / (OPEN_BOTTOM - OPEN_TOP)
for i, left in ipairs({ 152, 149.5, 148, 147 }) do
    local top = OPEN_TOP + (i - 1) * 4
    local from = BACK_TOP + (top - OPEN_TOP) * BACK_SCALE
    local rare = ARTS.rare
    rare[#rare + 1] = { left, top, 212, top + 4 }
    rare[#rare + 1] = { 146.5, top, left, top + 4, from, from + 4 * BACK_SCALE, 100 }
end

-- The aggro glow also lights the old name strip and divider. Blizzard's is hidden, and the ring and
-- the top border are drawn again in pieces that follow it. The focus frame's needs that anyway:
-- Camelot anchors every one of these glows to TargetFrame's container.
local GLOW = {
    atlas = "UI-HUD-UnitFrame-Target-PortraitOn-InCombat", x = 19, y = 15.5,
    { 144.5, 15.5, 211 },
    { 19, 15.5, 144.5, 27.5 },
}
-- A minus mob's, from the same corner, only while the bar isn't tall: then its art is the others'.
local MINUS_GLOW = "UI-HUD-UnitFrame-Target-MinusMob-PortraitOn-InCombat"

-- By container: our pieces of the art, by kind, and of the glow, the bar's mask, the mask that hides
-- Blizzard's glow, whether the bar is tall, and whether the glow shows.
local drawn = setmetatable({}, { __mode = "k" })
local byGlow = setmetatable({}, { __mode = "k" }) -- the same, by Blizzard's glow
local byStrip = setmetatable({}, { __mode = "k" }) -- Blizzard's frame, by the strip behind its name

local function newPieces(container, art, layer, level)
    local info = Tall.AtlasInfo(art.atlas)
    if not info then
        return nil
    end
    local pieces = {}
    for i, place in ipairs(art) do
        pieces[i] = Tall.NewPiece(container, layer, level)
        Tall.Place(pieces[i], container, info, place, art.x, art.y)
    end
    return pieces
end

-- What we draw on a container, made the first time its bar is tall. Nil on a client without the art.
local function build(container, health)
    local normal = newPieces(container, ARTS.normal, "BACKGROUND", 2) -- Blizzard's frame art's layer
    if not normal then
        return nil
    end
    local ours = { tall = false, aggro = false, art = { normal = normal } }
    ours.art.rare = newPieces(container, ARTS.rare, "BACKGROUND", 2)
    ours.glow = newPieces(container, GLOW, "ARTWORK", 0) or {} -- under Low Health Glow's and the dragons
    ours.mask = health:CreateMaskTexture()
    ours.mask:SetAtlas(MASK)
    ours.mask:SetSize(MASK_WIDTH, MASK_ROWS * SCALE)
    ours.mask:SetPoint("TOPLEFT", container, "TOPLEFT", MASK_LEFT, MASK_FIRST * SCALE - OPEN_TOP)
    local flash = container.Flash
    if flash then
        byGlow[flash] = ours
        ours.aggro = ns.IsTrue(flash:IsShown())
        for _, piece in ipairs(ours.glow) do
            piece:SetVertexColor(flash:GetVertexColor())
        end
        -- Lets one corner of the glow through, where its art is empty. A mask stays through
        -- Blizzard's SetAtlas on every new target, where a cut or a size of ours wouldn't.
        ours.cover = container:CreateMaskTexture()
        ours.cover:SetTexture("Interface\\Buttons\\WHITE8X8", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        ours.cover:SetSize(1, 1)
        ours.cover:SetPoint("TOPLEFT", flash, "TOPLEFT")
    end
    drawn[container] = ours
    return ours
end

-- Shows the pieces for a kind of target, or none while the bar isn't tall. Safe in combat.
local function showArt(ours, classification)
    local rare = ns.IsReadable(classification) and (classification == "rare" or classification == "rareelite")
    local wanted = ours.tall and (rare and ours.art.rare and "rare" or "normal") or nil
    for kind, pieces in pairs(ours.art) do
        for _, piece in ipairs(pieces) do
            piece:SetShown(kind == wanted)
        end
    end
end

local function showGlow(ours)
    for _, piece in ipairs(ours.glow) do
        piece:SetShown(ours.tall and ours.aggro)
    end
end

-- Cuts everything on the health bar that `from` cuts with `to` instead.
local function swapMask(health, from, to)
    for _, path in ipairs(MASKED) do
        local texture = health
        for _, key in ipairs(path) do
            texture = texture and texture[key]
        end
        if not texture and path[2] == "HealthBarTexture" then
            texture = health.HealthBar:GetStatusBarTexture() -- the preview's
        end
        for i = 1, texture and texture:GetNumMaskTextures() or 0 do
            if texture:GetMaskTexture(i) == from then
                texture:RemoveMaskTexture(from)
                texture:AddMaskTexture(to)
                break
            end
        end
    end
end

-- Hangs the bar's texts lower in the container, or puts them back, by their height and not their
-- place: Blizzard sets RightText's point again on every new target. A text's height isn't scaled with
-- its letters (Bar Text's Text Size), so the scale is in it.
local function dropTexts(health, tall)
    for _, key in ipairs(TEXTS) do
        local text = health[key]
        if text then
            local size = tall and select(2, text:GetFont()) * text:GetTextScale() or 0
            text:SetJustifyV(tall and "BOTTOM" or "MIDDLE")
            text:SetHeight(tall and size + 2 * TEXT_DROP or 0) -- 0 is as high as its text
        end
    end
end

-- Makes the bar tall, or puts Blizzard's layout back.
local function relayout(container, main, ours, tall, unit)
    local health, strip, name = main.HealthBarsContainer, main.ReputationColor, main.Name
    local art = container.FrameTexture
    ours.tall = tall
    internal.SetArt(container, "tall", tall)
    showArt(ours, unit and UnitClassification(unit))
    showGlow(ours)
    if ours.cover then
        if tall then
            container.Flash:AddMaskTexture(ours.cover)
        else
            container.Flash:RemoveMaskTexture(ours.cover)
        end
    end

    -- The container's bottom stays, since the mana bar hangs from it.
    health:ClearAllPoints()
    health:SetPoint("BOTTOMRIGHT", container, "LEFT", RIGHT, 50 - BOTTOM)
    if tall then
        health:SetPoint("TOPRIGHT", container, "TOPLEFT", RIGHT, -TOP)
    end
    health.HealthBar:SetHeight(tall and FILL_ROWS * SCALE or FILL_ROWS)
    if tall then
        swapMask(health, health.HealthBarMask, ours.mask)
    else
        swapMask(health, ours.mask, health.HealthBarMask)
    end
    dropTexts(health, tall)

    -- The name moves over the border with its strip, both as Camelot's OnLoad places them otherwise.
    -- The threat percentage hangs from the strip, which Class Colors' internal.PaintName hides. The name
    -- leaves the right end for the leader icon and the dragons.
    strip:SetPoint("TOPRIGHT", main, "TOPRIGHT", -82, (tall and RAISE or 0) - 26)
    name:SetWidth(tall and 96 or 117)
    name:SetPoint("TOPLEFT", strip, "TOPRIGHT", tall and -121 or -126, -4)

    -- Blizzard's own art doesn't show while the bar is tall, but the buffs and debuffs hang from it:
    -- with them on top, they go over the name.
    art:ClearAllPoints()
    if tall then
        art:SetPoint("TOPLEFT", container, "TOPLEFT", NORMAL_X, RAISE - NORMAL_Y)
        art:SetPoint("BOTTOMRIGHT", container, "TOPLEFT", NORMAL_X + NORMAL_WIDTH, -NORMAL_Y - NORMAL_HEIGHT)
    else
        art:SetPoint("CENTER")
    end
end

---Makes a target or focus frame's health bar tall, or puts Blizzard's layout back, with its name and
---the strip behind it. Out of combat only.
---@param frame table? TargetFrame, FocusFrame, or the preview's sample target
---@param tall boolean?
---@param unit string? whose classification picks the art; nil for the sample
function Tall.LayoutTarget(frame, tall, unit)
    local container = frame and frame.TargetFrameContainer
    local content = frame and frame.TargetFrameContent
    local main = content and content.TargetFrameContentMain
    local health = main and main.HealthBarsContainer
    if not (health and health.HealthBar and health.HealthBarMask and main.ReputationColor and main.Name
        and container and container.FrameTexture) then
        return
    end
    tall = tall and true or false
    local ours = drawn[container] or (tall and build(container, health)) or nil
    if not ours then
        return
    end
    if ours.tall ~= tall then
        relayout(container, main, ours, tall, unit)
    end
    internal.PaintName(frame)
end

---Whether a unit frame's health bar is tall now, over the strip behind its name.
---@param frame table a unit frame; one with no such strip never is
---@return boolean
function Tall.IsTall(frame)
    local container = frame.TargetFrameContainer
    local ours = container and drawn[container]
    return ours ~= nil and ours.tall
end

---The shape of a glow around a target or focus frame as it is now: Blizzard's own, or cut for the tall
---bar.
---@param frame table TargetFrame, FocusFrame, or the preview's sample target
---@param minus boolean whether the target is of the weakest kind, whose art is its own
---@return table? info the atlas's, or nil on a client without it
---@return table shape pieces for Tall.Place, with `x` and `y`, the art's own corner
function Tall.TargetGlow(frame, minus)
    if Tall.IsTall(frame) then
        return Tall.AtlasInfo(GLOW.atlas), GLOW
    end
    local info = Tall.AtlasInfo(minus and MINUS_GLOW or GLOW.atlas)
    return info, { x = GLOW.x, y = GLOW.y, { GLOW.x, GLOW.y, GLOW.x + (info and info.width or 0) } }
end

---Hangs a tall bar's texts in their place again, for Bar Text once it has changed their size.
---@param frame table any unit frame
function Tall.PlaceTexts(frame)
    if Tall.IsTall(frame) then
        dropTexts(frame.TargetFrameContent.TargetFrameContentMain.HealthBarsContainer, true)
    end
end

-- A new target, or the same one changed kind. In combat too.
local function onTarget(frame, classification)
    local ours = drawn[frame.TargetFrameContainer]
    if ours then
        showArt(ours, classification)
    end
end

-- Blizzard, or Class Colors, has given the strip a color: a new target, or its reaction changed.
local function onStripColor(strip)
    local frame = byStrip[strip]
    if frame then
        internal.PaintName(frame)
    end
end

-- The focus frame's two sizes have texts of two sizes.
local function onFocusSize(frame)
    Tall.PlaceTexts(frame)
end

local function followGlow(flash, aggro)
    local ours = byGlow[flash]
    if ours then
        ours.aggro = aggro
        showGlow(ours)
    end
end

local function onGlowShow(flash)
    followGlow(flash, true)
end

local function onGlowHide(flash)
    followGlow(flash, false)
end

-- Straight on, in case the color is secret.
local function onGlowColor(flash, ...)
    local ours = byGlow[flash]
    if ours then
        for _, piece in ipairs(ours.glow) do
            piece:SetVertexColor(...)
        end
    end
end

---Follows Blizzard's new targets, their colors, and its aggro glows while the part is on.
---@param module table the part
function Tall.HookTargets(module)
    for _, name in pairs(Tall.TARGETS) do
        local frame = _G[name]
        local flash = frame and frame.TargetFrameContainer and frame.TargetFrameContainer.Flash
        module:Hook(frame, "UpdateHealthBarVisuals", onTarget)
        module:Hook(frame, "SetSmallSize", onFocusSize)
        local content = frame and frame.TargetFrameContent
        local strip = content and content.TargetFrameContentMain and content.TargetFrameContentMain.ReputationColor
        if strip then
            byStrip[strip] = frame
            module:Hook(strip, "SetVertexColor", onStripColor)
        end
        module:Hook(flash, "Show", onGlowShow)
        module:Hook(flash, "Hide", onGlowHide)
        module:Hook(flash, "SetVertexColor", onGlowColor)
    end
end

---The part is turning off, so nothing follows the glows from here on.
function Tall.ForgetAggro()
    for _, ours in pairs(drawn) do
        ours.aggro = false
        showGlow(ours)
    end
end
