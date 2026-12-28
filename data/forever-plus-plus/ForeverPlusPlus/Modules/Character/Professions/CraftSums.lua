-- Professions' craft sums: what one craft of a recipe costs and makes, and the column at the right
-- end of the recipe list's rows that shows it, for the two parts that use them. Crafting Costs shows
-- the totals and each row's profit, and Recipe List sorts by profit or cost and shows the number it
-- sorts by. Each works with the other off, so what both need is here and belongs to neither: it
-- runs while either is on, and does nothing until one of them asks (`Crafts.profits`,
-- `Crafts.sortedBy`).
--
-- Auction prices come through ns.Prices (Auction House's Auction Prices, or Auctionator through
-- it). A reagent a merchant sells costs the merchant's price when that's lower than the auction's;
-- those prices are learned at merchants while a part needs them. A crafted item with no auction
-- price is worth what a merchant pays for it.
local _, ns = ...

local ipairs, floor, wipe = ipairs, math.floor, wipe
local C_Item, C_TradeSkillUI, Enum = C_Item, C_TradeSkillUI, Enum
local HIGHLIGHT_FONT_COLOR = HIGHLIGHT_FONT_COLOR

local Professions = ns.Professions -- ours; Blizzard's global of the same name is _G.Professions

local professions = ns.modules.Professions
local internal = professions.internal

local Crafts = {}
internal.Crafts = Crafts

---Whether each row shows its profit, and whether only a recipe that makes one does. Crafting Costs
---gives its own.
---@param on? boolean whether the part draws, for a Settings preview; whether it's on when not given
---@return boolean profits
---@return boolean? gains
function Crafts.profits(on)
    return false, nil
end

---The number the list is sorted by, which the rows then show. Recipe List gives its own.
---@param on? boolean as for `profits`
---@return string? by "profit", "cost", or nil
function Crafts.sortedBy(on)
    return nil
end

local auctionPrice = ns.Prices.Auction

-- The recipe list's sums, kept by recipe ID while it scrolls and sorts, and forgotten whenever a
-- price they're made of may have changed.
local sumsOf = {} -- recipeID -> Crafts.Sums' table, or false for none

-- Merchants ----------------------------------------------------------------------------------------

-- Unlimited stock for money only. As in Auto Restock, try the link when the slot has no ID.
local function merchantOffer(index)
    local api = _G.C_MerchantFrame
    local info = api and api.GetItemInfo and api.GetItemInfo(index)
    if not info or info.numAvailable ~= -1 or info.hasExtendedCost or info.isPurchasable == false
        or not info.price or info.price <= 0 then
        return
    end
    local id = _G.GetMerchantItemID and _G.GetMerchantItemID(index)
    if not ns.IsNumber(id) or id <= 0 then
        local link = GetMerchantItemLink and GetMerchantItemLink(index)
        id = link and C_Item.GetItemInfoInstant(link)
    end
    if ns.IsNumber(id) and id > 0 then
        local count = info.stackCount
        return id, info.price / (count and count > 0 and count or 1)
    end
end

-- Sums ---------------------------------------------------------------------------------------------

-- What one of a reagent costs: the lower of its auction and merchant prices, or nil. Then when
-- the auction price was seen, when that's the one used.
local function reagentCost(itemID)
    local auction, seenAt = auctionPrice(itemID)
    local vendor = professions.db.vendor[itemID]
    if auction and (not vendor or auction < vendor) then
        return auction, seenAt
    end
    return vendor
end

local AUCTION_CUT = ns.Prices.CUT -- the auction house's cut of a sale

-- What one crafted item is worth where Sell At says it's sold: its auction price, or what a
-- merchant pays (and true). An item with no auction price is a merchant's whatever was picked.
-- Then when the auction price was seen, and what a merchant pays when the auction's is the one
-- used.
local function craftedValue(itemID)
    local sell = ns.Prices.Vendor(itemID)
    if not (sell and sell > 0) then
        sell = nil
    end
    local mode = professions.db.craftingSell
    if mode == "vendor" then
        return sell, true
    end
    local price, seenAt = auctionPrice(itemID)
    if price and not (mode == "best" and sell and sell >= price * (1 - AUCTION_CUT)) then
        return price, false, seenAt, sell
    end
    return sell, true
