-- What the Settings page shows, worked out with no frames: the groups and each one's modules in
-- order, a module's parts and how many are on, its rows (a band per part, section headers, options,
-- conflicts, buttons), the Tools tab's rows, what differs from the profile's base, what's marked
-- NEW, the search, and where a name from any release leads. Settings/Page.lua draws what this says, so the decisions are
-- here, where the offline tests reach them (tests/spec/settings_model.lua).
local _, ns = ...

local ipairs, pairs, type, format, sort = ipairs, pairs, type, string.format, table.sort
local abs, wipe, next, setmetatable = math.abs, wipe, next, setmetatable
local L = ns.L
local Kit = ns.SettingsKit

local Model = {}
ns.SettingsModel = Model

-- Groups and their modules ------------------------------------------------------------------------

-- Each group's modules, the most used first, and those that do the same kind of thing together (the
-- four that put icons on the world map): the order of the list under its tab
-- (docs/settings-groups.md). A module that isn't here (one another addon added) comes after them,
-- by title. A module's group is its own `module.group`; this is only the order.
local ORDER = {
    interface = { "ActionBars", "XPRepBars", "HideAndFade", "EditMode", "Windows", "BuffTimers", "CombatAlert",
        "CurrencyBar" },
    units = { "UnitFrames", "Nameplates", "Tooltips", "TargetMarkers", "RareAlert" },
    items = { "ItemMarks", "ItemTooltips", "ItemPopups", "Bags", "Loot", "Vendors", "AuctionHouse", "Mail" },
    map = { "WorldMap", "QuestPins", "GatheringMap", "Townsfolk", "Minimap", "Waypoints", "CompassBar",
        "FlightTimer", "Mounts" },
    quests = { "QuestTracker", "QuestDetails", "QuestItemButton", "QuestGivers" },
    chat = { "ChatWindow", "ChatTools", "ChatText", "ChatSounds", "WhisperWindow", "Invites" },
    character = { "CharacterWindow", "GearWarnings", "SmartBuff", "Macros", "TalentPlanner", "Trainers", "Professions",
        "Gathering", "FishingKey" },
    system = { "MinimapButton", "TextStyle", "Commands", "AutoScreenshot", "SmallHelpers",
        "CompatibleAddons", "APICompatibility" },
    tools = { "ControllerMode", "ErrorCatcher", "ConsoleVariables", "Profiler", "TaintWatcher", "Debug" },
}
Model.ORDER = ORDER

---Whether a module is on the Settings page: not a tool with nothing to turn off (`alwaysOn`), and
---not one this client doesn't get.
---@param module table
---@return boolean
function Model.Listed(module)
    return not module.alwaysOn and not module.unavailable
end

