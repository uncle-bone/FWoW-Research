-- Item Popups' Auto Confirm Looting: says Okay to "Looting this item will bind it to you", so a bind
-- on pickup item goes to the bags at once.
--
-- LOOT_BIND_CONFIRM is an event of Mainline's that Forever registers too (Blizzard_Game's Camelot
-- EventRouting.lua calls RegisterMainlineEvents), and the popup's Okay calls the global
-- ConfirmLootSlot(slot). The game asks once for each such item, whether it was clicked, taken by the
-- game's auto loot, or taken by Fast Loot. A group loot roll asks with CONFIRM_LOOT_ROLL instead,
-- which is Auto Confirm Rolls' (RollBind.lua).
local _, ns = ...

local ConfirmLootSlot, pcall = ConfirmLootSlot, pcall

local L = ns.L

local module = ns.modules.ItemPopups:NewPart({
    key = "lootBind", name = L.AUTOCONFIRM_LOOTBIND, description = L.AUTOCONFIRM_LOOTBIND_DESC,
    section = L.AUTOCONFIRM_LOOTBIND,
}, {
    lootBind = false,
})
module.notice = ns.Gamepad.LimitedNotice() -- the popup can't be closed for the player then
module.added = "2.0.0"

local NOTE = "Auto Confirm Looting: ConfirmLootSlot"
local refused -- the game refused the call: the popup is left to the player until a reload

-- Blizzard_Game's Mainline HandleLootBindConfirm shows LOOT_BIND with the event's slot, and the
-- popup's Okay calls ConfirmLootSlot(slot) (Blizzard_StaticPopup_Game's GameDialogDefs.lua). It has
-- no OnCancel or OnHide, so closing it after does nothing to the loot.
-- **Unverified** in game: that the call works from an event, with no click behind it.
local function onLootBind(_, slot)
    if refused or not ns.IsNumber(slot) or ns.Gamepad.On() then
        return
    end
    ns.Errors.Note(NOTE)
    if pcall(ConfirmLootSlot, slot) and not refused then
        ns.ClosePopup("LOOT_BIND")
    end
end

local function onRefused(_, addon)
    if ns.Errors.Refused(addon, NOTE) then
        refused = true
    end
end

function module:IsAvailable()
    return ConfirmLootSlot ~= nil and ns.HasEvent("LOOT_BIND_CONFIRM")
end

function module:OnEnable()
    self:On("LOOT_BIND_CONFIRM", onLootBind)
    self:On("ADDON_ACTION_BLOCKED", onRefused)
    self:On("ADDON_ACTION_FORBIDDEN", onRefused)
end
