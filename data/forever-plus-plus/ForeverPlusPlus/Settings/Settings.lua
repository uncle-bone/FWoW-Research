-- The "Forever++" pages in the game's Settings > AddOns list. Few entries, so the sidebar stays
-- short:
--   Forever++        the Settings page (Page.lua): a tab per group, the group's modules in a list
--                    with their parts, and the picked module's page. The only place modules turn on
--                    and off. Every tool page a module draws itself (`BuildPage`) is on its
--                    Tools tab, the last of the groups' tabs.
--     Profiles       which profile this character and new characters use, and the profiles with
--                    who uses each, to make, rename, delete, share, and move characters between
--                    (Profiles.lua)
--     Changelog      the releases in Changelog.lua in a list, with the selected one's notes beside
--                    it, and a By Module checkbox and a search box at the top
--     About          what the addon is, how many modules are on, the version, links, and the /fpp
--                    commands
-- Without subpages (an older Settings API), the Settings page is the only page.
--
-- This file has what the pages share, through `S` (ns.SettingsUI): the rows a module's options
-- are drawn with (the Debug page's too), the NEW label, the Defaults popup, and what keeps every
-- page in step with what's saved. Model.lua, before it, says what the Settings page shows;
-- Page.lua draws it; Changelog.lua and About.lua draw theirs, and Debug.lua the Debug module's
-- rows. The pieces a drawn page is made of are in Lib/SettingsKit.lua.
local _, ns = ...

local ipairs, pairs, next, format, type, sort = ipairs, pairs, next, string.format, type, table.sort
local strlower = string.lower
local min, max, tostring, concat = math.min, math.max, tostring, table.concat
local InCombatLockdown, CreateFrame = InCombatLockdown, CreateFrame
local wipe = wipe
local C_Timer = C_Timer
local L = ns.L
local hasTemplate = ns.Frames.HasTemplate
local Kit = ns.SettingsKit
local Model = ns.SettingsModel
local showTooltip, addTooltip = Kit.ShowTooltip, Kit.AddTooltip
local newCheckbox, newButton = Kit.NewCheckbox, Kit.NewButton
local addEntry, layoutStack = Kit.AddEntry, Kit.Layout

-- What the Settings files share. Page.lua, Debug.lua, Changelog.lua and About.lua load after this
-- one and add the functions that draw their parts (S.NewPage, S.AddDebugRows, S.BuildChangelog,
-- S.BuildAbout).
local S = {}
ns.SettingsUI = S

local mainCategory -- the Settings page, the top Forever++ entry, for /fpp
local mainPage -- that page, once it's been shown (S.NewPage)
local mainFrame -- and the frame Blizzard's panel shows it in
local pending -- where it opens, asked for before it was built: { name, partKey, key, tool }
local aboutCategory -- the About page, for ns.OpenAbout

-- Opens a Forever++ page (after combat, if the player is in combat).
local function open(category)
    if not (category and Settings.OpenToCategory and category.GetID) then
        return false
    end
    if InCombatLockdown() then
        ns.Print(L.SETTINGS_AFTER_COMBAT)
    end
    -- Opening Settings from an addon makes the controller navigation print its yellow "Interface
    -- action failed" line, with nothing failed: kept out of chat (Lib/Chat.lua).
    ns.Chat.QuietRefusals()
    ns.AfterCombat(function()
        -- Through the client when it can: it opens the panel from its own event, so Blizzard's
        -- pages (and the pooled rows they share) aren't set up while our code is running, which
        -- taints them (the Nameplates preview and Discord buttons then error).
        if C_SettingsUtil and C_SettingsUtil.OpenSettingsPanel then
            C_SettingsUtil.OpenSettingsPanel(category:GetID())
        else
            Settings.OpenToCategory(category:GetID())
        end
    end)
    return true
end

-- A frame for a page drawn by `build(frame)` instead of from settings, such as a list. Settings
-- needs the frame now, so it starts empty and is filled the first time it's shown. It starts
-- hidden: a new frame is shown, and Settings showing a frame that already is doesn't fire OnShow,
-- which would leave the page empty until the player left it and came back.
local function canvasFrame(build)
    local frame = CreateFrame("Frame")
    frame:Hide()
    local built = false
    frame:SetScript("OnShow", function(self)
        if not built then
            built = true
            build(self)
        end
    end)
    return frame
end
S.canvasFrame = canvasFrame

local function addCanvasPage(category, name, build)
    return Settings.RegisterCanvasLayoutSubcategory(category, canvasFrame(build), name)
end

-- Our Defaults popup, laid out like Blizzard's own (the main choice left of Cancel, the other right
-- of it) and sized like a plain confirmation: Recommended Defaults | Cancel | Presets..., the last
-- a menu of Forever++'s presets (Lib/Presets.lua). A preset bases the profile in use on it;
-- Recommended Defaults on none. With more than one profile, it says it resets the profile in use
-- (Lib/Profiles.lua). The Profiles page's Reset opens it: the one way to reset everything.
function S.AskDefaults()
    local Profiles = ns.Profiles
    local text = L.DEFAULTS_ASK
    if Profiles.Count() > 1 then
        text = format(L.DEFAULTS_ASK_PROFILE, Profiles.Name(Profiles.Current()))
    end
    ns.ConfirmButtons("DEFAULTS_CHOICE", text, {
        { text = L.DEFAULTS_RECOMMENDED, fn = function() ns.ApplyPreset() end },
        ns.Presets.MenuButton(ns.UsePreset),
    })
end

