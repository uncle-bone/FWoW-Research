-- Lifecycle: every module, with every part of it on, turns on and off and on and off again in the
-- whole addon (tests/lib/client.lua), alone. AGENTS.md: a module turns on and off live, and one
-- that's off costs nothing. So neither may error, and once it's off no frame may listen for an
-- event or run each frame, and no timer may be left, that wasn't before. The second time on may
-- add no hook and make no frame: what the first made is used again, since neither can be undone.
local T = ...
local eq = T.eq
local Client = assert(loadfile("tests/lib/client.lua"))()

local client
local ns, _, broken = T.Whole(function(env)
    client = Client.New(env, T.env)
end)
eq(table.concat(broken, "\n  "), "", "lifecycle: every file loads")
ns.Start()
client.Wait(60)
eq(table.concat(client.errors, "\n  "), "", "lifecycle: the addon starts with every module off")

-- What stays on for the session once its module has been on, by what it is and the Lib file that
-- asked for it, each with why.
local STAYS = {
    ["LOADING_SCREEN_DISABLED StatusBars.lua"] = "puts Blizzard's divider lines back once Solid Bar is off",
    ["wait MapPins.lua"] = "one hook on the world map for every layer of icons, whichever is on",
}

-- Waits for an addon to load share one event (Lib/AddOns.lua), so each is kept here by itself.
local waits = {}
do
    local AddOns = ns.AddOns
    local whenLoaded, cancel = AddOns.WhenLoaded, AddOns.Cancel
    function AddOns.WhenLoaded(name, fn)
        waits[fn] = waits[fn] or { key = fn, from = client.Where(), wait = name }
        return whenLoaded(name, fn)
    end
    function AddOns.Cancel(name, fn)
        waits[fn] = nil
        return cancel(name, fn)
    end
end

-- Everything that costs something now: events, OnUpdates, timers, and waits for an addon.
local function costs()
    local found = {}
    for _, one in ipairs(client.Listening()) do
        if not one.from:find("AddOns.lua", 1, true) then
            found[#found + 1] = one
        end
    end
    for _, one in pairs(waits) do
        found[#found + 1] = one
    end
    return found
end

local function stays(one)
    local what = one.wait and "wait" or type(one.key) == "string" and one.key:match("^%S+") or "timer"
    for file in one.from:gmatch("[%w_]+%.lua") do
        if STAYS[what .. " " .. file] then
            return true
        end
    end
    return false
end

-- What `now` has that `before` doesn't.
local function added(now, before)
    local had, new = {}, {}
    for _, one in ipairs(before) do
        had[one.key] = true
    end
    for _, one in ipairs(now) do
        if not had[one.key] and not stays(one) then
            local what = one.wait and "waiting for " .. one.wait .. " from "
                or type(one.key) == "string" and one.key .. " from " or ""
            new[#new + 1] = what .. one.from
        end
    end
    table.sort(new)
    return new
end

-- A loop that never ends against a stand-in that never says so stops the check, not the run.
local function set(name, on)
    debug.sethook(function() error("ran too long", 2) end, "", 2e7)
    ns.SetEnabled(name, on)
    debug.sethook()
end

local tried, parts = 0, 0
for _, name in ipairs(ns.order) do
    local module = ns.modules[name]
    if not (module.alwaysOn or module.unavailable or module.locked) then
        tried = tried + 1
        for _, part in ipairs(module.parts or {}) do
            local value = true
            for _, choice in ipairs(part.dropdown and part.choices or {}) do
                if value == true and choice[1] ~= "off" then
                    value = choice[1]
                end
            end
            ns.SetOption(name, part.key, value)
        end
        client.errors = {}
        local problems, before = {}, costs()
        local frames, hooks
        for round = 1, 2 do
            set(name, true)
            client.Wait(1)
            if not module.enabled then
                problems[#problems + 1] = "didn't turn on"
            end
            for _, part in ipairs(round == 1 and module.parts or {}) do
                parts = parts + (part.enabled and 1 or 0)
            end
            if round == 2 then
                if client.frames ~= frames then
                    problems[#problems + 1] = (client.frames - frames) .. " more frames the second time on"
                end
                if client.hooks ~= hooks then
                    problems[#problems + 1] = (client.hooks - hooks) .. " more hooks the second time on, the last from " .. tostring(client.lastHook)
                end
            end
            set(name, false)
            for _ = 1, 5 do
                client.Wait(60) -- what was already on its way
            end
            frames, hooks = client.frames, client.hooks
            for _, line in ipairs(added(costs(), before)) do
                problems[#problems + 1] = "off, still " .. line
            end
        end
        for _, why in ipairs(client.errors) do
            problems[#problems + 1] = why
        end
        eq(table.concat(problems, "\n  "), "", "lifecycle: " .. name .. " on and off twice")
    end
end
eq(tried > 50, true, "lifecycle: the modules are found")
eq(parts > 100, true, "lifecycle: and their parts turn on")
