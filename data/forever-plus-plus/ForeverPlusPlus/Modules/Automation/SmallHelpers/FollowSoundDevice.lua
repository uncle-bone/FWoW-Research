-- Small Helpers' Follow Sound Device (a module of its own, KeepAudioSynced, up to 1.10.0): when the
-- computer's default sound device changes, restart the game's sound so it plays on the new device.
--
-- The game can keep the same list of drivers when Windows switches between two devices
-- that stay plugged in. Listen for SOUND_DEVICE_UPDATE and both output events Blizzard's
-- voice settings use. After startup, even an unchanged list can mean a new default.
-- Some switches only change the device flagged isSystemDefault. Check that ID occasionally
-- while following System Default, without restarting sound just because a timer ran.
--
-- Settle a burst once. Ignore notifications from our own restart, and wait out cinematics,
-- movies and loading screens because a restart interrupts the sound that's playing.
--
-- Following the system's default only means something while the game's Output Device is System
-- Default (Sound_OutputDriverIndex 0); set to a named device, the game stays on that one. That
-- setting is the player's, so a notice says so, with a button, instead of changing it.
local _, ns = ...

local ipairs, type, tostring, sort, concat = ipairs, type, tostring, table.sort, table.concat
local format = string.format
local GetTime = GetTime
local C_CVar = C_CVar
local GetOutputs = C_VoiceChat and C_VoiceChat.GetAvailableOutputDevices
local RestartSoundSystem = Sound_GameSystem_RestartSoundSystem
local GetNumOutputDrivers = Sound_GameSystem_GetNumOutputDrivers
local GetOutputDriverName = Sound_GameSystem_GetOutputDriverNameByIndex

local L = ns.L

local CVAR = "Sound_OutputDriverIndex"
local SYSTEM_DEFAULT = "0"
local DEVICES_EVENT = "VOICE_CHAT_OUTPUT_DEVICES_UPDATED"
local ACTIVE_EVENT = "VOICE_CHAT_ACTIVE_OUTPUT_DEVICE_UPDATED"
local SOUND_EVENT = "SOUND_DEVICE_UPDATE"
-- Windows reports a headset as several devices. Settle these events together and check
-- the default ID separately every few seconds in case the events never come.
local SETTLE, POLL = 1, 3
-- Ignore restart echoes for 5 seconds. During startup only act on a confirmed change.
local COOLDOWN, WARMUP = 5, 15

local module = ns.modules.SmallHelpers:NewPart({
    key = "followSoundDevice", name = L.FOLLOWSOUNDDEVICE_TITLE, description = L.KEEPAUDIOSYNCED_DESC,
    section = L.FOLLOWSOUNDDEVICE_TITLE,
}, {
    soundDeviceLog = false,
})
module.added = "1.10.0"

module:AddOptions({
    { key = "soundDeviceLog", name = L.KEEPAUDIOSYNCED_LOG, description = L.KEEPAUDIOSYNCED_LOG_DESC,
        debug = true, debugSection = L.DEBUG_SECTION_LOGGING, added = "2.0.0" },
})

local function log(text, ...)
    if module.db.soundDeviceLog then
        ns.Print(format(L.KEEPAUDIOSYNCED_LOG_LINE, GetTime(), format(text, ...)))
    end
end

function module:IsAvailable()
    if RestartSoundSystem == nil or C_CVar.GetCVar(CVAR) == nil then
        return false
    end
    return GetOutputs ~= nil or ns.HasEvent(SOUND_EVENT) or ns.HasEvent(DEVICES_EVENT) or ns.HasEvent(ACTIVE_EVENT)
end

local function onSystemDefault()
    return C_CVar.GetCVar(CVAR) == SYSTEM_DEFAULT
end

-- A missing list or a list without a default tells us nothing about a switch.
local function defaultID(devices)
    if type(devices) == "table" then
        for _, device in ipairs(devices) do
            if type(device) == "table" and device.isSystemDefault then
                return device.deviceID
            end
        end
    end
end

