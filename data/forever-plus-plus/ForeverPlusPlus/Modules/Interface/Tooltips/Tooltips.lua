-- Tooltips, in parts: Unit Tooltips (colors and lines on players' and NPCs'), Health Bar, Quest
-- Objectives, Icons and Quality Border (items and spells), Position and Size, Hide Tooltips, and Damage
-- Estimates (off). Each is a file in this folder. Ideas from ManiaTip; none of its code.
--
-- Every change is made after Blizzard builds the tooltip (TooltipDataProcessor post calls), on
-- Blizzard's own lines, except those that leave a line out as it's built (line pre calls): Quest
-- Lines, and a player's class line (Level Line) and side line (Side Icon by Name). Unit data can be
-- secret, mostly in combat and instances: text we'd have to read is left alone then, and colors that
-- come back secret go straight to the setters.
local _, ns = ...

local setmetatable = setmetatable
local UnitExists, TOOLTIP_DEFAULT_COLOR = UnitExists, TOOLTIP_DEFAULT_COLOR

local L = ns.L
local readable = ns.IsReadable

local module = ns.NewModule("Tooltips", L.TOOLTIPS_DESC, {
    enabled = true,
})
module.title = L.TOOLTIPS_TITLE
module.group = "units"
-- Your own tooltip, or your target's, which the parts' hooks draw on as on any other
-- (Lib/PreviewTooltip.lua). What is GameTooltip's alone isn't on it: the health bar and its text, Scale.
module.preview = { stage = "unittooltip" }
module.internal = {} -- what the parts share
local internal = module.internal

-- Layout 55: Damage Estimates, a module of its own in 2.0.0's test builds, is a part here.
ns.Store.MovePart(55, { from = "DamageEstimates", to = "Tooltips", part = "damageEstimates",
    whole = true, fromDefault = false, keys = { damagePlace = "place", damageTicks = "ticks",
        damageColors = "schoolColors", damageLearn = "learn" } })

-- What the parts share --------------------------------------------------------------------------

---The unit the tooltip shows, or nil when it can't tell.
---@param tooltip table
---@return string? unit
function internal.Unit(tooltip)
    if not tooltip.GetUnit then
        return nil
    end
    local _, unit = tooltip:GetUnit()
    if not ns.IsText(unit) then
        return nil
    end
    local exists = UnitExists(unit)
    if readable(exists) and exists then
        return unit
    end
end

local colored = setmetatable({}, { __mode = "k" }) -- tooltip -> true while we colored its border
local clearHooked = setmetatable({}, { __mode = "k" }) -- tooltip -> true

local function resetBorder(tooltip)
    if colored[tooltip] then
        colored[tooltip] = nil
        if TOOLTIP_DEFAULT_COLOR then
            tooltip.NineSlice:SetBorderColor(TOOLTIP_DEFAULT_COLOR:GetRGB())
        else
            tooltip.NineSlice:SetBorderColor(1, 1, 1)
        end
    end
end

---Colors the tooltip's border until the next thing it shows. The color may be secret.
---@param tooltip table
function internal.SetBorder(tooltip, r, g, b)
    local slice = tooltip.NineSlice
    if not (slice and slice.SetBorderColor) or tooltip.IsEmbedded then
        return -- tooltips inside other tooltips use their parent's border
    end
    if not clearHooked[tooltip] then
        clearHooked[tooltip] = true
        tooltip:HookScript("OnTooltipCleared", resetBorder)
    end
    colored[tooltip] = true
    slice:SetBorderColor(r, g, b)
end
