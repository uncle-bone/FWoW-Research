-- Vendors' Dim Items at Vendors: shade only Blizzard's bag icons on the merchant tab.
-- No change to the item's clicks, locks, quality border, or what Auto Sell Junk sells.
local _, ns = ...

local C_Container = C_Container
local L, ItemButtons, Bags = ns.L, ns.ItemButtons, ns.Bags

local module = ns.modules.Vendors:NewPart({
    key = "vendorTint", name = L.VENDORTINT_TITLE, description = L.VENDORTINT_DESC,
    section = L.VENDORTINT_TITLE, added = "2.0.0",
}, {
    vendorTint = false,
    vendorTintStrength = 80, -- Blizzard's own shade on a bag item its search or context leaves out
})

module:AddOptions({
    -- Stops short of 100, where the icon would be a black square.
    ns.Frames.OpacityOption("vendorTintStrength", { name = L.VENDORTINT_STRENGTH,
        description = L.VENDORTINT_STRENGTH_DESC, max = 95 }),
})

-- Solid black: how much of it shows is its alpha, set from the option as each icon is marked.
local SHADE = { 0, 0, 0, 1 }
local tints = ItemButtons.Overlays(function(icon)
    return ItemButtons.Tint(icon, SHADE, "BLEND")
end)

local active = false

-- The same no-value flag Blizzard checks for its junk coin, and the same quest border
-- (ContainerFrame.lua, UpdateJunkItem and UpdateQuestItem). A quest starter has a ! instead.
local function dim(bag, slot)
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if not info then
        return false
    end
    if ns.IsTrue(info.hasNoValue) then
        return true
    end
    local quest = C_Container.GetContainerItemQuestInfo and C_Container.GetContainerItemQuestInfo(bag, slot)
    if quest and ns.IsReadable(quest.questID) then
        if quest.questID and ns.IsTrue(quest.isActive) or not quest.questID and ns.IsTrue(quest.isQuestItem) then
            return true
        end
    end
    return ns.IsNumber(info.itemID) and Bags.PolestarNeeds(info.itemID)
end

local function mark(_, icon, bag, slot)
    local tint = tints:Set(icon, (bag >= 0 and bag <= Bags.LAST or bag == Bags.REAGENT) and dim(bag, slot))
    if tint then
        tint:SetAlpha(module.db.vendorTintStrength / 100)
    end
end

local function draw(frame)
    if active then
        ItemButtons.EachBagButton(frame, mark)
    end
end

-- A quest change can affect a stack even when the slot itself hasn't changed.
local refresh, cancel = ns.Frames.Coalesce(function()
    ItemButtons.EachOpenBag(draw)
end, nil, module)

ns.OtherAddons.OnChanged(function(key)
    if active and key == "polestar" then
        refresh()
    end
end)

local function start()
    if active or not ItemButtons.MerchantShown() then
        return
    end
    active = true
    module:On("QUEST_LOG_UPDATE", refresh)
    module:On("BAG_UPDATE_DELAYED", refresh)
    ItemButtons.EachOpenBag(draw)
end

local function stop()
    if not active then
        return
    end
    active = false
    module:Off("QUEST_LOG_UPDATE", refresh)
    module:Off("BAG_UPDATE_DELAYED", refresh)
    cancel()
    tints:HideAll()
end

function module:OnEnable()
    if not (C_Container and C_Container.GetContainerItemInfo) then
        return
    end
    ItemButtons.HookBags(self, draw)
    self:On("MERCHANT_SHOW", start)
    self:On("MERCHANT_CLOSED", stop)
    self:Hook("MerchantFrame_UpdateMerchantInfo", start)
    self:Hook("MerchantFrame_UpdateBuybackInfo", stop)
    self:HookScript(_G.MerchantFrame, "OnHide", stop)
    start()
end

function module:OnOptionChanged()
    if active then
        ItemButtons.EachOpenBag(draw)
    end
end

function module:OnDisable()
    stop()
end
