-- Quest Nameplates where the client keeps a creature's tooltip from addons, as it does in dungeons
-- (xh43k's report: no icon on Dire Maul's ogres). The quest log still says whether the creature is
-- part of a quest, so the icon shows without its count.
local T = ...
local eq = T.eq

-- A secret value: anything but handing it on is an error, as in the client.
local function refuse() error("a secret value was used", 2) end
local SECRET = setmetatable({}, { __index = refuse, __concat = refuse, __lt = refuse, __le = refuse,
    __call = refuse, __len = refuse })
local NAME, TITLE, OBJECTIVE, PLAYER = 2, 17, 8, 18 -- Enum.TooltipDataLineType

local lines, related, enemy, guid = {}, false, true, "Creature-0-1-429-0-11441-0000000001"
local boxes = {}

local ns, _, broken = T.Whole(function(env, stub)
    env.issecretvalue = function(value) return rawequal(value, SECRET) end
    env.CreateFrame = function(_, _, parent)
        local box = { shown = true }
        function box:Show() self.shown = true end
        function box:Hide() self.shown = false end
        function box:CreateTexture()
            return setmetatable({ SetAtlas = function(_, atlas) box.atlas = atlas end }, { __index = stub })
        end
        function box:CreateFontString()
            return setmetatable({
                SetText = function(_, text) box.label = text end,
                GetStringWidth = function() return 10 end,
                GetStringHeight = function() return 10 end,
            }, { __index = stub })
        end
        if type(parent) == "table" then
            boxes[parent] = box
        end
        return setmetatable(box, { __index = stub })
    end
    env.Enum = setmetatable({ TooltipDataLineType = { UnitName = NAME, QuestTitle = TITLE,
        QuestObjective = OBJECTIVE, QuestPlayer = PLAYER } }, { __index = stub })
    env.C_TooltipInfo = { GetUnit = function() return { lines = lines } end }
    env.C_QuestLog = {
        GetNumQuestLogEntries = function() return 1 end,
        GetInfo = function() return { questID = 7441 } end,
        GetQuestIDForLogIndex = function() return 7441 end,
        GetQuestObjectives = function()
            return { { text = "0/25 Ogre Warbeads", type = "item", numFulfilled = 0, numRequired = 25 } }
        end,
        UnitIsRelatedToActiveQuest = function() return related end,
    }
    env.UnitIsPlayer = function() return false end
    env.UnitCanAttack = function() return enemy end
    env.UnitGUID = function() return guid end
    env.UnitName = function() return "Tester" end
end)
assert(#broken == 0, table.concat(broken))

local part = ns.modules.Nameplates.partsByKey.quests
local handlers
ns.Nameplates.Register = function(_, given) handlers = given end
ns.Nameplates.Parts = function(frame) return { container = frame } end
ns.QuestieDB.OnReady = function() end
part.On = function() end
part.db = { questProgress = "count", questParty = "combined", questCompleted = true,
    questCompletedCount = true, questDrops = true, questIcon = "type", questSide = "left",
    questSize = 90, questSpacing = 8, questColor = "gold", questOutline = "global",
    questSmooth = "global" }
part.enabled = true
part:OnEnable()

local function line(kind, text)
    return { type = kind, leftText = text }
end
local function tooltip(name, title, objective)
    return { line(NAME, name), line(0, name), line(TITLE, title), line(OBJECTIVE, objective) }
end
-- What a plate shows after it's looked at: the icon's atlas and the count, or false.
local function look(frame)
    handlers.OnAdded("nameplate1", frame)
    local box = boxes[frame]
    return box and box.shown and box.atlas .. "|" .. box.label or false
end
local BARE, COUNTED = "QuestObjective|", "Crosshair_Pickup_32|0/25"
local OPEN = tooltip("Gordok Brute", "Falrin's Vendetta", "0/25 Ogre Warbeads")
local SHUT = tooltip(SECRET, SECRET, SECRET)

lines, related = OPEN, true
eq(look({}), COUNTED, "questplates: a tooltip that reads gives the objective's icon and count")

-- A dungeon: every line's text is secret from the start.
lines, guid = SHUT, SECRET
local ogre = {}
eq(look(ogre), BARE, "questplates: a secret tooltip on a quest's creature gives the icon alone")
related = false
eq(look(ogre), false, "questplates: the icon goes once the quest log says it's no longer needed")
eq(look({}), false, "questplates: a secret tooltip on any other creature gives nothing")
related = SECRET
eq(look({}), false, "questplates: a secret answer gives nothing")
related, enemy = true, false
eq(look({}), false, "questplates: nor does one that can't be attacked")
enemy = true
lines = { line(SECRET, SECRET), line(SECRET, SECRET) }
eq(look({}), BARE, "questplates: the lines' kinds can be secret too")
part.db.questIcon = "exclamation"
eq(look({}), "QuestNormal|", "questplates: the exclamation mark stands in for it")
part.db.questIcon = "type"

-- Only the name is secret: the objective still reads.
lines = tooltip(SECRET, "Falrin's Vendetta", "0/25 Ogre Warbeads")
eq(look({}), COUNTED, "questplates: a secret name alone keeps the count")

-- A fight in the open: what was read before it stays.
lines, guid = OPEN, "Creature-0-1-429-0-11441-0000000001"
local seen, stranger = {}, {}
look(seen)
lines, related = { line(NAME, "Wolf") }, false
look(stranger)
lines, related, guid = SHUT, false, SECRET
eq(look(seen), COUNTED, "questplates: a count read before the fight stays through it")
related = true
eq(look(stranger), false, "questplates: a creature read as no quest's stays bare through it")

-- The plate goes to another creature.
handlers.OnRemoved("nameplate1", seen)
eq(look(seen), BARE, "questplates: a plate used again starts over")