end

-- A reagent slot every craft uses (not an optional or finishing one): its item and how many, or
-- nil. Probe: reagentType and its enum are Mainline's; without them, whether it's required.
local function basicReagent(slot)
    local basic = Enum.CraftingReagentType and Enum.CraftingReagentType.Basic
    local isBasic
    if basic and slot.reagentType ~= nil then
        isBasic = slot.reagentType == basic
    else
        isBasic = slot.required
    end
    local reagent = slot.reagents and slot.reagents[1]
    if isBasic and reagent and reagent.itemID and (slot.quantityRequired or 0) > 0 then
        return reagent.itemID, slot.quantityRequired
    end
end

-- The reagents every craft uses: { itemID, count } each.
local function basicReagents(schematic)
    local list = {}
    for _, slot in ipairs(schematic.reagentSlotSchematics or {}) do
        local itemID, count = basicReagent(slot)
        if itemID then
            list[#list + 1] = { itemID, count }
        end
    end
    return list
end

local WHITE = HIGHLIGHT_FONT_COLOR
local GREEN, RED = GREEN_FONT_COLOR, RED_FONT_COLOR

-- Copper as coins, with a minus sign when it's negative.
local function coins(amount)
    amount = floor(amount + 0.5)
    if amount < 0 then
        return "-" .. ns.Money(-amount)
    end
    return ns.Money(amount)
end

-- Green for a profit, red for a loss, white for even: on the totals and the recipe list alike.
local function profitColor(profit)
    return profit > 0 and GREEN or profit < 0 and RED or WHITE
end

-- What one craft of a recipe costs and makes: the one sum the selected recipe's totals, the
-- recipe list's rows, and its order all use, so they can't disagree. Nil for a recipe with no reagents every craft
-- uses. Otherwise { cost (copper), missing (a reagent has no price), oldest (when the oldest auction
-- price used was seen), output (the itemID made; nil for an enchant, which has no value or profit),
-- low and high (how many it makes), value (of all it makes, or nil with no price), fromVendor,
-- vendor (what a merchant pays for all it makes, beside an auction value), profit (after the
-- auction house's cut; nil without a value or a reagent's price), loading (the output's item data
-- hasn't come yet, so a merchant's price for it can't be read) }.
local function craftSums(recipeID)
    local schematic = recipeID and C_TradeSkillUI and C_TradeSkillUI.GetRecipeSchematic
        and C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
    local reagents = schematic and basicReagents(schematic)
    if not (reagents and #reagents > 0) then
        return nil
    end
    local cost, missing, oldest = 0, false, nil
    for _, reagent in ipairs(reagents) do
        local unit, seenAt = reagentCost(reagent[1])
        if unit then
            cost = cost + unit * reagent[2]
        else
            missing = true
        end
        if seenAt and (not oldest or seenAt < oldest) then
            oldest = seenAt
        end
    end
    local sums = { cost = cost, missing = missing }
    local output = schematic.outputItemID
    if output then
        sums.output = output
        local low, high = schematic.quantityMin or 1, schematic.quantityMax or 1
        sums.low, sums.high = low, high
        local unit, fromVendor, seenAt, sell = craftedValue(output)
        if seenAt and (not oldest or seenAt < oldest) then
            oldest = seenAt
        end
        if unit then
            local count = (low + high) / 2 -- some recipes make a random number: count the middle
            local value = unit * count
            sums.value, sums.fromVendor = value, fromVendor
            sums.vendor = sell and sell * count -- beside an auction value, to compare
            if not missing then
                -- Selling at auction loses the house's cut; a merchant pays in full.
                sums.profit = (fromVendor and value or value * (1 - AUCTION_CUT)) - cost
            end
        elseif C_Item.IsItemDataCachedByID and not C_Item.IsItemDataCachedByID(output) then
            sums.loading = true -- probe: IsItemDataCachedByID is Mainline's
        end
    end
    sums.oldest = oldest
    return sums
end

Crafts.Coins, Crafts.ProfitColor, Crafts.Sums = coins, profitColor, craftSums

-- The rows' column -------------------------------------------------------------------------------
-- Each recipe's Estimated Profit, from the same sum as the totals, at the right end of its row,
-- in the totals' colors. Nothing on a category header, an enchant, or a recipe missing a price, or
-- with Only Profits, one that would lose money.
-- It has a column of its own (Professions.NewRowColumn), left of Appearance Icons' mark and Skill-
-- Ups Left's number while those are in use and further right while they aren't; a long name is cut
-- short before it, and a row too narrow for both shows no profit. Rows are built again as the list
-- scrolls, so the sums are kept by recipe. While Recipe List sorts by profit the column shows the
-- profit even with Profit in Recipe List off, and while it sorts by cost it shows each recipe's
-- Total Cost in white instead, so the order can be read off the rows.

local profitColumn = Professions.NewRowColumn(30, 0, 4) -- as wide as each row's text

local rowTexts = ns.ItemButtons.Overlays(function(row)
    local text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetJustifyH("RIGHT")
    return internal.StyleText(text)
end)

local waiting = {} -- itemIDs made by a recipe whose item data is loading: { [itemID] = true }

-- What the rows show: "profit", "cost", or nil for nothing; then whether a loss is left out. The
-- arguments are whether each part draws, for a Settings preview.
local function column(costs, list)
    local profits, gains = Crafts.profits(costs)
    return Crafts.sortedBy(list) or (profits and "profit") or nil, profits and gains
end

-- A recipe's sums, or nil. Not kept while the item it makes is still loading, since its merchant
-- price may come with it.
local function rowSums(recipeID)
    local sums = sumsOf[recipeID]
    if sums == nil then
        sums = craftSums(recipeID) or false
        if sums and sums.loading then
            waiting[sums.output] = true
            return sums
        end
        sumsOf[recipeID] = sums
    end
    return sums or nil
end

local function profitOf(recipeID)
    local sums = rowSums(recipeID)
    return sums and sums.profit
end

-- What a craft costs, or nil while a reagent has no price.
local function costOf(recipeID)
    local sums = rowSums(recipeID)
    return sums and not sums.missing and sums.cost or nil
end

---The value a row shows and the list sorts by ("profit" or "cost"), for a recipe at the rank its row
---stands for. Not for a recipe the player doesn't know (Unlearned Recipes' rows): it can't be made
---yet. `costs` and `profits` give a recipe's, by its ID, for a preview's made-up ones.
function Crafts.Value(info, by, costs, profits)
    if not (info and info.learned and info.recipeID) then
        return nil
    end
    if by == "cost" then
        return (costs or costOf)(info.recipeID)
    end
    return (profits or profitOf)(info.recipeID)
end

-- Draws `value` (nil for none) in the row's column, as `by` says ("profit" or "cost"; nil while the
-- column isn't in use). With `gains`, a profit that isn't one is left out; a cost always shows.
-- `sample` is a Settings preview's row, whose column is its own.
local function drawValue(row, value, by, gains, sample)
    profitColumn:Use(by ~= nil, sample and row or nil)
    local text = rowTexts:Set(row, value and (by == "cost" or value > 0 or not gains))
    if text then
        local color = by == "cost" and WHITE or profitColor(value)
        text:SetText(color:WrapTextInColorCode(ns.MoneyShort(value)))
    end
    profitColumn:Place(row, text, text and text:GetStringWidth())
end

local function drawRow(row, node)
    if not (row and row.Label) then
        return
    end
    local by, gains = column()
    drawValue(row, by and Crafts.Value(Professions.RowRecipe(row, node), by), by, gains)
end

local drawing = {} -- part key -> whether it drew when it last painted a preview

---A part's paint of the sample recipe list (internal.Preview): each known row's made-up profit, or
---its cost while the list is sorted by cost. Both parts paint it, one after the other, each with
---what the other last said, so the last has both right. The sample isn't sorted.
function Crafts.PaintRows(key, stage, on)
    drawing[key] = on
    local by, gains = column(drawing.crafting or false, drawing.recipeList or false)
    for _, row in ipairs(stage.rows) do
        local spec = row.spec
        local value = by and Crafts.Value(row.info, by, function()
            return spec.cost
        end, function()
            return spec.profit
        end)
        drawValue(row, value, by, gains, true)
    end
end

local ROW_HOOKS = { Init = drawRow }

---Hooks the rows once Blizzard's professions addons have loaded and something shows in them, and
---draws them again: with nothing to show, every row's number goes.
function Crafts.RedrawRows()
    local by = column()
    if by then
        Professions.HookRecipeRows(professions, ROW_HOOKS)
    end
    profitColumn:Use(by ~= nil)
    Professions.EachRecipeRow(drawRow)
    if not by then
        rowTexts:HideAll() -- the rows scrolled away too
    end
end

-- Changes ------------------------------------------------------------------------------------------

local listeners = {} -- { part, fn } in the order the parts were added

---Calls `fn()` while `part` is on, whenever a price or a setting the sums are made of has changed.
function Crafts.OnChanged(part, fn)
    listeners[#listeners + 1] = { part, fn }
end

local function redraw()
    for _, entry in ipairs(listeners) do
        if entry[1].enabled then
            ns.Call(entry[2])
        end
    end
    Crafts.RedrawRows()
end

---Works every sum out again and draws what shows one, now.
function Crafts.Refresh()
    wipe(sumsOf)
    wipe(waiting)
    redraw()
end

-- Once for a burst: prices change many times a second while the auction house is browsed.
local redrawSoon = ns.Frames.Coalesce(redraw, 0.5, professions)

-- Whether a part that needs the sums is on: Crafting Costs, or Recipe List while it sorts by one.
local function used()
    return professions.partsByKey.crafting.enabled or Crafts.sortedBy() ~= nil
end

-- Both sources feed the same totals, recipe rows and sort order.
local function pricesChanged()
    wipe(sumsOf)
    if used() then
        redrawSoon()
    end
end
ns.Prices.OnChanged(pricesChanged)

local function recordMerchant()
    if not used() then
        return
    end
    local vendor, changed = professions.db.vendor, false
    for i = 1, (_G.GetMerchantNumItems and _G.GetMerchantNumItems() or 0) do
        local id, unit = merchantOffer(i)
        if id and vendor[id] ~= unit then
            vendor[id] = unit
            changed = true
        end
    end
    if changed then
        pricesChanged()
    end
end

---Learns the prices of a merchant whose window is open already, when a part turns on.
function Crafts.AtMerchant()
    if ns.ItemButtons.MerchantShown() then
        recordMerchant()
    end
end

-- Auctionator's prices change without telling us, so each time the window opens they're read again.
local function onTradeSkillShow()
    wipe(sumsOf)
    if used() then
        redrawSoon()
    end
end

local function onItemInfo(_, itemID)
    if itemID and waiting[itemID] then
        waiting[itemID] = nil
        redrawSoon()
    end
end

professions:OnWhile(function(db)
    return db.crafting or (db.recipeList and (db.craftingSort == "profit" or db.craftingSort == "cost"))
end, {
    MERCHANT_SHOW = recordMerchant,
    MERCHANT_UPDATE = recordMerchant,
    TRADE_SKILL_SHOW = onTradeSkillShow,
    GET_ITEM_INFO_RECEIVED = onItemInfo,
})
