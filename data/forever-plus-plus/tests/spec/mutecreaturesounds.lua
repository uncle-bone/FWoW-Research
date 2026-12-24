-- Small Helpers: only mute the chosen creature sound files, and put them back on every way out.
local T = ...
local eq, same = T.eq, T.same
local calls = {}
local function mute(id) calls[#calls + 1] = id end
local function unmute(id) calls[#calls + 1] = -id end

local function login(start, stop, db)
    MuteSoundFile, UnmuteSoundFile = start, stop
    local c = T.Core()
    for _, path in ipairs({ "Locales/enUS/Automation", "Data/CreatureSounds", "Lib/GameData",
        "Modules/Automation/SmallHelpers/SmallHelpers", "Modules/Automation/SmallHelpers/MuteCreatureSounds" }) do
        T.load(path, c.ns)
    end
    c.Login(db)
    return c
end

local c = login(mute, unmute)
local core = c.ns
local function choose(value)
    if value ~= "off" then
        core.SetOption("SmallHelpers", "mutedCreatures", value)
    end
    core.SetOption("SmallHelpers", "muteCreatureSounds", value ~= "off")
end

eq(core.modules.SmallHelpers.db.muteCreatureSounds, false, "creatures: starts off")
eq(#calls, 0, "creatures: leave existing mutes alone at login")
choose("mechanostrider")
choose("mechanostrider")
choose("both")
choose("succubus")
choose("off")
same(calls, { 555124, 561144, -555124, -561144 }, "creatures: only the files that changed")

calls = {}
choose("succubus")
core.SetEnabled("SmallHelpers", false)
choose("mechanostrider")
same(calls, { 561144, -561144 }, "creatures: disabling releases the mute, changes while off do nothing")
core.SetEnabled("SmallHelpers", true)
core.ResetOption("SmallHelpers", "muteCreatureSounds")
same(calls, { 561144, -561144, 555124, -555124 }, "creatures: re-enable reads the choice, reset releases it")

calls = {}
choose("both")
choose("off")
table.sort(calls)
same(calls, { -561144, -555124, 555124, 561144 }, "creatures: both files restored when turned off")

-- A saved replacement must not be able to mute an unverified ID, even under Both.
calls = {}
core.db.gameData = { creatureSounds = { values = { mechanostrider = 567421 } } }
choose("both")
choose("off")
same(calls, { 561144, -561144 }, "creatures: ignore a substituted file, keep the other choice working")
core.db.gameData = nil

calls = {}
choose("succubus")
local other = core.Profiles.Create("Other")
core.Profiles.Switch(other)
core.Profiles.Switch("default")
same(calls, { 561144, -561144, 561144 }, "creatures: mutes follow the profile")
c.fire("PLAYER_LOGOUT")
eq(calls[4], -561144, "creatures: logout or reload releases the mute")
calls = {}
local reloaded = login(mute, unmute, core.db)
same(calls, { 561144 }, "creatures: login applies the saved choice")
reloaded.fire("PLAYER_LOGOUT")

calls = {}
for _, pair in ipairs({ { mute, nil }, { nil, unmute } }) do
    local without = login(pair[1], pair[2], core.db)
    eq(without.ns.PartOn(without.ns.modules.SmallHelpers, "muteCreatureSounds"), false,
        "creatures: unavailable without both APIs, even with a saved choice")
end
eq(#calls, 0, "creatures: missing API never leaves a one-way mute")
