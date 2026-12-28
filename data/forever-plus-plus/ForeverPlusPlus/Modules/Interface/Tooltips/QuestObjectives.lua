-- Tooltips' Quest Objectives: which quest lines the tooltips of players, NPCs, and objects show, their
-- counts at the right edge, and the chance a creature drops a quest's item.
local _, ns = ...

local type, setmetatable, ipairs, pairs = type, setmetatable, ipairs, pairs
local find, sub, format, match = string.find, string.sub, string.format, string.match
local Enum, UnitName, NORMAL_FONT_COLOR = Enum, UnitName, NORMAL_FONT_COLOR
local InCombatLockdown, C_QuestLog = InCombatLockdown, C_QuestLog

local L = ns.L
local readable = ns.IsReadable
local Units = ns.Units
local QuestieDB = ns.QuestieDB
local colorCode = ns.Colors.Code

local module = ns.modules.Tooltips:NewPart({
    key = "questObjectives", name = L.TOOLTIPS_QUESTS, description = L.TOOLTIPS_QUESTS_DESC,
    section = L.TOOLTIPS_QUESTS,
}, {
    questLines = "show", -- "show", "party" (other members' progress hidden), "units" (hidden on unit
    -- tooltips), "all" (and on objects)
    questCounts = false, -- a quest objective's count at the right edge
    dropChance = true, -- a quest item's drop chance after its objective line; needs QuestieDB
})
module.notice = QuestieDB.PermissionNotice("dropChance")

module:AddOptions({
    {
        key = "questLines", name = L.TOOLTIPS_QUEST_LINES, description = L.TOOLTIPS_QUEST_LINES_DESC,
        added = "1.2.1", changed = "2.0.0", -- Hide Group Progress
        choices = {
            { "show", L.TOOLTIPS_QUEST_LINES_SHOW },
            { "party", L.TOOLTIPS_QUEST_LINES_GROUP },
            { "units", L.TOOLTIPS_QUEST_LINES_UNITS },
            { "all", L.TOOLTIPS_QUEST_LINES_ALL },
        },
    },
    { key = "questCounts", name = L.TOOLTIPS_QUEST_COUNTS, description = L.TOOLTIPS_QUEST_COUNTS_DESC,
        added = "1.10.0" },
    { key = "dropChance", name = L.TOOLTIPS_DROP_CHANCE, description = L.TOOLTIPS_DROP_CHANCE_DESC,
        added = "1.9.0",
        available = function() return QuestieDB.IsReady() end,
        needs = format(L.SETTINGS_NEEDS_ADDON, "QuestieDB") },
})

-- Quest Lines: true leaves a quest line (its title, an objective, or whose they are in a group) out
-- of a unit's tooltip, or an object's too, as the tooltip is built. Idea from NoQuestTooltips and
-- cyberox's Hide Quest Tooltips. Only the tooltip skips them: the data keeps them, so what reads
-- it (Quest Nameplates, through C_TooltipInfo) still sees them. The tooltip's type is never secret,
-- since Blizzard keys its own callback tables by it.
local QUEST_LINES = { "QuestTitle", "QuestObjective", "QuestPlayer" }

-- Hide Group Progress: in a group, Blizzard writes each quest's lines as its title, then for each
-- member on it (the player too) a QuestPlayer line with the name and that member's objectives;
-- lines before any name are the player's. The player's own objectives stay, without the name
-- over them; another member's name and objectives go, and a quest with only others' lines goes
-- with its title. A line is told one at a time, so the tooltip's whole data is read once at its
-- first quest line, and kept by the data table, which Blizzard makes again each time it builds the
-- tooltip. A name that can't be read (secret) is taken as the player's, so nothing is lost.
local othersByData = setmetatable({}, { __mode = "k" }) -- tooltip data -> { line -> true } to leave out

