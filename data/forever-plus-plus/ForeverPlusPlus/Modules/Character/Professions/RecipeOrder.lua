-- Professions' Recipe List: Blizzard's recipe list in an order of ours. Sort Recipe List orders each
-- category by profit, by cost, or by kind, or every recipe in one list with Without Categories, and
-- Hide Outdated Ranks leaves out the ranks a stronger known one outclasses. Each is picked here in
-- Settings or in the window's Filter menu. RecipeList.lua builds the list; this says its order and
-- what's left out. The profits and costs are CraftSums.lua's, as Crafting Costs' are, and work with
-- Crafting Costs off.
local _, ns = ...

local ipairs, format, type = ipairs, string.format, type
local C_TradeSkillUI = C_TradeSkillUI

local L = ns.L
local Professions = ns.Professions -- ours; Blizzard's global of the same name is _G.Professions

local professions = ns.modules.Professions
local internal = professions.internal
local List, Crafts = internal.RecipeList, internal.Crafts
local module = professions:NewPart({
    key = "recipeList", name = L.PROFESSIONS_LIST, description = L.PROFESSIONS_LIST_DESC,
    section = L.PROFESSIONS_LIST, added = "1.10.0",
}, {
    -- The order in each category: "off" (Blizzard's), "profit" (highest first), "cost" (lowest
    -- first), or "kind" (recipes that do the same thing together, strongest first).
    craftingSort = "off",
    craftingFlat = false, -- sorted as one list, without Blizzard's categories
    craftingOutdated = false, -- a gray rank a stronger known one outclasses is left out
})

-- Sort Recipe List's choices, for its Settings dropdown and the Filter menu alike.
local SORT_CHOICES = {
    { "off", L.PROFESSIONS_CRAFTING_SORT_DEFAULT },
    { "profit", L.PROFESSIONS_CRAFT_PROFIT },
    { "cost", L.PROFESSIONS_CRAFT_COST },
    { "kind", L.PROFESSIONS_CRAFTING_SORT_KIND },
}

module:AddOptions({
    {
        key = "craftingSort", name = L.PROFESSIONS_CRAFTING_SORT, description = L.PROFESSIONS_CRAFTING_SORT_DESC,
        added = "1.10.0", changed = "2.0.0", choices = SORT_CHOICES,
    },
    {
        key = "craftingFlat", name = L.PROFESSIONS_CRAFTING_FLAT, description = L.PROFESSIONS_CRAFTING_FLAT_DESC,
        added = "1.10.0", requires = "craftingSort",
    },
    {
        key = "craftingOutdated", name = L.PROFESSIONS_OUTDATED, description = L.PROFESSIONS_OUTDATED_DESC,
        added = "2.0.0",
    },
})

-- These were options of Crafting Costs, and did nothing while it was off (layout 55).
ns.Store.MovePart(55, { from = "Professions", to = "Professions", part = "recipeList",
    under = { part = "crafting" } })

-- What the list is sorted by: "profit", "cost", "kind", or nil for Blizzard's order. `on` is
-- whether the part draws, for a Settings preview; it's `module.enabled` when not given.
local function ordering(on)
    if on == nil then
        on = module.enabled
    end
    local by = on and module.db.craftingSort
    return (by == "profit" or by == "cost" or by == "kind") and by or nil
end

Crafts.sortedBy = function(on)
    local by = ordering(on)
    return by ~= "kind" and by or nil
end

-- Sorting by a number needs prices. Crafting Costs' own notice says so while that part is on.
module.notice = {
    text = L.PROFESSIONS_SORT_NO_PRICES,
    description = L.PROFESSIONS_SORT_NO_PRICES_DESC,
    goTo = { module = "AuctionHouse", key = "auctionPrices" },
    option = "craftingSort",
    shown = function()
        local db = module.db
        return (db.craftingSort == "profit" or db.craftingSort == "cost") and not db.crafting
            and not ns.Prices.Available()
    end,
}

-- Its preview, on the sample recipe list (internal.Preview): the number the list is sorted by.
module.preview = internal.Preview(function(stage, on)
    Crafts.PaintRows("recipeList", stage, on)
end)

