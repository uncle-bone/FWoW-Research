-- Item Popups' Auto Confirm Equipping (an option of Auto Confirm's in 1.10.0): says Okay to
-- "Equipping this item will bind it to you", so the item goes on at once.
--
-- EQUIP_BIND_CONFIRM is an event of Mainline's that Forever registers too (Blizzard_Game's Camelot
-- EventRouting.lua calls RegisterMainlineEvents), and the popup's Okay calls the global
-- EquipPendingItem(slot).
local _, ns = ...

local EquipPendingItem, pcall = EquipPendingItem, pcall

local L = ns.L

local module = ns.modules.ItemPopups:NewPart({
    key = "equipBind", name = L.AUTOCONFIRM_EQUIPBIND, description = L.AUTOCONFIRM_EQUIPBIND_DESC,
    section = L.AUTOCONFIRM_EQUIPBIND,
}, {
    equipBind = false,
})
module.notice = ns.Gamepad.LimitedNotice() -- the popup can't be closed for the player then
module.added = "1.10.0"

-- Blizzard_Game's Mainline HandleEquipBindConfirm shows EQUIP_BIND with the event's slot, and the
-- popup's Okay calls EquipPendingItem(slot) (Blizzard_StaticPopup_Game's Mainline
-- GameDialogDefs.lua). Closing it after runs its OnHide, CancelPendingEquip(slot), as the Okay click
-- does, which leaves an item already put on alone.
-- **Unverified** in game: that the call works from an event, with no click behind it.
local function onEquipBind(_, slot)
    if ns.IsNumber(slot) and not ns.Gamepad.On() and pcall(EquipPendingItem, slot) then
        ns.ClosePopup("EQUIP_BIND")
    end
end

function module:IsAvailable()
    return EquipPendingItem ~= nil and ns.HasEvent("EQUIP_BIND_CONFIRM")
end

function module:OnEnable()
    self:On("EQUIP_BIND_CONFIRM", onEquipBind)
end
