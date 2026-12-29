-- Loot Rolls' Roll List: the box over or under a group loot roll that says who picked what. What it
-- shows is worked out here from a drop in the game's loot history (`View`, `Shown`), where each roll
-- and its box go too (`Heights`, `Stack`), all from plain values so the offline tests run them, and
-- the box is drawn here (`NewBox`, `FillBox`). LootRolls.lua says when each one shows.
local _, ns = ...

local ipairs, format, sort, type = ipairs, string.format, table.sort, type
local ceil, floor, max, min = math.ceil, math.floor, math.max, math.min
local CreateFrame, GameTooltip = CreateFrame, GameTooltip

local L = ns.L
local readable = ns.IsReadable

local list = ns.modules.Loot.internal.rollList

-- The choices' icons, as the game's own loot history has them (LootHistory.lua, wow-ui-source's
-- `forever` branch, build 1.60.1.71619).
local ICONS = {
    need = "lootroll-icon-need",
    greed = "lootroll-icon-greed",
    transmog = "lootroll-icon-transmog",
    pass = "lootroll-icon-pass",
}
local CHECK = "lootroll-icon-checkmark"

-- What a box shows ---------------------------------------------------------------------------------

-- A roller's choice: "need", "greed", "transmog", "pass", or "waiting" while they decide
-- (EncounterLootDropRollState). Nil for one this client added since.
local function choiceOf(state)
    local states = Enum and Enum.EncounterLootDropRollState or {}
    if state == (states.NeedMainSpec or 0) or state == (states.NeedOffSpec or 1) then
        return "need"
    elseif state == (states.Transmog or 2) then
        return "transmog"
    elseif state == (states.Greed or 3) then
        return "greed"
    elseif state == (states.NoRoll or 4) then
        return "waiting"
    elseif state == (states.Pass or 5) then
        return "pass"
    end
end

-- The order rollers are listed in: whoever leads first, and those who passed last.
local RANK = { need = 1, transmog = 2, greed = 3, waiting = 4, pass = 5 }

-- Puts the winner first, then each choice in RANK's order, the highest roll first. A roll that may
-- be secret can't be compared, and leaves its roller in the history's order.
local function rank(rollers)
    for i, roller in ipairs(rollers) do
        roller.at = i
        roller.won = ns.IsTrue(roller.info.isWinner)
        roller.roll = ns.IsNumber(roller.info.roll) and roller.info.roll or -1
    end
    sort(rollers, function(a, b)
        if a.won ~= b.won then
            return a.won
        elseif a.choice ~= b.choice then
            return RANK[a.choice] < RANK[b.choice]
        elseif a.roll ~= b.roll then
            return a.roll > b.roll
        end
        return a.at < b.at
    end)
end

