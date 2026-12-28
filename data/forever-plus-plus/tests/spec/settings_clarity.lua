local T = ...
local eq = T.eq
local count, opened, visible = 0, 0, false
local ns, env, broken = T.Whole(function(e)
    e.CharacterFrame = { ToggleTokenFrame = function() opened = opened + 1 end }
    e.TokenFrame = { IsVisible = function() return visible end }
    e.C_CurrencyInfo = { GetCurrencyListSize = function() return count end }
    e.ChatFrame1 = {}
end)
assert(#broken == 0, table.concat(broken))
ns.JoinParts()
local model = ns.SettingsModel
local currency = ns.modules.CurrencyBar
local action = currency.actions[1]
eq(action.available(), false, "empty Currency tab")
action.fn()
eq(opened, 0, "no empty tab opened")
count = 1
eq(action.available(), true, "native list available")
action.fn()
visible = true
action.fn()
eq(opened, 1, "already visible tab stays open")
eq(model.Option(currency, "currencies").section, ns.L.CURRENCYBAR_BAR, "watched currencies on bar")
eq(model.Option(currency, "perHour").section, ns.L.CURRENCYBAR_TOOLTIP, "tooltip independent")
local loot = ns.modules.Loot
local width = model.Option(loot, "width")
loot.db = { chatDock = "top", width = 300 }
loot.partsByKey.lootLog.db = loot.db
eq(width.available(), false, "top takes chat width")
loot.db.chatDock = "right"
eq(width.available(), true, "right takes custom width")
loot.db.chatDock = "top"
env.ChatFrame1 = false -- mask the fallback frame stub
eq(width.available(), true, "no chat frame uses custom width")
eq(loot.db.width, 300, "docking preserves custom width")
local tools = ns.modules.Tooltips
tools.db = { itemBorder = true, iconsBorder = true }
eq(ns.ItemTooltip.BorderEnabled(), false, "border owner off")
tools.enabled = true
eq(ns.ItemTooltip.BorderEnabled(), true, "border available")
tools.db.itemBorder = false
eq(ns.ItemTooltip.BorderEnabled(), false, "item border off")
tools.db.itemBorder, tools.db.iconsBorder = true, false
eq(ns.ItemTooltip.BorderEnabled(), false, "border's part off")
for _, m in pairs(ns.modules) do
    for _, row in ipairs(model.Notices(m)) do
        if row.goTo then
            eq(model.Option(ns.modules[row.goTo.module], row.goTo.key) ~= nil, true, "link from " .. m.name)
            if row.option then
                eq(model.Option(m, row.option) ~= nil, true, "link beside " .. row.option)
            end
        end
    end
end
