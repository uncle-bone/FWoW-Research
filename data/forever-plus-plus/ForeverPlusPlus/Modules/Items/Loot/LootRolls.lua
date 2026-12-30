-- Loot's Loot Rolls (a module of its own, LootRolls, up to 1.10.0): the group loot rolls (Need,
-- Greed, Pass) where the player puts them in Edit Mode, stacking up, down, left, or right with the
-- gap they pick, and showing the seconds left to roll and how many in the group picked each roll,
-- and who, on each button's tooltip. Its place, scale, Grow, and text look are `rolls...` keys,
-- since Loot Log has a frame too.
--
-- Roll List puts a box over or under each roll that says who picked what as they pick, then who won and
-- everyone's numbers (RollList.lua draws it), from the loot history. Blizzard takes a roll's frame
-- away once the player has picked, so the box stays by itself, after the rolls still waiting for
-- the player, until a while past the roll's end (Show Finished For) or a click (Click to Close).
--
-- Blizzard stacks the roll frames (GroupLootFrame1 to 4) up from GroupLootContainer's bottom, 100
-- apart (GroupLootContainer_Update, Blizzard_UIPanels_Game/Mainline/GroupLootFrame.lua, `forever`
-- branch). Right after it does, each roll frame is anchored to our own Edit Mode frame instead.
-- The container stays where Blizzard keeps it above the action bars (a managed frame Blizzard lays
-- out itself), so none of Blizzard's layout is touched, and the roll frames aren't protected, so
-- this works in combat too. The Edit Mode preview draws example rolls of our own from the same art:
-- Blizzard's roll template drops a frame without a real roll from the container when it shows.
local _, ns = ...

local ipairs, pairs, format, floor, max, type, setmetatable, pcall =
    ipairs, pairs, string.format, math.floor, math.max, type, setmetatable, pcall
local tremove, GetTime = table.remove, GetTime
local CreateFrame, UIParent = CreateFrame, UIParent

local L = ns.L
local readable = ns.IsReadable
local EditMode, ItemButtons = ns.EditMode, ns.ItemButtons
local list = ns.modules.Loot.internal.rollList

local module = ns.modules.Loot:NewPart({
    key = "lootRolls", name = L.LOOTROLLS_TITLE, description = L.LOOTROLLS_DESC,
    section = L.LOOTROLLS_TITLE,
}, {
    lootRolls = false,
    rollsX = 0, -- the first roll's offset from the center of the screen (Edit Mode)
    rollsY = -170,
    rollsScale = 100, -- percent
    rollsGrow = "up", -- "up", "down", "left", or "right": which way more rolls stack
    spacing = 4, -- pixels between rolls
    preview = 1, -- example rolls shown in Edit Mode
    timer = true,
    counts = true,
    names = true,
    rollList = false, -- a box at each roll: who picked what, then who won
    rollListSide = "grow", -- the box over the roll ("top"), under it ("bottom"), or as Grow goes
    rollListScale = 100, -- percent, on top of the rolls' own scale
    rollListPlayers = 5, -- players in the box until its button shows the rest; a whole raid is all
    rollListColumn = 20, -- and in each column, so a raid of 40 is two and fits the screen
    rollListOwn = false, -- the player's own pick and number under a one-line box
    rollListKeep = 10, -- seconds a box stays once its roll is over
    rollListIcon = false, -- the item's icon before its name over a box
    rollListTooltip = false, -- pointing at that name shows the item's tooltip
    rollListLink = false, -- a Shift click on it links the item in chat
    rollListClose = false, -- a click on a box whose roll is over takes it away
    rollListBorder = true, -- the box's look, as ns.Frames.BoxOptions has it
    rollListBorderStyle = "tooltip",
    rollListBorderSize = 100, -- percent
    rollListBackground = 80, -- percent
    rollsOutline = "global", -- the seconds and counts: ns.Fonts.GLOBAL, Text Style's, else their own
    rollsSmooth = "global", -- Slug text on top of the outline: ns.Fonts.GLOBAL, "on", or "off"
})
module.presets = { developer = { enabled = true } }
module.added = "1.4.0"

