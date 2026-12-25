-- What puts the Settings pages back to what's saved (Settings.lua's S.bind, S.refreshAll): each
-- function once, however many modules it follows. Which page shows is frame code, for the client.
local T = ...
local eq = T.eq
local Client = assert(loadfile("tests/lib/client.lua"))()

local ns, _, broken = T.Whole(function(env)
    Client.New(env, T.env)
end)
eq(table.concat(broken, "\n  "), "", "settingspage: every file loads")
local S = ns.SettingsUI

local results, page = 0, 0
local function search() results = results + 1 end
local function one() page = page + 1 end

S.bind("WorldMap", search, true)
S.bind("ChatText", search, true)
eq(results, 0, "settingspage: rows still being made aren't refreshed as they're bound")
S.bind("WorldMap", one)
eq(page, 1, "settingspage: anything else is, at once")

S.refreshAll()
eq(results, 1, "settingspage: one function that follows two modules runs once")
eq(page, 2, "settingspage: and so does each other one")

S.unbind("WorldMap", search)
S.refreshAll()
eq(results, 2, "settingspage: it still runs for the module it's left with")
S.unbind("ChatText", search)
S.refreshAll()
eq(results, 2, "settingspage: and no more once it follows none")
