-- Quick Sell's rules: which bag items a vendor pays at least as much for as an auction would, what
-- stays off the list whatever its price, and that a stack is read again before it's sold. The real
-- Lib/Prices.lua and Lib/Bags.lua, with the character's gear, spells, and sets stood in for.
local T = ...
local ns, eq, same = T.ns, T.eq, T.same

local NOW = 1000000
T.game.clock = NOW

-- Items: name, class, subclass, equip slot, vendor price, item level, and lowest auction price.
local items = {
    [1] = { "Linen Cloth", 7, 5, "", 100, 5, 100 },
    [2] = { "Copper Bar", 7, 7, "", 100, 5, 200 },
    [3] = { "Worn Belt", 4, 3, "INVTYPE_WAIST", 500, 10, 400 },
    [4] = { "Good Belt", 4, 3, "INVTYPE_WAIST", 500, 40, 400 },
    [5] = { "Quest Tooth", 12, 0, "", 500, 1, 10 },
    [6] = { "Guide Item", 7, 0, "", 500, 1, 10 },
    [7] = { "Gray Claw", 15, 0, "", 500, 1, 10 },
    [8] = { "Rune", 7, 0, "", 500, 1, 10 },
    [9] = { "Tracked Stone", 7, 0, "", 500, 1, 10 },
    [10] = { "Recipe", 9, 0, "", 500, 1, 10 },
    [11] = { "Bag", 1, 0, "INVTYPE_BAG", 500, 1, 10 },
    [12] = { "Arrow", 6, 2, "INVTYPE_AMMO", 500, 1, 10 },
    [13] = { "Best Potion", 0, 1, "", 500, 1, 10 },
    [14] = { "Unknown Price", 7, 0, "", 500, 1, nil },
    [15] = { "Old Price", 7, 0, "", 500, 1, 10 },
    [16] = { "No Value", 7, 0, "", 0, 1, 10 },
    [17] = { "Set Sword", 2, 7, "INVTYPE_WEAPON", 500, 10, 10 },
    [18] = { "Bought Token", 7, 0, "", 500, 1, 10 },
    [19] = { "Pick", 2, 14, "INVTYPE_WEAPON", 500, 1, 10 },
}
local links, quality, slots = {}, {}, {}
C_Item = {
    GetItemInfo = function(item)
        local id = type(item) == "number" and item or tonumber(item:match("item:(%d+)"))
        local i = items[id]
        return i[1], nil, 1, i[6], 0, nil, nil, 20, i[4], nil, i[5]
    end,
    GetItemInfoInstant = function(id)
        local i = items[id]
        return id, nil, nil, i[4], nil, i[2], i[3]
    end,
    GetItemNameByID = function(id) return items[id][1] end,
}
for id, item in pairs(items) do
    links[id] = ("|Hitem:%d|h[%s]|h"):format(id, item[1])
end
local function put(id, extra)
    local info = { itemID = id, stackCount = 1, hyperlink = links[id], quality = quality[id] or 1 }
    for key, value in pairs(extra or {}) do
        info[key] = value
    end
    slots[#slots + 1] = info
end
local refund = {}
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and #slots or 0 end,
    GetContainerItemInfo = function(_, slot) return slots[slot] end,
    GetContainerItemQuestInfo = function() return nil end,
    GetContainerItemPurchaseInfo = function(_, slot) return refund[slot] end,
}
UnitLevel = function() return 20 end

local set, usable, usesAmmo = {}, true, true
ns.modules = { Vendors = { internal = { BUYBACK_SLOTS = 12 } } }
T.load("Lib/Prices", ns)
T.load("Lib/Bags", ns)
ns.Bags.PolestarNeeds = function(id) return id == 6 end
ns.Equipment = {
    WEAPON = 2, ARMOR = 4,
    Slots = function(loc) return ({ INVTYPE_WAIST = { 6 }, INVTYPE_WEAPON = { 16, 17 } })[loc] end,
    Worn = function() return links[2]:gsub("item:2", "item:worn") end,
    ItemLevel = function(link) return link:find("worn") and 20 or select(4, C_Item.GetItemInfo(link)) end,
    CanUse = function() return usable end,
    InSet = function(_, slot) return set[slot] == true end,
}
ns.Reagents = { Needed = function() return { { itemID = 8 } } end }
ns.Professions = {
    TrackedReagents = function() return { { itemIDs = { 9 } } } end,
    IsTool = function(id) return id == 19 end,
}
ns.Ammo = { UsesAmmo = function() return usesAmmo end }
ns.Consumables = {
    InBags = function() return {} end,
    Best = function(_, stat, kinds) return stat == "health" and kinds.potion and { id = 13 } or nil end,
}
T.load("Modules/Items/Vendors/QuickSellRules", ns)
local internal, Prices = ns.modules.Vendors.internal, ns.Prices

Prices.SetSource({
    price = function(id)
        local copper = items[id][7]
        if copper then
            return copper, id == 15 and NOW - Prices.POST_AGE - 1 or NOW
        end
    end,
    itemByName = function() end, inline = function() return false end,
})

