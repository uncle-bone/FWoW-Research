-- Which items Vendors' Quick Sell lists: those a vendor pays at least as much for as an auction
-- would after the cut (Prices.VendorBeats), less what the player likely wants to keep. No frames,
-- so the offline tests cover it (tests/spec/quicksell.lua).
--
-- Left out: what Prices.BagItems leaves out (bound and locked stacks, quest items), gray items (the
-- game's own Sell All Junk button and Auto Sell Junk have those), what Polestar's guide needs, gear
-- in an equipment set, gear better than what's worn, class reagents, a tracked recipe's reagents,
-- profession tools, ammo, bags, recipes, keys, the best food, drink, and potions carried, and
-- anything that can still be handed back for a refund. A material that isn't listed there can go:
-- the auction house sells it for about what the vendor paid.
local _, ns = ...

local ipairs, select, sort = ipairs, select, table.sort
local UnitLevel = UnitLevel
local C_Container, C_Item = C_Container, C_Item

local internal = ns.modules.Vendors.internal
local Prices, Bags, Equipment = ns.Prices, ns.Bags, ns.Equipment

-- Enum.ItemClass: Container, Projectile, Recipe, Quiver, and Key.
local PROJECTILE = 6
local KEPT_CLASSES = { [1] = true, [9] = true, [11] = true, [13] = true }
local ANY_LEVEL = 100 -- levels ahead: gear the character can wear one day, however far off

local POTION, FOOD = { potion = true }, { food = true, conjured = true }

-- The items this character uses, as a set: its spells' reagents, its tracked recipes' reagents, and
-- the best potion, food, and drink it carries.
local function wantedItems()
    local wanted = {}
    for _, reagent in ipairs(ns.Reagents.Needed()) do
        wanted[reagent.itemID] = true
    end
    for _, slot in ipairs(ns.Professions.TrackedReagents()) do
        for _, itemID in ipairs(slot.itemIDs) do
            wanted[itemID] = true
        end
    end
    local carried, level = ns.Consumables.InBags(), UnitLevel("player")
    level = ns.IsNumber(level) and level or 0
    for _, kinds in ipairs({ POTION, FOOD }) do
        for _, stat in ipairs({ "health", "mana" }) do
            local best = ns.Consumables.Best(carried, stat, kinds, level)
            if best then
                wanted[best.id] = true
            end
        end
    end
    return wanted
end

-- Whether a piece of gear has a random suffix ("of the Bear"). Its name says so: the price seen is
-- the lowest of every suffix's, so it says nothing of this one. Nil while the item isn't loaded.
local function hasSuffix(itemID, link)
    local base, name = C_Item.GetItemNameByID(itemID), link:match("%[(.-)%]")
    if not (ns.IsText(base, true) and name) then
        return nil
    end
    return name ~= base
end

-- Whether gear is one to keep: the character can wear it, now or at a later level, and it's of a
-- higher item level than what's worn in a slot it goes in, or that slot is empty.
local function isBetterGear(link, equipLoc)
    local slots = Equipment.Slots(equipLoc)
    local level = slots and Equipment.ItemLevel(link)
    if level == nil and slots then
        return true -- not loaded yet: GET_ITEM_INFO_RECEIVED draws the list again
    end
    if not (slots and level) or not Equipment.CanUse(link, select(5, C_Item.GetItemInfo(link)), ANY_LEVEL) then
        return false
    end
    for _, slot in ipairs(slots) do
        local worn = Equipment.Worn(slot)
        local wornLevel = worn and Equipment.ItemLevel(worn)
        if not wornLevel or level > wornLevel then
            return true
        end
    end
    return false
end

-- Whether a vendor would still take it back for all it cost: Blizzard's own check, which asks before
-- a right click sells one of these (ContainerFrame.lua, build 1.60.1.71619). A sale of ours wouldn't.
local function isRefundable(bag, slot)
    local info = C_Container.GetContainerItemPurchaseInfo and C_Container.GetContainerItemPurchaseInfo(bag, slot, false)
    return info and info.refundSeconds and (info.money > 0 or info.itemCount > 0 or info.currencyCount > 0)
        or false
end

---Whether a stack stays off the list whatever its price.
---@param bag number
---@param slot number
---@param info table C_Container.GetContainerItemInfo's table for the slot
---@param wanted table [itemID] = true, the items the character uses
---@return boolean
function internal.KeepStack(bag, slot, info, wanted)
    local itemID, link = info.itemID, info.hyperlink
    if not link or info.hasNoValue or info.quality == 0 or wanted[itemID] then
        return true
    end
    local _, _, _, equipLoc, _, classID, subclassID = C_Item.GetItemInfoInstant(itemID)
    if not classID or KEPT_CLASSES[classID] or ns.Professions.IsTool(itemID, classID, subclassID)
        or classID == PROJECTILE and ns.Ammo.UsesAmmo() then
        return true
    end
    if (classID == Equipment.WEAPON or classID == Equipment.ARMOR)
        and (hasSuffix(itemID, link) ~= false or isBetterGear(link, equipLoc)) then
        return true
    end
    return Bags.PolestarNeeds(itemID) or Equipment.InSet(bag, slot, link) or isRefundable(bag, slot)
end

-- Most money first, then by name.
local function byMoney(a, b)
    local va, vb = a.vendor * a.count, b.vendor * b.count
    if va ~= vb then
        return va > vb
    end
    return a.name < b.name
end

---The items in the bags to sell to a vendor, most money first: Prices.BagItems' entries, `price`
---what an auction of one would pay after the cut. Then how many more would be listed if their
---auction price weren't over a day old.
---@param hidden table [itemID] = true, the items the player keeps off the list
---@param margin number percent an auction may pay more
---@return table[] list
---@return number stale
function internal.ToSell(hidden, margin)
    local wanted
    local list, stale = Prices.BagItems({
        hidden = hidden,
        price = function(itemID, vendor, now, copperAllowed)
            local auction, seenAt = Prices.Auction(itemID)
            local paid, old = Prices.VendorBeats(auction, seenAt, vendor, now, copperAllowed, margin)
            return paid, seenAt, old
        end,
        skip = function(bag, slot, info)
            wanted = wanted or wantedItems()
            return internal.KeepStack(bag, slot, info, wanted)
        end,
    })
    sort(list, byMoney)
    return list, #stale
end

---What one press of Sell All sells: the listed stacks in the list's order, no more than the buyback
---list holds, so all of it can be bought back.
---@param list table[] internal.ToSell's
---@return table[] plan { itemID, name, stack } each
---@return number total what the vendor pays for them, in copper
---@return number left stacks on the list beyond those
function internal.PlanSellAll(list)
    local plan, total, left = {}, 0, 0
    for _, entry in ipairs(list) do
        for _, stack in ipairs(entry.stacks) do
            if #plan < internal.BUYBACK_SLOTS then
                plan[#plan + 1] = { itemID = entry.itemID, name = entry.name, stack = stack }
                total = total + entry.vendor * stack.count
            else
                left = left + 1
            end
        end
    end
    return plan, total, left
end

---Whether a stack can be sold as it was listed: the slot still holds that item, as many of it, not
---bound or locked, and it still isn't one to keep.
---@param stack table { bag, slot, count }
---@param itemID number
---@return boolean
function internal.StillThere(stack, itemID)
    local info = C_Container.GetContainerItemInfo(stack.bag, stack.slot)
    return info ~= nil and info.itemID == itemID and (info.stackCount or 1) == stack.count
        and not info.isBound and not info.isLocked
        and not Bags.IsQuestItem(stack.bag, stack.slot, itemID) and not Bags.PolestarNeeds(itemID)
        and not Equipment.InSet(stack.bag, stack.slot, info.hyperlink)
end
