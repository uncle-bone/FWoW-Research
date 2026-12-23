-- Smart Buff's binding and saved macro are separate destinations for the same commands.
local T = ...
local eq = T.eq
local ns, env = T.Whole()
local macros = ns.modules.Macros
local part = macros.partsByKey.smartBuff
local internal = macros.internal
local binding = "CLICK ForeverPlusPlusSmartBuffKeyButton:LeftButton"
local xml = T.Read(T.ROOT .. "Bindings.xml")
eq(xml:find('<Binding name="' .. binding .. '" category="BINDING_HEADER_FOREVERPLUSPLUS"/>', 1, true) ~= nil,
    true, "binding has no default key")
eq(env["BINDING_NAME_" .. binding], ns.L.MACROS_SMARTBUFF, "localized binding")
eq(internal.buffBinding, binding, "the reminder reads the registered binding")

macros.db = setmetatable({}, { __index = macros.defaults })
part.db = macros.db
eq(macros.db.smartBuffKeyOnly, false, "existing profiles still use the macro")
local pickup
for _, action in ipairs(macros.actions) do
    if action.name == ns.L.MACROS_SMARTBUFF_PICKUP then
        pickup = action
    end
end
local picked, saved = 0, {}
internal.Pickup = function() picked = picked + 1 end
internal.Write = function(name, text)
    saved[name] = text
    return true
end
macros.db.smartBuffKey = false
eq(internal.WriteBuff("/cast Test"), true, "turning off Key Label leaves the macro active")
eq(saved[ns.L.MACROS_SMARTBUFF_MACRO], "/cast Test", "normal macro name and body")
eq(pickup.shown(macros.db), true, "normal pickup available")
pickup.fn()
eq(picked, 1, "normal pickup runs")
macros.db.smartBuffKeyOnly = true
eq(pickup.shown(macros.db), false, "no pickup in key mode")
pickup.fn()
eq(picked, 1, "a stale pickup cannot make a macro")

local option
for _, row in ipairs(macros.options) do
    if row.key == "smartBuffKeyOnly" then option = row end
end
macros.db.enabled, macros.db.smartBuff = false, false
eq(ns.SettingsUI.optionLive(macros, option), true, "can select Key Only before macro creation")
ns.RefreshSetting = function() end
ns.SettingsUI.setOption(macros, option, true)
eq(macros.db.enabled or macros.db.smartBuff, false, "preparing the output activates nothing")
eq(saved[ns.L.MACROS_SMARTBUFF_MACRO], "/cast Test", "preparing the output writes nothing")
