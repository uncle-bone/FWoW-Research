-- Upgrade Arrows' own page in Settings (`/fpp weights`): a Class dropdown and a Tree dropdown,
-- then a slider row per stat of that profile under small headers, with its value and an undo
-- arrow while it isn't the default. For the character's own class the Tree dropdown (Auto, each
-- talent tab, and Feral Bear for Druids) is also the character's own Profile choice, what gear
-- is judged by; another class's trees can be edited ahead of playing it. Only the stats the profile
-- weighs are listed unless Show All is ticked. Drawn with ns.SettingsKit so it looks like the
-- Modules page, which uses the same slider and dropdown templates. The second row picks a
-- character's named profile to edit, manages its inclusion and chooses comparison gear.
-- With the Forever Leveling BiS addon there, the character's current tree says whether that
-- addon's weights judge gear in place of it, with a button to the part that decides; while they
-- do, what only changes the tree's own weights is greyed out. Named profiles keep their own.
local _, ns = ...

local ipairs, pairs, format, tonumber, abs, floor, type = ipairs, pairs, string.format, tonumber, math.abs, math.floor, type
local _G, CreateFrame, GetTime, max = _G, CreateFrame, GetTime, math.max

local L = ns.L
local Kit = ns.SettingsKit
local ItemStats = ns.ItemStats
local Talents = ns.Talents

local module = ns.modules.ItemMarks.partsByKey.upgradeArrows
local internal = module.internal

-- The stats in groups, in the order the page lists them (every key of ItemStats.ORDER).
local GROUPS = {
    { L.UPGRADEARROWS_GROUP_ATTRIBUTES, { "STR", "AGI", "STA", "INT", "SPI", "HEALTH", "MANA" } },
    { L.UPGRADEARROWS_GROUP_MELEE, { "AP", "HIT", "CRIT", "HASTE", "EXPERTISE", "ARMORPEN" } },
    { L.UPGRADEARROWS_GROUP_RANGED, { "RAP" } },
    { L.UPGRADEARROWS_GROUP_SPELL, { "SP", "SP_ARCANE", "SP_FIRE", "SP_FROST", "SP_HOLY", "SP_NATURE", "SP_SHADOW",
        "HEAL", "SPELLHIT", "SPELLCRIT", "SPELLPEN", "MP5", "HP5" } },
    { L.UPGRADEARROWS_GROUP_DEFENSE, { "ARMOR", "DEF", "DODGE", "PARRY", "BLOCK", "BLOCKVALUE" } },
    { L.UPGRADEARROWS_GROUP_WEAPONS, { "DPS", "DPS_OFF", "DPS_RANGED" } },
    { L.UPGRADEARROWS_GROUP_RESISTANCES, { "RES_FIRE", "RES_NATURE", "RES_FROST", "RES_SHADOW", "RES_ARCANE" } },
}