---The modules of a group, in the order its list shows them.
---@param group string a group's key
---@return string[] names
function Model.Modules(group)
    local names, placed = {}, {}
    for _, name in ipairs(ORDER[group] or {}) do
        local module = ns.modules[name]
        if module and Model.Listed(module) and Kit.GroupOf(module) == group then
            names[#names + 1] = name
            placed[name] = true
        end
    end
    local rest = {}
    for _, name in ipairs(ns.order) do
        local module = ns.modules[name]
        if not placed[name] and Model.Listed(module) and Kit.GroupOf(module) == group then
            rest[#rest + 1] = name
        end
    end
    sort(rest, function(a, b)
        return ns.Text.Lower(ns.modules[a].title or a) < ns.Text.Lower(ns.modules[b].title or b)
    end)
    for _, name in ipairs(rest) do
        names[#names + 1] = name
    end
    return names
end

-- The welcome window (Settings/Welcome.lua) ---------------------------------------------------------

local NAMED = 4 -- how many modules a card names

---What each card of the welcome window says, in order: All Modules Off, Recommended Defaults, and
---every other preset. A card names the first module it turns on in each group, up to NAMED; one
---that adds to Recommended Defaults names only what it adds. `preset` is nil for Recommended.
---@return { preset: string?, recommended: boolean, title: string, text: string, on: number, total: number, names: string[], more: string? }[]
function Model.WelcomeCards()
    local Presets = ns.Presets
    local function isOn(preset, module)
        if module.locked then
            return false
        end
        local on = preset and Presets.Enabled(preset, module.name)
        if on == nil then
            on = module.defaults.enabled
        end
        return on and true or false
    end
    local function newCard(preset, title, text)
        local card = { preset = preset, recommended = not preset, title = title, text = text, on = 0, total = 0,
            names = {} }
        local named, left = {}, 0
        for _, group in ipairs(Kit.GROUPS) do
            for _, name in ipairs(Model.Modules(group[1])) do
                local module = ns.modules[name]
                card.total = card.total + 1
                if isOn(preset, module) then
                    card.on = card.on + 1
                    if preset and isOn(nil, module) then -- in Recommended Defaults already
                        named[name] = false
                    elseif not named[group] and #card.names < NAMED then
                        named[group] = true
                        card.names[#card.names + 1] = module.title or name
                    else
                        left = left + 1
                    end
                end
            end
        end
        if left > 0 then
            card.more = format(ns.Text.Plural(L.WELCOME_MORE, left), left)
        end
        return card
    end
    local cards = {
        newCard("off", Presets.Title("off"), L.WELCOME_OFF),
        newCard(nil, L.DEFAULTS_RECOMMENDED, L.WELCOME_RECOMMENDED),
    }
    for _, name in ipairs(Presets.List()) do
        if name ~= "off" then
            cards[#cards + 1] = newCard(name, Presets.Title(name), Presets.Description(name) or "")
        end
    end
    return cards
end

---Every module on the page, group by group, in the order of the tabs and their lists.
---@return string[] names
function Model.All()
    local names = {}
    for _, group in ipairs(Kit.GROUPS) do
        for _, name in ipairs(Model.Modules(group[1])) do
            names[#names + 1] = name
        end
    end
    return names
end

---How many of a group's modules are on, and how many it has.
---@param group string
---@return number on
---@return number total
function Model.GroupCount(group)
    local on, names = 0, Model.Modules(group)
    for _, name in ipairs(names) do
        local module = ns.modules[name]
        if module.db.enabled and not module.locked then
            on = on + 1
        end
    end
    return on, #names
end

-- Parts ---------------------------------------------------------------------------------------------

-- A module's options that Settings shows: not the Debug page's.
local function shownOptions(module)
    local options = {}
    for _, option in ipairs(module.options or {}) do
        if not option.debug then
            options[#options + 1] = option
        end
    end
    return options
end

-- Whether an option belongs among a page's rows: one of the options themselves on the page's All
-- Frames tab (`frame` nil, and the whole page of a module with no frames), and on a frame's tab that
-- frame's own of each, with a part of one frame's as they are (Core's Frames).
local function inScope(module, option, frame)
    if not frame then
        return option.frame == nil
    elseif option.frame then
        return option.frame == frame and not option.frameOf
    end
    local part = option.part and module.partsByKey[option.part]
    return part ~= nil and part.frames ~= nil and not part.frameKeys and part.frames[frame] ~= nil
end

---The frames a module's page has a tab for beside All Frames: each of `module.frames` that one of
---its parts covers, `{ key, name }`. Nil for a module with fewer than two.
---@param module table
---@return table[]? frames
function Model.Frames(module)
    local frames = {}
    for _, entry in ipairs(module.frames or {}) do
        for _, part in ipairs(module.parts or {}) do
            if part.frames and part.frames[entry[1]] ~= nil and not part.unavailable then
                frames[#frames + 1] = entry
                break
            end
        end
    end
    return #frames > 1 and not module.locked and frames or nil
end

---The name of one of a module's frames.
---@param module table
---@param frame string
---@return string
function Model.FrameName(module, frame)
    for _, entry in ipairs(module.frames or {}) do
        if entry[1] == frame then
            return entry[2]
        end
    end
    return frame
end

---The names of the frames that have their own value for an option, or for the slider in its row.
---@param module table
---@param option table
---@param pair? table
---@return string[] names
function Model.OwnFrames(module, option, pair)
    local names = {}
    for _, entry in ipairs(module.frames or {}) do
        for _, each in ipairs({ option, pair }) do
            local own = Model.Option(module, ns.FrameKey(each.key, entry[1]))
            if own and own.follows == each.key and Model.OptionChanged(module, own) then
                names[#names + 1] = entry[2]
                break
            end
        end
    end
    return names
end

-- A module's parts in the order they were made: each `{ key, name, option, part }`.
local function partsMade(module)
    local parts = {}
    for _, option in ipairs(shownOptions(module)) do
        if option.toggle then
            parts[#parts + 1] = { key = option.key, name = option.name, option = option,
                part = module.partsByKey and module.partsByKey[option.key] }
        end
    end
    return parts
end

-- Which of a module's parts have nothing under them (no option, tool page, key, button, example in
-- chat, or a sample of their own), by key: a band over nothing is a bar and a paragraph for one
-- checkbox, so the page draws each as a plain switch instead.
local function plainParts(module, parts)
    local plain, listed, bySection = {}, {}, {}
    for _, part in ipairs(parts) do
        plain[part.key], listed[part.key] = true, true
        if part.option.section then
            bySection[part.option.section] = part.key
        end
        local own = part.part
        if own and (own.BuildPage or own.example) then
            plain[part.key] = nil
        end
    end
    for _, option in ipairs(shownOptions(module)) do
        if option.part then
            plain[option.part] = nil
        end
    end
    for _, action in ipairs(module.actions or {}) do
        plain[action.part or bySection[action.section or ""] or ""] = nil
    end
    for _, entry in ipairs(module.keys or {}) do
        plain[entry.part or ""] = nil
    end
    if ns.Previews then
        local _, bands = ns.Previews.Places(module, listed)
        for key in pairs(bands) do
            plain[key] = nil
        end
    end
    return plain
end

---A module's parts, in the order its page shows them: each `{ key, name, option, part }`, `option`
---its checkbox and `part` what `module:NewPart` made. First the plain ones, which have nothing
---under them (`plain` true): those that share a `section` together with it as their `heading`,
---after those that don't. Then the ones with a band, in the order they were made.
---@param module table
---@return table[] parts
function Model.Parts(module)
    local made = partsMade(module)
    local plain = plainParts(module, made)
    local inSection, sections = {}, {}
    for _, part in ipairs(made) do
        local section = plain[part.key] and part.option.section
        if section then
            if not inSection[section] then
                inSection[section] = 0
                sections[#sections + 1] = section
            end
            inSection[section] = inSection[section] + 1
        end
    end
    local parts = {}
    local function add(test)
        for _, part in ipairs(made) do
            if test(part, part.option.section) then
                parts[#parts + 1] = part
            end
        end
    end
    add(function(part, section)
        part.plain = plain[part.key]
        return part.plain and (inSection[section or ""] or 0) < 2
    end)
    for _, heading in ipairs(sections) do
        if inSection[heading] > 1 then
            add(function(part, section)
                if part.plain and section == heading then
                    part.heading = heading
                    return true
                end
            end)
        end
    end
    add(function(part) return not part.plain end)
    return parts
end

---How many of a module's parts are on, and how many it has: nil for a module with none.
---@param module table
---@return number? on
---@return number? total
function Model.PartCount(module)
    local parts = partsMade(module)
    if #parts == 0 then
        return nil
    end
    local on = 0
    for _, part in ipairs(parts) do
        if ns.PartOn(module, part.key) then
            on = on + 1
        end
    end
    return on, #parts
end

---The tool pages a module opens (`BuildPage`): its own, then each part's, as `{ owner, title, part }`
---with `part` the part's key, or nil for the module's.
---@param module table
---@return table[] pages
function Model.Pages(module)
    local pages = {}
    if module.BuildPage then
        pages[1] = { owner = module, title = module.pageTitle or module.title or module.name }
    end
    for _, part in ipairs(module.parts or {}) do
        if part.BuildPage and not part.unavailable then
            pages[#pages + 1] = { owner = part, title = part.pageTitle or part.toggle.name or part.key,
                part = part.key }
        end
    end
    return pages
end

---Whether a tool page can be opened: its module on, and its part.
---@param module table
---@param part? string the part's key
---@return boolean
function Model.PageOpen(module, part)
    if not module.db.enabled or module.locked then
        return false
    end
    return part == nil or ns.PartOn(module, part)
end

-- The Tools tab ---------------------------------------------------------------------------------
-- The last group's tab lists more than its own modules (Controller Mode, and the tools for finding
-- what's wrong: Error Catcher, Console Variables, CPU Profiler, Taint Watcher, Debug). Every page
-- another group's module draws itself (Upgrade Arrows' weights, Gathering Map) is there too, before
-- them, so a page is the tab and a click away. All of them are always listed, each with a checkbox: a tool's is its
-- module's one switch, and a page's its module's (or its part's) own a second time. Picking a tool
-- shows its page while that can open, else its options, where it's turned on. A page of a locked
-- module or part, or one this client doesn't get, isn't listed.
--
-- Up to 2026-12-27 the group was a Developer tab of its own beside Tools, and a tool's page was on
-- Tools only once its module was turned on there: a player had to go to one tab to turn it on and
-- to the other to use it.
local TOOLS = "tools" -- the group's key

---A tool's key in the Tools tab: its module's name, and its part's after a slash.
---@param name string
---@param partKey? string
---@return string
function Model.ToolKey(name, partKey)
    return partKey and format("%s/%s", name, partKey) or name
end

---Every row of the Tools tab, in its order: the other groups' tool pages in the page's order
---(Model.All), a module's own before its parts', then the Tools group's modules. Each is `{ key,
---name, part, owner, title, ownerTitle, own }`: `name` its module's, `part` its part's key (nil for
---the module's own), `owner` what draws its page (Model.Pages; nil for a tool with none), and
---`own` true for one of the group's modules. `ownerTitle` is the module's or part's name where it
---isn't the page's title too (the weights' "Upgrade Arrows"), nil where it is.
---@return table[] tools
function Model.Tools()
    local tools = {}
    for _, name in ipairs(Model.All()) do
        local module = ns.modules[name]
        local own = Kit.GroupOf(module) == TOOLS
        if own then
            tools[#tools + 1] = { key = Model.ToolKey(name), name = name, title = module.title or name,
                owner = module.BuildPage and module or nil, own = true }
        end
        for _, entry in ipairs(not module.locked and Model.Pages(module) or {}) do
            local part = entry.part and module.partsByKey and module.partsByKey[entry.part]
            if not (part and part.locked) and (part or not own) then
                local owner = part and (part.toggle.name or entry.part) or module.title or name
                tools[#tools + 1] = { key = Model.ToolKey(name, entry.part), name = name, part = entry.part,
                    owner = entry.owner, title = entry.title, ownerTitle = owner ~= entry.title and owner or nil }
            end
        end
    end
    return tools
end

---One of the Tools tab's rows by its key (Model.ToolKey), nil when it isn't listed.
---@param key? string
---@return table? tool
function Model.Tool(key)
    for _, tool in ipairs(Model.Tools()) do
        if tool.key == key then
            return tool
        end
    end
end

---Whether a tool's page can open: it has one, and what draws it is on.
---@param tool table one of Model.Tools
---@return boolean
function Model.ToolOpens(tool)
    return tool.owner ~= nil and Model.PageOpen(ns.modules[tool.name], tool.part)
end

---What the Tools tab opens on: `last`, the one picked last this session, while it's listed, else
---the first whose page can open, else the first.
---@param last? string a key
---@return table? tool nil when there are none
function Model.ToolToOpen(last)
    local tools = Model.Tools()
    for _, tool in ipairs(tools) do
        if tool.key == last then
            return tool
        end
    end
    for _, tool in ipairs(tools) do
        if Model.ToolOpens(tool) then
            return tool
        end
    end
    return tools[1]
end

---What another group's page that can't open needs turned on, as the gray line its place shows (nil
---while it can open, and for one of the group's own modules, whose options show in its place).
---@param tool table one of Model.Tools
---@return string? text
function Model.ToolNeeds(tool)
    local module = ns.modules[tool.name]
    if tool.own or Model.ToolOpens(tool) then
        return nil
    end
    -- Name the requested feature even if its dormant checkbox defaults to on.
    local part = tool.part and Model.Option(module, tool.part)
    local what = module.title or tool.name
    if part and (not module.db.enabled or not ns.PartOn(module, tool.part)) then
        what = format("%s > %s", what, part.name)
    end
    return format(L.SETTINGS_TOOL_NEEDS, what)
end

---Whether a tool's row shows its checkbox ticked: its module is on, and its part.
---@param tool table one of Model.Tools
---@return boolean
function Model.ToolOn(tool)
    return Model.PageOpen(ns.modules[tool.name], tool.part)
end

---The same activation as the part or module checkbox, from the row's checkbox or Turn On.
---@param tool table one of Model.Tools
function Model.TurnOnTool(tool)
    local switch = tool.part and ns.Switch(tool.name .. ":" .. tool.part)
    if switch then
        switch.Set(true)
    elseif not tool.part then
        ns.Switch(tool.name).Set(true)
    end
end

---A tool page's row's checkbox, clicked: ticked turns on what the page needs (Model.TurnOnTool);
---unticked turns off the page's own owner only, the part for a part's page (Upgrade Arrows, not
---all of Item Marks), the module for a module's own.
---@param tool table one of Model.Tools
---@param on boolean
function Model.SetToolOn(tool, on)
    if on then
        Model.TurnOnTool(tool)
    elseif tool.part then
        ns.SetOption(tool.name, tool.part, false)
    else
        ns.SetEnabled(tool.name, false)
    end
end

-- Rows ----------------------------------------------------------------------------------------------

-- Another addon doing the same job as a module or one of its parts (Data/Overlaps.lua, through
-- ns.OtherAddons): one gray row each, under the part's band for a part's, shown while ours is on
-- and the other addon has that feature on too. Only for the addons that are loaded, which is all
-- of them by the time Settings first asks, after login: the rows are made once per module. A row
-- per wording, so the addons that share one (the gathering map addons) share a row, and every
-- other addon gets the shared L.OVERLAP_NOTICE with its name. No popup, and no setting changes.
local overlapRows = setmetatable({}, { __mode = "k" }) -- module -> its overlap notices

local function addOverlapRows(rows, module, partKey)
    local byText, order = {}, {}
    for _, entry in ipairs(ns.OtherAddons.Overlaps(module.name, partKey)) do
        local addOns = C_AddOns
        if not entry.quiet and addOns and addOns.IsAddOnLoaded and addOns.IsAddOnLoaded(entry.addon) then
            local text = entry.text or format(L.OVERLAP_NOTICE, entry.title)
            if not byText[text] then
                byText[text] = { text = text, description = entry.description or L.OVERLAP_NOTICE_DESC }
                order[#order + 1] = byText[text]
            end
            local group = byText[text]
            group[#group + 1] = entry
        end
    end
    for _, group in ipairs(order) do
        rows[#rows + 1] = {
            text = group.text, description = group.description, part = partKey, overlap = true,
            shown = function()
                if not Model.PageOpen(module, partKey) then
                    return false
                end
                for _, entry in ipairs(group) do
                    if ns.OtherAddons.OverlapOn(entry) then
                        return true
                    end
                end
                return false
            end,
        }
    end
end

---The notices of another addon doing the same job as a module or one of its parts (`overlap`
---true, `part` the part's key for a part's), made once per module.
---@param module table
---@return table[]
function Model.OverlapNotices(module)
    local rows = overlapRows[module]
    if rows then
        return rows
    end
    rows = {}
    if module.name then
        addOverlapRows(rows, module, nil)
        for _, part in ipairs(module.parts or {}) do
            if not part.unavailable then
                addOverlapRows(rows, module, part.key)
            end
        end
    end
    overlapRows[module] = rows
    return rows
end

---A module's notices as a list (ns.Start makes a lone one a list, but this is read before too),
---with the rows of another addon doing the same job after its own (Model.OverlapNotices).
---@param module table
---@return table[]
function Model.Notices(module)
    local notices = module.notice
    if type(notices) == "table" and notices[1] == nil and next(notices) ~= nil then
        notices = { notices }
    elseif type(notices) ~= "table" then
        notices = {}
    end
    local overlaps = Model.OverlapNotices(module)
    if #overlaps == 0 then
        return notices
    end
    local all = {}
    for _, notice in ipairs(notices) do
        all[#all + 1] = notice
    end
    for _, notice in ipairs(overlaps) do
        all[#all + 1] = notice
    end
    return all
end

---A module's limits: its own notices that are always there and have nothing to press ("waits for
---combat to end", "an estimate"), which the page keeps behind an info icon beside the module's
---title instead of in rows over its options. Not a part's, which are under its band, and none
---for a locked module, whose notice says why it's locked.
---@param module table
---@return table[] notices
function Model.Limits(module)
    local limits = {}
    if module.locked then
        return limits
    end
    for _, notice in ipairs(Model.Notices(module)) do
        if not (notice.part or notice.option or notice.shown or notice.button or notice.goTo) then
            limits[#limits + 1] = notice
        end
    end
    return limits
end

---Whether a notice about one option (`notice.option`) shows: by its own `shown`, or without one
---while the option is on (a checkbox ticked, a dropdown not at "off").
---@param module table
---@param notice table
---@param key? string the option's key on a frame's tab, where it's that frame's own
---@return boolean
function Model.OptionNoticeShown(module, notice, key)
    if notice.shown then
        return notice.shown() and true or false
    end
    local value = module.db[key or notice.option]
    return value ~= nil and value ~= false and value ~= "off"
end

---What a module, or its part `partKey`, would say in chat as its options are now: the lines its
---`example` gives, made with its own format strings and made-up values, without the addon's name
---in front (ns.ChatText shows them in the style returned second). Empty when it has no `example`,
---when that says nothing as things are set, while its Chat Messages is Off (`ChatStyle`), and for a
---locked module.
---@param module table
---@param partKey? string
---@return string[] lines
---@return string? style its Chat Messages' style, `"addon"` or `"game"`
function Model.Example(module, partKey)
    local owner = module
    if partKey ~= nil then
        owner = module.partsByKey and module.partsByKey[partKey]
    end
    local style = owner and owner:ChatStyle()
    if not owner or type(owner.example) ~= "function" or module.locked or not style then
        return {}
    end
    local said = ns.Call(owner.example, owner) -- an error is reported, and shows nothing
    if type(said) == "string" then
        return { said }, style
    end
    local lines = {}
    for _, line in ipairs(type(said) == "table" and said or {}) do
        if type(line) == "string" then
            lines[#lines + 1] = line
        end
    end
    return lines, style
end

-- The option `key` of `module`, or nil.
local function optionOf(module, key)
    for _, option in ipairs(module and module.options or {}) do
        if option.key == key then
            return option
        end
    end
end
Model.Option = optionOf

-- The rows with every run of options that set one look (`option.look`: a text's outline and Smooth
-- Text, a box's border and background) folded into one `look` row before them.
local function foldLooks(rows)
    local out, open = {}, nil
    for i, row in ipairs(rows) do
        local look = row.kind == "option" and row.option.look or nil
        if open and (row.kind == "conflict" or row.kind == "notice" or row.kind == "own")
            and open.keys[row.option.key] then
            row.fold = open.key
        elseif open and look == open.look and row.partKey == open.partKey then
            row.fold = open.key
            open.keys[row.option.key] = true
            open.options[#open.options + 1] = row
        else
            open = nil
            local more = false -- another option of the look comes after it, past its own conflicts
            for at = i + 1, look and #rows or 0 do
                local after = rows[at]
                if after.kind == "option" then
                    more = after.option.look == look and after.partKey == row.partKey
                    break
                elseif after.kind ~= "conflict" and after.kind ~= "notice" and after.kind ~= "own" then
                    break
                end
            end
            if more then
                open = { kind = "look", look = look, key = row.option.key, options = { row }, partKey = row.partKey,
                    depth = row.depth, keys = { [row.option.key] = true } }
                row.fold = open.key
                out[#out + 1] = open
            end
        end
        out[#out + 1] = row
    end
    return out
end

---The rows of a module's page under its notices, top to bottom. Each is a table with a `kind`:
---
--- - `header`: a section's name (`text`), `small` for one inside a part's band.
--- - `switch`: a part with nothing under it (`part`, one of Model.Parts, `plain`): its checkbox, its
---   name, and what it does in gray, in one row.
--- - `band`: a part (`part`, one of Model.Parts), with `count`, the options under it, and `option`,
---   its checkbox: on a frame's tab, the one for that frame.
--- - `frames`: which of its frames a part is on for (`part`), first in its band.
--- - `look`: the options after it that set one look (`look`, "text" or "box"), folded into this
---   one row: `options`, the option rows, each with `fold`, this row's `key`, as their conflicts and
---   notices have.
--- - `option`: `option`, `depth` (how many options it's under, by `requires`), and `pair`, the
---   slider drawn in a checkbox's row (`slider`), which gets no row of its own.
--- - `conflict`: under an option, `conflict` (one of its `conflicts`), `other` (the option it
---   clashes with), `otherModule` (that option's module, when it's another's), and `beside`, true
---   when the other is within two rows and needs no button to reach.
--- - `own`: under an option on the All Frames tab, for the names of the frames that have their own
---   value for it (Model.OwnFrames of `option` and `pair`): shown while any has.
--- - `notice`: under an option, after its conflicts, `notice` (one of the module's notices that
---   names it with `option`).
--- - `action`: a button (`action`, and `index`, its place in `module.actions`).
--- - `key`: a key binding (`entry`, one of `module.keys`): first under its section's header, or
---   Options without one, and a part's first in its band.
--- - `page`: a part's tool page (`page`, one of Model.Pages).
--- - `text`: a line of gray text (`text`): a part whose band holds no option says what it does, a
---   module with none says so.
---
---A row of a part has `partKey`. A module's own options come first, under their section headers
---(Options, without one), then its plain parts as switches (under the section they share, or Extras
---after options of the module's own), then a band per other part with its options under the part's
---own headers and its buttons at its end, then the module's other buttons. A locked module has no
---rows.
---
---A module with frames (Model.Frames) has a tab for all of them, whose rows these are, and one for
---each: with `frame`, the parts that cover it, with that frame's own checkboxes and options, and
---nothing else.
---@param module table
---@param frame? string
---@return table[] rows
function Model.Rows(module, frame)
    local rows = {}
    if module.locked then
        return rows
    end
    local options, byKey = {}, {}
    for _, option in ipairs(shownOptions(module)) do
        byKey[option.key] = option
        if inScope(module, option, frame) then
            options[#options + 1] = option
        end
    end
    local parts = {}
    for _, part in ipairs(Model.Parts(module)) do
        local covers = part.part and part.part.frames
        if not frame or covers and covers[frame] ~= nil then
            parts[#parts + 1] = part
        end
    end
    local bySection = {} -- a part's section -> the part's key
    for _, part in ipairs(parts) do
        if part.option.section then
            bySection[part.option.section] = part.key
        end
    end
    -- The buttons: a part's in its band, one with a section at the top of that section, the rest
    -- at the end of the page.
    local partActions, sectionActions, looseActions = {}, {}, {}
    local actions = not frame and module.actions or {}
    for i, action in ipairs(actions) do
        local entry = { kind = "action", action = action, index = i }
        local partKey = action.part or (action.section and bySection[action.section])
        local list = looseActions
        if partKey then
            entry.partKey = partKey
            partActions[partKey] = partActions[partKey] or {}
            list = partActions[partKey]
        elseif action.section then
            sectionActions[action.section] = sectionActions[action.section] or {}
            list = sectionActions[action.section]
        end
        list[#list + 1] = entry
    end
    -- The key bindings, by the part or the section they go first in ("" for the module's own top).
    local partKeys, sectionKeys = {}, {}
    for _, entry in ipairs(not frame and module.keys or {}) do
        local lists, at = sectionKeys, entry.section or ""
        if entry.part then
            lists, at = partKeys, entry.part
        end
        lists[at] = lists[at] or {}
        lists[at][#lists[at] + 1] = { kind = "key", entry = entry, partKey = entry.part }
    end
    -- The options in the order they're drawn, for a conflict's "within two rows".
    local drawn = {}
    local function addOption(option, partKey)
        local pair = option.slider and byKey[option.slider]
        if pair and ns.OptionKind(pair) ~= "slider" then
            pair = nil
        end
        local depth, up = 0, option.requires and byKey[option.requires]
        while up do
            depth = depth + 1
            up = up.requires and byKey[up.requires]
        end
        local row = { kind = "option", option = option, pair = pair, depth = depth, partKey = partKey }
        rows[#rows + 1] = row
        drawn[#drawn + 1] = row
        row.at = #drawn
        return row
    end
    local paired = {} -- sliders drawn in a checkbox's row
    for _, option in ipairs(options) do
        local pair = option.slider and byKey[option.slider]
        if pair and ns.OptionKind(pair) == "slider" then
            paired[pair.key] = true
        end
    end
    local function addAll(list)
        for _, entry in ipairs(list or {}) do
            rows[#rows + 1] = entry
        end
    end

    -- The module's own options, under their section headers.
    local own = {}
    for _, option in ipairs(options) do
        if not option.toggle and not option.part then
            own[#own + 1] = option
        end
    end
    local section
    if sectionKeys[""] or (own[1] and not own[1].section) then
        rows[#rows + 1] = { kind = "header", text = L.SETTINGS_OPTIONS }
        addAll(sectionKeys[""])
    end
    for _, option in ipairs(own) do
        if option.section and option.section ~= section then
            section = option.section
            rows[#rows + 1] = { kind = "header", text = section }
            addAll(sectionKeys[section])
            sectionKeys[section] = nil
            addAll(sectionActions[section])
            sectionActions[section] = nil
        end
        if not paired[option.key] then
            addOption(option)
        end
    end
    -- Buttons of a section no option is in, under its own header.
    for _, action in ipairs(actions) do
        local list = action.section and sectionActions[action.section]
        if list then
            rows[#rows + 1] = { kind = "header", text = action.section }
            addAll(list)
            sectionActions[action.section] = nil
        end
    end

    -- A band per part.
    local pages = {}
    for _, page in ipairs(Model.Pages(module)) do
        if page.part and not frame then
            pages[page.part] = page
        end
    end
    local heading = #rows > 0 and L.SETTINGS_EXTRAS or nil
    for _, part in ipairs(parts) do
        if part.plain then
            local over = part.heading or heading
            if over and over ~= section then
                section = over
                rows[#rows + 1] = { kind = "header", text = over }
            end
            rows[#rows + 1] = { kind = "switch", part = part, partKey = part.key }
        end
    end
    local function addBand(part)
        local key = part.key
        local frameKeys = part.part and part.part.frameKeys
        local band = { kind = "band", part = part, partKey = key, count = 0, frame = frame,
            option = frame and frameKeys and byKey[frameKeys[frame]] or part.option }
        rows[#rows + 1] = band
        local top = #rows + 1
        if frameKeys and not frame then
            rows[#rows + 1] = { kind = "frames", part = part, partKey = key }
        end
        if pages[key] then
            rows[#rows + 1] = { kind = "page", page = pages[key], partKey = key }
        end
        local keysAt = #rows + 1
        local subsection
        for _, option in ipairs(options) do
            if option.part == key then
                band.count = band.count + 1
                if option.subsection and option.subsection ~= subsection then
                    subsection = option.subsection
                    rows[#rows + 1] = { kind = "header", text = subsection, small = true, partKey = key }
                end
                if not paired[option.key] then
                    addOption(option, key)
                end
            end
        end
        if band.count == 0 and part.option.description and not (frame and frameKeys) then
            table.insert(rows, top, { kind = "text", text = part.option.description, partKey = key })
            keysAt = keysAt + 1 -- after the line that says what the part does
        end
        for i, row in ipairs(partKeys[key] or {}) do
            table.insert(rows, keysAt + i - 1, row)
        end
        addAll(partActions[key])
    end
    for _, part in ipairs(parts) do
        if not part.plain then
            addBand(part)
        end
    end
    addAll(looseActions)

    -- Each option's conflicts, right under it, after the frames that don't follow it.
    local out = {}
    for _, row in ipairs(rows) do
        out[#out + 1] = row
        local part = not frame and row.kind == "option" and row.partKey and module.partsByKey[row.partKey]
        if part and part.frameKeys and row.option.frames ~= false then
            out[#out + 1] = { kind = "own", option = row.option, pair = row.pair, partKey = row.partKey }
        end
        for _, conflict in ipairs(row.kind == "option" and row.option.conflicts or {}) do
            local otherModule = conflict.module and ns.modules[conflict.module]
            local other, beside = nil, false
            if conflict.module then
                other = optionOf(otherModule, conflict.key)
            else
                other = byKey[conflict.key]
                for _, each in ipairs(drawn) do
                    if each.option == other or each.pair == other then
                        beside = each.at ~= row.at and abs(each.at - row.at) <= 2
                    end
                end
            end
            if other then
                out[#out + 1] = { kind = "conflict", option = row.option, conflict = conflict, other = other,
                    otherModule = otherModule and conflict.module or nil, beside = beside, partKey = row.partKey }
            end
        end
        -- And the notices about it, or about the slider in its row.
        if row.kind == "option" then
            for _, notice in ipairs(Model.Notices(module)) do
                for _, option in ipairs({ row.option, row.pair }) do
                    if notice.option ~= nil and notice.option == (option.follows or option.key) then
                        out[#out + 1] = { kind = "notice", option = row.option, notice = notice,
                            partKey = row.partKey, key = option.key }
                    end
                end
            end
        end
    end
    if #out == 0 and #Model.Pages(module) == 0 then
        out[1] = { kind = "text", text = L.SETTINGS_NO_OPTIONS }
    end
    return foldLooks(out)
end

---The bands of a module's page that start folded: all of them on a page with more options than
---this, so it opens on its parts' names rather than on a scroll of rows.
Model.LONG = 40

-- Whether a module's bands start folded.
local function startsFolded(module)
    local count = 0
    for _, option in ipairs(shownOptions(module)) do
        if not option.toggle and not option.frame then
            count = count + 1
        end
    end
    return count > Model.LONG
end

---Whether a part's band is folded on its module's page: as the player left it, else as the page
---starts.
---@param module table
---@param partKey string
---@return boolean
function Model.BandFolded(module, partKey)
    local all = ns.db.foldedBands
    local own = type(all) == "table" and all[module.name]
    if type(own) == "table" and type(own[partKey]) == "boolean" then
        return own[partKey]
    end
    return startsFolded(module)
end

---Folds or opens a part's band, and remembers it where that isn't how the page starts.
---@param module table
---@param partKey string
---@param fold boolean
function Model.FoldBand(module, partKey, fold)
    local all = ns.db.foldedBands
    if type(all) ~= "table" then
        all = {}
        ns.db.foldedBands = all
    end
    local name = module.name
    local own = type(all[name]) == "table" and all[name] or {}
    if fold == startsFolded(module) then
        own[partKey] = nil
    else
        own[partKey] = fold
    end
    all[name] = next(own) ~= nil and own or nil
end

---What a `look` row says its options come to: "global" while a text look follows Text Style,
---"default" while a box's is as a reset leaves it, else "custom".
---@param module table
---@param row table a `look` row of Model.Rows
---@return string
function Model.LookState(module, row)
    local state = row.look == "text" and "global" or "default"
    for _, each in ipairs(row.options) do
        local option = each.option
        if state == "global" and module.db[option.key] ~= ns.Fonts.GLOBAL
            or state == "default" and Model.OptionChanged(module, option) then
            return "custom"
        end
    end
    return state
end

---Whether a conflict row shows: both options' modules on, and the conflict's `when` true.
---@param module table
---@param row table a `conflict` row of Model.Rows
---@return boolean
function Model.ConflictShown(module, row)
    if not module.db.enabled then
        return false
    end
    if row.otherModule then
        local other = ns.modules[row.otherModule]
        return other.db.enabled and row.conflict.when(module.db, other.db) and true or false
    end
    return row.conflict.when(module.db) and true or false
end

---What stands in the way of a key binding, for its row on the Key Bindings page: "on" (nothing, it
---works), "off" (its module or part is, which Model.TurnOnKey turns on), or "needs" (an option of
---theirs, `needs`: the player's to choose on their page, since it may change more than the key).
---@param module table
---@param entry table one of `module.keys`
---@return string state
function Model.KeyState(module, entry)
    if entry.available and not entry.available() then
        return "needs"
    end
    return Model.KeyOn(module, entry) and "on" or "off"
end

---Every key binding of the addon's, for the Key Bindings page: those that work now, then the rest,
---each in the Settings page's order. Each is `{ name, module, entry, owner }`: the module's name,
---the module, its entry in `module.keys`, and the title of what turns it on, its part or the module.
---@return table[] keys
function Model.Keys()
    local keys, rest = {}, {}
    for _, name in ipairs(Model.All()) do
        local module = ns.modules[name]
        for _, entry in ipairs(not module.locked and module.keys or {}) do
            local part = entry.part and Model.Option(module, entry.part)
            local list = Model.KeyState(module, entry) == "on" and keys or rest
            list[#list + 1] = { name = name, module = module, entry = entry,
                owner = part and part.name or module.title or name }
        end
    end
    for _, key in ipairs(rest) do
        keys[#keys + 1] = key
    end
    return keys
end

---Turns on what a key binding belongs to, as its own checkbox does: its part, or its module.
---@param key table one of Model.Keys
function Model.TurnOnKey(key)
    ns.Switch(key.entry.part and key.name .. ":" .. key.entry.part or key.name).Set(true)
end

---Whether a key binding does anything as things are set: its module and part on and what it needs
---there (`available`), or always for one that works with the module off (`always`).
---@param module table
---@param entry table one of `module.keys`
---@return boolean
function Model.KeyOn(module, entry)
    if module.locked or (entry.available and not entry.available()) then
        return false
    elseif entry.always then
        return true
    end
    return module.db.enabled and (not entry.part or ns.PartOn(module, entry.part)) and true or false
end

-- Changed -------------------------------------------------------------------------------------------

---Whether an option isn't what a reset gives (ns.BaseValue: the profile's preset's value, else its
---default). One frame's own is once the player gave it a value, whatever that is: a reset has it
---follow the option for all frames again.
---@param module table
---@param option table
---@return boolean
function Model.OptionChanged(module, option)
    if option.follows and ns.Store.IsSet(ns.db, ns.Store.profile, module.name, option.key) then
        return true
    end
    return module.db[option.key] ~= ns.BaseValue(module, option.key)
end

---A module's options that differ from the profile's base, in the order its page shows them.
---@param module table
---@return table[] options
function Model.ChangedOptions(module)
    local changed = {}
    for _, option in ipairs(shownOptions(module)) do
        if Model.OptionChanged(module, option) then
            changed[#changed + 1] = option
        end
    end
    return changed
end

---Whether anything of a module differs from the profile's base: whether it's on, or an option.
---@param module table
---@return boolean
function Model.Changed(module)
    if (module.db.enabled and true or false) ~= (ns.BaseValue(module, "enabled") and true or false) then
        return true
    end
    for _, option in ipairs(shownOptions(module)) do
        if Model.OptionChanged(module, option) then
            return true
        end
    end
    return false
end

---Puts a module back to what a reset gives: each option to its base (ns.BaseValue), forgotten as a
---choice, and on or off as the profile starts it. What it collects (its data), its debug options,
---and Blizzard's own settings among its options (`cvar`, `linked`) stay.
---@param name string
function Model.ResetModule(name)
    local module = ns.modules[name]
    -- Stage every value before dispatch. Resetting a child first could briefly start a
    -- macro writer even though the final state of the module was off.
    local changed = {}
    for _, option in ipairs(shownOptions(module)) do
        local key = option.key
        if not (option.cvar or option.linked) and type(module.defaults[key]) ~= "table" then
            local before = module.db[key]
            module.db[key] = nil
            if module.db[key] ~= before then
                changed[#changed + 1] = key
            end
        end
    end
    if not module.locked then
        ns.SetEnabled(name, ns.BaseValue(module, "enabled") and true or false)
    end
    module.db.enabled = nil -- at its base: forgotten, not a choice
    for _, key in ipairs(changed) do
        ns.OptionChanged(module, key)
    end
end

-- NEW marks -----------------------------------------------------------------------------------------
-- A module added (`added`) after the version the player last saw it in is marked NEW, and so is an
-- option added or changed (`changed`) since then, unless its module is new itself, and its module
-- and part with it. A module is seen once the player has clicked it and moved on. What's saved
-- stays small: the version everything was seen in (ns.db.seenVersion), and the version each module
-- was seen in since (ns.db.seenModules), dropped once nothing seen can be marked. What's tagged
-- after the last release in Changelog.lua isn't released yet, so only a development or test copy
-- has it, whose own version is the release before: a version can't say it was seen. So a click
-- saves what of the module is unreleased instead (ns.db.seenUnreleased), and its marks go; a
-- later build that adds or changes something of it gives a different list, which marks it again.

local marked = {} -- module name (a new module), module table (one with a marked option), or
                  -- option table -> true while it's marked
local marking = false -- Model.MarkNew has run: a client that can't draw the label never does

---The newest version in Changelog.lua with a date, so released, and older than `before` if given.
---@param before? string
---@return string version "0" without one
function Model.LastRelease(before)
    for _, release in ipairs(ns.changelog or {}) do
        if release.date and (not before or ns.Text.NewerVersion(before, release.version)) then
            return release.version
        end
    end
    return "0"
end

-- Whether `version` is after the last release, so not released yet.
local function unreleased(version)
    return type(version) == "string" and ns.Text.NewerVersion(version, Model.LastRelease()) and true or false
end

-- What of a module isn't released yet, as one string ("" for nothing): its own `added`, else each
-- option's `added` or `changed` by its key, the same that would mark it.
local function unreleasedOf(module)
    if unreleased(module.added) then
        return "@" .. module.added
    end
    local list = {}
    for _, option in ipairs(shownOptions(module)) do
        local version = unreleased(option.added) and option.added
            or unreleased(option.changed) and option.changed
        if version then
            list[#list + 1] = format("%s@%s", tostring(option.key or option.name), version)
        end
    end
    sort(list)
    return table.concat(list, ",")
end

-- The unreleased lists of the modules seen (unreleasedOf), by name.
local function seenUnreleased()
    if type(ns.db.seenUnreleased) ~= "table" then
        ns.db.seenUnreleased = {}
    end
    return ns.db.seenUnreleased
end

-- A version after the one module `name` was last seen in, and not after this one, or one not
-- released yet, unless the module was seen with what it has unreleased now (`seenNow`).
local function since(version, name, seenNow)
    local Text = ns.Text
    if type(version) ~= "string" then
        return false
    end
    if unreleased(version) then
        return not seenNow
    end
    local seenIn = ns.db.seenVersion
    local module = ns.db.seenModules[name]
    if type(module) == "string" and Text.NewerVersion(module, seenIn) then
        seenIn = module
    end
    return Text.NewerVersion(version, seenIn) and not Text.NewerVersion(version, ns.version) and true or false
end

---Marks what's new, afresh. With nothing marked but what's unreleased, everything up to this
---version has been seen, so that's saved in place of each module.
function Model.MarkNew()
    marking = true
    wipe(marked)
    local unseen -- something marked that seeing it takes away
    local seen = seenUnreleased()
    -- A module's list that changed since it was seen is forgotten, and marks it again.
    for name, list in pairs(seen) do
        local module = ns.modules[name]
        if not module or unreleasedOf(module) ~= list then
            seen[name] = nil
        end
    end
    local function mark(key, module, version, name)
        if since(version, name, seen[name] ~= nil) then
            marked[key] = true
            if module then
                marked[module] = true
            end
            unseen = unseen or not unreleased(version)
            return true
        end
    end
    for _, name in ipairs(Model.All()) do
        local module = ns.modules[name]
        -- All of a new module is new, so its options aren't marked.
        if not mark(name, nil, module.added, name) then
            local options, newParts = shownOptions(module), {}
            for _, option in ipairs(options) do
                if option.toggle and mark(option, module, option.added, name) then
                    newParts[option.key] = true
                end
            end
            -- Nor are a new part's: the mark is on the part.
            for _, option in ipairs(options) do
                if not marked[option] and not newParts[option.part or ""] then
                    if not mark(option, module, option.added, name) then
                        mark(option, module, option.changed, name)
                    end
                end
            end
        end
    end
    if not unseen then
        if ns.Text.NewerVersion(ns.version, ns.db.seenVersion) then
            ns.db.seenVersion = ns.version
        end
        wipe(ns.db.seenModules)
    end
end

---Whether a module (by name: itself, or something in it) or one of its options (the option's
---table) is marked NEW.
---@param key string|table
---@return boolean
function Model.IsNew(key)
    if type(key) == "string" then
        return (marked[key] or marked[ns.modules[key]]) and true or false
    end
    return marked[key] and true or false
end

---Whether a module is new itself, so its options aren't marked one by one.
---@param name string
---@return boolean
function Model.ModuleNew(name)
    return marked[name] and true or false
end

---Whether a part is marked NEW: its checkbox, or an option under it.
---@param module table
---@param key string the part's key
---@return boolean
function Model.PartNew(module, key)
    for _, option in ipairs(shownOptions(module)) do
        if marked[option] and (option.part == key or option.toggle and option.key == key) then
            return true
        end
    end
    return false
end

---How a module's or a part's name is marked: "new", the word, on what is new itself, "dot" on what
---only has something new in it, or false.
---@param module table
---@param partKey? string
---@return string|false
function Model.Mark(module, partKey)
    if partKey == nil then
        return Model.ModuleNew(module.name) and "new" or Model.IsNew(module.name) and "dot"
    end
    local toggle = Model.Option(module, partKey)
    return toggle and Model.IsNew(toggle) and "new" or Model.PartNew(module, partKey) and "dot"
end

---Whether a group holds a module marked NEW (Model.IsNew), for a mark on its tab.
---@param group string a group's key
---@return boolean
function Model.GroupNew(group)
    for _, name in ipairs(Model.Modules(group)) do
        if Model.IsNew(name) then
            return true
        end
    end
    return false
end

---Saves that the player has seen a module, and drops its marks. Does nothing for one that has
---none.
---@param name string
---@return boolean changed whether marks went
function Model.See(name)
    local module = ns.modules[name]
    if not (marking and module and (marked[name] or marked[module])) then
        return false
    end
    ns.db.seenModules[name] = ns.version
    local list = unreleasedOf(module)
    seenUnreleased()[name] = list ~= "" and list or nil
    Model.MarkNew()
    return true
end

---Puts the version last seen back to the release before this one, so the page marks what a player
---updating from it would see.
function Model.ResetSeen()
    ns.db.seenVersion = Model.LastRelease(ns.version)
    wipe(ns.db.seenModules)
    wipe(seenUnreleased())
    if marking then
        Model.MarkNew()
    end
end

---The first module, in the page's order, with something the player hasn't seen yet, or nil.
---@return string? name
function Model.FirstNew()
    for _, name in ipairs(Model.All()) do
        if Model.IsNew(name) then
            return name
        end
    end
end

-- Search --------------------------------------------------------------------------------------------

local function lower(...)
    local text = {}
    for i = 1, select("#", ...) do
        local piece = select(i, ...)
        if type(piece) == "string" then
            text[#text + 1] = piece
        end
    end
    return ns.Text.Lower(table.concat(text, "\n"))
end

---What the search looks for in an option: its name and description (its tooltip), lowercased.
---@param option table
---@return string
function Model.OptionText(option)
    return lower(option.name, option.description)
end

---What the search looks for in a notice: its text and its tooltip's, lowercased. A notice's tooltip
---can be a function (drawn when shown); only text that's there now is searched.
---@param notice table
---@return string
function Model.NoticeText(notice)
    return lower(notice.text, notice.description)
end

---A place on the page as words: "Group > Module", and "> Part" with one.
---@param module table
---@param partKey? string
---@return string
function Model.Path(module, partKey)
    local path = format("%s > %s", Kit.GROUP_NAMES[Kit.GroupOf(module)], module.title or module.name)
    local part = partKey and optionOf(module, partKey)
    if part then
        path = format("%s > %s", path, part.name)
    end
    return path
end

-- Whether a hit is in the state asked for: "on", "off", "changed", "new", or any without one.
local function inState(state, module, partKey, option)
    if not state or state == "all" then
        return true
    end
    if state == "on" or state == "off" then
        local on = module.db.enabled and not module.locked and (not partKey or ns.PartOn(module, partKey))
        return (on and true or false) == (state == "on")
    elseif state == "changed" then
        if option then
            return Model.OptionChanged(module, option)
        elseif partKey then
            for _, each in ipairs(shownOptions(module)) do
                if (each.part == partKey or each.key == partKey) and Model.OptionChanged(module, each) then
                    return true
                end
            end
            return false
        end
        return Model.Changed(module)
    elseif state == "new" then
        if option then
            return Model.IsNew(option)
        elseif partKey then
            return Model.PartNew(module, partKey)
        end
        return Model.IsNew(module.name)
    end
    return true
end

---How well a name answers a search, lower first: 1 the whole name, 2 its start, 3 the start of a
---word in it, 4 anywhere in it, nil not in it. Both lowercased. A word starts after a space or an
---ASCII punctuation mark; a language written without spaces finds it anywhere, which is 4.
---@param name string
---@param find string
---@return number? rank
function Model.NameRank(name, find)
    if name == find then
        return 1
    end
    local at = name:find(find, 1, true)
    if not at then
        return nil
    elseif at == 1 then
        return 2
    end
    while at do
        if name:sub(at - 1, at - 1):find("[%s%p]") then
            return 3
        end
        at = name:find(find, at + 1, true)
    end
    return 4
end

local KIND_ORDER = { module = 1, part = 2, page = 3, option = 4, key = 5 }

---Searches every module, part, and option by name and description (a module by its notices too),
---and every tool page by its title, in every group, whatever tab is open. Each result is `{ kind,
---name, partKey, key, title, path, rank }`: `kind` is "module", "part", "page", or "option",
---`name` the module's, `partKey` the part's (a page's part, nil for the module's own), `key` the
---option's, `path` where it is (Model.Path), and `rank` how well its title answers the text
---(Model.NameRank, 5 for a hit only in its description or notices). Ranked best first; among the
---same rank a module before a part before a page before an option, then in the page's order. With
---`state` ("on", "off", "changed", "new"), only what is in that state, and with no text everything
---that is, in the page's order: modules and parts for on and off, options too for changed and new.
---A page is found only by text, and never as changed or new: it has no settings of its own. A
---page's result opens it on the Tools tab, as every way to a tool page does. A key binding (kind "key", `key` its binding and `entry`
---its declaration) is found the same way, by its name and by the words Key Binding.
---@param text? string
---@param state? string
---@return table[] results
function Model.Search(text, state)
    local find = text and text ~= "" and ns.Text.Lower(text) or nil
    local results = {}
    if not find and (not state or state == "all") then
        return results
    end
    local withOptions = find or state == "changed" or state == "new"
    local function has(haystack)
        return not find or haystack:find(find, 1, true) ~= nil
    end
    local function add(result)
        result.rank = find and Model.NameRank(ns.Text.Lower(result.title or ""), find) or 5
        result.order = #results + 1
        results[#results + 1] = result
    end
    for _, name in ipairs(Model.All()) do
        local module = ns.modules[name]
        local own = { lower(module.title or name, module.description) }
        for _, notice in ipairs(Model.Notices(module)) do
            own[#own + 1] = Model.NoticeText(notice)
        end
        for _, entry in ipairs(find and not module.locked and state ~= "changed" and state ~= "new"
            and module.keys or {}) do
            if has(lower(entry.name, L.SETTINGS_KEY)) and inState(state, module, entry.part) then
                add({ kind = "key", name = name, partKey = entry.part, key = entry.binding, entry = entry,
                    title = entry.name, path = Model.Path(module, entry.part) })
            end
        end
        if has(table.concat(own, "\n")) and inState(state, module) then
            add({ kind = "module", name = name, title = module.title or name, path = Model.Path(module) })
        end
        if find and not module.locked and state ~= "changed" and state ~= "new" then
            for _, entry in ipairs(Model.Pages(module)) do
                -- Only one the Tools tab lists, where its result opens it: not a locked part's.
                if Model.Tool(Model.ToolKey(name, entry.part)) and lower(entry.title):find(find, 1, true)
                    and inState(state, module, entry.part) then
                    add({ kind = "page", name = name, partKey = entry.part, title = entry.title,
                        path = Model.Path(module, entry.part) })
                end
            end
        end
        for _, option in ipairs(not module.locked and shownOptions(module) or {}) do
            -- A frame's own of an option only among what's changed: the option itself is the hit.
            if (not option.frame or state == "changed") and has(Model.OptionText(option)) then
                if option.toggle then
                    if inState(state, module, option.key) then
                        add({ kind = "part", name = name, partKey = option.key, title = option.name,
                            path = Model.Path(module) })
                    end
                elseif withOptions and inState(state, module, option.part, option) then
                    add({ kind = "option", name = name, partKey = option.part, key = option.key,
                        title = option.follows and format(L.SETTINGS_FRAME_OPTION, option.name,
                            Model.FrameName(module, option.frame)) or option.name,
                        path = Model.Path(module, option.part) })
                end
            end
        end
    end
    if not find then
        return results
    end
    sort(results, function(a, b)
        if a.rank ~= b.rank then
            return a.rank < b.rank
        elseif a.kind ~= b.kind then
            return KIND_ORDER[a.kind] < KIND_ORDER[b.kind]
        end
        return a.order < b.order
    end)
    return results
end

---A search's results laid out by group and module, for a list that shows where each is by what
---it's under. `items`, in the order to draw them: `{ kind = "group", key, name, count }`, then
---for each of its modules `{ kind = "module", name, title, count, matched }` (`count` its parts
---and options found, `matched` whether the module itself was) and those results themselves. Groups
---in the page's order; a group's modules best match first, then in the page's order; a module's
---results as they came. `groups` is every group with a result, `{ key, name, count }`, whatever
---`group` narrows the items to.
---@param results table[] from Model.Search
---@param group? string only this group's items
---@return table[] items
---@return table[] groups
function Model.SearchLayout(results, group)
    local page, byGroup = {}, {}
    for i, name in ipairs(Model.All()) do
        page[name] = i
    end
    for _, result in ipairs(results) do
        local module = ns.modules[result.name]
        local key = Kit.GroupOf(module)
        local found = byGroup[key]
        if not found then
            found = { count = 0, modules = {}, byName = {} }
            byGroup[key] = found
        end
        found.count = found.count + 1
        local entry = found.byName[result.name]
        if not entry then
            entry = { name = result.name, title = module.title or result.name, count = 0, matched = false,
                rank = result.rank or 5, rows = {} }
            found.byName[result.name] = entry
            found.modules[#found.modules + 1] = entry
        end
        if result.rank and result.rank < entry.rank then
            entry.rank = result.rank
        end
        if result.kind == "module" then
            entry.matched = true
        else
            entry.count = entry.count + 1
            entry.rows[#entry.rows + 1] = result
        end
    end
    local items, groups = {}, {}
    for _, each in ipairs(Kit.GROUPS) do
        local key = each[1]
        local found = byGroup[key]
        if found then
            groups[#groups + 1] = { key = key, name = Kit.GROUP_NAMES[key], count = found.count }
            if not group or group == key then
                sort(found.modules, function(a, b)
                    if a.rank ~= b.rank then
                        return a.rank < b.rank
                    end
                    return (page[a.name] or 0) < (page[b.name] or 0)
                end)
                items[#items + 1] = { kind = "group", key = key, name = Kit.GROUP_NAMES[key], count = found.count }
                for _, entry in ipairs(found.modules) do
                    items[#items + 1] = { kind = "module", name = entry.name, title = entry.title,
                        count = entry.count, matched = entry.matched }
                    for _, result in ipairs(entry.rows) do
                        items[#items + 1] = result
                    end
                end
            end
        end
    end
    return items, groups
end

-- A place by name -----------------------------------------------------------------------------------

---Where a module's name, and an option's key in it, lead today: a name from any release, through
---the moves since (Store.MovedModule, Store.MovedOption). `key` may be a part's.
---@param name string
---@param key? string
---@return string? module nil when it leads nowhere on the page
---@return string? partKey the part to scroll to
---@return string? optionKey the option to scroll to
function Model.Resolve(name, key)
    local partKey
    local newModule, newKey
    if key and not (ns.modules[name] and optionOf(ns.modules[name], key)) then
        newModule, newKey = ns.Store.MovedOption(name, key)
    end
    if newModule then
        name, key = newModule, newKey
    elseif not ns.modules[name] then
        local to = ns.Store.MovedModule(name)
        if not to then
            return nil
        end
        name, partKey = to.module, to.part
        if key then
            key = to.options and to.options[key] or key
        elseif to.option then
            key = to.option
        end
    end
    local module = ns.modules[name]
    if not (module and Model.Listed(module)) then
        return nil
    end
    local option = key and optionOf(module, key)
    if option and option.debug then
        option = nil
    end
    if option and option.toggle then
        return name, option.key, nil
    elseif option then
        return name, option.part, option.key
    end
    return name, partKey, nil
end
