-- Smart Buff's binding and saved macro are separate destinations for the same commands.
local T = ...
local eq = T.eq
local ns, env = T.Whole()
local module = ns.modules.SmartBuff
local internal, macros = module.internal, module.macros
local binding = "CLICK ForeverPlusPlusSmartBuffKeyButton:LeftButton"
local xml = T.Read(T.ROOT .. "Bindings.xml")
eq(xml:find('<Binding name="' .. binding .. '" category="BINDING_HEADER_FOREVERPLUSPLUS"/>', 1, true) ~= nil,
    true, "binding has no default key")
eq(env["BINDING_NAME_" .. binding], ns.L.SMARTBUFF_TITLE, "localized binding")
eq(internal.buffBinding, binding, "the reminder reads the registered binding")

module.db = setmetatable({}, { __index = module.defaults })
eq(module.db.smartBuffKeyOnly, false, "existing profiles still use the macro")
local pickup
for _, action in ipairs(module.actions) do
    if action.name == ns.L.SMARTBUFF_PICKUP then
        pickup = action
    end
end
local picked, saved = 0, {}
macros.Pickup = function() picked = picked + 1 end
macros.Write = function(name, text)
    saved[name] = text
    return true
end
module.db.smartBuffKey = false
eq(internal.WriteBuff("/cast Test"), true, "turning off Key Label leaves the macro active")
eq(saved[ns.L.SMARTBUFF_MACRO], "/cast Test", "normal macro name and body")
eq(pickup.shown(module.db), true, "normal pickup available")
pickup.fn()
eq(picked, 1, "normal pickup runs")
module.db.smartBuffKeyOnly = true
eq(pickup.shown(module.db), false, "no pickup in key mode")
pickup.fn()
eq(picked, 1, "a stale pickup cannot make a macro")

local option
for _, row in ipairs(module.options) do
    if row.key == "smartBuffKeyOnly" then option = row end
end
module.db.enabled = false
eq(ns.SettingsUI.optionLive(module, option), true, "can select Key Only before macro creation")
ns.RefreshSetting = function() end
ns.SettingsUI.setOption(module, option, true)
eq(module.db.enabled, false, "preparing the output activates nothing")
eq(saved[ns.L.SMARTBUFF_MACRO], "/cast Test", "preparing the output writes nothing")
