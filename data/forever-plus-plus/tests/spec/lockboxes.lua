-- Skill Tooltips on lockboxes: Blizzard's "Requires Lockpicking (N)" line drawn again in the skill's
-- color, on a locked box only. One picked open has no such line, and it's the same item.
local T = ...
local eq = T.eq

local ns, _, broken = T.Whole(function(e)
    e.ITEM_MIN_SKILL, e.ITEM_OPENABLE = "Requires %s (%d)", "<Right Click to Open>"
    e.TooltipDataProcessor = {}
    e.Enum.TooltipDataType = { Object = 1, Unit = 2 }
end)
eq(#broken, 0, "lockboxes: the whole addon loads")
local parent = ns.modules.Gathering
local module = parent.partsByKey.skillTooltips
module.enabled, module.db = true, parent.defaults
ns.Professions.Rank = function() return 100, "Lockpicking" end
ns.ItemTooltip.ItemID = function(data) return data.id end
local onItem, onLine
ns.ItemTooltip.OnInfo = function(fn) onItem = fn end
ns.ItemTooltip.ReplaceLine = function(fn) onLine = fn end
module.TooltipPostCall = function() end
module:OnEnable()

-- What we add to a tooltip of `id` with these lines after its name, and which of them we replace.
local function show(id, ...)
    local data, added, replaced = { id = id, lines = { { leftText = "Box" } } }, {}, {}
    for i = 1, select("#", ...) do
        data.lines[i + 1] = { leftText = (select(i, ...)) }
    end
    local tooltip = { AddLine = function(_, text) added[#added + 1] = text end }
    for _, line in ipairs(data.lines) do
        if onLine(tooltip, data, line) then
            replaced[#replaced + 1] = line.leftText
        end
    end
    onItem(tooltip, data)
    return table.concat(replaced, "|"), table.concat(added, "|")
end

local BOX = 4632 -- Ornate Bronze Lockbox
local LINE, OPEN = "Requires Lockpicking (1)", "<Right Click to Open>"
local replaced, added = show(BOX, "Locked", LINE)
eq(replaced, LINE, "lockboxes: a locked box's own line is drawn again")
eq(added, LINE, "lockboxes: once")
replaced, added = show(BOX, "Unique", OPEN)
eq(replaced .. added, "", "lockboxes: one picked open keeps its lines and gets none")
replaced, added = show(BOX, "Locked", LINE)
eq(replaced .. added, LINE .. LINE, "lockboxes: and a locked one after it still has just its own")
replaced, added = show(BOX)
eq(added, LINE, "lockboxes: a box whose tooltip says nothing of its lock gets ours")
replaced, added = show(2589, "Unique", "Sell Price")
eq(replaced .. added, "", "lockboxes: an item that's no box has nothing to do with it")
