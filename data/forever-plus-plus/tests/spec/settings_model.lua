-- The Settings page's model (Settings/Model.lua): each group's modules in order, a module's parts
-- and how many are on, its rows (a band per part, headers, options, conflicts, buttons, a part's
-- tool page), what differs from the profile's base, the NEW marks, the search, and where a name
-- from an older release leads. The page draws what this says, so a mistake here is a row in the
-- wrong band, a count that's off, or a Go To button that opens nothing.
local T = ...
local eq, same = T.eq, T.same

local c = T.Core()
local core = c.ns
wipe = function(list) -- the client's, which Model.lua keeps as it loads
    for key in pairs(list) do
        list[key] = nil
    end
    return list
end
T.load("Lib/OtherAddons", core)
T.load("Lib/SettingsKit", core)
T.load("Settings/Model", core)
local Model, Kit = core.SettingsModel, core.SettingsKit
local function nothing() end

-- A module with options of its own and three parts.
local bags = core.NewModule("Bags", "Bags.", { enabled = true, sort = "name", size = 10, sizeOn = false,
    deep = false, trace = false })
bags.title, bags.group = "Bags", "items"
bags.options = {
    { key = "sort", name = "Sort", description = "How to sort.",
        choices = { { "name", "Name" }, { "kind", "Kind" } } },
    { key = "sizeOn", name = "Size", slider = "size" },
    { key = "size", name = "Size", min = 1, max = 20, step = 1 },
    { key = "deep", name = "Deep", requires = "sizeOn", section = "More", conflicts = {
        { key = "sort", when = function(db) return db.deep and db.sort == "kind" end, text = "Clash." },
        { module = "Zed", key = "loud", when = function(db, other) return db.deep and other.loud end,
            text = "Zed is loud." },
    } },
    { key = "trace", name = "Trace", debug = true },
}
bags.actions = {
    { name = "Sort Now", button = "Go", fn = nothing, section = "More" },
    { name = "Reset", button = "Go", fn = nothing },
}
local counter = bags:NewPart({ key = "counter", name = "Slot Counter", description = "Counts slots.",
    section = "Slot Counter" }, { counterColor = "white", counterBig = false })
counter:AddOptions({
    { key = "counterColor", name = "Color", choices = { { "white", "White" }, { "gold", "Gold" } },
        section = "Look" },
    { key = "counterBig", name = "Big", added = "0.9.0" },
})
counter.actions = { { name = "Count Now", button = "Go", fn = nothing } }
counter.pageTitle = "Counts"
function counter:BuildPage() end
bags:NewPart({ key = "junk", name = "Delete Junk", description = "Deletes junk.", section = "Delete Junk" },
    { junk = false })
bags:NewPart({ key = "open", name = "Open" })

-- Two that no order names, a tool, one with a category from before 2.0.0, and one with nothing.
local zed = core.NewModule("Zed", "Zed.", { enabled = false, loud = true })
zed.title, zed.group, zed.added = "Zed", "items", "0.8.0"
zed.options = { { key = "loud", name = "Loud" } }
zed.notice = { text = "Needs a thing.", description = "A long story." }
local alpha = core.NewModule("Alpha", "Alpha.", { enabled = true })
alpha.title, alpha.group = "alpha", "items"
local tool = core.NewModule("Tool", "Tool.", {})
tool.alwaysOn = true
local old = core.NewModule("Old", "Old.", { enabled = true })
old.title, old.category = "Old", "professions"
function old:BuildPage() end
-- Two of the Tools group's own modules, off: one with a page, one without.
local dev = core.NewModule("Dev", "Dev.", { enabled = false })
dev.title, dev.group, dev.pageTitle = "Dev", "tools", "Dev Page"
function dev:BuildPage() end
local peek = core.NewModule("Peek", "Peek.", { enabled = false })
peek.title, peek.group = "Peek", "tools"
-- One in another group, for the search's ranking.
local look = core.NewModule("Look", "Draws text with an outline.", { enabled = true, outline = false,
    textOutline = false, glow = false })
look.title, look.group = "Look", "interface"
look.options = {
    { key = "glow", name = "Glow", description = "Adds an outline glow." },
    { key = "textOutline", name = "Text Outline" },
    { key = "outline", name = "Outline" },
}

core.changelog = { { version = "0.9.0" }, { version = "0.8.0", date = "2026-01-01" },
    { version = "0.7.0", date = "2025-12-01" } }
c.Login()

-- Groups.
same(Model.Modules("items"), { "Bags", "Alpha", "Zed" },
    "groups: the order's modules first, then the rest by title, and no tool")
same(Model.Modules("character"), { "Old" }, "groups: a category that's gone leads to its group")
same(Model.All(), { "Look", "Bags", "Alpha", "Zed", "Old", "Dev", "Peek" }, "groups: every module, in the tabs' order")
same({ Model.GroupCount("items") }, { 2, 3 }, "groups: modules on, of modules")
eq(Kit.GROUPS[3][2] .. ": " .. Kit.GROUPS[3][3], "Items: Bags, loot, vendors, the auction house, and mail",
    "groups: a title and a blurb each")

-- Parts.
local keys = {}
for i, part in ipairs(Model.Parts(bags)) do
    keys[i] = part.key
