-- Crafting Costs: buying materials and selling the result are separate decisions.
local T = ...
local eq = T.eq
local offers, events, queued = {}, {}, {}
local auction = { [10] = 500, [20] = 100, [30] = 1000 }
local shift, ctrl, alt = false, false, false
local redraws, modifier = 0
local ns, env, broken = T.Whole(function(e)
    e.IsShiftKeyDown = function() return shift end
    e.IsControlKeyDown = function() return ctrl end
    e.IsAltKeyDown = function() return alt end
    e.GameTooltip = {
        IsShown = function() return true end,
        RefreshData = function() redraws = redraws + 1 end,
    }
    e.UIParent = { CreateFontString = function()
        return { Hide = function() end, SetText = function() end, GetStringWidth = function() return 1 end }
    end }
    e.Professions, e.ProfessionsFrame = {}, false
    e.MerchantFrame = { IsShown = function() return true end }
    e.GetMerchantNumItems = function() return #offers end
    e.GetMerchantItemID = function(i) return offers[i].id end
    e.GetMerchantItemLink = function(i) return offers[i].link end
    e.C_MerchantFrame = { GetItemInfo = function(i) return offers[i] end }
    e.C_Item = {
        GetItemInfoInstant = function(link) return tonumber(link:match("item:(%d+)")) end,
        GetItemInfo = function() return "Gear", nil, nil, nil, nil, nil, nil, nil, nil, nil, 1 end,
    }
    e.C_TradeSkillUI = { GetRecipeSchematic = function(id)
        return { outputItemID = 30, reagentSlotSchematics = {
            { required = true, reagents = { { itemID = id } }, quantityRequired = 3 },
        } }
    end }
    e.C_Timer = { NewTimer = function(_, fn)
        queued[#queued + 1] = fn
        return { Cancel = function() end }
    end }
end)
assert(#broken == 0, table.concat(broken))
local professions = ns.modules.Professions
local part, list = professions.partsByKey.crafting, professions.internal.RecipeList
local recipeList = professions.partsByKey.recipeList
local db = { vendor = {}, craftingSell = "auction", craftingSort = "profit", craftingTooltip = true }
local refreshes, providers, amounts = 0, {}, {}
ns.AddOns.WhenLoaded = function() end
ns.ItemTooltip.OnPrices = function(fn) providers[fn] = true end
ns.On = function(event, fn)
    if event == "MODIFIER_STATE_CHANGED" then modifier = fn end
end
ns.Off = function(event, fn)
    if event == "MODIFIER_STATE_CHANGED" and fn == modifier then modifier = nil end
end
ns.ItemTooltip.AddInfo = function(_, _, amount) amounts[#amounts + 1] = amount end
ns.Money = function(copper) return tostring(copper) end
ns.Prices.SetSource({ price = function(id) return auction[id] end, inline = function() return false end })
for _, entry in ipairs(professions.whiles) do -- the merchant's events are both parts', on the module
    for event, fn in pairs(entry.events) do events[event] = fn end
end
list.Refresh = function() refreshes = refreshes + 1 end
professions.internal.recipes = { { [4] = 10, [5] = 77 } }
professions.enabled, professions.db = true, db
part.enabled, part.db = true, db
recipeList.enabled, recipeList.db = true, db
part:OnEnable()
local function flush()
    for _, fn in ipairs(queued) do fn() end
    queued = {}
end
local function cost(itemID)
    amounts = {}
    for fn in pairs(providers) do fn({}, { id = itemID or 77 }) end
    return amounts[1] and table.concat(amounts, ",")
end
local function first()
    return list.order()({ recipeID = 10, learned = true }, { recipeID = 20, learned = true })
end
eq(cost(), "1500", "before visiting a vendor, use the available auction price")
eq(first(), false, "the expensive craft sorts below the profitable one")
offers = {
    { link = "item:10", price = 250, stackCount = 5, numAvailable = -1 },
    { id = 11, price = 5, numAvailable = 1 },
    { id = 12, price = 5, numAvailable = -1, hasExtendedCost = true },
    { id = 13, price = 5, numAvailable = -1, isPurchasable = false },
    { id = 14, price = 0, numAvailable = -1 },
}
events.MERCHANT_SHOW()
events.MERCHANT_UPDATE()
flush()
eq(db.vendor[10], 50, "learn the unit cost from a link when the slot ID is missing")
for id = 11, 14 do
    eq(db.vendor[id], nil, "skip limited, barter, unavailable or free goods " .. id)
end
eq(cost(), "150", "a recipe takes three, not three packs")
eq(first(), true, "profit sorting uses the cheaper reagent, still selling the result at auction")
eq(refreshes, 1, "refresh open sorted recipes once on learning a price")
events.MERCHANT_UPDATE()
flush()
eq(refreshes, 1, "unchanged stock leaves the list alone")
auction[10] = 20
ns.Prices.Changed()
eq(cost(), "60", "cheaper auction wins")
auction[10] = nil
eq(cost(), "150", "the vendor alone can price a reagent")
offers = { { id = 10, price = 80, numAvailable = -1 } }
events.MERCHANT_UPDATE()
eq(cost(), "240", "a new quote replaces an old one")
-- A reagent slot or the button inside it, but never a bag slot.
local slot = { GetReagentSlotSchematic = function() return { quantityRequired = 3 } end }
local function quote(owner, id)
    local value
    local tip = {
        GetOwner = function() return owner end,
        AddDoubleLine = function(_, _, coins) value = coins end,
    }
    for fn in pairs(providers) do fn(tip, { id = id }) end
    return value
end
eq(professions.defaults.craftingVendorCost, false, "the extra tooltip line starts off")
eq(quote(slot, 10), nil, "off leaves the tooltip alone")
db.craftingVendorCost = true
part:OnOptionChanged("craftingVendorCost")
eq(modifier ~= nil, true, "Shift redraws while the line is on")
eq(quote(slot, 10), "240c", "the vendor quote counts the required quantity")
shift = true
eq(quote({ GetParent = function() return slot end }, 10), "80c", "Shift shows one")
eq(quote({}, 10), nil, "no line outside the professions window")
eq(quote(slot, 11), nil, "no line without an eligible vendor quote")
shift = false
auction[10] = 20
eq(quote(slot, 10), "240c", "the quote is the actual vendor cost even if auction is cheaper")
eq(cost(), "60", "the display option leaves the cheaper cost in effect")

-- Recipe and writ costs share one key. Vendor quotes have their own independent Shift behavior.
eq(professions.defaults.craftingTooltipKey, "none", "no modifier required by default")
professions.internal.writs = { [78] = { spell = 10, item = 30, quest = 1 } }
local function set(key, value)
    db[key] = value
    part:OnOptionChanged(key)
end
local function change(key, held)
    local before = redraws
    if modifier then modifier("MODIFIER_STATE_CHANGED", key, held and 1 or 0) end
    return redraws - before
end
set("craftingWrits", true)
eq(cost(78), "60,1000", "writ craft and buy prices by default")
set("craftingTooltipKey", "ctrl")
eq(cost(), nil, "hide recipe cost without Ctrl")
eq(cost(78), nil, "hide both writ prices")
eq(quote(slot, 10), "240c", "a separate vendor quote remains visible")
eq(change("LALT", true), 0, "unrelated modifier leaves the tooltip alone")
shift = true
eq(change("RSHIFT", true), 1, "vendor prices still redraw on Shift")
eq(quote(slot, 10), "80c", "Shift still changes vendor quantity")
eq(cost(), nil, "Shift alone does not show Ctrl costs")
ctrl = true
eq(change("LCTRL", true), 1, "redraw on press")
eq(cost(), "60", "show recipe while Ctrl held")
eq(cost(78), "60,1000", "show both writ prices")
set("craftingTooltip", false)
eq(cost(), nil, "holding the key never overrides the recipe checkbox")
ctrl, shift = false, false
eq(change("LCTRL", false), 1, "writ alone still redraws on release")
eq(cost(78), nil, "release hides both prices")
set("craftingWrits", false)
eq(change("RCTRL", true), 0, "no Ctrl redraw without either line")
set("craftingTooltip", true)
set("craftingTooltipKey", "alt")
alt = true
eq(change("RALT", true), 1, "Alt redraws with the new setting")
eq(cost(), "60", "Alt now reveals the price")
eq(change("LCTRL", true), 0, "stop listening for the old key")
alt, shift = false, true
set("craftingTooltipKey", "shift")
eq(change("LSHIFT", true), 1, "a shared Shift redraws once")
eq(cost(), "60", "Shift can reveal costs too")
shift = false
eq(cost(), nil, "release Shift to hide recipe costs")
set("craftingTooltipKey", "none")
eq(cost(), "60", "None restores always visible costs")
offers = { { id = 10, price = 53, stackCount = 2, numAvailable = -1 } }
events.MERCHANT_UPDATE()
eq(quote(slot, 10), "80c", "round fractional copper after multiplying by the recipe count")
part.enabled = false
eq(quote(slot, 10), nil, "disabled Crafting Costs leaves the tooltip alone")
part.enabled = true
db.craftingVendorCost = false
part:OnOptionChanged("craftingVendorCost")
eq(modifier, nil, "stop requesting Shift redraws when turned off")
auction[10] = nil
env.GetMerchantItemID = false
offers = { { link = "item:10", price = 70, numAvailable = -1 } }
part:OnEnable()
eq(cost(), "210", "learn from an already open merchant when enabling without the ID API")

-- No other price lines need Shift. The recipe option listens by itself and stops on disable.
ns.Gamepad.On = function() return true end
set("craftingTooltipKey", "alt")
eq(cost(), "210", "no keyboard required with the controller interface")
eq(modifier, nil, "controller tooltips need no modifier refresh")
ns.Gamepad.On = function() return false end
set("craftingTooltipKey", "ctrl")
eq(change("RCTRL", true), 1, "listen without vendor prices")
eq(change("LSHIFT", true), 0, "Ctrl alone no longer requests Shift")
part.enabled = false
part:OnDisable()
eq(modifier, nil, "turning off Crafting Costs releases the modifier")
eq(cost(), nil, "disabled part adds no recipe cost")

-- Recipe List sorts by the same sums with Crafting Costs off, and learns prices for them.
db.craftingSell = "auction"
eq(first(), true, "sorting works with Crafting Costs off")
offers = { { link = "item:10", price = 140, numAvailable = -1 } }
local before = refreshes
events.MERCHANT_SHOW()
flush()
eq(db.vendor[10], 140, "a merchant's price is learned for the sort alone")
eq(refreshes, before + 1, "and the list sorts again")
eq(first(), false, "by the new price")
db.craftingSort = "kind"
offers = { { link = "item:10", price = 90, numAvailable = -1 } }
events.MERCHANT_SHOW()
eq(db.vendor[10], 140, "nothing is learned while nothing uses a price")
recipeList.enabled = false
eq(list.order({}), nil, "with Recipe List off the order is Blizzard's")
