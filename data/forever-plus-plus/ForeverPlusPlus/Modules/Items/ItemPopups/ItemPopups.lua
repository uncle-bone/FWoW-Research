-- Item Popups: answers the popups the game asks about an item, in parts: Easy Delete (DELETE typed
-- for you), Auto Confirm Enchants (an enchant that replaces one or binds the item), Auto Confirm
-- Equipping (an item that binds when it's worn), Auto Confirm Looting (one that binds when it's picked
-- up), and Auto Confirm Rolls (a Need or Greed roll on one of those). Each part is a file in this folder; they share
-- nothing but this page. All are off by default, so the module does nothing until one is ticked.
--
-- Up to 1.10.0 Easy Delete and Auto Confirm were modules of their own (EasyDelete, AutoConfirm).
-- Easy Delete went to Bags first (layout 36, Bags.lua), and Auto Confirm to an Enchanting module only
-- 2.0.0's test builds had (layout 24, below); both come here from there (layout 55). Equipping was
-- an option of Auto Confirm's.
local _, ns = ...

local L = ns.L
local Store = ns.Store

local module = ns.NewModule("ItemPopups", L.ITEMPOPUPS_DESC, {
    enabled = true,
})
module.title = L.ITEMPOPUPS_TITLE
module.group = "items"
-- No `added`: its parts are older than it.

-- Layout 24: Auto Confirm becomes a part of Enchanting, a module that's gone again.
Store.Move(24, function(root, db)
    Store.MergeParts(root, "Enchanting", {
        { old = "AutoConfirm", part = "autoConfirm", default = false,
            keys = { "replace", "bind", "tradeBind", "equipBind" } },
    }, db)
end)

-- Layout 55: the parts come here. Enchanting's other part, Quick Disenchant, goes to Bags
-- (Modules/Items/Bags/Bags.lua).
Store.MovePart(55, { from = "Enchanting", to = "ItemPopups", part = "equipBind", default = false,
    under = { part = "autoConfirm", default = false } })
Store.MovePart(55, { from = "Enchanting", to = "ItemPopups", part = "autoConfirm", default = false,
    keys = { "replace", "bind", "tradeBind" } })
Store.MovePart(55, { from = "Bags", to = "ItemPopups", part = "easyDelete", default = false,
    presets = { developer = true } })
Store.ModuleMoved("AutoConfirm", { module = "ItemPopups", part = "autoConfirm",
    title = "AUTOCONFIRM_ENCHANTS", description = "AUTOCONFIRM_DESC",
    options = { replace = "replace", bind = "bind", tradeBind = "tradeBind", equipBind = "equipBind" } })
Store.ModuleMoved("EasyDelete", { module = "ItemPopups", part = "easyDelete",
    title = "EASYDELETE_TITLE", description = "EASYDELETE_DESC" })
