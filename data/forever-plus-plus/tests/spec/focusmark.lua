-- Target Markers' Focus and Mark: its marker, the macro it writes, and its Pick Up action, with the game's
-- general macro slot and action bars stubbed. The client interprets the two commands.
local T = ...
local c = T.Core()
local ns = c.ns
ns.Print = function() end
local name, icon, body, picked
local writes, deletes = 0, 0
ns.ActionButtons = {
    Marks = function() return { HideAll = function() end } end,
    Each = function() end,
    Watch = function() end,
}
Constants = { MacroConsts = { MAX_ACCOUNT_MACROS = 120 } }
GetNumMacros = function() return name and 1 or 0, 0 end
GetMacroInfo = function() return name, icon, body end
GetMacroIndexByName = function(key) return key == name and 1 or 0 end
GetMacroBody = function() return body end
CreateMacro = function(key, texture, text)
    name, icon, body = key, texture, text
    writes = writes + 1
    return 1
end
EditMacro = function(_, _, texture, text)
    return CreateMacro(name, texture or icon, text)
end
DeleteMacro = function()
    name, body = nil, nil
    deletes = deletes + 1
end
PickupMacro = function(index) picked = index end
T.load("Locales/enUS/Character", ns)
T.load("Locales/enUS/Units", ns)
local key = {}
local plainFrame = CreateFrame
CreateFrame = function(kind, frameName, ...)
    if frameName ~= "ForeverPlusPlusFocusMarkButton" then
        return plainFrame(kind, frameName, ...)
    end
    return { Hide = function() end, RegisterForClicks = function() end,
        SetAttribute = function(_, name, value)
            assert(not c.inCombat, "secure button changed in combat")
            key[name] = value
        end }
end
T.load("Lib/Providers", ns)
T.load("Lib/Macros", ns)
T.load("Modules/Units/TargetMarkers/TargetMarkers", ns)
T.load("Modules/Units/TargetMarkers/FocusMark", ns)
c.Login()
local function selectMarker(value)
    if value ~= "off" then
        SlashCmdList.FOREVERPLUSPLUS("set TargetMarkers focusMarker " .. value)
    end
    SlashCmdList.FOREVERPLUSPLUS("set TargetMarkers focusMark " .. (value == "off" and "off" or "on"))
    c.wait(0)
end

SlashCmdList.FOREVERPLUSPLUS("set TargetMarkers enabled on")
c.wait(0)
T.eq(writes, 0, "enabling Target Markers alone leaves Focus and Mark off")
local markers = ns.modules.TargetMarkers
local control = ns.PartControl(markers, "focusMark")
T.eq(ns.Switch("TargetMarkers:focusMark"), control, "a switch like any other part")
control.Set(false)
T.eq(markers.db.enabled, false, "Off cannot start a module")
control.Set(true)
c.wait(0)
T.eq(writes, 0, "wait for the player's macros")
c.fire("PLAYER_ENTERING_WORLD")
c.wait(0)
T.eq(name, "Focus - F++", "general macro name")
markers.actions[1].fn()
T.eq(picked, 1, "Pick Up puts the macro on the cursor")
for i = 8, 1, -1 do
    selectMarker(tostring(i))
    T.eq(body, "/focus [@target,exists,nodead]\n/tm [@target,exists,nodead] !" .. i
        .. "; [@target,exists]; [@focus,exists] 0\n/clearfocus [@target,noexists]", "focus and mark, or clear both")
    T.eq(key.type == "macro" and key.macrotext, body, "the key does the same")
    T.eq(icon, 132212, "an icon a macro can have")
    c.fire("UPDATE_MACROS")
    c.wait(0)
end
T.eq(writes, 8, "own updates do not rewrite the macro")
c.inCombat = true
selectMarker("off")
selectMarker("6")
T.eq(writes, 8, "no edits in combat")
c.inCombat = false
c.fire("PLAYER_REGEN_ENABLED")
c.wait(0)
T.eq(deletes, 0, "turning back on in combat keeps the slot")
T.eq(body:match("!%d"), "!6", "last choice wins")
selectMarker("off")
T.eq(deletes, 0, "Off leaves the macro on the bar")
T.eq(body:match("!%d"), "!6", "Off preserves the last choice")
icon = "custom"
selectMarker("4")
T.eq(icon, "custom", "changing markers preserves the player's icon")
T.eq(body:match("!%d"), "!4", "re-enabling updates a managed macro")
body = "player edit"
ns.Frames.ErrorMessage = function() end
selectMarker("3")
T.eq(body, "player edit", "changing markers leaves edited macros alone")
T.eq(key.macrotext:match("!%d"), "!3", "but the key follows the marker")

-- The Minimap Button's submenu.
local binding = "CLICK ForeverPlusPlusFocusMarkButton:LeftButton"
T.eq(T.Read(T.ROOT .. "Bindings.xml"):find('"' .. binding .. '"', 1, true) ~= nil, true, "the binding is registered")
T.eq(_G["BINDING_NAME_" .. binding], ns.L.FOCUSMARK_TITLE, "and named")
local focus = ns.Providers.Get("focusMarker")
T.eq(focus.Picked(), "3", "the picked marker")
T.eq(#focus.choices, 9, "eight markers and Off")
focus.Pick("5")
c.wait(0)
T.eq(focus.Picked(), "5", "a pick is the option's")
T.eq(key.macrotext:match("!%d"), "!5", "and the key's")
c.inCombat = true
focus.Pick("off")
T.eq(key.macrotext:match("!%d"), "!5", "the key waits for combat to end")
c.inCombat = false
c.fire("PLAYER_REGEN_ENABLED")
c.wait(0)
T.eq(key.macrotext, nil, "Off clears the key")

-- Key Only: the key without a macro.
name, body = nil, nil
c.fire("UPDATE_MACROS")
SlashCmdList.FOREVERPLUSPLUS("set TargetMarkers focusMarkKeyOnly on")
selectMarker("7")
T.eq(name, nil, "Key Only makes no macro")
T.eq(key.macrotext:match("!%d"), "!7", "but arms the key")
SlashCmdList.FOREVERPLUSPLUS("set TargetMarkers focusMarkKeyOnly off")
c.wait(0)
T.eq(body and body:match("!%d"), "!7", "turned off, the macro is made")
SlashCmdList.FOREVERPLUSPLUS("set TargetMarkers enabled off")
T.eq(ns.Providers.Get("focusMarker"), nil, "nothing offered while Target Markers is off")
