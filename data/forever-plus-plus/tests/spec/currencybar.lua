-- Currency Bar: what its tooltip counts this session from, and Reset Session starting it over.
local T = ...
local eq = T.eq
local Client = assert(loadfile("tests/lib/client.lua"))()

local client
local money, honor, lines = 10000, 5, {}
local ns, _, broken = T.Whole(function(env)
    client = Client.New(env, T.env)
    env.GetMoney = function() return money end
    env.C_CurrencyInfo = {
        GetBackpackCurrencyInfo = function(index)
            return index == 1 and { currencyTypesID = 1, name = "Honor", quantity = honor, iconFileID = 2 } or nil
        end,
    }
    env.GameTooltip = {
        SetText = function() lines = {} end,
        AddLine = function() end,
        AddDoubleLine = function(_, left, right) lines[left:match("|t (.+)$") or left] = right end,
    }
end)
eq(table.concat(broken, "\n  "), "", "currencybar: every file loads")
ns.Start()

-- The tooltip's lines, taken from what the module puts on the bags' money.
local addLines
ns.BagMoney.SetLines = function(_, _, _, fn) addLines = fn end
local said
ns.Print = function(text) said = text end

local L, number = ns.L, ns.Text.Number
local function tooltip()
    addLines()
    return lines[L.CURRENCYBAR_SESSION], lines[L.CURRENCYBAR_PER_HOUR_LINE], lines.Honor
end
-- A value without its color.
local function plain(text)
    return text and (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

ns.SetOption("CurrencyBar", "tooltipOn", "bags")
ns.SetEnabled("CurrencyBar", true)
eq((tooltip()), "0", "currencybar: nothing gained as the session starts")

money, honor = 40000, 12
client.Wait(3600)
local change, rate, currency = tooltip()
eq(plain(change), "+" .. ns.Money(30000), "currencybar: the session's gold")
eq(plain(rate), "+" .. L.CURRENCYBAR_PER_HOUR_VALUE:format(ns.Money(30000)), "currencybar: and its gold per hour")
eq(plain(currency), number(12) .. "  +" .. number(7), "currencybar: and its currency")

ns.SetEnabled("CurrencyBar", false)
ns.SetEnabled("CurrencyBar", true)
eq(plain((tooltip())), "+" .. ns.Money(30000), "currencybar: turning it off and on keeps the session")

local reset
for _, action in ipairs(ns.modules.CurrencyBar.actions) do
    if action.name == L.CURRENCYBAR_RESET then
        reset = action
    end
end
reset.fn()
eq(said, L.CURRENCYBAR_RESET_DONE, "currencybar: Reset Session says so")
change, rate, currency = tooltip()
eq(change, "0", "currencybar: Reset Session starts the gold over")
eq(rate, nil, "currencybar: with no rate yet")
eq(currency, number(12), "currencybar: and the currency")

money, honor = 38000, 13
client.Wait(1800)
change, rate, currency = tooltip()
eq(plain(change), "-" .. ns.Money(2000), "currencybar: gold counts from the reset")
eq(plain(rate), "-" .. L.CURRENCYBAR_PER_HOUR_VALUE:format(ns.Money(4000)), "currencybar: and so does the rate")
eq(plain(currency), number(13) .. "  +" .. number(1), "currencybar: and the currency")
eq(table.concat(client.errors, "\n  "), "", "currencybar: no errors")
