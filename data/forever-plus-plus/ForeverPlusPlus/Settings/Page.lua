-- The Settings page (docs/settings-layout.md): a tab per group across the top with a search box
-- at its end, the picked group's modules in a list on the left with the picked module's parts open
-- under it, and that module's page on the right: a head (its checkbox and title, Examples, Reset
-- Page, and Open Page for a module with a tool page), then, scrolling, its description, notices,
-- preview, its own options under their headers, its plain parts as switches, and a band per other
-- part.
--
-- What it shows is Model.lua's to say; this file only draws it, with the rows Settings.lua has. One
-- page is one S.NewPage(frame, form): everything it keeps is in that call, so the same code draws
-- it in Blizzard's panel and, later, in a window of our own, each at its form's sizes.
--
-- A search shows what it finds in the page's place, the list dimmed behind it, and a result opens
-- where it is. Every tool page (`BuildPage`) is on the Tools tab, the last group's (Model.Tools):
-- its list has the other groups' modules' pages before its own modules, and a page fills the place
-- a module's options have. The panel hasn't the width for the list and a page, so there a row of
-- small tabs over the page takes the list's place while one shows. Every way to a tool page opens
-- it there.
--
-- Drawn in Blizzard's own Settings panel art (Kit.ART): the list's category header and buttons,
-- the page title's font and divider, a part's band as the expand bar, and the rows' hover wash.
-- The list's minus and a folded look fold for the session only; a band stays as the player left it
-- (Model.BandFolded).
local _, ns = ...

local ipairs, pairs, format, type = ipairs, pairs, string.format, type
local min, max, floor, sort, wipe, concat = math.min, math.max, math.floor, table.sort, wipe, table.concat
local CreateFrame = CreateFrame
local C_Timer = C_Timer
local L = ns.L
local S = ns.SettingsUI
local Kit = ns.SettingsKit
local Model = ns.SettingsModel
local newCheckbox, newButton = Kit.NewCheckbox, Kit.NewButton
local addEntry, layoutStack = Kit.AddEntry, Kit.Layout

-- The sizes of each form the page is drawn in. `list` is the module list's width, `control` the
-- column an option's control sits in at the page's right, `row` and `part` the list's row heights.
local FORMS = {
    panel = { list = 196, control = 170, row = 22, part = 19, tabFont = "GameFontNormalSmall", tabPad = 14,
        search = 130 },
    -- Our own window (Settings/Window.lua): wider, so every tab is at full size.
    window = { list = 250, control = 190, row = 24, part = 20, tabFont = "GameFontNormal", tabPad = 22,
        search = 280, window = true },
}

-- Puts a view `wide` across's control column where the form has it: the form's own width, or up to
-- S.CONTROL_WIDE on a wide view, so a slider has room for its value beside it ("Until Reload") and
-- every row's control still starts at the one column. Seen in game (2026-12-07): a slider in the
-- window's 190 was a stub. On a wider view it stays near the names (S.setColumns).
-- The control column follows only the page's width, never what a page holds, so every page at a
-- size lines its controls up at the same place. CONTROL_SLIDER fits a checkbox's slider beside it
-- with its value; CONTROL_NAME is the least an option's name keeps when the page is too narrow.
local CONTROL_SHARE, CONTROL_SLIDER, CONTROL_NAME = 0.45, 260, 150
local function setColumns(view, form, wide)
    local column = max(form.control, CONTROL_SLIDER, min(S.CONTROL_WIDE, floor(wide * CONTROL_SHARE)))
    S.setColumns(view, wide, max(form.control, min(column, wide - S.RESET_SIZE - CONTROL_NAME)))
end

-- Our window's own pages, tabs at the right end of its tab row: a key, the tab's string, and the
-- function of ns.SettingsUI that draws the page (set by a file that loads after this one). One with
-- `fits` lays itself out again at every size of its frame, so it's made once; the others are made
-- again at each width. The panel has only Key Bindings, behind a link under its list.
local EXTRAS = {
    { "keys", "SETTINGS_KEYS", "BuildKeys", fits = true },
    { "profiles", "PROFILES", "BuildProfiles" },
    { "changelog", "CHANGELOG", "BuildChangelog" },
    { "about", "ABOUT", "BuildAbout" },
}

