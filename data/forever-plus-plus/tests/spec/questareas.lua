-- Quest Pins' objective dots as the quest log changes (Modules/Quests/QuestPins/Objectives.lua): a
-- count alone keeps the dots and gives their tooltips the new words, and anything that decides a dot
-- makes them again. The real file in the whole addon, on stand-in layers; QuestieDB's answers are
-- made up here.
local T = ...
local eq, same = T.eq, T.same

local fill, find, logChanged, turn
local drawn, miniDrawn, tooltips = 0, 0, 0
local mapShown, selected, level, watched = true, 0, 30, {}
local over -- the pin the tooltip is on
local log, quests = {}, {} -- the quest log's quest IDs in order, and each one's state

local addon = T.Whole(function(e)
    e.GameTooltip = { IsOwned = function(_, pin) return pin.id == over end }
    e.C_Map = { GetMapInfo = function() return { mapType = 3 } end }
    e.C_SuperTrack = { GetSuperTrackedQuestID = function() return selected end }
    e.GetQuestDifficultyColor = function(of) return { r = of - level, g = 0, b = 0 } end
    e.C_QuestLog = {
        GetNumQuestLogEntries = function() return #log end,
        GetInfo = function(i) return { questID = log[i], isHeader = false, isHidden = false } end,
        GetTitleForQuestID = function(id) return quests[id].title end,
        GetQuestDifficultyLevel = function(id) return quests[id].level end,
        IsComplete = function(id) return quests[id].ready end,
        GetNumQuestWatches = function() return #watched end,
        GetQuestIDForQuestWatchIndex = function(i) return watched[i] end,
    }
end, function(path, a, loaded)
    if path ~= "Modules/Quests/QuestPins/Objectives.lua" then return end
    local new, newLayer, coalesce = a.MapPins.New, a.MinimapPins.NewLayer, a.Frames.Coalesce
    if loaded == nil then
        turn = { new, newLayer, coalesce }
        a.MapPins.New = function(fn)
            fill = fn
            return { Enable = function() end, Disable = function() end,
                Refresh = function() drawn = drawn + 1 end,
                RefreshTooltip = function() tooltips = tooltips + 1 end }
        end
        a.MinimapPins.NewLayer = function(_, def)
            find = def.find
            return { Set = function() end, Refresh = function() miniDrawn = miniDrawn + 1 end }
        end
        a.Frames.Coalesce = function(fn)
            logChanged = fn
            return fn
        end
    else
        a.MapPins.New, a.MinimapPins.NewLayer, a.Frames.Coalesce = turn[1], turn[2], turn[3]
    end
end)
local parent = addon.modules.QuestPins
local part
for _, one in ipairs(parent.parts) do
    if one.key == "objectiveAreas" then part = one end
end
part.enabled, part.db = true, parent.defaults
part.db.areasGroup = "off"
addon.WorldMap.Get = function() return { IsShown = function() return mapShown end } end
addon.Keys.Detail = function() return false end

-- Each quest has two objectives, a creature on either side of the map.
local Q = addon.QuestieDB
local questie = true
Q.IsReady = function() return questie end
Q.Quest = function(id) return { id = id, name = "Name " .. id, level = 30, objectives = {} } end
Q.QuestSpots = function(id)
    return {
        { uiMapID = 1411, x = id / 100, y = 0.1, kind = "kill", objective = 1, source = "npc", id = 1, name = "Boar" },
        { uiMapID = 1411, x = id / 100, y = 0.2, kind = "kill", objective = 2, source = "npc", id = 2, name = "Wolf" },
        id == 6 and { uiMapID = 1411, x = 0.06, y = 0.3, kind = "extra", extra = 1, name = "Horn", text = "Horn" }
            or nil,
    }
end
Q.LogObjectives = function(id)
    local out = {}
    for i, one in ipairs(quests[id].goals) do
        out[i] = { text = one.text, finished = one.finished }
    end
    return out
end
local hornDone
Q.FinishedObjectives = function(id, entries)
    local out = {}
    for i, entry in pairs(entries) do
        out[i] = entry.finished and true or nil
    end
    return out, id == 6 and hornDone and { true } or {}
end

local function quest(id)
    quests[id] = { title = "Quest " .. id, level = 30, goals = { { text = "Boar: 1/9" }, { text = "Wolf: 1/9" } } }
    return id
end
log = { quest(1), quest(2) }

