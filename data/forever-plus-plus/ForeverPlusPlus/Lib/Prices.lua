-- Auction prices for any module: Item Tooltips' Auction Prices scans the auction house and gives
-- its prices here while it's on, and other modules (Waylaid Crates, Professions' Crafting Costs,
-- Quick Post) read them without reaching into it. The house's cut, whether an item is worth
-- posting at the price seen, and which items in the bags are (Quick Post's list, and what Mail's
-- Bank Alt sends) are here too. With no source, there are no prices. With its Use Auctionator's
-- Prices option on and Auctionator loaded, the prices come from Auctionator instead, so every
-- module that reads them here switches together.
local _, ns = ...

local C_Item = C_Item
local floor, ceil, format, tonumber, type, pairs, ipairs = math.floor, math.ceil, string.format, tonumber, type,
    pairs, ipairs
local pcall, time, select, sort, huge, max = pcall, time, select, table.sort, math.huge, math.max

local Prices = {}
ns.Prices = Prices

-- Saved prices ------------------------------------------------------------------------------------
-- A saved price is one short string, "copper,minutes", with the minutes since EPOCH it was seen:
-- thousands of them are saved, and a table each took three times the room in the saved file.

local EPOCH = 1700000000 -- 2023-11-14, before any price was saved

---A price and the time it was seen as the string saved for it.
---@param copper number
---@param seenAt number time()
---@return string
function Prices.Pack(copper, seenAt)
    -- %.0f, since the game's %d overflows past 2^31 copper (214,748g) and listings go higher.
    return format("%.0f,%d", floor(copper + 0.5), floor((seenAt - EPOCH) / 60))
end

---The price and the time (to the minute) a saved string holds, or nil for none.
---@param saved string|nil
---@return number|nil copper
---@return number|nil seenAt
function Prices.Unpack(saved)
    if type(saved) ~= "string" then
        return nil
    end
    local copper, minutes = saved:match("^(%d+),(%-?%d+)$")
    if not copper then
        return nil
    end
    return tonumber(copper), EPOCH + tonumber(minutes) * 60
end

---Brings one auction house's saved prices to the packed form, for a migration: items saved as
---{ price, seenAt } tables (0.7.0 to 0.8.4), and `prices` saved before 0.7.0 with only the house's
---scan time, which become items seen at that scan.
---@param house table { scannedAt, items, prices }
function Prices.PackHouse(house)
    if type(house) ~= "table" then
        return
    end
    local items = type(house.items) == "table" and house.items or {}
    for itemID, item in pairs(items) do
        if type(item) == "table" and type(item.price) == "number" and type(item.seenAt) == "number" then
            items[itemID] = Prices.Pack(item.price, item.seenAt)
        elseif type(item) ~= "string" then
            items[itemID] = nil
        end
    end
    -- Without a scan time there's no age to give them, so they go rather than show as decades old.
    local scannedAt = house.scannedAt
    if type(house.prices) == "table" and type(scannedAt) == "number" and scannedAt > 0 then
        for itemID, copper in pairs(house.prices) do
            if items[itemID] == nil and type(copper) == "number" then
                items[itemID] = Prices.Pack(copper, scannedAt)
            end
        end
    end
    house.prices = nil
    house.items = items
    house.scannedAt = house.scannedAt or 0
end

local SHARED_FOR = 30 * 24 * 60 * 60 -- seconds another ruleset may still copy a shared house

-- Puts another house's prices into `house`, the newer of two for one item, leaving out any seen
-- after `untilTime` when it's given.
local function addPrices(house, from, untilTime)
    for itemID, saved in pairs(from.items) do
        local _, seenAt = Prices.Unpack(saved)
        local _, mine = Prices.Unpack(house.items[itemID])
        if seenAt and (not mine or seenAt > mine) and (not untilTime or seenAt <= untilTime) then
            house.items[itemID] = saved
        end
    end
end

local function isHouse(house)
    return type(house) == "table" and type(house.items) == "table"
end

