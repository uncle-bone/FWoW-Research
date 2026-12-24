-- Vendor tint decisions and lifetime. Stand in for the bag walk and collect its choices.
local T = ...
local eq = T.eq
local slots = {
    { itemID = 1, hasNoValue = true },
    { itemID = 2, hasNoValue = false, isLocked = true },
    { itemID = 3 }, { itemID = 4 }, { itemID = 5 }, { itemID = 6 },
}
local quests = {
    [3] = { isQuestItem = true },
    [4] = { isQuestItem = true, questID = 11, isActive = false },
    [5] = { questID = 22, isActive = true },
}
local events, hooks, marked = {}, {}, {}
local alpha = {}
local shown, needed, pending = false, 6, nil
local ns = T.Whole(function(env)
    env.C_AddOns = { IsAddOnLoaded = function(name) return name == "Polestar" end }
    env.Polestar = { API = { IsItemNeeded = function(id) return id == needed end } }
    env.C_Container = {
        GetContainerItemInfo = function(_, slot) return slots[slot] end,
        GetContainerItemQuestInfo = function(_, slot) return quests[slot] end,
    }
    env.C_Timer = { NewTimer = function(_, fn)
        pending = fn
        return { Cancel = function() pending = nil end }
    end }
end, function(file, addon, loaded)
    if not loaded and file:match("VendorTint.lua$") then
        addon.ItemButtons.Overlays = function()
            return {
                Set = function(_, slot, on)
                    marked[slot] = not not on
                    return on and { SetAlpha = function(_, value) alpha[slot] = value end } or nil
                end,
                HideAll = function() marked = {} end,
            }
        end
    end
end)
local buttons = ns.ItemButtons
local part = ns.modules.Vendors.partsByKey.vendorTint
eq(ns.modules.Vendors.defaults.vendorTint, false, "opt-in")
part.db = setmetatable({}, { __index = ns.modules.Vendors.defaults })
part.On = function(_, event, fn) events[event] = fn end
part.Off = function(_, event) events[event] = nil end
part.Hook = function(_, name, fn) hooks[name] = fn end
part.HookScript = function() end
buttons.MerchantShown = function() return shown end
buttons.HookBags = function(_, update) hooks.draw = update end
buttons.EachOpenBag = function(draw) draw() end
buttons.EachBagButton = function(_, visit)
    for slot = 1, 7 do visit(nil, slot, 0, slot) end
end
ns.OtherAddons.DEFAULTS.polestar = true
part.enabled = true
part:OnEnable()
hooks.draw()
eq(next(marked), nil, "no bag scan away from a vendor")
shown = true
events.MERCHANT_SHOW()
eq(marked[1], true, "no vendor value")
eq(alpha[1], 0.8, "as dark as Blizzard's own shade")
part.db.vendorTintStrength = 50
part:OnOptionChanged("vendorTintStrength")
eq(alpha[1], 0.5, "a new strength shows on open bags at once")
part.db.vendorTintStrength = nil
eq(marked[2], false, "temporary lock does not make a valuable item unsellable")
eq(marked[3], true, "quest item")
eq(marked[4], false, "quest starter")
eq(marked[5], true, "active quest")
eq(marked[6], true, "Polestar needs it")
eq(marked[7], false, "empty slot")
slots[1] = nil
hooks.draw()
eq(marked[1], false, "clear an emptied slot")
quests[3], needed = nil, nil
events.QUEST_LOG_UPDATE()
events.BAG_UPDATE_DELAYED()
pending()
eq(marked[3], false, "quest ended")
eq(marked[6], false, "Polestar no longer needs it")
needed = 6
ns.OtherAddons.DEFAULTS.polestar = false
events.QUEST_LOG_UPDATE()
pending()
eq(marked[6], false, "disabled integration ignores Polestar")
ns.OtherAddons.DEFAULTS.polestar = true
ns.OtherAddons.Changed("polestar")
pending()
eq(marked[6], true, "compatibility changed")
ns.OtherAddons.DEFAULTS.polestar = false
ns.OtherAddons.Changed("polestar")
pending()
eq(marked[6], false, "turning Polestar off clears its marks")
eq(marked[5], true, "native quest marks remain")
shown = false
hooks.MerchantFrame_UpdateBuybackInfo()
eq(next(marked), nil, "buyback clears the tint")
eq(events.QUEST_LOG_UPDATE, nil, "stop listening for quest changes")
shown = true
hooks.MerchantFrame_UpdateMerchantInfo()
eq(marked[5], true, "merchant tab again")
events.QUEST_LOG_UPDATE()
shown = false
events.MERCHANT_CLOSED()
if pending then pending() end
eq(next(marked), nil, "no stale marks after close")
eq(events.BAG_UPDATE_DELAYED, nil, "stop listening for bag changes")
shown = true
part:OnEnable()
eq(marked[5], true, "enabled while talking to a vendor")
part.enabled = false
part:OnDisable()
eq(next(marked), nil, "disable clears everything")
