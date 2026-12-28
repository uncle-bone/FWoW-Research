-- Bags' Pick Locks on Right Click, for Rogues (an option of Auto Open Containers' up to 1.10.0): a
-- right click on a locked lockbox in the bags casts Pick Lock on it through a secure overlay
-- (Lib/BagClicks.lua, as Comprehend Scrolls), since a spell's item cursor can only be answered by a
-- hardware click. A box that needs more skill is still tried, so the game says why. Once it's
-- unlocked its overlay goes and a right click opens it, or Auto Open Containers does by itself.
local _, ns = ...

local C_Container, UnitClass = C_Container, UnitClass

local L = ns.L

local module = ns.modules.Bags:NewPart({
    key = "pickLocks", name = L.AUTOOPEN_PICK_LOCKS, description = L.AUTOOPEN_PICK_LOCKS_DESC,
}, {
    pickLocks = false,
})
module.added = "1.9.0"

local PICK_LOCK = ns.Data.Spell("PICK_LOCK")

-- Only a Rogue picks locks. The class, not whether the game says Pick Lock is known, as Comprehend
-- Scrolls does: a Rogue without it is told so by the game. On every other class the part stays in
-- Settings, with a notice, and does nothing.
local function rogue()
    local _, class = UnitClass("player")
    return class == "ROGUE"
end

module.notice = {
    {
        text = L.PICKLOCKS_CLASS,
        shown = function()
            return not rogue()
        end,
    },
    { text = L.NOTICE_OUT_OF_COMBAT, description = L.COMPREHENDSCROLLS_NOTICE_DESC },
    ns.Gamepad.LimitedNotice(), -- the right click on a box in the bags (Lib/BagClicks.lua)
}

function module:IsAvailable()
    return ns.BagClicks.IsAvailable()
end

-- A locked lockbox: it has loot and Blizzard's "Locked" line.
local function lockbox(_, bag, slot)
    local info = C_Container.GetContainerItemInfo(bag, slot)
    return info and ns.IsTrue(info.hasLoot) and ns.Bags.LockedBox(bag, slot)
end

local function pick(overlay, _, bag, slot)
    overlay:SetAttribute("type2", "spell")
    overlay:SetAttribute("spell", PICK_LOCK)
    overlay:SetAttribute("target-bag", bag)
    overlay:SetAttribute("target-slot", slot)
    return true
end

local overlays = ns.BagClicks.New(module, lockbox, pick)

-- A picked box loses its overlay once its lock is off.
local function onCast(_, _, _, spellID)
    if ns.IsNumber(spellID) and spellID == PICK_LOCK then
        overlays:Refresh()
    end
end

function module:OnEnable()
    if rogue() then
        self:OnUnit("UNIT_SPELLCAST_SUCCEEDED", { "player" }, onCast)
        overlays:Enable()
    end
end

function module:OnDisable()
    overlays:Disable()
end