---The auction house of a realm and faction in `houses` (`key`, "PvE-Alliance"), made on the first
---visit. Up to 1.10.0 a house was kept under GetRealmName()'s answer (`oldKey`), so its prices
---move here. Forever mostly answers "", which put every ruleset's prices of a faction in one
---house, "-Alliance", and nothing says whose each was: the first ruleset to look takes them all,
---the house marked with when (`shared`), and another that looks within a month starts with a copy
---of those seen up to then, as it had them before. A scan replaces what it finds listed.
---@param houses table<string, table>
---@param realm string? Characters.Realm()
---@param oldRealm string what GetRealmName gives, "" too
---@param faction string
---@param now number time()
---@return table house { scannedAt, items, shared }
function Prices.House(houses, realm, oldRealm, faction, now)
    local ending = "-" .. faction
    local key, oldKey = (realm or oldRealm) .. ending, oldRealm .. ending
    local house, old = houses[key], oldKey ~= key and houses[oldKey] or nil
    if not isHouse(house) then
        house = { scannedAt = 0, items = {} }
        for otherKey, other in pairs(houses) do
            if isHouse(other) and type(other.shared) == "number" and now - other.shared < SHARED_FOR
                and otherKey:sub(-#ending) == ending then
                addPrices(house, other, other.shared)
            end
        end
        houses[key] = house
    end
    if isHouse(old) then
        addPrices(house, old)
        house.scannedAt = max(house.scannedAt or 0, old.scannedAt or 0)
        house.shared = oldRealm == "" and now or house.shared
        houses[oldKey] = nil
    end
    return house
end

-- Auctionator ----------------------------------------------------------------------------------
-- Only its public API (Auctionator.API.v1), never its code or saved data. UNVERIFIED on Forever:
-- Auctionator hasn't been run alongside us there, so these calls follow its Retail documentation.
-- The API raises an error on bad input, so every call is wrapped.

local CALLER = "Forever++" -- the caller ID Auctionator's API asks for
local DAY = 86400

-- Auctionator's API, or nil when it isn't loaded. Looked up at each call, not at load, since it
-- can load after us (OptionalDeps should load it first).
local function auctionatorAPI()
    -- Our own stand-in for it (Stand In for Missing Addons' Auctionator) gives our prices back: not Auctionator.
    if ns.StandIns.Owns("Auctionator") then
        return nil
    end
    local auctionator = _G.Auctionator
    local api = type(auctionator) == "table" and type(auctionator.API) == "table" and auctionator.API.v1
    if type(api) == "table" and type(api.GetAuctionPriceByItemID) == "function" then
        return api
    end
end

---Whether Auctionator is loaded with the price API we use.
---@return boolean
function Prices.AuctionatorLoaded()
    return auctionatorAPI() ~= nil
end

-- Auctionator's price for one of an item and when it was seen. It gives the age in whole days
-- (0 for seen today), so seenAt is that many days ago, and an age read from it is only good to the
-- day: show it with Prices.AgeText. Nil when its version has no age call or doesn't know it.
local function auctionatorPrice(itemID)
    local api = auctionatorAPI()
    local ok, copper = pcall(api.GetAuctionPriceByItemID, CALLER, itemID)
    if not (ok and type(copper) == "number" and copper > 0) then
        return nil
    end
    local seenAt
    if type(api.GetAuctionAgeByItemID) == "function" then
        local found, days = pcall(api.GetAuctionAgeByItemID, CALLER, itemID)
        if found and type(days) == "number" then
            seenAt = time() - days * DAY
        end
    end
    return copper, seenAt
end

-- Sources -----------------------------------------------------------------------------------------

local source -- { price, itemByName, inline, auctionator, ageColor }, or nil
local listeners = {} -- functions told when the prices change

---Calls `fn()` whenever the prices change (see Prices.Changed). Called often while the auction
---house is browsed, so a listener that does real work should coalesce.
---@param fn function
function Prices.OnChanged(fn)
    listeners[#listeners + 1] = fn
end

---Tells the listeners the prices changed: new ones were seen, they were reset, or their source
---changed.
function Prices.Changed()
    for _, fn in ipairs(listeners) do
        ns.Call(fn)
    end
end

local scanListeners = {} -- functions told when a scan of the whole house finishes

---Calls `fn()` when a scan of the whole auction house has run to its end, while the browse
---results it read are still the client's (C_AuctionHouse.GetBrowseResults). Not for a scan that
---was stopped or got no answer.
---@param fn function
function Prices.OnScanned(fn)
    scanListeners[#scanListeners + 1] = fn
end

---Tells the listeners a scan of the whole house finished (from the source that ran it).
function Prices.Scanned()
    for _, fn in ipairs(scanListeners) do
        ns.Call(fn)
    end
end

---Sets where auction prices come from, or nil when there are none (Auction Prices is off).
---`price` gives copper and the time() it was seen; `auctionator` whether the player chose
---Auctionator's prices; `learn` keeps a price seen now (Prices.Learn).
---@param new table|nil { price = fun(itemID): number?, number?, itemByName = fun(name): number?, inline = fun(): boolean, auctionator = fun(): boolean, ageColor = fun(seconds: number): string|table, learn = fun(itemID: number, copper: number)? }
function Prices.SetSource(new)
    if source == new then
        return
    end
    source = new
    Prices.Changed()
end

---Whether auction prices are available.
---@return boolean
function Prices.Available()
    return source ~= nil
end

---Whether prices come from Auctionator: the player chose it and it's loaded. Otherwise they're
---the source's own (our scans).
---@return boolean
function Prices.UsingAuctionator()
    return source ~= nil and source.auctionator ~= nil and source.auctionator() and Prices.AuctionatorLoaded()
        or false
end

---The lowest auction buyout for one of an item, in copper, and the time() it was seen (nil when
---unknown), or nil for no price.
---@param itemID number
---@return number|nil copper
---@return number|nil seenAt
function Prices.Auction(itemID)
    if not source then
        return nil
    end
    if Prices.UsingAuctionator() then
        return auctionatorPrice(itemID)
    end
    return source.price(itemID)
end

---Keeps the lowest price for one of an item that a search for just that item found now (Quick
---Post's price check), as the item's auction price, the way a browse of the house keeps one.
---Nothing without a source, or one that keeps no prices of its own.
---@param itemID number
---@param copper number
function Prices.Learn(itemID, copper)
    if source and source.learn and type(copper) == "number" and copper > 0 then
        source.learn(itemID, copper)
        Prices.Changed()
    end
end

---The lowest price for one in the results of a search for one item: a commodity listing's
---`unitPrice`, or an item auction's `buyoutAmount`, which is for one (Blizzard's Sell tab reads it
---that way). An auction with no buyout is skipped. Nil when none has a price.
---@param results table[] CommoditySearchResultInfo or ItemSearchResultInfo
---@return number|nil copper
function Prices.LowestListing(results)
    local lowest
    for _, result in ipairs(results) do
        local price = type(result) == "table" and (result.unitPrice or result.buyoutAmount)
        if type(price) == "number" and price > 0 and (not lowest or price < lowest) then
            lowest = price
        end
    end
    return lowest
end

---What a vendor pays for one of an item, in copper: 0 for an item with no sell price, and nil
---while the game hasn't loaded the item yet (ask again after GET_ITEM_INFO_RECEIVED).
---@param item number|string an item ID or link
---@return number|nil copper
function Prices.Vendor(item)
    if not (item and C_Item and C_Item.GetItemInfo) then
        return nil
    end
    local price = select(11, C_Item.GetItemInfo(item))
    return type(price) == "number" and price or nil
end

-- Selling at auction ------------------------------------------------------------------------------

---The auction house's cut of a sale, as a share of the price. 5% is the faction houses' cut on
---Retail and Classic; that every house on Forever takes the same (a neutral one too) is unverified.
Prices.CUT = 0.05

---How old an auction price may be, in seconds, and still be one to post at: a day. Older, the
---market may have moved too far either way to post at it without looking.
Prices.POST_AGE = 86400

---What a sale for `copper` pays the seller once the auction house takes its cut.
---@param copper number
---@return number
function Prices.AfterCut(copper)
    return copper * (1 - Prices.CUT)
end

---The price to post one of an item at, or nil when it isn't worth posting: the lowest auction
---price seen, when it was seen no longer than `maxAge` (POST_AGE when not given) before `now` and
---pays more after the cut than a vendor does. Rounded up to whole silver when the auction house
---takes no copper, so it's never below the price seen. Nil too while the vendor price isn't known
---(the item isn't loaded).
---@param auction number|nil copper, the lowest buyout seen for one
---@param seenAt number|nil time() it was seen
---@param vendor number|nil what a vendor pays for one
---@param now number time()
---@param copperAllowed boolean whether a price may hold copper (C_AuctionHouse.SupportsCopperValues)
---@param maxAge number|nil seconds; math.huge for a price of any age
---@return number|nil copper
function Prices.PostPrice(auction, seenAt, vendor, now, copperAllowed, maxAge)
    if not (type(auction) == "number" and auction > 0 and type(seenAt) == "number"
        and type(vendor) == "number") then
        return nil
    end
    if now - seenAt > (maxAge or Prices.POST_AGE) then
        return nil
    end
    local price = floor(auction + 0.5)
    if not copperAllowed then
        price = ceil(price / 100) * 100
    end
    if Prices.AfterCut(price) <= vendor then
        return nil
    end
    return price
end

---Whether an auction's price may hold copper: the game's answer (C_AuctionHouse.SupportsCopperValues),
---or yes on a client that doesn't say.
---@return boolean
function Prices.CopperAllowed()
    local house = _G.C_AuctionHouse
    if house and house.SupportsCopperValues then
        return house.SupportsCopperValues() and true or false
    end
    return true
end

---What one of an item is worth posting at, from the price last seen (PostPrice), and when that was
---seen. A price too old to post at, but worth posting at as it was, is the third value instead.
---@param itemID number
---@param vendor number|nil what a vendor pays for one
---@param now number time()
---@param copperAllowed boolean
---@return number|nil price
---@return number|nil seenAt
---@return number|nil stale
function Prices.Worth(itemID, vendor, now, copperAllowed)
    local auction, seenAt = Prices.Auction(itemID)
    local price = Prices.PostPrice(auction, seenAt, vendor, now, copperAllowed)
    if price then
        return price, seenAt, nil
    end
    return nil, seenAt, Prices.PostPrice(auction, seenAt, vendor, now, copperAllowed, huge)
end

---What an auction of one of an item would pay after the cut, when a vendor pays at least as much, or
---nil when the item is better posted: PostPrice's rule the other way round, on the same price (in
---whole silver where the house takes no copper) and the same age limit. With `margin`, an auction
---may pay up to that many percent more than the vendor and the item still counts. Nil too without
---a price, a vendor who buys it, or the item's data. A price too old to go by, but better sold to
---a vendor as it was, is the second value instead.
---@param auction number|nil copper, the lowest buyout seen for one
---@param seenAt number|nil time() it was seen
---@param vendor number|nil what a vendor pays for one
---@param now number time()
---@param copperAllowed boolean
---@param margin? number percent
---@return number|nil copper
---@return number|nil stale
function Prices.VendorBeats(auction, seenAt, vendor, now, copperAllowed, margin)
    if not (type(auction) == "number" and auction > 0 and type(seenAt) == "number"
        and type(vendor) == "number" and vendor > 0) then
        return nil
    end
    local price = floor(auction + 0.5)
    if not copperAllowed then
        price = ceil(price / 100) * 100
    end
    local paid = Prices.AfterCut(price)
    if paid > vendor * (1 + (margin or 0) / 100) then
        return nil
    end
    if now - seenAt > Prices.POST_AGE then
        return nil, paid
    end
    return paid
end

-- Most worth first (the price for one times how many), then by name.
local function byWorth(a, b)
    local va, vb = a.price * a.count, b.price * b.count
    if va ~= vb then
        return va > vb
    end
    return a.name < b.name
end

---Every item in the bags (the reagent bag too) worth posting at the auction house: Quick Post's list
---and Mail's Bank Alt's, by the same rule. One entry an item, most worth first: `itemID`, `bag` and
---`slot` of its first stack, `stacks` (`{ bag, slot, count }` each), `count` in all, `link`, `icon`,
---`quality`, `name`, `vendor`, `price` (for one), `seenAt`, and `stale` when its price is too old
---to post at. A bound or locked stack is left out (another of the item may count), and so is an item
---in `options.hidden`, and a quest item unless `options.quest`. `options.price(itemID, vendor, now,
---copperAllowed)` gives the price in Prices.Worth's place, and `options.keep(entry, bag, slot,
---info, now)` may add to a new entry or return false to pass over that stack (one the game hasn't
---loaded). `options.skip(bag, slot, info)` is asked of every stack of an item that has a price, and
---true leaves that stack out. Returns the items with a price to post at, then those whose price is
---too old. Quick Sell's list is this too, with its own price and skip.
---@param options? { hidden: table?, quest: boolean?, price: function?, keep: function?, skip: function? }
---@return table[] list
---@return table[] stale
function Prices.BagItems(options)
    options = options or {}
    local byItem, list, stale = {}, {}, {}
    local hidden, worth, keep = options.hidden, options.price or Prices.Worth, options.keep
    local skip = options.skip
    local now, copperAllowed = time(), Prices.CopperAllowed()
    ns.Bags.Each(function(bag, slot, info)
        local itemID = info and info.itemID
        if not itemID or info.isBound or info.isLocked or byItem[itemID] == false then
            return
        end
        local count = info.stackCount or 1
        local entry = byItem[itemID]
        if entry then
            if skip and skip(bag, slot, info) then
                return
            end
            entry.count = entry.count + count
            entry.stacks[#entry.stacks + 1] = { bag = bag, slot = slot, count = count }
            return
        end
        local vendor = Prices.Vendor(itemID)
        local price, seenAt, old
        if not (hidden and hidden[itemID]) then
            price, seenAt, old = worth(itemID, vendor, now, copperAllowed)
        end
        if not (price or old) or (not options.quest and ns.Bags.IsQuestItem(bag, slot, itemID)) then
            byItem[itemID] = false
            return
        end
        if skip and skip(bag, slot, info) then
            return
        end
        entry = {
            itemID = itemID, bag = bag, slot = slot, stacks = { { bag = bag, slot = slot, count = count } },
            link = info.hyperlink, icon = info.iconFileID, quality = info.quality, count = count,
            price = price or old, seenAt = seenAt, stale = not price or nil, vendor = vendor,
            name = C_Item.GetItemNameByID(itemID) or info.hyperlink or "",
        }
        if keep and keep(entry, bag, slot, info, now) == false then
            return
        end
        byItem[itemID] = entry
        if price then
            list[#list + 1] = entry
        else
            stale[#stale + 1] = entry
        end
    end, true)
    sort(list, byWorth)
    sort(stale, byWorth)
    return list, stale
end

---The bags' gross buyout value at recent prices. Unlike BagItems, this counts even a sale
---that would pay less than a vendor. Check each stack separately, but look up each price once.
---Nil without a price source or the game's way to tell which stacks the house takes.
---@param hidden table|nil [itemID] = true for items left out, of the stack counts too
---@return number|nil copper nil when no stack has a recent price
---@return number|nil priced stacks included
---@return number|nil eligible sellable stacks, including those without a recent price
---@return number|nil oldest time() of the oldest price included
function Prices.BagValue(hidden)
    local house, locations = _G.C_AuctionHouse, _G.ItemLocation
    if not (source and house and house.IsSellItemValid and locations and locations.CreateFromBagAndSlot) then
        return nil
    end
    local prices = {}
    local total, priced, eligible, oldest = 0, 0, 0, nil
    ns.Bags.Each(function(bag, slot, info)
        local id = info and info.itemID
        if not id or info.isBound or info.isLocked or (hidden and hidden[id]) then
            return
        end
        local location = locations:CreateFromBagAndSlot(bag, slot)
        if not location:IsValid() or not house.IsSellItemValid(location, false) then
            return
        end
        eligible = eligible + 1
        if prices[id] == nil then
            local price, seenAt = Prices.Auction(id)
            local now = time()
            if type(price) == "number" and price > 0 and price < huge and type(seenAt) == "number"
                and seenAt <= now and now - seenAt <= Prices.POST_AGE then
                prices[id] = price
                if not oldest or seenAt < oldest then
                    oldest = seenAt
                end
            else
                prices[id] = false
            end
        end
        if prices[id] then
            total = total + prices[id] * (info.stackCount or 1)
            priced = priced + 1
        end
    end, true)
    return priced > 0 and total or nil, priced, eligible, oldest
end

---An item's ID from its name: from the client's item cache, or else among the items with an
---auction price. Nil when neither knows it.
---@param name string
---@return number|nil
function Prices.ItemByName(name)
    local id = C_Item and C_Item.GetItemInfoInstant and C_Item.GetItemInfoInstant(name)
    if id then
        return id
    end
    return source and source.itemByName(name) or nil
end

---Whether price lines go right after their label instead of at the tooltip's right edge, as
---the player set it for Item Tooltips.
---@return boolean
function Prices.Inline()
    return source and source.inline() or false
end

---How old a price `seconds` old is, as words: "12m ago", or "today" for one of Auctionator's,
---whose age is only known in whole days, so one seen this morning isn't "just now" tonight.
---@param seconds number
---@return string
function Prices.AgeText(seconds)
    return ns.Text.Ago(seconds, Prices.UsingAuctionator())
end

---The color for a price `seconds` old, as the player set Auction Prices' Scan Age Color: { r, g,
---b } from green through yellow to red with By Age, or a quantity color's name ("gray", "white",
---"gold") for ns.ItemTooltip.ColorText. Gray with no source.
---@param seconds number
---@return string|table
function Prices.AgeColor(seconds)
    return source and source.ageColor and source.ageColor(seconds) or "gray"
end