-- Whether a QuestPlayer line names the player: the name, maybe with more after a space.
local function namesMe(text, me)
    return me and (text == me or sub(text, 1, #me + 1) == me .. " ")
end

local function othersLines(data)
    local skips = othersByData[data]
    if skips then
        return skips
    end
    skips = {}
    othersByData[data] = skips
    local types = Enum.TooltipDataLineType
    local me = UnitName("player")
    if not ns.IsText(me, true) then
        me = nil
    end
    local title, titleMine, named, mine = nil, false, false, true
    local function endQuest()
        if title and named and not titleMine then
            skips[title] = true
        end
    end
    for _, line in ipairs(type(data.lines) == "table" and data.lines or {}) do
        local kind, text = line.type, line.leftText
        kind = readable(kind) and kind or nil -- a line of a kind that can't be read is left as it is
        if kind == types.QuestTitle then
            endQuest()
            title, titleMine, named, mine = line, false, false, true
        elseif kind == types.QuestPlayer then
            if ns.IsText(text, true) then
                named = true
                mine = namesMe(text, me) and true or false
                skips[line] = true
            else
                mine = true
            end
        elseif kind == types.QuestObjective then
            if mine then
                titleMine = true
            else
                skips[line] = true
            end
        end
    end
    endQuest()
    return skips
end

local function skipQuestLine(tooltip, line)
    local mode = module.db.questLines
    if mode == "show" or not tooltip.GetProcessingTooltipInfo then
        return false
    end
    local info = tooltip:GetProcessingTooltipInfo()
    local data = info and info.tooltipData
    local kind = data and data.type
    local types = Enum.TooltipDataType
    if mode == "party" then
        return (kind == types.Unit or kind == types.Object) and type(line) == "table"
            and othersLines(data)[line] or false
    end
    return kind == types.Unit or (mode == "all" and kind == types.Object)
end

-- Drop Chance: a creature's quest objective line for an item it drops, "0/1 Intact Hailstrider
-- Beak", gets the chance it drops it after it, "(35%)" in gray. The chances are the QuestieDB
-- addon's, Classic's numbers from Wowhead and CMaNGOS rather than measured on Forever, so an
-- estimate. The line is found by the item's name in it: the quest log's item objectives a creature
-- drops, by the creature, from QuestieDB's lists.
local dropQuests = {} -- quest ID -> QuestieDB.QuestDrops, or false; kept, since a quest's items don't change
local dropsByNpc -- NPC ID -> a list of QuestDrops' items, for the quests in the log; nil when stale
local dropRates = {} -- item ID -> QuestieDB.DropRates, or false
local ratesRead -- the drop table has been read: its first read is a large one, kept out of combat

local function staleDrops()
    dropsByNpc = nil
end

local function npcDrops(npcID)
    if not dropsByNpc then
        dropsByNpc = {}
        if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
            for index = 1, (C_QuestLog.GetNumQuestLogEntries()) do
                local info = C_QuestLog.GetInfo(index)
                local questID = info and not info.isHeader and info.questID
                if type(questID) == "number" then
                    local drops = dropQuests[questID]
                    if drops == nil then
                        drops = QuestieDB.QuestDrops(questID) or false
                        dropQuests[questID] = drops
                    end
                    for _, drop in ipairs(drops or {}) do
                        for npc in pairs(drop.npcs) do
                            local list = dropsByNpc[npc]
                            if not list then
                                list = {}
                                dropsByNpc[npc] = list
                            end
                            list[#list + 1] = drop
                        end
                    end
                end
            end
        end
    end
    return dropsByNpc[npcID]
end

-- "(35%)" for the item an objective line names, or nil when the creature drops none of it or
-- QuestieDB has no chance for it. A chance under 10 keeps a decimal.
local function dropChance(npcID, text)
    for _, drop in ipairs(npcDrops(npcID) or {}) do
        if drop.name and find(text, drop.name, 1, true) then
            local rates = dropRates[drop.itemID]
            if rates == nil then
                if not ratesRead and InCombatLockdown() then
                    return nil
                end
                rates = QuestieDB.DropRates(drop.itemID) or false
                ratesRead = true
                dropRates[drop.itemID] = rates
            end
            local chance = rates and rates[npcID]
            if chance and chance > 0 then
                local number = chance >= 9.95 and format("%d", chance + 0.5) or format("%.1f", chance)
                local gray = ns.Colors.GRAY
                return colorCode(gray[1], gray[2], gray[3]) .. format(L.TOOLTIPS_DROP_CHANCE_FORMAT, number) .. "|r"
            end
        end
    end
    return nil
end

-- An objective line: left out by Quest Lines, or added by us with its drop chance, or Blizzard's.
-- Blizzard's transparent texture, as a gap of a given width inside text.
local INDENT = "|TInterface\\Common\\spacer:1:%d|t"

-- A quest objective as its words and its count ("Tough Wolf Meat", "6 / 8"), from Blizzard's
-- "6/8 Tough Wolf Meat" or "Tough Wolf Meat: 6/8". Nothing for an objective written another way
-- (a percent, a single step): that one stays as Blizzard writes it.
local function objectiveParts(text)
    local plain = ns.Text.Plain(text)
    local have, need, words = match(plain, "^[%s%-]*(%d+)/(%d+)%s+(.+)$")
    if not have then
        words, have, need = match(plain, "^[%s%-]*(.-):%s*(%d+)/(%d+)%s*$")
    end
    if have and words and words ~= "" then
        return words, have .. " / " .. need
    end
end

local function questObjectiveLine(tooltip, line)
    if skipQuestLine(tooltip, line) then
        return true
    end
    local text = line and line.leftText
    if not ns.IsText(text, true) or (tooltip.IsForbidden and tooltip:IsForbidden()) then
        return false
    end
    local db = module.db
    -- The drop chance, on a creature's tooltip.
    local chance
    if db.dropChance and tooltip.GetProcessingTooltipInfo and QuestieDB.IsReady() then
        local info = tooltip:GetProcessingTooltipInfo()
        local data = info and info.tooltipData
        local npcID = data and data.type == Enum.TooltipDataType.Unit and Units.NpcID(data.guid)
        chance = npcID and dropChance(npcID, text) or nil
    end
    -- Counts at the Right: the objective's words at the left and its count at the right edge.
    local words, count
    if db.questCounts then
        words, count = objectiveParts(text)
    end
    if not (chance or words) then
        return false
    end
    local color = line.leftColor
    color = readable(color) and type(color) == "table" and color.r and color or NORMAL_FONT_COLOR
    if words then
        -- Blizzard indents an objective by its offset; a line with two sides takes none, so the
        -- same indent goes in as a gap in front of the words. Let long objectives wrap.
        local offset = line.leftOffset
        local indent = ns.IsNumber(offset) and offset > 0 and format(INDENT, offset) or "  "
        tooltip:AddDoubleLine(indent .. words .. (chance and (" " .. chance) or ""), count,
            color.r, color.g, color.b, color.r, color.g, color.b, true)
        return true
    end
    -- As Blizzard adds the line (TooltipDataHandlerMixin:AddLineDataText), with the chance after it.
    tooltip:AddLine(text .. " " .. chance, color.r, color.g, color.b, line.wrapText or false, line.leftOffset)
    return true
end

function module:OnEnable()
    -- Probe: line types and line pre calls are Mainline's.
    local lineTypes = Enum.TooltipDataLineType
    for _, name in ipairs(lineTypes and QUEST_LINES or {}) do
        self:TooltipLinePreCall(lineTypes[name], name == "QuestObjective" and questObjectiveLine or skipQuestLine)
    end
    staleDrops()
    self:On("QUEST_LOG_UPDATE", staleDrops)
end