---What a drop of the loot history (EncounterLootDropInfo) says: `over` once it's won or everyone
---passed, `winner` (its roller) or `allPassed`, how many picked each (`need`, `greed` with
---Transmog, `pass`) or are still choosing (`waiting`), and `rollers`, whoever leads first,
---each { choice, info }. An `info` keeps the game's own values, some of which may be secret. Nil when
---who picked what can't be read.
---@param drop table
---@return table?
function list.View(drop)
    local rolls = drop.rollInfos
    if not readable(rolls) or type(rolls) ~= "table" then
        return nil
    end
    local view = { need = 0, greed = 0, pass = 0, waiting = 0, rollers = {} }
    for _, info in ipairs(rolls) do
        if not readable(info.state) then
            return nil
        end
        local choice = choiceOf(info.state)
        if choice then
            view.rollers[#view.rollers + 1] = { choice = choice, info = info }
            local count = choice == "transmog" and "greed" or choice
            view[count] = view[count] + 1
        end
    end
    rank(view.rollers)
    view.allPassed = ns.IsTrue(drop.allPassed)
    if readable(drop.winner) and drop.winner ~= nil then
        view.winner = drop.winner
        view.won = readable(drop.winner.state) and choiceOf(drop.winner.state) or nil
    end
    view.over = view.allPassed or view.winner ~= nil
    return view
end

---The rollers a box has rows for: the first `count`, with the player in the last of those rows when
---they come later, so their own is always there.
---@param rollers table[] a view's
---@param count number
---@return table[]
function list.Shown(rollers, count)
    local shown = {}
    for i, roller in ipairs(rollers) do
        if i <= count then
            shown[i] = roller
        elseif ns.IsTrue(roller.info.isSelf) then
            shown[count] = roller
        end
    end
    return shown
end

list.RAID = 40 -- the most players a roll can have
list.TITLE = 16 -- the item's name over a box whose roll has gone

---How much of a roll and its box is above the line between them, and how much below, for `Stack`:
---the roll over the box, or with `top` the box over the roll. The item's name is over a box whose
---roll has gone, on either side.
---@param roll number? the roll's height, nil once it has gone
---@param box number its box's, 0 without one
---@param top boolean
---@return number[] heights { above, below }
function list.Heights(roll, box, top)
    if top then
        local title = roll and 0 or list.TITLE
        local below = roll or 0
        return { box + title, below }
    end
    local above = roll or list.TITLE
    return { above, box }
end

---Where rolls and their boxes go. `heights` has `Heights` for each, in order. The first line
---is at 0, and each next one is far enough on that nothing overlaps, `gap` apart; to the left or
---right the lines stay level, `width` and the gap apart.
---@param heights number[][] { above, below } for each
---@param grow string "up", "down", "left", or "right"
---@param gap number
---@param width number
---@return number[][] places { x, y } of each line
function list.Stack(heights, grow, gap, width)
    local places = {}
    local x, y = 0, 0
    for i, height in ipairs(heights) do
        local last = heights[i - 1]
        if last then
            if grow == "left" then
                x = x - width - gap
            elseif grow == "right" then
                x = x + width + gap
            elseif grow == "down" then
                y = y - last[2] - gap - height[1]
            else
                y = y + last[1] + gap + height[2]
            end
        end
        places[i] = { x, y }
    end
    return places
end

-- The box ------------------------------------------------------------------------------------------

local WIDTH, PAD = 265, 7
local ROW, ICON = 15, 14

local function markup(atlas)
    return format("|A:%s:%d:%d|a", atlas, ICON, ICON)
end

-- A roller's name in their class color, an off spec Need marked as the game's loot history marks
-- it. One that may be secret comes back as it is, fit only for SetText.
local function nameOf(info)
    local name = info.playerName
    if not ns.IsText(name, true) then
        return name
    end
    local color = ns.IsText(info.playerClass, true) and ns.Colors.ClassToken(info.playerClass)
    if color then
        name = ns.Colors.Text(color, name)
    end
    local states = Enum and Enum.EncounterLootDropRollState or {}
    if info.state == (states.NeedOffSpec or 1) and ns.IsText(LOOT_HISTORY_OFF_SPEC_FMT, true) then
        name = format(LOOT_HISTORY_OFF_SPEC_FMT, name)
    end
    return name
end

local function moreText(more)
    return ns.Colors.Gray(format(ns.Text.Plural(L.LOOTROLLS_NAMES_MORE, more), more))
end

local function newText(box, justify)
    local text = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetJustifyH(justify)
    text:SetWordWrap(false)
    box.style(text)
    box.texts[#box.texts + 1] = text
    return text
end

-- One line of a box: an icon, a name with room for the winner's check after it, and at the right
-- the number rolled, with an icon of its own on the top line.
local function newRow(box)
    local row = { icon = box:CreateTexture(nil, "ARTWORK"), check = box:CreateTexture(nil, "ARTWORK"),
        name = newText(box, "LEFT"), number = newText(box, "RIGHT") }
    row.icon:SetSize(ICON, ICON)
    row.check:SetSize(15, 13)
    row.check:SetAtlas(CHECK)
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 5, 0)
    row.check:SetPoint("LEFT", row.name, "RIGHT", 3, 0)
    return row
end

local function placeRow(box, row, y, column)
    local x = (column or 0) * WIDTH
    row.icon:ClearAllPoints()
    row.icon:SetPoint("TOPLEFT", box, "TOPLEFT", x + PAD, y)
    row.number:ClearAllPoints()
    row.number:SetPoint("RIGHT", box, "TOPLEFT", x + WIDTH - PAD, y - ICON / 2)
end

local function hideRow(row)
    row.icon:Hide()
    row.check:Hide()
    row.name:SetText("")
    row.number:SetText("")
end

-- Everyone's choice and roll under the item's name. A name that may be secret is only counted.
local function showTooltip(box)
    local view = box.view
    GameTooltip:SetOwner(box, "ANCHOR_RIGHT")
    GameTooltip:SetText(ns.IsText(box.title) and box.title or L.LOOTROLLS_TITLE, 1, 1, 1)
    local shown = 0
    for _, roller in ipairs(view.rollers) do
        local info = roller.info
        if shown < list.RAID and ns.IsText(info.playerName, true) then
            local icon = ICONS[roller.choice]
            local right = icon and markup(icon) or ns.Colors.Gray("...") -- still choosing
            if icon and ns.IsNumber(info.roll) then
                right = format("%s %d", right, info.roll)
            end
            GameTooltip:AddDoubleLine(nameOf(info) .. (ns.IsTrue(info.isWinner) and " " .. markup(CHECK) or ""),
                right, 1, 1, 1, 1, 1, 1)
            shown = shown + 1
        end
    end
    if #view.rollers > shown then
        GameTooltip:AddLine(moreText(#view.rollers - shown))
    end
    GameTooltip:Show()
end

local function hideTooltip(box)
    if GameTooltip:GetOwner() == box then
        GameTooltip:Hide()
    end
end

---A box, hidden and empty. `style(text)` gives each text on it the look the player set. With
---`onToggle` pointing at it lists everyone in a tooltip, and a button under a long list shows them
---all or the first few again, then calls it. A click anywhere else goes to what's behind.
---@param parent table
---@param style fun(text: table)
---@param onToggle? fun()
---@return table
function list.NewBox(parent, style, onToggle)
    local box = ns.Frames.StyledBox(parent)
    box.style, box.texts, box.rows = style, {}, {}
    box:SetWidth(WIDTH)
    box:EnableMouse(false)
    box.item = newText(box, "LEFT")
    box.item:SetPoint("BOTTOMLEFT", box, "TOPLEFT", PAD, 2)
    box.item:SetPoint("BOTTOMRIGHT", box, "TOPRIGHT", -PAD, 2)
    box.top = newRow(box)
    box.choice = box:CreateTexture(nil, "ARTWORK")
    box.choice:SetSize(ICON, ICON)
    box.choice:SetPoint("RIGHT", box.top.number, "LEFT", -3, 0)
    box.counts = newText(box, "LEFT")
    box.counts:SetPoint("LEFT", box.top.icon, "LEFT")
    box.line = box:CreateTexture(nil, "ARTWORK")
    box.line:SetColorTexture(1, 1, 1, 0.15)
    box.line:SetHeight(1)
    box.more = newText(box, "LEFT")
    if onToggle then
        if box.SetMouseMotionEnabled then
            box:SetMouseMotionEnabled(true)
            box:SetScript("OnEnter", showTooltip)
            box:SetScript("OnLeave", hideTooltip)
            box:SetScript("OnHide", hideTooltip)
        end
        local button = CreateFrame("Button", nil, box)
        button:SetHeight(ROW)
        button:SetPoint("LEFT", box.more, "LEFT")
        button:SetPoint("RIGHT", box.more, "RIGHT")
        button:SetScript("OnEnter", function()
            box.more:SetAlpha(1)
        end)
        button:SetScript("OnLeave", function()
            box.more:SetAlpha(0.8)
        end)
        button:SetScript("OnClick", function()
            box.all = not box.all
            onToggle()
        end)
        box.more:SetAlpha(0.8)
        box.button = button
    end
    box:Hide()
    return box
end

-- The top line: how many picked each and are still choosing, then who won, or that all passed.
local function fillTop(box, view)
    local top = box.top
    placeRow(box, top, -PAD)
    hideRow(top)
    box.choice:Hide()
    box.counts:SetText("")
    if view.allPassed then
        top.icon:SetAtlas(ICONS.pass)
        top.icon:Show()
        top.name:SetText(LOOT_HISTORY_ALL_PASSED)
    elseif view.winner then
        top.icon:SetAtlas(CHECK)
        top.icon:Show()
        top.name:SetText(nameOf(view.winner))
        top.number:SetText(view.winner.roll)
        if ICONS[view.won] then
            box.choice:SetAtlas(ICONS[view.won])
            box.choice:Show()
        end
    else
        box.counts:SetFormattedText("%s %d   %s %d   %s %d", markup(ICONS.need), view.need,
            markup(ICONS.greed), view.greed, markup(ICONS.pass), view.pass)
        if view.waiting > 0 then
            top.number:SetText(format(ns.Text.Plural(L.LOOTROLLS_LIST_CHOOSING, view.waiting), view.waiting))
        end
    end
end

---Shows a view in a box, and returns the box's height. It lists the first `players` players, or
---everyone once its button was clicked (`box.all`), `column` in each column. `compact` leaves only its top line, for when
---several rolls are up. `title` is the item's name or link, shown over the box while `alone`, once
---its roll has gone.
---@param box table from NewBox
---@param view table from View
---@param title string?
---@param compact boolean
---@param alone boolean
---@param players number
---@param column number
---@return number height
function list.FillBox(box, view, title, compact, alone, players, column)
    box.view, box.title = view, title
    box.item:SetText(alone and title or "")
    fillTop(box, view)
    local total = #view.rollers
    local count = compact and 0 or box.all and total or min(total, players)
    local shown = list.Shown(view.rollers, count)
    local columns = max(ceil(count / column), 1)
    local first = -PAD - ROW - 5 -- the first row's
    local y = first
    box:SetWidth(WIDTH * columns)
    -- A long list stays on the screen. One of several rolls isn't moved: it would cover another.
    box:SetClampedToScreen(not compact)
    box.line:SetShown(count > 0)
    box.line:SetPoint("TOPLEFT", box, "TOPLEFT", PAD, y + 3)
    box.line:SetPoint("TOPRIGHT", box, "TOPRIGHT", -PAD, y + 3)
    for i = 1, count do
        local row = box.rows[i]
        if not row then
            row = newRow(box)
            box.rows[i] = row
        end
        local roller = shown[i]
        local icon = ICONS[roller.choice]
        placeRow(box, row, first - (i - 1) % column * ROW, floor((i - 1) / column))
        if icon then
            row.icon:SetAtlas(icon)
        end
        row.icon:SetShown(icon ~= nil)
        row.name:SetText(nameOf(roller.info))
        row.name:SetAlpha(icon and 1 or 0.5) -- still choosing
        row.number:SetText(roller.info.roll)
        row.check:SetShown(ns.IsTrue(roller.info.isWinner))
    end
    y = y - min(count, column) * ROW
    for i = count + 1, #box.rows do
        hideRow(box.rows[i])
    end
    local more = not compact and total > players
    if more and box.button then
        box.more:SetText(ns.Colors.Gold(box.all and L.LOOTROLLS_LIST_LESS
            or format(ns.Text.Plural(L.LOOTROLLS_LIST_MORE, total - count), total - count)))
    else
        box.more:SetText(more and moreText(total - count) or "")
    end
    if box.button then
        box.button:SetShown(more)
    end
    if more then
        box.more:SetPoint("TOPLEFT", box, "TOPLEFT", PAD + ICON + 5, y - 1)
        y = y - ROW
    end
    local height = count > 0 and PAD - y or PAD * 2 + ROW
    box:SetHeight(height)
    box:Show()
    if GameTooltip:GetOwner() == box and GameTooltip:IsVisible() then
        showTooltip(box)
    end
    return height
end