-- What each roll shows, then the frame: its scale (Edit Mode's slider too), the look of our text
-- on the rolls, and how the rolls stack.
module:AddOptions(ns.Options({
    { key = "timer", name = L.LOOTROLLS_TIMER, description = L.LOOTROLLS_TIMER_DESC },
    { key = "counts", name = L.LOOTROLLS_COUNTS, description = L.LOOTROLLS_COUNTS_DESC },
    { key = "names", name = L.LOOTROLLS_NAMES, description = L.LOOTROLLS_NAMES_DESC, added = "1.10.0" },
    { key = "rollList", name = L.LOOTROLLS_LIST, description = L.LOOTROLLS_LIST_DESC, added = "2.0.0" },
    {
        key = "rollListSide", name = L.LOOTROLLS_LIST_SIDE, description = L.LOOTROLLS_LIST_SIDE_DESC,
        requires = "rollList", added = "2.0.0",
        choices = { { "grow", L.LOOTROLLS_LIST_SIDE_GROW }, { "top", L.POSITION_TOP },
            { "bottom", L.POSITION_BOTTOM } },
    },
    ns.Frames.ScaleOption("rollListScale", { name = L.LOOTROLLS_LIST_SCALE,
        description = L.LOOTROLLS_LIST_SCALE_DESC, requires = "rollList", added = "2.0.0" }),
    {
        key = "rollListPlayers", name = L.LOOTROLLS_LIST_PLAYERS, description = L.LOOTROLLS_LIST_PLAYERS_DESC,
        requires = "rollList", added = "2.0.0", min = 3, max = list.RAID, step = 1,
        format = function(value)
            return value >= list.RAID and L.LOOTROLLS_LIST_PLAYERS_ALL or format("%d", value)
        end,
    },
    {
        key = "rollListColumn", name = L.LOOTROLLS_LIST_COLUMN, description = L.LOOTROLLS_LIST_COLUMN_DESC,
        requires = "rollList", added = "2.0.0", min = 10, max = list.RAID, step = 5, format = "%d",
    },
    {
        key = "rollListOwn", name = L.LOOTROLLS_LIST_OWN, description = L.LOOTROLLS_LIST_OWN_DESC,
        requires = "rollList", added = "2.0.0",
    },
    {
        key = "rollListKeep", name = L.LOOTROLLS_LIST_KEEP, description = L.LOOTROLLS_LIST_KEEP_DESC,
        requires = "rollList", added = "2.0.0", min = 5, max = 60, step = 5, format = ns.Text.Seconds,
    },
    {
        key = "rollListIcon", name = L.LOOTROLLS_LIST_ICON, description = L.LOOTROLLS_LIST_ICON_DESC,
        requires = "rollList", added = "2.0.0",
    },
    {
        key = "rollListTooltip", name = L.LOOTROLLS_LIST_TOOLTIP, description = L.LOOTROLLS_LIST_TOOLTIP_DESC,
        requires = "rollList", added = "2.0.0",
    },
    {
        key = "rollListLink", name = L.LOOTROLLS_LIST_LINK, description = L.LOOTROLLS_LIST_LINK_DESC,
        requires = "rollList", added = "2.0.0",
    },
    {
        key = "rollListClose", name = L.LOOTROLLS_LIST_CLOSE, description = L.LOOTROLLS_LIST_CLOSE_DESC,
        requires = "rollList", added = "2.0.0",
    },
    -- Beside the list's other options, not under Frame: that's the rolls' own, and they have no box.
    ns.Frames.BoxOptions("rollList", { requires = "rollList", added = "2.0.0" }),
    ns.EditMode.ScaleOption("rollsScale", { section = L.EDITMODE_SECTION }),
    ns.Fonts.TextOptions("rolls", { section = L.EDITMODE_SECTION, added = "2.0.0" }),
    {
        key = "rollsGrow", name = L.LOOTROLLS_GROW, description = L.LOOTROLLS_GROW_DESC,
        section = L.EDITMODE_SECTION,
        choices = {
            { "up", L.LOOTROLLS_GROW_UP },
            { "down", L.LOOTROLLS_GROW_DOWN },
            { "left", L.LOOTROLLS_GROW_LEFT },
            { "right", L.LOOTROLLS_GROW_RIGHT },
        },
    },
    {
        key = "spacing", name = L.LOOTROLLS_SPACING, description = L.LOOTROLLS_SPACING_DESC,
        section = L.EDITMODE_SECTION, min = 0, max = 30, step = 2, format = L.ICONMARK_PIXELS,
    },
    {
        key = "preview", name = L.LOOTROLLS_PREVIEW, description = L.LOOTROLLS_PREVIEW_DESC,
        section = L.EDITMODE_SECTION, min = 1, max = 4, step = 1, format = "%d",
    },
}))

local ROLLS = _G.NUM_GROUP_LOOT_FRAMES or 4
local ROLL_WIDTH, ROLL_HEIGHT = 277, 67 -- GroupLootFrameBaseTemplate's size
local LIST_GAP = 1 -- between a roll and its box

local weak = { __mode = "k" }
local anchor -- our Edit Mode frame: where the first roll sits, one roll's size
local ownScale = setmetatable({}, weak) -- roll frame -> its scale before ours

local function rollFrame(i)
    return _G["GroupLootFrame" .. i]
end

local gamepad = ns.Gamepad.On

-- Our text on a roll (its seconds, counts, and box) in the module's Outline and Smooth Text.
local function style(text)
    ns.Fonts.Apply(text, nil, nil, module.db.rollsOutline, module.db.rollsSmooth)
end

-- Places a roll (or an example of one) at our scale, its middle at (x, y) from our frame's.
local function put(frame, x, y)
    if ownScale[frame] == nil then
        ownScale[frame] = frame:GetScale()
    end
    frame:SetScale(module.db.rollsScale / 100)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", anchor, "CENTER", x, y)
end

-- Whether a roll's box is over it: List Position, which by default is the way the rolls grow.
local function listOnTop()
    local side = module.db.rollListSide
    return side == "top" or (side ~= "bottom" and module.db.rollsGrow == "up")
end

-- The list's size beside its roll's, 1 as they come.
local function listScale()
    return module.db.rollListScale / 100
end

-- Draws a card's box as the options say, and returns its height as the rolls measure it.
local function fillBox(card, compact, alone)
    local db, box, icon = module.db, card.box, nil
    if db.rollListIcon and alone and ns.IsText(card.link, true) and C_Item and C_Item.GetItemIconByID then
        icon = C_Item.GetItemIconByID(card.link)
    end
    box:SetScale(listScale())
    ns.Frames.StyleBox(box, db.rollListBorder, db.rollListBackground, db.rollListBorderStyle,
        db.rollListBorderSize)
    local height = list.FillBox(box, card.view, { title = card.title, icon = icon, compact = compact,
        alone = alone, players = db.rollListPlayers, column = db.rollListColumn, own = db.rollListOwn })
    local real = card.id ~= nil -- an example has nothing to link or close
    list.SetMouse(box, alone and card.link or nil, { tooltip = db.rollListTooltip,
        link = real and db.rollListLink, close = real and db.rollListClose and card.view.over })
    return height * listScale()
end

-- Places rolls in order, each { frame, card }: a roll with its box over or under it, or either
-- alone. With more than one up, each box is only its top line (and Your Roll's). The first roll
-- sits on our frame, and a box whose roll has gone stays on its side of where the roll was.
local function arrange(rolls)
    local heights, top, size = {}, listOnTop(), listScale()
    for i, roll in ipairs(rolls) do
        local card, box = roll.card, 0
        if card then
            box = fillBox(card, #rolls > 1, not roll.frame) + LIST_GAP
        end
        heights[i] = list.Heights(roll.frame and ROLL_HEIGHT or nil, box, top, list.TITLE * size)
    end
    -- The line between a roll and its box: the roll's top edge or its bottom one.
    local edge = top and ROLL_HEIGHT / 2 or -ROLL_HEIGHT / 2
    local width = max(ROLL_WIDTH, module.db.rollList and list.WIDTH * size or 0)
    for i, place in ipairs(list.Stack(heights, module.db.rollsGrow, module.db.spacing, width)) do
        local roll, x, y = rolls[i], place[1], place[2] + edge
        if roll.frame then
            put(roll.frame, x, y - edge)
        end
        if roll.card then
            roll.card.box:ClearAllPoints()
            -- The box measures its offsets at its own scale.
            roll.card.box:SetPoint(top and "BOTTOM" or "TOP", anchor, "CENTER", x / size,
                (top and y + LIST_GAP or y - LIST_GAP) / size)
            -- A raid's drops can stack past the screen's edge: a box with no roll left to click goes.
            local box = roll.card.box
            local scale, screen = box:GetEffectiveScale(), UIParent:GetEffectiveScale()
            local high, low = box:GetTop(), box:GetBottom()
            if not roll.frame and i > 1 and high and low
                and (high * scale > UIParent:GetTop() * screen or low * scale < 0) then
                box:Hide()
            end
        end
    end
end

-- The rolls up now, in the order they're placed: Blizzard's roll frames first, each { frame,
-- rollID, key (which item it is), card }, then boxes whose roll frame has gone. A card is a Roll
-- List box and what it shows: { id, box, view, title, link, at }, `at` when it last changed.
local slots = {}

local editing = false -- Edit Mode is open
local showPreview -- its example rolls, further down

-- After Blizzard stacks the rolls, or a box changed: each roll against our frame, in the order they
-- came, with no gaps left by one that ended.
local function placeRolls()
    if not (module.enabled and anchor) then
        return
    end
    local container = GroupLootContainer
    local up, taken = {}, {}
    if container and container.rollFrames and not gamepad() then
        for i = 1, container.maxIndex or 0 do
            local frame = container.rollFrames[i]
            if frame then
                up[#up + 1] = frame
                up[frame] = true
            end
        end
    end
    local framed, alone = {}, {}
    for _, slot in ipairs(slots) do
        if slot.frame and up[slot.frame] and slot.frame.rollID == slot.rollID then
            taken[slot.frame] = true
            framed[#framed + 1] = slot
        elseif slot.card then
            slot.gone = slot.gone or slot.frame ~= nil
            slot.frame = nil
            alone[#alone + 1] = slot
        end
    end
    for _, frame in ipairs(up) do
        if not taken[frame] then
            local rollID = frame.rollID
            local link = rollID and GetLootRollItemLink and GetLootRollItemLink(rollID)
            local key = ns.IsText(link, true) and ns.Equipment.ItemKey(link) or nil
            local slot
            -- The history can tell of a roll before its frame shows: the frame joins its box.
            for i, other in ipairs(alone) do
                if key and other.key == key and not other.gone and not other.card.view.over then
                    slot = tremove(alone, i)
                    break
                end
            end
            slot = slot or { key = key }
            slot.frame, slot.rollID = frame, rollID
            framed[#framed + 1] = slot
        end
    end
    for _, slot in ipairs(alone) do
        framed[#framed + 1] = slot
    end
    slots = framed
    arrange(slots)
    if editing then
        showPreview() -- the examples make way for a real roll, and come back after it
    end
end

-- Turning off: each roll back where Blizzard stacks it, at its own scale.
local function giveBack()
    for frame, scale in pairs(ownScale) do
        if frame.IsForbidden == nil or not frame:IsForbidden() then
            frame:SetScale(scale)
        end
    end
    local container = GroupLootContainer
    if not (container and container.rollFrames) or gamepad() then
        return
    end
    for i = 1, container.maxIndex or 0 do
        local frame = container.rollFrames[i]
        if frame and ownScale[frame] then
            frame:ClearAllPoints()
            frame:SetPoint("CENTER", container, "BOTTOM", 0, (container.reservedSize or 100) * (i - 0.5))
        end
    end
end

-- Time left ------------------------------------------------------------------------------------------

local timers = setmetatable({}, weak) -- a timer bar -> our seconds beside it

-- True while the module's page draws its sample roll, which shows the seconds and counts as the
-- options say whether the module is on or off.
local sampling = false

local function timerText(bar)
    local text = timers[bar]
    if not text then
        -- Above the bar's right end, under the item's name: Greed's button is past the bar's end.
        text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        text:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", 0, 1)
        style(text)
        timers[bar] = text
    end
    return text
end

local function showSeconds(bar, seconds)
    local text = timerText(bar)
    if not ((module.enabled or sampling) and module.db.timer and seconds) then
        text:Hide()
        return
    end
    if text.seconds ~= seconds then
        text.seconds = seconds
        text:SetFormattedText(L.LOOTROLLS_TIMER_TEXT, seconds)
    end
    text:Show()
end

-- After Blizzard's own OnUpdate for a roll, which runs every frame while it shows.
local function onRollUpdate(frame)
    local bar, rollID = frame.Timer, frame.rollID
    if not bar then
        return
    end
    local left = rollID and GetLootRollTimeLeft and GetLootRollTimeLeft(rollID)
    showSeconds(bar, readable(left) and left and floor(left / 1000 + 0.5) or nil)
end

-- Roll counts and names ------------------------------------------------------------------------------

local tallies = setmetatable({}, weak) -- a roll's buttons' holder -> { need, greed, pass } texts
local picks = setmetatable({}, weak) -- a roll frame -> its drop's rollers by choice (sortRolls)
local rollOf = setmetatable({}, weak) -- a roll button -> the roll frame it's on
local choiceOf = setmetatable({}, weak) -- a roll button -> 1 (Need), 2 (Greed, Transmog), 3 (Pass)

local MAX_NAMES = 10 -- names on one button's tooltip before "and N more"

local function buttonsOf(frame)
    local holder = frame.LootButtonContainer or frame
    return holder, holder.NeedButton, holder.GreedButton, holder.PassButton
end

-- Whether anything on the rolls reads the loot history.
local function wantsHistory(db)
    return db.counts or db.names or db.rollList
end

-- Each count at its button's corner: a cosmetic roll shows Transmog where Greed is, and its count
-- goes there. The text is on a frame of ours over each button, a child of it so it always draws
-- above the button's art: on the holder, the buttons (its child frames) covered it.
local function countTexts(frame)
    local holder, need, greed, pass = buttonsOf(frame)
    local texts = tallies[holder]
    if not texts and need and greed and pass then
        texts = {}
        for i, button in ipairs({ need, greed, pass }) do
            local over = CreateFrame("Frame", nil, button)
            over:SetAllPoints(button)
            local text = over:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
            text:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 2, -2)
            style(text)
            texts[i] = text
        end
        tallies[holder] = texts
    end
    return texts
end

local function showCounts(frame, need, greed, pass)
    local texts = countTexts(frame)
    if not texts then
        return
    end
    local on = (module.enabled or sampling) and module.db.counts
    for i, count in ipairs({ need or 0, greed or 0, pass or 0 }) do
        texts[i]:SetText(count)
        texts[i]:SetShown(on and count > 0 or false)
    end
end

-- Who picked each, from a drop in the loot history, in its order: { need, greed, pass }, each a
-- list of its rollers (EncounterLootDropRollInfo). Need is main or off spec, Greed is Greed or
-- Transmog, and a roller still deciding (NoRoll) is in none (EncounterLootDropRollState,
-- LootHistoryDocumentation.lua). Nil when the states can't be read.
local function sortRolls(drop)
    local states = Enum and Enum.EncounterLootDropRollState or {}
    local rolls = drop.rollInfos
    if not readable(rolls) or type(rolls) ~= "table" then
        return nil
    end
    local lists = { {}, {}, {} }
    for _, roll in ipairs(rolls) do
        local state = roll.state
        if not readable(state) then
            return nil
        end
        local i
        if state == (states.NeedMainSpec or 0) or state == (states.NeedOffSpec or 1) then
            i = 1
        elseif state == (states.Greed or 3) or state == (states.Transmog or 2) then
            i = 2
        elseif state == (states.Pass or 5) then
            i = 3
        end
        if i then
            local list = lists[i]
            list[#list + 1] = roll
        end
    end
    return lists
end

local function countsOf(lists)
    if lists then
        return #lists[1], #lists[2], #lists[3]
    end
end

-- Roller names --------------------------------------------------------------------------------------

-- The rollers who picked a button's choice, under the button's own tooltip: one name to a line in
-- its class color, in the loot history's order, at most MAX_NAMES and then "and N more". A name
-- that may be secret (in an instance, in combat) is left out and counted in "and N more".
local function addNames(button)
    if not (module.enabled and module.db.names) then
        return
    end
    local frame = rollOf[button]
    local lists = frame and picks[frame]
    local list = lists and lists[choiceOf[button]]
    if not list then
        return
    end
    local shown, more = 0, 0
    local offSpec = Enum and Enum.EncounterLootDropRollState and Enum.EncounterLootDropRollState.NeedOffSpec
    for _, roll in ipairs(list) do
        local name = roll.playerName
        if shown < MAX_NAMES and ns.IsText(name, true) then
            local class = roll.playerClass
            local color = ns.IsText(class, true) and ns.Colors.ClassToken(class)
            -- An off spec Need is marked as the game's own loot history marks it, in the
            -- player's language: "Name (Off-Spec)", the mark gray (LOOT_HISTORY_OFF_SPEC_FMT).
            if roll.state == (offSpec or 1) and ns.IsText(LOOT_HISTORY_OFF_SPEC_FMT, true) then
                name = format(LOOT_HISTORY_OFF_SPEC_FMT, name)
            end
            if color then
                GameTooltip:AddLine(name, color.r, color.g, color.b)
            else
                GameTooltip:AddLine(name, 1, 1, 1)
            end
            shown = shown + 1
        else
            more = more + 1
        end
    end
    if shown == 0 then
        return -- nobody, or no name that can be read: the count on the button says how many
    end
    if more > 0 then
        local gray = GRAY_FONT_COLOR
        GameTooltip:AddLine(format(ns.Text.Plural(L.LOOTROLLS_NAMES_MORE, more), more),
            gray and gray.r or 0.5, gray and gray.g or 0.5, gray and gray.b or 0.5)
    end
    GameTooltip:Show()
end

-- After a button's own OnEnter, which made its tooltip: the names under it.
local function onButtonEnter(button)
    if GameTooltip:IsOwned(button) then
        addNames(button)
    end
end

-- A roll's choices changed while the mouse is on one of its buttons: that tooltip again, made as
-- the button's own OnEnter makes it (LootRollButtonTemplate, GroupLootFrame.xml), with the names
-- as they are now. Ours to make, so Blizzard's script isn't called from our code.
local function refreshTooltip(frame)
    if not GameTooltip:IsVisible() then
        return
    end
    local _, need, greed, pass = buttonsOf(frame)
    local transmog = (frame.LootButtonContainer or frame).TransmogButton
    for _, button in ipairs({ need or false, greed or false, transmog or false, pass or false }) do
        if button and GameTooltip:IsOwned(button) then
            local title = button.tooltipText
            GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
            local white = HIGHLIGHT_FONT_COLOR
            GameTooltip:SetText(ns.IsText(title) and title or "",
                white and white.r or 1, white and white.g or 1, white and white.b or 1, 1, true)
            local reason = button.reason
            if not button:IsEnabled() and ns.IsText(reason) then
                local red = RED_FONT_COLOR
                GameTooltip:AddLine(reason, red and red.r or 1, red and red.g or 0.1, red and red.b or 0.1, true)
            end
            GameTooltip:Show()
            addNames(button)
            return
        end
    end
end

-- Each of a roll's buttons, its tooltip given the names: Blizzard's four rolls, and the controller
-- interface's roll cards, which use the same button template.
local function hookButtons(frame)
    local holder, need, greed, pass = buttonsOf(frame)
    for choice, button in pairs({ [1] = need, [2] = greed, [3] = pass, [4] = holder.TransmogButton }) do
        if not rollOf[button] then
            rollOf[button] = frame
            choiceOf[button] = choice == 4 and 2 or choice
            module:HookScript(button, "OnEnter", onButtonEnter)
        end
    end
end

-- A roll's rollers, now: its counts and an open tooltip of its buttons.
local function setPicks(frame, lists)
    picks[frame] = lists
    showCounts(frame, countsOf(lists))
    refreshTooltip(frame)
end

-- Calls `fn(frame)` for each roll showing: Blizzard's four, and with the controller interface on,
-- the cards of its own roll list, which are laid out as the four are (Lib/ItemButtons.lua).
local function eachRoll(fn)
    for i = 1, ROLLS do
        local frame = rollFrame(i)
        if frame and frame:IsShown() then
            fn(frame)
        end
    end
    ItemButtons.EachPadRoll(fn)
end

-- The roll showing this item, matched by which item it is (ns.Equipment.ItemKey: the item, its
-- enchant, gems, and suffix), not the whole link, whose level field needn't agree between the
-- roll and the loot history.
local function rollFor(link)
    local key = ns.Equipment.ItemKey(link)
    if not key then
        return nil
    end
    local found
    eachRoll(function(frame)
        local rollID = frame.rollID
        local own = not found and rollID and GetLootRollItemLink and GetLootRollItemLink(rollID)
        if ns.IsText(own, true) and ns.Equipment.ItemKey(own) == key then
            found = frame
        end
    end)
    return found
end

-- Whether a drop's roll is over: won, or passed by all. The history keeps those, and the same item
-- can drop again, so an old drop's rollers mustn't show on a new roll of it.
local function finished(drop)
    local winner, allPassed = drop.winner, drop.allPassed
    return (readable(winner) and winner ~= nil) or (readable(allPassed) and allPassed == true)
end

local function countDrop(drop)
    if not drop or finished(drop) then
        return
    end
    local frame = rollFor(drop.itemHyperlink)
    if frame then
        setPicks(frame, sortRolls(drop))
    end
end

-- Roll List ----------------------------------------------------------------------------------------

local STALE = 120 -- seconds a box whose roll's end was never heard stays, since it last changed
local MAX_CARDS = 8

local boxes, spare = {}, {} -- every box made for real rolls, and those not in use
local expiry = ns.Frames.Timer(module)

local function release(card)
    card.box:Hide()
    card.box.all = nil
    spare[#spare + 1] = card.box
end

-- Takes away the boxes `gone(card)` is true for, or all of them without it.
local function dropCards(gone)
    for _, slot in ipairs(slots) do
        if slot.card and (not gone or gone(slot.card)) then
            release(slot.card)
            slot.card = nil
        end
    end
end

local function endOf(card)
    return card.at + (card.view.over and module.db.rollListKeep or STALE)
end

local function watchExpiry()
    local first
    for _, slot in ipairs(slots) do
        local at = slot.card and endOf(slot.card)
        if at and (not first or at < first) then
            first = at
        end
    end
    if not first then
        expiry:Cancel()
        return
    end
    expiry:Start(max(first - GetTime(), 0.1), function()
        local now = GetTime()
        dropCards(function(card)
            if endOf(card) > now then
                return false
            elseif list.IsMouseOver(card.box) then
                card.at = card.at + 2 -- being read
                return false
            end
            return true
        end)
        placeRolls()
        watchExpiry()
    end)
end

-- Click to Close: the box goes now, as it would have by itself.
local function closeBox(box)
    dropCards(function(card)
        return card.box == box
    end)
    placeRolls()
    watchExpiry()
end

-- The slot a drop's new box goes in: its roll frame's, or one of its own. With too many up, the list
-- that finished first makes way for it, and without a finished one it gets none.
local function slotFor(link)
    local key = ns.IsText(link, true) and ns.Equipment.ItemKey(link) or nil
    local cards, oldest = 0, nil
    for _, slot in ipairs(slots) do
        local card = slot.card
        if card then
            cards = cards + 1
            if card.view.over and not (oldest and oldest.at <= card.at) then
                oldest = card
            end
        elseif key and slot.key == key then
            return slot
        end
    end
    if cards >= MAX_CARDS and oldest then
        dropCards(function(card)
            return card == oldest
        end)
        cards = cards - 1
    end
    if cards < MAX_CARDS then
        local slot = { key = key }
        slots[#slots + 1] = slot
        return slot
    end
end

-- A drop as the loot history has it now, in its box. A drop first heard of when it's over gets none.
local function listDrop(encounterID, drop)
    if not (module.db.rollList and drop and ns.IsNumber(encounterID) and ns.IsNumber(drop.lootListKey)) then
        return
    end
    local view = list.View(drop)
    if not view then
        return
    end
    local id = format("%d:%d", encounterID, drop.lootListKey)
    local card
    for _, slot in ipairs(slots) do
        if slot.card and slot.card.id == id then
            card = slot.card
        end
    end
    if not card then
        local slot = not view.over and slotFor(drop.itemHyperlink)
        if not slot then
            return
        end
        local box = tremove(spare)
        if not box then
            box = list.NewBox(anchor, style, placeRolls, closeBox)
            -- Behind the Settings windows. Blizzard's rolls are over them (DIALOG), as our frame is
            -- for their sake, but a list has nothing that must be clicked in time.
            box:SetFrameStrata("MEDIUM")
            boxes[#boxes + 1] = box
        end
        card = { id = id, box = box }
        slot.card = card
    end
    if not (card.view and card.view.over) then
        card.at = GetTime()
    end
    card.view, card.title, card.link = view, drop.itemHyperlink, drop.itemHyperlink
    placeRolls()
    watchExpiry()
end

-- The game forgot its history (a new instance, another group): no end will be heard of a roll in it.
local function onHistoryCleared()
    dropCards(function(card)
        return not card.view.over
    end)
    placeRolls()
    watchExpiry()
end
module:OnWhile("rollList", { LOOT_HISTORY_CLEAR_HISTORY = onHistoryCleared })

-- Someone picked: the loot history's drop again, for the counts, the names, and the list alike.
local function onDrop(_, encounterID, lootListKey)
    if C_LootHistory and C_LootHistory.GetSortedInfoForDrop then
        local drop = C_LootHistory.GetSortedInfoForDrop(encounterID, lootListKey)
        countDrop(drop)
        listDrop(encounterID, drop)
    end
end
module:OnWhile(wantsHistory, { LOOT_HISTORY_UPDATE_DROP = onDrop })

-- A roll that just showed, or a frame reused for another item: what the loot history already
-- knows of its item, in one pass for the counts and the names.
local function countFromHistory(frame)
    setPicks(frame, nil)
    if not (module.enabled and wantsHistory(module.db) and C_LootHistory and C_LootHistory.GetAllEncounterInfos) then
        return
    end
    for _, encounter in ipairs(C_LootHistory.GetAllEncounterInfos() or {}) do
        for _, drop in ipairs(C_LootHistory.GetSortedDropsForEncounter(encounter.encounterID) or {}) do
            if not finished(drop) and rollFor(drop.itemHyperlink) == frame then
                setPicks(frame, sortRolls(drop))
                listDrop(encounter.encounterID, drop)
                return
            end
        end
    end
end

local function onRollShow(frame)
    hookButtons(frame)
    countFromHistory(frame)
end

-- The controller interface's roll list filled its cards again: each is a roll that just showed,
-- and a card not seen before gets the seconds left as Blizzard's four do. The list is Blizzard's
-- to place (it's dragged), so only what's on the rolls applies there.
local padCards = setmetatable({}, weak) -- card -> true once its OnUpdate is hooked

local function onPadRolls()
    ItemButtons.EachPadRoll(function(card)
        if not padCards[card] then
            padCards[card] = true
            module:HookScript(card, "OnUpdate", onRollUpdate)
        end
        onRollShow(card)
    end)
end

-- Preview --------------------------------------------------------------------------------------------

-- Example items for the preview, from the game: ids from the original game's loot that Forever
-- has in ItemSparse (build 1.60.1.71139, wago.tools). Brutality Blade and Ironfoe, here before,
-- aren't in it.
local EXAMPLES = {
    { id = ns.GameData.Item(19019, "Thunderfury, Blessed Blade of the Windseeker"), quality = 5 },
    { id = ns.GameData.Item(12784, "Arcanite Reaper"), quality = 3 }, -- rare on Forever
    { id = ns.GameData.Item(12640, "Lionheart Helm"), quality = 4 },
    { id = ns.GameData.Item(810, "Hammer of the Northern Wind"), quality = 4 },
}
local LOOT_TOAST = "Interface\\LootFrame\\LootToast"
local examples = {} -- our example roll frames, made when first shown
local exampleCards = {} -- and each one's Roll List box, on it

local function qualityBorder(quality)
    if ColorManager and ColorManager.GetAtlasDataForLootBorderItemQuality then
        local atlas = ColorManager.GetAtlasDataForLootBorderItemQuality(quality)
        if atlas then
            return atlas
        end
    end
    return quality >= 5 and "loottoast-itemborder-orange" or "loottoast-itemborder-purple"
end

-- One example roll, laid out as GroupLootFrameBaseTemplate and MKBGroupLootFrameTemplate lay
-- theirs, from their art, but a frame of our own with no roll behind it.
local function newExample(parent)
    parent = parent or UIParent
    local ok, frame = pcall(CreateFrame, "Frame", nil, parent, "DefaultDialogPanelTemplate")
    if not ok or not frame then
        frame = CreateFrame("Frame", nil, parent)
    end
    frame:SetSize(ROLL_WIDTH, ROLL_HEIGHT)
    -- Under Blizzard's Edit Mode window, as the frames it moves are: an example only shows there.
    frame:SetFrameStrata("MEDIUM")
    frame:Hide()
    local background = frame:CreateTexture(nil, "BACKGROUND")
    background:SetTexture(LOOT_TOAST)
    background:SetTexCoord(0.28222656, 0.55273438, 0.30859375, 0.57031250)
    background:SetAllPoints()
    local border = frame:CreateTexture(nil, "BORDER")
    border:SetTexture(LOOT_TOAST)
    border:SetTexCoord(0.00097656, 0.28027344, 0.43750000, 0.73437500)
    border:SetSize(286, 76)
    border:SetPoint("CENTER")
    frame.Name = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    frame.Name:SetSize(125, 30)
    frame.Name:SetJustifyH("LEFT")
    frame.Name:SetPoint("TOPLEFT", 60, -15)
    frame.IconFrame = CreateFrame("Frame", nil, frame)
    frame.IconFrame:SetSize(34, 34)
    frame.IconFrame:SetPoint("TOPLEFT", 10, -11)
    frame.Icon = frame.IconFrame:CreateTexture(nil, "ARTWORK")
    frame.Icon:SetAllPoints()
    frame.IconBorder = frame.IconFrame:CreateTexture(nil, "OVERLAY")
    frame.IconBorder:SetSize(42, 42)
    frame.IconBorder:SetPoint("CENTER", 0, -2)
    frame.Timer = CreateFrame("StatusBar", nil, frame)
    frame.Timer:SetSize(190, 8)
    frame.Timer:SetPoint("BOTTOMLEFT", 3, 2)
    frame.Timer:SetStatusBarTexture("Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar")
    frame.Timer:SetStatusBarColor(1, 1, 0)
    frame.Timer:SetMinMaxValues(0, 60)
    frame.Timer:SetValue(42)
    local barBackground = frame.Timer:CreateTexture(nil, "BACKGROUND")
    barBackground:SetColorTexture(0, 0, 0)
    barBackground:SetAllPoints()
    -- The buttons, as pictures: Need, Pass beside it, Greed under it.
    local holder = CreateFrame("Frame", nil, frame)
    holder:SetPoint("LEFT", frame.Name, "RIGHT", 3, 0)
    holder:SetPoint("TOP")
    holder:SetPoint("BOTTOMRIGHT")
    frame.LootButtonContainer = holder
    local function button(atlas)
        local b = CreateFrame("Frame", nil, holder)
        b:SetSize(32, 32)
        local art = b:CreateTexture(nil, "ARTWORK")
        art:SetAllPoints()
        art:SetAtlas(atlas)
        return b
    end
    holder.NeedButton = button("lootroll-toast-icon-need-up")
    holder.NeedButton:SetPoint("TOPLEFT", 14, -7)
    holder.PassButton = button("lootroll-toast-icon-pass-up")
    holder.PassButton:SetPoint("LEFT", holder.NeedButton, "RIGHT", 6, 2)
    holder.GreedButton = button("lootroll-toast-icon-greed-up")
    holder.GreedButton:SetPoint("TOP", holder.NeedButton, "BOTTOM", 0, 5)
    return frame
end

local function fillExample(frame, example)
    local id = example.id
    local quality = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id) or example.quality
    if not readable(quality) or not quality then
        quality = example.quality
    end
    frame.Icon:SetTexture(C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) or 134400)
    frame.IconBorder:SetAtlas(qualityBorder(quality))
    local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    frame.Name:SetText(readable(name) and name or "")
    local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if color then
        frame.Name:SetTextColor(color.r, color.g, color.b)
    end
    local link = format("item:%d", id)
    showSeconds(frame.Timer, 42)
    showCounts(frame, 2, 1, 1)
    -- The marks Upgrade Arrows, Appearance Icons, and the others put on a real roll's icon.
    ItemButtons.MarkExampleRoll(frame.Icon, link)
end

-- Made-up rolls for an example's box, from the sample party, as the loot history gives them: the
-- counts on the example's buttons, with the player still choosing, or once it's over, with the player
-- second.
local function exampleDrop(over)
    local rolls = {}
    for i, pick in ipairs({ { 0, 87 }, { 0, 34 }, { 3 }, { 5 } }) do
        local speaker = ns.Previews.SPEAKERS[i]
        rolls[i] = { playerName = speaker.name, playerClass = speaker.class, state = pick[1],
            roll = over and pick[2] or nil, isWinner = over and i == 1 }
    end
    local _, class = UnitClass("player")
    rolls[#rolls + 1] = { playerName = UnitName("player"), playerClass = class, isSelf = true,
        state = over and 0 or 4, roll = over and 52 or nil }
    return { rollInfos = rolls, winner = over and rolls[1] or nil }
end

-- Fills an example's card: its box, made on `parent` the first time, and what it shows.
local function exampleCard(card, parent, example, over)
    card = card or { box = list.NewBox(parent, style) }
    card.view = list.View(exampleDrop(over))
    local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(example.id)
    card.title = ns.IsText(name, true) and ns.Colors.Text(ns.Colors.Quality(example.quality), name) or ""
    card.link = format("item:%d", example.id)
    return card
end

-- The roll on the module's page: one example, with the seconds, counts, and Roll List the options
-- show, at the frame's scale, and with Roll List a second roll's box as it is once that's over, and
-- with Your Roll a third's as it is while several are up. Where the rolls go and how they stack is
-- Edit Mode's to show.
local PAGE_GAP = 10

module.preview = {
    stage = "frame",
    side = true, -- a tall stack of rolls: beside the options where the page has the room
    build = function(parent)
        local sample = CreateFrame("Frame", nil, parent)
        sample.roll, sample.cards = newExample(sample), {}
        return sample
    end,
    paint = function(stage)
        local sample = stage.sample
        sample:SetScale(module.db.rollsScale / 100)
        sample.roll:SetFrameStrata(sample:GetFrameStrata())
        sample.roll:Show()
        sampling = true
        fillExample(sample.roll, EXAMPLES[1])
        sampling = false
        -- From the roll on, the way its box is: down from the sample's top, or up from its bottom.
        local top = listOnTop()
        local side, way = top and "BOTTOM" or "TOP", top and 1 or -1
        sample.roll:ClearAllPoints()
        sample.roll:SetPoint(side)
        local width, height, size = ROLL_WIDTH, ROLL_HEIGHT, listScale()
        for _, card in ipairs(sample.cards) do
            card.box:Hide()
        end
        if module.db.rollList then
            width = max(width, list.WIDTH * size)
            for i = 1, module.db.rollListOwn and 3 or 2 do
                local alone, compact = i > 1, i == 3
                local card = exampleCard(sample.cards[i], sample, EXAMPLES[i], alone)
                sample.cards[i] = card
                -- The item's name is over a box whichever way they go.
                local title = alone and list.TITLE * size or 0
                height = height + (alone and PAGE_GAP or LIST_GAP) + (top and 0 or title)
                card.box:ClearAllPoints()
                card.box:SetPoint(side, sample, side, 0, way * height / size)
                height = height + fillBox(card, compact, alone)
                    + (top and title or 0)
                for _, text in ipairs(card.box.texts) do
                    style(text)
                end
            end
        end
        sample:SetSize(width, height)
    end,
}

-- The example rolls while Edit Mode is open: as many as Preview Rolls says, where rolls will go. None
-- while a real roll or its box is up, which is in that same place.
function showPreview()
    local count = (module.enabled and editing and #slots == 0) and module.db.preview or 0
    local rolls = {}
    for k = 1, #EXAMPLES do
        local frame = examples[k]
        if k <= count then
            if not frame then
                frame = newExample()
                examples[k] = frame
            end
            fillExample(frame, EXAMPLES[k])
            frame:Show()
            if module.db.rollList then
                exampleCards[k] = exampleCard(exampleCards[k], frame, EXAMPLES[k], false)
            elseif exampleCards[k] then
                exampleCards[k].box:Hide()
            end
            rolls[k] = { frame = frame, card = module.db.rollList and exampleCards[k] or nil }
        elseif frame then
            frame:Hide()
        end
    end
    if #rolls > 0 then
        arrange(rolls)
    end
end

local function onEditMode(active)
    editing = active
    showPreview()
end

-- Turning on and off ---------------------------------------------------------------------------------

local function apply()
    if not anchor then
        return
    end
    anchor:SetScale(module.db.rollsScale / 100)
    EditMode.Place(anchor, module.db.rollsX, module.db.rollsY)
    placeRolls()
    showPreview()
end

-- What's on the rolls showing now, after an option changed.
local function refreshRolls()
    eachRoll(onRollShow)
    for bar, text in pairs(timers) do
        if not (module.enabled and module.db.timer) then
            text:Hide()
        elseif bar:IsVisible() then
            text:Show()
        end
    end
end

-- Every text of ours on a roll, in the look set now.
local function restyle()
    for _, text in pairs(timers) do
        style(text)
    end
    for _, texts in pairs(tallies) do
        for _, text in ipairs(texts) do
            style(text)
        end
    end
    for _, box in ipairs(boxes) do
        for _, text in ipairs(box.texts) do
            style(text)
        end
    end
    for _, card in pairs(exampleCards) do
        for _, text in ipairs(card.box.texts) do
            style(text)
        end
    end
end
ns.Fonts.Follow(module, restyle)

function module:OnEnable()
    restyle() -- what Text Style or a profile changed while it was off
    if not anchor then
        anchor = CreateFrame("Frame", nil, UIParent)
        anchor:SetSize(ROLL_WIDTH, ROLL_HEIGHT)
        anchor:SetFrameStrata("DIALOG")
    end
    anchor:Show()
    EditMode.RegisterModule(self, anchor, L.LOOTROLLS_TITLE, apply, onEditMode,
        { x = "rollsX", y = "rollsY", scale = "rollsScale" })
    self:Hook("GroupLootContainer_Update", placeRolls)
    for i = 1, ROLLS do
        -- The frames' scripts were set when they loaded, so their own functions can't be hooked by
        -- name: their scripts are.
        self:HookScript(rollFrame(i), "OnShow", onRollShow)
        self:HookScript(rollFrame(i), "OnUpdate", onRollUpdate)
    end
    ItemButtons.HookPadRolls(self, onPadRolls)
    onPadRolls()
    apply()
    refreshRolls()
end

function module:OnDisable()
    if anchor then
        EditMode.Unregister(anchor)
        anchor:Hide()
    end
    showPreview()
    dropCards()
    slots = {}
    giveBack()
    refreshRolls()
    for _, texts in pairs(tallies) do
        for _, text in ipairs(texts) do
            text:Hide()
        end
    end
end

function module:OnOptionChanged(key)
    if key == "rollsOutline" or key == "rollsSmooth" then
        restyle()
        return
    end
    if key == "rollListKeep" then
        watchExpiry()
        return
    end
    if key == "rollList" and not module.db.rollList then
        dropCards()
    end
    apply()
    refreshRolls()
end
