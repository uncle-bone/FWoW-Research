-- Tooltips' Position and Size: the game's tooltips bigger or smaller, and at the mouse instead of in
-- their usual spot in the corner.
local _, ns = ...

local _G, setmetatable, ipairs = _G, setmetatable, ipairs
local find, format = string.find, string.format
local InCombatLockdown, GetCursorPosition, UIParent = InCombatLockdown, GetCursorPosition, UIParent

local L = ns.L

local module = ns.modules.Tooltips:NewPart({
    key = "position", name = L.TOOLTIPS_POSITION, description = L.TOOLTIPS_POSITION_DESC,
    section = L.TOOLTIPS_POSITION,
}, {
    scale = 100, -- percent
    anchorCursor = false, -- tooltips at the mouse instead of the bottom right
    cursorSide = "TOP", -- the side of the mouse they sit on; TOP with no offset is the game's ANCHOR_CURSOR
    cursorX = 0, -- px right of that spot
    cursorY = 0, -- px up from it
    cursorCombat = false, -- the usual spot (the corner) again while in combat
    cursorInstances = false, -- the usual spot in dungeons, raids, and battlegrounds
})

module:AddOptions({
    ns.Frames.ScaleOption("scale", { name = L.TOOLTIPS_SCALE, description = L.TOOLTIPS_SCALE_DESC,
        added = "1.8.0" }),
    { key = "anchorCursor", name = L.TOOLTIPS_ANCHOR_CURSOR, description = L.TOOLTIPS_ANCHOR_CURSOR_DESC },
    {
        key = "cursorSide", name = L.TOOLTIPS_CURSOR_SIDE, description = L.TOOLTIPS_CURSOR_SIDE_DESC,
        requires = "anchorCursor", added = "2.0.0",
        choices = {
            { "TOP", L.POSITION_TOP },
            { "BOTTOM", L.POSITION_BOTTOM },
            { "LEFT", L.POSITION_LEFT },
            { "RIGHT", L.POSITION_RIGHT },
            { "TOPLEFT", L.POSITION_TOPLEFT },
            { "TOPRIGHT", L.POSITION_TOPRIGHT },
            { "BOTTOMLEFT", L.POSITION_BOTTOMLEFT },
            { "BOTTOMRIGHT", L.POSITION_BOTTOMRIGHT },
        },
    },
    { key = "cursorX", name = L.TOOLTIPS_CURSOR_X, description = L.TOOLTIPS_CURSOR_X_DESC,
        requires = "anchorCursor", added = "2.0.0",
        min = -100, max = 100, step = 2, format = L.ICONMARK_PIXELS },
    { key = "cursorY", name = L.TOOLTIPS_CURSOR_Y, description = L.TOOLTIPS_CURSOR_Y_DESC,
        requires = "anchorCursor", added = "2.0.0",
        min = -100, max = 100, step = 2, format = L.ICONMARK_PIXELS },
    { key = "cursorCombat", name = L.TOOLTIPS_CURSOR_COMBAT, description = L.TOOLTIPS_CURSOR_COMBAT_DESC,
        requires = "anchorCursor", added = "2.0.0" },
    { key = "cursorInstances", name = L.TOOLTIPS_CURSOR_INSTANCES,
        description = L.TOOLTIPS_CURSOR_INSTANCES_DESC,
        requires = "anchorCursor", added = "2.0.0" },
})

-- Anchor to Cursor: after Blizzard places a tooltip at its default spot (bottom right), move it
-- to the mouse instead. Above the mouse with no offset is the game's own ANCHOR_CURSOR, as it always
-- was. Any other Side of Cursor or offset follows the mouse here, a tooltip with ANCHOR_NONE moved
-- on each of its OnUpdates, since ANCHOR_CURSOR takes no offsets and has no other side.

-- The tooltip's own point that sits at the mouse, by the side of the mouse it's on (`cursorSide`).
local CURSOR_POINTS = {
    TOP = "BOTTOM", BOTTOM = "TOP", LEFT = "RIGHT", RIGHT = "LEFT",
    TOPLEFT = "BOTTOMRIGHT", TOPRIGHT = "BOTTOMLEFT", BOTTOMLEFT = "TOPRIGHT", BOTTOMRIGHT = "TOPLEFT",
}
-- Room for the arrow, which hangs down and to the right of the spot the mouse points at, so a
-- tooltip on those sides doesn't sit under it.
local ARROW_RIGHT, ARROW_DOWN = 12, 20
local following = setmetatable({}, { __mode = "k" }) -- tooltip -> true while it follows the mouse
local followHooked = setmetatable({}, { __mode = "k" })