-- The rule ---------------------------------------------------------------------------------------
eq(Prices.VendorBeats(100, NOW, 95, NOW, true), 95, "rule: a vendor who pays as much counts")
eq(Prices.VendorBeats(100, NOW, 94, NOW, true), nil, "rule: an auction that pays more doesn't")
eq(Prices.VendorBeats(100, NOW, 94, NOW, true, 5), 95, "rule: unless it's within the margin")
eq(Prices.VendorBeats(10, NOW, 0, NOW, true), nil, "rule: never what a vendor won't buy")
eq(Prices.VendorBeats(nil, nil, 50, NOW, true), nil, "rule: never without an auction price")
eq(Prices.VendorBeats(10, nil, 50, NOW, true), nil, "rule: nor one of unknown age")
eq(Prices.VendorBeats(10, NOW, nil, NOW, true), nil, "rule: nor before the item loads")
local fresh, old = Prices.VendorBeats(100, NOW - Prices.POST_AGE - 1, 95, NOW, true)
same({ fresh == nil, old }, { true, 95 }, "rule: a price over a day old comes apart")
for _, silver in ipairs({ true, false }) do
    for auction = 1, 400, 7 do
        for vendor = 1, 400, 13 do
            local post = Prices.PostPrice(auction, NOW, vendor, NOW, silver)
            local sell = Prices.VendorBeats(auction, NOW, vendor, NOW, silver)
            if (post == nil) == (sell == nil) then
                error(("both or neither list %d against %d"):format(auction, vendor))
            end
        end
    end
end
eq(true, true, "rule: every priced item is Quick Post's or Quick Sell's, never both")

-- The list ---------------------------------------------------------------------------------------
quality[7] = 0
for id = 1, #items do
    put(id, id == 1 and { stackCount = 20 } or nil)
end
set[17], refund[18] = true, { refundSeconds = 60, money = 0, itemCount = 1, currencyCount = 0 }
local function listed(margin, hidden)
    local list, stale = internal.ToSell(hidden or {}, margin or 0)
    local ids = {}
    for i, entry in ipairs(list) do
        ids[i] = entry.itemID
    end
    return ids, stale, list
end
local ids, stale, list = listed()
same(ids, { 1, 3 }, "list: only what sells as well here and isn't one to keep, most money first")
eq(stale, 1, "list: and how many have a price too old")
same({ list[1].count, list[1].vendor, list[1].price }, { 20, 100, 95 }, "list: with both prices for one")
same((listed(0, { [1] = true })), { 3 }, "list: a hidden item stays off")
same((listed(100)), { 1, 3, 2 }, "list: the margin adds an auction's small gain")
usable, usesAmmo = false, false
same((listed()), { 1, 12, 4, 3 }, "list: gear the character can't wear, and ammo it can't fire")
usable, usesAmmo = true, true
set[17], refund[18] = nil, nil
same((listed()), { 1, 18, 17, 3 }, "list: out of the set, and past its refund")
set[17], refund[18] = true, { refundSeconds = 60, money = 0, itemCount = 0, currencyCount = 0 }
same((listed()), { 1, 18, 3 }, "list: a refund of nothing is none")
refund[18] = { refundSeconds = 60, money = 0, itemCount = 1, currencyCount = 0 }

slots[3].hyperlink = "|Hitem:3|h[Worn Belt of the Bear]|h"
same((listed()), { 1 }, "list: a suffix's own price isn't known")
slots[3].hyperlink = links[3]
slots[3].isBound = true
same((listed()), { 1 }, "list: a bound stack stays off")
slots[3].isBound = nil

-- One stack of an item in a set doesn't speak for another.
put(17)
same((listed()), { 1, 17, 3 }, "list: another of the item, out of the set")
eq(select(3, listed())[2].stacks[1].slot, #slots, "list: and only that stack is the one to sell")

-- Selling ----------------------------------------------------------------------------------------
local stack = { bag = 0, slot = 1, count = 20 }
eq(internal.StillThere(stack, 1), true, "sell: the stack listed")
eq(internal.StillThere(stack, 2), false, "sell: not another item in its slot")
slots[1].stackCount = 19
eq(internal.StillThere(stack, 1), false, "sell: not a stack of another size")
slots[1].stackCount, slots[1].isLocked = 20, true
eq(internal.StillThere(stack, 1), false, "sell: not a locked one")
slots[1].isLocked, set[1] = nil, true
eq(internal.StillThere(stack, 1), false, "sell: not one put in a set since")
set[1] = nil
eq(internal.StillThere({ bag = 0, slot = 99, count = 1 }, 1), false, "sell: not an empty slot")

-- Sell All ---------------------------------------------------------------------------------------
local function entry(id, vendor, ...)
    local stacks = {}
    for i, count in ipairs({ ... }) do
        stacks[i] = { bag = 0, slot = i, count = count }
    end
    return { itemID = id, name = "Item " .. id, vendor = vendor, stacks = stacks }
end
local plan, total, left = internal.PlanSellAll({ entry(1, 10, 20, 5), entry(2, 7, 1) })
same({ #plan, total, left }, { 3, 257, 0 }, "sell all: every stack, and what they bring")
same({ plan[2].itemID, plan[2].stack.count, plan[3].itemID }, { 1, 5, 2 }, "sell all: in the list's order")
plan, total, left = internal.PlanSellAll({ entry(1, 2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1), entry(2, 1, 1, 1, 1, 1, 1) })
same({ #plan, total, left }, { 12, 22, 3 }, "sell all: no more than can be bought back, and how many are left")
eq(#(internal.PlanSellAll({})), 0, "sell all: nothing from an empty list")
