-- Auto Screenshot's Reputation: a shot for reaching Friendly or better, whichever of the standing
-- and the faction the client's language names first.
local T = ...
local eq = T.eq

local function shotsIn(formatString)
    local asked = 0
    local ns, _, broken = T.Whole(function(e)
        e.FACTION_STANDING_CHANGED = formatString
        for i, name in ipairs({ "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly" }) do
            e["FACTION_STANDING_LABEL" .. i], e["FACTION_STANDING_LABEL" .. i .. "_FEMALE"] = name, name
        end
    end, function(path, whole, loaded)
        if path ~= "Modules/Automation/AutoScreenshot.lua" then return end
        if loaded == nil then
            whole.realTimer = whole.Frames.Timer
            whole.Frames.Timer = function()
                return { IsPending = function() return false end, Cancel = function() end,
                    Start = function() asked = asked + 1 end }
            end
        else
            whole.Frames.Timer = whole.realTimer
        end
    end)
    eq(#broken, 0, "screenshot: the whole addon loads")
    local module = ns.modules.AutoScreenshot
    module.enabled, module.db = true, module.defaults
    local onSystem
    for _, while_ in ipairs(module.whiles) do
        if while_.when == "reputation" then
            onSystem = while_.events.CHAT_MSG_SYSTEM
        end
    end
    return function(text)
        asked = 0
        onSystem("CHAT_MSG_SYSTEM", text)
        return asked
    end
end

local english = shotsIn("You are now %s with %s.")
eq(english("You are now Friendly with Argent Dawn."), 1, "screenshot: Friendly is worth a shot")
eq(english("You are now Neutral with Argent Dawn."), 0, "screenshot: Neutral isn't")
eq(english("You are now rested."), 0, "screenshot: nor is another line")
local german = shotsIn("Die Fraktion %2$s ist Euch jetzt '%1$s'.")
eq(german("Die Fraktion Argent Dawn ist Euch jetzt 'Friendly'."), 1, "screenshot: with the faction named first")
eq(german("Die Fraktion Argent Dawn ist Euch jetzt 'Hostile'."), 0, "screenshot: a step down still isn't")