-- Sort Recipe List ----------------------------------------------------------------------------------
-- Each category's recipes by profit (highest first) or cost (lowest first), the same numbers the
-- rows show, through RecipeList.lua, which gives Blizzard's list a copy of its own tree in that
-- order: the categories, Favorites, and collapsed headers stay as Blizzard has them. A recipe
-- without a number (a price missing, an enchant's profit, an unlearned recipe) goes after those
-- with one, in Blizzard's order. By kind, the recipes that do the same thing stand together
-- (Professions.KindOrder, from the game's tables), each group where its first recipe was in
-- Blizzard's order, and a recipe like no other stays where it was. Kinds have no headers: a name
-- for each group would need a list of names kept by hand in every language.

-- A ranked recipe's group: the list holds its first rank, and its row shows the best rank known.
local function kindOf(info)
    return Professions.RecipeKind(Professions.BestRank(info).recipeID)
end

List.order = function(recipes)
    local by = ordering()
    if not by then
        return nil
    elseif by == "kind" then
        return Professions.KindOrder(recipes, kindOf)
    end
    return Professions.RecipeOrder(function(info)
        return Crafts.Value(Professions.BestRank(info), by)
    end, by == "profit")
end

-- Without Categories: one list of every recipe, Favorites among them, so the best is at the top.
List.flat = function()
    return ordering() ~= nil and module.db.craftingFlat
end

-- Hide Outdated Ranks ----------------------------------------------------------------------------
-- A recipe that can't raise the skill any more, once the player knows a stronger one of its kind
-- (Professions.IsOutdatedRank, from the game's tables): Minor Mana Potion, gray, once Lesser Mana
-- Potion is known. A potion and an elixir of one effect aren't ranks of each other, nor are Fire
-- and Frost Protection, a recipe stronger but shorter outclasses nothing, and a favorite shows.

local function hiding()
    return module.enabled and module.db.craftingOutdated
end

-- Whether the player knows a recipe, asked once each per build of the list. Probe: GetRecipeInfo
-- is Mainline's; on Forever it gives `learned` for any recipe of the open profession (Unlearned
-- Recipes reads it the same way).
local function knownCheck()
    local known = {}
    return function(recipeID)
        local is = known[recipeID]
        if is == nil then
            local T = C_TradeSkillUI
            local info = T and T.GetRecipeInfo and T.GetRecipeInfo(recipeID)
            is = type(info) == "table" and info.learned == true
            known[recipeID] = is
        end
        return is
    end
end

List.hide = function()
    if not hiding() then
        return nil
    end
    local known = knownCheck()
    return function(info)
        return Professions.IsOutdatedRank(Professions.BestRank(info), known)
    end
end

-- The list again when a price it's sorted by has changed.
Crafts.OnChanged(module, function()
    if Crafts.sortedBy() then
        List.Refresh()
    end
end)

-- The list is in Blizzard's load-on-demand professions addons: hooked once it's there, and only
-- once an option needs it. Its hook adds nothing of this part's while the part is off.
local function hookList()
    if ordering() or hiding() then
        List.Hook()
    end
end

module:OnWhile(function(db)
    return db.craftingSort ~= "off" or db.craftingOutdated
end, { TRADE_SKILL_SHOW = hookList })

-- The Filter menu ------------------------------------------------------------------------------------
-- Sort Recipe List at the bottom of the window's Filter menu, under a divider, as a submenu of the
-- same choices as its Settings dropdown, and Hide Outdated Ranks after it, with how many recipes it
-- hides while it's on. Only on the crafting page's own list of one of the player's professions;
-- the crafting orders page's filter menu has the same tag.

local TAG = "MENU_PROFESSIONS_FILTER" -- Professions.SetupFilterMenu, Camelot/Blizzard_Professions.lua

local function addSort(owner, root)
    local page = module.enabled and List.Page()
    if not (page and page.RecipeList and owner == page.RecipeList.FilterDropdown and List.OwnList()) then
        return
    end
    root:CreateDivider()
    local menu = root:CreateButton(L.PROFESSIONS_CRAFTING_SORT)
    for _, choice in ipairs(SORT_CHOICES) do
        local value = choice[1]
        menu:CreateRadio(choice[2], function()
            return module.db.craftingSort == value
        end, function()
            -- Through Core, as the Modules page sets options: OnOptionChanged sorts the list.
            ns.SetOption(module.name, "craftingSort", value)
        end)
    end
    menu:CreateDivider()
    local flat = menu:CreateCheckbox(L.PROFESSIONS_CRAFTING_FLAT, function()
        return module.db.craftingFlat
    end, function()
        ns.SetOption(module.name, "craftingFlat", not module.db.craftingFlat)
    end)
    flat:SetEnabled(function()
        return ordering() ~= nil
    end)
    local label = L.PROFESSIONS_OUTDATED
    if hiding() and List.hidden > 0 then
        label = format(L.PROFESSIONS_OUTDATED_COUNT, List.hidden)
    end
    root:CreateCheckbox(label, function()
        return module.db.craftingOutdated
    end, function()
        ns.SetOption(module.name, "craftingOutdated", not module.db.craftingOutdated)
    end)
end

-- Added once at load: Blizzard's menus can't take an addition back, so the entries check whether
-- the part is on each time the menu opens. Probe: Menu.ModifyMenu is Mainline's.
if Menu and Menu.ModifyMenu then
    Menu.ModifyMenu(TAG, addSort)
end

-- The list as the options have it now, and the rows, which show what it's sorted by.
local function apply()
    hookList()
    List.Refresh()
    Crafts.RedrawRows()
end

function module:OnEnable()
    Crafts.AtMerchant()
    ns.AddOns.WhenLoaded("Blizzard_Professions", apply)
end

function module:OnDisable()
    ns.AddOns.Cancel("Blizzard_Professions", apply)
    List.Refresh() -- the list in Blizzard's order again
    Crafts.RedrawRows()
end

function module:OnOptionChanged(key)
    if key == "craftingSort" or key == "craftingFlat" or key == "craftingOutdated" then
        apply()
    end
end
