-- A client quiet enough to turn modules on in, over the stand-in the whole addon loads against
-- (tests/lib/standin.lua): nobody's around, the bags are empty, and every window is closed. Its
-- frames keep their events and scripts, and its timers run on a clock a spec moves, so a spec can
-- ask what a module left behind. It says nothing about how anything looks, and an answer it gives
-- isn't the game's: what a module does in play still needs the live client.
local Client = {}

-- What a frame's getters answer, by name. The rest answer nil.
local NUMBERS = {
    GetWidth = 100, GetHeight = 20, GetScale = 1, GetEffectiveScale = 1, GetAlpha = 1, GetEffectiveAlpha = 1,
    GetStringWidth = 50, GetStringHeight = 12, GetUnboundedStringWidth = 50, GetNumPoints = 0, GetNumLines = 0,
    NumLines = 0, GetFrameLevel = 1, GetValue = 0, GetID = 1, GetNumMessages = 0, GetLeft = 0, GetRight = 100,
    GetTop = 100, GetBottom = 0, GetNumChildren = 0, GetNumRegions = 0, GetVerticalScroll = 0, GetZoom = 0,
    GetZoomLevels = 5, GetLineHeight = 12, GetSpacing = 0,
}
local function nothing() end

---Sets the client's globals in `env`, the addon's own environment. Call it from T.Whole's `before`.
---@param env table
---@param base table the spec's globals, which stay as they are
---@return table client
function Client.New(env, base)
    local client = { errors = {}, timers = {}, now = 0, frames = 0, hooks = 0 }
    local state = setmetatable({}, { __mode = "k" }) -- frame -> its events, scripts, and whether it's shown
    local made = {} -- every frame that ever had an event or a script
    local thing

    ---The lines of the addon behind what's happening now, to say what left something behind.
    ---@return string
    local function where()
        local lines = {}
        for line in debug.traceback("", 3):gmatch("[%w_%.]+/[%w_/]+%.lua:%d+") do
            if not line:find("tests/") and #lines < 4 then
                lines[#lines + 1] = line:match("[^/]+$")
            end
        end
        return table.concat(lines, " < ")
    end
    client.Where = where

    local function of(frame)
        local s = state[frame]
        if not s then
            s = { events = {}, scripts = {}, shown = true }
            state[frame] = s
            made[#made + 1] = frame
        end
        return s
    end

    local Frame = {}
    function Frame.RegisterEvent(frame, event) of(frame).events[event] = where() end
    function Frame.RegisterUnitEvent(frame, event) of(frame).events[event] = where() end
    function Frame.UnregisterEvent(frame, event) of(frame).events[event] = nil end
    function Frame.UnregisterAllEvents(frame) of(frame).events = {} end
    function Frame.IsEventRegistered(frame, event) return of(frame).events[event] ~= nil end
    function Frame.SetScript(frame, name, fn) of(frame).scripts[name] = fn end
    function Frame.GetScript(frame, name) return of(frame).scripts[name] end
    function Frame.HookScript() client.hooks = client.hooks + 1; client.lastHook = where() end
    function Frame.Show(frame) of(frame).shown = true end
    function Frame.Hide(frame) of(frame).shown = false end
    function Frame.SetShown(frame, shown) of(frame).shown = shown and true or false end
    function Frame.IsShown(frame) return of(frame).shown end
    function Frame.GetName() return "Frame" end
    function Frame.GetSize() return 100, 20 end
    function Frame.GetCenter() return 50, 10 end
    function Frame.GetFont() return "Fonts\\FRIZQT__.TTF", 12, "" end
    function Frame.GetTextColor() return 1, 1, 1, 1 end
    function Frame.GetVertexColor() return 1, 1, 1, 1 end
    function Frame.GetMinMaxValues() return 0, 1 end
    function Frame.GetTexCoord() return 0, 0, 0, 1, 1, 0, 1, 1 end
    -- Fields of Blizzard's frames that hold a number the addon counts with.
    Frame.maxIndex, Frame.pageNum, Frame.numViewableEvents, Frame.fromBlockOffsetY = 0, 1, 0, -10
    for name, value in pairs(NUMBERS) do
        Frame[name] = function() return value end
    end

    -- A frame, or anything else of Blizzard's: a field it doesn't have is another one, and calling
    -- one gives one back. A field made that way is kept beside it, so `pairs` doesn't find it.
    local fields = setmetatable({}, { __mode = "k" })
    local meta = {
        __index = function(self, key)
            local kept = fields[self]
            if not kept then
                kept = {}
                fields[self] = kept
            end
            local value = Frame[key]
            if value == nil then
                value = kept[key]
            end
            if value == nil then
                local name = tostring(key)
                if name:match("^Create%u") or name:match("^Get.*Texture$") or name:match("^Get.*FontString$") then
                    value = function() return thing() end
                elseif name:match("^Enumerate%u") then
                    value = function() return nothing end
                elseif name:match("^Get%u") or name:match("^Is%u") or name:match("^Has%u") or name:match("^Can%u") then
                    value = nothing
                else
                    value = thing()
                end
                kept[key] = value
            end
            return value
        end,
        __call = function() return thing() end,
        __concat = function(a, b)
            return (type(a) == "table" and "" or a) .. (type(b) == "table" and "" or b)
        end,
        __tostring = function() return "<frame>" end,
    }
    function thing() return setmetatable({}, meta) end

    env.CreateFrame = function()
        client.frames = client.frames + 1
        local frame = thing()
        of(frame)
        return frame
    end
    env.hooksecurefunc = function() client.hooks = client.hooks + 1; client.lastHook = where() end

    local function timer(again)
        return function(seconds, fn)
            local handle = { at = client.now + (tonumber(seconds) or 0), every = again and seconds or nil, fn = fn, where = where() }
            function handle:Cancel() self.cancelled = true end
            function handle:IsCancelled() return self.cancelled or false end
            client.timers[#client.timers + 1] = handle
            return handle
        end
    end
    env.C_Timer = { After = timer(false), NewTimer = timer(false), NewTicker = timer(true) }

    -- An error in the addon goes on client.errors, but one that stops a runaway loop goes on up.
    env.securecallfunction = function(fn, ...)
        local args, n = { ... }, select("#", ...)
        local result = { xpcall(function() return fn(unpack(args, 1, n)) end, function(why)
            local at = debug.traceback("", 2):match("ForeverPlusPlus/[^\n]+") or ""
            return tostring(why) .. " (" .. at .. ")"
        end) }
        if result[1] then
            return unpack(result, 2, table.maxn(result))
        end
        client.errors[#client.errors + 1] = result[2]
    end

    env.Enum = setmetatable({}, { __index = function(enum, name)
        local count = 0
        local values = setmetatable({}, { __index = function(list, key)
            count = count + 1
            rawset(list, key, count)
            return count
        end })
        rawset(enum, name, values)
        return values
    end })
    env.PAPERDOLL_SIDEBARS = setmetatable({}, { __index = function() return { name = "Tab" } end })
    env.GetTime = function() return client.now end
    env.GetMoney = function() return 0 end
    env.UnitLevel = function() return 30 end
    env.UnitClass = function() return "Mage", "MAGE", 8 end
    env.UnitName = function() return "Me" end
    env.UnitGUID = function() return "Player-1-A" end
    env.GetRealmName = function() return "Realm" end
    env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = nothing }
    env.C_CurveUtil = { CreateCurve = function() return thing() end, CreateColorCurve = function() return thing() end }
    env.C_CVar = { GetCVar = function() return "0" end, GetCVarBool = function() return false end,
        GetCVarDefault = function() return "0" end, SetCVar = function() return true end }
    env.C_AddOns = { GetAddOnMetadata = function() return "1.0.0" end, IsAddOnLoaded = function() return false, false end,
        GetNumAddOns = function() return 0 end, GetAddOnInfo = nothing, DoesAddOnExist = function() return false end }
    env.INBOXITEMS_TO_DISPLAY, env.ATTACHMENTS_MAX_RECEIVE = 7, 16
    env.UIErrorsFrame = thing()
    env.UIErrorsFrame:RegisterEvent("UI_ERROR_MESSAGE") -- which Blizzard's frame listens for
    env.SlashCmdList = {}
    env.UISpecialFrames = {}

    -- The rest, by how it's named: a question about the world is answered with nothing, how many
    -- with none, and anything else is Blizzard's own.
    local answers = { __index = function(self, key)
        local value = tostring(key):match("^GetNum") and function() return 0 end or nothing
        rawset(self, key, value)
        return value
    end }
    local index = getmetatable(env).__index
    getmetatable(env).__index = function(self, key)
        local value = base[key]
        if type(key) == "string" and key:match("^C_") then
            local set = setmetatable({}, answers)
            for name, fn in pairs(value or {}) do
                set[name] = fn
            end
            value = set
        elseif type(key) ~= "string" or value ~= nil then
            return index(self, key)
        elseif (tonumber(key:match("%d+$")) or 0) > 20 then
            return nil -- a numbered button past the last, so a loop over them ends
        elseif key:match("GetNum") then
            value = function() return 0 end
        elseif key:match("^Get%u") or key:match("^Is%u") or key:match("^Unit%u") or key:match("^Has%u")
            or key:match("^Can%u") then
            value = nothing
        elseif key:match("^NUM_") or key:match("^MAX_") then
            value = 2
        elseif key:match("%l") then
            value = thing()
        else
            return index(self, key)
        end
        rawset(self, key, value)
        return value
    end
    env.ForeverPlusPlusDB, env.ForeverPlusPlusCharDB, env.ForeverPlusPlusPlayersDB = {}, {}, {}

    ---Moves the clock on, running each timer that comes due once.
    ---@param seconds number
    function client.Wait(seconds)
        client.now = client.now + seconds
        local list = client.timers
        client.timers = {}
        for _, handle in ipairs(list) do
            if not handle.cancelled and handle.at <= client.now then
                env.securecallfunction(handle.fn, handle)
                handle.at = client.now + (handle.every or 0)
                handle.cancelled = handle.cancelled or not handle.every
            end
            if not handle.cancelled then
                client.timers[#client.timers + 1] = handle
            end
        end
    end

    ---Every event a frame listens for, every frame that's shown with an OnUpdate, and every timer
    ---still to run, each { key, from }: what it is, and the lines of the addon that asked for it.
    ---@return table[]
    function client.Listening()
        local found = {}
        for i, frame in ipairs(made) do
            local s = state[frame]
            for event, from in pairs(s.events) do
                found[#found + 1] = { key = event .. " on frame " .. i, from = from }
            end
            if s.shown and s.scripts.OnUpdate then
                found[#found + 1] = { key = "OnUpdate on frame " .. i, from = "" }
            end
        end
        for _, handle in ipairs(client.timers) do
            if not handle.cancelled then
                found[#found + 1] = { key = handle, from = "a timer from " .. handle.where }
            end
        end
        return found
    end

    return client
end

return Client