-- The tabs over a page's preview where it has more than one (its own, and a part's on another
-- stage): one each, named for the module or the part, the one showing in gold over a gold line.
-- `row.paint(at)` marks the one showing. Where they don't fit `width`, each gets an equal share
-- and its name is cut short.
local PREVIEW_TABS = 20
local function newPreviewTabs(parent, width, previews, onPick)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(width, PREVIEW_TABS)
    local tabs, total = {}, 0
    for i, preview in ipairs(previews) do
        local tab = Kit.NewTab(row, preview.label, "GameFontHighlightSmall", 14, PREVIEW_TABS, 1)
        tab.text:SetWordWrap(false)
        total = total + tab.wide + 2
        tab:SetScript("OnClick", function()
            if PlaySound and SOUNDKIT then
                PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
            end
            onPick(i)
        end)
        tabs[i] = tab
    end
    local share = total > width and math.floor((width - 4) / #tabs) - 2 or nil
    local left = 4
    for _, tab in ipairs(tabs) do
        local wide = share and min(tab.wide, share) or tab.wide
        tab:SetSize(wide, PREVIEW_TABS)
        tab.text:SetWidth(wide - 8)
        tab:SetPoint("LEFT", left, 0)
        left = left + wide + 2
    end
    function row.paint(at)
        for i, tab in ipairs(tabs) do
            tab.SetOpen(i == at)
        end
    end
    return row
end

-- A tool page is drawn once, by its owner's `BuildPage`, whichever page first opens it, and moved
-- to the page that shows it: a module draws one page and keeps its widgets. It fills the room it's
-- shown in, anchored to its edges, so it follows our window as that's resized, and is laid out
-- again at the other one's size when it moves (each page keeps to its frame's edges, or follows
-- its frame's OnSizeChanged).
local toolPages = setmetatable({}, { __mode = "k" }) -- the BuildPage's owner -> its frame
local TOOL_WIDTH, TOOL_HEIGHT = 615, 560 -- the panel's canvas, where it can't be measured

local TOOLS = "tools" -- the group whose tab has every tool page too (Model.Tools)
local TAB_TOP, TAB_HEIGHT = 6, 24 -- the tab row, from the page's top
local TAB_MIN_PAD = 6 -- the least room around a tab's label, where the row is short of room
local TAB_EASY_PAD = 12 -- and in our window, where the labels get smaller and the window stays wider first
local TABS_LEFT, TABS_RIGHT = 7, 28 -- the tab row's ends, in from the page's edges
local EXTRAS_GAP = 16 -- the least room between the groups' tabs and our window's own at the right
local SEARCH_MIN = 90 -- the panel's search box, at its narrowest, so every tab fits beside it
local BODY_TOP = 40 -- where the list and the page start, under the tabs
local STRIP = 22 -- the panel's row of the Tools tab's rows as small tabs, over a tool page
local STRIP_PAD, STRIP_MIN_PAD = 14, 6 -- the room around one's label, and the least where they're short of room
local HEAD = 66 --the module's head: its title's line, and its buttons' under it
local HEAD_LINE = 40 -- the title's line alone, where the buttons are on it (our window)
local HEAD_TOP = 5 -- the room over the title's line, so the large title isn't tight under the tabs
local HEAD_GAP = 18 -- between the links and the Examples checkbox on the head's right
local BAND_INDENT = 8 -- a part's rows, in from its band's checkbox
local BAR_HEIGHT = 26 -- a part's expand bar, in its band
local TOGGLE = 16 -- the plus and minus before a module's checkbox in the list, and the room it takes
-- A tall preview's column at the pane's right in our window, the room between it and the options,
-- and the least width the options keep (a label, a control, and the undo arrow) for it to go there.
local SIDE_WIDTH, SIDE_GAP, SIDE_OPTIONS = 360, 12, 400
-- In a wider window the column takes what the options don't use (a whole row of theirs), up to this.
local SIDE_ROWS, SIDE_MOST = 590, 560
local BAND_COLUMN_TOP = 6 -- a part's own column, under its band's bar
local DESCRIPTION_LINES = 4 -- a description is cut off after these, with the rest in its tooltip
local MAX_RESULTS = 30 -- a search shows this many, and says how many more there are

-- A module's color in a list or a head: red while it can't work (`Problem`, its notice says why;
-- on or off, since a module can turn itself off for it), `onColor` while it's on (white without
-- one: the head's title; the list's names are gold, as Blizzard's category buttons), gray while not.
local function moduleColor(module, onColor)
    if RED_FONT_COLOR and module.Problem and module:Problem() then
        return RED_FONT_COLOR:GetRGB()
    elseif module.db.enabled and not module.locked then
        return (onColor or HIGHLIGHT_FONT_COLOR):GetRGB()
    end
    return DISABLED_FONT_COLOR:GetRGB()
end

-- Puts a module back to what a reset gives (Model.ResetModule), and what shows it.
local function resetModule(name)
    Model.ResetModule(name)
    ns.RefreshSetting(name)
end

-- The states the search can be narrowed to, in the order of their chips.
local STATES = {
    { "all", L.SETTINGS_STATE_ALL }, { "on", L.SETTINGS_STATE_ON }, { "off", L.SETTINGS_STATE_OFF },
    { "changed", L.SETTINGS_STATE_CHANGED }, { "new", L.SETTINGS_STATE_NEW },
}

local RESULT_INDENT = 18 -- a search result's row, in from its module's bar

---The least width our window's page has room for every tab at, in the smaller of its fonts and with
---TAB_EASY_PAD each, so the window isn't made narrower than that (Window.lua): every tab shows in
---every language.
---@return number width
function S.LeastWidth()
    local label = CreateFrame("Frame"):CreateFontString(nil, "ARTWORK", FORMS.panel.tabFont)
    local total = TABS_LEFT + EXTRAS_GAP + TABS_RIGHT
    local function add(text)
        label:SetText(text)
        total = total + ns.Text.Width(label) + TAB_EASY_PAD
    end
    for _, entry in ipairs(Kit.GROUPS) do
        add(entry[2])
    end
    for _, entry in ipairs(EXTRAS) do
        add(L[entry[2]])
    end
    return math.ceil(total)
end

---Draws a Settings page in `frame` and returns it: `Open(name, partKey, key)` shows a module,
---scrolled to a part or an option of it; `OpenTool(name, partKey)` shows its tool page, or a
---part's, on the Tools tab; `Relayout()` lays it out again after something changed.
---@param frame table the empty frame, at its size
---@param formName string one of the forms above
---@return table page
function S.NewPage(frame, formName)
    local form = FORMS[formName] or FORMS.panel
    local page = {}
    local width = frame:GetWidth()
    width = width > 0 and width or TOOL_WIDTH
    local paneLeft = 7 + form.list + 26
    local pad = form.window and 6 or 0 -- room under the top edge of the boxes our window draws
    local paneRight = 28 -- the page's right edge, in from the frame's: its scroll bar's room
    local paneWidth = width - paneLeft - paneRight -- changes with the frame's width (page.Resize)
    -- How wide the view being built is: the pane's, or what a preview at its side leaves (buildView).
    local viewWidth = paneWidth

    local group -- the tab that's open: a group's key
    local selected -- the module on the right
    local lastIn = {} -- group -> the module last picked in it (on Tools, a Model.ToolKey)
    local viewing -- the module the player is looking at, to call seen once they move on
    local searching -- the search text while there is one
    local state -- the state the search is narrowed to (one of STATES), nil for any
    -- On the Tools tab: another group's page that's picked there (Model.ToolKey), nil while one of
    -- the tab's own modules is (`selected`), and whether the player went to that one's options,
    -- which show in its page's place then.
    local toolKey
    local onOptions = false
    local tabs, lists, rows, views = {}, {}, {}, {}
    -- What's folded or open, for the session only: a module whose parts the list doesn't show (its
    -- minus clicked), per module the parts whose folded bands something opened to go to a row in
    -- them (name -> key -> true), and the looks opened (name -> a look row's key -> true).
    local listFolded, bandsOpened, looksOpen = {}, {}, {}
    -- A module's preview, for the session: `big` while its column is made wider by its corner
    -- button, and `at`, which of its previews shows. Kept here since the view is built again.
    local previewState = {}
    -- A module with frames' open tab (Model.Frames), by its name: a frame's key, nil for All Frames.
    -- For the session, so a page built again opens on the one it was on.
    local frameShown = {}
    local choose, setGroup, arrange, drawHead, pickTool, shownTool
    local keysLink -- the panel's way to Key Bindings

    -- Places -----------------------------------------------------------------------------------
    -- A list of places on the page (Model.SearchLayout's items), laid out by where they are: a
    -- small heading per group; under it a bar per module (Blizzard's expand bar, as a part's band:
    -- the module's checkbox and its name, which opens it, how many of its parts and options were
    -- found, and its undo arrow after it; a click on the bar folds its rows for the session); and
    -- under that each part and option found, a row that works where it is, an option's part after
    -- its name in gray. A click on a row, off its controls, opens it on its module's page. Each is
    -- made the first time it's listed and kept, so a list that changes only shows and orders what
    -- it has. `resized()` is called after its height changes by itself (a bar folded).
    local resultsFolded = {} -- [module name] = true while its bar is folded; kept past a Resize
    local function newPlaces(parent, wide, resized)
        local view = Kit.NewView(parent, wide)
        setColumns(view, form, wide)
        view.top, view.bottom = 2, 6
        local places = { view = view }
        local at, made, bound, listed, bands = {}, {}, {}, {}, {}
        local note, onNote = nil, nil
        local NONE = {}
        -- One function for every module listed, so S.refreshAll runs it once. While the results
        -- don't show they only go stale, and are refreshed as they show again (places.Freshen):
        -- they'd otherwise be drawn again for each change made on any page after a search.
        local stale = false
        local function changed()
            if searching and frame:IsVisible() then
                view.Refresh()
            else
                stale = true
            end
        end
        local function follow(name)
            if not bound[name] then
                bound[name] = true
                S.bind(name, changed, true) -- places.Set refreshes once every row is made
            end
        end
        local function tag(key, from, shown)
            for i = from + 1, #view.entries do
                local entry = view.entries[i]
                entry.key, entry.order, entry.shown = key, i, shown
            end
            made[key] = true
        end
        local function makeGroup(item, key)
            local from = #view.entries
            local heading = CreateFrame("Frame", nil, view)
            heading:SetSize(wide, 18)
            local text = heading:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            text:SetPoint("BOTTOMLEFT", 4, 2)
            text:SetText(item.name)
            addEntry(view, heading, nil, 8)
            tag(key, from, function() return at[key] ~= nil end)
        end
        local function makeModule(item, key)
            local name = item.name
            local module = ns.modules[name]
            local from = #view.entries
            local band = CreateFrame("Frame", nil, view)
            band:SetSize(wide, BAR_HEIGHT + 2)
            local bar = Kit.NewExpandBar(band, BAR_HEIGHT)
            bar:SetPoint("LEFT")
            bar:SetPoint("RIGHT", -(S.RESET_SIZE + 4), 0)
            bar:SetScript("OnClick", function()
                resultsFolded[name] = not resultsFolded[name] or nil
                bar.SetOpen(not resultsFolded[name])
                if PlaySound and SOUNDKIT then
                    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
                end
                places.Layout()
            end)
            local box = S.newModuleCheck(bar, name, 20)
            box:SetPoint("LEFT", 7, 0)
            -- Its name: gold on the bar as a part's band has it, white over the plain line, and a
            -- button of its own, which opens the module.
            local lit = bar.art and NORMAL_FONT_COLOR or HIGHLIGHT_FONT_COLOR
            local open = CreateFrame("Button", nil, bar)
            local title = open:CreateFontString(nil, "OVERLAY", bar.art and "GameFontNormal" or "GameFontHighlightLarge")
            title:SetPoint("LEFT")
            title:SetJustifyH("LEFT")
            title:SetWordWrap(false)
            title:SetText(item.title)
            open:SetPoint("LEFT", box, "RIGHT", 5, 0)
            open:SetSize(min(ns.Text.Width(title) + 4, wide - 180), BAR_HEIGHT - 6)
            title:SetWidth(open:GetWidth())
            local function paint()
                local on = module.db.enabled and not module.locked
                title:SetTextColor((on and lit or DISABLED_FONT_COLOR):GetRGB())
            end
            open:SetScript("OnEnter", function() title:SetTextColor(HIGHLIGHT_FONT_COLOR:GetRGB()) end)
            open:SetScript("OnLeave", paint)
            open:SetScript("OnClick", function()
                page.Open(name)
            end)
            local count = bar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            count:SetPoint("RIGHT", -(bar.capWidth + 4), 0)
            local function base()
                return ns.BaseValue(module, "enabled") and true or false
            end
            local reset = not module.locked and Kit.NewResetButton(band, S.RESET_SIZE, function()
                ns.SetEnabled(name, base())
                module.db.enabled = nil -- at its base: forgotten, not a choice
                ns.RefreshSetting(name)
            end)
            view.updates[#view.updates + 1] = function()
                paint()
                if reset then
                    reset:SetShown((module.db.enabled and true or false) ~= base())
                end
            end
            Kit.AddTooltip(bar, item.title, module.description, box)
            bands[name] = { bar = bar, count = count }
            addEntry(view, band, nil, 4)
            follow(name)
            tag(key, from, function() return at[key] ~= nil end)
        end
        local function makeRow(result, key)
            local name = result.name
            local module = ns.modules[name]
            local from = #view.entries
            if result.kind == "page" then
                -- A tool page: its title and an Open button. The button, or a click on the row,
                -- opens it on the Tools tab, which says what to turn on while it can't open.
                local function open()
                    page.OpenTool(name, result.partKey)
                end
                local row = S.addButtonRow(view, result.title, function() return true end, nil, L.SETTINGS_OPEN,
                    open, L.SETTINGS_OPEN_PAGE, nil, RESULT_INDENT, true)
                row:HookScript("OnMouseUp", open)
                follow(name)
                tag(key, from, function() return listed[key] == true and not resultsFolded[name] end)
                return
            end
            if result.kind == "key" then
                local row = S.addKeyRow(view, module, result.entry, RESULT_INDENT, result.title)
                row:HookScript("OnMouseUp", function()
                    page.Open(name, result.partKey, result.key)
                end)
                follow(name)
                tag(key, from, function() return listed[key] == true and not resultsFolded[name] end)
                return
            end
            local option = Model.Option(module, result.key or result.partKey)
            local part = result.kind == "option" and result.partKey and Model.Option(module, result.partKey)
            local label = part and part.name and option.name .. "  " .. ns.Colors.Gray(part.name) or nil
            local row = S.addOptionRow(view, module, option, NONE, {}, nil, RESULT_INDENT, label)
            if row then
                row:HookScript("OnMouseUp", function()
                    page.Open(name, result.partKey, result.key)
                end)
            end
            follow(name)
            tag(key, from, function() return listed[key] == true and not resultsFolded[name] end)
        end

        ---Stops following the modules it listed: for a list that's being thrown away.
        function places.Release()
            for name in pairs(bound) do
                S.unbind(name, changed)
            end
            view:Hide()
        end
        ---Refreshes the rows if a module they show changed while they were hidden.
        function places.Freshen()
            if stale then
                stale = false
                view.Refresh()
            end
        end
        -- A line under the rows: that there are none, or how many more there are.
        local last = CreateFrame("Button", nil, view)
        last:SetSize(wide, 24)
        local lastText = last:CreateFontString(nil, "OVERLAY", "GameFontDisable")
        lastText:SetPoint("LEFT", 4, 0)
        lastText:SetWidth(wide - 8)
        lastText:SetJustifyH("LEFT")
        last:SetScript("OnClick", function()
            if onNote then
                onNote()
            end
        end)
        -- Lit under the mouse while a click does something, as a result's path is.
        last:SetScript("OnEnter", function()
            if onNote then
                lastText:SetTextColor(HIGHLIGHT_FONT_COLOR:GetRGB())
            end
        end)
        last:SetScript("OnLeave", function()
            lastText:SetTextColor(DISABLED_FONT_COLOR:GetRGB())
        end)
        addEntry(view, last, function() return note ~= nil end)

        ---Shows `items` (Model.SearchLayout's) up to `cap` rows of parts and options, the modules
        ---after the one that reaches it left out, and under them what `noteFor(shown)` gives:
        ---a line of text (nil for none) and what a click on it does. `shown` is how many results
        ---are listed, a module found by itself counting as one.
        function places.Set(items, cap, noteFor)
            wipe(at)
            wipe(listed)
            local rows, shown, emptyGroup = 0, 0, nil
            for i, item in ipairs(items) do
                if item.kind == "group" then
                    emptyGroup = "g:" .. item.key
                    at[emptyGroup] = i
                    if not made[emptyGroup] then
                        makeGroup(item, emptyGroup)
                    end
                elseif item.kind == "module" then
                    if rows >= cap then
                        break
                    end
                    emptyGroup = nil
                    local key = "m:" .. item.name
                    at[key] = i
                    if not made[key] then
                        makeModule(item, key)
                    end
                    local band = bands[item.name]
                    band.count:SetText(item.count > 0 and searching ~= ""
                        and format(ns.Text.Plural(L.SETTINGS_MATCH_COUNT, item.count), item.count) or "")
                    band.bar.SetOpen(not resultsFolded[item.name])
                    if item.matched then
                        shown = shown + 1
                    end
                elseif rows < cap then
                    rows, shown = rows + 1, shown + 1
                    -- A page's apart from its part's, which has the same key.
                    local key = format("%s%s:%s", item.kind == "page" and "p:" or "", item.name,
                        item.key or item.partKey or "")
                    at[key], listed[key] = i, true
                    if not made[key] then
                        makeRow(item, key)
                    end
                end
            end
            if emptyGroup then
                at[emptyGroup] = nil -- its first module is past the cap: no heading over nothing
            end
            local text
            text, onNote = noteFor(shown)
            note = text
            -- In the list's order, each place's rows together, what isn't listed after them.
            local huge = math.huge
            for i, entry in ipairs(view.entries) do
                entry.order = entry.order or i
                entry.rank = entry.key and (at[entry.key] or huge) or huge
            end
            sort(view.entries, function(a, b)
                if a.rank ~= b.rank then
                    return a.rank < b.rank
                end
                return a.order < b.order
            end)
            lastText:SetText(text or "")
            lastText:SetTextColor(DISABLED_FONT_COLOR:GetRGB())
            stale = false
            view.Refresh()
            layoutStack(view)
        end

        ---Lays its rows out again, as they are.
        function places.Layout()
            layoutStack(view)
            if resized then
                resized()
            end
        end
        return places
    end

    -- The tabs ---------------------------------------------------------------------------------
    -- One row, never wrapping: where a longer language doesn't fit, it scrolls sideways with the
    -- mouse wheel, and the open tab is brought into sight.
    local search
    -- Out of a search, for whatever opens instead.
    local function leaveSearch()
        if search and (searching or search:GetText() ~= "") then
            search:SetText("")
        end
        searching = nil
    end
    local gold = NORMAL_FONT_COLOR
    -- In our window, four more tabs at the row's right end, apart from the groups': Key Bindings, and
    -- the pages that are Blizzard's sidebar entries in the panel, each shown in the page's place.
    -- They're outside the row that scrolls, so all four always show (fitTabs places them).
    local extra -- which of them shows: its key in EXTRAS
    local extraTabs = {} -- in EXTRAS' order
    if form.window then
        for _, entry in ipairs(EXTRAS) do
            local key = entry[1]
            local tab = Kit.NewTab(frame, L[entry[2]], form.tabFont, form.tabPad, TAB_HEIGHT, 2)
            function tab.paint()
                tab.SetOpen(extra == key)
            end
            tab:SetScript("OnClick", function()
                page.OpenExtra(key)
            end)
            extraTabs[#extraTabs + 1] = tab
            tabs[key] = tab
        end
    end
    local searchWidth = form.search -- made narrower in the panel where the tabs need it (fitTabs)
    local tabRoom = 0 -- how much of the row the groups' tabs have (fitTabs)
    local tabScroll = CreateFrame("ScrollFrame", nil, frame)
    tabScroll:SetPoint("TOPLEFT", TABS_LEFT, -TAB_TOP)
    tabScroll:SetHeight(TAB_HEIGHT)
    local tabRow = CreateFrame("Frame", nil, tabScroll)
    tabRow:SetHeight(TAB_HEIGHT)
    tabScroll:SetScrollChild(tabRow)
    local tabsWidth = 0
    local rowTabs = {} -- the row's tabs in order, laid out by fitTabs
    local function newRowTab(label)
        local tab = Kit.NewTab(tabRow, label, form.tabFont, form.tabPad, TAB_HEIGHT, 2)
        rowTabs[#rowTabs + 1] = tab
        return tab
    end
    for _, entry in ipairs(Kit.GROUPS) do
        local key, label, blurb = entry[1], entry[2], entry[3]
        local tab = newRowTab(label)
        -- A small dot at the label's top right while a module in the group is marked NEW (the
        -- list's marks go with it). Probe: without the atlas, no dot. fitTabs places it, on the
        -- tab and not on the label: with a dot anchored to it, a label whose tab is laid out
        -- again drew nothing in the Forever client, and neither did the dot (2026-12-27).
        local dot = S.newDot(tab)
        tab.dot = dot
        function tab.paint()
            local open = group == key and not searching and not extra
            if dot then
                dot:SetShown(Model.GroupNew(key))
            end
            tab.SetOpen(open)
        end
        tab:SetScript("OnClick", function()
            leaveSearch() -- a tab is a way out of a search
            extra = nil
            setGroup(key)
        end)
        tab:SetScript("OnEnter", function(self)
            -- No count on Tools, whose list has other groups' pages among its own modules.
            local on, total = Model.GroupCount(key)
            Kit.ShowTooltip(self, label, key == TOOLS and blurb
                or format("%s\n%s", blurb, format(L.SETTINGS_GROUP_COUNT, on, total)))
        end)
        tab:SetScript("OnLeave", Kit.HideTooltip)
        tabs[key] = tab
    end
    local labelWidths = {} -- font -> tab -> its label's width, measured once
    -- Lays the row out: each tab its label and the form's room around it, less room
    -- where that doesn't fit (down to TAB_MIN_PAD each). After that the panel's search box is
    -- narrower (down to SEARCH_MIN). Our window's labels are in the panel's smaller font sooner,
    -- where they'd have less than TAB_EASY_PAD, and the window gets no narrower than they fit at
    -- (S.LeastWidth), so every tab shows in every language; scrolling the row is what's left for a
    -- row that still doesn't fit. Our window's own tabs get the same room as the groups'. Again as our
    -- window is dragged to another size (`wide`, before the page itself is fitted to it). A font set
    -- anew takes its own color, so paint the tabs after.
    local function fitTabs(wide)
        wide = wide or width
        local shown, text = {}, 0
        for _, tab in ipairs(rowTabs) do
            shown[#shown + 1] = tab
        end
        for _, tab in ipairs(extraTabs) do
            shown[#shown + 1] = tab
        end
        local function measure(font)
            local widths = labelWidths[font] or {}
            labelWidths[font] = widths
            text = 0
            for _, tab in ipairs(shown) do
                if not widths[tab] then
                    tab.font = font
                    tab.text:SetFontObject(font)
                    widths[tab] = ns.Text.Width(tab.text)
                end
                tab.label = widths[tab]
                text = text + tab.label
            end
            return font
        end
        local function padFor(room)
            return min(form.tabPad, max(TAB_MIN_PAD, floor((room - text) / #shown)))
        end
        local font = measure(form.tabFont)
        local pad
        if form.window then
            local room = wide - TABS_LEFT - EXTRAS_GAP - TABS_RIGHT
            if text + #shown * TAB_EASY_PAD > room then
                font = measure(FORMS.panel.tabFont)
            end
            pad = padFor(room)
            local right = TABS_RIGHT
            for i = #extraTabs, 1, -1 do
                local tab = extraTabs[i]
                tab:SetSize(tab.label + pad, TAB_HEIGHT)
                tab:SetPoint("TOPRIGHT", -right, -TAB_TOP)
                right = right + tab.label + pad
            end
            tabRoom = wide - TABS_LEFT - EXTRAS_GAP - right
            -- By its right edge too, so it's never over those tabs while the window is being resized.
            tabScroll:SetPoint("TOPRIGHT", -(right + EXTRAS_GAP), -TAB_TOP)
        else
            local function room()
                return wide - TABS_LEFT - searchWidth - 44
            end
            searchWidth = form.search
            pad = padFor(room())
            if text + #shown * pad > room() then
                searchWidth = max(SEARCH_MIN, form.search - (text + #shown * pad - room()))
                pad = padFor(room())
            end
            tabRoom = room()
            tabScroll:SetWidth(tabRoom)
        end
        for _, tab in ipairs(shown) do
            if tab.font ~= font then
                tab.font = font
                tab.text:SetFontObject(font)
            end
        end
        if search then
            search:SetWidth(searchWidth)
        end
        tabsWidth = 0
        for _, tab in ipairs(rowTabs) do
            tab:SetSize(tab.label + pad, TAB_HEIGHT)
            tab:ClearAllPoints()
            tab:SetPoint("LEFT", tabsWidth, 0)
            tab.left = tabsWidth
            if tab.dot then
                -- At the label's top right: it's centered on the tab, and as tall as its font.
                local _, size = tab.text:GetFont()
                tab.dot:SetPoint("CENTER", tab, "CENTER", tab.label / 2 + 3, (size or 12) / 2 - 1)
            end
            tabsWidth = tabsWidth + tab:GetWidth()
        end
        tabRow:SetWidth(max(tabsWidth, 1))
    end
    fitTabs()
    local function scrollTabs(to)
        tabScroll:SetHorizontalScroll(min(max(to, 0), max(tabsWidth - tabRoom, 0)))
    end
    if form.window then
        -- The page waits until a drag of the window's corner settles (page.Resize), since its rows
        -- are made anew at each width. The tabs are only moved, so they keep up with the drag.
        frame:HookScript("OnSizeChanged", function()
            local wide, font = frame:GetWidth(), rowTabs[1].font
            if wide <= 0 then
                return
            end
            fitTabs(wide)
            scrollTabs(tabScroll:GetHorizontalScroll())
            if rowTabs[1].font ~= font then
                for _, tab in pairs(tabs) do
                    tab.paint()
                end
            end
        end)
    end
    -- Scrolls the row so a tab is in sight, where the row doesn't fit.
    local function bringTab(tab)
        if tab.left < tabScroll:GetHorizontalScroll() then
            scrollTabs(tab.left)
        elseif tab.left + tab:GetWidth() > tabScroll:GetHorizontalScroll() + tabRoom then
            scrollTabs(tab.left + tab:GetWidth() - tabRoom)
        end
    end
    tabScroll:EnableMouseWheel(true)
    tabScroll:SetScript("OnMouseWheel", function(self, delta)
        scrollTabs(self:GetHorizontalScroll() - delta * 40)
    end)
    local divider = frame:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(gold.r, gold.g, gold.b, 0.25)
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", TABS_LEFT, -(TAB_TOP + TAB_HEIGHT + 1))
    divider:SetPoint("TOPRIGHT", -TABS_RIGHT, -(TAB_TOP + TAB_HEIGHT + 1))

    -- The list ---------------------------------------------------------------------------------
    local listScroll = Kit.NewScroll(frame, true)
    listScroll:SetPoint("TOPLEFT", 7, -(BODY_TOP + 4 + pad))
    listScroll:SetPoint("BOTTOMLEFT", 7, form.window and 8 or 32) -- the panel's has Key Bindings under it (drawProfile)
    listScroll:SetWidth(form.list)
    local listContent = CreateFrame("Frame", nil, listScroll)
    listContent:SetSize(form.list, 1)
    listScroll:SetScrollChild(listContent)
    local edge = frame:CreateTexture(nil, "ARTWORK")
    edge:SetColorTexture(gold.r, gold.g, gold.b, 0.25)
    edge:SetWidth(1)
    edge:SetPoint("TOPLEFT", paneLeft - 10, -(BODY_TOP + 6))
    edge:SetPoint("BOTTOMLEFT", paneLeft - 10, 14)
    -- In our own window the list and the page each sit in one of Blizzard's sunken boxes, as the
    -- lists in the game's own windows do, in place of the line between them: the panel has
    -- Blizzard's background behind it, the window nothing. Key Bindings has no list beside it, and
    -- sits in one box across both.
    local listBox, pageBox, wideBox
    if form.window then
        edge:SetAlpha(0)
        local function box(shade)
            local inset = ns.Frames.Inset(frame)
            inset:SetFrameLevel(max(frame:GetFrameLevel() - 1, 0)) -- under everything the page draws
            -- No marble: a little more black over the window's own see-through black, so a box
            -- is darker than the window around it, as the inner frame of Blizzard's panel is.
            if inset.Bg and inset.Bg.SetColorTexture then
                inset.Bg:SetColorTexture(0, 0, 0, shade)
            end
            return inset
        end
        listBox, pageBox, wideBox = box(0.4), box(0.25), box(0.25)
        listBox:SetPoint("TOPLEFT", 2, -(BODY_TOP - 2))
        listBox:SetPoint("BOTTOMRIGHT", frame, "BOTTOMLEFT", paneLeft - 14, 2)
        pageBox:SetPoint("TOPLEFT", paneLeft - 10, -(BODY_TOP - 2))
        pageBox:SetPoint("BOTTOMRIGHT", -2, 2)
        wideBox:SetPoint("TOPLEFT", 2, -(BODY_TOP - 2))
        wideBox:SetPoint("BOTTOMRIGHT", -2, 2)
        wideBox:Hide()
    end

    -- "Profile: Raid" while there is more than one profile, so the player knows which one the
    -- checkboxes change: under the list in the panel, and in our window at the top left, in the
    -- strip under its title, where it's a dropdown that switches to another (or opens the page
    -- that makes them), whatever tab is open.
    local profile = frame:CreateFontString(nil, "OVERLAY", form.window and "GameFontDisable" or "GameFontDisableSmall")
    local profilePicker = form.window and Kit.NewMenuDropdown(frame, 170, function(_, root)
        local Profiles = ns.Profiles
        for _, id in ipairs(Profiles.List()) do
            root:CreateRadio(Profiles.Name(id), function()
                return Profiles.Current() == id
            end, function()
                S.SwitchProfile(id)
            end)
        end
        root:CreateDivider()
        root:CreateButton(L.PROFILES_MANAGE, function()
            page.OpenExtra("profiles")
        end)
    end) or nil
    if profilePicker then
        profile:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 60, 11)
        profile:SetText(L.PROFILES_PICK)
        profilePicker:SetPoint("LEFT", profile, "RIGHT", 8, 0)
        Kit.AddTooltip(profilePicker, L.PROFILES_PICK, L.PROFILES_PICK_DESC)
    else
        if form.window then
            profile:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 60, 10)
        else
            profile:SetPoint("BOTTOMLEFT", 9, 31) -- over Key Bindings
        end
        profile:SetWidth(form.window and 320 or form.list)
        profile:SetJustifyH("LEFT")
        profile:SetWordWrap(false)
    end
    local function drawProfile()
        if profilePicker then
            profilePicker:GenerateMenu()
            return
        end
        local Profiles = ns.Profiles
        local shown = Profiles.Count() > 1
        profile:SetShown(shown)
        if not form.window then
            listScroll:SetPoint("BOTTOMLEFT", 7, shown and 48 or 32)
        end
        profile:SetText(format(L.PROFILES_MODULES_NOTE, Profiles.Name(Profiles.Current())))
    end
    ns.Profiles.OnChanged(drawProfile)

    -- The page ---------------------------------------------------------------------------------
    local head = CreateFrame("Frame", nil, frame)
    head:SetPoint("TOPLEFT", paneLeft, -(BODY_TOP + 2 + pad))
    head:SetSize(paneWidth, HEAD)
    if form.window then
        head:SetPoint("TOPRIGHT", -paneRight, -(BODY_TOP + 2 + pad)) -- its buttons follow a resize as it goes
    end
    local pane = Kit.NewScroll(frame)
    pane:SetPoint("BOTTOMRIGHT", -paneRight, 8)
    -- The page starts under the head: under its one line where the form has the room to put the
    -- head's buttons on the title's line (our window), so the description comes right after the
    -- title, and under both lines otherwise, and for a search, whose chips are the second line.
    local headLines -- 1 or 2, as the pane is placed
    local function placePane(lines)
        if lines ~= headLines then
            headLines = lines
            pane:SetPoint("TOPLEFT", paneLeft, -(BODY_TOP + pad + (lines == 1 and HEAD_LINE or HEAD) + 6))
        end
    end
    placePane(2)
    local content = CreateFrame("Frame", nil, pane)
    content:SetSize(paneWidth, 1)
    pane:SetScrollChild(content)
    -- Keeps the shown module's preview at the top of the pane once the page scrolls past it, so it
    -- stays in view beside the options it shows.
    pane:HookScript("OnVerticalScroll", function()
        -- Not under a search's results: the module's page is hidden then, and placing its preview
        -- would show the preview's backing over them.
        local view = not searching and selected and views[selected]
        if view and view.shelf then
            view.shelf.Place()
        end
    end)

    -- Whether a part's band is folded on its module's page (Model.BandFolded, but for one opened to
    -- go to a row in it), and folding or opening it for good.
    local function bandFolded(name, partKey)
        if partKey == nil or bandsOpened[name] and bandsOpened[name][partKey] then
            return false
        end
        return Model.BandFolded(ns.modules[name], partKey)
    end
    local function foldBand(name, partKey, fold)
        if bandsOpened[name] then
            bandsOpened[name][partKey] = nil
        end
        Model.FoldBand(ns.modules[name], partKey, fold)
    end
    -- Whether a look's options show under its one row, and showing them or not.
    local function lookOpen(name, key)
        return looksOpen[name] ~= nil and looksOpen[name][key] == true
    end
    local function openLook(name, key, open)
        looksOpen[name] = looksOpen[name] or {}
        looksOpen[name][key] = open or nil
    end

    -- Scrolls the page to a part's band, or an option's row, and lights it for a moment: a folded
    -- band or look the row is in opens first. One only opened for that isn't saved as opened.
    local function goTo(key, partKey)
        local view = selected and views[selected]
        if not (view and key) then
            return
        end
        if view.ShowFrameFor then
            view.ShowFrameFor(key)
        end
        local opened = false
        if partKey and key ~= partKey and bandFolded(selected, partKey) then
            bandsOpened[selected] = bandsOpened[selected] or {}
            bandsOpened[selected][partKey] = true
            opened = true
        end
        local look = view.folds[key]
        if look and not lookOpen(selected, look) then
            openLook(selected, look, true)
            opened = true
        end
        if opened then
            view.Refresh()
            arrange()
        end
        if partKey and view.ShowPreview then
            view.ShowPreview(partKey)
        end
        S.goToOption(view, key)
    end

    -- The head: one for the page, drawn again for whichever module shows.
    local headBox = newCheckbox(head, 26, function(checked)
        if selected then
            S.setEnabled(selected, checked)
        end
    end)
    headBox:SetPoint("TOPLEFT", 0, -HEAD_TOP)
    local headLock = S.newLock(head, headBox, 26)
    headBox:HookScript("OnEnter", function(self)
        local module = selected and ns.modules[selected]
        if module and module.locked then
            Kit.ShowTooltip(self, module.title or selected, module.lockedText or L.SETTINGS_LOCKED)
        elseif module and module.parts then
            Kit.ShowTooltip(self, module.title or selected, ns.Switch(selected).Description())
        end
    end)
    headBox:HookScript("OnLeave", Kit.HideTooltip)
    -- In Blizzard's Settings page title's font, with its divider along the pane's top, under the
    -- head whichever line the pane starts under. Probe: without the atlas, a faint gold line.
    local headTitle = head:CreateFontString(nil, "OVERLAY", "GameFontHighlightHuge")
    headTitle:SetPoint("LEFT", headBox, "RIGHT", 4, 0)
    local headDivider = head:CreateTexture(nil, "ARTWORK")
    if ns.Frames.HasAtlas(Kit.ART.divider) then
        headDivider:SetAtlas(Kit.ART.divider, true)
    else
        headDivider:SetColorTexture(gold.r, gold.g, gold.b, 0.25)
        headDivider:SetHeight(1)
    end
    headDivider:SetPoint("BOTTOMLEFT", pane, "TOPLEFT", 0, 1)
    headDivider:SetPoint("BOTTOMRIGHT", pane, "TOPRIGHT", 0, 1)
    headTitle:SetJustifyH("LEFT")
    headTitle:SetWordWrap(false)
    -- Examples: every page's samples on or off at once (its previews, and what a module says in
    -- chat), for the account (ns.db.hideExamples), for a player who knows what the options do.
    -- A page is built again when it's next shown with the other choice (choose). On the title's
    -- line in our window, before the links there; in the panel, which hasn't the room, at the
    -- right of the line under it.
    local examples = newCheckbox(head, 22, function(checked)
        ns.db.hideExamples = not checked or nil
        if selected then
            choose(selected)
        end
    end)
    local examplesLabel = head:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    examplesLabel:SetText(L.SETTINGS_EXAMPLES)
    examplesLabel:SetPoint("LEFT", examples, "RIGHT", 2, 0)
    local examplesWidth = 22 + 2 + ns.Text.Width(examplesLabel)
    examples:SetHitRectInsets(0, -(examplesWidth - 22), 0, 0)
    Kit.AddTooltip(examples, L.SETTINGS_EXAMPLES, L.SETTINGS_EXAMPLES_DESC)
    if not form.window then
        examples:SetPoint("BOTTOMRIGHT", head, "BOTTOMRIGHT", -(examplesWidth - 22 + 4), 2)
    end
    -- Reset Page puts the module back to what a reset gives, asking first: a gold link with the undo
    -- arrow the rows have, gray while there's nothing to put back. Open Page opens the module's own
    -- tool page. Both at the right of the title's line, but for Open Page in the panel, which
    -- hasn't the room: on the line under it.
    local resetPage = Kit.NewLink(head, L.SETTINGS_RESET_PAGE, function()
        local name = selected
        local module = name and ns.modules[name]
        if module then
            ns.Confirm("MODULE_DEFAULTS", format(L.SETTINGS_MODULE_DEFAULTS_ASK, module.title or name),
                function() resetModule(name) end)
        end
    end, Kit.UndoAtlas())
    Kit.AddTooltip(resetPage, L.SETTINGS_RESET_PAGE, L.SETTINGS_RESET_PAGE_DESC)
    local openPage = Kit.NewLink(head, L.SETTINGS_OPEN_PAGE, function()
        if selected then
            page.OpenTool(selected)
        end
    end)
    resetPage:SetPoint("TOPRIGHT", -4, -(HEAD_TOP + 3))
    if form.window then
        openPage:SetPoint("RIGHT", resetPage, "LEFT", -HEAD_GAP, 0)
    else
        openPage:SetPoint("BOTTOMLEFT", 4, 2)
    end
    -- The title's room: short of the info icon, and of what's on its line (Reset Page, and in our
    -- window Open Page and Examples too).
    local function titleRoom()
        return paneWidth - 34 - 30 - resetPage:GetWidth() - HEAD_GAP
            - (form.window and openPage:GetWidth() + HEAD_GAP + examplesWidth + HEAD_GAP or 0)
    end
    -- An info icon after the title for a module with limits (Model.Limits), each a line of its
    -- tooltip: what it waits for or can't do, which is the same whatever is set, kept out of the
    -- rows over the options.
    local headInfo = CreateFrame("Button", nil, head)
    headInfo:SetSize(22, 22)
    headInfo:SetNormalTexture("Interface\\common\\help-i")
    headInfo:SetHighlightTexture("Interface\\common\\help-i", "ADD")
    headInfo:SetScript("OnEnter", function(self)
        local module = selected and ns.modules[selected]
        if not module then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(module.title or selected, 1, 1, 1)
        for _, notice in ipairs(Model.Limits(module)) do
            GameTooltip:AddLine(notice.text, gold.r, gold.g, gold.b, true)
            if notice.description then
                local gray = ns.Colors.GRAY_TEXT
                GameTooltip:AddLine(notice.description, gray[1], gray[2], gray[3], true)
            end
        end
        GameTooltip:Show()
    end)
    headInfo:SetScript("OnLeave", Kit.HideTooltip)
    local headNew = S.newLabel(head, headTitle, titleRoom()) -- made again by page.Resize
    -- The whole search's results are named here in the head's place.
    local resultsTitle = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    resultsTitle:SetPoint("TOPLEFT", head, "TOPLEFT", 4, -6)
    resultsTitle:SetWidth(paneWidth - 8)
    resultsTitle:SetJustifyH("LEFT")
    resultsTitle:SetWordWrap(false)
    resultsTitle:Hide()

    -- The module's own tool page, which the head's Open Page opens.
    local function ownPage(module)
        local own = module and Model.Pages(module)[1]
        return own and not own.part and own or nil
    end

    function drawHead()
        local module = selected and ns.modules[selected]
        head:SetShown(module ~= nil and not searching and not extra and not shownTool())
        if not module then
            return
        end
        local locked = module.locked and true or false
        headBox:SetChecked(module.db.enabled and true or false)
        headBox:SetAlpha(locked and 0 or 1)
        headBox:SetEnabled(not locked)
        headLock:SetShown(locked)
        headTitle:SetText(module.title or selected)
        headTitle:SetTextColor(moduleColor(module))
        local own = ownPage(module)
        local after = headNew(Model.ModuleNew(selected) and "new")
        if form.window then
            examples:ClearAllPoints()
            examples:SetPoint("RIGHT", own and openPage or resetPage, "LEFT", -(examplesWidth - 22 + HEAD_GAP), 0)
        end
        examples:SetChecked(not ns.db.hideExamples)
        headInfo:SetShown(#Model.Limits(module) > 0)
        headInfo:ClearAllPoints()
        headInfo:SetPoint("LEFT", headTitle, "LEFT",
            min(ns.Text.Width(headTitle), headTitle:GetWidth()) + after + 4, 0)
        resetPage:SetEnabled(not locked and Model.Changed(module))
        openPage:SetShown(own ~= nil)
        openPage:SetEnabled(Model.PageOpen(module))
    end

    -- A module's rows ----------------------------------------------------------------------------

    -- The description, in at most DESCRIPTION_LINES lines, with the whole of it in a tooltip when
    -- it's cut short.
    local function addDescription(view, module)
        local row = CreateFrame("Frame", nil, view)
        local text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        text:SetPoint("TOPLEFT", 4, 0)
        text:SetWidth(viewWidth - 12)
        text:SetJustifyH("LEFT")
        text:SetJustifyV("TOP")
        -- The height of DESCRIPTION_LINES lines of this font, measured.
        text:SetText(("X\n"):rep(DESCRIPTION_LINES - 1) .. "X")
        local most = text:GetStringHeight()
        text:SetText(module.description or "")
        local height = min(text:GetStringHeight(), most)
        text:SetHeight(height)
        if text.SetMaxLines then
            text:SetMaxLines(DESCRIPTION_LINES) -- longer text ends in "..."
        end
        row:SetSize(viewWidth, height + 4)
        -- Probe: IsTruncated is Mainline's.
        if text.IsTruncated then
            row:EnableMouse(true)
            row:SetScript("OnEnter", function(self)
                if text:IsTruncated() then
                    Kit.ShowTooltip(self, module.title or module.name, module.description)
                end
            end)
            row:SetScript("OnLeave", Kit.HideTooltip)
        end
        addEntry(view, row)
    end

    -- A gray row while `shown()` is true (always without one), such as a Blizzard setting the
    -- module needs being off, with a button that fixes it. ns.CVars.OffNotice makes one for a
    -- CVar. One without a `button` only says so, across the whole row. A notice about another
    -- module's option being off ({ module, key } in `goTo`) gets a button that opens that module
    -- at the option.
    -- The module's own are at the top of its page, less its limits, which the head's info icon
    -- holds (Model.Limits); a part's (`partKey`) are under that part's band.
    local function addNotice(view, module, notice, shown, indent)
        local name = module.name
        local target = notice.goTo and not notice.button
            and Model.Option(ns.modules[notice.goTo.module], notice.goTo.key)
        if target then
            S.addGrayRow(view, notice.text, shown, format(L.SETTINGS_CONFLICT_GO, target.name),
                function()
                    page.Open(Model.Resolve(notice.goTo.module, notice.goTo.key))
                end, notice.description, true, indent)
        else
            S.addGrayRow(view, notice.text, shown, notice.button, function()
                notice.fn()
                ns.RefreshSetting(name)
                -- A CVar can change a moment later (ns.CVars waits out combat).
                if C_Timer then
                    C_Timer.After(0.2, function() ns.RefreshSetting(name) end)
                end
            end, notice.description, nil, indent)
        end
    end

    -- One about a single option (`notice.option`) is under that option's row (a `notice` row of
    -- Model.Rows), unless the option isn't on the page (a Debug one, or gone). On a frame's tab
    -- (`scope`), not those that aren't about the frames (`notice.frames` false).
    local function addNotices(view, module, partKey, indent, scope)
        local limits = {}
        for _, notice in ipairs(Model.Limits(module)) do
            limits[notice] = true
        end
        for _, notice in ipairs(Model.Notices(module)) do
            local option = notice.option ~= nil and Model.Option(module, notice.option)
            local under = option and not option.debug
            if notice.part == partKey and not limits[notice] and not under
                and not (scope and notice.frames == false) then
                addNotice(view, module, notice, notice.shown, indent)
            end
        end
    end

    -- What a module that acts by itself says in chat, as an example with made-up values
    -- (Model.Example): a small gray label, then each line as chat shows it, the addon's name in
    -- front, in the chat font and wrapped to the view. Hidden while it would say nothing as set;
    -- dimmed while `live()` is false (the module off, or a part's band's part).
    local function addExample(view, module, partKey, live)
        local owner = module
        if partKey ~= nil then
            owner = module.partsByKey and module.partsByKey[partKey]
        end
        if module.locked or ns.db.hideExamples or not (owner and owner.example) then
            return
        end
        local indent = partKey and BAND_INDENT or 0
        local row = CreateFrame("Frame", nil, view)
        row:SetWidth(viewWidth)
        local label = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        label:SetPoint("TOPLEFT", 4 + indent, -2)
        label:SetText(L.PREVIEW_EXAMPLE)
        local font = ChatFontNormal and "ChatFontNormal" or "GameFontHighlightSmall"
        local text = row:CreateFontString(nil, "OVERLAY", font)
        text:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -3)
        text:SetWidth(viewWidth - 12 - indent)
        text:SetJustifyH("LEFT")
        local said = {}
        addEntry(view, row, function() return #said > 0 end, 6)
        view.updates[#view.updates + 1] = function()
            local style
            said, style = Model.Example(module, partKey)
            local lines = {}
            for i, line in ipairs(said) do
                lines[i] = ns.ChatText(line, style)
            end
            text:SetText(concat(lines, "\n"))
            row:SetHeight(label:GetStringHeight() + 3 + text:GetStringHeight() + 4)
            row:SetAlpha(live() and 1 or 0.5)
        end
    end

    -- A part's band: Blizzard's expand bar (Kit.NewExpandBar) with its checkbox and name in white, a
    -- size over the options' gold under it, NEW, and while it's folded how many options are under
    -- it toward its right, the undo arrow after it. Never a dropdown: what a part lets the player
    -- pick is a row under the bar. A click on the bar, not on its controls, folds the part's rows
    -- away and opens them again, its arrow following.
    local BAND_FONT = _G.GameFontHighlightMedium and "GameFontHighlightMedium" or "GameFontHighlight"
    local function addBand(view, module, row)
        local part, option = row.part, row.option
        local ofFrame = option.frameOf and option.frame -- on a frame's tab, with that frame's checkbox
        local band = CreateFrame("Frame", nil, view)
        band:SetSize(viewWidth, 32)
        band:EnableMouse(true)
        local bar = Kit.NewExpandBar(band, BAR_HEIGHT)
        bar:SetPoint("LEFT", 0, -2)
        bar:SetPoint("RIGHT", -(S.RESET_SIZE + 4), -2)
        bar:SetScript("OnClick", function()
            foldBand(module.name, part.key, not bandFolded(module.name, part.key))
            if PlaySound and SOUNDKIT then
                PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
            end
            view.Refresh()
            arrange()
        end)
        local function on()
            return S.optionLive(module, option)
        end
        local title = bar:CreateFontString(nil, "OVERLAY", bar.art and BAND_FONT or "GameFontHighlightLarge")
        title:SetJustifyH("LEFT")
        title:SetWordWrap(false)
        title:SetText(ofFrame and part.name .. "  " .. ns.Colors.Gray(option.name) or part.name)
        local count = bar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        count:SetPoint("RIGHT", -(bar.capWidth + 4), 0)
        -- Smaller than the bar, with room around it: the bar's own height pressed on it.
        local box = newCheckbox(bar, 20, function(checked)
            S.setOption(module, option, checked)
            -- Turned on: the sample shows where the part changes something, as picking it does.
            if checked and view.ShowPreview then
                view.ShowPreview(part.key)
            end
        end)
        box:SetPoint("LEFT", 7, 0)
        title:SetPoint("LEFT", box, "RIGHT", 5, 0)
        if row.count > 0 then
            count:SetText(format(ns.Text.Plural(L.SETTINGS_OPTION_COUNT, row.count), row.count))
        end
        local mark = S.newMark(bar, title, viewWidth - 34 - 110, function()
            local at = not ofFrame and Model.Mark(module, part.key)
            -- Open, its new options say so themselves.
            return (at == "new" or bandFolded(module.name, part.key)) and at
        end)
        S.addResetButton(view, band, module, option, nil, on)
        Kit.AddTooltip(bar, part.name, S.optionDescription(option), box)
        view.updates[#view.updates + 1] = function()
            box:SetChecked(S.checked(module, option))
            box:SetEnabled(on())
            if module.db.enabled and not module.locked and ns.PartOn(module, part.key, ofFrame) then
                title:SetTextColor(HIGHLIGHT_FONT_COLOR:GetRGB())
            else
                title:SetTextColor(DISABLED_FONT_COLOR:GetRGB())
            end
            local folded = bandFolded(module.name, part.key)
            bar.SetOpen(not folded)
            count:SetShown(folded)
            mark()
        end
        addEntry(view, band, nil, 14)
        -- Lit on the bar, over its art (the band's own texture would be under the bar).
        local found = S.addFound(view, bar)
        found.highlight:SetDrawLayer("BORDER")
        view.optionRows[part.key], view.optionRows[option.key] = found, found
    end

    -- The module on the right: its description, notices, and preview, then its rows as the model
    -- gives them.
    local function buildView(name)
        local module = ns.modules[name]
        -- A sample of what the module changes, drawn by its own code (Lib/Previews.lua), where it
        -- belongs (Previews.Places): one of the whole page (the module's own, or a stage several
        -- of its parts paint) in the page's one place, and one that is a part's alone in that
        -- part's band, over its options, so a page never shows one part's sample over another's.
        -- A tall one of the page's (the quest tracker, a tooltip) goes in a column at the pane's
        -- right where our window leaves the options the room, and stays there while they scroll
        -- beside it: over them it pushed them off the page. The view is made that much narrower.
        local listedParts = {}
        for _, part in ipairs(Model.Parts(module)) do
            listedParts[part.key] = true
        end
        local pagePreviews, bandPreviews = ns.Previews.Places(module, listedParts)
        -- None while the head's Examples is off, which builds the page again (choose).
        local examplesShown = not ns.db.hideExamples
        if module.locked or not examplesShown then
            pagePreviews, bandPreviews = {}, {}
        end
        local preview = #pagePreviews > 0
        -- Beside only when every one of them goes there: they share the one place, so a short
        -- one would otherwise be drawn small in the column whenever its tab is picked.
        local side = preview and form.window and paneWidth - SIDE_WIDTH - SIDE_GAP >= SIDE_OPTIONS
        for _, each in ipairs(pagePreviews) do
            if side and not ns.Previews.Beside(module, each.part, SIDE_WIDTH) then
                side = false
            end
        end
        -- The column's width: made bigger by the box's corner button, all the options can spare
        -- (they keep SIDE_OPTIONS, so everything can still be set beside the bigger sample).
        local state = previewState[name] or {}
        previewState[name] = state
        local column = max(SIDE_WIDTH, min(SIDE_MOST, paneWidth - SIDE_ROWS - SIDE_GAP))
        local plain = column
        if side and state.big then
            column = max(column, paneWidth - SIDE_OPTIONS - SIDE_GAP)
        end
        viewWidth = side and paneWidth - column - SIDE_GAP or paneWidth
        local view = Kit.NewView(content, viewWidth)
        view:SetPoint("TOPLEFT")
        view.examples = examplesShown
        view.folds = {} -- an option's key -> the look row it's folded into
        setColumns(view, form, viewWidth)
        view.scroll, view.scrollContent = pane, content
        view.top = 8 -- room between the head's divider and the description
        addDescription(view, module)
        addNotices(view, module)
        -- An example of what it says in chat goes right under its Chat Messages row, the
        -- dropdown that picks how the line shows, or turns it off. Only one with no such row keeps the old place: the
        -- module's here, a part's under its band.
        local rows = Model.Rows(module)
        -- A module with frames has a tab for all of them, whose rows these are, and one for each,
        -- whose rows are made the first time it's opened (addRows).
        local frames = Model.Frames(module)
        view.frame = frames and frameShown[name] or nil
        local chatRows = {} -- by part key, false for the module's own
        local function chatKey(partKey)
            local part = partKey and module.partsByKey and module.partsByKey[partKey]
            return part and part.chatKey or not part and (module.chatKey or "chat") or nil
        end
        for _, row in ipairs(rows) do
            if row.kind == "option" and row.option.key == chatKey(row.partKey) then
                chatRows[row.partKey or false] = true
            end
        end
        if not chatRows[false] then
            addExample(view, module, nil, function()
                return module.db.enabled and not module.locked and true or false
            end)
        end
        -- The whole page's previews (Previews.Places: the module's own, then each stage more than
        -- one of its parts paints, once, since a stage is one frame). They share the one place,
        -- the page's own, with a tab each over it where there's more than one, and the one
        -- picked shows (for the session). A part's alone is in its band instead (addBandShelf).
        local previews, shelves = {}, {}
        -- Each is named for what its sample is (Previews.TabOf: the Quest Tracker), since more
        -- than one part draws on it. One with no name of its own is the whole module's, and named
        -- for it.
        for _, each in ipairs(pagePreviews) do
            local key = each.part
            previews[#previews + 1] = { part = key, stage = ns.Previews.StageOf(module, key),
                label = ns.Previews.TabOf(module, key) or module.title or name }
        end
        view.previewAt = previews[state.at or 1] and state.at or 1
        local function relayout()
            if views[selected] == view then
                layoutStack(view)
                content:SetHeight(view:GetHeight())
            end
        end
        local previewTabs
        local function showPreview(at)
            if at == view.previewAt or not shelves[at] then
                return
            end
            view.previewAt = at
            state.at = at
            if view.shelf then
                view.shelf = shelves[at]
            end
            relayout()
            view.Refresh()
        end
        if #previews > 1 then
            previewTabs = newPreviewTabs(view, side and column or paneWidth, previews, showPreview)
        end
        ---Shows the preview a part draws on, where the page has more than one: its own, or the
        ---one on the stage it paints, in the situations where the part changes something
        ---(shelf.ShowPart). Not for a part whose sample is in its band.
        function view.ShowPreview(partKey)
            if bandPreviews[partKey] then
                return
            end
            local stage = ns.Previews.Has(module, partKey) and ns.Previews.StageOf(module, partKey)
            for at, each in ipairs(previews) do
                if each.part == partKey or (stage and each.stage == stage) then
                    showPreview(at)
                    if shelves[at] and shelves[at].ShowPart then
                        shelves[at].ShowPart(partKey)
                    end
                    return
                end
            end
        end
        if side then
            -- In the scroll frame but not in what it scrolls, and cut off at its edges.
            local holder = CreateFrame("Frame", nil, pane)
            holder:SetPoint("TOPRIGHT", pane, "TOPRIGHT", 0, -2)
            holder:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)
            holder:SetWidth(column)
            holder:SetClipsChildren(true)
            holder:SetFrameLevel(pane:GetFrameLevel() + 10)
            holder:Hide()
            local top = 0
            if previewTabs then
                previewTabs:SetParent(holder)
                previewTabs:SetPoint("TOPLEFT")
                top = PREVIEW_TABS + 2
            end
            for at, each in ipairs(previews) do
                local shelf = ns.Previews.NewShelf(holder, module, column, each.part, true)
                shelf:SetPoint("TOPRIGHT", 0, -top)
                shelf:SetShown(at == view.previewAt)
                shelves[at] = shelf
                -- The box's corner button makes the column bigger, with the sample drawn as big
                -- as fits it (up to twice its size), and small again: for the session, and for a
                -- look at a sample too small in the column (the world map). The options keep
                -- their least width beside it, so the page is built again at the new widths.
                if state.big and column > plain then
                    if shelf.SetExpanded then
                        shelf.SetExpanded(true)
                    end
                    shelf.Fit(column, 2, (pane:GetHeight() or 0) > 0 and pane:GetHeight() - top or nil)
                end
                function shelf.OnExpand(on)
                    state.big = on or nil
                    S.unbind(name, view.Changed)
                    view:Hide()
                    views[name] = nil
                    if selected == name then
                        choose(name)
                    end
                end
            end
            view:HookScript("OnShow", function() holder:Show() end)
            view:HookScript("OnHide", function() holder:Hide() end)
            view.updates[#view.updates + 1] = function()
                holder:SetShown(view:IsVisible())
                for at, shelf in ipairs(shelves) do
                    shelf:SetShown(at == view.previewAt)
                end
                if previewTabs then
                    previewTabs.paint(view.previewAt)
                end
                shelves[view.previewAt].Refresh()
            end
        elseif preview then
            if previewTabs then
                addEntry(view, previewTabs, nil, 8)
            end
            for at, each in ipairs(previews) do
                local shelf = ns.Previews.NewShelf(view, module, paneWidth, each.part)
                addEntry(view, shelf, function() return at == view.previewAt end, previewTabs and 2 or 10)
                -- A live preview grows and shrinks to what it shows: the rows under it move with it.
                shelf.OnResize = relayout
                shelves[at] = shelf
            end
            view.shelf = shelves[view.previewAt]
            view.updates[#view.updates + 1] = function()
                if previewTabs then
                    previewTabs.paint(view.previewAt)
                end
                shelves[view.previewAt].Refresh()
            end
        end
        local function on()
            return module.db.enabled and not module.locked and true or false
        end
        local byKey, done = {}, {} -- `done` is made again with each tab's rows
        for _, option in ipairs(module.options or {}) do
            if not option.debug then
                byKey[option.key] = option
            end
        end
        -- The band being made whose part has a sample of its own (`sample`): its key, its bar's
        -- entry and its first row's, its shelf, and whether that's in a column at its right.
        -- Once its last row is made it's finished (endBand).
        local sample
        local fullWidth = viewWidth
        local function narrow(to)
            viewWidth = to
            view:SetWidth(to)
            setColumns(view, form, to)
        end
        -- A big sample of a part's alone (Previews.Beside) is in a column at its band's right where
        -- our window leaves the rows the room, and not where the page's own sample already has the
        -- pane's right. Then every row on the page is made that narrower, not only that band's, so
        -- each control lines up with the ones above and below it: one column down the page's
        -- right, each band's sample in it beside its band. Bars, headers, and the text above the
        -- rows keep the full width.
        local bandColumns = false
        if form.window and not side and fullWidth - SIDE_WIDTH - SIDE_GAP >= SIDE_OPTIONS then
            for partKey in pairs(bandPreviews) do
                if ns.Previews.Beside(module, partKey, SIDE_WIDTH) then
                    bandColumns = true
                end
            end
        end
        local rowWidth = bandColumns and fullWidth - SIDE_WIDTH - SIDE_GAP or fullWidth
        narrow(rowWidth)
        local function endBand()
            local band = sample
            sample = nil
            if not band then
                return
            end
            local first, last = band.first, #view.entries
            -- Where the band ends on screen: its last row that shows (an empty one ends with
            -- its bar), for a sample held at its top to go no lower than.
            local function bandBottom(to)
                for i = to, band.bar, -1 do
                    local frame = view.entries[i].frame
                    if frame:IsShown() then
                        return frame:GetBottom()
                    end
                end
            end
            if not band.column then
                band.shelf.BandBottom = function()
                    return bandBottom(last)
                end
                return
            end
            local shelf = ns.Previews.NewShelf(view, module, SIDE_WIDTH, band.key, true)
            shelf.OnResize = relayout
            view.updates[#view.updates + 1] = shelf.Refresh
            -- Room under the rows for the column where they're shorter than it, so it never
            -- reaches the next band; and the column goes while the band is folded.
            local spacer = CreateFrame("Frame", nil, view)
            spacer:SetSize(1, 1)
            addEntry(view, spacer, function()
                local open = not bandFolded(name, band.key) and view.frame == nil
                shelf:SetShown(open)
                if not open then
                    return false
                end
                local used = 0
                for i = first, last do
                    local entry = view.entries[i]
                    if entry.frame:IsShown() then
                        used = used + (entry.gap or view.gap) + entry.frame:GetHeight()
                    end
                end
                local need = shelf:GetHeight() + BAND_COLUMN_TOP - used
                spacer:SetHeight(max(1, need))
                return need > 0
            end, 0)
            local spacerAt = #view.entries
            -- At the band's top, under its bar; held at the pane's top (under the page's box held
            -- there) while its rows scroll by, and pushed up with the band's end once that comes.
            -- Each band has its own, so nothing changes size under the mouse as the page scrolls.
            local placedY
            shelf:SetScript("OnUpdate", function(self)
                local viewTop, start, paneTop = view:GetTop(), view.entries[band.bar].frame:GetBottom(), pane:GetTop()
                local tall = self:GetHeight()
                if not (viewTop and start and paneTop and tall) then
                    return
                end
                local from = viewTop - start + BAND_COLUMN_TOP
                local held = view.shelf and view.shelf.HeldHeight and view.shelf.HeldHeight() or 0
                local y = max(from, viewTop - paneTop + held)
                local floor = bandBottom(spacerAt)
                if floor then
                    y = max(from, min(y, viewTop - floor - tall))
                end
                if y ~= placedY then
                    placedY = y
                    self:ClearAllPoints()
                    self:SetPoint("TOPRIGHT", view, "TOPRIGHT", 0, -y)
                end
            end)
            shelf:SetPoint("TOPRIGHT", view, "TOPRIGHT", 0, -1)
        end
        -- The page's rows, or with `scope` those of a frame's tab.
        local function addRow(row, scope)
            local kind = row.kind
            local indent = row.partKey and BAND_INDENT or 0
            if sample and row.partKey ~= sample.key then
                endBand()
            end
            local from = #view.entries -- what this row adds, after it
            -- A part's rows grey out with it.
            local live = on
            if row.partKey then
                live = function()
                    return on() and ns.PartOn(module, row.partKey)
                end
            end
            if kind == "header" then
                narrow(fullWidth)
                S.addLine(view, row.small and "GameFontHighlight" or "GameFontHighlightLarge", row.text,
                    row.small and 8 or nil, indent)
                narrow(rowWidth)
            elseif kind == "band" then
                local partKey = row.part.key
                narrow(fullWidth)
                addBand(view, module, row)
                narrow(rowWidth)
                -- A sample that is this part's alone (Previews.Places) goes with its band, and
                -- goes while the band is folded, as its rows do. Its stage is drawn the first
                -- time the band shows, and kept. Where the page has a column (bandColumns), every
                -- band's that fits it is there (Previews.Fits: a small one too, beside rows that
                -- would leave the room empty); else it's over its options.
                if bandPreviews[partKey] and not scope then
                    sample = { key = partKey, bar = #view.entries }
                    sample.column = bandColumns and ns.Previews.Fits(module, partKey, SIDE_WIDTH) or nil
                    sample.first = #view.entries + 1
                end
                addNotices(view, module, partKey, nil, scope)
                if not chatRows[partKey] and not scope then
                    addExample(view, module, partKey, function()
                        return on() and ns.PartOn(module, partKey)
                    end)
                end
                if sample and not sample.column then
                    local shelf = ns.Previews.NewShelf(view, module, viewWidth, partKey, nil, true)
                    addEntry(view, shelf, nil, 8)
                    shelf.OnResize = relayout
                    view.updates[#view.updates + 1] = shelf.Refresh
                    sample.shelf = shelf
                end
            elseif kind == "switch" then
                S.addSwitchRow(view, module, row.part, function()
                    view.ShowPreview(row.partKey)
                end)
                addNotices(view, module, row.partKey, S.SWITCH_INDENT)
            elseif kind == "look" then
                local key = row.key
                S.addLookRow(view, module, row, indent, function()
                    return lookOpen(name, key)
                end, function()
                    openLook(name, key, not lookOpen(name, key))
                    view.Refresh()
                    arrange()
                end)
            elseif kind == "option" then
                if row.fold then
                    view.folds[row.option.key] = row.fold
                    indent = indent + BAND_INDENT
                end
                S.addOptionRow(view, module, row.option, byKey, done, nil, indent)
                if row.option.key == chatKey(row.partKey) and not scope then
                    addExample(view, module, row.partKey, live)
                end
            elseif kind == "conflict" then
                local to = row.otherModule or name
                S.addGrayRow(view, row.conflict.text, function()
                    return Model.ConflictShown(module, row)
                end, not row.beside and format(L.SETTINGS_CONFLICT_GO, row.other.name) or nil, function()
                    page.Open(Model.Resolve(to, row.conflict.key))
                end, nil, true)
            elseif kind == "frames" then
                S.addFramesRow(view, module, row.part, indent)
            elseif kind == "own" then
                S.addOwnRow(view, module, row.option, row.pair, indent)
            elseif kind == "notice" then
                local notice = row.notice
                addNotice(view, module, notice, function()
                    return Model.OptionNoticeShown(module, notice, row.key)
                end)
            elseif kind == "action" then
                local action = row.action
                local function usable()
                    return live() and (not action.available or action.available())
                end
                local shown = action.shown and function() return action.shown(module.db) end
                S.addButtonRow(view, action.name, usable, shown, action.button, S.actionFn(module, action, row.index),
                    S.optionDescription(action), nil, indent)
            elseif kind == "key" then
                S.addKeyRow(view, module, row.entry, indent, row.entry.named and row.entry.name or L.SETTINGS_KEY)
            elseif kind == "page" then
                S.addButtonRow(view, row.page.title, live, nil, L.SETTINGS_OPEN, function()
                    page.OpenTool(name, row.partKey)
                end, nil, nil, indent, true)
            elseif kind == "text" then
                S.addText(view, row.text, indent)
            end
            -- A look's options, and what's under them, show while it's open.
            if row.fold then
                local fold = row.fold
                for i = from + 1, #view.entries do
                    local entry = view.entries[i]
                    local shown = entry.shown
                    entry.shown = function()
                        return lookOpen(name, fold) and (not shown or shown())
                    end
                end
            end
            -- A part's rows (its notices, example, options, Open row, and buttons) go
            -- while its band is folded: all but the band itself.
            local partKey = kind ~= "switch" and row.partKey
            if partKey and not (row.part and row.part.plain) then
                for i = from + 1, #view.entries do
                    local entry = view.entries[i]
                    if not (kind == "band" and i == from + 1) then
                        local shown = entry.shown
                        entry.shown = function()
                            return not bandFolded(name, partKey) and (not shown or shown())
                        end
                    end
                end
            end
        end
        -- Makes a tab's rows (`scope` a frame, nil for All Frames, and the whole of a page with no
        -- frames), which show only while it's the open one.
        local made = {} -- a frame's key, false for All Frames -> its rows by option (view.optionRows)
        local function addRows(scope)
            viewWidth = fullWidth
            narrow(rowWidth)
            done = {}
            view.optionRows = {}
            made[scope or false] = view.optionRows
            local from = #view.entries
            for _, row in ipairs(scope and Model.Rows(module, scope) or rows) do
                addRow(row, scope)
            end
            endBand()
            for i = from + 1, frames and #view.entries or 0 do
                local entry = view.entries[i]
                local shown = entry.shown
                entry.shown = function()
                    return view.frame == scope and (not shown or shown())
                end
            end
            -- The view is as wide as the pane's room again, so each band's column is at its right.
            narrow(fullWidth)
            viewWidth = paneWidth
        end
        if frames then
            local frameTabs = S.newFrameTabs(view, fullWidth, frames, function(frame)
                view.ShowFrame(frame)
            end)
            frameTabs.paint(view.frame)
            local function showSamples()
                for _, shelf in ipairs(shelves) do
                    shelf.ShowFrame(view.frame)
                end
            end
            showSamples()
            addEntry(view, frameTabs, nil, 12)
            view.updates[#view.updates + 1] = function()
                frameTabs.paint(view.frame)
            end
            ---Opens a frame's tab, or All Frames' without one. The page stays where it's scrolled to.
            function view.ShowFrame(frame)
                view.frame, frameShown[name] = frame, frame
                if made[frame or false] then
                    view.optionRows = made[frame or false]
                else
                    addRows(frame)
                end
                showSamples()
                view.Refresh()
                arrange()
            end
            ---Opens the tab that has the row of option or part `key`: the open one where it does.
            function view.ShowFrameFor(key)
                local option = Model.Option(module, key)
                local frame = option and option.frame
                if frame and frame ~= view.frame or not frame and not view.optionRows[key] and view.frame then
                    view.ShowFrame(frame)
                end
            end
        end
        addRows(view.frame)
        -- Refreshed only while it's the module picked on a page that shows: choose() refreshes any
        -- other as it's picked, and the page's OnShow this one.
        function view.Changed()
            if selected == name and frame:IsVisible() then
                view.Refresh()
            end
        end
        S.bind(name, view.Changed)
        return view
    end

    -- The list's rows ----------------------------------------------------------------------------

    -- The whole of a title in a tooltip when the list cuts it short (a longer translation). The
    -- list keeps its width, so the options beside it keep theirs. Probe: IsTruncated is Mainline's.
    local function addCutTooltip(row, text, title)
        if text.IsTruncated then
            row:HookScript("OnEnter", function()
                if text:IsTruncated() then
                    Kit.ShowTooltip(row, title)
                end
            end)
            row:HookScript("OnLeave", Kit.HideTooltip)
        end
    end

    -- Whether the list shows a module's parts under it: while it's the one picked, and its minus
    -- hasn't folded them away.
    local function partsListed(name)
        local set = listFolded[name]
        if set ~= nil then
            return not set
        end
        return selected == name
    end
    local toggles = {} -- a module's list toggle -> its module, put right in arrange

    -- A row of a list on the left, as Blizzard's category buttons: the plus and minus's room at its
    -- left, then `box` (a checkbox made for it by `newBox(row, size)`, or its room left empty), its
    -- name in gold, and a small gray text at its right (`row.count`). A module's row and the row the
    -- Tools tab has for another group's page are both this, so they line up and look alike. Lit while
    -- `isSelected()`, and under the mouse, its checkbox's too.
    local TEXT_LEFT = TOGGLE + 1 + form.row + 2 -- the name, after the checkbox's room
    local function newListRow(stack, isSelected, label, newBox)
        local row = Kit.NewListButton(stack, isSelected)
        row:SetHeight(form.row)
        -- Nil without one, never false: a row's tooltip takes it as a second frame.
        local box = newBox and newBox(row, form.row) or nil
        if box then
            box:SetPoint("LEFT", TOGGLE + 1, 0)
            -- The checkbox takes the mouse from the row, so it keeps the row's highlight.
            box:HookScript("OnEnter", function() Kit.Hover(row, true) end)
            box:HookScript("OnLeave", function() Kit.Hover(row, false) end)
        end
        local text = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        text:SetPoint("LEFT", TEXT_LEFT, 0)
        text:SetJustifyH("LEFT")
        text:SetWordWrap(false)
        text:SetText(label)
        local count = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        count:SetPoint("RIGHT", -4, 0)
        row.text, row.count, row.box = text, count, box
        return row
    end

    -- A module's row (newListRow): a plus or minus for a module with parts (the minus while its
    -- parts are listed under it, the plus otherwise; the same room left empty without), its
    -- checkbox, its name (gold while it's on, gray while off, red while it can't work), NEW while
    -- something in it is, and its parts on of its parts. Clicking it shows the module, and lists
    -- its parts again.
    local function newModuleRow(stack, name)
        local module = ns.modules[name]
        local row = newListRow(stack, function() return selected == name end, module.title or name,
            function(parent, size) return S.newModuleCheck(parent, name, size) end)
        local text, count = row.text, row.count
        -- Picking it lists its parts again, folded or not before. A tool's opens its page while it's on.
        local function pick()
            if group == TOOLS then
                leaveSearch()
                pickTool(name)
                return
            end
            local folded = listFolded[name]
            if folded then
                listFolded[name] = nil
            end
            if searching == "" then
                page.Open(name) -- out of the Key Bindings list, which has no text to clear
            elseif selected ~= name then
                choose(name)
            elseif folded then
                arrange()
            end
        end
        if #Model.Parts(module) > 0 then
            -- Only lists the parts or folds them away: it never shows the module, picked or not.
            local toggle = Kit.NewListToggle(row, TOGGLE, function()
                listFolded[name] = partsListed(name)
                arrange()
            end)
            toggle:SetPoint("LEFT", 1, 0)
            toggle:HookScript("OnEnter", function() Kit.Hover(row, true) end)
            toggle:HookScript("OnLeave", function() Kit.Hover(row, false) end)
            toggles[toggle] = name
        end
        local room = form.list - TEXT_LEFT - 36 -- the count's
        local mark = S.newMark(row, text, room, function() return Model.IsNew(name) and "dot" end)
        addCutTooltip(row, text, module.title or name)
        S.bind(name, function()
            text:SetTextColor(moduleColor(module, gold))
            local on, total = Model.PartCount(module)
            count:SetText(total and format("%d/%d", module.db.enabled and on or 0, total) or "")
            mark()
        end)
        row:SetScript("OnClick", pick)
        return row
    end

    -- The Tools tab's row for another group's page: a checkbox where a module's is (Model.SetToolOn:
    -- the same switch as its module's, or its part's), the page's title, gold while it can open and
    -- gray while not (red while its module can't work), and its module's or part's name small at the
    -- right where that isn't its title too and there's room. Its tooltip says where its module is,
    -- or what to turn on while it can't open.
    local pageRows = {} -- a page's key (Model.ToolKey) -> its row
    local function newPageRow(stack, tool)
        local module = ns.modules[tool.name]
        local row = newListRow(stack, function() return toolKey == tool.key end, tool.title,
            function(parent, size)
                return newCheckbox(parent, size, function(checked)
                    Model.SetToolOn(tool, checked)
                    ns.RefreshSetting(tool.name)
                end)
            end)
        local text, owner, box = row.text, row.count, row.box
        owner:SetWordWrap(false)
        owner:SetText(tool.ownerTitle or "")
        text:SetWidth(min(ns.Text.Width(text) + 2, form.list - TEXT_LEFT - 4))
        -- Only where the whole of it fits after the title (the panel's list is narrow).
        owner:SetShown(ns.Text.Width(owner) + 6 <= form.list - TEXT_LEFT - 4 - text:GetWidth())
        local where = Model.Path(module, tool.part)
        Kit.AddTooltip(row, tool.title, function()
            return Model.ToolNeeds(tool) or where
        end, box)
        -- In step with the module's other checkboxes wherever it changes (/fpp toggle, a profile).
        S.bind(tool.name, function()
            local on = Model.ToolOn(tool)
            box:SetChecked(on)
            if on then
                text:SetTextColor(moduleColor(module, gold))
            else
                text:SetTextColor(DISABLED_FONT_COLOR:GetRGB())
            end
        end)
        row:SetScript("OnClick", function()
            leaveSearch()
            pickTool(tool.key)
        end)
        return row
    end

    -- A part's row under its module: its checkbox and name. Clicking it scrolls the page to its
    -- band.
    local function newPartRow(stack, name, part)
        local module = ns.modules[name]
        local row = Kit.NewListButton(stack, function() return false end)
        row:SetHeight(form.part)
        local indent = TOGGLE + 1 + 14 -- in from its module's checkbox, past the plus and minus
        local text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        text:SetJustifyH("LEFT")
        text:SetWordWrap(false)
        text:SetText(part.name)
        local box = newCheckbox(row, form.part, function(checked) S.setOption(module, part.option, checked) end)
        box:SetPoint("LEFT", indent, 0)
        box:HookScript("OnEnter", function() Kit.Hover(row, true) end)
        box:HookScript("OnLeave", function() Kit.Hover(row, false) end)
        text:SetPoint("LEFT", box, "RIGHT", 2, 0)
        local mark = S.newMark(row, text, form.list - indent - form.part - 8,
            function() return Model.PartNew(module, part.key) and "dot" end)
        Kit.AddTooltip(row, part.name, S.optionDescription(part.option), box)
        S.bind(name, function()
            box:SetChecked(S.checked(module, part.option))
            box:SetEnabled(S.optionLive(module, part.option))
            if module.db.enabled and not module.locked and ns.PartOn(module, part.key) then
                text:SetTextColor(HIGHLIGHT_FONT_COLOR:GetRGB())
            else
                text:SetTextColor(DISABLED_FONT_COLOR:GetRGB())
            end
            mark()
        end)
        row:SetScript("OnClick", function()
            if selected == name and searching ~= "" then
                goTo(part.key, part.key)
            else
                -- Listed under a module that isn't the one shown (its plus): shows it there.
                local listed = listFolded[name]
                page.Open(name, part.key)
                listFolded[name] = listed
                arrange()
            end
        end)
        return row
    end

    -- A group's list, made the first time its tab opens: Blizzard's category header naming the
    -- group (Kit.NewListHeader, the tab's own label; a search leaves the group's list dimmed
    -- under its results, so it keeps naming it), then each module, with its parts under it while
    -- they're listed (partsListed). On Tools, the other groups' pages come before its modules.
    local function listOf(key)
        local stack = lists[key]
        if stack then
            return stack
        end
        stack = Kit.NewStack(listContent, form.list, 1)
        stack:SetPoint("TOPLEFT")
        stack.bottom = 8
        local plate = Kit.NewListHeader(stack, form.list)
        plate.Label:SetText(Kit.GROUP_NAMES[key])
        addEntry(stack, plate)
        for _, tool in ipairs(key == TOOLS and Model.Tools() or {}) do
            if not tool.own then
                pageRows[tool.key] = newPageRow(stack, tool)
                addEntry(stack, pageRows[tool.key], function() return Model.Tool(tool.key) ~= nil end, 2)
            end
        end
        for _, name in ipairs(Model.Modules(key)) do
            rows[name] = newModuleRow(stack, name)
            addEntry(stack, rows[name], nil, 2)
            for _, part in ipairs(Model.Parts(ns.modules[name])) do
                addEntry(stack, newPartRow(stack, name, part), function() return partsListed(name) end)
            end
        end
        lists[key] = stack
        return stack
    end

    -- Search -----------------------------------------------------------------------------------
    -- What a search finds, in the page's place: a list of places (newPlaces), so a module or a
    -- part can be turned on and an option set right there. The chips over it narrow it to a
    -- state. It's drawn a moment after the last key, so typing a word draws its results once.
    local found -- made again by page.Resize
    local function newFound()
        found = newPlaces(content, paneWidth, function()
            if found and searching then
                content:SetHeight(found.view:GetHeight())
            end
        end)
        found.view:SetPoint("TOPLEFT")
        found.view.clip = pane
        found.view:Hide()
    end
    newFound()
    -- The results are ranked best first (Model.Search); past the first MAX_RESULTS, "and N more"
    -- lists the rest when clicked, until the text or the chip changes.
    local showAll = false
    local chipRow = CreateFrame("Frame", nil, frame)
    chipRow:SetPoint("BOTTOMLEFT", head, "BOTTOMLEFT", 0, 2)
    chipRow:SetSize(paneWidth, 20)
    if form.window then
        -- By the head's right edge too, and cut there, so they stay in the window as it's dragged.
        chipRow:SetPoint("BOTTOMRIGHT", head, "BOTTOMRIGHT", 0, 2)
        chipRow:SetClipsChildren(true)
    end
    chipRow:Hide()
    local chips, drawResults = {}, nil
    local chipLeft = 0
    for _, entry in ipairs(STATES) do
        local key, label = entry[1], entry[2]
        local chip = Kit.NewTab(chipRow, label, "GameFontHighlightSmall", 14, 20, 1)
        chip:SetPoint("LEFT", chipLeft, 0)
        chipLeft = chipLeft + chip:GetWidth() + 2
        function chip.paint()
            chip.SetOpen((state or "all") == key)
        end
        chip:SetScript("OnClick", function()
            state = key ~= "all" and key or nil
            showAll = false
            pane:SetVerticalScroll(0)
            drawResults()
        end)
        chips[#chips + 1] = chip
    end
    -- After them, a chip for each group with something found, with how many: a click narrows the
    -- list to that group, and a second one widens it again. None while only one group has any.
    local groupKey -- the group the search is narrowed to, nil for all
    local groupChips = {}
    for _, entry in ipairs(Kit.GROUPS) do
        local key = entry[1]
        local chip = Kit.NewTab(chipRow, entry[2], "GameFontHighlightSmall", 14, 20, 1)
        chip.key = key
        chip:SetScript("OnClick", function()
            groupKey = groupKey ~= key and key or nil
            showAll = false
            pane:SetVerticalScroll(0)
            drawResults()
        end)
        chip:Hide()
        groupChips[#groupChips + 1] = chip
    end
    -- With their counts while they all fit the row, by name alone otherwise, and those that still
    -- don't fit left out (the headings in the list name every group all the same).
    local function placeGroupChips(groups)
        local byKey = {}
        for _, group in ipairs(groups) do
            byKey[group.key] = group
        end
        local function lay(counted)
            local x = chipLeft + 12
            for _, chip in ipairs(groupChips) do
                local group = byKey[chip.key]
                if group then
                    chip.text:SetText(counted and group.name .. " " .. ns.Colors.Gray(group.count) or group.name)
                    chip:SetWidth(ns.Text.Width(chip.text) + 14)
                    chip.left = x
                    x = x + chip:GetWidth() + 2
                end
            end
            return x
        end
        if lay(true) > paneWidth then
            lay(false)
        end
        for _, chip in ipairs(groupChips) do
            local shown = #groups > 1 and byKey[chip.key] ~= nil and chip.left + chip:GetWidth() <= paneWidth
            chip:SetShown(shown)
            if shown then
                chip:ClearAllPoints()
                chip:SetPoint("LEFT", chip.left, 0)
                chip.SetOpen(groupKey == chip.key)
            end
        end
    end

    function drawResults()
        local list = searching and Model.Search(searching, state) or {}
        local items, groups = Model.SearchLayout(list, groupKey)
        local total = #list
        if groupKey then
            total = nil
            for _, group in ipairs(groups) do
                if group.key == groupKey then
                    total = group.count
                end
            end
            if not total then -- nothing in that group any more: every group again
                groupKey = nil
                items = Model.SearchLayout(list)
                total = #list
            end
        end
        found.Set(items, showAll and math.huge or MAX_RESULTS, function(shown)
            if total == 0 then
                return format(L.SETTINGS_NO_MATCH, searching or "")
            elseif shown < total then
                return format(L.SETTINGS_MORE_RESULTS, total - shown), function()
                    showAll = true
                    drawResults()
                end
            end
        end)
        resultsTitle:SetText(format("%s (%d)", _G.SEARCH or "", total))
        content:SetHeight(found.view:GetHeight())
        for _, chip in ipairs(chips) do
            chip.paint()
        end
        placeGroupChips(groups)
    end
    local settle = ns.Frames.Coalesce(function()
        if searching then
            drawResults()
        end
    end, 0.2)

    -- Our window's own pages ------------------------------------------------------------------------
    -- One of our window's own pages (EXTRAS), drawn the first time its tab is clicked. Profiles, the
    -- Changelog, and About are drawn by the function that draws Blizzard's sidebar entry of each: a
    -- second one of the page, as wide as this one, laid out by `shape` as this page is, a list in
    -- the left box and the rest in the right one. Made again after the window's width changes
    -- (Resize), but for Key Bindings, which fits itself to it.
    local extras = {}
    local function extraEntry(key)
        for _, entry in ipairs(EXTRAS) do
            if entry[1] == key then
                return entry
            end
        end
    end
    local function extraFrame(key)
        local holder = extras[key]
        if holder then
            return holder
        end
        holder = CreateFrame("Frame", nil, frame)
        holder:SetPoint("TOPLEFT", 0, -BODY_TOP)
        holder:SetPoint("BOTTOMRIGHT", 0, form.window and 4 or 28) -- over the panel's Key Bindings link
        holder:Hide()
        local build = extraEntry(key)[3]
        -- Where the list and the page beside it are, so the page puts its own list and pane there,
        -- and the edges of a page that's across both.
        local shape = { list = form.list, row = form.row, top = 4 + pad, paneLeft = paneLeft,
            paneRight = paneRight, left = form.window and 16 or 7, right = paneRight, open = function(...)
                page.Open(...)
            end }
        local inner = S.canvasFrame(function(self)
            S[build](self, shape)
        end)
        inner:SetParent(holder)
        inner:SetAllPoints(holder)
        -- Sized here too: the page is made at its frame's width, which anchors alone give late.
        inner:SetSize(width, max(frame:GetHeight() - BODY_TOP, 1))
        holder.inner = inner
        extras[key] = holder
        return holder
    end

    -- The Tools tab -----------------------------------------------------------------------------
    -- A group's tab like the others, whose list also has every other group's tool page (listOf).
    -- What's picked in it shows its page while that can open. Till then one of the tab's own modules
    -- (Console Variables) shows its options, as every module does, and turning it on there puts its
    -- page in their place; its page has an Options link back to them (Kit.AddPageTitle), and its
    -- options Open Page. Another group's page says what to turn on, with a button that does.
    --
    -- The panel hasn't the width for the list and a page: while one shows, the list's rows are a
    -- row of small tabs over it instead.
    --
    -- The page fills the place it's in. In our window that's the page's box, its title on the
    -- line a module's title is on and its rows starting where a module's description does; in the
    -- panel, the canvas under the row of tabs. Each is made the first time it shows.
    local toolHolder = CreateFrame("Frame", nil, frame)
    local TOOL_TOP = form.window and BODY_TOP + pad - 12 or BODY_TOP + STRIP
    local TOOL_LEFT = form.window and paneLeft - 6 or 0
    local TOOL_BOTTOM = form.window and 2 or 0
    toolHolder:SetPoint("TOPLEFT", TOOL_LEFT, -TOOL_TOP)
    toolHolder:SetPoint("BOTTOMRIGHT", 0, TOOL_BOTTOM)
    toolHolder:Hide()
    local toolOff -- what shows in the place of a page that can't open

    -- The holder's size, worked out from the frame's: anchors alone give it a frame late, and a
    -- page is made at its frame's size.
    local function holderSize()
        local height = frame:GetHeight()
        height = height > 0 and height or TOOL_HEIGHT
        return max(width - TOOL_LEFT, 1), max(height - TOOL_TOP - TOOL_BOTTOM, 1)
    end
    -- A frame filling the holder, following it as it's resized.
    local function fill(inner)
        inner:ClearAllPoints()
        inner:SetPoint("TOPLEFT")
        inner:SetPoint("BOTTOMRIGHT")
        inner:SetSize(holderSize())
    end

    -- A page's frame, drawn the first time it shows (one for both Settings pages), taken into
    -- this page's holder (the other Settings page may have had it), and so laid out again at this
    -- one's size.
    local function takeTool(tool)
        local inner = toolPages[tool.owner]
        if not inner then
            inner = S.canvasFrame(function(self)
                tool.owner:BuildPage(self)
            end)
            toolPages[tool.owner] = inner
        end
        if inner:GetParent() == toolHolder then
            inner:Show()
            return
        elseif not frame:IsVisible() then
            return -- the page that's on screen keeps it
        end
        inner:Hide() -- so showing it draws it, the first time
        inner:SetParent(toolHolder)
        fill(inner)
        inner:Show()
    end

    -- The place of a page that can't open: its title, as the page would draw it, a gray line
    -- saying what to turn on (Model.ToolNeeds), and Turn On, which turns those on as its row's
    -- checkbox and their own checkboxes do (Model.TurnOnTool) and so shows the page. The panel's
    -- row of tabs has no room for a checkbox, so there this is the way to turn a page on.
    local function offFrame()
        if toolOff then
            return toolOff
        end
        toolOff = CreateFrame("Frame", nil, toolHolder)
        fill(toolOff)
        toolOff.title = Kit.AddPageTitle(toolOff, "")
        local line = toolOff:CreateFontString(nil, "OVERLAY", "GameFontDisable")
        line:SetPoint("TOPLEFT", 9, -66)
        line:SetPoint("RIGHT", -40, 0)
        line:SetJustifyH("LEFT")
        toolOff.line = line
        toolOff.button = newButton(toolOff, L.SETTINGS_TURN_ON, 110, function()
            local tool = Model.Tool(toolKey)
            if tool then
                Model.TurnOnTool(tool)
                ns.RefreshSetting(tool.name)
            end
        end)
        toolOff.button:SetPoint("TOPLEFT", line, "BOTTOMLEFT", 0, -10)
        return toolOff
    end

    -- The tool whose page's place shows now, nil while the list and a module's options do: another
    -- group's page that's picked, which can be off, or a module of the tab's own whose page can
    -- open, unless the player went to its options.
    function shownTool()
        if group ~= TOOLS or searching or extra then
            return nil
        end
        local tool = Model.Tool(toolKey or selected)
        if tool and (not tool.own or not onOptions and Model.ToolOpens(tool)) then
            return tool
        end
    end

    -- Picks something on the Tools tab by its key (Model.ToolKey, nil for where the tab opens): its
    -- page while that can open, or with `options`, one of the tab's own modules' options.
    function pickTool(key, options)
        local tool = Model.ToolToOpen(key)
        onOptions = options or false
        toolKey = tool and not tool.own and tool.key or nil
        if toolKey then
            lastIn[TOOLS] = toolKey
        end
        choose(tool and tool.own and tool.name or nil)
    end

    -- The panel's row of small tabs over a page: the list's rows, the one picked gold under its
    -- line, the others white while they're on and gray while not. No checkbox, which the row hasn't
    -- the room for: what's off is turned on in the page's place. Where they don't all fit, there's
    -- less room around each (down to STRIP_MIN_PAD), and then the longest titles are cut short, the
    -- whole of each in its tooltip.
    local function newToolStrip()
        local strip = CreateFrame("Frame", nil, frame)
        strip:SetPoint("TOPLEFT", 7, -BODY_TOP)
        strip:SetSize(width - 7 - paneRight, STRIP - 2)
        local list = {}
        for _, tool in ipairs(Model.Tools()) do
            local module = ns.modules[tool.name]
            local tab = Kit.NewTab(strip, tool.title, "GameFontHighlightSmall", STRIP_PAD, STRIP - 2, 1)
            tab.text:SetWordWrap(false)
            tab.key = tool.key
            local about = tool.own and module.description or Model.Path(module, tool.part)
            tab:SetScript("OnEnter", function(self)
                Kit.ShowTooltip(self, tool.title, Model.ToolNeeds(tool) or about)
            end)
            tab:SetScript("OnLeave", Kit.HideTooltip)
            tab:SetScript("OnClick", function()
                if PlaySound and SOUNDKIT then
                    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
                end
                pickTool(tool.key)
            end)
            function tab.paint()
                local picked = (toolKey or selected) == tool.key
                tab.SetOpen(picked)
                if not picked and not Model.ToolOn(tool) then
                    tab.text:SetTextColor(DISABLED_FONT_COLOR:GetRGB())
                end
            end
            list[#list + 1] = tab
        end
        function strip.Layout()
            local shown = {}
            for _, tab in ipairs(list) do
                local listed = Model.Tool(tab.key) ~= nil
                tab:SetShown(listed)
                if listed then
                    tab.paint()
                    shown[#shown + 1] = tab
                end
            end
            local room, most = strip:GetWidth() - 2 * #shown, math.huge
            local labels = 0
            for _, tab in ipairs(shown) do
                labels = labels + tab.wide - STRIP_PAD
            end
            local around = min(STRIP_PAD, max(STRIP_MIN_PAD, floor((room - labels) / max(#shown, 1))))
            -- The most a tab may take: what's left once the ones shorter than that have theirs.
            local widths = {}
            for i, tab in ipairs(shown) do
                widths[i] = tab.wide - STRIP_PAD + around
            end
            table.sort(widths)
            for i, wide in ipairs(widths) do
                local share = math.floor(room / (#widths - i + 1))
                if wide > share then
                    most = share
                    break
                end
                room = room - wide
            end
            local left = 0
            for _, tab in ipairs(shown) do
                local wide = min(tab.wide - STRIP_PAD + around, most)
                tab:SetSize(wide, STRIP - 2)
                tab.text:SetWidth(wide - 4)
                tab:ClearAllPoints()
                tab:SetPoint("LEFT", left, 0)
                left = left + wide + 2
            end
        end
        return strip
    end
    local toolStrip -- made the first time the panel shows a page

    -- Draws a tool's page's place: the page, or what it needs.
    local function drawTool(tool)
        if not form.window then
            toolStrip = toolStrip or newToolStrip()
            toolStrip:Show()
            toolStrip.Layout()
        end
        for _, inner in pairs(toolPages) do
            if inner:GetParent() == toolHolder then
                inner:Hide()
            end
        end
        if toolOff then
            toolOff:Hide()
        end
        local needs = Model.ToolNeeds(tool)
        if not needs then
            takeTool(tool)
            return
        end
        local off = offFrame()
        off.title:SetText(tool.title)
        off.line:SetText(needs)
        off:Show()
    end

    -- Showing ----------------------------------------------------------------------------------

    -- The module being looked at, nil while the page is hidden or shows something else. Moving on
    -- from one that had NEW marks saves that it's been seen, and drops them.
    local function look(name)
        local left = viewing
        viewing = name
        if left and left ~= name and Model.See(left) then
            S.refreshAll()
        end
    end

    -- Shows what the page is on: one of our window's own pages, a search's results, or the list and
    -- the module, or a tool page on the Tools tab.
    function arrange()
        for key, holder in pairs(extras) do
            -- Hidden and shown again, a page is drawn again as things are now. Key Bindings keeps up
            -- by itself: this would end its wait for a key, and list its rows in another order.
            if key ~= extra or not extraEntry(key).fits then
                holder:Hide()
            end
        end
        local tool = shownTool()
        local plain = not tool and not extra -- the list and the page beside it
        listScroll:SetShown(plain or (tool and form.window) or false)
        edge:SetShown(plain)
        pane:SetShown(plain)
        toolHolder:SetShown(tool ~= nil)
        if toolStrip then
            toolStrip:SetShown(tool ~= nil)
        end
        -- One line, but for a search (its chips are the second) and in the panel, whose Examples
        -- checkbox (and a module's Open Page button) is under the title.
        local second = searching or not form.window
        placePane(second and 2 or 1)
        profile:SetAlpha((plain or form.window) and 1 or 0)
        if keysLink then
            keysLink:SetShown(plain or extra == "keys")
        end
        if wideBox then
            wideBox:SetShown(extra == "keys")
            listBox:SetShown(extra ~= "keys")
            pageBox:SetShown(extra ~= "keys")
        end
        listScroll:SetAlpha(searching and 0.4 or 1)
        resultsTitle:SetShown(plain and searching ~= nil)
        chipRow:SetShown(plain and searching ~= nil)
        for _, tab in pairs(tabs) do
            tab.paint()
        end
        drawHead()
        if extra then
            local holder = extraFrame(extra)
            holder:Show()
            holder.inner:Show()
            look(nil)
            return
        end
        for key, stack in pairs(lists) do
            stack:SetShown(key == group)
        end
        local stack = listOf(group)
        stack:Show()
        for toggle, name in pairs(toggles) do
            toggle.SetOpen(partsListed(name))
        end
        layoutStack(stack)
        listContent:SetHeight(stack:GetHeight())
        if tool then
            drawTool(tool)
            look(frame:IsVisible() and selected or nil)
            return
        end
        for name, view in pairs(views) do
            view:SetShown(name == selected and not searching)
        end
        found.view:SetShown(searching ~= nil)
        if searching then
            found.Freshen()
            found.Layout()
            content:SetHeight(found.view:GetHeight())
            look(nil)
            return
        end
        local view = selected and views[selected]
        if view then
            layoutStack(view)
            content:SetHeight(view:GetHeight())
            if view.shelf then
                view.shelf.Place()
            end
        end
        look(frame:IsVisible() and selected or nil)
    end

    -- Shows `name` on the right (nil for none), and its parts under it in the list.
    function choose(name)
        selected = name
        if name then
            lastIn[group] = name
            ns.db.settingsModule = name
            -- One built with Examples the other way (the head's, here or on the other page) is
            -- built again.
            local view = views[name]
            if view and view.examples ~= not ns.db.hideExamples then
                S.unbind(name, view.Changed)
                view:Hide()
                views[name] = nil
            end
            if not views[name] then
                views[name] = buildView(name)
            end
            views[name].Refresh()
        end
        for _, row in pairs(rows) do
            Kit.Paint(row)
        end
        for _, row in pairs(pageRows) do
            Kit.Paint(row)
        end
        pane:SetVerticalScroll(0)
        arrange()
    end

    -- Opens a group's tab, on a module, else the one last picked in it, or its first. On Tools
    -- `name` is a Model.ToolKey, and with `options` it opens at a module's options (pickTool).
    function setGroup(key, name, options)
        group = key
        ns.db.settingsGroup = key
        bringTab(tabs[key])
        listOf(key)
        listScroll:SetVerticalScroll(0)
        toolKey = nil
        if key == TOOLS then
            pickTool(name or lastIn[key], options)
        else
            choose(name or lastIn[key] or Model.Modules(key)[1])
        end
    end

    local function searchFor(text)
        searching = text ~= "" and text or nil
        showAll = false
        if searching then
            extra = nil
            pane:SetVerticalScroll(0)
            settle()
        end
        arrange()
    end
    -- In our window it says what it searches, with room to; the panel's hasn't it.
    local modules = #Model.All()
    search = Kit.AddSearchBox(frame, nil, form.window
        and format(ns.Text.Plural(L.SETTINGS_SEARCH_MODULES, modules), modules) or _G.SEARCH or "", searchFor)
    if search then
        search:ClearAllPoints()
        if form.window then
            -- At the right of the strip under its title, on every tab.
            search:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -30, 8)
        else
            search:SetPoint("TOPRIGHT", -30, -(TAB_TOP + 2))
        end
        search:SetWidth(searchWidth)
    end

    -- The panel's way to Key Bindings, under its list: its tab row has no room for another tab. A
    -- second click goes back to the page.
    if not form.window then
        keysLink = Kit.NewLink(frame, L.SETTINGS_KEYS, function()
            if extra == "keys" then
                extra = nil
                arrange()
            else
                page.OpenExtra("keys")
            end
        end)
        keysLink:SetPoint("BOTTOMLEFT", 9, 6)
        Kit.AddTooltip(keysLink, L.SETTINGS_KEYS, L.SETTINGS_KEYS_DESC)
    end

    ---Shows a module, scrolled to one of its parts or options, which lights up for a moment. One of
    ---the Tools tab's shows its options, not its page (page.OpenTool).
    ---@param name string a module on the page
    ---@param partKey? string
    ---@param key? string an option's
    function page.Open(name, partKey, key)
        local module = name and ns.modules[name]
        if not (module and Model.Listed(module)) then
            return
        end
        leaveSearch()
        extra = nil
        listFolded[name] = nil
        setGroup(Kit.GroupOf(module), name, true)
        goTo(key or partKey, partKey)
    end

    ---Shows one of our window's own pages in the page's place: "keys", "profiles", "changelog", or
    ---"about". The panel has only "keys": the rest are Blizzard's entries there.
    ---@param key string
    ---@return boolean shown
    function page.OpenExtra(key)
        if not extraEntry(key) or not (form.window or key == "keys") then
            return false
        end
        leaveSearch()
        extra = key
        arrange()
        return true
    end

    ---Shows a module's tool page, or its part's, on the Tools tab: the page while it can open, and
    ---where to turn it on while it can't. A page the tab doesn't list opens its module instead.
    ---@param name string
    ---@param partKey? string
    function page.OpenTool(name, partKey)
        local key = Model.ToolKey(name, partKey)
        if Model.Tool(key) then
            leaveSearch()
            extra = nil
            setGroup(TOOLS, key)
        else
            page.Open(name, partKey)
        end
    end

    ---Lays the page out again, after a module changed or something a row shows by did. A hidden
    ---page waits for its OnShow, which refreshes and lays out everything.
    function page.Relayout()
        if not frame:IsVisible() then
            return
        end
        drawProfile()
        arrange()
    end

    ---Fits the page to its frame's width after that changed (our window, resized). Every row is
    ---made at the page's width, so the modules' views and the search's list are thrown away and
    ---made again as each is next shown. The frame's height needs nothing: the list and the page
    ---are anchored to its bottom.
    function page.Resize()
        local now = frame:GetWidth()
        if now <= 0 or now == width then
            return
        end
        width = now
        paneWidth = width - paneLeft - paneRight
        viewWidth = paneWidth
        fitTabs()
        scrollTabs(tabScroll:GetHorizontalScroll())
        head:SetWidth(paneWidth)
        content:SetWidth(paneWidth)
        resultsTitle:SetWidth(paneWidth - 8)
        chipRow:SetWidth(paneWidth)
        headNew(false)
        headNew = S.newLabel(head, headTitle, titleRoom())
        for name, view in pairs(views) do
            S.unbind(name, view.Changed)
            view:Hide()
        end
        wipe(views)
        for key, holder in pairs(extras) do
            if not extraEntry(key).fits then
                holder:Hide()
                S.dropPage(holder.inner)
                extras[key] = nil
            end
        end
        found.Release()
        newFound()
        if searching then
            drawResults()
        end
        choose(selected)
    end

    -- Opens where the player last was, or on the first module with something new to see.
    local first = Model.FirstNew() or ns.db.settingsModule
    local module = first and ns.modules[first]
    if module and Model.Listed(module) then
        setGroup(Kit.GroupOf(module), first)
    else
        setGroup(Kit.GROUP_NAMES[ns.db.settingsGroup] and ns.db.settingsGroup or Kit.GROUPS[1][1])
    end
    drawProfile()
    -- After /fpp or a preset changed things while the page was closed, and for notices.
    frame:HookScript("OnShow", function()
        S.refreshAll()
        -- Examples turned the other way on the other page since this one was built.
        local view = selected and views[selected]
        if view and view.examples ~= not ns.db.hideExamples then
            choose(selected)
        end
    end)
    frame:HookScript("OnHide", function()
        look(nil)
    end)
    S.followCVars(frame)
    S.followKeys(frame)
    return page
end
