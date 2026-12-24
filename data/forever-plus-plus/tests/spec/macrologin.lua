-- Smart Macros at login: a macro we made before is waited for while the game's list loads, and made
-- again only once the list has had its time (Macros.lua, SETTLE).
local T = ...
local eq = T.eq
local c = T.Core()
local ns = c.ns
ns.Print = function() end
local NAME = "Focus - F++"
local body, made = nil, 0
ns.ActionButtons = {
    Marks = function() return { HideAll = function() end } end,
    Each = function() end,
    Watch = function() end,
}
Constants = { MacroConsts = { MAX_ACCOUNT_MACROS = 120 } }
GetNumMacros = function() return body and 1 or 0, 0 end
GetMacroInfo = function() return NAME, 1, body end
GetMacroIndexByName = function() return body and 1 or 0 end
GetMacroBody = function() return body end
CreateMacro = function(_, _, text) body, made = text, made + 1 return 1 end
EditMacro = function(_, _, _, text) body = text end
local clock = 0 -- moved with c.wait
GetTime = function() return clock end
local function wait(seconds)
    clock = clock + seconds
    c.wait(seconds)
end
local plainFrame = CreateFrame
CreateFrame = function(kind, frameName, ...)
    if frameName ~= "ForeverPlusPlusFocusMarkButton" then
        return plainFrame(kind, frameName, ...)
    end
    return { Hide = function() end, RegisterForClicks = function() end, SetAttribute = function() end }
end
T.load("Locales/enUS/Character", ns)
T.load("Lib/Providers", ns)
T.load("Modules/Character/Macros/Macros", ns)
T.load("Modules/Character/Macros/Focus", ns)
c.Login()
local macros = ns.modules.Macros
SlashCmdList.FOREVERPLUSPLUS("set Macros enabled on")
ns.PartControl(macros, "focusMark").Set(true)
macros.db.managed[NAME] = "what we wrote last time"
c.fire("PLAYER_ENTERING_WORLD")
wait(1)
eq(made, 0, "not made again while the list loads")
eq(macros.db.managed[NAME], "what we wrote last time", "and still known as ours")
body = "what we wrote last time\n"
c.fire("UPDATE_MACROS")
c.wait(0)
eq(made, 0, "once it's there, it isn't made again")
eq(body:match("!%d"), "!8", "but updated")
body = nil
c.fire("UPDATE_MACROS")
c.wait(0)
eq(made, 0, "missing again, still within the wait")
wait(6)
c.wait(0)
eq(made, 1, "made again after it")
