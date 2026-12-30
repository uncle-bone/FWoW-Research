-- Unit Frames' Taller Health Bar on the target and focus frames (TallHealthBar.lua has the part and
-- its options). Both are the player frame's mirror, made from one template.
--
-- Blizzard lays these bars out again on every new target, in combat too, when nothing of ours may
-- move them. Camelot's TargetFrameMixin:UpdateHealthBarVisuals sets the bars' container's height
-- and BOTTOMRIGHT, the bar's TOPLEFT, and the mask's size and TOPLEFT, and TargetFrameMixin's
-- CheckClassification the size of the frame art and of the aggro glow. So the tall layout is made
-- once, out of combat, from what none of that touches: a region held by its top and its bottom
-- keeps its height whatever size it's given, and the bar's own height is never set again. After
-- that a new target only shows and hides textures of ours, which works in combat.
local _, ns = ...

local ipairs, pairs, select, setmetatable = ipairs, pairs, select, setmetatable
local InCombatLockdown, UnitClassification = InCombatLockdown, UnitClassification

local internal = ns.modules.UnitFrames.internal
local Tall = internal.Tall

-- Blizzard's frames, each with its checkbox and its unit.
Tall.TARGETS = {
    { key = "tallTarget", frame = "TargetFrame", unit = "target" },
    { key = "tallFocus", frame = "FocusFrame", unit = "focus" },
}

-- Every number below is from build 1.60.1.71619: Camelot's TargetFrame.lua and Mainline's
-- TargetFrame.xml and TargetFrame.lua (Gethe's `forever` branch), and the pixels of the client's own
-- art, in the frame's units down and right from its top left corner.
--
-- The art is open from 26.5, under the top border, to 57.5, over the line above the mana bar. The
-- mask lets rows 9.5 to 22.5 of its 32 through, and the fill's art is solid from 3.5 to 16.5 of 20.
local OPEN_TOP, OPEN_BOTTOM = 26.5, 57.5
local MASK_FIRST, MASK_LAST, MASK_ROWS = 9.5, 22.5, 32
local FILL_LAST, FILL_ROWS = 16.5, 20
-- Where Blizzard puts these every time: the container's bottom (and its right), the mask's top over
-- the container's, and the bar's. They say where the container's top has to be for the mask, which
-- hangs from it, to open at OPEN_TOP.
local BOTTOM, RIGHT, MASK_OVER, BAR_OVER = 59, 147, 9, 3
local MASK_SCALE = (OPEN_BOTTOM - OPEN_TOP) / (MASK_LAST - MASK_FIRST)
local MASK_TOP = OPEN_TOP - MASK_FIRST * MASK_SCALE
local TOP = MASK_TOP + MASK_OVER
-- The fill's last solid row on OPEN_BOTTOM. Its first is then over OPEN_TOP, where the mask cuts it.
local BAR_HEIGHT = (OPEN_BOTTOM - TOP + BAR_OVER) * FILL_ROWS / FILL_LAST
-- The texts are centered in the container, half a unit under the middle of what shows. The tall
-- container reaches far over the opening, so they hang this much lower in it.
local TEXT_DROP = (OPEN_TOP + OPEN_BOTTOM) / 2 + 0.5 - (TOP + BOTTOM) / 2
local TEXTS = { "HealthBarText", "LeftText", "RightText", "DeadText", "UnconsciousText" }
-- How far up the reaction color goes, onto the top border, with the name on it.
local RAISE = 17.5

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

-- By container: our pieces of the art, by kind, and of the glow, the mask that hides Blizzard's
-- glow, whether the bar is tall, and whether the glow shows.
local drawn = setmetatable({}, { __mode = "k" })
local byGlow = setmetatable({}, { __mode = "k" }) -- the same, by Blizzard's glow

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
local function build(container)
    local normal = newPieces(container, ARTS.normal, "BACKGROUND", 2) -- Blizzard's frame art's layer
    if not normal then
        return nil
    end
    local ours = { tall = false, aggro = false, art = { normal = normal } }
    ours.art.rare = newPieces(container, ARTS.rare, "BACKGROUND", 2)
    ours.glow = newPieces(container, GLOW, "ARTWORK", 1) or {} -- the glow's, under the dragons
    local flash = container.Flash
    if flash then
        byGlow[flash] = ours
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

-- Hangs the bar's texts lower in the container, or puts them back, by their height and not their
-- place: Blizzard sets RightText's point again on every new target.
local function dropTexts(health, tall)
    for _, key in ipairs(TEXTS) do
        local text = health[key]
        if text then
            local size = tall and select(2, text:GetFont()) or 0
            text:SetJustifyV(tall and "BOTTOM" or "MIDDLE")
            text:SetHeight(tall and size + 2 * TEXT_DROP or 0) -- 0 is as high as its text
        end
    end
end

---Makes a target or focus frame's health bar tall, or puts Blizzard's layout back. Out of combat only.
---@param frame table? TargetFrame, FocusFrame, or the preview's sample target
---@param tall boolean?
---@param unit string? whose classification picks the art; nil for the sample
function Tall.LayoutTarget(frame, tall, unit)
    local container = frame and frame.TargetFrameContainer
    local content = frame and frame.TargetFrameContent
    local main = content and content.TargetFrameContentMain
    local health = main and main.HealthBarsContainer
    local bar, mask = health and health.HealthBar, health and health.HealthBarMask
    local strip, name = main and main.ReputationColor, main and main.Name
    local art = container and container.FrameTexture
    if not (bar and mask and strip and name and art) then
        return
    end
    tall = tall and true or false
    local ours = drawn[container] or (tall and build(container)) or nil
    if not ours or ours.tall == tall then
        return
    end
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
    mask:ClearAllPoints()
    mask:SetPoint("TOPLEFT", health, "TOPLEFT", -1, MASK_OVER)
    if tall then
        mask:SetPoint("BOTTOMLEFT", health, "BOTTOMLEFT", -1, BOTTOM - MASK_TOP - MASK_ROWS * MASK_SCALE)
    end
    bar:SetHeight(tall and BAR_HEIGHT or FILL_ROWS)
    dropTexts(health, tall)

    -- The reaction color moves over the border with the name on it, both as Camelot's OnLoad places
    -- them otherwise. The threat percentage hangs from it. The name leaves the right end for the
    -- leader icon and the dragons.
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

-- A new target, or the same one changed kind. In combat too.
local function onTarget(frame, classification)
    local ours = drawn[frame.TargetFrameContainer]
    if ours then
        showArt(ours, classification)
    end
end

-- The focus frame's two sizes have texts of two sizes.
local function onFocusSize(frame)
    local ours = drawn[frame.TargetFrameContainer]
    if ours and ours.tall and not InCombatLockdown() then
        dropTexts(frame.TargetFrameContent.TargetFrameContentMain.HealthBarsContainer, true)
    end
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

---Follows Blizzard's new targets and its aggro glows while the part is on.
---@param module table the part
function Tall.HookTargets(module)
    for _, target in ipairs(Tall.TARGETS) do
        local frame = _G[target.frame]
        local flash = frame and frame.TargetFrameContainer and frame.TargetFrameContainer.Flash
        module:Hook(frame, "UpdateHealthBarVisuals", onTarget)
        module:Hook(frame, "SetSmallSize", onFocusSize)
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
