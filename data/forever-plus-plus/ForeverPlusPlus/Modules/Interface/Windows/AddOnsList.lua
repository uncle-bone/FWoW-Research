-- Windows' AddOns List (a module of its own, AddOnsList, up to 1.10.0): a plainer AddOns list on
-- the character screen and the game menu. Blizzard's list
-- sorts addons under category headers; this builds the same kind of rows without the headers,
-- with addons you have enabled first and the disabled ones after, each group in name order. It
-- changes only which rows the list's scroll box shows, so the rows, the checkboxes, and the
-- Enable All / Disable All buttons are still Blizzard's. Turning it off gives Blizzard's own list
-- back at once. Its AddOn Sets option adds a Sets dropdown beside Disable All, to save which
-- addons are on under a name and turn that list back on later.
local addonName, ns = ...

local _G, ipairs, pairs, next, type, pcall, sort, lower, find, format =
    _G, ipairs, pairs, next, type, pcall, table.sort, string.lower, string.find, string.format
local C_AddOns, UnitGUID, CreateTreeDataProvider, geterrorhandler =
    C_AddOns, UnitGUID, CreateTreeDataProvider, geterrorhandler

local L = ns.L

local module = ns.modules.Windows:NewPart({
    key = "addonsList", name = L.ADDONSLIST_TITLE, description = L.ADDONSLIST_DESC,
    section = L.ADDONSLIST_TITLE,
}, {
    enabledFirst = true, -- enabled addons above the disabled ones
    ungroup = false, -- disabled addons leave their group and sit with the other disabled ones
    notes = true, -- the search box also looks in an addon's notes
    allCharacters = false, -- open the list with changes applying to every character
    showSets = false, -- the Sets dropdown beside Disable All
    addonsListChat = "global", -- say so in chat when a set is saved, or has addons that aren't installed
    -- Saved sets, account-wide: { [set name] = { [addon name] = true } }. By addon name, since an
    -- addon's index changes when addons are added or removed.
    sets = {},
})
module.chatKey = "addonsListChat"

-- What it says in chat is only about sets, so its checkbox sits under AddOn Sets.
local chat = ns.ChatOption({ key = "addonsListChat", description = L.ADDONSLIST_CHAT_DESC,
    requires = "showSets", added = "1.2.0" })

module:AddOptions({
    { key = "enabledFirst", name = L.ADDONSLIST_ENABLEDFIRST, description = L.ADDONSLIST_ENABLEDFIRST_DESC },
    { key = "ungroup", name = L.ADDONSLIST_UNGROUP, description = L.ADDONSLIST_UNGROUP_DESC },
    { key = "notes", name = L.ADDONSLIST_NOTES, description = L.ADDONSLIST_NOTES_DESC },
    { key = "allCharacters", name = L.ADDONSLIST_ALL, description = L.ADDONSLIST_ALL_DESC, added = "2.0.0" },
    { key = "showSets", name = L.ADDONSLIST_SETS, description = L.ADDONSLIST_SETS_DESC, added = "0.9.0" },
    chat,
})
module.notice = { option = "allCharacters", text = L.NOTICE_OUT_OF_COMBAT, description = L.ADDONSLIST_ALL_COMBAT }

-- Blizzard_AddOnList makes AddonList with a ScrollBox of tree rows (each row's data is
-- `{ addonIndex = n }`) and a SearchBox, and runs AddonList_Update to fill it. Read from the
-- Mainline UI this client is built on; the row shape is Unverified here, so every piece is probed.
local ADDON = "Blizzard_AddOnList"

local busy = false

local function plain(text)
    return ns.Text.Lower(ns.Text.Plain(text or ""))
end

local function addList()
    local list = _G.AddonList
    if type(list) == "table" and list.ScrollBox and list.SearchBox and list.ScrollBox.SetDataProvider then
        return list
    end
end

-- Forever's AddonListMixin creates two radios in game. Their data is the literal "All"
-- (in every language) and the player's GUID. CollectSelectionData gives the previous and
-- next radios, then a list of selections.
local ALL = "All"
local pickedAll = false

local function selection(list)
    local dropdown = list and list.Dropdown
    if dropdown and dropdown.CollectSelectionData then
        local ok, previous, following, selections = pcall(dropdown.CollectSelectionData, dropdown)
        local selected = ok and type(selections) == "table" and selections[1]
        if selected and selected.GetData then
            local data = selected:GetData()
            if ns.IsText(data) then
                return data, previous, following
            end
        end
    end
end

-- Only a confirmed All means nil for a set. A GUID, not a character name, is what
-- GetAddOnEnableState needs on Forever (probed 2026-09-30).
local function selectedCharacter(list)
    local data = selection(list)
    if data == ALL then
        return nil, true
    end
    if data and find(data, "^Player%-") then
        pickedAll = false -- the player made another choice
        return data, true
    end
    return nil, false -- leave Blizzard in control until the scope is readable
end