end
eq(table.concat(keys, " "), "junk open counter", "parts: those with nothing under them first, then the bands")
same({ Model.PartCount(bags) }, { 2, 3 }, "parts: on, of parts")
eq(Model.PartCount(zed), nil, "parts: none for a module without parts")
local pages = Model.Pages(bags)
eq(#pages .. pages[1].title .. pages[1].part, "1Countscounter", "pages: a part's tool page, by its title")
eq(Model.Pages(old)[1].title .. tostring(Model.Pages(old)[1].part), "Oldnil", "pages: a module's own")
eq(Model.PageOpen(bags, "counter"), true, "pages: open while the part is on")
core.SetOption("Bags", "counter", false)
eq(Model.PageOpen(bags, "counter"), false, "pages: not while it's off")
core.ResetOption("Bags", "counter")

-- The Tools tab: the other groups' tool pages in the page's order, a module's own before its
-- parts', then the group's own modules, on or off.
local function tools()
    local list = {}
    for i, tool in ipairs(Model.Tools()) do
        list[i] = tool.key .. "=" .. tool.title .. (tool.ownerTitle and " (" .. tool.ownerTitle .. ")" or "")
    end
    return list
end
same(tools(), { "Bags/counter=Counts (Slot Counter)", "Old=Old", "Dev=Dev", "Peek=Peek" },
    "tools: each page by its title in the page's order, the owner's name where it isn't the title, then its modules")
eq(Model.ToolKey("Bags", "counter") .. " " .. Model.ToolKey("Old"), "Bags/counter Old", "tools: a page's key")
eq(Model.Tool("Bags/counter").owner, counter, "tools: a page by its key, drawn by its part")
eq(Model.Tool("Bags/junk"), nil, "tools: nothing for a part with no page")
eq(Model.ToolToOpen().key, "Bags/counter", "tools: the tab opens on the first page that can open")
eq(Model.ToolToOpen("Old").key, "Old", "tools: or on the one picked last")
eq(Model.ToolToOpen("Gone").key, "Bags/counter", "tools: not on one that's gone")
eq(Model.ToolNeeds(Model.Tool("Old")), nil, "tools: a page that can open needs nothing")
do
    -- Off, a page stays listed and says what to turn on; Turn On turns that on, and only that.
    core.SetOption("Bags", "counter", false)
    eq(#Model.Tools(), 4, "tools: a page whose part is off stays listed")
    eq(Model.ToolToOpen().key, "Old", "tools: the first page that can open, past one that can't")
    local tool = Model.Tool("Bags/counter")
    local text = Model.ToolNeeds(tool)
    eq(text, "To open this page, turn on Bags > Slot Counter.", "tools: a part that's off is named with its module")
    Model.TurnOnTool(tool)
    eq(Model.PageOpen(bags, "counter"), true, "tools: Turn On turns the part on")
    core.ResetOption("Bags", "counter")
    core.SetEnabled("Bags", false)
    eq((Model.ToolNeeds(tool)), "To open this page, turn on Bags > Slot Counter.", "tools: the requested feature even when its module is off")
    core.SetOption("Bags", "counter", false)
    eq((Model.ToolNeeds(tool)), "To open this page, turn on Bags > Slot Counter.", "tools: both off, both named")
    Model.TurnOnTool(tool)
    eq(bags.db.enabled and Model.PageOpen(bags, "counter"), true, "tools: Turn On turns the module and its part on")
    eq(bags.db.junk, false, "tools: and nothing else")
    core.ResetOption("Bags", "counter")
    core.SetEnabled("Bags", true)
    bags.db.enabled = nil
    -- A page of a locked module or part isn't listed, nor one of a module this client doesn't get.
    old.locked = true
    same(tools(), { "Bags/counter=Counts (Slot Counter)", "Dev=Dev", "Peek=Peek" }, "tools: no page of a locked module")
    old.locked = nil
    counter.locked = true
    same(tools(), { "Old=Old", "Dev=Dev", "Peek=Peek" }, "tools: no page of a locked part")
    counter.locked = nil
    old.unavailable = true
    same(tools(), { "Bags/counter=Counts (Slot Counter)", "Dev=Dev", "Peek=Peek" },
        "tools: no page of a module this client doesn't get")
    old.unavailable = nil
    dev.locked, peek.unavailable = true, true
    same(tools(), { "Bags/counter=Counts (Slot Counter)", "Old=Old", "Dev=Dev" },
        "tools: a module of its own is listed while it's locked, as in any group, but not one this client doesn't get")
    eq(Model.ToolOpens(Model.Tool("Dev")), false, "tools: with no page to open while it's locked")
    dev.locked, peek.unavailable = nil, nil
end
do
    -- One of the group's own modules is always listed, on or off, and its page opens while it's on:
    -- till then its options show, so nothing says what to turn on.
    local devTool, peekTool = Model.Tool("Dev"), Model.Tool("Peek")
    eq(devTool.own and peekTool.own, true, "tools: the group's own modules are marked so")
    eq(Model.Tool("Old").own or Model.Tool("Bags/counter").own, nil, "tools: and another group's page isn't")
    eq(Model.ToolOpens(devTool), false, "tools: no page while its module is off")
    eq(Model.ToolNeeds(devTool), nil, "tools: whose options show in its place")
    eq(Model.ToolToOpen("Dev").key, "Dev", "tools: and which the tab still opens on when it's picked")
    Model.SetToolOn(devTool, true)
    eq(dev.db.enabled and Model.ToolOn(devTool) and Model.ToolOpens(devTool), true,
        "tools: turned on where it's listed, its page opens")
    Model.SetToolOn(peekTool, true)
    eq(Model.ToolOn(peekTool), true, "tools: one with no page is turned on the same way")
    eq(Model.ToolOpens(peekTool), false, "tools: and has only its options")
    core.SetOption("Bags", "counter", false)
    core.SetEnabled("Old", false)
    eq(Model.ToolToOpen().key, "Dev", "tools: the tab opens on the first with a page to open")
    core.SetEnabled("Dev", false)
    eq(Model.ToolToOpen().key, "Bags/counter", "tools: not on one with none, but on the first")
    core.ResetOption("Bags", "counter")
    old.db.enabled, dev.db.enabled, peek.db.enabled = nil, nil, nil
    -- The search finds a page while it's off too, since its result opens where it's turned on.
    local function pagesFound(text)
        local found = {}
        for _, result in ipairs(Model.Search(text)) do
            if result.kind == "page" then
                found[#found + 1] = result.title
            end
        end
        return found
    end
    same(pagesFound("dev page"), { "Dev Page" }, "tools: the search finds a tool's page while it's off")
    same(pagesFound("peek"), {}, "tools: and none for a module with no page")

    -- The checkbox: ticked while the page can open; ticking turns on what it needs, unticking
    -- turns off only the page's own owner.
    local counterTool, oldTool = Model.Tool("Bags/counter"), Model.Tool("Old")
    eq(Model.ToolOn(counterTool) and Model.ToolOn(oldTool), true, "tools: ticked while each page can open")
    Model.SetToolOn(counterTool, false)
    eq(bags.db.enabled and not bags.db.counter, true, "tools: unticking a part's page turns off the part, not its module")
    eq(Model.ToolOn(counterTool), false, "tools: and unticks it")
    core.SetEnabled("Bags", false)
    Model.SetToolOn(counterTool, true)
    eq(bags.db.enabled and bags.db.counter, true, "tools: ticking it turns on the module and the part")
    eq(bags.db.junk, false, "tools: and nothing else")
    Model.SetToolOn(oldTool, false)
    eq(old.db.enabled, false, "tools: unticking a module's own page turns off the module")
    Model.SetToolOn(oldTool, true)
    eq(old.db.enabled, true, "tools: and ticking turns it on")
    core.ResetOption("Bags", "counter")
    core.SetEnabled("Bags", true)
    core.ResetOption("Bags", "open")
    bags.db.enabled, old.db.enabled = nil, nil
end

-- Rows.
local function kinds(module)
    local list = {}
    for i, row in ipairs(Model.Rows(module)) do
        local text = row.kind
        if row.kind == "option" then
            text = row.option.key .. (row.pair and "+" .. row.pair.key or "") .. (row.depth > 0 and ">" or "")
        elseif row.kind == "header" then
            text = (row.small and "h:" or "H:") .. row.text
        elseif row.kind == "band" then
            text = "BAND:" .. row.part.key .. row.count
        elseif row.kind == "action" then
            text = "do:" .. row.action.name
        elseif row.kind == "conflict" then
            text = "clash:" .. row.other.key .. (row.beside and "~" or "") .. (row.otherModule or "")
        elseif row.kind == "text" then
            text = "text:" .. row.text
        elseif row.kind == "page" then
            text = "page:" .. row.page.title
        elseif row.kind == "switch" then
            text = "switch:" .. row.part.key
        elseif row.kind == "look" then
            text = "look:" .. row.look .. #row.options
        end
        text = text .. (row.fold and "^" or "")
        list[i] = text .. (row.partKey and "@" .. row.partKey or "")
    end
    return list
end
same(kinds(bags), {
    "H:Options", "sort", "sizeOn+size",
    "H:More", "do:Sort Now", "deep>", "clash:sort~", "clash:loudZed",
    "H:" .. core.L.SETTINGS_EXTRAS, "switch:junk@junk", "switch:open@open",
    "BAND:counter2@counter", "page:Counts@counter", "h:Look@counter", "counterColor@counter",
    "counterBig@counter", "do:Count Now@counter",
    "do:Reset",
}, "rows: the module's own options under their headers, a switch per plain part, a band per other part, then its other buttons")
same(kinds(zed), { "H:Options", "loud" }, "rows: a module with no parts")
same(kinds(alpha), { "text:" .. core.L.SETTINGS_NO_OPTIONS }, "rows: one with nothing says so")
same(kinds(old), {}, "rows: one with only a tool page has none")
zed.locked = true
same(kinds(zed), {}, "rows: a locked module has none")
zed.locked = nil

-- A conflict shows while both modules are on and its `when` holds.
local clash
for _, row in ipairs(Model.Rows(bags)) do
    if row.kind == "conflict" and row.otherModule then
        clash = row
    end
end
core.SetOption("Bags", "deep", true)
eq(Model.ConflictShown(bags, clash), false, "conflict: not while the other module is off")
core.SetEnabled("Zed", true)
eq(Model.ConflictShown(bags, clash), true, "conflict: while both are on and it holds")
core.SetEnabled("Zed", false)
core.ResetOption("Bags", "deep")

-- Changed.
eq(Model.Changed(bags), false, "changed: nothing at first")
core.SetOption("Bags", "sort", "kind")
core.SetOption("Bags", "junk", true)
eq(Model.Changed(bags), true, "changed: an option that isn't the base")
local changed = {}
for i, option in ipairs(Model.ChangedOptions(bags)) do
    changed[i] = option.key
end
same(changed, { "sort", "junk" }, "changed: which ones, a part's checkbox too")
eq(Model.Changed(alpha), false, "changed: a module left alone")
core.SetEnabled("Alpha", false)
eq(Model.Changed(alpha), true, "changed: one turned off")
Model.ResetModule("Bags")
eq(Model.Changed(bags), false, "changed: a module reset has nothing changed")
eq(bags.db.sort .. tostring(bags.db.junk), "namefalse", "changed: and reads its base again")
core.SetEnabled("Alpha", true)
alpha.db.enabled = nil
core.SetOption("Bags", "sort", "kind")
core.SetOption("Bags", "junk", true)

-- NEW marks. 0.9.0 isn't released, so what it adds is seen by what it is; 0.8.0 is, and is seen
-- by the version.
core.db.seenVersion = "0.7.0"
Model.MarkNew()
eq(Model.IsNew("Zed") and Model.ModuleNew("Zed"), true, "new: a module added since the version last seen")
eq(Model.IsNew("Bags"), true, "new: a module with a new option")
eq(Model.ModuleNew("Bags"), false, "new: which isn't new itself")
eq(Model.IsNew(Model.Option(bags, "counterBig")), true, "new: the option")
eq(Model.PartNew(bags, "counter") and not Model.PartNew(bags, "junk"), true, "new: and its part")
eq(Model.FirstNew(), "Bags", "new: the first in the page's order")
eq(Model.GroupNew("items") and not Model.GroupNew("character"), true,
    "new: a group's tab is marked while a module in it is")
eq(Model.See("Zed"), true, "new: seeing a module")
eq(Model.IsNew("Zed"), false, "new: takes its marks away")
eq(Model.See("Bags") and Model.IsNew("Bags"), false, "new: what isn't released yet goes once seen too")
eq(core.db.seenUnreleased.Bags, "counterBig@0.9.0", "new: saved as what of it is unreleased")
local colorOption = Model.Option(bags, "counterColor")
colorOption.changed = "0.9.0"
Model.MarkNew()
eq(tostring(Model.IsNew(colorOption)) .. tostring(Model.IsNew(Model.Option(bags, "counterBig"))), "truetrue",
    "new: a later build's change marks the module again, all it has unreleased")
eq(Model.IsNew(colorOption) and core.db.seenUnreleased.Bags, nil, "new: and forgets what was seen of it")
colorOption.changed = nil
Model.MarkNew()
eq(Model.See("Alpha"), false, "new: nothing to see in one with no marks")
Model.ResetSeen()
eq(tostring(Model.IsNew("Zed")) .. tostring(next(core.db.seenModules)), "falsenil",
    "new: reset goes back to the release before, which had it, and forgets what was seen since")
eq(Model.GroupNew("items"), true, "new: a group's tab keeps its mark while one module in it is marked")
eq(Model.LastRelease(), "0.8.0", "new: the last release is the newest with a date")

-- Search.
local function found(text, state)
    local list = {}
    for i, result in ipairs(Model.Search(text, state)) do
        list[i] = result.kind .. ":" .. result.name .. (result.partKey and "/" .. result.partKey or "")
            .. (result.key and "." .. result.key or "")
    end
    return list
end
same(found(""), {}, "search: nothing for nothing")
same(found("JUNK"), { "part:Bags/junk" }, "search: a part, by name or description, whatever the case")
same(found("how to sort"), { "option:Bags.sort" }, "search: an option by its description")
same(found("long story"), { "module:Zed" }, "search: a module by its notice")

-- Limits: a module's own notices with no condition and nothing to press, for the head's icon.
do
    local always = { text = "Waits for combat." }
    local list = { always, { text = "Off.", shown = nothing }, { text = "Turn on.", button = "Go", fn = nothing },
        { text = "Elsewhere.", goTo = { module = "Bags", key = "sort" } }, { text = "A part's.", part = "junk" } }
    list[#list + 1] = { text = "An option's.", option = "sort" }
    local fake = { notice = list }
    same(Model.Limits(fake), { always }, "limits: only the always-there notice with nothing to press")
    -- A notice about one option shows while that option is on, or by its own `shown`.
    local about = { option = "sort" }
    eq(Model.OptionNoticeShown({ db = { sort = "name" } }, about), true, "option notice: a dropdown that isn't off")
    eq(Model.OptionNoticeShown({ db = { sort = "off" } }, about), false, "option notice: a dropdown at off")
    eq(Model.OptionNoticeShown({ db = { sort = false } }, about), false, "option notice: a checkbox unticked")
    eq(Model.OptionNoticeShown({ db = { sort = false } }, { option = "sort", shown = function() return 1 end }),
        true, "option notice: its own shown decides")
    fake.locked = true
    same(Model.Limits(fake), {}, "limits: none for a locked module, whose notice says why")
end

-- Examples: what a module or part would say in chat, as its options are now.
do
    same(Model.Example(bags), {}, "example: none for a module without one")
    function bags:example()
        return self.db.deep and "Sorted deep." or nil
    end
    bags.db.deep = true
    same(Model.Example(bags), { "Sorted deep." }, "example: one line, as a list")
    bags.db.deep = nil
    same(Model.Example(bags), {}, "example: none while it would say nothing as set")
    function counter:example()
        return { "Counted 12 slots.", 3, "4 free." }
    end
    same(Model.Example(bags, "counter"), { "Counted 12 slots.", "4 free." }, "example: a part's, only its strings")
    same(Model.Example(bags, "junk"), {}, "example: none for a part without one")
    same(Model.Example(bags, "gone"), {}, "example: none for a part that isn't there")
    counter.chatKey = "counterBig"
    same(Model.Example(bags, "counter"), {}, "example: none while its own Chat Messages checkbox is off")
    counter.chatKey = nil
    bags.db.chat = "off"
    same(Model.Example(bags), {}, "example: none while its module's Chat Messages is Off")
    bags.db.chat = "game"
    eq(select(2, Model.Example(bags, "counter")), "game", "example: in the style its Chat Messages picks")
    bags.db.chat = nil
    bags.locked = true
    same(Model.Example(bags), {}, "example: none for a locked module")
    bags.locked = nil
    bags.example, counter.example = nil, nil
end
same(found("big"), { "option:Bags/counter.counterBig" }, "search: a part's option, with its part")
same(found("trace"), {}, "search: not a Debug page option")
eq(Model.Search("big")[1].path, "Items > Bags > Slot Counter", "search: a path of group, module, and part")
same(found("a", "off"), { "page:Dev", "module:Zed" }, "search: only what is off, a tool's page too")
same(found(nil, "changed"), { "module:Bags", "option:Bags.sort", "part:Bags/junk" },
    "search: everything changed, with no text")
same(found(nil, "new"), { "module:Bags", "part:Bags/counter", "option:Bags/counter.counterBig" },
    "search: everything new, a part with something new in it too")
same(found("zed", "on"), {}, "search: a state narrows what the text finds")
-- Tool pages, by their title alone: a part's with its part, a module's own with none.
same(found("counts"), { "page:Bags/counter", "part:Bags/counter" },
    "search: a part's tool page by its title, before the part its description names")
eq(Model.Search("counts")[1].path, "Items > Bags > Slot Counter", "search: a page's path names its part")
same(found("counts", "on"), { "page:Bags/counter", "part:Bags/counter" }, "search: a page whose part is on, for On")
same(found("counts", "off"), {}, "search: not for Off while its part is on")
same(found("counts", "changed"), {}, "search: a page has nothing to change")
do
    local list = found("old")
    eq(list[1] .. " " .. list[2], "module:Old page:Old", "search: a module's own page after its module")
    old.locked = true
    same(found("old"), { "module:Old" }, "search: no page of a locked module")
    old.locked = nil
end
for _, result in ipairs(Model.Search(nil, "on")) do
    eq(result.kind ~= "page", true, "search: a state with no text lists no pages")
end

-- Ranking: how well a name answers the text, then a module before a part before an option, then
-- the page's order, every group in one list.
eq(Model.NameRank("outline", "outline"), 1, "rank: the whole name")
eq(Model.NameRank("outline color", "outline"), 2, "rank: its start")
eq(Model.NameRank("text outline", "outline"), 3, "rank: a word's start")
eq(Model.NameRank("(outline)", "outline"), 3, "rank: a word's start after punctuation")
eq(Model.NameRank("nooutline", "outline"), 4, "rank: anywhere in it")
eq(Model.NameRank("bold", "outline"), nil, "rank: not in it")
do
    same(found("OUTLINE"), { "option:Look.outline", "option:Look.textOutline", "module:Look", "option:Look.glow" },
        "search: the whole name first, a word's start, then a hit in a description, module first")
    same(found("s"), { "part:Bags/counter", "option:Bags.sort", "option:Bags.sizeOn", "option:Bags.size",
        "module:Bags", "page:Bags/counter", "module:Look", "module:Zed", "part:Bags/junk", "option:Look.glow" },
        "search: every group in one list, ranked, a tool page by its title")
    eq(Model.Search("outline")[1].path, "Interface > Look", "search: a result says where it is")
    -- The same results laid out by where they are: a heading per group, a bar per module, and
    -- under it its parts and options found.
    local function laid(group)
        local items, groups = Model.SearchLayout(Model.Search("s"), group)
        local list, counts, total = {}, {}, 0
        for i, item in ipairs(items) do
            if item.kind == "group" then
                list[i] = "group:" .. item.key
            elseif item.kind == "module" then
                list[i] = string.format("module:%s %d%s", item.name, item.count, item.matched and " matched" or "")
            else
                list[i] = item.kind .. ":" .. item.name .. "." .. (item.key or item.partKey)
            end
        end
        for i, each in ipairs(groups) do
            counts[i] = each.key .. " " .. each.count
            total = total + each.count
        end
        return list, counts, total
    end
    local list, counts, total = laid()
    eq(total, #Model.Search("s"), "search layout: the groups' counts add up to every result")
    eq(list[1]:match("^group:") ~= nil, true, "search layout: a group's heading first")
    eq(list[2]:match("^module:") ~= nil, true, "search layout: then a module's bar")
    local seen, at = {}, {}
    for i, line in ipairs(list) do
        seen[line], at[line] = true, i
    end
    eq(seen["module:Bags 6 matched"], true, "search layout: a module found by itself, with how many of its rows were")
    eq(seen["module:Look 1 matched"], true, "search layout: each module once")
    eq(seen["page:Bags.counter"], true, "search layout: a tool page under its module, by its part")
    eq(at["part:Bags.counter"] == at["module:Bags 6 matched"] + 1, true,
        "search layout: a module's rows under its bar, best first")
    eq(at["option:Look.glow"] == at["module:Look 1 matched"] + 1, true, "search layout: an option under its own module")
    local narrowed, all = laid("items")
    same(all, counts, "search layout: every group with a result is counted, narrowed or not")
    eq(narrowed[1], "group:items", "search layout: narrowed to a group, its heading")
    for i, line in ipairs(narrowed) do
        eq(i == 1 or line:match("^group:") == nil, true, "search layout: narrowed, no other group's heading")
        eq(line:match("Look") == nil, true, "search layout: narrowed, no other group's modules")
    end
    same((Model.SearchLayout({})), {}, "search layout: nothing for nothing")
end

-- Another addon doing the same job (Data/Overlaps.lua, through Lib/OtherAddons.lua): a gray row per
-- wording for a loaded addon, under the part's band for a part's, shown while ours is on and the
-- other addon's feature is too. Made at the first look, after login, so on a Core of its own.
do
    local c2 = T.Core()
    local ns2 = c2.ns
    T.load("Locales/enUS/System", ns2)
    T.load("Lib/OtherAddons", ns2)
    T.load("Lib/SettingsKit", ns2)
    T.load("Settings/Model", ns2)
    local Model2 = ns2.SettingsModel
    local loadedAddons = { Busy = true, Twin = true, Other = true, Hushed = true }
    C_AddOns = { IsAddOnLoaded = function(name) return loadedAddons[name] == true end }
    local busy = { on = true }
    ns2.Data = { overlaps = {
        { addon = "Busy", title = "Busy", module = "Lap", part = "dup", on = function() return busy.on end },
        { addon = "Gone", title = "Gone", module = "Lap", part = "dup" },
        { addon = "Hushed", title = "Hushed", module = "Lap", part = "dup", quiet = true },
        { addon = "Twin", title = "Twin", module = "Lap", text = "Another map addon is loaded." },
        { addon = "Other", title = "Other", module = "Lap", text = "Another map addon is loaded." },
    } }
    local lap = ns2.NewModule("Lap", "Laps.", { enabled = true })
    lap.title, lap.group = "Lap", "items"
    lap.notice = { text = "Its own.", shown = function() return true end }
    lap:NewPart({ key = "dup", name = "Dup", description = "Does it twice." }, { dup = true })
    lap:NewPart({ key = "solo", name = "Solo", description = "Does it once." }, { solo = true })
    c2.Login()
    local notices = Model2.Notices(lap)
    local texts = {}
    for i, notice in ipairs(notices) do
        texts[i] = notice.text .. "@" .. tostring(notice.part)
    end
    same(texts, { "Its own.@nil", "Another map addon is loaded.@nil", "Busy does this too, so turn one of them off.@dup" },
        "overlaps: after the module's own, a row per wording, none for an addon not loaded or a quiet one")
    eq(notices[3].description, ns2.L.OVERLAP_NOTICE_DESC, "overlaps: the shared tooltip")
    eq(Model2.Notices(lap)[3], notices[3], "overlaps: the same rows each time")
    eq(#Model2.Limits(lap), 0, "overlaps: never a limit behind the info icon")
    eq(notices[3].shown(), true, "overlaps: shown while the part and the other addon's feature are on")
    busy.on = false
    eq(notices[3].shown(), false, "overlaps: not while the other addon has it off")
    busy.on = true
    ns2.SetOption("Lap", "dup", false)
    eq(notices[3].shown(), false, "overlaps: not while our part is off")
    ns2.SetOption("Lap", "dup", true)
    eq(notices[2].shown(), true, "overlaps: a module's, while either addon of its wording is on")
    loadedAddons.Twin = false
    eq(notices[2].shown(), true, "overlaps: the other one is enough")
    ns2.SetEnabled("Lap", false)
    eq(notices[2].shown(), false, "overlaps: not while our module is off")
    eq(notices[3].shown(), false, "overlaps: nor its parts'")
    C_AddOns = nil
end

-- A place by name, from any release.
core.Store.ModuleMoved("OldCounter", { module = "Bags", part = "counter", options = { big = "counterBig" } })
core.Store.ModuleMoved("OldSort", { module = "Bags", option = "sort", value = "kind" })
core.Store.ModuleMoved("OldBags", { module = "Bags" })
core.Store.OptionMoved("Zed", "quiet", "Bags", "deep")
same({ Model.Resolve("Bags") }, { "Bags" }, "resolve: a module")
same({ Model.Resolve("Bags", "junk") }, { "Bags", "junk" }, "resolve: a part")
same({ Model.Resolve("Bags", "counterColor") }, { "Bags", "counter", "counterColor" },
    "resolve: an option, with the part it's under")
same({ Model.Resolve("OldCounter") }, { "Bags", "counter" }, "resolve: a module that became a part")
same({ Model.Resolve("OldCounter", "big") }, { "Bags", "counter", "counterBig" }, "resolve: and its option")
same({ Model.Resolve("OldSort") }, { "Bags", nil, "sort" }, "resolve: a module that became an option")
same({ Model.Resolve("OldBags") }, { "Bags" }, "resolve: a module renamed")
same({ Model.Resolve("Zed", "quiet") }, { "Bags", nil, "deep" }, "resolve: an option that moved out")
same({ Model.Resolve("Tool") }, {}, "resolve: nowhere for a tool that isn't on the page")
same({ Model.Resolve("Nope") }, {}, "resolve: nor for a name that never was")

-- Key bindings: a row first in its section or band, the search, and the state that lists them all.
do
    local c3 = T.Core()
    local ns3 = c3.ns
    T.load("Lib/OtherAddons", ns3)
    T.load("Lib/SettingsKit", ns3)
    T.load("Settings/Model", ns3)
    local Model3 = ns3.SettingsModel
    local ready = false
    local marks = ns3.NewModule("Marks", "Marks.", { enabled = false, big = false, late = false })
    marks.title, marks.group = "Marks", "items"
    marks.options = {
        { key = "big", name = "Big" }, { key = "late", name = "Late", section = "Later" },
    }
    marks.keys = {
        { binding = "RING", name = "Ring" },
        { binding = "LATER", name = "Switch Late", section = "Later", always = true },
    }
    local pets = marks:NewPart({ key = "pets", name = "Pets", description = "Pets." }, { pets = true })
    pets.keys = { { binding = "PET", name = "Call Pet", available = function() return ready end } }
    local gone = marks:NewPart({ key = "gone", name = "Gone", description = "Gone." }, { gone = true })
    gone.keys = { { binding = "GONE", name = "Gone Key" } }
    function gone:IsAvailable() return false end
    ns3.NewModule("Plain", "Plain.", { enabled = true }).group = "items"
    c3.Login()

    local shape = {}
    for i, row in ipairs(Model3.Rows(marks)) do
        shape[i] = row.kind .. ":" .. (row.entry and row.entry.binding or row.option and row.option.key
            or row.part and row.part.key or row.text)
    end
    same(shape, { "header:" .. ns3.L.SETTINGS_OPTIONS, "key:RING", "option:big", "header:Later", "key:LATER",
        "option:late", "band:pets", "text:Pets.", "key:PET" }, "keys: first under their header, and in their band")

    local function names(results)
        local out = {}
        for i, result in ipairs(results) do
            out[i] = result.kind .. ":" .. result.key
        end
        return out
    end
    -- The Key Bindings page's list, as "binding:state:what it belongs to".
    local function listed()
        local out = {}
        for i, key in ipairs(Model3.Keys()) do
            out[i] = key.entry.binding .. ":" .. Model3.KeyState(key.module, key.entry) .. ":" .. key.owner
        end
        return out
    end
    same(listed(), { "LATER:on:Marks", "RING:off:Marks", "PET:needs:Pets" },
        "keys: what works first, then the rest, but an unavailable part's")
    same(names(Model3.Search("call pet")), { "key:PET" }, "keys: a search finds one by name")
    eq(#Model3.Search("call pet", "new"), 0, "keys: never as new or changed")

    local ring, later, pet = marks.keys[1], marks.keys[2], marks.keys[3]
    eq(Model3.KeyOn(marks, ring), false, "keys: greyed with the module")
    eq(Model3.KeyOn(marks, later), true, "keys: not one that works with it off")
    ns3.SetEnabled("Marks", true)
    eq(Model3.KeyOn(marks, ring), true, "keys: live with it on")
    eq(Model3.KeyOn(marks, pet), false, "keys: greyed while what it needs isn't there")
    ready = true
    eq(Model3.KeyOn(marks, pet), true, "keys: live once it is")
    ns3.SetOption("Marks", "pets", false)
    eq(Model3.KeyOn(marks, pet), false, "keys: greyed with the part")
    same(listed(), { "RING:on:Marks", "LATER:on:Marks", "PET:off:Pets" }, "keys: off with the part")
    Model3.TurnOnKey(Model3.Keys()[3])
    same(listed(), { "RING:on:Marks", "LATER:on:Marks", "PET:on:Pets" }, "keys: its part turned on")
    ns3.SetEnabled("Marks", false)
    for _, key in ipairs(Model3.Keys()) do
        if key.entry == ring then
            Model3.TurnOnKey(key)
        end
    end
    eq(marks.db.enabled, true, "keys: a module's own turns the module on")
end

-- Plain parts under a section they share, the look options folded into one row, which bands start
-- folded, and how a name is marked.
do
    local c4 = T.Core()
    local ns4 = c4.ns
    ns4.Fonts = { GLOBAL = "global" }
    T.load("Lib/OtherAddons", ns4)
    T.load("Lib/SettingsKit", ns4)
    T.load("Settings/Model", ns4)
    local Model4 = ns4.SettingsModel
    local box = ns4.NewModule("Box", "Box.", { enabled = true, outline = "global", smooth = "global",
        border = 80, background = 80, alone = "global" })
    box.title, box.group = "Box", "items"
    box.options = {
        { key = "outline", name = "Outline", choices = { { "global", "Global" }, { "none", "None" } }, look = "text",
            conflicts = { { key = "border", text = "Clash.", when = function() return true end } } },
        { key = "smooth", name = "Smooth", choices = { { "global", "Global" }, { "on", "On" } }, look = "text" },
        { key = "border", name = "Border", min = 0, max = 100, step = 5, look = "box" },
        { key = "background", name = "Background", min = 0, max = 100, step = 5, look = "box" },
        { key = "alone", name = "Alone", choices = { { "global", "Global" } }, look = "text" },
    }
    box:NewPart({ key = "first", name = "First", description = "First.", section = "Pair" })
    box:NewPart({ key = "lone", name = "Lone", description = "Lone.", added = "0.9.0" })
    box:NewPart({ key = "second", name = "Second", description = "Second.", section = "Pair" })
    local big = box:NewPart({ key = "big", name = "Big", added = "0.9.0" }, { bigSize = 1 })
    big:AddOptions({ { key = "bigSize", name = "Size", min = 1, max = 2, step = 1, added = "0.9.0" } })
    ns4.changelog = { { version = "0.9.0" }, { version = "0.8.0", date = "2026-01-01" } }
    c4.Login()

    local shape = {}
    for i, row in ipairs(Model4.Rows(box)) do
        shape[i] = row.kind .. ":" .. (row.look or row.option and row.option.key or row.part and row.part.key
            or row.text) .. (row.fold and "^" .. row.fold or "")
    end
    same(shape, { "header:" .. ns4.L.SETTINGS_OPTIONS, "look:text", "option:outline^outline", "conflict:outline^outline",
        "option:smooth^outline", "look:box", "option:border^border", "option:background^border", "option:alone",
        "header:" .. ns4.L.SETTINGS_EXTRAS, "switch:lone", "header:Pair", "switch:first", "switch:second", "band:big",
        "option:bigSize" }, "looks: two or more options of one look fold into a row, with their conflicts")

    local rows = Model4.Rows(box)
    eq(Model4.LookState(box, rows[2]), "global", "looks: a text's follows Text Style")
    eq(Model4.LookState(box, rows[6]), "default", "looks: a box's is as a reset leaves it")
    ns4.SetOption("Box", "smooth", "on")
    ns4.SetOption("Box", "background", 50)
    eq(Model4.LookState(box, rows[2]) .. Model4.LookState(box, rows[6]), "customcustom", "looks: or set by the player")

    eq(Model4.BandFolded(box, "big"), false, "bands: open on a short page")
    Model4.FoldBand(box, "big", true)
    eq(Model4.BandFolded(box, "big"), true, "bands: folded as the player left it")
    Model4.FoldBand(box, "big", false)
    eq(ns4.db.foldedBands.Box, nil, "bands: and nothing saved once it's as the page starts")
    local long = Model4.LONG
    Model4.LONG = 3
    eq(Model4.BandFolded(box, "big"), true, "bands: folded to start with on a long page")
    Model4.FoldBand(box, "big", false)
    eq(Model4.BandFolded(box, "big"), false, "bands: and open once the player opened it")
    Model4.LONG = long

    Model4.MarkNew()
    eq(Model4.Mark(box), "dot", "new: a dot on a module that only has something new in it")
    eq(Model4.Mark(box, "lone") .. Model4.Mark(box, "big"), "newnew", "new: the word on a new part")
    eq(Model4.Mark(box, "first"), false, "new: nothing on the rest")
    eq(Model4.IsNew(big.options and big.options[1] or Model4.Option(box, "bigSize")), false,
        "new: nor on a new part's own options")
end

-- A module whose parts change several of Blizzard's frames: a tab for all of them and one for each,
-- what every tab lists, which frames have their own value, and the search.
do
    local c5 = T.Core()
    local ns5 = c5.ns
    T.load("Lib/OtherAddons", ns5)
    T.load("Lib/SettingsKit", ns5)
    T.load("Settings/Model", ns5)
    local Model5 = ns5.SettingsModel
    local bars = ns5.NewModule("Bars", "Bars.", { enabled = true, plain = false })
    bars.title, bars.group = "Bars", "units"
    bars.frames = { { "player", "Player" }, { "target", "Target" }, { "pet", "Pet" }, { "boss", "Boss" } }
    bars.options = { { key = "plain", name = "Plain" } }
    bars:NewPart({ key = "tall", name = "Tall", frames = { player = true, target = true } }, { tall = false,
        size = 100, corner = false }):AddOptions({
        { key = "size", name = "Size", min = 50, max = 200, step = 10 },
        { key = "corner", name = "Corner", frames = { target = true } },
    })
    bars:NewPart({ key = "text", name = "Text", frames = { target = true, pet = false } }, { text = false,
        shade = "dark" }):AddOptions({
        { key = "shade", name = "Shade", choices = { { "dark", "Dark" }, { "light", "Light" } } },
    })
    bars:NewPart({ key = "mana", name = "Mana", frames = { player = true } }, { mana = false, glow = false })
        :AddOptions({ { key = "glow", name = "Glow" } })
    c5.Login()

    local function shape(frame)
        local list = {}
        for i, row in ipairs(Model5.Rows(bars, frame)) do
            list[i] = row.kind .. ":" .. (row.option and row.option.key or row.part and row.part.key or row.text)
        end
        return table.concat(list, " ")
    end
    local names = {}
    for i, entry in ipairs(Model5.Frames(bars) or {}) do
        names[i] = entry[2]
    end
    same(names, { "Player", "Target", "Pet" }, "frames: a tab for each frame a part covers")
    eq(Model5.Frames(zed), nil, "frames: and none for a module without frames")
    eq(shape(), "header:" .. ns5.L.SETTINGS_OPTIONS .. " option:plain band:tall frames:tall option:size own:size"
        .. " option:corner own:corner band:text frames:text option:shade own:shade band:mana option:glow",
        "frames: All Frames has everything, and room for who has their own")
    eq(shape("player"), "band:tall_player option:size_player band:mana option:glow", "frames: the player's has its own of each, and a part of it alone")
    eq(shape("target"), "band:tall_target option:size_target option:corner_target band:text_target"
        .. " option:shade_target", "frames: the target's has the option only it can have")
    eq(shape("pet"), "band:text_pet option:shade_pet", "frames: the pet's has the one part that covers it")

    local size = Model5.Option(bars, "size")
    same(Model5.OwnFrames(bars, size), {}, "frames: no frame has its own at first")
    ns5.SetOption("Bars", "size_target", 100)
    same(Model5.OwnFrames(bars, size), { "Target" }, "frames: one has once it's set, to the same value too")
    eq(bars.partsByKey.tall:For("target").size .. bars.partsByKey.tall:For("player").size, "100100",
        "frames: both read the same")
    ns5.SetOption("Bars", "size", 150)
    eq(bars.partsByKey.tall:For("target").size .. "," .. bars.partsByKey.tall:For("player").size, "100,150",
        "frames: and its own stays when the setting for all changes")

    local function hits(text, state)
        local list = {}
        for i, hit in ipairs(Model5.Search(text, state)) do
            list[i] = hit.kind .. ":" .. hit.title
        end
        return table.concat(list, "|")
    end
    eq(hits("size"), "option:Size", "frames: the search has the option once")
    eq(hits("", "changed"), "module:Bars|part:Tall|option:Size|option:Size (Target)",
        "frames: and among what's changed, the frame's own beside it")
    ns5.ResetOption("Bars", "size_target")
    same(Model5.OwnFrames(bars, size), {}, "frames: a reset has it follow All Frames again")
    eq(bars.partsByKey.tall:For("target").size, 150, "frames: with that value")
end