-- Whether the tooltip goes where the game's ANCHOR_CURSOR puts it: above the mouse, no offset.
local function gameCursorAnchor(db)
    return (CURSOR_POINTS[db.cursorSide] or "BOTTOM") == "BOTTOM" and db.cursorX == 0 and db.cursorY == 0
end

local function followCursor(tooltip)
    local db = module.db
    if not (following[tooltip] and db.anchorCursor) then
        return
    end
    local side = CURSOR_POINTS[db.cursorSide] and db.cursorSide or "TOP"
    local dx, dy = db.cursorX or 0, db.cursorY or 0
    if find(side, "RIGHT", 1, true) then
        dx = dx + ARROW_RIGHT
    end
    if find(side, "BOTTOM", 1, true) then
        dy = dy - ARROW_DOWN
    end
    -- The cursor is in screen pixels and the offsets in UIParent's units; SetPoint's offsets are in
    -- the tooltip's own, which Scale changes.
    local x, y = GetCursorPosition()
    local scale, ui = tooltip:GetEffectiveScale(), UIParent:GetEffectiveScale()
    tooltip:ClearAllPoints()
    tooltip:SetPoint(CURSOR_POINTS[side], UIParent, "BOTTOMLEFT", (x + dx * ui) / scale,
        (y + dy * ui) / scale)
end

-- Any SetOwner after ours (another anchor from Blizzard or an addon) ends the following, and so
-- does the tooltip hiding.
local function stopFollowing(tooltip)
    following[tooltip] = nil
end

-- Usual Spot in Combat and Usual Spot in Instances: Blizzard's spot is left as it is. Asked as each
-- tooltip is placed, so one already at the mouse when combat starts stays there until it next shows.
local function usualSpot(db)
    return (db.cursorCombat and InCombatLockdown()) or (db.cursorInstances and ns.Instances.Here() ~= nil)
end

local function onDefaultAnchor(tooltip, parent)
    local db = module.db
    -- Not with the controller interface on: there's no mouse, only wherever it was left.
    if not db.anchorCursor or ns.Gamepad.On() or usualSpot(db) then
        return
    end
    if gameCursorAnchor(db) then
        tooltip:SetOwner(parent, "ANCHOR_CURSOR")
        return
    end
    if not followHooked[tooltip] then
        followHooked[tooltip] = true
        module:Hook(tooltip, "SetOwner", stopFollowing)
        module:HookScript(tooltip, "OnHide", stopFollowing)
        module:HookScript(tooltip, "OnUpdate", followCursor)
    end
    tooltip:SetOwner(parent, "ANCHOR_NONE")
    following[tooltip] = true
    followCursor(tooltip)
end

-- Scale: the tooltips the game shows by themselves, each scaled alone since none is the child of
-- another: the main one, the one a clicked item link opens, the two that compare gear, and the
-- one the controller interface shows a buff in by itself (BuffFrameTooltip). A tooltip's scale is
-- nobody else's, so at 100% they're left alone until we've changed one.
local SCALED = { "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2",
    "BuffFrameTooltip" }
local scaled = false

local function applyScale()
    local scale = module.enabled and module.db.scale or 100
    if scale == 100 and not scaled then
        return
    end
    scaled = scale ~= 100
    for _, name in ipairs(SCALED) do
        local tooltip = _G[name]
        if tooltip and tooltip.SetScale then
            tooltip:SetScale(scale / 100)
        end
    end
end

function module:OnEnable()
    -- GameTooltip_SetDefaultAnchor is Blizzard's for every default-placed tooltip.
    self:Hook("GameTooltip_SetDefaultAnchor", onDefaultAnchor)
    applyScale()
end

function module:OnDisable()
    wipe(following)
    applyScale()
end

function module:OnOptionChanged(key)
    if key == "scale" then
        applyScale()
    end
end
