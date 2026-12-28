-- Professions' Crafting Costs: in the professions window, under the recipe's description, what its
-- reagents cost in all (each one's price times the count the recipe takes), what the crafted items
-- are worth, the profit after the auction house's cut, and how old the oldest auction price in
-- them is; and, with Profit in Recipe List, each recipe's profit on its row. On tooltips: what a
-- recipe item's recipe costs to craft, and what filling a Craftsman's Writ costs.
--
-- The sums and the rows' column are CraftSums.lua's, which Recipe List sorts by too. Our own frame
-- on Blizzard's recipe form; only the reagents' anchor is changed, to move them down under it, and
-- put back when it goes. (Prices inside Blizzard's reagent slots didn't fit, and a row per reagent
-- was too much.)
local _, ns = ...

local ipairs, pairs, format, time, ceil = ipairs, pairs, string.format, time, math.ceil
local CreateFrame, tostring = CreateFrame, tostring
local C_Item, GRAY = C_Item, GRAY_FONT_COLOR

local L = ns.L
local Professions = ns.Professions -- ours; Blizzard's global of the same name is _G.Professions

local professions = ns.modules.Professions
local internal = professions.internal
local Crafts = internal.Crafts
local coins, craftSums, profitColor = Crafts.Coins, Crafts.Sums, Crafts.ProfitColor
local module = professions:NewPart({
    key = "crafting", name = L.PROFESSIONS_CRAFTING, description = L.PROFESSIONS_CRAFTING_DESC,
    section = L.PROFESSIONS_CRAFTING,
}, {
    craftingRows = true, -- each recipe's profit on its row of the recipe list
    craftingGains = true, -- only where there is one: a loss is left to the recipe's own totals
    craftingVendorCost = false, -- the learned purchase price on reagent tooltips
    craftingTooltip = true, -- a recipe item's tooltip says what crafting it costs
    craftingWrits = true, -- a Craftsman's Writ's tooltip says what filling it costs
    craftingTooltipKey = "none", -- the key to hold for recipe and writ costs
    -- Where the crafted item is sold: "auction" (a merchant only when it has no auction price),
    -- "vendor", or "best" (whichever pays more after the auction house's cut).
    craftingSell = "auction",
    -- Data, not settings: what merchants charge for one of an item, { [itemID] = copper },
    -- learned at each visit.
    vendor = {},
})

ns.Store.Keep(54, "Professions", { craftingGains = false }) -- how it was up to 1.10.0

module:AddOptions({
    {
        key = "craftingRows", name = L.PROFESSIONS_CRAFTING_ROWS, description = L.PROFESSIONS_CRAFTING_ROWS_DESC,
        added = "1.5.0",
    },
    {
        key = "craftingGains", name = L.PROFESSIONS_CRAFTING_GAINS, description = L.PROFESSIONS_CRAFTING_GAINS_DESC,
        added = "2.0.0", requires = "craftingRows",
    },
    {
        key = "craftingVendorCost", name = L.PROFESSIONS_VENDOR_COST,
        description = L.PROFESSIONS_VENDOR_COST_DESC, added = "2.0.0",
    },
    {
        key = "craftingTooltip", name = L.PROFESSIONS_CRAFTING_TOOLTIP,
        description = L.PROFESSIONS_CRAFTING_TOOLTIP_DESC, added = "1.9.0",
    },
    {
        key = "craftingWrits", name = L.PROFESSIONS_CRAFTING_WRITS,
        description = L.PROFESSIONS_CRAFTING_WRITS_DESC, added = "1.9.0",
    },
    {
        key = "craftingTooltipKey", name = L.PROFESSIONS_CRAFTING_TOOLTIP_KEY,
        description = L.PROFESSIONS_CRAFTING_TOOLTIP_KEY_DESC, added = "2.0.0", choices = ns.Keys.CHOICES,
    },
    {
        key = "craftingSell", name = L.PROFESSIONS_CRAFTING_SELL, description = L.PROFESSIONS_CRAFTING_SELL_DESC,
        added = "1.7.0",
        choices = {
            { "auction", L.PROFESSIONS_CRAFTING_SELL_AUCTION },
            { "vendor", L.PROFESSIONS_CRAFTING_SELL_VENDOR },
            { "best", L.PROFESSIONS_CRAFTING_SELL_BEST },
        },
    },
})

local auctionPrice = ns.Prices.Auction

-- Recipe tooltips ----------------------------------------------------------------------------------
-- Keep the auction quote and the price a merchant pays separate from what it
-- costs to buy the materials. The comparison in reagentCost always runs.
local function addVendorCost(tooltip, data)
    if not (module.enabled and module.db.craftingVendorCost) then
        return
    end
    local id = ns.ItemTooltip.ItemID(data)
    local unit = id and module.db.vendor[id]
    if unit and ns.ItemTooltip.ReagentCount(tooltip) then
        local mode, align = ns.ItemTooltip.Style()
        ns.ItemTooltip.AddPrice(tooltip, data, L.PROFESSIONS_VENDOR_BUY, unit, mode, align, "white")
    end
end

-- A recipe item (a Plans, Pattern, Formula...) says what crafting its recipe costs, known or not:
-- the same reagent sum as the window's Total Cost. The item is found in the generated recipe table,
-- which names the item that teaches each recipe.

local recipeOfItem -- teaching item ID -> recipe spell ID, made the first time a tooltip asks

local function recipeSpell(itemID)
    if not recipeOfItem then
        recipeOfItem = {}
        for _, recipe in pairs(professions.internal.recipes or {}) do
            if recipe[5] and recipe[4] then
                recipeOfItem[recipe[5]] = recipe[4]
            end
        end
    end
    return recipeOfItem[itemID]
end

local function addRecipeCost(tooltip, itemID)
    local spell = recipeSpell(itemID)
    local sums = spell and craftSums(spell)
    if not sums then
        return
    end
    local text
    if not sums.missing then
        text = coins(sums.cost)
    elseif sums.cost > 0 then
        -- Some reagents have no price yet: what the rest cost, said to be short.
        text = format(L.PROFESSIONS_CRAFT_EACH, coins(sums.cost),
            GRAY:WrapTextInColorCode(L.PROFESSIONS_CRAFT_PARTIAL))
    else
        text = GRAY:WrapTextInColorCode(L.PROFESSIONS_CRAFT_NO_PRICE)
    end
    ns.ItemTooltip.AddInfo(tooltip, L.PROFESSIONS_CRAFT_TOOLTIP, text,
        ns.Prices.Inline() and "inline" or "right", "white")
end

-- Craftsman's Writs --------------------------------------------------------------------------------
-- A Craftsman's Writ (a supply faction's order for one crafted item) says what filling it costs:
-- crafting the item, and buying it at auction. The generated writ table names each writ's item, the
-- recipe that makes it, and its quest. How many it asks for isn't in the game's tables: it's read
-- from the quest's objectives when the game gives them (the writ's quest in the log, at least),
-- and is one otherwise. **Unverified** in game: that the objectives are given before the quest is
-- taken, and how the objective's text names the item.

