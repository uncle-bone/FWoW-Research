-- The Key Bindings page: every key of the addon's in one list, laid out as Blizzard's own Key
-- Bindings is, with both keys of each on a button to set right there. Those that work now come
-- first; under them, the keys of modules and parts that are off, with a Turn On button where the
-- keys would be, and those that wait for an option, with a link to it. The line at the bottom says
-- what's being bound and how it went, as Blizzard's does.
--
-- It's a tab of our window, and what the Key Bindings link opens in Blizzard's panel, which has no
-- room for another tab (Page.lua's EXTRAS). Unlike the window's other pages it's made once: its
-- columns are placed again whenever its frame changes size, so it fits while the window's dragged.
local _, ns = ...

local ipairs, format, max, min, floor = ipairs, string.format, math.max, math.min, math.floor
local CreateFrame = CreateFrame
local L = ns.L
local S = ns.SettingsUI
local Kit = ns.SettingsKit
local Model = ns.SettingsModel
local Bindings = ns.Bindings

local ROW, ROW_TALL = 28, 36 -- a row, and one with its module's name under the key's
local GAP = 16 -- over the keys that don't work now
local KEY_GAP, NAME_GAP = 8, 16 -- between the two keys, and after the names and the modules
local KEY_MIN, KEY_MAX, KEY_SHARE = 110, 200, 0.19 -- a key's button: its least and most, and its share of a row
local NAME_SHARE, MODULE_SHARE = 0.31, 0.23 -- the columns of a row with room to spare
local TITLE, HEADER = 38, 24 -- the title's line, down to the divider, and the columns' names
local STATUS = 40 -- the line at the bottom, up to two lines of text

-- A line of text that doesn't wrap: cut short where it doesn't fit.
local function newText(parent, font, justify)
    local text = parent:CreateFontString(nil, "OVERLAY", font)
    text:SetJustifyH(justify or "LEFT")
    text:SetWordWrap(false)
    return text
end

---Draws the page in `frame` and keeps it fitted to the frame's size.
---@param frame table
---@param shape { left: number, right: number, top: number, open: fun(name: string, partKey: string?, key: string) } the page's margins, and what opens a key's row on its module's page
function S.BuildKeys(frame, shape)
    -- The title, and where the game has the same keys.
    local title = newText(frame, "GameFontHighlightHuge")
    title:SetPoint("TOPLEFT", shape.left, -(shape.top + 6))
    title:SetText(L.SETTINGS_KEYS)
    local note = newText(frame, "GameFontDisable", "RIGHT")
    note:SetText(L.SETTINGS_KEYS_SAME)
    note:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -shape.right, -(shape.top + 28))
    note:SetPoint("LEFT", title, "RIGHT", 24, 0)
    local divider = frame:CreateTexture(nil, "ARTWORK")
    if ns.Frames.HasAtlas(Kit.ART.divider) then
        divider:SetAtlas(Kit.ART.divider, true)
    else
        local gold = NORMAL_FONT_COLOR
        divider:SetColorTexture(gold.r, gold.g, gold.b, 0.25)
        divider:SetHeight(1)
    end
    divider:SetPoint("TOPLEFT", shape.left, -(shape.top + TITLE))
    divider:SetPoint("TOPRIGHT", -shape.right, -(shape.top + TITLE))

    -- The columns' names, over the list, so they stay as it scrolls.
    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT", shape.left, -(shape.top + TITLE + 4))
    header:SetPoint("TOPRIGHT", -shape.right, -(shape.top + TITLE + 4))
    header:SetHeight(HEADER)
    local heads = {}
    for i, text in ipairs({ L.SETTINGS_KEY_COMMAND, L.SETTINGS_KEY_MODULE, L.SETTINGS_KEY_FIRST,
        L.SETTINGS_KEY_SECOND }) do
        heads[i] = newText(header, "GameFontDisable", i > 2 and "CENTER" or "LEFT")
        heads[i]:SetText(text)
    end

    -- What's being bound and how it went; with nothing to say, how to set a key.
    local status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    status:SetPoint("BOTTOMLEFT", shape.left, 6)
    status:SetPoint("BOTTOMRIGHT", -shape.right, 6)
    status:SetHeight(STATUS - 10)
    status:SetJustifyH("CENTER")
    status:SetJustifyV("MIDDLE")
    local function say(text, bad)
        status:SetText(text or L.SETTINGS_KEY_DESC)
        status:SetTextColor((bad and RED_FONT_COLOR or text and HIGHLIGHT_FONT_COLOR or DISABLED_FONT_COLOR):GetRGB())
    end

    -- A faint line over it, where a list too long for the page is cut.
    local rule = frame:CreateTexture(nil, "ARTWORK")
    rule:SetColorTexture(1, 1, 1, 0.15)
    rule:SetHeight(1)
    rule:SetPoint("BOTTOMLEFT", shape.left, STATUS - 2)
    rule:SetPoint("BOTTOMRIGHT", -shape.right, STATUS - 2)

    local scroll = Kit.NewScroll(frame, true)
    scroll:SetPoint("TOPLEFT", shape.left, -(shape.top + TITLE + 4 + HEADER))
    scroll:SetPoint("BOTTOMRIGHT", -shape.right, STATUS)
    local list = Kit.NewStack(scroll, 1, 0)
    list.stretch, list.bottom = true, 6
    scroll:SetScrollChild(list)

    local rows = {} -- in the order they're listed
    local byBinding = {}

    local function newRow(key)
        local entry = key.entry
        local row = CreateFrame("Frame", nil, list)
        row:EnableMouse(true)
        row.key = key
        local function on()
            return Model.KeyOn(key.module, entry)
        end
        row.name = newText(row, "GameFontNormal")
        row.name:SetText(entry.name)
        row.module = newText(row, "GameFontDisable")
        row.module:SetText(key.module.title or key.name)
        row.first = S.newKeyButton(row, entry, 1, KEY_MIN, on, scroll, say)
        row.second = S.newKeyButton(row, entry, 2, KEY_MIN, on, scroll, say)
        -- In the keys' place while it doesn't work.
        row.turnOn = Kit.NewButton(row, L.SETTINGS_TURN_ON, KEY_MIN, function()
            Model.TurnOnKey(key)
        end)
        row.open = Kit.NewLink(row, L.SETTINGS_OPEN, function()
            shape.open(key.name, entry.part, entry.binding)
        end)
        row.why = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        row.why:SetJustifyH("CENTER")

        local _, follow = Kit.AddHoverWash(row, 0)
        local describe = S.keyDescription(entry)
        local function tooltip(owner, slot)
            local text = Model.KeyState(key.module, entry) == "off" and format(L.SETTINGS_KEY_OFF, key.owner)
                or type(describe) == "function" and describe() or describe
            -- The key itself too, which a narrow button may cut short.
            local bound = slot and Bindings.Text(entry.binding, slot)
            Kit.ShowTooltip(owner, bound and format("%s (%s)", entry.name, bound) or entry.name,
                format("%s\n\n%s", ns.Colors.Gray(key.module.title or key.name), text))
        end
        for i, each in ipairs({ row, row.first, row.second, row.turnOn, row.open }) do
            if each ~= row then
                follow(each)
            end
            each:HookScript("OnEnter", function(self) tooltip(self, (i == 2 or i == 3) and i - 1 or nil) end)
            each:HookScript("OnLeave", Kit.HideTooltip)
        end

        -- Shows what it has now: its keys, or what's in the way of them.
        function row.paint()
            local state = Model.KeyState(key.module, entry)
            local live = state == "on"
            row.name:SetFontObject(live and "GameFontNormal" or "GameFontDisable")
            row.first:SetShown(live)
            row.second:SetShown(live)
            row.turnOn:SetShown(state == "off")
            row.open:SetShown(state == "needs")
            row.why:SetShown(not live)
            row.why:SetText(state == "off" and format(L.SETTINGS_KEY_OFF, key.owner) or entry.needs or "")
            row.first.paint()
            row.second.paint()
        end
        return row
    end

    -- The widest of the rows' names and modules, for the columns.
    local widestName, widestModule = 0, 0
    for i, key in ipairs(Model.Keys()) do
        local row = newRow(key)
        rows[i] = row
        byBinding[key.entry.binding] = row
        widestName = max(widestName, ns.Text.Width(row.name))
        widestModule = max(widestModule, ns.Text.Width(row.module))
    end
    widestModule = max(widestModule, ns.Text.Width(heads[2]))

    -- Puts the columns where the frame's width has them. Side by side with room to spare; closer
    -- together with less; and where the module's own column doesn't fit, its name goes under the
    -- key's in small letters.
    local laid
    local function place()
        local wide = floor(frame:GetWidth() - shape.left - shape.right)
        if wide <= 0 or wide == laid then
            return
        end
        laid = wide
        local keyWide = max(KEY_MIN, min(KEY_MAX, floor(wide * KEY_SHARE)))
        local room = wide - keyWide * 2 - KEY_GAP - 4 -- what the names and the modules share
        local name, module = widestName + 4 + NAME_GAP, widestModule + NAME_GAP
        local stacked = name + module > room
        if stacked then
            name = room
        else
            name = max(name, min(floor(wide * NAME_SHARE), room - module))
            module = max(module, min(floor(wide * MODULE_SHARE), room - name))
        end
        local first = stacked and room or name + module
        local second = first + keyWide + KEY_GAP
        list:SetWidth(wide)
        for _, row in ipairs(rows) do
            row:SetSize(wide, stacked and ROW_TALL or ROW)
            row.name:ClearAllPoints()
            row.module:ClearAllPoints()
            row.name:SetWidth(name - NAME_GAP)
            row.module:SetFontObject(stacked and "GameFontDisableSmall" or "GameFontDisable")
            if stacked then
                row.name:SetPoint("BOTTOMLEFT", row, "LEFT", 4, 0)
                row.module:SetPoint("TOPLEFT", row, "LEFT", 4, -2)
                row.module:SetWidth(name - NAME_GAP)
            else
                row.name:SetPoint("LEFT", 4, 0)
                row.module:SetPoint("LEFT", name, 0)
                row.module:SetWidth(module - NAME_GAP)
            end
            row.first.SetRoom(keyWide)
            row.first:SetPoint("LEFT", first, 0)
            row.second.SetRoom(keyWide)
            row.second:SetPoint("LEFT", second, 0)
            row.turnOn:SetWidth(keyWide)
            row.turnOn:SetPoint("LEFT", first, 0)
            row.open:SetPoint("CENTER", row, "LEFT", first + floor(keyWide / 2), 0)
            row.why:SetPoint("LEFT", second, 0)
            row.why:SetSize(keyWide, stacked and ROW_TALL or ROW) -- three lines, or two
        end
        for i, at in ipairs({ 4, name, first, second }) do
            heads[i]:SetPoint("LEFT", at, 0)
        end
        heads[1]:SetWidth(name - NAME_GAP)
        heads[2]:SetShown(not stacked)
        heads[2]:SetWidth(stacked and 1 or module - NAME_GAP)
        heads[3]:SetWidth(keyWide)
        heads[4]:SetWidth(keyWide)
        Kit.Layout(list)
        scroll:SetVerticalScroll(min(scroll:GetVerticalScroll(), max(list:GetHeight() - scroll:GetHeight(), 0)))
    end

    -- Lists the rows as things are now: the keys that work, then the rest. Only as the page opens,
    -- so a row the player turns on stays under the mouse.
    local function order()
        list.entries = {}
        local rest = false
        for _, key in ipairs(Model.Keys()) do
            local row = byBinding[key.entry.binding]
            local gap
            if not rest and Model.KeyState(key.module, key.entry) ~= "on" then
                rest, gap = true, GAP
            end
            if row then
                Kit.AddEntry(list, row, nil, gap)
            end
        end
    end
    local function open()
        for _, row in ipairs(rows) do
            row.paint()
        end
        order()
        laid = nil
        place()
        say(nil)
    end

    -- Follows its modules being turned on and off, and the game's bindings (S.followKeys).
    local followed = {}
    for _, row in ipairs(rows) do
        local name = row.key.name
        if not followed[name] then
            followed[name] = true
            S.bind(name, function()
                if not frame:IsVisible() then
                    return -- its OnShow draws it
                end
                for _, each in ipairs(rows) do
                    if each.key.name == name then
                        each.paint()
                    end
                end
            end, true)
        end
    end
    frame:HookScript("OnSizeChanged", place)
    frame:HookScript("OnShow", open)
    frame:HookScript("OnHide", Bindings.Stop)
    open() -- built from its first OnShow, so shown now
end