-- A gray line under a group's header while both of its two weights show: the stat on an item
-- that counts toward both (Lib/ItemStats.lua's KEYS), so nobody looks for a third slider.
local NOTES = {
    [L.UPGRADEARROWS_GROUP_RANGED] = { L.UPGRADEARROWS_PAGE_ATTACK_POWER, "AP", "RAP" },
    [L.UPGRADEARROWS_GROUP_SPELL] = { L.UPGRADEARROWS_PAGE_SPELL_POWER, "SP", "HEAL" },
}

-- The classes the Class dropdown lists, in Blizzard's order.
local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

local MAX_WEIGHT, STEP = 20, 0.01 -- every default is a multiple of the step, so none drifts
local EPSILON = 0.001 -- two weights this close are the same, whatever floating point says
local ROW_HEIGHT, HEADER_HEIGHT = 26, 24
local NAME_WIDTH, SLIDER_WIDTH, RESET_SIZE = 190, 250, 22

local ui -- the page's frames, once built
local editing -- the profile shown: from internal.Profile
local editingClass -- the class shown; the character's own at first
local selected -- character's named profile being edited, independent of the primary tree
local treeChoice = {} -- class -> the tree picked for a class other than the character's
local showAll = false

local function nearly(a, b)
    return abs((a or 0) - (b or 0)) < EPSILON
end

-- The stat's name, with "per 1%" in gray after a chance stat's.
local function statName(stat)
    local name = L["UPGRADEARROWS_STAT_" .. stat]
    if ItemStats.PERCENT[stat] then
        name = name .. " " .. ns.Colors.Gray(L.UPGRADEARROWS_PER_PERCENT)
    end
    return name
end

-- A weight as text: up to two decimals, without trailing zeros ("1", "0.35", "0.5").
local function weightText(value)
    return ns.Text.Decimal(value or 0, 2)
end

-- Classes and trees ---------------------------------------------------------------------------

local playerClass = internal.PlayerClass

-- A class's name in the player's language. Probe: the table is Blizzard's; without it, the token.
local function className(class)
    local names = _G.LOCALIZED_CLASS_NAMES_MALE
    local name = names and names[class]
    return ns.IsText(name, true) and name or class
end

-- A talent tab's name, and the Tree dropdown's choices for a class (UpgradeArrows.lua).
local tabName, treeChoices = internal.TreeName, internal.TreeChoices

-- The Tree dropdown's value for a class: the character's saved tree choice for its own, else
-- what was picked here.
local function treeValue(class)
    if class == playerClass() then
        return internal.ProfileChoice()
    end
    return treeChoice[class] or "1"
end

-- The profile the dropdowns show, with the module's saved weights read in, and whether it's a
-- guess (Auto with no talent points). For the character's own class it's the module's own.
local function resolveProfile()
    local class = editingClass
    if selected then
        return internal.Profile(class, selected.index, selected.bear, selected)
    end
    if class == playerClass() then
        local current = internal.CurrentProfile()
        if current then
            return internal.Profile(current.class, current.index, current.bear), current.guess
        end
    end
    return internal.ResolveProfile(class, treeValue(class))
end

-- A profile's name for the player: "Arms (Warrior)".
local function profileName(profile)
    if profile.custom then
        return profile.custom.name
    end
    local tree = profile.bear and L.UPGRADEARROWS_PROFILE_BEAR or tabName(profile.class, profile.index)
    return format(L.UPGRADEARROWS_PAGE_PROFILE_NAME, tree, className(profile.class))
end

-- Where Forever Leveling BiS's weights stand for the current tree shown: "used" in place of its
-- own, "waiting" for that addon to answer, or "off" in Use Installed Addons. Nil without the addon,
-- and for a named profile or another class, which its weights never replace.
local function theirState()
    local current = internal.CurrentProfile()
    if selected or not current or editingClass ~= playerClass() then
        return nil
    elseif current.levelingBiS then
        return "used"
    elseif not ns.LevelingBiS.Installed() then
        return nil
    end
    return ns.OtherAddons.On("levelingBiS") and "waiting" or "off"
end

-- What the line under the dropdowns says for each, after what gear is judged by.
local THEIR_TEXT = {
    used = L.UPGRADEARROWS_PAGE_LEVELINGBIS,
    waiting = L.UPGRADEARROWS_PAGE_LEVELINGBIS_WAITING,
    off = format(L.UPGRADEARROWS_PAGE_LEVELINGBIS_OFF, L.COMPATIBLEADDONS_TITLE),
}

-- The line under the dropdowns: what the module judges gear by now, or whom another class's
-- weights are for.
local function usedText(guess)
    if not editing then
        return ""
    end
    if editingClass ~= playerClass() then
        return format(L.UPGRADEARROWS_PAGE_OTHER_CLASS, className(editingClass))
    end
    local name = profileName(editing)
    if selected then
        local tree = editing.bear and L.UPGRADEARROWS_PROFILE_BEAR or tabName(editing.class, editing.index)
        return format(selected.enabled and L.UPGRADEARROWS_NAMED_ON or L.UPGRADEARROWS_NAMED_OFF, name, tree)
    end
    if internal.ProfileChoice() == "auto" then
        local best = Talents.Dominant()
        if guess or not best then
            return format(L.UPGRADEARROWS_PAGE_USED_GUESS, name)
        end
        return format(L.UPGRADEARROWS_PAGE_USED_AUTO, name, best.spent)
    end
    return format(L.UPGRADEARROWS_PAGE_USED, name)
end

-- Rows ------------------------------------------------------------------------------------------

-- Whether a stat's row shows: always with Show All, else while the profile weighs it or the
-- player set it.
local function rowShown(stat)
    if showAll or not editing then
        return true
    end
    return not nearly(editing.defaults[stat], 0) or editing.weights[stat] ~= nil
end

local function currentWeight(stat)
    return editing and editing.weights[stat] or 0
end

local function defaultWeight(stat)
    return editing and editing.defaults[stat] or 0
end

-- The undo arrow at a row's right, shown while the weight isn't the profile's default. Without
-- the art, no arrow (SettingsKit.NewResetButton).
local function addResetButton(row, stat)
    local button = Kit.NewResetButton(row, RESET_SIZE, function()
        if editing then
            internal.SetWeight(editing, stat, defaultWeight(stat))
            ui.refresh()
        end
    end)
    if not button then
        return nil
    end
    button:SetScript("OnEnter", function(self)
        Kit.ShowTooltip(self, L.SETTINGS_RESET, format(L.SETTINGS_RESET_TO, weightText(defaultWeight(stat))))
    end)
    button:SetScript("OnLeave", Kit.HideTooltip)
    return button
end

-- Blizzard's slider with steppers, 0 to MAX_WEIGHT by STEP, its value shown at its right
-- (Kit.NewSlider). Probe: Mainline's; without it the row shows the value as text only.
local WEIGHT_SLIDER = { min = 0, max = MAX_WEIGHT, step = STEP, format = weightText }
local function addSlider(row, stat)
    local slider = Kit.NewSlider(row, SLIDER_WIDTH, WEIGHT_SLIDER, function()
        return currentWeight(stat)
    end, function(value)
        -- A refresh setting the slider to what's saved changes nothing.
        if ui.loading or not editing then
            return
        end
        value = tonumber(format("%.2f", value))
        if value and not nearly(value, currentWeight(stat)) then
            internal.SetWeight(editing, stat, value)
            ui.refreshRow(stat)
        end
    end)
    if slider then
        slider:SetPoint("LEFT", NAME_WIDTH, 0)
    end
    return slider
end

local function newRow(parent, stat)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(parent:GetWidth(), ROW_HEIGHT)
    local name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    name:SetPoint("LEFT", 8, 0)
    name:SetWidth(NAME_WIDTH - 12)
    name:SetJustifyH("LEFT")
    name:SetText(statName(stat))
    -- A derived attribute says what the game gives for a point of it, over its name.
    if internal.DERIVED[stat] then
        local hit = CreateFrame("Frame", nil, row)
        hit:SetPoint("TOPLEFT")
        hit:SetPoint("BOTTOMLEFT")
        hit:SetWidth(NAME_WIDTH - 12)
        hit:EnableMouse(true)
        hit:SetScript("OnEnter", function(self)
            local text = editing and internal.DerivedText(stat, editing)
            if text then
                Kit.ShowTooltip(self, L["UPGRADEARROWS_STAT_" .. stat], text)
            end
        end)
        hit:SetScript("OnLeave", Kit.HideTooltip)
    end
    row.slider = addSlider(row, stat)
    if not row.slider then
        row.value = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.value:SetPoint("LEFT", NAME_WIDTH, 0)
    end
    row.reset = addResetButton(row, stat)
    row.name, row.stat = name, stat
    return row
end

-- Tank Damage, the module's own option, over a tank's weights: they show at once what it changes.
local TANK = "upgradeTankDamage"

local function tankShown()
    return editing ~= nil and internal.TANK[editing.template] == true
end

local function setTank(value)
    value = value and floor(value + 0.5)
    if ui.loading or value == module.db[TANK] then
        return
    end
    if value then
        ns.SetOption("ItemMarks", TANK, value)
    else
        ns.ResetOption("ItemMarks", TANK)
    end
    if not module.enabled then
        ui.refresh() -- while it's on, the module does it
    end
end

local function newTankRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(parent:GetWidth(), ROW_HEIGHT)
    local name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    name:SetPoint("LEFT", 8, 0)
    name:SetWidth(NAME_WIDTH - 12)
    name:SetJustifyH("LEFT")
    name:SetText(L.UPGRADEARROWS_TANKDAMAGE)
    Kit.AddTooltip(row, L.UPGRADEARROWS_TANKDAMAGE, L.UPGRADEARROWS_TANKDAMAGE_DESC)
    local scale = ns.Frames.SCALE
    row.slider = Kit.NewSlider(row, SLIDER_WIDTH, { min = scale.min, max = scale.max, step = scale.step,
        format = scale.format }, function()
        return module.db[TANK]
    end, setTank)
    if row.slider then
        row.slider:SetPoint("LEFT", NAME_WIDTH, 0)
    end
    row.reset = Kit.NewResetButton(row, RESET_SIZE, function()
        setTank(nil)
    end)
    row.name = name
    return row
end

-- Greyed out with the tree's weights, unless a named tank profile that's compared uses it too.
local function refreshTank()
    local row = ui.tank
    local unused = ui.unused and not internal.TankWeights()
    ui.loading = true
    if row.slider then
        row.slider:SetValue(module.db[TANK])
        row.slider:SetEnabled(not unused)
    end
    ui.loading = false
    row.name:SetFontObject(unused and "GameFontDisable" or "GameFontNormal")
    if row.reset then
        row.reset:SetShown(not unused and module.db[TANK] ~= ns.BaseValue(ns.modules.ItemMarks, TANK))
    end
end

local function newHeader(parent, text)
    local header = CreateFrame("Frame", nil, parent)
    header:SetSize(parent:GetWidth(), HEADER_HEIGHT)
    local label = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("BOTTOMLEFT", 8, 2)
    label:SetText(text)
    return header
end

-- A group's note (NOTES), as tall as its text at the page's width, and again as that changes (the
-- page fills the room it's shown in).
local function newNote(parent, note)
    local row = CreateFrame("Frame", nil, parent)
    local text = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    text:SetPoint("TOPLEFT", 8, -2)
    text:SetJustifyH("LEFT")
    text:SetText(format(note[1], L["UPGRADEARROWS_STAT_" .. note[2]], L["UPGRADEARROWS_STAT_" .. note[3]]))
    local function fit(width)
        text:SetWidth(width - 16)
        row:SetHeight((text:GetStringHeight() or 10) + 6)
    end
    row:SetWidth(parent:GetWidth())
    fit(parent:GetWidth())
    row:SetScript("OnSizeChanged", function(_, w)
        if w and w > 16 and w - 16 ~= text:GetWidth() then
            fit(w)
            if parent:IsVisible() then
                Kit.Layout(parent) -- its height may have changed: the rows under it move
            end
        end
    end)
    return row
end

-- Refreshing --------------------------------------------------------------------------------------

local function refreshRow(stat)
    local row = ui.rows[stat]
    if not row then
        return
    end
    local value = currentWeight(stat)
    ui.loading = true
    if row.slider then
        row.slider:SetValue(value)
        row.slider:SetEnabled(not ui.unused)
    elseif row.value then
        row.value:SetText(weightText(value))
        row.value:SetFontObject(ui.unused and "GameFontDisable" or "GameFontHighlight")
    end
    ui.loading = false
    row.name:SetFontObject(ui.unused and "GameFontDisable" or "GameFontHighlight")
    if row.reset then
        row.reset:SetShown(not ui.unused and not nearly(value, defaultWeight(stat)))
    end
end

-- Whose weights judge gear, over the page's notes, with the button to Use Installed Addons' part at
-- its right while the Forever Leveling BiS addon is there.
local function refreshSource(guess)
    local state = theirState()
    ui.unused = state == "used" -- the weights shown judge nothing now
    local text = usedText(guess)
    if state == "used" then
        text = THEIR_TEXT.used
    elseif state then
        text = text .. "\n" .. THEIR_TEXT[state]
    end
    ui.used:SetText(text)
    -- White while it says why the sliders under it are grey, else as gray as the notes.
    ui.used:SetFontObject(ui.unused and "GameFontHighlightSmall" or "GameFontDisableSmall")
    ui.source:SetShown(state ~= nil)
    local right = state and -(ui.source:GetWidth() + 24) or -40
    ui.used:SetPoint("RIGHT", right, 0)
    ui.note:SetPoint("RIGHT", right, 0)
    ui.reset:SetEnabled(not ui.unused)
    ui.import:SetEnabled(not ui.unused)
end

local function refresh()
    if not ui then
        return
    end
    editingClass = editingClass or playerClass()
    local guess
    editing, guess = resolveProfile()
    refreshSource(guess)
    ui.profiles:SetShown(editingClass == playerClass())
    for _, dropdown in ipairs({ ui.classDropdown, ui.treeDropdown, ui.profileDropdown, ui.gearDropdown }) do
        if dropdown.GenerateMenu then
            dropdown:GenerateMenu()
        end
    end
    if ui.classText then
        ui.classText:SetText(className(editingClass))
    end
    if ui.treeText then
        ui.treeText:SetText(profileName(editing))
    end
    if ui.profileText then
        ui.profileText:SetText(selected and selected.name or L.UPGRADEARROWS_PRIMARY)
    end
    refreshTank()
    for stat in pairs(ui.rows) do
        refreshRow(stat)
    end
    Kit.Layout(ui.content)
end

local function createProfile(source, copy)
    local initial = copy and format(L.PROFILES_COPY_OF, profileName(source)) or ""
    ns.PromptName("UPGRADEARROWS_NEW", L.PROFILES_NEW_ASK, initial, function(name)
        local record, err = internal.NewProfile(source, name, copy)
        if not record then
            ns.Print(err)
            return
        end
        editingClass, selected = playerClass(), record
        refresh()
    end)
end

local function manage(_, root)
    local source, record = editing, selected
    if record then
        root:CreateCheckbox(L.UPGRADEARROWS_COMPARE, function() return record.enabled end, function()
            record.enabled = not record.enabled
            internal.ComparisonsChanged()
            refresh()
        end)
        root:CreateDivider()
    end
    root:CreateButton(L.PROFILES_NEW, function() createProfile(source, false) end)
    root:CreateButton(L.UPGRADEARROWS_DUPLICATE, function() createProfile(source, true) end)
    if record then
        root:CreateButton(L.PROFILES_RENAME, function()
            ns.PromptName("UPGRADEARROWS_RENAME", format(L.PROFILES_RENAME_ASK, record.name), record.name, function(name)
                local err = internal.NameProfile(record, name)
                if err then
                    ns.Print(err)
                end
                refresh()
            end)
        end)
        root:CreateButton(L.PROFILES_DELETE, function()
            ns.Confirm("UPGRADEARROWS_DELETE", L.UPGRADEARROWS_DELETE, function()
                internal.DeleteProfile(record)
                if selected == record then
                    selected = nil
                end
                refresh()
            end, record.name)
        end)
    end
    local comparison = internal.Comparison(source)
    if comparison.compare == "best" then
        root:CreateDivider()
        root:CreateButton(L.UPGRADEARROWS_CLEAR, function()
            ns.Confirm("UPGRADEARROWS_CLEAR", L.UPGRADEARROWS_CLEAR_ASK, function()
                comparison.best = nil
                internal.ComparisonsChanged()
                refresh()
            end, profileName(source))
        end)
    end
end

local function gearChoices(root)
    local source = editing
    if not source then
        return
    end
    local value = internal.Comparison(source).compare
    local function choice(id, text)
        root:CreateRadio(text, function() return internal.Comparison(source).compare == id end, function()
            internal.SetComparison(source, id)
            refresh()
        end)
    end
    choice(nil, L.UPGRADEARROWS_WORN)
    choice("best", L.UPGRADEARROWS_BEST)
    local found = false
    for _, set in ipairs(ns.Equipment.Sets()) do
        choice(set.id, set.name)
        found = found or value == set.id
    end
    if type(value) == "number" and not found then
        choice(value, L.UPGRADEARROWS_MISSING)
    end
end

-- The page --------------------------------------------------------------------------------------

-- Blizzard's menu dropdown, filled by `fill(root)` each time it opens (Kit.NewMenuDropdown).
-- Without the template, open the same choices from a panel button.
local function newDropdown(frame, width, fill, label)
    local fallback
    local function menu(_, root)
        fill(root)
    end
    local dropdown = Kit.NewMenuDropdown(frame, width, menu, function()
        fallback = Kit.NewButton(frame, label, width, function()
            ns.Menus.Open(fallback, menu)
        end)
        return fallback
    end)
    return dropdown, fallback
end

-- The part's own tool page, Stat Weights: on the Settings page's Tools tab, and opened from the
-- Open row under its band on Item Marks' page.
module.pageTitle = L.UPGRADEARROWS_PAGE_TITLE

---Draws the page the first time it's shown (called by Settings/Page.lua).
---@param frame table the empty page
function module:BuildPage(frame)
    ui = { rows = {}, refresh = refresh, refreshRow = refreshRow }
    -- Blizzard's dropdowns fill their menus as soon as they're made, so the class they list for
    -- must be known before then.
    editingClass = editingClass or playerClass()
    Kit.AddPageTitle(frame, L.UPGRADEARROWS_PAGE_TITLE)

    -- Reset Weights at the top right, where the other pages have Defaults: it resets only the shown
    -- profile's weights, never a setting, so it's named for that.
    local reset = Kit.NewButton(frame, L.UPGRADEARROWS_PAGE_RESET, 150, function()
        if not editing then
            return
        end
        local target = editing
        ns.Confirm("UPGRADEARROWS_RESET", L.UPGRADEARROWS_PAGE_RESET_CONFIRM, function()
            internal.ResetWeights(target)
            refresh()
        end, profileName(editing))
    end)
    reset:SetPoint("TOPRIGHT", -12, -19)
    ui.reset = reset
    Kit.AddTooltip(reset, L.UPGRADEARROWS_PAGE_RESET, L.UPGRADEARROWS_PAGE_RESET_DESC)

    local showAllBox = Kit.AddLabeledCheck(frame, reset, L.UPGRADEARROWS_PAGE_SHOW_ALL, function(checked)
        showAll = checked
        refresh()
    end)
    showAllBox:SetChecked(showAll)
    Kit.AddTooltip(showAllBox, L.UPGRADEARROWS_PAGE_SHOW_ALL, L.UPGRADEARROWS_PAGE_SHOW_ALL_DESC)

    -- Export and Import, left of Show All: the shown profile as a Pawn-format string to copy,
    -- and such a string pasted in, which replaces every weight of the shown profile.
    local export = Kit.NewButton(frame, L.UPGRADEARROWS_PAGE_EXPORT, 80, function()
        if not editing then
            return
        end
        local name = format(L.UPGRADEARROWS_PAGE_EXPORT_NAME, profileName(editing))
        local tree = editing.bear and L.UPGRADEARROWS_PROFILE_BEAR or tabName(editing.class, editing.index)
        ns.Prompt("UPGRADEARROWS_EXPORT", format(L.UPGRADEARROWS_PAGE_EXPORT_TEXT, profileName(editing)),
            ItemStats.WeightString(name, editing.class, tree, editing.weights))
    end)
    export:SetPoint("RIGHT", showAllBox, "LEFT", -12, 0)
    Kit.AddTooltip(export, L.UPGRADEARROWS_PAGE_EXPORT, L.UPGRADEARROWS_PAGE_EXPORT_DESC)
    local import = Kit.NewButton(frame, L.UPGRADEARROWS_PAGE_IMPORT, 80, function()
        if not editing then
            return
        end
        local target = editing
        ns.Prompt("UPGRADEARROWS_IMPORT", L.UPGRADEARROWS_PAGE_IMPORT_TEXT, "", function(text)
            local weights, name, unknown = ItemStats.ParseWeightString(text)
            if not weights or not next(weights) then
                ns.Print(L.UPGRADEARROWS_PAGE_IMPORT_BAD)
                return
            end
            local count = 0
            for _, stat in ipairs(ItemStats.ORDER) do
                local value = weights[stat] or 0
                if weights[stat] then
                    count = count + 1
                end
                internal.SetWeight(target, stat, value, true)
            end
            internal.WeightsChanged(target)
            ns.Print(format(L.UPGRADEARROWS_PAGE_IMPORTED, count, profileName(target), name or ""))
            if unknown and #unknown > 0 then
                ns.Print(format(L.UPGRADEARROWS_PAGE_IMPORT_UNKNOWN, table.concat(unknown, ", ")))
            end
            refresh()
        end)
    end)
    import:SetPoint("RIGHT", export, "LEFT", -8, 0)
    ui.import = import
    Kit.AddTooltip(import, L.UPGRADEARROWS_PAGE_IMPORT, L.UPGRADEARROWS_PAGE_IMPORT_DESC)

    -- Class, then Tree, on one row under the title.
    local classLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    classLabel:SetPoint("TOPLEFT", 10, -64)
    classLabel:SetText(L.UPGRADEARROWS_PAGE_CLASS)
    ui.classDropdown, ui.classText = newDropdown(frame, 150, function(root)
        for _, class in ipairs(CLASSES) do
            root:CreateRadio(className(class), function()
                return editingClass == class
            end, function()
                editingClass, selected = class, nil
                refresh()
            end)
        end
    end)
    ui.classDropdown:SetPoint("LEFT", classLabel, "RIGHT", 8, 0)
    Kit.AddTooltip(ui.classDropdown, L.UPGRADEARROWS_PAGE_CLASS, L.UPGRADEARROWS_PAGE_CLASS_DESC)

    local treeLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    treeLabel:SetPoint("LEFT", ui.classDropdown, "RIGHT", 16, 0)
    treeLabel:SetText(L.UPGRADEARROWS_PAGE_TREE)
    ui.treeDropdown, ui.treeText = newDropdown(frame, 170, function(root)
        for _, choice in ipairs(treeChoices(editingClass)) do
            root:CreateRadio(choice.name, function()
                return treeValue(editingClass) == choice.value
            end, function()
                if editingClass == playerClass() then
                    selected = nil
                    internal.SetProfile(choice.value)
                else
                    treeChoice[editingClass] = choice.value
                end
                refresh()
            end)
        end
    end)
    ui.treeDropdown:SetPoint("LEFT", treeLabel, "RIGHT", 8, 0)
    Kit.AddTooltip(ui.treeDropdown, L.UPGRADEARROWS_PROFILE, L.UPGRADEARROWS_PROFILE_DESC)

    local bar = CreateFrame("Frame", nil, frame)
    ui.profiles = bar
    bar:SetPoint("TOPLEFT", 10, -85)
    bar:SetPoint("RIGHT", -20, 0)
    bar:SetHeight(28)
    ui.profileDropdown, ui.profileText = newDropdown(bar, 180, function(root)
        root:CreateRadio(L.UPGRADEARROWS_PRIMARY, function() return not selected end, function()
            selected = nil
            refresh()
        end)
        for _, record in ipairs(internal.NamedProfiles()) do
            root:CreateRadio(record.name, function() return selected == record end, function()
                selected = record
                refresh()
            end)
        end
    end)
    ui.profileDropdown:SetPoint("LEFT")
    local button
    button = Kit.NewButton(bar, L.UPGRADEARROWS_MANAGE, 120, function()
        ns.Menus.Open(button, manage)
    end)
    button:SetPoint("LEFT", ui.profileDropdown, "RIGHT", 8, 0)
    Kit.AddTooltip(button, L.UPGRADEARROWS_MANAGE, L.UPGRADEARROWS_MANAGE_DESC)
    ui.gearDropdown = newDropdown(bar, 180, gearChoices, L.UPGRADEARROWS_COMPARE)
    ui.gearDropdown:SetPoint("LEFT", button, "RIGHT", 12, 0)
    Kit.AddTooltip(ui.gearDropdown, L.UPGRADEARROWS_COMPARE, L.UPGRADEARROWS_GEAR_DESC)

    ui.used = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ui.used:SetPoint("TOPLEFT", 10, -118)
    ui.used:SetPoint("RIGHT", -40, 0)
    ui.used:SetJustifyH("LEFT")

    local note = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    note:SetPoint("TOPLEFT", ui.used, "BOTTOMLEFT", 0, -4)
    note:SetPoint("RIGHT", -40, 0)
    note:SetJustifyH("LEFT")
    note:SetText(L.UPGRADEARROWS_PAGE_NOTE)
    ui.note = note

    ui.source = Kit.NewButton(frame, format(L.SETTINGS_CONFLICT_GO, "Forever Leveling BiS"), 210, function()
        ns.OpenSettings("CompatibleAddons", "levelingBiS")
    end)
    ui.source:SetWidth(max(210, ui.source:GetTextWidth() + 40)) -- 40: Blizzard's own padding for it
    ui.source:SetPoint("TOPRIGHT", -12, -116)
    Kit.AddTooltip(ui.source, L.COMPATIBLEADDONS_TITLE, L.COMPATIBLEADDONS_LEVELINGBIS_DESC)

    -- That the arrows are an estimate, a paragraph of its own.
    local guide = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    guide:SetPoint("TOPLEFT", note, "BOTTOMLEFT", 0, -8)
    guide:SetPoint("RIGHT", -40, 0)
    guide:SetJustifyH("LEFT")
    guide:SetText(L.UPGRADEARROWS_PAGE_GUIDE)

    local scroll = Kit.NewScroll(frame)
    scroll:SetPoint("TOPLEFT", guide, "BOTTOMLEFT", -6, -8)
    scroll:SetPoint("BOTTOMRIGHT", -28, 8)
    local width = 560
    ui.content = Kit.NewStack(scroll, width, 2)
    ui.content.stretch = true -- each row as wide as the scroll, which fills the page's room
    scroll:SetScrollChild(ui.content)
    scroll:HookScript("OnSizeChanged", function(_, w)
        ui.content:SetWidth(w)
    end)

    ui.tank = newTankRow(ui.content)
    Kit.AddEntry(ui.content, ui.tank, tankShown, 8)
    for _, group in ipairs(GROUPS) do
        local stats = group[2]
        local header = newHeader(ui.content, group[1])
        Kit.AddEntry(ui.content, header, function()
            for _, stat in ipairs(stats) do
                if rowShown(stat) then
                    return true
                end
            end
            return false
        end, 8)
        local note = NOTES[group[1]]
        if note then
            Kit.AddEntry(ui.content, newNote(ui.content, note), function()
                return rowShown(note[2]) and rowShown(note[3])
            end)
        end
        for _, stat in ipairs(stats) do
            local row = newRow(ui.content, stat)
            ui.rows[stat] = row
            Kit.AddEntry(ui.content, row, function()
                return rowShown(stat)
            end)
        end
    end

    -- Settings hides the page and shows it again as it redraws, all in one frame (GetTime is the
    -- frame's): only opening the page returns to the primary tree.
    local hidden
    frame:HookScript("OnHide", function() hidden = GetTime() end)
    frame:HookScript("OnShow", function()
        if hidden ~= GetTime() then
            editingClass, selected = playerClass(), nil
        end
        refresh()
    end)
    -- Talents moved the character's profile while the page is open (a change of specialization).
    function internal.ProfileChanged()
        if frame:IsVisible() then
            refresh()
        end
    end
    refresh()
end

ns.AddCommand("weights", "", L.UPGRADEARROWS_COMMAND, function()
    ns.OpenPage("ItemMarks", module.key)
end, "ItemMarks")