-- How many of its item a writ asks for: from its quest's objective that names the item, or 1.
local function writCount(writ)
    local getObjectives = _G.C_QuestLog and _G.C_QuestLog.GetQuestObjectives
    local name = C_Item.GetItemNameByID and C_Item.GetItemNameByID(writ.item)
    local objectives = getObjectives and ns.IsText(name) and getObjectives(writ.quest)
    for _, objective in ipairs(objectives or {}) do
        local text, count = objective.text, objective.numRequired
        if ns.IsText(text) and ns.IsNumber(count) and count > 1 and text:find(name, 1, true) then
            return count
        end
    end
    return 1
end

-- Coins, then how many they're for when it's more than one.
local function forCount(text, count)
    if count > 1 then
        return format(L.PROFESSIONS_CRAFT_EACH, text,
            GRAY:WrapTextInColorCode(format(L.PROFESSIONS_WRIT_COUNT, count)))
    end
    return text
end

local function addWritCost(tooltip, itemID)
    local writ = (professions.internal.writs or {})[itemID]
    if not writ then
        return
    end
    local count = writCount(writ)
    local align = ns.Prices.Inline() and "inline" or "right"
    local sums = writ.spell and craftSums(writ.spell)
    if sums then
        -- A craft may make several (Crafted Solid Shot): as many crafts as fill the order.
        local made = sums.low and (sums.low + sums.high) / 2 or 1
        local crafts = ceil(count / (made > 0 and made or 1))
        local text
        if not sums.missing then
            text = coins(sums.cost * crafts)
        elseif sums.cost > 0 then
            text = format(L.PROFESSIONS_CRAFT_EACH, coins(sums.cost * crafts),
                GRAY:WrapTextInColorCode(L.PROFESSIONS_CRAFT_PARTIAL))
        else
            text = GRAY:WrapTextInColorCode(L.PROFESSIONS_CRAFT_NO_PRICE)
        end
        ns.ItemTooltip.AddInfo(tooltip, L.PROFESSIONS_CRAFT_TOOLTIP, forCount(text, count), align, "white")
    end
    local price = auctionPrice(writ.item)
    local text = price and coins(price * count) or GRAY:WrapTextInColorCode(L.PROFESSIONS_CRAFT_NO_PRICE)
    ns.ItemTooltip.AddInfo(tooltip, L.PROFESSIONS_WRIT_BUY, forCount(text, count), align, "white")
