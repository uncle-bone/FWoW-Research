-- Professions' recipe list (Modules/Character/Professions/RecipeList.lua): a recipe the player opens
-- is in the list whatever is left out of it, and a profession opens on a recipe the list has. On a
-- stand-in of Blizzard's page (ProfessionsCraftingPageMixin:Init) and tree.
local T = ...
local eq = T.eq

local function tree()
    local function node(data)
        local nodes = {}
        return {
            Insert = function(self, child)
                nodes[#nodes + 1] = node(child)
                return nodes[#nodes]
            end,
            GetNodes = function() return nodes end,
            GetData = function() return data end,
            IsCollapsed = function() return false end,
            SetCollapsed = function() end,
        }
    end
    local root = node(nil)
    return { GetRootNode = function() return root end,
        IsEmpty = function() return #root:GetNodes() == 0 end }
end
CreateTreeDataProvider = tree

local hooks = {}
local professions = { internal = { ListHasSkillUps = function() return true end },
    Hook = function(_, object, method, fn) hooks[method] = fn end }
C_TradeSkillUI = { GetAllRecipeIDs = function() end, GetRecipeInfo = function() end,
    GetCategoryInfo = function(id) return { categoryID = id, uiOrder = id } end }
local ns = {}
ns.modules = { Professions = professions }
ns.Professions = {
    -- One category with every recipe in it, as given.
    RecipeTree = function(recipes, categoryOf)
        return { { info = categoryOf(1), categories = {}, recipes = recipes } }
    end,
    OrderAmong = function(children) return children end,
}

-- Blizzard's page: `list.previous` is what the page shows.
local list, page, provider = {}, {}, nil
list.ScrollBox = {
    SetDataProvider = function(self, given, retain)
        provider = given
        hooks.SetDataProvider(self, given, retain)
    end,
    GetDataProvider = function() return provider end,
}
local function find(node, id)
    local data = node:GetData()
    if data and data.recipeInfo and (not id or data.recipeInfo.recipeID == id) then
        return data.recipeInfo
    end
    for _, child in ipairs(node:GetNodes()) do
        local info = find(child, id)
        if info then
            return info
        end
    end
end
function list:GetPreviousRecipeID() return self.previous end
function list:SelectRecipe(info)
    if find(provider:GetRootNode(), info.recipeID) then
        self.previous = info.recipeID
    end
end
page.RecipeList = list
page.SchematicForm = { Init = function(self) self.cleared = true end }
ProfessionsFrame = { CraftingPage = page }

local function open(ids, changed, openID)
    if changed then
        list.previous = nil
    end
    page.professionInfo = { openRecipeID = openID }
    local blizzard = tree()
    local category = blizzard:GetRootNode():Insert({ categoryInfo = { categoryID = 1 } })
    for _, id in ipairs(ids) do
        category:Insert({ recipeInfo = { recipeID = id, name = "r" .. id, learned = true } })
    end
    list.ScrollBox:SetDataProvider(blizzard)
    local root = blizzard:GetRootNode()
    local pick = openID and find(root, openID) or not openID and changed and find(root)
        or list.previous and find(root, list.previous)
    if pick then
        list:SelectRecipe(pick)
    end
    hooks.Init(page)
end
local function shows(id) return find(provider:GetRootNode(), id) ~= nil end

T.load("Modules/Character/Professions/RecipeList", ns)
local List = professions.internal.RecipeList
List.Hook()

-- Hide Outdated Ranks: 1 is outdated.
List.hide = function() return function(info) return info.recipeID == 1 end end
open({ 1, 2, 3 }, true)
eq(shows(1), false, "recipelist: an outdated rank is left out")
eq(list.previous, 2, "recipelist: a profession opens on the first recipe the list has")
open({ 1, 2, 3 }, false, 1)
eq(shows(1), true, "recipelist: opened from the tracker, it's in the list")
eq(list.previous, 1, "recipelist: and is the one shown")
eq(List.hidden, 0, "recipelist: and isn't counted as hidden")
open({ 1, 2, 3 }, false)
eq(shows(1), true, "recipelist: it stays while it's the one shown")
list.previous = 3
open({ 1, 2, 3 }, false)
eq(shows(1), false, "recipelist: and goes once another is picked")
eq(list.previous, 3, "recipelist: the player's own pick is left alone")
list.previous = 1
open({ 1, 2, 3 }, false)
eq(list.previous, 1, "recipelist: nor is one hidden while it was shown swapped for another")

-- Show Learned off: only the unlearned 9.
List.hide = nil
List.adder = {
    wants = function() return true end, clear = function() end,
    add = function() return { learned = false, recipes = { { recipeID = 9, name = "r9" } } } end,
}
open({ 1, 2 }, true)
eq(list.previous, 9, "recipelist: with learned recipes left out, it opens on an unlearned one")
open({ 1, 2 }, false, 2)
eq(shows(2) and not shows(1), true, "recipelist: a learned recipe opened joins them, alone")
eq(list.previous, 2, "recipelist: and is shown")

-- Nothing to show: as Blizzard's does for an empty list.
List.adder, List.hide = nil, function() return function() return true end end
page.SchematicForm.cleared = nil
open({ 1, 2 }, true)
eq(page.SchematicForm.cleared, true, "recipelist: an empty list clears the page")
