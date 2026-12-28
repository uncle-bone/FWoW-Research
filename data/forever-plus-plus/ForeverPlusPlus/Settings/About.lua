-- The About page: the icon, the version, what the addon is, and how many modules are on across the
-- top, with the language and the game's version at the right, then the links (each shows its link
-- to copy). Under them, or in the window's two boxes, two columns: on the left who wrote the addon
-- and the addons it works with, scrolling when they run past the page's bottom; on the right a
-- table of every command and what it does, under the module that adds it, with a search box. Built
-- the first time it's shown; the module count, the credits' layout, and the commands of the
-- modules that are on are drawn again each time.
local _, ns = ...

local ipairs, format, concat = ipairs, string.format, table.concat
local floor, max, min = math.floor, math.max, math.min
local CreateFrame, GetBuildInfo, GetLocale, ReloadUI = CreateFrame, GetBuildInfo, GetLocale, ReloadUI
local L = ns.L
local S = ns.SettingsUI

local LEFT = 16 -- the page's left margin
local EDGE = 32 -- and its right one, which leaves room for the scroll bar
local LEFT_WIDTH = 222 -- the credits column
local GUTTER = 28 -- between the columns, the line down its middle
local BAR_GAP = 3 -- the left column's scroll bar, this far into the gutter
local RIGHT = LEFT + LEFT_WIDTH + GUTTER -- where the commands column starts
local HEADER = 74 -- the icon and the text beside it, down to the links
local HEADING = 30 -- a heading, the line under it, and the space before what it heads
local SECTION = 14 -- the space after a section, before the next heading
local LINK_ROW, LINK_GAP = 20, 20 -- a row of links, and the space between two
local COMMAND_SHARE, COMMAND_WIDE = 0.45, 300 -- the commands' own column: a share of the table, and its most
local LANGUAGE_WIDTH = 170 -- the Language dropdown, over the game's build
local LANGUAGE_LABEL = 80 -- and the room its label takes, left of it

local WEBSITE = "https://github.com/xIGBClutchIx/ForeverPlusPlus"

local metadata = ns.Metadata

-- A link can't be opened from the game, so a click on one shows it in a popup to copy.
local LINKS = {
    { L.HOME_LINK_CURSEFORGE, "https://www.curseforge.com/wow/addons/foreverplusplus" },
    { L.HOME_LINK_WAGO, "https://addons.wago.io/addons/foreverplusplus" },
    { L.HOME_LINK_RELEASES, WEBSITE .. "/releases" },
    { L.HOME_LINK_SOURCE, WEBSITE },
    { L.HOME_LINK_REQUEST, WEBSITE .. "/issues/new?template=feature_request.yml" },
    { L.HOME_LINK_BUG, WEBSITE .. "/issues/new?template=bug_report.yml" },
}

-- Who else wrote part of the addon, by the name they go by on GitHub, and what they added. Keep
-- it the same as the README's Contributors list. To add someone, add a row here:
-- `{ "their GitHub name", what they added }`, the second the titles of what they wrote joined as
-- cyberox's are, or a new `L.HOME_...` string beside L.HOME_AUTHOR (Locales/enUS/Core.lua, and
-- every other language). The column scrolls when it runs long, so nothing else changes.
local CREDITS = {
    { "cyberox", concat({ L.TOOLTIPS_QUEST_LINES, L.QUESTPINS_TITLE, L.QUESTREPUTATION_TITLE }, ", ") },
    { "justggman", L.HOME_RUSSIAN },
    { "boktai1000", L.HOME_FIXES },
    { "xh43k", L.HOME_TESTING }, -- their name on Discord and CurseForge
}

-- The other addons a module reads when the player has them, and what for.
local WORKS_WITH = {
    { "QuestieDB", format(L.HOME_QUEST_DATA, concat({ L.QUESTPINS_TITLE, L.QUESTNAMEPLATES_TITLE }, ", ")) },
    { "Auctionator", format(L.HOME_SUPPORT, L.AUCTIONPRICES_TITLE) },
    { "DungeonJournal", format(L.HOME_SUPPORT, L.POI_DUNGEON_MAPS) },
}

-- A faint line, `width` wide, like the one under a section of Blizzard's own pages.
local function addLine(frame, point, x, y, width)
    local line = frame:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1, 1, 1, 0.15)
    line:SetSize(width, 1)
    line:SetPoint(point, x, y)
    return line
end

-- A section's heading with a line under it, the width of its column.
local function addHeading(frame, x, y, text, width)
    local heading = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    heading:SetPoint("TOPLEFT", x, y)
    heading:SetText(text)
    local line = addLine(frame, "TOPLEFT", x, y - 21, width)
    return heading, line
end

-- The left column's scrolling part is placed by its layout, which runs each time the page shows
-- so wrapped text is measured again. Each piece gives a function that places it `y` down from the
-- top and returns the height it took.