-- Pick through Blizzard so its label, checkboxes, and Enable/Disable All buttons agree
-- with our rows and saved sets. The radio's own callback calls AddonList_Update.
local function pickScope(list, all)
    local dropdown = list and list.Dropdown
    if not (dropdown and dropdown.Pick and MenuInputContext and MenuInputContext.None) then
        return
    end
    local current, previous, following = selection(list)
    local player = UnitGUID("player")
    if not ns.IsText(player, true) or current ~= (all and player or ALL) then
        return
    end
    local radio = all and previous or following
    if radio and radio.GetData then
        local value = radio:GetData()
        if ns.IsText(value) and value == (all and ALL or player) then
            return dropdown:Pick(radio, MenuInputContext.None)
        end
    end
end

---Everything the list needs to know about one addon, read once per rebuild.
local function readAddOn(index, character)
    local name, title, notes = C_AddOns.GetAddOnInfo(index)
    local group = C_AddOns.GetAddOnMetadata(index, "Group")
    local state = C_AddOns.GetAddOnEnableState(index, character)
    local _, reason = C_AddOns.IsAddOnLoadable(index, character)
    local none = Enum and Enum.AddOnEnableState and Enum.AddOnEnableState.None or 0
    return {
        index = index,
        name = name,
        group = group,
        key = plain(title ~= "" and title or name),
        text = plain(title or name),
        notes = plain(notes),
        -- A dependency that's switched off counts as disabled, like its own checkbox would.
        disabled = state <= none or reason == "DEP_DISABLED",
    }
end

local function byKey(a, b)
    if a.key ~= b.key then
        return a.key < b.key
    end
    return a.index < b.index
end

local function matches(info, filter, withNotes)
    if filter == "" then
        return true
    end
    if find(info.text, filter, 1, true) or find(plain(info.name), filter, 1, true) then
        return true
    end
    if info.group and find(plain(info.group), filter, 1, true) then
        return true
    end
    return withNotes and find(info.notes, filter, 1, true) ~= nil
end

