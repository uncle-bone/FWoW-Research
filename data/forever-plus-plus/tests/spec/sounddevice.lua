-- Follow Sound Device with two outputs that stay connected. Exercise the part's real event
-- registrations, timers, and cancellation without touching the host's audio settings.
local T = ...
local c = T.Core()
local ns, eq = c.ns, T.eq
local list = "VOICE_CHAT_OUTPUT_DEVICES_UPDATED"
local active = "VOICE_CHAT_ACTIVE_OUTPUT_DEVICE_UPDATED"
local sound = "SOUND_DEVICE_UPDATE"
local driver = "Sound_OutputDriverIndex"
local restarts, reads, missing = 0, 0, false
local headphones = { deviceID = "headphones", isSystemDefault = true }
local speakers = { deviceID = "speakers", isSystemDefault = false }
local devices = { headphones, speakers }

local function wait(seconds)
    for _ = 1, seconds do
        T.game.now = T.game.now + 1
        c.wait(1)
    end
end

c.cvars[driver] = "0"
C_VoiceChat = { GetAvailableOutputDevices = function()
    reads = reads + 1
    if not missing then return devices end
end }
Sound_GameSystem_GetNumOutputDrivers = function() return 3 end
Sound_GameSystem_GetOutputDriverNameByIndex = function(i)
    return ({ [0] = "System Default", "Headphones", "Speakers" })[i]
end
Sound_GameSystem_RestartSoundSystem = function()
    restarts = restarts + 1
    c.fire(sound) -- a restart may produce its own notifications
    c.fire(active)
end

T.load("Locales/enUS/System", ns)
T.load("Modules/Automation/SmallHelpers/SmallHelpers", ns)
T.load("Modules/Automation/SmallHelpers/FollowSoundDevice", ns)
ns.JoinParts()
c.Login()
eq(c.registered(active), true, "listen for active output changes")
c.fire(list)
c.fire(sound)
wait(16)
eq(restarts, 0, "login notifications and a stable default do not restart sound")

-- On some clients the default entry stays the same even as the OS redirects it.
c.fire(list)
c.fire(list)
wait(1)
eq(restarts, 1, "an output list event alone is enough with unchanged names and IDs")
wait(7)
eq(restarts, 1, "ignore the restart's own notifications")
c.fire(active)
wait(7)
eq(restarts, 2, "active output event alone with unchanged devices")
c.fire(sound)
c.fire(list)
c.fire(active)
wait(7)
eq(restarts, 3, "one restart for a burst")

headphones.isSystemDefault, speakers.isSystemDefault = false, true
wait(7)
eq(restarts, 4, "catch a changed default ID with no device event")
devices = { speakers, headphones }
wait(10)
eq(restarts, 4, "no restart for polling or reordering")
missing = true
wait(7)
missing = false
wait(7)
eq(restarts, 4, "a missing list coming back is not a switch")

c.fire("CINEMATIC_START")
c.fire("LOADING_SCREEN_ENABLED")
c.fire(list)
wait(2)
c.fire("CINEMATIC_STOP")
eq(restarts, 4, "still loading")
c.fire("LOADING_SCREEN_DISABLED")
eq(restarts, 5, "restart once after both end")
wait(7)
c.cvars[driver] = "2"
c.fire("CVAR_UPDATE", driver, "2")
local before = reads
headphones.isSystemDefault, speakers.isSystemDefault = true, false
wait(8)
eq(reads, before, "no polling on a named device")
c.fire(active)
c.fire(sound)
wait(7)
eq(restarts, 5, "leave a named output alone")
eq(c.cvars[driver], "2", "never force the game to System Default")

c.cvars[driver] = "0"
c.fire("CVAR_UPDATE", driver, "0")
wait(7)
eq(restarts, 5, "take a fresh baseline on return to System Default")
headphones.isSystemDefault, speakers.isSystemDefault = false, true
wait(7)
eq(restarts, 6, "resume checking after the player restores System Default")
c.fire(list)
ns.SetOption("SmallHelpers", "followSoundDevice", false)
before = reads
wait(12)
eq(reads, before, "disable cancels both the queued burst and the periodic check")
eq(c.registered(active), false, "disable removes the active output listener")
eq(restarts, 6, "no restart while disabled")

ns.SetOption("SmallHelpers", "followSoundDevice", true)
wait(16)
eq(restarts, 6, "re-enable establishes a fresh baseline")
c.fire(sound)
wait(1)
eq(restarts, 7, "sound event alone still works")
wait(5)
c.fire(active)
wait(2)
eq(restarts, 7, "a notification received during cooldown stays ignored after settling")
headphones.isSystemDefault, speakers.isSystemDefault = true, false
c.fire(list)
wait(1)
eq(restarts, 8, "first real switch")
headphones.isSystemDefault, speakers.isSystemDefault = false, true
c.fire(active)
wait(3)
eq(restarts, 8, "do not restart repeatedly during cooldown")
wait(7)
eq(restarts, 9, "catch a second lasting switch after cooldown")
c.fire("PLAY_MOVIE")
c.fire(active)
wait(2)
c.cvars[driver] = "1"
c.fire("CVAR_UPDATE", driver, "1")
c.fire("STOP_MOVIE")
wait(7)
eq(restarts, 9, "a named output cancels the deferred restart")

-- The notice sets the CVar itself. The client need not send CVAR_UPDATE for it.
local part = ns.modules.SmallHelpers.partsByKey.followSoundDevice
part.notice.fn()
eq(c.cvars[driver], "0", "use System Default only when asked")
headphones.isSystemDefault, speakers.isSystemDefault = true, false
wait(11)
eq(restarts, 10, "the notice resumes default checks")
missing = true
c.fire(list)
c.fire("CVAR_UPDATE", driver, "0")
wait(7)
eq(restarts, 11, "an event works without a list and survives a repeated CVar update")
missing = false
ns.SetOption("SmallHelpers", "followSoundDevice", false)
ns.SetOption("SmallHelpers", "followSoundDevice", true)
headphones.isSystemDefault, speakers.isSystemDefault = false, true
c.fire(list)
wait(2)
eq(restarts, 12, "a confirmed switch during startup is not discarded")

-- With Blizzard's movie window there, a movie lasts as long as the window shows, whether or not
-- STOP_MOVIE ever comes.
do
    local scripts = {}
    MovieFrame = { HookScript = function(_, script, fn) scripts[script] = fn end }
    missing = false
    wait(20)
    c.ns.SetEnabled("SmallHelpers", false)
    c.ns.SetEnabled("SmallHelpers", true)
    wait(20)
    local before = restarts
    scripts.OnShow(MovieFrame)
    c.fire(active)
    wait(3)
    eq(restarts, before, "no restart while a movie plays")
    scripts.OnHide(MovieFrame)
    wait(1)
    eq(restarts, before + 1, "a movie that ends by itself lets the restart through")
    MovieFrame = nil
end