-- A heading in the scrolling part.
local function newHeading(parent, text)
    local heading, line = addHeading(parent, 0, 0, text, LEFT_WIDTH)
    return function(y)
        heading:SetPoint("TOPLEFT", 0, y)
        line:SetPoint("TOPLEFT", 0, y - 21)
        return HEADING
    end
end

-- A gold name with a line about it underneath, in the scrolling part.
local function newEntry(parent, name, text)
    local title = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetText(name)
    local line = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    line:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
    line:SetWidth(LEFT_WIDTH)
    line:SetJustifyH("LEFT")
    line:SetText(text)
    return function(y)
        title:SetPoint("TOPLEFT", 0, y)
        return title:GetStringHeight() + 2 + line:GetStringHeight()
    end
end

-- How many modules the player can turn on, and how many are on.
local function countModules()
    local on, total = 0, 0
    for _, name in ipairs(ns.order) do
        local module = ns.modules[name]
        if not (module.unavailable or module.alwaysOn) then
            total = total + 1
            if module.enabled then -- not a locked one, whatever was saved
                on = on + 1
            end
        end
    end
    return on, total
end

-- The top of the page: the icon, the name and version, what the addon is, and how many modules are
-- on, with the language and the game's version at the right.
local function buildHeader(frame, pageWidth, lay)
    local LEFT, EDGE = lay.headLeft, lay.edge -- where this page has them
    local icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetSize(64, 64)
    icon:SetPoint("TOPLEFT", LEFT, lay.headTop)
    icon:SetTexture(ns.icon)

    local name = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 14, -2)
    name:SetText(ns.title)

    local version = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    version:SetPoint("BOTTOMLEFT", name, "BOTTOMRIGHT", 8, 1)
    version:SetText(ns.version)

    -- For a bug report: which game build this is.
    local gameVersion, build = GetBuildInfo()
    local game = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    game:SetPoint("TOPRIGHT", -EDGE, lay.headTop - 34)
    game:SetText(format(L.HOME_GAME_BUILD, gameVersion, build))

    -- Wraps before it would run into the game's version, or the Language dropdown under it.
    local tagline = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    tagline:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -6)
    tagline:SetJustifyH("LEFT")
    tagline:SetText(metadata("Notes") ~= "" and metadata("Notes") or L.HOME_TAGLINE)
    local right = max(game:GetStringWidth(), LANGUAGE_WIDTH + LANGUAGE_LABEL)
    local room = pageWidth - (LEFT + 64 + 14) - EDGE - right - 16
    if tagline:GetStringWidth() > room then
        tagline:SetWidth(room)
    end

    local status = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    status:SetPoint("TOPLEFT", tagline, "BOTTOMLEFT", 0, -6)
    local function update()
        status:SetText(format(L.HOME_MODULES_ON, countModules()))
    end
    update()
    frame:HookScript("OnShow", update) -- after /fpp or the Modules page changed some

    -- The language the text is in, over the game's build: the client's, or one the player picks.
    -- Every file read its text as it loaded, so a choice is saved and the interface reloaded.
    local chosen = ns.ChosenLanguage()
    local names = {}
    local function choices()
        local list = { { "client", format(L.LANGUAGE_CLIENT, names[GetLocale()] or GetLocale()) } }
        for _, entry in ipairs(ns.Languages()) do
            list[#list + 1] = entry
        end
        return list
    end
    for _, entry in ipairs(ns.Languages()) do
        names[entry[1]] = entry[2]
    end
    local dropdown
    dropdown = ns.SettingsKit.NewDropdown(frame, LANGUAGE_WIDTH, choices, function()
        return chosen or "client"
    end, function(value)
        local code = value ~= "client" and value or nil
        if code == ns.ChosenLanguage() then
            return
        end
        local name = code and names[code] or format(L.LANGUAGE_CLIENT, names[GetLocale()] or GetLocale())
        ns.Confirm("ABOUT_LANGUAGE", L.LANGUAGE_RELOAD, function()
            ns.SetLanguage(code)
            ReloadUI()
        end, name)
    end)
    if dropdown then
        dropdown:SetPoint("TOPRIGHT", -EDGE, lay.headTop - 3)
        local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        label:SetPoint("RIGHT", dropdown, "LEFT", -8, 0)
        label:SetText(L.LANGUAGE)
        ns.SettingsKit.AddTooltip(dropdown, L.LANGUAGE, L.LANGUAGE_DESC .. "\n\n" .. L.LANGUAGE_WARNING)
    end
end

-- The links, one after another across the page under the header, wrapping where they run out of
-- room. Gold text, not red buttons: each only shows its link. Returns the height they take.
local function buildLinks(frame, lay, y, width)
    local x, down = 0, 0
    local function place(piece, wide)
        if x > 0 and x + wide > width then
            x, down = 0, down + LINK_ROW
        end
        piece:SetPoint("LEFT", frame, "TOPLEFT", lay.headLeft + x, y - down - LINK_ROW / 2)
        x = x + wide + LINK_GAP
    end
    for _, link in ipairs(LINKS) do
        local text = ns.SettingsKit.NewLink(frame, link[1], function()
            ns.Prompt("ABOUT_LINK", L.HOME_COPY, link[2])
        end)
        ns.SettingsKit.AddTooltip(text, link[1], link[2])
        place(text, text:GetWidth())
    end
    local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetText(L.HOME_LINK_HINT)
    place(hint, ns.Text.Width(hint))
    return down + LINK_ROW
end

-- The left column: credits, and the addons we work with.
local function buildLeft(frame, lay)
    local LEFT = lay.left -- where this page has it
    local y = lay.leftTop

    -- They scroll, down to the page's bottom, for
    -- a longer translation or more credits. The bar sits in the gutter, left of its line, so the
    -- text keeps the column's width, and shows only when they don't fit.
    local scroll = ns.SettingsKit.NewScroll(frame, true)
    scroll:SetPoint("TOPLEFT", LEFT, y)
    scroll:SetPoint("BOTTOMLEFT", LEFT, lay.leftBottom)
    scroll:SetWidth(LEFT_WIDTH)
    local bar = scroll.ScrollBar
    if bar and bar.SetHideIfUnscrollable then -- Mainline's thin bar, not the older template's
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", BAR_GAP, 0)
        bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", BAR_GAP, 0)
    end
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(LEFT_WIDTH, 1)
    scroll:SetScrollChild(content)

    local pieces = {} -- each { place, the space after it }
    local function add(place, gap)
        pieces[#pieces + 1] = { place, gap }
    end
    add(newHeading(content, L.HOME_CREDITS), 0)
    add(newEntry(content, metadata("Author"), L.HOME_AUTHOR), 8)
    for _, credit in ipairs(CREDITS) do
        add(newEntry(content, credit[1], credit[2]), 8)
    end
    -- And the players who report, fix, and suggest.
    add(newEntry(content, L.HOME_EVERYONE, L.HOME_EVERYONE_THANKS), SECTION)
    add(newHeading(content, L.HOME_WORKS_WITH), 0)
    for _, addon in ipairs(WORKS_WITH) do
        add(newEntry(content, addon[1], addon[2]), 8)
    end

    local function layout()
        local top = 0
        for _, piece in ipairs(pieces) do
            top = top - piece[1](top) - piece[2]
        end
        content:SetHeight(max(-top, 1))
    end
    layout()
    frame:HookScript("OnShow", layout)
end

-- A "|" would start an escape code in a font string, and a command's usage has them.
local function plain(text)
    return (text:gsub("|", "||"))
end

-- The right column: the commands, scrolling, under a search box.
local function buildCommands(frame, pageWidth, lay)
    local RIGHT, COLUMNS_TOP, EDGE = lay.right, lay.top, lay.edge -- where this page has them
    local width = pageWidth - RIGHT - EDGE
    addHeading(frame, RIGHT, COLUMNS_TOP, L.HOME_COMMANDS, width)

    local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("BOTTOMLEFT", RIGHT, 10)
    hint:SetText(ns.Gamepad.Hint(L.HOME_COMMANDS_HINT))
    hint:SetTextColor(GREEN_FONT_COLOR:GetRGB())
    addLine(frame, "BOTTOMLEFT", RIGHT, 28, width)

    local scroll = ns.SettingsKit.NewScroll(frame)
    scroll:SetPoint("TOPLEFT", RIGHT, COLUMNS_TOP - HEADING)
    scroll:SetPoint("BOTTOMRIGHT", -EDGE, 34)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(width, 1)
    scroll:SetScrollChild(content)

    -- A row per command: the command with what follows it in gray, and what it does in a column of
    -- its own after it. Clicking one starts it in the chat box. Rows and group names are kept and
    -- reused.
    local commandWidth = floor(min(width * COMMAND_SHARE, COMMAND_WIDE))
    local rows, headers = {}, {}
    local query = ""

    local function newRow()
        local row = CreateFrame("Button", nil, content)
        row:SetWidth(width)
        local over = row:CreateTexture(nil, "HIGHLIGHT")
        over:SetAllPoints()
        over:SetColorTexture(1, 1, 1, 0.08)
        row.command = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.command:SetPoint("TOPLEFT", 8, -4)
        row.command:SetWidth(commandWidth - 16)
        row.description = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        row.description:SetPoint("TOPLEFT", commandWidth, -4)
        row.description:SetWidth(width - commandWidth - 8)
        row.command:SetJustifyH("LEFT")
        row.description:SetJustifyH("LEFT")
        row:SetScript("OnClick", function(self)
            local open = ChatFrameUtil and ChatFrameUtil.OpenChat or ChatFrame_OpenChat
            local line = self.line
            if open and line then
                open(line.usage ~= "" and line.command .. " " or line.command)
            end
        end)
        return row
    end

    local function matches(line)
        return query == "" or ns.Text.Lower(line[1] .. " " .. line[2]):find(query, 1, true)
    end

    local function draw()
        -- The commands no module owns first, then each module's, in the order they were added.
        local groups, byOwner = {}, {}
        for _, line in ipairs(ns.Commands()) do
            if matches(line) then
                local key = line.owner or ""
                local group = byOwner[key]
                if not group then
                    local module = line.owner and ns.modules[line.owner]
                    group = { title = module and module.title or L.HOME_COMMANDS_GENERAL }
                    byOwner[key] = group
                    groups[#groups + 1] = group
                end
                group[#group + 1] = line
            end
        end

        local y, used = 0, 0
        for i, group in ipairs(groups) do
            local header = headers[i]
            if not header then
                header = content:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                headers[i] = header
            end
            y = y - (i > 1 and 10 or 0)
            header:SetPoint("TOPLEFT", 0, y)
            header:SetText(group.title)
            header:Show()
            y = y - 14
            for _, line in ipairs(group) do
                used = used + 1
                local row = rows[used]
                if not row then
                    row = newRow()
                    rows[used] = row
                end
                row.line = line
                if line.usage ~= "" then
                    row.command:SetText(plain(line.command) .. " "
                        .. GRAY_FONT_COLOR:WrapTextInColorCode(plain(line.usage)))
                else
                    row.command:SetText(plain(line[1]))
                end
                row.description:SetText(line[2])
                local height = max(row.command:GetStringHeight(), row.description:GetStringHeight()) + 8
                row:SetHeight(height)
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", 0, y)
                row:Show()
                y = y - height
            end
        end
        for i = #groups + 1, #headers do
            headers[i]:Hide()
        end
        for i = used + 1, #rows do
            rows[i]:Hide()
        end
        content:SetHeight(-y > 1 and -y or 1)
    end

    -- On the heading's row, its right edge the column's.
    local box = ns.SettingsKit.AddSearchBox(frame, nil, L.HOME_COMMANDS_SEARCH, function(text)
        query = ns.Text.Lower(text)
        draw()
    end)
    if box then
        box:ClearAllPoints()
        box:SetSize(150, 20)
        box:SetPoint("TOPRIGHT", -EDGE, COLUMNS_TOP + 3)
    end

    draw()
    frame:HookScript("OnShow", draw) -- after /fpp or the Modules page turned some on or off
end

---Draws the About page, the first time it's shown.
---@param frame table the empty page
---@param shape? table our window's sizes (Page.lua): the credits in its left box, and the header
---over the commands in its right one, with no title
function S.BuildAbout(frame, shape)
    ns.SettingsKit.AddPageTitle(frame, L.ABOUT, shape)
    -- The NEW tag on the Minimap Button can go. On every show, since Reset Welcome sets it again.
    ns.SetWelcome(false)
    frame:HookScript("OnShow", function() ns.SetWelcome(false) end)

    local pageWidth = frame:GetWidth()
    pageWidth = pageWidth > 0 and pageWidth or 615

    -- Where each piece goes: the two columns under the header and its links, or the two boxes of
    -- our window.
    local lay = { left = LEFT, leftBottom = 10, headLeft = LEFT, headTop = -66, right = RIGHT, edge = EDGE }
    if shape then
        local left = 7 + (shape.list - LEFT_WIDTH) / 2 -- the column in the middle of the list's box
        local top = -(shape.top + 4)
        lay = { left = left, leftTop = top, leftBottom = 10, headLeft = shape.paneLeft + 4, headTop = top,
            right = shape.paneLeft + 4, edge = shape.paneRight }
    end
    buildHeader(frame, pageWidth, lay)
    local linksTop = lay.headTop - HEADER
    lay.top = linksTop - buildLinks(frame, lay, linksTop, pageWidth - lay.headLeft - lay.edge) - 16
    if not shape then
        lay.leftTop = lay.top
        -- Down the middle of the gutter between the columns.
        local divider = frame:CreateTexture(nil, "ARTWORK")
        divider:SetColorTexture(1, 1, 1, 0.15)
        divider:SetWidth(1)
        divider:SetPoint("TOPLEFT", RIGHT - GUTTER / 2, lay.top)
        divider:SetPoint("BOTTOMLEFT", RIGHT - GUTTER / 2, 10)
    end

    buildLeft(frame, lay)
    buildCommands(frame, pageWidth, lay)
end