-- Only build and sort the full list on startup and when settling a change.
local function deviceList()
    local devices = GetOutputs and GetOutputs()
    if type(devices) ~= "table" then
        return nil
    end
    local parts = {}
    for _, device in ipairs(devices) do
        if type(device) == "table" then
            parts[#parts + 1] = tostring(device.deviceID) .. (device.isSystemDefault and "*" or "")
        end
    end
    sort(parts)
    return concat(parts, "\n"), defaultID(devices)
end

-- The game's own output devices as one string, in the game's order, or nil when it can't say.
local function driverList()
    if not GetNumOutputDrivers or not GetOutputDriverName then
        return nil
    end
    local count = GetNumOutputDrivers()
    if type(count) ~= "number" then
        return nil
    end
    local parts = {}
    for index = 0, count - 1 do
        parts[#parts + 1] = tostring(GetOutputDriverName(index))
    end
    return concat(parts, "\n")
end

-- The lists the game's sound last followed.
local lastDevices, lastDrivers, lastDefault
local poll = ns.Frames.Timer(module)
local enabledAt, restartedAt = 0, nil
local busy = { cinematic = false, movie = false, loading = false }
local pending = false
local following
-- Which events the burst being settled held.
local heard = {}

local function isBusy()
    return busy.cinematic or busy.movie or busy.loading
end

local function doRestart()
    if isBusy() then
        pending = true
        log(L.KEEPAUDIOSYNCED_LOG_WAITING)
        return
    end
    pending = false
    if not onSystemDefault() then
        log(L.KEEPAUDIOSYNCED_LOG_NOT_DEFAULT, tostring(C_CVar.GetCVar(CVAR)))
        return
    end
    restartedAt = GetTime()
    log(L.KEEPAUDIOSYNCED_LOG_RESTART)
    RestartSoundSystem()
end

-- Whether a list differs from the one before it. A list that only now exists is the one the game
-- started on, not a change.
local function differs(before, now)
    return before ~= nil and now ~= nil and before ~= now
end

local function coolingDown()
    return restartedAt and GetTime() - restartedAt <= COOLDOWN
end

local function takeEvents()
    local sound, voice, active = heard[SOUND_EVENT], heard[DEVICES_EVENT], heard[ACTIVE_EVENT]
    heard[SOUND_EVENT], heard[DEVICES_EVENT], heard[ACTIVE_EVENT] = nil, nil, nil
    return sound, voice, active
end

local settled, cancel = ns.Frames.Coalesce(function()
    local sound, voice, active = takeEvents()
    local devices, id = deviceList()
    local drivers = driverList()
    local moved = differs(lastDefault, id)
    local changed = moved or differs(lastDevices, devices) or differs(lastDrivers, drivers)
    lastDevices, lastDrivers = devices or lastDevices, drivers or lastDrivers
    log(L.KEEPAUDIOSYNCED_LOG_EVENTS, tostring(sound or false), tostring(voice or false),
        tostring(active or false), tostring(changed), tostring(devices ~= nil), tostring(drivers ~= nil))
    if coolingDown() then
        -- Keep the previous default. The next check catches a real second switch if it lasts.
        log(L.KEEPAUDIOSYNCED_LOG_OWN)
        return
    end
    lastDefault = id or lastDefault
    if not (sound or voice or active or moved) then
        -- The default changed back while the timer's observation was settling.
        log(L.KEEPAUDIOSYNCED_LOG_SAME)
    elseif not changed and GetTime() - enabledAt <= WARMUP then
        log(L.KEEPAUDIOSYNCED_LOG_WARMUP)
    else
        doRestart()
    end
end, SETTLE, module)

local function onEvent(event)
    -- A notification near the end of the cooldown could settle after it expires.
    if coolingDown() then
        log(L.KEEPAUDIOSYNCED_LOG_ECHO, event)
        return
    end
    heard[event] = true
    settled()
end

local function checkDefault()
    if not onSystemDefault() then
        following = false
        return
    end
    if not coolingDown() then
        local id = defaultID(GetOutputs())
        if differs(lastDefault, id) then
            log(L.KEEPAUDIOSYNCED_LOG_POLL)
            settled()
        elseif id then
            lastDefault = id
        end
    end
    poll:Start(POLL, checkDefault)
end

-- Refresh the baseline only when the player actually changes between a named driver
-- and System Default. Repeated CVAR_UPDATE messages must not swallow a pending switch.
local function syncOutput()
    local follow = onSystemDefault()
    if following == follow then return end
    following = follow
    cancel()
    poll:Cancel()
    pending = false
    takeEvents()
    if follow then
        lastDevices, lastDefault = deviceList()
        lastDrivers = driverList()
        if GetOutputs then poll:Start(POLL, checkDefault) end
    end
end

module.notice = {
    text = L.KEEPAUDIOSYNCED_NOT_DEFAULT,
    description = L.KEEPAUDIOSYNCED_NOT_DEFAULT_DESC,
    button = L.KEEPAUDIOSYNCED_USE_DEFAULT,
    fn = function()
        ns.CVars.Apply(CVAR, SYSTEM_DEFAULT, function(ok)
            if ok and module.enabled then syncOutput() end
        end)
    end,
    -- A part's notice shows only while the part is on.
    shown = function()
        return C_CVar.GetCVar(CVAR) ~= nil and not onSystemDefault()
    end,
}

local function setBusy(kind, on)
    busy[kind] = on
    if not on and pending then
        doRestart()
    end
end

-- A movie, by Blizzard's window for one: STOP_MOVIE is the server asking for it to stop, and one
-- that ends by itself, is skipped, or can't play only hides the window (MovieFrameMixin).
local function movieShown() setBusy("movie", true) end
local function movieHidden() setBusy("movie", false) end

function module:OnEnable()
    enabledAt, restartedAt = GetTime(), nil
    syncOutput()
    for _, event in ipairs({ DEVICES_EVENT, ACTIVE_EVENT, SOUND_EVENT }) do
        if ns.HasEvent(event) then
            self:On(event, onEvent)
        end
    end
    self:On("CINEMATIC_START", function() setBusy("cinematic", true) end)
    self:On("CINEMATIC_STOP", function() setBusy("cinematic", false) end)
    if MovieFrame then
        self:HookScript(MovieFrame, "OnShow", movieShown)
        self:HookScript(MovieFrame, "OnHide", movieHidden)
    else
        self:On("PLAY_MOVIE", movieShown)
        self:On("STOP_MOVIE", movieHidden)
    end
    self:On("LOADING_SCREEN_ENABLED", function() setBusy("loading", true) end)
    self:On("LOADING_SCREEN_DISABLED", function() setBusy("loading", false) end)
    -- The notice follows the Output Device as the player changes it.
    self:On("CVAR_UPDATE", function(_, name)
        if name == CVAR then
            syncOutput()
            if ns.RefreshSetting then ns.RefreshSetting(module.name) end
        end
    end)
end

function module:OnDisable()
    following, pending = nil, false
    lastDevices, lastDrivers, lastDefault = nil, nil, nil
    busy.cinematic, busy.movie, busy.loading = false, false, false
end