-- NEW labels ----------------------------------------------------------------------------------
-- What's marked NEW is the model's to say (Model.MarkNew, Model.IsNew, Model.Mark). The word goes
-- once, after the name of the thing that is new: a module, a part, or an option. What only has
-- something new in it (a tab, a module or part in the list, a page's head, a folded row) gets a
-- small dot instead, so one new option doesn't light up four words. A module's marks stay while it
-- shows, and go once the player has clicked it and moved on (to another module, or off the page).

-- Blizzard's NEW label, the one its own new settings get, at the size they get it (its Settings
-- panel's are at 0.8) and without the pulse. Probe: both templates are Mainline's (Forever's own
-- source, build 71619, has them).
local LABEL_SCALE = 0.8
local LABEL = hasTemplate("NewFeatureLabelNoAnimateTemplate") and "NewFeatureLabelNoAnimateTemplate"
    or "NewFeatureLabelTemplate"
local function canLabel()
    return hasTemplate(LABEL)
end

local TAG_GAP = 6 -- between a text's end and its label
local TAG_PADDING = 8 -- the room a label takes after its text, besides its own text
local DOT = 12 -- the dot's art, which has a faint glow around it

---The small dot that says something in here is new, hidden: `size` square, or the marks' size. Nil
---without its atlas.
---@param parent table
---@param size? number
---@return table? dot a texture for the caller to place
function S.newDot(parent, size)
    if not ns.Frames.HasAtlas(Kit.ART.newDot) then
        return nil
    end
    local dot = parent:CreateTexture(nil, "OVERLAY")
    dot:SetAtlas(Kit.ART.newDot)
    dot:SetSize(size or DOT, size or DOT)
    dot:Hide()
    return dot
end

-- A function that marks `text`, a font string, just after its end: with "new" (or true) the NEW
-- label, with "dot" the dot (the label where this client hasn't its art), else nothing. The text is
-- at most `room` wide, less the mark's room while one shows. It returns how far past the text's end
-- the mark reaches (0 with none), for something after it. Each is made the first time it's needed.
local function newLabel(parent, text, room)
    local label, dot
    return function(mark)
        if mark == "dot" and not dot then
            dot = S.newDot(parent)
        end
        local dotted = mark == "dot" and dot ~= nil
        local worded = mark and not dotted
        if worded and not label and canLabel() then
            label = CreateFrame("Frame", nil, parent, LABEL)
            label:SetScale(LABEL_SCALE)
        end
        local tag = 0
        if dotted then
            tag = DOT
        elseif worded and label and label.Label then
            tag = ns.Text.Width(label.Label) * LABEL_SCALE -- Blizzard's own NEW, in the game's language
        elseif worded then
            tag = 26 * LABEL_SCALE
        end
        local full = ns.Text.Width(text)
        text:SetWidth(min(full + 2, room - (mark and tag + TAG_PADDING or 0)))
        -- After the text's end, or where it's cut short.
        local from = min(full, text:GetWidth()) + (dotted and TAG_GAP / 2 or TAG_GAP)
        if dot then
            dot:ClearAllPoints()
            dot:SetPoint("LEFT", text, "LEFT", from, 0)
            dot:SetShown(dotted)
        end
        if label then
            -- Half the label's text past where it starts: the template centers its text on the
            -- frame. Its offsets are in its own scale.
            label:ClearAllPoints()
            label:SetPoint("CENTER", text, "LEFT", (from + tag / 2) / LABEL_SCALE, 0)
            label:SetShown(worded and true or false)
        end
        return mark and TAG_GAP + tag or 0
    end
end
S.newLabel = newLabel

-- An update that marks `text` as `getMark()` says, as newLabel's function takes it.
local function newMark(parent, text, room, getMark)
    local show = newLabel(parent, text, room)
    return function()
        return show(getMark())
    end
end
S.newMark = newMark

-- Keeping in step -----------------------------------------------------------------------------
-- Every change goes through ns.SetEnabled and ns.SetOption, and Core tells of each
-- (ns.OnModuleChanged), so whatever shows a module is put back to what's saved wherever it shows:
-- /fpp, a preset, the Minimap Button, and every page agree.

local bound = {} -- module name -> functions that put what shows of it back to what's saved
local live = {} -- the Settings pages that are built, each with Relayout()

---Runs `fn` now and whenever the module changes; not now with `later`, for rows still being made.
---@param name string
---@param fn fun()
---@param later? boolean
function S.bind(name, fn, later)
    local list = bound[name]
    if not list then
        list = {}
        bound[name] = list
    end
    list[#list + 1] = fn
    if not later then
        fn()
    end
end
local bind = S.bind

---Stops running `fn` when the module changes: for a view that's thrown away.
---@param name string
---@param fn fun()
function S.unbind(name, fn)
    local list = bound[name]
    for i = #(list or {}), 1, -1 do
        if list[i] == fn then
            table.remove(list, i)
        end
    end
end

-- The frames of pages thrown away (our window's Profiles, Changelog, and About, made again at a
-- new width), so a page that keeps what it built stops drawing one.
local dropped = setmetatable({}, { __mode = "k" })

---Says a page's frame is thrown away.
---@param frame table
function S.dropPage(frame)
    dropped[frame] = true
    frame:Hide()
end

---Whether a page's frame was thrown away.
---@param frame table
---@return boolean
function S.pageDropped(frame)
    return dropped[frame] == true
end

-- Lays every built page out again: a row's `shown`, a count, a height may have changed.
local function relayout()
    for _, page in ipairs(live) do
        page.Relayout()
    end
end

---Adds a built Settings page to those laid out again when something changes.
---@param page table one of S.NewPage's
function S.addLive(page)
    live[#live + 1] = page
end

local function refreshModule(name)
    for _, fn in ipairs(bound[name] or {}) do
        fn()
    end
    relayout()
end

---Puts everything that shows any module back to what's saved, each once: one function can follow
---many modules (a search's results).
function S.refreshAll()
    local ran = {}
    for _, list in pairs(bound) do
        for _, fn in ipairs(list) do
            if not ran[fn] then
                ran[fn] = true
                fn()
            end
        end
    end
    relayout()
end

local function setEnabled(name, on)
    ns.Switch(name).Set(on)
    ns.RefreshSetting(name)
end
S.setEnabled = setEnabled

-- Ticking a part's checkbox starts just that part (ns.PartControl), and its checkbox for one frame
-- just that part on that frame.
function S.optionSwitch(module, option)
    if option.toggle then
        return ns.PartControl(module, option.key)
    elseif option.frameOf then
        return ns.PartControl(module, option.frameOf, option.frame)
    end
end

function S.optionLive(module, option)
    -- Choose the output before enabling a module or part that would create a general macro.
    if option.prepare and not option.requires then
        local control = ns.Switch(option.part and module.name .. ":" .. option.part or module.name)
        return control and control.Offered() and (not option.available or option.available())
    end
    local switch = S.optionSwitch(module, option)
    if switch and not module.db.enabled then
        return switch.Offered() and (not option.available or option.available())
    end
    return ns.OptionOn(module, option)
end

function S.checked(module, option)
    local switch = S.optionSwitch(module, option)
    if switch then
        return switch.IsOn()
    end
    return module.db[option.key] and true or false
end

local function setOption(module, option, value)
    local switch = S.optionSwitch(module, option)
    if switch then
        switch.Set(value)
    else
        ns.SetOption(module.name, option.key, value)
    end
    ns.RefreshSetting(module.name)
end
S.setOption = setOption

-- Options -------------------------------------------------------------------------------------
-- The pieces a module's options are drawn with.

-- A slider option's value as its label shows it (Kit.SliderText).
local sliderText = Kit.SliderText

-- A module's button `action` (`{ name, button, description, fn }`, and `confirm`, a question to
-- ask before `fn` runs, with `key` naming its popup so a command can ask the same one) as the
-- function its button calls.
local function actionFn(module, action, i)
    if not action.confirm then
        return action.fn
    end
    local key = action.key or format("%s_ACTION%d", module.name:upper(), i)
    return function()
        ns.Confirm(key, action.confirm, action.fn)
    end
end
S.actionFn = actionFn

local ROW_HEIGHT = 26 -- an option's row, as in Blizzard's lists
local INDENT = 10 -- an option under another (`requires`)
local CONTROL_LEFT = 165 -- where an option's control starts, after its name, unless the view says

-- A padlock, Blizzard's own (the group finder's, the quest log's), for a locked module. Probe: the
-- atlases are Mainline's, seen in the Forever UI source (build 70862); the file is older art.
local LOCK_ATLAS = ns.Frames.FirstAtlas("LFG-lock", "groupfinder-icon-lock", "QuestSharing-Padlock")
local LOCK_FILE = "Interface\\LFGFrame\\UI-LFG-ICON-LOCK"

---A padlock `size` square over `box`, a checkbox that stays for its place and the mouse.
---@param parent table
---@param box table
---@param size number
---@return table lock the texture
function S.newLock(parent, box, size)
    local lock = parent:CreateTexture(nil, "OVERLAY")
    lock:SetSize(size * 0.75, size * 0.75)
    lock:SetPoint("CENTER", box)
    if LOCK_ATLAS then
        lock:SetAtlas(LOCK_ATLAS)
    else
        lock:SetTexture(LOCK_FILE)
    end
    return lock
end

-- The module's on/off checkbox, kept in step with its other ones. A locked module (`locked`, one
-- the game broke) shows a padlock in its place instead, saying why on hover; its notice says more.
local function newModuleCheck(parent, name, size)
    local module = ns.modules[name]
    local box = newCheckbox(parent, size, function(checked) setEnabled(name, checked) end)
    if module.locked then
        -- The box stays for its place and the mouse (the row's highlight), unseen and unclickable.
        box:SetAlpha(0)
        box:SetEnabled(false)
        S.newLock(parent, box, size)
        box:HookScript("OnEnter", function(self)
            Kit.ShowTooltip(self, module.title or name, module.lockedText or L.SETTINGS_LOCKED)
        end)
        box:HookScript("OnLeave", Kit.HideTooltip)
        return box
    end
    if module.parts then
        box:HookScript("OnEnter", function(self)
            Kit.ShowTooltip(self, module.title or name, ns.Switch(name).Description())
        end)
        box:HookScript("OnLeave", Kit.HideTooltip)
    end
    bind(name, function()
        box:SetChecked(module.db.enabled and true or false)
    end)
    return box
end
S.newModuleCheck = newModuleCheck

-- Blizzard's slider with steppers for a slider option (Kit.NewSlider). Probe: Mainline's.
local function newSlider(parent, module, option, width)
    return (Kit.NewSlider(parent, width, option, function()
        return module.db[option.key]
    end, function(value)
        value = ns.SliderValue(option, value)
        -- Setting it back to what's saved (a refresh) changes nothing.
        if value and value ~= module.db[option.key] then
            setOption(module, option, value)
        end
    end))
end

-- Blizzard's menu dropdown for an option with `choices` (Kit.NewDropdown), or for a color option
-- (`swatches`) one with each color's square and Custom... (Kit.NewColorDropdown). Probe: Mainline's.
local function newDropdown(parent, module, option, width)
    if option.swatches then
        local function get()
            return module.db[option.key]
        end
        return Kit.NewColorDropdown(parent, width, option, get, function(value)
            setOption(module, option, value)
        end, function(value)
            -- The picker's Cancel: what was there. At its base it was most likely never set, so
            -- forget the choice rather than save the base as one.
            if value == ns.BaseValue(module, option.key) then
                ns.ResetOption(module.name, option.key)
                ns.RefreshSetting(module.name)
            elseif value ~= get() then
                setOption(module, option, value)
            end
        end)
    end
    local dropdown = Kit.NewDropdown(parent, width, function()
        return option.choices
    end, function()
        return module.db[option.key]
    end, function(value)
        setOption(module, option, value)
    end)
    if dropdown and option.mixedText and dropdown.SetDefaultText then
        dropdown:SetDefaultText(option.mixedText)
    end
    return dropdown
end

-- Moves `scroll` so `frame`, in its `content`, is at the top, or under `shelf`, a preview that
-- stays at the top while the page scrolls past it. With `onlyIfHidden`, only when the frame is
-- below what shows. After a frame, once the new layout's sizes are known.
local function scrollTo(scroll, content, frame, onlyIfHidden, shelf)
    if not (C_Timer and frame) then
        return
    end
    C_Timer.After(0, function()
        local top, inner = content:GetTop(), frame:GetTop()
        if not (top and inner) then
            return
        end
        local held = shelf and shelf:GetTop()
        if held and held > inner and shelf.Holds() then
            inner = inner + shelf:GetHeight() + 4
        end
        if onlyIfHidden then
            local bottom, height = frame:GetBottom(), scroll:GetHeight()
            if not (bottom and height and top - bottom > scroll:GetVerticalScroll() + height) then
                return
            end
        end
        local range = scroll:GetVerticalScrollRange() or 0
        scroll:SetVerticalScroll(min(max(top - inner - 4, 0), range))
    end)
end

-- Rows ----------------------------------------------------------------------------------------
-- A view (Kit.NewView) is a stack of rows: a name on the left and its control after, from
-- `view.controlLeft` on when the view says where (the Settings page's control column), else
-- CONTROL_LEFT. Its `updates` put its controls back to what's saved.

local function controlLeft(view)
    return view.controlLeft or CONTROL_LEFT
end

-- How wide a row is: the view, or on a wide one what `S.setColumns` leaves it, so the undo arrow and
-- the hover wash end just past the control.
local function rowWidth(view)
    return view.rowWidth or view:GetWidth()
end

-- A row: `text` on the left, gold while `on()` and grey otherwise, and the space after it for a
-- control. Shown only while `shown()` is true, when given.
local function addRow(view, text, indent, on, shown)
    local row = CreateFrame("Frame", nil, view)
    row:EnableMouse(true)
    row:SetWidth(rowWidth(view))
    local label = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("LEFT", 4 + indent, 0)
    label:SetWidth(controlLeft(view) - 8 - indent)
    label:SetJustifyH("LEFT")
    label:SetText(text)
    row:SetHeight(max(ROW_HEIGHT, label:GetStringHeight() + 8))
    addEntry(view, row, shown)
    if on then
        view.updates[#view.updates + 1] = function()
            label:SetFontObject(on() and "GameFontNormal" or "GameFontDisable")
        end
    end
    return row, label
end

-- A highlight for `row`, like a selected sidebar entry's, that S.goToOption lights for a moment.
local function addFound(view, row)
    local r, g, b = NORMAL_FONT_COLOR:GetRGB()
    local highlight = ns.Frames.RowTexture(row, "BACKGROUND", "Options_List_Active", r, g, b, 0.15)
    highlight:Hide()
    local entry = { row = row, highlight = highlight }
    view.found[#view.found + 1] = entry
    return entry
end
S.addFound = addFound

-- How wide a dropdown or button is in a row with `room` after the option's name.
local function controlWidth(room)
    return min(180, room - 16)
end

-- How wide every slider is, its arrows included, so they all look alike whatever their values.
local SLIDER_WIDTH = 180

-- How wide a slider starting `left` into a row with `room` is: SLIDER_WIDTH, or less where its
-- value label (drawn after it) wouldn't fit.
-- The room the reset arrow takes at the end of an option's row.
local RESET_SIZE = 20
S.RESET_SIZE = RESET_SIZE

-- The most room an option's name gets before its control, and the most a row's controls get. A row
-- as wide as our window put a checkbox some 700 pixels from its name; Blizzard's own rows start
-- their controls about 240 in, however wide the panel.
local NAME_WIDE, CONTROL_WIDE = 240, 330
S.CONTROL_WIDE = CONTROL_WIDE

---Says where a view's controls start and its rows end: `column` in from the right edge of `wide`,
---or NAME_WIDE after the names' left where that's nearer.
---@param view table
---@param wide number
---@param column number
function S.setColumns(view, wide, column)
    view.controlLeft = min(wide - column - RESET_SIZE, NAME_WIDE)
    view.rowWidth = min(wide, view.controlLeft + CONTROL_WIDE + RESET_SIZE)
end

-- How wide a slider's value label gets: the wider of its text at the slider's two ends.
local function valueWidth(parent, option)
    local measure = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    local widest = 0
    for _, value in ipairs({ option.min, option.max }) do
        measure:SetText(sliderText(option, value))
        widest = max(widest, ns.Text.Width(measure))
    end
    measure:Hide()
    return widest
end

local function sliderWidth(row, option, room, left)
    return max(60, min(SLIDER_WIDTH, room - 16 - left - valueWidth(row, option) - 12))
end

-- What a reset gives an option (ns.BaseValue: its preset's value, else its default) as its control
-- shows it: a slider's text, a dropdown's choice, or checked.
local function defaultText(module, option)
    local value = ns.BaseValue(module, option.key)
    local kind = ns.OptionKind(option)
    if kind == "slider" then
        return sliderText(option, value)
    elseif kind == "dropdown" then
        for _, choice in ipairs(option.choices) do
            if choice[1] == value then
                return choice[2]
            end
        end
        return tostring(value)
    end
    return value and L.SETTINGS_CHECKED or L.SETTINGS_UNCHECKED
end

-- The undo arrow at the end of an option's row (and the slider in it, `pair`; or `all` the options
-- of a look folded into the row), shown while any isn't what a reset gives (its base: the profile's
-- preset's value, else its default), that puts them back. Like the undo buttons on Blizzard's
-- Talents and Transmog windows. Probe: their atlases are Mainline's; without one, no arrow.
local function addResetButton(view, row, module, option, pair, on, all)
    local keys = all or { option, pair }
    local button, icon = Kit.NewResetButton(row, RESET_SIZE, function()
        -- Those a reset ticks before the rest: a part with no frame left on turns off.
        for _, ticks in ipairs({ true, false }) do
            for _, each in ipairs(keys) do
                if (ns.BaseValue(module, each.key) == true) == ticks then
                    ns.ResetOption(module.name, each.key) -- forgets the choice, not just the value
                end
            end
        end
        ns.RefreshSetting(module.name)
    end)
    if not button then
        return
    end
    local function changed()
        for _, each in ipairs(keys) do
            if Model.OptionChanged(module, each) then
                return true
            end
        end
        return false
    end
    -- Greyed with the option, and still saying what it would do.
    button:SetMotionScriptsWhileDisabled(true)
    button:SetScript("OnEnter", function(self)
        local text = defaultText(module, option)
        if pair then
            text = format(L.SETTINGS_RESET_PAIR, text, defaultText(module, pair))
        elseif all then
            local lines = {}
            for i, each in ipairs(all) do
                lines[i] = format("%s: %s", each.name, defaultText(module, each))
            end
            text = "\n" .. concat(lines, "\n")
        end
        if option.follows then
            showTooltip(self, L.SETTINGS_FRAME_FOLLOW, format(L.SETTINGS_FRAME_FOLLOW_TO, text))
            return
        end
        showTooltip(self, option.cvar and L.SETTINGS_RESET_GAME or L.SETTINGS_RESET,
            format(L.SETTINGS_RESET_TO, text))
    end)
    button:SetScript("OnLeave", Kit.HideTooltip)
    view.updates[#view.updates + 1] = function()
        button:SetShown(changed())
        button:SetEnabled(on())
        icon:SetDesaturated(not on())
    end
    return button
end
S.addResetButton = addResetButton

---An option's description for its tooltip: while what it needs isn't there (`available`), what
---that is (`needs`) in red under it, so a greyed-out row explains itself.
---@param option table
---@return string|function|nil
function S.optionDescription(option)
    local description = option.description
    if option.cvar then
        description = format("%s\n\n%s", L.SETTINGS_GAME, description or "")
    end
    if not (option.available and option.needs) then
        return description
    end
    return function()
        if option.available() then
            return description
        end
        return format("%s\n\n%s", description or "", RED_FONT_COLOR:WrapTextInColorCode(option.needs))
    end
end

-- One of the module's options, with `byKey` for the option it's under (`requires`) or the slider
-- in its row (`slider`), and `done` for those already drawn. With `gate`, it's also off while that
-- returns false (the Debug module's rows, off with Debug). `base` moves it in from the left, for
-- an option under a part's band, and `name` is the row's label in place of the option's name (a
-- search result's, with where it is after it).
local function addOptionRow(view, module, option, byKey, done, gate, base, name)
    local parent = option.requires and byKey[option.requires]
    -- Greyed out as ns.OptionOn says: with the module, its part, what it needs, and every option
    -- it's under.
    local function on()
        if gate and not gate() then
            return false
        end
        return S.optionLive(module, option)
    end
    local description = S.optionDescription(option)
    local depth, up = 0, parent
    while up do
        depth = depth + 1
        up = up.requires and byKey[up.requires]
    end
    local indent = (base or 0) + depth * INDENT
    local pair = option.slider and byKey[option.slider]
    local paired = pair and ns.OptionKind(pair) == "slider"
    local kind = ns.OptionKind(option)
    local left = controlLeft(view)
    -- `shown`: an option that only matters with others set a certain way is only there then.
    local shown = option.shown and function() return option.shown(module.db) and true or false end
    local row, label = addRow(view, name or option.name, indent, on, shown)
    local updates = view.updates
    -- Lit for a moment when something goes to it (S.goToOption).
    view.optionRows[option.key] = addFound(view, row)
    if paired then
        view.optionRows[pair.key] = view.optionRows[option.key]
    end
    local box
    if paired or kind == "checkbox" then
        box = newCheckbox(row, 30, function(checked) setOption(module, option, checked) end)
        box:SetPoint("LEFT", left, 0)
    end
    -- The name wraps narrower while it's marked NEW, so the row's height follows it. A slider in
    -- the row has no name of its own here, so its mark goes on the row's.
    local mark = newMark(row, label, left - 8 - indent, function()
        return Model.IsNew(option) or (pair and Model.IsNew(pair)) or false
    end)
    updates[#updates + 1] = function()
        mark()
        row:SetHeight(max(ROW_HEIGHT, label:GetStringHeight() + 8))
    end
    local room = rowWidth(view) - left - RESET_SIZE
    -- Blizzard's hover wash, from just left of the name to the row's end, over the row and its
    -- controls alike (each follows it as it's made below).
    local _, hover = Kit.AddHoverWash(row, indent)
    hover(addResetButton(view, row, module, option, paired and pair or nil, on))
    hover(box)
    if box then
        updates[#updates + 1] = function()
            box:SetChecked(S.checked(module, option))
            box:SetEnabled(on())
        end
        addTooltip(row, option.name, description, box)
        if not paired then
            return row
        end
        -- Its slider in the same row, greyed while the checkbox is off.
        done[pair.key] = true
        local slider = newSlider(row, module, pair, sliderWidth(row, pair, room, 36))
        if slider then
            hover(slider.Slider)
            hover(slider.Back)
            hover(slider.Forward)
            slider:SetPoint("LEFT", box, "RIGHT", 6, 0)
            updates[#updates + 1] = function()
                slider:SetValue(module.db[pair.key])
                slider:SetEnabled(on() and module.db[option.key] and true or false)
            end
        end
    elseif kind == "slider" then
        local slider = newSlider(row, module, option, sliderWidth(row, option, room, 6))
        if not slider then
            return row -- leave the option at its default without one
        end
        hover(slider.Slider)
        hover(slider.Back)
        hover(slider.Forward)
        slider:SetPoint("LEFT", left + 6, 0)
        updates[#updates + 1] = function()
            slider:SetValue(module.db[option.key])
            slider:SetEnabled(on())
        end
        addTooltip(row, option.name, description, slider.Slider)
    elseif kind == "dropdown" then
        local dropdown = newDropdown(row, module, option, controlWidth(room))
        if not dropdown then
            return row
        end
        hover(dropdown)
        dropdown:SetPoint("LEFT", left + 6, 0)
        updates[#updates + 1] = function()
            dropdown:GenerateMenu()
            dropdown:SetEnabled(on())
        end
        addTooltip(row, option.name, description, dropdown)
    end
    return row
end

-- A part with nothing under it (a `switch` row of Model.Rows), as one row: its checkbox at the left,
-- where a band's is, its name, and what it does in gray under that, in at most two lines with the
-- whole of it in the tooltip. `ticked()` is called after the player turns it on.
local SWITCH_TEXT = 34 -- where its name and line start
local function addSwitchRow(view, module, part, ticked)
    local option = part.option
    local wide = rowWidth(view)
    local row = CreateFrame("Frame", nil, view)
    row:EnableMouse(true)
    local function on()
        return S.optionLive(module, option)
    end
    local box = newCheckbox(row, 24, function(checked)
        setOption(module, option, checked)
        if checked and ticked then
            ticked()
        end
    end)
    box:SetPoint("TOPLEFT", 5, -3)
    local title = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", SWITCH_TEXT, -3)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    title:SetText(part.name)
    local line = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    line:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
    line:SetWidth(wide - SWITCH_TEXT - RESET_SIZE - 8)
    line:SetJustifyH("LEFT")
    line:SetText("X\nX")
    local most = line:GetStringHeight()
    line:SetText(option.description or "")
    if line.SetMaxLines then
        line:SetMaxLines(2) -- longer text ends in "..."
    end
    local tall = min(line:GetStringHeight(), most)
    line:SetHeight(max(tall, 1))
    row:SetSize(wide, max(30, 3 + title:GetStringHeight() + 2 + tall + 5))
    addEntry(view, row)
    view.optionRows[option.key] = addFound(view, row)
    local _, hover = Kit.AddHoverWash(row, 0)
    hover(box)
    hover(addResetButton(view, row, module, option, nil, on))
    local mark = newMark(row, title, wide - SWITCH_TEXT - RESET_SIZE - 8, function()
        return Model.Mark(module, option.key)
    end)
    addTooltip(row, part.name, S.optionDescription(option), box)
    view.updates[#view.updates + 1] = function()
        box:SetChecked(S.checked(module, option))
        box:SetEnabled(on())
        local lit = module.db.enabled and not module.locked and ns.PartOn(module, option.key)
        title:SetFontObject(lit and "GameFontNormal" or "GameFontDisable")
        mark()
    end
    return row
end
S.addSwitchRow = addSwitchRow
S.SWITCH_INDENT = SWITCH_TEXT - 4 -- under a switch's name, for a notice of it

-- What a folded look says it comes to (Model.LookState).
local LOOK_STATES = { global = L.SETTINGS_LOOK_GLOBAL, default = L.SETTINGS_LOOK_DEFAULT, custom = L.SETTINGS_LOOK_CUSTOM }

-- The one row that stands for the options of a look (a `look` row of Model.Rows): its name, a plus,
-- and what they come to. A click opens them under it and folds them away again: `isOpen()` says
-- whether they show, and `toggle()` turns that round.
local function addLookRow(view, module, look, indent, isOpen, toggle)
    local options, tips = {}, {}
    for i, each in ipairs(look.options) do
        options[i], tips[i] = each.option, each.option.name
    end
    local first = options[1]
    local function on()
        return S.optionLive(module, first)
    end
    local function shown()
        for _, option in ipairs(options) do
            if not option.shown or option.shown(module.db) then
                return true
            end
        end
        return false
    end
    local name = look.look == "text" and L.SETTINGS_LOOK_TEXT or L.SETTINGS_LOOK_BOX
    indent = indent + look.depth * INDENT
    local row, label = addRow(view, name, indent, on, shown)
    local left = controlLeft(view)
    local plus = Kit.NewListToggle(row, 16, toggle)
    plus:SetPoint("LEFT", left + 7, 0)
    local state = Kit.NewLink(row, "", toggle)
    state:SetPoint("LEFT", plus, "RIGHT", 6, 0)
    local _, hover = Kit.AddHoverWash(row, indent)
    hover(plus)
    hover(state)
    hover(addResetButton(view, row, module, first, nil, on, options))
    row:SetScript("OnMouseUp", toggle)
    addTooltip(row, name, format(look.look == "text" and L.SETTINGS_LOOK_TEXT_DESC or L.SETTINGS_LOOK_BOX_DESC,
        concat(tips, ", ")), plus, state)
    local mark = newMark(row, label, left - 8 - indent, function()
        for _, option in ipairs(options) do
            if Model.IsNew(option) then
                return not isOpen() and "dot"
            end
        end
    end)
    view.updates[#view.updates + 1] = function()
        plus.SetOpen(isOpen())
        state.SetLabel(LOOK_STATES[Model.LookState(module, look)])
        mark()
    end
    return row
end
S.addLookRow = addLookRow

-- A row with a button: one of `module.actions`, or the way to a tool page, which with `link` is a
-- gold link instead, since it only opens something.
-- `title` heads its tooltip when `text` isn't plain. `indent` moves its name in from the left.
local function addButtonRow(view, text, on, shown, button, fn, tooltip, title, indent, link)
    local row = addRow(view, text, indent or 0, on, shown)
    local left = controlLeft(view)
    local control = link and Kit.NewLink(row, button, fn)
        or newButton(row, button, min(180, rowWidth(view) - left - 16), fn)
    control:SetPoint("LEFT", left + 6, 0)
    if on then
        view.updates[#view.updates + 1] = function()
            control:SetEnabled(on())
        end
    end
    addTooltip(row, title or text, tooltip, control)
    return row
end

-- What a key button says when nothing else shows it: only that something went wrong, in the middle
-- of the screen as the game says it.
local function sayError(text, bad)
    if bad then
        ns.Frames.ErrorMessage(text)
    end
end

---A button with one of a key binding's keys (`entry`, one of `module.keys`), as those of Blizzard's
---Key Bindings: a click waits for a key, a right click takes the key off, and a click on another
---one goes on to it. A key something else uses is asked about first. `button.paint()` shows the key
---it has now, greyed out while `on()` is false, and `button.SetRoom(width)` sizes it.
---@param parent table
---@param entry table
---@param slot number which of its keys: 1 or 2
---@param width number
---@param on fun(): boolean
---@param within? table the scroll frame it's in, if any
---@param say? fun(text: string?, bad: boolean?) shows what's being bound and how it went, nil for nothing now; without it only errors show, in the middle of the screen
---@return table button
function S.newKeyButton(parent, entry, slot, width, on, within, say)
    local Bindings = ns.Bindings
    say = say or sayError
    local template = "KeyBindingFrameBindingButtonTemplate"
    local native = ns.Frames.HasTemplate(template)
    local button = CreateFrame("Button", nil, parent, native and template or "UIPanelButtonTemplate")
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    Bindings.AddButton(button, entry.binding, slot, within)
    function button.SetRoom(room)
        button:SetSize(room, 22)
        -- The template's label and glow are made for its own list's button, 160 wide.
        if native and button.Text then
            button.Text:SetWidth(room - 10)
        end
        if button.SelectedHighlight then
            button.SelectedHighlight:SetWidth(room)
        end
    end
    button.SetRoom(width)
    function button.paint()
        local binding, at = Bindings.Waiting()
        local waiting = binding == entry.binding and at == slot
        if waiting then
            button:SetText(L.SETTINGS_KEY_PRESS)
        else
            button:SetText(Bindings.Text(entry.binding, slot) or ns.Colors.Gray(L.SETTINGS_KEY_NONE))
        end
        if button.SelectedHighlight then
            button.SelectedHighlight:SetShown(waiting)
        end
        button:SetEnabled(on())
    end
    local function bindKey(key)
        if Bindings.Set(entry.binding, key, slot) then
            say(L.SETTINGS_KEY_BOUND)
        else
            say(InCombatLockdown() and _G.ERR_NOT_IN_COMBAT or L.SETTINGS_KEY_WHEEL, true)
        end
    end
    button:SetScript("OnClick", function(_, mouseButton)
        if InCombatLockdown() then
            say(_G.ERR_NOT_IN_COMBAT, true)
            return
        elseif mouseButton == "RightButton" then
            Bindings.Clear(entry.binding, slot)
            say(nil)
            button.paint()
            return
        end
        if PlaySound and SOUNDKIT then
            PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        end
        Bindings.Wait(entry.binding, function(key)
            local used = Bindings.UsedBy(key, entry.binding)
            if used then
                ns.Confirm("SETTINGS_KEY", "%s", function()
                    bindKey(key)
                end, format(L.SETTINGS_KEY_ASK, GetBindingText(key) or key, used, entry.name))
            else
                bindKey(key)
            end
        end, function()
            say(nil)
            button.paint()
        end, slot)
        say(format(L.SETTINGS_KEY_ASSIGN, entry.name, GetBindingText("ESCAPE") or "ESCAPE"))
        button.paint()
    end)
    return button
end

---What a key button's tooltip says it does, and in red what the key needs first (`needs`).
---@param entry table one of `module.keys`
---@return string|function|nil
function S.keyDescription(entry)
    return S.optionDescription({
        description = format("%s\n\n|cff20ff20%s|r", L.SETTINGS_KEY_DESC, L.SETTINGS_KEY_UNBIND),
        available = entry.available, needs = entry.needs,
    })
end

-- A row with a key binding of the module's (`entry`, one of `module.keys`), its first key on a
-- button; the Key Bindings page (Keys.lua) has both. `name` is the row's label.
local function addKeyRow(view, module, entry, indent, name)
    local function on()
        return Model.KeyOn(module, entry)
    end
    local row = addRow(view, name, indent or 0, on)
    view.optionRows[entry.binding] = addFound(view, row)
    local left = controlLeft(view)
    local button = S.newKeyButton(row, entry, 1, min(180, rowWidth(view) - left - 16), on,
        view.scroll or view.clip)
    button:SetPoint("LEFT", left + 6, 0)
    view.updates[#view.updates + 1] = button.paint
    addTooltip(row, entry.name, S.keyDescription(entry), button)
    return row
end
S.addKeyRow = addKeyRow

-- A gray row across the view while `shown()` is true (always without one): a module's notice, or
-- a conflict between two options. With `button`, a button right after the text that calls `fn`, or
-- with `link` a gold link, for one that only goes somewhere (Go To).
-- `tooltip` goes under `text` in the row's tooltip; without it there's none. `indent` moves it in
-- from the left.
local function addGrayRow(view, text, shown, button, fn, tooltip, link, indent)
    local wide = view:GetWidth()
    local row, label = addRow(view, text, indent or 0, nil, shown)
    row:SetWidth(wide)
    label:SetFontObject("GameFontDisable")
    local control
    local room = wide - 8 - (indent or 0)
    if button then
        if link then
            control = Kit.NewLink(row, button, fn)
        else
            control = newButton(row, button, 110, fn)
            control:SetWidth(min(200, max(110, (control:GetTextWidth() or 0) + 28)))
        end
        room = room - control:GetWidth() - 20
        control:SetPoint("LEFT", label, "RIGHT", 12, 0)
    end
    label:SetWidth(min(ns.Text.Width(label) + 2, room))
    row:SetHeight(max(ROW_HEIGHT, label:GetStringHeight() + 8))
    addTooltip(row, tooltip and { text = text, wrap = true } or text, tooltip, control)
    return row
end

-- The tabs over the rows of a module with frames (Model.Frames): All Frames, then each frame, on as
-- many lines as they need (the panel's page is narrow), and under them a gray line on what the open
-- one's settings do. `onPick(frame)` is given the frame's key, nil for All Frames, and
-- `row.paint(frame)` shows which is open.
local FRAME_TAB = 22
function S.newFrameTabs(parent, width, frames, onPick)
    local row = CreateFrame("Frame", nil, parent)
    local tabs, left, top = {}, 0, 0
    local function add(frame, label)
        local tab = Kit.NewTab(row, label, "GameFontHighlight", 18, FRAME_TAB, 2)
        if left > 0 and left + tab.wide > width then
            left, top = 0, top + FRAME_TAB + 2
        end
        tab:SetPoint("TOPLEFT", left, -top)
        left = left + tab.wide + 2
        tab:SetScript("OnClick", function()
            if PlaySound and SOUNDKIT then
                PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
            end
            onPick(frame)
        end)
        tabs[#tabs + 1] = { frame = frame, tab = tab }
    end
    add(nil, L.SETTINGS_FRAMES_ALL)
    for _, entry in ipairs(frames) do
        add(entry[1], entry[2])
    end
    local line = row:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1, 1, 1, 0.1)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", 0, -(top + FRAME_TAB))
    line:SetPoint("TOPRIGHT", 0, -(top + FRAME_TAB))
    local text = row:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    text:SetPoint("TOPLEFT", 4, -(top + FRAME_TAB + 7))
    text:SetWidth(width - 8)
    text:SetJustifyH("LEFT")
    function row.paint(open)
        for _, each in ipairs(tabs) do
            each.tab.SetOpen(each.frame == open)
        end
        text:SetText(open and L.SETTINGS_FRAMES_ONE_HINT or L.SETTINGS_FRAMES_ALL_HINT)
        row:SetSize(width, top + FRAME_TAB + 7 + text:GetStringHeight())
    end
    return row
end

-- Which of its frames a part is on for (a `frames` row of Model.Rows): a dropdown with a checkbox
-- for each, whose own text names the ticked ones (Blizzard's DropdownSelectionTextMixin). Unticking
-- the last turns the part off (ns.SetPartFrame).
function S.addFramesRow(view, module, part, indent)
    local function on()
        return module.db.enabled and not module.locked and ns.PartOn(module, part.key) and true or false
    end
    local options, list = {}, part.part.frameList
    for i, entry in ipairs(list) do
        options[i] = Model.Option(module, part.part.frameKeys[entry[1]])
    end
    local row = addRow(view, L.SETTINGS_FRAMES, indent, on)
    local left = controlLeft(view)
    local _, hover = Kit.AddHoverWash(row, indent)
    hover(addResetButton(view, row, module, options[1], nil, on, options))
    local dropdown = Kit.NewMenuDropdown(row, controlWidth(rowWidth(view) - left - RESET_SIZE), function(_, root)
        for _, option in ipairs(options) do
            root:CreateCheckbox(option.name, function()
                return module.db[option.key] and true or false
            end, function()
                setOption(module, option, not module.db[option.key])
            end)
        end
    end)
    if not dropdown then
        return row
    end
    hover(dropdown)
    dropdown:SetPoint("LEFT", left + 6, 0)
    view.updates[#view.updates + 1] = function()
        dropdown:GenerateMenu()
        dropdown:SetEnabled(on())
    end
    addTooltip(row, L.SETTINGS_FRAMES, L.SETTINGS_FRAMES_DESC, dropdown)
    return row
end

-- Under an option for all frames, the frames that have their own value for it (an `own` row of
-- Model.Rows), since changing the option does nothing on those. Only there while any has.
function S.addOwnRow(view, module, option, pair, indent)
    local names = {}
    local row = CreateFrame("Frame", nil, view)
    row:SetSize(rowWidth(view), 18)
    row:EnableMouse(true)
    local text = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    text:SetPoint("TOPLEFT", 4 + indent + INDENT, -1)
    text:SetWidth(rowWidth(view) - 8 - indent - INDENT)
    text:SetJustifyH("LEFT")
    addEntry(view, row, function() return #names > 0 end, 0)
    view.updates[#view.updates + 1] = function()
        names = Model.OwnFrames(module, option, pair)
        text:SetText(format(L.SETTINGS_FRAMES_OWN, concat(names, ", ")))
        row:SetHeight(max(18, text:GetStringHeight() + 6))
    end
    addTooltip(row, option.name, L.SETTINGS_FRAMES_OWN_DESC)
    return row
end

-- Scrolls a view to the row of option or part `key` and lights it up for a moment. The view says
-- what it scrolls in (`view.scroll`, `view.scrollContent`).
local FLASH = 1.5 -- seconds
local function goToOption(view, key)
    local entry = view.optionRows[key]
    if not (entry and view.scroll) then
        return
    end
    scrollTo(view.scroll, view.scrollContent, entry.row, nil, view.shelf)
    entry.highlight:Show()
    if C_Timer then
        C_Timer.After(FLASH, function()
            entry.highlight:Hide()
        end)
    end
end
S.goToOption = goToOption

-- A line of text across the view: a section's header, a smaller one inside it, or "no options".
local function addLine(view, font, text, gap, indent)
    local row = CreateFrame("Frame", nil, view)
    row:SetSize(view:GetWidth(), font == "GameFontHighlightLarge" and 24 or ROW_HEIGHT)
    local line = row:CreateFontString(nil, "OVERLAY", font)
    line:SetPoint("LEFT", 4 + (indent or 0), 0)
    line:SetText(text)
    addEntry(view, row, nil, gap or 16)
    return row
end
S.addOptionRow, S.addButtonRow, S.addLine, S.addGrayRow = addOptionRow, addButtonRow, addLine, addGrayRow

---A row of gray text, wrapped to the rows' width and as tall as it comes to: what a part does,
---where nothing else under its band would say it.
---@param view table
---@param text string
---@param indent number
function S.addText(view, text, indent)
    local row = CreateFrame("Frame", nil, view)
    local width = rowWidth(view)
    local line = row:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    line:SetPoint("TOPLEFT", 4 + indent, -4)
    line:SetWidth(width - 8 - indent)
    line:SetJustifyH("LEFT")
    line:SetText(text)
    row:SetSize(width, max(ROW_HEIGHT, line:GetStringHeight() + 8))
    addEntry(view, row, nil, 0)
end

-- The control column of the Debug page's rows, from their right edge, as the Settings page's
-- module pages have theirs (Page.lua's FORMS: the panel's).
local DEBUG_CONTROL = 170

---Draws the Debug module's own page, a tool page on the Settings page's Tools tab: the rows
---Debug.lua adds (its tools, and every module's debug options and buttons, under their sections),
---scrolling, in the same rows as the Settings page's, so they look and work the same. The rows are
---made at the page's width, so they're made again when that changes (the page fills the room it's
---shown in, our window's or the panel's).
---@param frame table the empty page
function S.BuildDebugPage(frame)
    local module = ns.modules.Debug
    Kit.AddPageTitle(frame, module.pageTitle or module.title, nil, module)
    local scroll = Kit.NewScroll(frame)
    scroll:SetPoint("TOPLEFT", 4, -60)
    scroll:SetPoint("BOTTOMRIGHT", -28, 8)
    local function debugOn()
        return module.db.enabled and true or false
    end
    local view, update, built
    local function build(width)
        if view then
            for name in pairs(view.follows) do
                S.unbind(name, update)
            end
            S.unbind(module.name, update)
            view:Hide()
        end
        built = width
        local each = Kit.NewView(scroll, width)
        S.setColumns(each, width, DEBUG_CONTROL)
        scroll:SetScrollChild(each)
        S.AddDebugRows(each, debugOn)
        view = each
        function update()
            each.Refresh()
            layoutStack(each)
        end
        bind(module.name, update)
        for other in pairs(each.follows) do
            if other ~= module.name then
                bind(other, update)
            end
        end
    end
    local function widthOf()
        local width = frame:GetWidth()
        return (width > 0 and width or 615) - 40
    end
    build(widthOf())
    -- Made again once a resize settles, at the new width.
    S.whenSettled(frame, function()
        local width = widthOf()
        if width ~= built then
            build(width)
            scroll:SetVerticalScroll(0)
        end
    end)
    frame:HookScript("OnShow", function()
        update()
    end)
end

---While `frame` is shown, the modules with a key binding follow the game's bindings, set there or in
---Blizzard's Key Bindings, once however many change at a time. A wait for a key ends with it.
---@param frame table a page that's showing
function S.followKeys(frame)
    local redraw = ns.Frames.Coalesce(function()
        for _, name in ipairs(ns.order) do
            if ns.modules[name].keys then
                refreshModule(name)
            end
        end
    end)
    local function listen()
        ns.On("UPDATE_BINDINGS", redraw)
    end
    listen() -- built from its first OnShow, so shown now
    frame:HookScript("OnShow", listen)
    frame:HookScript("OnHide", function()
        ns.Off("UPDATE_BINDINGS", redraw)
        ns.Bindings.Stop()
    end)
end

---While `frame` is shown, the modules with a `cvar` option follow that CVar when it changes
---somewhere else (Blizzard's own panel, a console command), once however many change at a time.
---CVAR_UPDATE is heard only then; the frame's OnShow covers changes made while it was hidden.
---@param frame table a page that's showing
function S.followCVars(frame)
    if not ns.HasEvent("CVAR_UPDATE") then
        return
    end
    local byCVar = {} -- lowercase CVar name -> { module name = true }
    for _, name in ipairs(ns.order) do
        for _, option in ipairs(ns.modules[name].options or {}) do
            if option.cvar then
                local cvar = strlower(option.cvar)
                byCVar[cvar] = byCVar[cvar] or {}
                byCVar[cvar][name] = true
            end
        end
    end
    if not next(byCVar) then
        return
    end
    local changed = {}
    local redraw = ns.Frames.Coalesce(function()
        for name in pairs(changed) do
            refreshModule(name)
        end
        wipe(changed)
    end)
    local function onCVar(_, cvar)
        local names = type(cvar) == "string" and byCVar[strlower(cvar)]
        if names then
            for name in pairs(names) do
                changed[name] = true
            end
            redraw()
        end
    end
    local function listen()
        ns.On("CVAR_UPDATE", onCVar)
    end
    listen() -- built from its first OnShow, so shown now
    frame:HookScript("OnShow", listen)
    frame:HookScript("OnHide", function()
        ns.Off("CVAR_UPDATE", onCVar)
    end)
end

-- Module names in the order their titles sort in the player's language, whatever order the TOC
-- loads them in. Modules this client doesn't get are left out.
local function byTitle()
    local names = {}
    for _, name in ipairs(ns.order) do
        if not ns.modules[name].unavailable then
            names[#names + 1] = name
        end
    end
    local function key(name)
        return strlower(ns.modules[name].title or name)
    end
    sort(names, function(a, b) return key(a) < key(b) end)
    return names
end
S.byTitle = byTitle

-- The pages -----------------------------------------------------------------------------------

-- Draws the Settings page the first time Blizzard's panel shows it, and opens it where it was
-- asked to before then.
local function buildMain(frame)
    mainFrame = frame
    mainPage = S.NewPage(frame, "panel")
    S.addLive(mainPage)
    local at = pending
    pending = nil
    if at and at.tool then
        mainPage.OpenTool(at.name, at.partKey)
    elseif at and at.name then
        mainPage.Open(at.name, at.partKey, at.key)
    end
end

---Puts the version last seen back to the release before this one, so the Settings page marks
---what a player updating from it would see, and opens it the way it would open for them: on the
---first module with something marked. A module's marks go once it's been clicked, as they do
---after an update. Once this version is released it's the last release itself, so it can't be
---the one.
function S.resetSeen()
    Model.ResetSeen()
    S.refreshAll()
    local first = Model.FirstNew()
    ns.OpenSettings(first)
end

---Adds the Forever++ pages to Settings > AddOns (called once, after ns.Start).
function ns.RegisterSettings()
    -- Probe: the Mainline Settings API is on Forever (build 70009), but it's a beta.
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then
        return
    end
    -- From here on Settings holds our pages, and picking one makes the controller navigation
    -- print its yellow "Interface action failed" line with nothing failed, however Settings was
    -- opened: kept out of chat (Lib/Chat.lua).
    ns.Chat.QuietRefusals()
    ns.db.foldedCategories = nil -- the list before 2.0.0 folded by category
    -- Without the label nothing can be marked NEW, so nothing is.
    if canLabel() then
        Model.MarkNew()
    end

    -- The top Forever++ entry is the Settings page; without subpages it's the only one.
    local category = Settings.RegisterCanvasLayoutCategory(canvasFrame(buildMain), ns.title)
    mainCategory = category
    if Settings.RegisterCanvasLayoutSubcategory then
        addCanvasPage(category, L.PROFILES, S.BuildProfiles)
        addCanvasPage(category, L.CHANGELOG, S.BuildChangelog)
        aboutCategory = addCanvasPage(category, L.ABOUT, S.BuildAbout)
    end
    Settings.RegisterAddOnCategory(category)
end

-- Whether the page opens in our own window (Window.lua): always, unless Blizzard's panel has it on
-- screen already.
local function inWindow()
    return S.windowShown() or not (mainFrame and mainFrame:IsVisible())
end

-- Opens the Settings page at a place, or keeps the place for when it's first drawn: a module,
-- scrolled to a part or an option, or with `tool`, the module's or part's tool page on the Tools
-- tab.
local function openAt(name, partKey, key, tool)
    local function show(page)
        if tool then
            page.OpenTool(name, partKey)
        elseif name then
            page.Open(name, partKey, key)
        end
    end
    if inWindow() then
        show(S.showWindow())
        return true
    end
    if mainPage then
        show(mainPage)
    elseif name then
        pending = { name = name, partKey = partKey, key = key, tool = tool }
    end
    return open(mainCategory)
end

---Opens the Forever++ Settings page, or a module on it, scrolled to one of its parts or options
---(after combat, if the player is in combat). A module's or option's name from any release
---leads to where it is now (Model.Resolve).
---@param name? string a module
---@param key? string one of its options, or parts
---@return boolean opened false when this client's Settings can't open to it
function ns.OpenSettings(name, key)
    local module, partKey, optionKey
    if name then
        module, partKey, optionKey = Model.Resolve(name, key)
    end
    return openAt(module, partKey, optionKey)
end

---Opens a module's tool page (`BuildPage`), or a part's, on the Settings page's Tools tab, where
---one that's off is turned on: a tool of the tab's own (Console Variables) shows its options then,
---and another tab's module's page says what to turn on, with a button that does. A page the tab
---doesn't list (a locked part's) opens its module instead.
---@param name string a module
---@param partKey? string the part whose page it is
---@return boolean opened false when this client's Settings can't open to it
function ns.OpenPage(name, partKey)
    local module = ns.modules[name]
    if not (module and Model.Listed(module)) then
        return openAt()
    end
    if not Model.Tool(Model.ToolKey(name, partKey)) then
        return openAt(name, partKey)
    end
    return openAt(name, partKey, nil, true)
end

-- Opens Profiles, the Changelog, or About: our window's tab of it, or Blizzard's sidebar entry
-- while its panel has our page on screen (after combat, if the player is in combat).
local function openExtra(key, category)
    if inWindow() and S.showWindow().OpenExtra(key) then
        return true
    end
    return open(category)
end

---Opens the Forever++ About page.
---@return boolean opened false when this client's Settings can't open to it
function ns.OpenAbout()
    return openExtra("about", aboutCategory)
end

---Updates a module's controls after it changed somewhere else (/fpp toggle, set, a preset).
---@param name string
function ns.RefreshSetting(name)
    refreshModule(name)
end

-- Every module turned on or off and every option changed, reset, or set by a command, a preset,
-- the Minimap Button, or this page goes through Core's ns.OnModuleChanged, so Settings follows
-- them all from here, once per module on the next frame (a preset changes many options at once).
-- ns.RefreshSetting is left for what isn't an option: a module's Problem, a page's own data.
local waitingRefresh = {}
local refreshQueued = false

ns.OnModuleChanged(function(name)
    waitingRefresh[name] = true
    if refreshQueued or not C_Timer then
        return
    end
    refreshQueued = true
    C_Timer.After(0, function()
        refreshQueued = false
        local names = waitingRefresh
        waitingRefresh = {}
        for each in pairs(names) do
            ns.RefreshSetting(each)
        end
    end)
end)