-- What the open map has on it: drawn anew only when the layer was asked to, as the real one is.
local pins, minis = {}, {}
local function draw()
    pins, minis = {}, {}
    fill(1411, function(x, y, info) pins[#pins + 1] = { x = x, y = y, info = info } end)
    find({ mapID = 1411 }, function(dot, x, y) minis[#minis + 1] = { x = x, y = y, dot = dot } end)
end
local function shown()
    local out = {}
    for i, pin in ipairs(pins) do
        local info = pin.info
        local first = info.lines(info)[1]
        out[i] = ("%.2f,%.1f %s %s"):format(pin.x, pin.y, info.title[1], type(first) == "table" and first[1] or first)
    end
    return out
end
-- The log changes: whether the dots were made again, and then drawn as the real layers would.
local function update()
    local before, small = drawn, miniDrawn
    logChanged()
    eq(drawn - before, miniDrawn - small, "areas: the map and the minimap go together")
    if drawn > before then
        draw()
    end
    return drawn > before
end
draw()
local ALL = { "0.01,0.1 [30] Quest 1 Boar: 1/9", "0.01,0.2 [30] Quest 1 Wolf: 1/9",
    "0.02,0.1 [30] Quest 2 Boar: 1/9", "0.02,0.2 [30] Quest 2 Wolf: 1/9" }
same(shown(), ALL, "areas: a dot for each spawn")
eq(#minis, 4, "areas: and on the minimap")

-- Only words change.
eq(update(), false, "areas: nothing changed, nothing drawn")
quests[1].goals[1].text = "Boar: 2/9"
eq(update(), false, "areas: a count alone draws nothing")
eq(shown()[1], "0.01,0.1 [30] Quest 1 Boar: 2/9", "areas: and the dot's tooltip has the new count")
eq(tooltips, 2, "areas: the open tooltip is asked to show it")
level = 32
update()
eq(pins[1].info.title[2].r, -2, "areas: a level gained colors the titles again")
quests[2].title = nil
eq(update(), false, "areas: a title the game doesn't have")
eq(shown()[3], "0.02,0.1 [30] Name 2 Boar: 1/9", "areas: is QuestieDB's")
quests[2].title = "Quest 2"
update()
eq(shown()[3], "0.02,0.1 [30] Quest 2 Boar: 1/9", "areas: until the game has it")
quests[1].goals = {}
eq(update(), false, "areas: objectives not there yet")
eq(shown()[1], "0.01,0.1 [30] Quest 1 Boar", "areas: are told by what's there")
quest(1)
update()
same(shown(), ALL, "areas: and by the log once it has them")

-- What decides a dot.
quests[1].goals[2].finished = true
eq(update(), true, "areas: an objective finished")
eq(#pins .. #minis, "33", "areas: takes its dots away")
quests[1].goals[2].finished = false
eq(update(), true, "areas: and one undone")
same(shown(), ALL, "areas: puts them back")
log = { 2, 1 }
eq(update(), true, "areas: the log's order is each quest's color")
log = { 1, 2, quest(4) }
eq(update(), true, "areas: a quest accepted")
eq(#pins, 6, "areas: has its dots")
log = { 1, 2 }
eq(update(), true, "areas: a quest abandoned")
log = { 1, quest(5) }
eq(update(), true, "areas: one for another")
eq(shown()[3], "0.05,0.1 [30] Quest 5 Boar: 1/9", "areas: shows the new one's")
quests[5].ready = true
eq(update(), true, "areas: a quest ready to hand in")
eq(#pins, 2, "areas: has none")
log = { quest(6) }
update()
eq(#pins, 3, "areas: what a quest has you do besides its objectives")
hornDone = true
eq(update(), true, "areas: done with the objective it's for")
eq(#pins, 2, "areas: takes its dot away")
log = { 1, 2 }
update()

-- Show For: the watch list and the selected quest.
part.db.areasQuests = "tracked"
part:OnOptionChanged()
draw()
eq(#pins, 0, "areas: nothing tracked")
watched = { 2 }
eq(update(), true, "areas: a quest tracked")
eq(shown()[1], "0.02,0.1 [30] Quest 2 Boar: 1/9", "areas: shows it")
part.db.areasQuests = "selected"
selected = 1
part:OnOptionChanged()
draw()
selected = 2
eq(update(), true, "areas: another quest selected")
eq(shown()[1], "0.02,0.1 [30] Quest 2 Boar: 1/9", "areas: shows that one")
part.db.areasQuests = "all"
part:OnOptionChanged()
draw()
part.db.areasKills = false
part:OnOptionChanged()
draw()
eq(#pins, 0, "areas: an option makes them again")
part.db.areasKills = true
part:OnOptionChanged()
draw()

-- QuestieDB gone and back, and a map nobody looks at.
questie = false
eq(update(), true, "areas: QuestieDB turned off")
eq(#pins, 0, "areas: no dots")
questie = true
eq(update(), true, "areas: and on")
same(shown(), ALL, "areas: they're back")
mapShown = false
quests[1].goals[1].finished = true
logChanged()
draw()
eq(#pins, 3, "areas: a change while the map is closed is there as it opens")
part.db.areasMinimap = true
eq(update(), false, "areas: the minimap keeps its dots with the map closed")
quests[1].goals[1].finished = false
eq(update(), true, "areas: until one changes")
eq(#minis, 4, "areas: and then has them all")
part:OnDisable()
quests[1].goals[1].finished = true
draw()
eq(#minis, 3, "areas: turned off and on, the log is read anew")

-- The real layer's half: the tooltip of the pin the mouse is on shows again, and no other's.
local told = {}
addon.MapTooltip.Show = function(pin, title, lines) told[#told + 1] = pin.id .. title .. lines[1] end
local count = 1
local layer = addon.MapPins.New(function() end)
local info = { title = "Quest ", lines = function() return { count .. "/9" } end }
layer.pins, layer.count = { { id = 1, info = info }, { id = 2, info = info }, { id = 3 } }, 2
layer:RefreshTooltip()
eq(#told, 0, "tooltip: none of ours is open")
over, count = 2, 2
layer:RefreshTooltip()
same(told, { "2Quest 2/9" }, "tooltip: the open one is written again")
