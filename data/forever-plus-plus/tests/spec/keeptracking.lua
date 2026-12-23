-- Gathering's real Keep Tracking On part through /fpp, events, and Core's clock.
local T = ...
local c, eq = T.Core(), T.eq
local ns = c.ns
ns.Data, ns.Instances = T.ns.Data, T.ns.Instances
local kind, active, busy, tick, check
local casts, writes, running = 0, 0, 0
local minerals, herbs = ns.Data.Spell("FIND_MINERALS"), ns.Data.Spell("FIND_HERBS")
local spells = { minerals, herbs, 1494 } -- Track Beasts

IsInInstance = function() return kind ~= nil, kind end
ns.Units = { PlayerBusy = function() return busy end }
ns.MinimapPins = { EachTracking = function(fn)
    for i, id in ipairs(spells) do
        fn({ spellID = id, active = active == id }, i)
    end
end }
C_Minimap = { SetTracking = function(i, on)
    eq(on, true, "never clear tracking")
    casts, active = casts + 1, spells[i]
end }
local newTimer = C_Timer.NewTimer
C_Timer.NewTimer = function(seconds, fn)
    check = fn
    return newTimer(seconds, fn)
end
C_Timer.NewTicker = function(_, fn)
    tick, running = fn, running + 1
    return { Cancel = function() running = running - 1 end }
end
c.cvars.Sound_EnableSFX = "1"
local set = C_CVar.SetCVar
C_CVar.SetCVar = function(...)
    writes = writes + 1
    return set(...)
end
T.load("Locales/enUS/Automation", ns)
T.load("Modules/Character/Gathering/Gathering", ns)
T.load("Modules/Character/Gathering/KeepTracking", ns)
ns.Print = function() end
kind = "pvp"
c.Login()
local fpp = SlashCmdList.FOREVERPLUSPLUS
local pause = "toggle Gathering pauseInBattlegrounds"
c.wait(1)
eq(active, minerals, "default still reapplies in a battleground")
fpp("toggle Gathering swap")
fpp("toggle Gathering muteSwap")
tick()
eq(active, herbs, "default still swaps")
eq(writes, 2, "mutes then restores")
local oldTick, oldCheck = tick, check
fpp(pause)
eq(running, 0, "pause mid-match cancels the ticker")
eq(active, herbs, "keeps the current spell")
tick() -- already dispatched
fpp("set Gathering track minerals")
c.fire("PLAYER_ALIVE")
c.fire("PLAYER_UNGHOST")
c.wait(3)
eq(casts, 2, "no forced switch or swap")
eq(writes, 2, "no sound change")
fpp("set Gathering track both")
active = spells[3]
c.fire("MINIMAP_UPDATE_TRACKING")
kind = nil
c.fire("PLAYER_ENTERING_WORLD")
c.fire("PLAYER_ENTERING_WORLD")
active = minerals
oldTick()
active = nil
oldCheck()
eq(casts, 2, "cancelled callbacks cannot act on the new watch")
active = spells[3]
c.wait(1)
tick()
eq(active, spells[3], "manual tracking survives exit")
eq(running, 1, "one ticker after exit")
active, busy = nil, "dead"
c.wait(2)
kind, busy = "pvp", nil
c.wait(2) -- retry before the zone event
eq(casts, 2, "retry checks the new instance")
eq(running, 0, "retry stops swapping too")
c.fire("PLAYER_ENTERING_WORLD")
c.fire("PLAYER_UNGHOST")
c.wait(2)
eq(active, nil, "no reapply on resurrection")
fpp(pause)
c.wait(1)
eq(active, spells[3], "unpausing restores the last manual choice")
fpp(pause)
fpp("set Gathering track both")
active = minerals
kind = "arena"
c.fire("PLAYER_ENTERING_WORLD")
tick()
eq(active, herbs, "arena still swaps")
kind = "pvp"
tick() -- before the zone event
eq(active, herbs, "queued swap checks the instance")
eq(writes, 4, "only the arena swap muted sound")
fpp("toggle Gathering keepTracking")
kind = nil
c.fire("PLAYER_ENTERING_WORLD")
c.wait(2)
eq(running, 0, "exit leaves the disabled part off")
active = nil
fpp("toggle Gathering keepTracking")
c.wait(1)
eq(active, spells[3], "outside, reapply works when the part is back on")
fpp("toggle Gathering")
eq(running, 0, "disabling Gathering cancels the ticker")
active = nil
c.fire("PLAYER_ENTERING_WORLD")
c.wait(3)
eq(active, nil, "disabled Gathering does not reapply")

-- Track changed while paused: applied on leaving, even with Turn Back On off.
kind, active = "pvp", minerals
fpp("toggle Gathering")
fpp("toggle Gathering reapply")
c.fire("PLAYER_ENTERING_WORLD")
fpp("set Gathering track herbs")
c.wait(3)
eq(active, minerals, "nothing changes in the battleground")
kind = nil
c.fire("PLAYER_ENTERING_WORLD")
c.wait(2)
eq(active, herbs, "the choice made while paused applies on leaving")