end

-- Recipe and writ costs share a modifier. As with other tooltip details, the controller
-- interface shows them without a key. Vendor Cost keeps Shift for switching quantities.
local function tooltipKey()
    local key = module.db.craftingTooltipKey
    if key and key ~= "none" and not ns.Gamepad.On() then
        return key
    end
end

local function addCosts(tooltip, data)
    if not module.enabled or not (module.db.craftingTooltip or module.db.craftingWrits) then
        return
    end
    local key = tooltipKey()
    if key and not ns.Keys.IsDown(key) then
        return
    end
    local itemID = ns.ItemTooltip.ItemID(data)
    if not itemID or not ns.Prices.Available() then
        return
    end
    if module.db.craftingTooltip then
        addRecipeCost(tooltip, itemID)
    end
    if module.db.craftingWrits then
        addWritCost(tooltip, itemID)
    end
end

-- The totals ---------------------------------------------------------------------------------------

local CRAFT_WIDTH, ROW_HEIGHT = 280, 14

local panel -- our frame for the totals, made the first time a recipe shows
local reagentsAnchor -- Blizzard's anchor for the reagents, which our totals take over

local function getPanel(form)
    if not panel then
        panel = CreateFrame("Frame", nil, form)
        panel:SetSize(CRAFT_WIDTH, ROW_HEIGHT)
        panel.rows = {}
    end
    return panel
end

-- The totals go where Blizzard put the reagents, under the description, and the reagents move
-- down under them. Only for a reagents frame with one TOPLEFT anchor, as Mainline's has; false
-- otherwise. Blizzard may anchor the reagents again for each recipe, so the anchor is read again
-- each time unless it's still ours.
local function placeAtTop(form)
    local reagents = form.Reagents
    if not (reagents and reagents:GetNumPoints() == 1) then
        return false
    end
    local point, relativeTo, relativePoint, x, y = reagents:GetPoint(1)
    if relativeTo ~= panel then
        if point ~= "TOPLEFT" then
            return false
        end
        reagentsAnchor = { relativeTo or form, relativePoint, x, y }
    elseif not reagentsAnchor then
        return false
    end
    local anchor = reagentsAnchor
    panel:ClearAllPoints()
    -- A recipe with no description still keeps its empty line's space: the totals take it.
    local description = form.Description
    local text = description and description.GetText and description:GetText()
    if anchor[1] == description and (text == nil or text == "") then
        panel:SetPoint("TOPLEFT", description, "TOPLEFT", anchor[3], 0)
    else
        panel:SetPoint("TOPLEFT", anchor[1], anchor[2], anchor[3], anchor[4] / 2)
    end
    reagents:ClearAllPoints()
    reagents:SetPoint("TOPLEFT", panel, "BOTTOMLEFT", 0, -14)
    return true