-- Builds the tree: a row for each group's parent with its addons under it, enabled groups first
-- when asked, no category rows.
local function build(list)
    local db = module.db
    local character, known = selectedCharacter(list)
    if not known then
        return
    end
    local filter = plain(list.SearchBox:GetText())

    local infos, byName = {}, {}
    for index = 1, C_AddOns.GetNumAddOns() do
        local info = readAddOn(index, character)
        infos[#infos + 1] = info
        byName[info.name] = info
    end

    -- A group is its parent's name in the "Group" metadata; an addon whose parent isn't installed
    -- stands alone.
    local roots, children = {}, {}
    for _, info in ipairs(infos) do
        local parent = info.group and info.group ~= info.name and byName[info.group]
        if parent and not (db.ungroup and info.disabled) then
            children[parent] = children[parent] or {}
            children[parent][#children[parent] + 1] = info
        else
            roots[#roots + 1] = info
        end
    end

    local shown, hidden = {}, {}
    for _, root in ipairs(roots) do
        local kids = children[root]
        local rootMatch = matches(root, filter, db.notes)
        local keep
        if kids then
            keep = {}
            for _, kid in ipairs(kids) do
                if rootMatch or matches(kid, filter, db.notes) then
                    keep[#keep + 1] = kid
                end
            end
            sort(keep, byKey)
        end
        if rootMatch or (keep and #keep > 0) then
            root.keep = keep
            local bucket = db.enabledFirst and root.disabled and hidden or shown
            bucket[#bucket + 1] = root
        end
    end
    sort(shown, byKey)
    sort(hidden, byKey)

    local provider = CreateTreeDataProvider()
    local function insert(root)
        local node = provider:Insert({ addonIndex = root.index })
        if root.keep then
            for _, kid in ipairs(root.keep) do
                node:Insert({ addonIndex = kid.index })
            end
        end
    end
    for _, root in ipairs(shown) do
        insert(root)
    end
    for _, root in ipairs(hidden) do
        insert(root)
    end
    return provider
end

local function rebuild()
    local list = addList()
    if busy or not list or not list:IsShown() or not (C_AddOns and CreateTreeDataProvider) then
        return
    end
    busy = true
    local ok, provider = pcall(build, list)
    if ok and provider then
        list.ScrollBox:SetDataProvider(provider, ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition)
    elseif not ok then
        -- Leave Blizzard's list as it is rather than show half of ours, and report the error.
        geterrorhandler()(provider)
    end
    busy = false
end

-- AddOn sets ---------------------------------------------------------------------------------------

local setsDropdown

local function isOn(index, character)
    local none = Enum and Enum.AddOnEnableState and Enum.AddOnEnableState.None or 0
    return C_AddOns.GetAddOnEnableState(index, character) > none
end

-- Blizzard redraws the checkboxes, and turns Okay into Reload UI when anything changed.
local function refreshList()
    if type(_G.AddonList_Update) == "function" then
        _G.AddonList_Update()
    end
end

---Saves the addons on for the character the list shows (all characters for All) as `name`,
---replacing a set of that name.
local function saveSet(name, db, scope)
    local character, known = selectedCharacter(addList())
    if not module.enabled or db ~= module.db or not db.showSets or not known or character ~= scope then
        return
    end
    local set = {}
    for index = 1, C_AddOns.GetNumAddOns() do
        if isOn(index, character) then
            set[(C_AddOns.GetAddOnInfo(index))] = true
        end
    end
    module.db.sets[name] = set
    module:Print(format(L.ADDONSLIST_SETS_SAVED, name))
end

---Turns on the set's addons and turns off the rest, for the character the list shows, like
---checking the boxes by hand: nothing changes until Okay, and Cancel undoes it. Forever++ stays on,
---so the sets are still there next time.
local function applySet(name)
    if not module.enabled or not module.db.showSets then
        return
    end
    local set = module.db.sets[name]
    if not set then
        return
    end
    local character, known = selectedCharacter(addList())
    if not known then
        return
    end
    local installed = {}
    for index = 1, C_AddOns.GetNumAddOns() do
        local addon = C_AddOns.GetAddOnInfo(index)
        installed[addon] = true
        if set[addon] or addon == addonName then
            C_AddOns.EnableAddOn(index, character)
        else
            C_AddOns.DisableAddOn(index, character)
        end
    end
    local missing = 0
    for addon in pairs(set) do
        if not installed[addon] then
            missing = missing + 1
        end
    end
    refreshList()
    if missing > 0 then
        module:Print(format(L.ADDONSLIST_SETS_MISSING, name, missing))
    end
end

local function promptSave()
    local db = module.db
    local scope, known = selectedCharacter(addList())
    if not known then
        return
    end
    ns.PromptName("ADDONSLIST_SETS_SAVE", L.ADDONSLIST_SETS_SAVE_PROMPT, "", function(name)
        if db.sets[name] then
            ns.Confirm("ADDONSLIST_SETS_REPLACE", L.ADDONSLIST_SETS_REPLACE_CONFIRM, function()
                saveSet(name, db, scope)
            end, name)
        else
            saveSet(name, db, scope)
        end
    end)
end

local function deleteSet(name)
    local db = module.db
    ns.Confirm("ADDONSLIST_SETS_DELETE", L.ADDONSLIST_SETS_DELETE_CONFIRM, function()
        if module.enabled and db == module.db and db.showSets then
            db.sets[name] = nil
        end
    end, name)
end

local function setNames()
    local names = {}
    for name in pairs(module.db.sets) do
        names[#names + 1] = name
    end
    sort(names, function(a, b)
        return lower(a) < lower(b)
    end)
    return names
end

-- Click a set to apply it; save and delete under a divider.
local function setupSetsMenu(_, root)
    local names = setNames()
    if #names == 0 then
        root:CreateTitle(L.ADDONSLIST_SETS_NONE)
    end
    for _, name in ipairs(names) do
        root:CreateButton(name, applySet, name)
    end
    root:CreateDivider()
    root:CreateButton(L.ADDONSLIST_SETS_SAVE, promptSave)
    if next(module.db.sets) then
        local delete = root:CreateButton(L.ADDONSLIST_SETS_DELETE)
        for _, name in ipairs(names) do
            delete:CreateButton(name, deleteSet, name)
        end
    end
end

-- Shows the Sets dropdown while the module and its option are on, made the first time.
local function updateSets()
    local list = addList()
    local want = module.enabled and module.db.showSets and list
    if want and not setsDropdown and list.DisableAllButton then
        -- Probe: WowStyle1DropdownTemplate is Mainline's menu dropdown, the one the list's own
        -- character dropdown uses (Kit.NewMenuDropdown). It fits in the gap between Disable All
        -- and Okay.
        setsDropdown = ns.SettingsKit.NewMenuDropdown(list, 130, setupSetsMenu)
        if setsDropdown then
            setsDropdown:SetPoint("LEFT", list.DisableAllButton, "RIGHT", 8, 0)
            setsDropdown:SetDefaultText(L.ADDONSLIST_SETS_BUTTON)
        end
    end
    if setsDropdown then
        setsDropdown:SetShown(want and true or false)
    end
end

local function onShow(list)
    -- Never change scope on a search, checkbox click, or manual character change.
    if module.db.allCharacters and not InCombatLockdown() and pickScope(list, true) then
        pickedAll = true
    else
        rebuild()
    end
end

-- Blizzard keeps the last pick between openings. Undo only a pick we made.
local function restoreScope()
    if pickedAll and not (module.enabled and module.db.allCharacters) then
        pickedAll = false
        pickScope(addList(), false)
    end
end

local function start()
    local list = addList()
    if not list then
        return
    end
    module:Hook("AddonList_Update", rebuild)
    module:HookScript(list.SearchBox, "OnTextChanged", rebuild)
    module:HookScript(list, "OnShow", onShow)
    updateSets()
    rebuild()
end

function module:OnEnable()
    ns.AddOns.WhenLoaded(ADDON, start)
end

function module:OnDisable()
    ns.AddOns.Cancel(ADDON, start)
    ns.AfterCombat(restoreScope)
    updateSets()
    -- Blizzard's own update puts its categories back.
    if addList() then
        refreshList()
    end
end

function module:OnOptionChanged(key)
    if not self.enabled then
        return
    end
    if key == "showSets" then
        updateSets()
    elseif key == "allCharacters" then
        ns.AfterCombat(restoreScope)
    else
        rebuild()
    end
end
