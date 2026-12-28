-- Item Popups' Auto Confirm Rolls: says Okay to "Looting this item will bind it to you" after the
-- player rolls Need or Greed on a bind on pickup item. It never picks a roll: it answers only the
-- popup the game asks once a roll is made, and for the rolls its options name.
--
-- CONFIRM_LOOT_ROLL (rollID, rollType, confirmReason) is in Blizzard_Game's Shared
-- EventRouting.lua, which shows the CONFIRM_LOOT_ROLL popup; its Okay calls the global
-- ConfirmLootRoll(rollID, rollType) (Blizzard_StaticPopup_Game's GameDialogDefs.lua, Gethe's
-- wow-ui-source, `forever` branch, 1.60.1.71619). A Disenchant roll asks with an event of its own,
-- CONFIRM_DISENCHANT_ROLL, which is left to the player.
local _, ns = ...

local ConfirmLootRoll, pcall = ConfirmLootRoll, pcall

local L = ns.L

local module = ns.modules.ItemPopups:NewPart({
    key = "rollBind", name = L.AUTOCONFIRM_ROLLBIND, description = L.AUTOCONFIRM_ROLLBIND_DESC,
    section = L.AUTOCONFIRM_ROLLBIND,
}, {
    rollBind = false,
    rollNeed = true,
    rollGreed = true, -- and Transmog, whose button stands in Greed's place
})
module.notice = ns.Gamepad.LimitedNotice() -- the popup can't be closed for the player then
module.added = "2.0.0"

module:AddOptions({
    { key = "rollNeed", name = L.AUTOCONFIRM_ROLLNEED, description = L.AUTOCONFIRM_ROLLNEED_DESC },
    { key = "rollGreed", name = L.AUTOCONFIRM_ROLLGREED, description = L.AUTOCONFIRM_ROLLGREED_DESC },
})

-- The option that answers for each roll type, as Blizzard's roll buttons number them
-- (GroupLootFrame.xml): Need 1, Greed 2, Transmog 4.
local OPTION = { [1] = "rollNeed", [2] = "rollGreed", [4] = "rollGreed" }

local NOTE = "Auto Confirm Rolls: ConfirmLootRoll"
local refused -- the game refused the call: the popup is left to the player until a reload

-- The popup has no OnCancel or OnHide, so closing it after does nothing to the roll.
-- **Unverified** in game: that the call works from an event, with no click behind it.
local function onConfirmRoll(_, rollID, rollType)
    if refused or not ns.IsNumber(rollID) or not ns.IsNumber(rollType) or ns.Gamepad.On() then
        return
    end
    local option = OPTION[rollType]
    if not option or not module.db[option] then
        return
    end
    ns.Errors.Note(NOTE)
    if pcall(ConfirmLootRoll, rollID, rollType) and not refused then
        ns.ClosePopup("CONFIRM_LOOT_ROLL")
    end
end

local function onRefused(_, addon)
    if ns.Errors.Refused(addon, NOTE) then
        refused = true
    end
end

function module:IsAvailable()
    return ConfirmLootRoll ~= nil and ns.HasEvent("CONFIRM_LOOT_ROLL")
end

function module:OnEnable()
    self:On("CONFIRM_LOOT_ROLL", onConfirmRoll)
    self:On("ADDON_ACTION_BLOCKED", onRefused)
    self:On("ADDON_ACTION_FORBIDDEN", onRefused)
end
