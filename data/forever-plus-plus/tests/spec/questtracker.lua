-- Quest Tracker's changes to the watch list: Sort Quests against a client that keeps, changes, or
-- refuses the order it's given, and Hide Completed Quests with quests the player tracks by hand.
-- The real file in the whole addon, on a made-up quest log and watch list.
local T = ...
local eq = T.eq

local log = {} -- quest IDs in the log's order
local quests = {} -- quest ID -> { level, complete }
local watches = {} -- the tracked quests, in the tracker's order
local toTop = true -- where the client puts a quest that's tracked
local heard -- what hears QUEST_WATCH_LIST_CHANGED
local after, waiting = {}, {} -- C_Timer.After's functions, and the delayed calls asked for
local afterAdd -- called after each quest tracked

local function placeOf(questID)
    for i, id in ipairs(watches) do
        if id == questID then return i end
    end
end

local ns, _, broken = T.Whole(function(e)
    e.C_Timer.After = function(_, fn) after[#after + 1] = fn end
    e.C_QuestLog = {
        GetNumQuestLogEntries = function() return #log, #log end,
        GetInfo = function(i) return { questID = log[i], isHeader = false, level = quests[log[i]].level } end,
        GetLogIndexForQuestID = function(id)
            for i, other in ipairs(log) do
                if other == id then return i end
            end
        end,
        IsComplete = function(id) return quests[id].complete end,
        GetNumQuestWatches = function() return #watches end,
        GetQuestIDForQuestWatchIndex = function(i) return watches[i] end,
        RemoveQuestWatch = function(id)
            local place = placeOf(id)
            if place then
                table.remove(watches, place)
                if heard then heard(nil, id, false) end
            end
        end,
        AddQuestWatch = function(id)
            if not placeOf(id) then
                table.insert(watches, toTop and 1 or #watches + 1, id)
                if heard then heard(nil, id, true) end
                if afterAdd then afterAdd(id) end
            end
        end,
    }
    e.C_SuperTrack = { GetSuperTrackedQuestID = function() return 0 end }
end, function(path, whole, loaded)
    if path ~= "Modules/Quests/QuestTracker/QuestTracker.lua" then return end
    if loaded == nil then
        whole.realCoalesce = whole.Frames.Coalesce
        whole.Frames.Coalesce = function(fn)
            return function() waiting[fn] = true end
        end
    else
        whole.Frames.Coalesce = whole.realCoalesce
    end
end)
assert(#broken == 0, table.concat(broken))

local module = ns.modules.QuestTracker
module.enabled, module.db = true, module.defaults
local events = {} -- the option an event is heard for -> its handlers
for _, one in ipairs(module.whiles) do
    if one.events.ZONE_CHANGED_NEW_AREA and type(one.when) == "function" then
        events.sort = one.events
    elseif one.when == "completed" then
        events.completed = one.events
    end
end

-- Runs what waits, a frame at a time, until nothing does (or 20 frames, for one that never ends).
local function settle()
    for frame = 1, 20 do
        if next(waiting) == nil and #after == 0 then return frame end
        local calls, timers = waiting, after
        waiting, after = {}, {}
        for fn in pairs(calls) do fn() end
        for _, fn in ipairs(timers) do fn() end
    end
    return nil
end
local function tracked()
    return table.concat(watches, " ")
end
local function sorted()
    events.sort.QUEST_LOG_UPDATE()
    settle()
    return tracked()
end

-- Sort Quests --------------------------------------------------------------------------------------

for id = 1, 9 do
    quests[id] = { level = id * 10 }
    log[id] = id
end
module.db.sort = "low"

-- A quest untracked just as the first sort is checked says nothing about where quests go.
watches = { 3, 1, 2 }
events.sort.QUEST_LOG_UPDATE()
local calls = waiting
waiting = {}
for fn in pairs(calls) do fn() end
eq(tracked(), "1 2 3", "sort: lowest first")
table.remove(watches, 2)
settle()
watches = { 3, 1, 2 }
eq(sorted(), "1 2 3", "sort: and still sorts after a quest went before the check")

-- The game's own sort just after ours, now and then.
for _ = 1, 5 do
    watches = { 3, 1, 2 }
    events.sort.QUEST_LOG_UPDATE()
    calls, waiting = waiting, {}
    for fn in pairs(calls) do fn() end
    watches = { 2, 3, 1 }
    settle()
    eq(tracked(), "1 2 3", "sort: put right after the game's own sort")
end

-- A client that never keeps the order is left alone after a few tries.
afterAdd = function() table.sort(watches, function(a, b) return a > b end) end
watches = { 3, 1, 2 }
events.sort.QUEST_LOG_UPDATE()
eq(settle() ~= nil, true, "sort: gives up in the end")
afterAdd = nil
watches = { 3, 1, 2 }
eq(sorted(), "3 1 2", "sort: and stays so")
module.db.sort = "off"

-- Hide Completed Quests ----------------------------------------------------------------------------

module.db.completed = true
heard = events.completed.QUEST_WATCH_LIST_CHANGED
local function update()
    events.completed.QUEST_LOG_UPDATE()
    settle()
    return tracked()
end
watches = { 1, 2, 3 }
eq(update(), "1 2 3", "completed: nothing to hide")
quests[2].complete = true
eq(update(), "1 3", "completed: untracked once it's ready")
local function track(id)
    table.insert(watches, 1, id)
    heard(nil, id, true)
    return update()
end
eq(track(2), "2 1 3", "completed: tracked again by hand, it stays")
quests[5].complete = true
update()
eq(track(5), "5 2 1 3", "completed: one that was ready before it was ever tracked, too")
quests[6] = { level = 60, complete = true }
log[6] = nil
for i = 7, 9 do log[i] = nil end
update()
log[6] = 6
eq(track(6), "5 2 1 3", "completed: one ready as it's accepted, which the game tracks, doesn't")
quests[5].complete = false
eq(update(), "5 2 1 3", "completed: one undone stays tracked")
quests[2].complete, quests[6].complete = false, false
eq(update(), "6 5 2 1 3", "completed: and one that was hidden comes back")
