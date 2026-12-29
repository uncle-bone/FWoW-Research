-- Loot Log's memory: the loot it showed, oldest first, for Scroll Back to look through after its
-- lines have faded or been pushed out. No frames here: LootLog.lua draws what this says is in view.
-- A place in it is an `offset`, how many of the newest entries are under the view, or nil while the
-- log isn't scrolled and shows its own lines, fading as they do.
local _, ns = ...

local max, min, tinsert, tremove = math.max, math.min, table.insert, table.remove

local LIMIT = 100 -- entries kept, a number L.LOOTLOG_SCROLL_DESC says too

local History = {}
ns.modules.Loot.internal.logHistory = History

---Puts an entry at the newest place, moving it there if it's in already, and forgets the oldest
---past the limit. Returns the offset that keeps a scrolled view on the lines it was on.
---@param entry table
---@param offset? number
---@return number? offset
function History:Add(entry, offset)
    local last = #self - (offset or 0) -- the newest entry in view
    local above = false -- it was newer than the view already, so nothing in view moves
    for i = #self, 1, -1 do
        if self[i] == entry then
            tremove(self, i)
            above = i > last
            break
        end
    end
    tinsert(self, entry)
    while #self > LIMIT do
        tremove(self, 1)
    end
    if offset and offset > 0 and not above then
        return offset + 1
    end
    return offset
end

---The entries in view, from the first to the last, for a log of this many lines.
---@param offset number
---@param lines number
---@return number first
---@return number last
function History:View(offset, lines)
    local last = max(#self - min(offset, max(#self - lines, 0)), 0)
    return max(last - lines + 1, 1), last
end

---Where one turn of the wheel leads: one line older or newer, or nil back at the newest. The first
---turn of a log whose lines have faded only brings the newest ones back.
---@param offset? number
---@param older boolean
---@param lines number the most lines the log shows
---@param up number the lines on screen now
---@return number? offset
function History:Step(offset, older, lines, up)
    local most = max(#self - lines, 0)
    if not older then
        return offset and offset > 1 and min(offset, most) - 1 or nil
    elseif offset then
        return min(offset + 1, most)
    elseif up < min(lines, #self) then
        return 0
    end
    return most > 0 and 1 or nil
end

---Takes in where the player is now, and says whether Clear the Log wants the log emptied for it:
---by "enter" and "leave" an instance, by "group" on leaving one, and by "either" on both leavings.
---Nil for what the game won't say, or that shouldn't count, leaves it as it last was.
---@param inside? boolean in an instance
---@param grouped? boolean
---@param when string the option's value
---@return boolean
function History:Moved(inside, grouped, when)
    local entered = inside == true and self.inside == false
    local left = inside == false and self.inside == true
    local alone = grouped == false and self.grouped == true
    if inside ~= nil then
        self.inside = inside
    end
    if grouped ~= nil then
        self.grouped = grouped
    end
    return entered and when == "enter" or left and (when == "leave" or when == "either")
        or alone and (when == "group" or when == "either")
end

---Forgets every entry.
function History:Clear()
    for i = #self, 1, -1 do
        self[i] = nil
    end
end