end

-- Puts the reagents back where Blizzard had them, when our totals go.
local function restoreReagents(form)
    local reagents = form.Reagents
    if not (reagentsAnchor and reagents) then
        return
    end
    local _, relativeTo = reagents:GetPoint(1)
    if relativeTo == panel then
        local anchor = reagentsAnchor
        reagents:ClearAllPoints()
        reagents:SetPoint("TOPLEFT", anchor[1], anchor[2], anchor[3], anchor[4])
    end
end

-- Row `i` at `y`: a label on the left and a value at the right edge.
local function setRow(i, y, label, value)
    local row = panel.rows[i]
    if not row then
        row = {
            left = internal.StyleText(panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")),
            right = internal.StyleText(panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")),
        }
        row.left:SetJustifyH("LEFT")
        row.left:SetWordWrap(false)
        row.right:SetJustifyH("RIGHT")
        panel.rows[i] = row
    end
    row.right:ClearAllPoints()
    row.right:SetPoint("TOPRIGHT", 0, y)
    row.left:ClearAllPoints()
    row.left:SetPoint("TOPLEFT", 0, y)
    row.left:SetPoint("RIGHT", row.right, "LEFT", -8, 0)
    row.left:SetText(label)
    row.right:SetText(value)
    row.left:Show()
    row.right:Show()
end

local function noPrice()
    return GRAY:WrapTextInColorCode(L.PROFESSIONS_CRAFT_NO_PRICE)
end

local function refreshCrafting(recipeInfo)
    local form = Professions.RecipeForm()
    if not form then
        return
    end
    recipeInfo = recipeInfo or (form.GetRecipeInfo and form:GetRecipeInfo())
    local recipeID = module.enabled and recipeInfo and recipeInfo.recipeID
    local sums = recipeID and craftSums(recipeID)
    if not (sums and form.Reagents) then
        if panel then
            panel:Hide()
            restoreReagents(form)
        end
        return
    end
    getPanel(form)
    if not placeAtTop(form) then
        -- Not the layout we know: under the reagents instead, moving nothing of Blizzard's.
        restoreReagents(form)
        local below = form.OptionalReagents
        if not (below and below:IsShown()) then
            below = form.Reagents
        end
        panel:ClearAllPoints()
        panel:SetPoint("TOPLEFT", below, "BOTTOMLEFT", 0, -12)
    end

    local i, y = 0, 0
    -- How old the oldest auction price in these totals is, colored like the tooltip's age (as
    -- Auction Prices' Scan Age Color has it), for how much to trust them.
    if sums.oldest then
        local age = time() - sums.oldest
        local text = ns.ItemTooltip.ColorText(ns.Prices.AgeText(age), ns.Prices.AgeColor(age))
        i = i + 1
        setRow(i, y, L.PROFESSIONS_CRAFT_AGE, text)
        y = y - ROW_HEIGHT
    end

    i = i + 1
    setRow(i, y, L.PROFESSIONS_CRAFT_COST, sums.missing and noPrice() or coins(sums.cost))
    y = y - ROW_HEIGHT

    if sums.output then
        local low, high = sums.low, sums.high
        local label = L.PROFESSIONS_CRAFT_VALUE
        if high > 1 then
            local amount = low == high and tostring(low) or format(L.PROFESSIONS_CRAFT_RANGE, low, high)
            label = format(L.PROFESSIONS_CRAFT_VALUE_COUNT, amount)
        end
        local valueText = noPrice()
        if sums.value then
            valueText = coins(sums.value)
            if sums.fromVendor then
                valueText = format(L.PROFESSIONS_CRAFT_EACH, valueText,
                    GRAY:WrapTextInColorCode(L.PROFESSIONS_CRAFT_VENDOR))
            end
        end
        i = i + 1
        setRow(i, y, label, valueText)
        y = y - ROW_HEIGHT

        -- Under an auction value, what a merchant would pay for the same items.
        if sums.vendor then
            i = i + 1
            setRow(i, y, L.PROFESSIONS_CRAFT_VENDOR_VALUE, GRAY:WrapTextInColorCode(coins(sums.vendor)))
            y = y - ROW_HEIGHT
        end

        local profit = sums.profit
        local profitText = noPrice()
        if profit then
            profitText = profitColor(profit):WrapTextInColorCode(coins(profit))
        end
        i = i + 1
        setRow(i, y, L.PROFESSIONS_CRAFT_PROFIT, profitText)
        y = y - ROW_HEIGHT
    end

    for j = i + 1, #panel.rows do
        panel.rows[j].left:Hide()
        panel.rows[j].right:Hide()
    end
    panel:SetHeight(-y)
    panel:Show()
end

Crafts.OnChanged(module, function()
    refreshCrafting()
end)

local function onRecipeInit(_, recipeInfo)
    refreshCrafting(recipeInfo)
end

-- Profit in Recipe List: each row's profit, in the column the rows' sums have (CraftSums.lua).
Crafts.profits = function(on)
    if on == nil then
        on = module.enabled
    end
    local db = module.db
    return on and db.craftingRows, db.craftingGains
end

-- Its preview, on the sample recipe list (internal.Preview).
module.preview = internal.Preview(function(stage, on)
    Crafts.PaintRows("crafting", stage, on)
end)

-- Blizzard_Professions is load-on-demand: hook its recipe form once it has loaded. Init runs each
-- time a recipe is picked.
local function hookProfessions()
    local form = Professions.RecipeForm()
    if form then
        module:Hook(form, "Init", onRecipeInit)
        refreshCrafting()
    end
    Crafts.RedrawRows()
end

local function watchTooltipKey()
    local db = module.db
    local key = (db.craftingTooltip or db.craftingWrits) and tooltipKey() or nil
    ns.ItemTooltip.RedrawOnModifier(addCosts, key)
end

function module:OnEnable()
    Crafts.AtMerchant()
    ns.AddOns.WhenLoaded("Blizzard_Professions", hookProfessions)
    -- Both providers check the part is on because the hook stays after disable.
    ns.ItemTooltip.OnPrices(addCosts, module)
    ns.ItemTooltip.OnPrices(addVendorCost, module)
    ns.ItemTooltip.RedrawOnShift(self, self.db.craftingVendorCost)
    watchTooltipKey()
end

function module:OnDisable()
    ns.ItemTooltip.RedrawOnShift(self, false)
    ns.ItemTooltip.RedrawOnModifier(addCosts, nil)
    ns.AddOns.Cancel("Blizzard_Professions", hookProfessions)
    if panel then
        panel:Hide()
    end
    local form = Professions.RecipeForm()
    if form then
        restoreReagents(form)
    end
    Crafts.RedrawRows()
end

function module:OnOptionChanged(key)
    if key == "craftingVendorCost" then
        ns.ItemTooltip.RedrawOnShift(self, self.db.craftingVendorCost)
    elseif key == "craftingTooltipKey" or key == "craftingTooltip" or key == "craftingWrits" then
        watchTooltipKey()
    elseif key == "craftingRows" or key == "craftingGains" then
        Crafts.RedrawRows() -- hides every row's profit when they're off
    elseif key == "craftingSell" then
        Crafts.Refresh() -- the list too, while it's sorted by profit
    end
end
