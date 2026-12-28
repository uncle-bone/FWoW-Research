-- Tooltips' Hide Tooltips: tooltips, and the click hints on them, that get in the way, each its own option.
local _, ns = ...

local _G, type, select = _G, type, select
local Enum, GameTooltip, InCombatLockdown = Enum, GameTooltip, InCombatLockdown
local UnitChannelInfo, C_Spell = UnitChannelInfo, C_Spell

local L = ns.L
local leftLine = ns.Text.LeftLine

local internal = ns.modules.Tooltips.internal
local module = ns.modules.Tooltips:NewPart({
    key = "hide", name = L.TOOLTIPS_HIDE, description = L.TOOLTIPS_HIDE_DESC,
    section = L.TOOLTIPS_HIDE,
}, {
    hideInCombat = false, -- hide unit tooltips while in combat
    hideFishing = false, -- hide the bobber's tooltip while fishing
    hideClickHint = false, -- leave "<Right click for frame settings>" off unit frames' tooltips
    hideTabTooltip = false, -- hide the tooltip of a chat window's tab
})
module.presets = { developer = { options = { hideClickHint = true, hideTabTooltip = true, hideFishing = true } } }

module:AddOptions({
    { key = "hideInCombat", name = L.TOOLTIPS_HIDE_IN_COMBAT, description = L.TOOLTIPS_HIDE_IN_COMBAT_DESC },
    { key = "hideFishing", name = L.TOOLTIPS_HIDE_FISHING, description = L.TOOLTIPS_HIDE_FISHING_DESC,
        added = "1.6.0" },
    { key = "hideClickHint", name = L.TOOLTIPS_HIDE_CLICK_HINT, description = L.TOOLTIPS_HIDE_CLICK_HINT_DESC,
        added = "1.6.0" },
    { key = "hideTabTooltip", name = L.TOOLTIPS_HIDE_TAB_TOOLTIP,
        description = L.TOOLTIPS_HIDE_TAB_TOOLTIP_DESC, added = "1.8.0" },
})

-- Hide in Combat fades GameTooltip rather than hiding it: Hide would run Blizzard's OnHide from
-- our code, mid-processing and in combat, and taint the next tooltip. The next tooltip or its
-- hiding brings it back.
local faded = false

local function unfade()
    if faded then
        faded = false
        GameTooltip:SetAlpha(1)
    end
end

---Whether Hide in Combat takes this unit tooltip away, so no other part has anything to draw on it.
---The mouseover tooltip only; tooltips the player opens stay.
---@param tooltip table
---@return boolean
function internal.HiddenInCombat(tooltip)
    if not (module.enabled and module.db.hideInCombat and tooltip == GameTooltip) then
        return false
    end
    return InCombatLockdown() and true or false
end

local function onUnit(tooltip)
    if internal.HiddenInCombat(tooltip) then
        faded = true
        tooltip:SetAlpha(0)
    end
end

-- Hide Bobber Tooltip: while Fishing channels, the thing under the mouse is the bobber, and its
-- tooltip (worse at the cursor, with Anchor to Cursor) sits over it just when it's watched for the
-- splash. Any rank of Fishing counts, by the spell's name.
local FISHING = ns.Data.Spell("FISHING")

local function fishing()
    local spellID = select(8, UnitChannelInfo("player"))
    if not ns.IsNumber(spellID) then
        return false
    end
    local name = C_Spell.GetSpellName(spellID)
    return ns.IsText(name) and name == C_Spell.GetSpellName(FISHING)
end

-- Hide Right-Click Hint: a unit frame's tooltip (player, target, focus, party, raid) ends with a
-- blank line and "<Right click for frame settings>", added by UnitFrame_UpdateTooltip after the
-- unit's own lines, not as tooltip data, so no line pre call can leave them out (wow-ui-source,
-- forever branch, Blizzard_UnitFrame/Mainline/UnitFrame.lua). After it has run, the tooltip is
-- filled again with the unit alone, as that function fills it, which drops the two lines.
local function dropClickHint(frame)
    if not module.db.hideClickHint or type(frame) ~= "table" or not frame.unit then
        return
    end
    if GameTooltip:IsOwned(frame) and GameTooltip:SetUnit(frame.unit, frame.hideStatusOnTooltip) then
        GameTooltip:Show()
    end
end

-- A chat tab's tooltip is its name and a green "<Right click for tab settings>", both added by
-- the tab's OnEnter and not as tooltip data (FloatingChatFrame.xml, ChatTabTemplate). After it has
-- run, the tooltip is set again to its first line alone. A tab's name is never secret here: the
-- tab of a whisper window whose name is, shows no tooltip of ours to change.
local function dropTabHint(tab)
    if not GameTooltip:IsOwned(tab) then
        return
    end
    -- Hide Chat Tab Tooltips: the whole tooltip, which only repeats the tab's name. Faded, as
    -- Hide in Combat fades one; the next tooltip or its hiding brings it back.
    if module.db.hideTabTooltip then
        faded = true
        GameTooltip:SetAlpha(0)
        return
    end
    if not module.db.hideClickHint then
        return
    end
    local line = leftLine(GameTooltip, 1)
    local title = line and line:GetText()
    if ns.IsText(title, true) and GameTooltip:NumLines() > 1 then
        GameTooltip:SetText(title, 1, 1, 1)
        GameTooltip:Show()
    end
end

-- Every chat window's tab, and those of windows added later.
local function hookTab(frame)
    local name = frame.GetName and frame:GetName()
    local tab = name and _G[name .. "Tab"]
    if tab then
        module:HookScript(tab, "OnEnter", dropTabHint)
    end
end

-- A world object's tooltip: the bobber's, while fishing.
local function onObject(tooltip)
    if module.db.hideFishing and tooltip == GameTooltip and fishing() then
        faded = true
        tooltip:SetAlpha(0)
    end
end

function module:OnEnable()
    self:TooltipPostCall(Enum.TooltipDataType.Unit, onUnit)
    self:TooltipPostCall(Enum.TooltipDataType.Object, onObject)
    self:Hook("UnitFrame_UpdateTooltip", dropClickHint)
    ns.Chat.EachWindow(self, hookTab)
    self:HookScript(GameTooltip, "OnTooltipCleared", unfade)
    self:HookScript(GameTooltip, "OnHide", unfade)
end

function module:OnDisable()
    unfade()
end
