-- The general macros Forever++ keeps for the player: made, updated, and marked on the action bars,
-- for any module that writes one (Smart Buff, Health and Mana Macros, and Target Markers' Focus and
-- Mark). A module asks for a writer as its file loads, Wants a macro while it keeps one, and Writes
-- its text whenever that changes. What it stops wanting stays on the player's bars.
--
-- Characters share these macros, so a character updates its own choices when it logs in or anything
-- changes. The game doesn't let addons make or change macros in combat, so a change waits until
-- combat ends, and a mark of ours over each action button holding the macro says when it has
-- nothing to cast (a red X) or is out of date until combat ends (a warning triangle).
--
-- Only a macro whose text is what we last wrote is ever changed. That record is the account's,
-- in ForeverPlusPlusDB.macros.
local _, ns = ...

local ipairs, next, pcall, type, format = ipairs, next, pcall, type, string.format
local InCombatLockdown, GetTime = InCombatLockdown, GetTime
local CreateMacro, EditMacro, GetMacroInfo, GetNumMacros = CreateMacro, EditMacro, GetMacroInfo, GetNumMacros
local GetMacroIndexByName, GetMacroBody, PickupMacro = GetMacroIndexByName, GetMacroBody, PickupMacro

local L = ns.L
local Frames, ActionButtons = ns.Frames, ns.ActionButtons

local Macros = {}
ns.Macros = Macros

---ForeverPlusPlusDB's key for the records.
Macros.KEY = "macros"

-- What's kept of a macro by its name, in two records: `managed`, the text we last wrote or were
-- told to take over; `left`, the text it held (or "" with more than one of the name) when we said
-- we leave it alone, so that's said once and not at every login.
local function record(kind, name)
    local all = ns.db and ns.db[Macros.KEY]
    local list = type(all) == "table" and all[kind]
    return type(list) == "table" and list[name] or nil
end

-- Keeps `text` for a macro in one of the records, or nil to forget it. Nothing empty is saved.
local function remember(kind, name, text)
    if not ns.db or record(kind, name) == text then
        return
    end
    local all = type(ns.db[Macros.KEY]) == "table" and ns.db[Macros.KEY] or {}
    local list = type(all[kind]) == "table" and all[kind] or {}
    list[name] = text
    all[kind] = next(list) ~= nil and list or nil
    ns.db[Macros.KEY] = next(all) ~= nil and all or nil
end

-- Layout 55: the records were the Macros module's own data while it kept every macro.
ns.Migrate(55, function(db)
    local data = type(db.data) == "table" and db.data.Macros
    if type(data) ~= "table" then
        return
    end
    local all = type(db[Macros.KEY]) == "table" and db[Macros.KEY] or {}
    for _, kind in ipairs({ "managed", "left" }) do
        if type(data[kind]) == "table" and next(data[kind]) ~= nil then
            all[kind] = all[kind] or data[kind]
            db[Macros.KEY] = all
        end
        data[kind] = nil
    end
    if next(data) == nil then
        db.data.Macros = nil
    end
end)

---The notice a module that keeps macros shows: the game's rule, not ours, so it's said where the
---player turns macros on. It has no button and is always there, unless `shown` says when.
---@param shown? fun(): boolean
---@return table notice for `module.notice`
function Macros.Notice(shown)
    return { text = L.MACROS_NOTICE, description = L.MACROS_NOTICE_DESC, shown = shown }
end

local ICON = 134400 -- the question mark; #showtooltip shows the spell the macro casts instead
local MARK_SIZE = 18
local NONE_ATLAS, NONE_FILE = "common-icon-redx", "Interface\\Buttons\\UI-GroupLoot-Pass-Up"
local STALE_ATLAS, STALE_FILE = "services-icon-warning", "Interface\\DialogFrame\\DialogAlertIcon"

-- Character macros may not be loaded before the player is in the world (or the game says they
-- changed), and a macro looked up too early would be made twice.
local inWorld = false
local wanted = {} -- macro name -> { module }, a new one for each period it's kept

-- For this long after login, a macro we made before that isn't in the list yet is waited for, not
-- made again: the list may still be loading, and a second one would clash with the first.
local SETTLE = 5
local settledAt -- GetTime() when that's over

-- Only a unique general macro can be managed. Blizzard indexes character macros after
-- MAX_ACCOUNT_MACROS, even when general slots are empty (Blizzard_MacroUI.lua).
-- Rebuild the name index on demand after UPDATE_MACROS, and before any actual edit.
local names
local function lookup(name, refresh)
    if not names or refresh then
        local limits = Constants and Constants.MacroConsts
        if not (limits and limits.MAX_ACCOUNT_MACROS and GetNumMacros and GetMacroInfo) then
            return nil
        end
        local general, character = GetNumMacros()
        if type(general) ~= "number" or type(character) ~= "number" then
            return nil
        end
        local found = {}
        for i = 1, general + character do
            local index = i <= general and i or limits.MAX_ACCOUNT_MACROS + i - general
            local title = GetMacroInfo(index)
            if not title then
                return nil -- incomplete list
            end
            found[title] = i <= general and not found[title] and index or -1
        end
        names = found
    end
    local index = names[name] or 0
    if index < 0 or (GetMacroIndexByName(name) or 0) ~= index then
        return nil
    end
    return index
end

-- A macro's text without what saving can change: the client keeps macros a line at a time, and may
-- give one back after a relog with a line break at its end that we didn't write.
local function clean(body)
    return (body:gsub("\r", ""):gsub("%s+$", ""))
end

-- Whether macro `index` holds `body`.
local function holds(index, body)
    local text = GetMacroBody(index)
    return type(text) == "string" and type(body) == "string" and clean(text) == clean(body)
end

-- Whether a module that's on keeps macro `name`.
local function kept(name)
    local entry = wanted[name]
    return entry ~= nil and entry.module.enabled and true or false
end

---Whether macro `name` is one we keep now and holds what we last wrote. The name or index alone
---cannot establish ownership, so its text is read again each time.
---@param name string
---@return boolean
function Macros.Managed(name)
    if not wanted[name] then
        return false
    end
    local index = lookup(name)
    return index and index > 0 and holds(index, record("managed", name)) or false
end

---Whether macro `name` is ours and holds `body` now.
---@param name string
---@param body string
---@return boolean
function Macros.Holds(name, body)
    return Macros.Managed(name) and record("managed", name) == body
end

local states = {} -- macro name -> "none" or "stale" while its buttons are marked
local saidFailed = false

-- Releases up to 1.10.0 kept no record of the macros they wrote, so without one, a macro that
-- reads exactly as they wrote it is taken over and goes on updating. Any other text is the
-- player's, and a macro we have a record of never comes here, so an edit made since stays. A
-- macro marked `always` comes here with a record too: its text can hold nothing of the player's,
-- and the record can be behind it (the game crashed, or another computer wrote the macro since).
local shipped = {} -- macro name -> fn(body): whether an old release wrote that text
local always = {} -- macro name -> true

---Says how to tell the text releases up to 1.10.0 wrote in macro `name`.
---@param name string
---@param fn fun(body: string): boolean
---@param anyRecord? boolean take the macro over even when our record of it says something else
function Macros.Shipped(name, fn, anyRecord)
    shipped[name], always[name] = fn, anyRecord
end

local function adoptShipped(name, index)
    if index and index > 0 and shipped[name] and (record("managed", name) == nil or always[name]) then
        local body = GetMacroBody(index)
        if type(body) == "string" and shipped[name](clean(body)) then
            remember("managed", name, body)
        end
    end
end

local function setIcon(texture, atlas, file)
    if Frames.HasAtlas(atlas) then
        texture:SetAtlas(atlas)
    else
        texture:SetTexture(file)
    end
end

local marks = ActionButtons.Marks(function(frame)
    frame.none = frame:CreateTexture(nil, "OVERLAY", nil, 2)
    frame.none:SetSize(MARK_SIZE, MARK_SIZE)
    frame.none:SetPoint("CENTER")
    setIcon(frame.none, NONE_ATLAS, NONE_FILE)
    frame.stale = frame:CreateTexture(nil, "OVERLAY", nil, 2)
    frame.stale:SetSize(MARK_SIZE, MARK_SIZE)
    -- Inside the button's corner: past its edge, the next button over draws on top of it.
    frame.stale:SetPoint("TOPRIGHT", -1, -1)
    setIcon(frame.stale, STALE_ATLAS, STALE_FILE)
end)

local function drawMarks()
    if next(wanted) == nil then
        marks.HideAll()
        return
    end
    ActionButtons.Each(function(button)
        -- By name: a macro's slot gives the spell it shows, not its index.
        local kind = ActionButtons.Content(button)
        local name = kind == "macro" and ActionButtons.MacroName(button)
        local state = name and states[name] and Macros.Managed(name) and states[name] or nil
        local frame = state and marks.Get(button) or marks.Find(button)
        if frame then
            frame:SetShown(state ~= nil)
            frame.none:SetShown(state == "none")
            frame.stale:SetShown(state == "stale")
        end
    end)
end

---Whether macros can be made and changed now: the player is in the world and out of combat.
---@return boolean
function Macros.Ready()
    return inWorld and not InCombatLockdown()
end

-- The modules that keep macros, to tell once macros can be made and changed.
local writers = {}

local function tellReady()
    for _, module in ipairs(writers) do
        if module.enabled and module.OnReady then
            module:OnReady()
        end
    end
end

-- The player is in the world, or the game says macros changed: they can be read now, and a missing
-- one waits a little longer.
local function entered()
    if not inWorld then
        inWorld, settledAt = true, GetTime() + SETTLE
        tellReady()
    end
end
local function enteredWorld()
    ns.Off("PLAYER_ENTERING_WORLD", enteredWorld)
    entered()
end
ns.On("PLAYER_ENTERING_WORLD", enteredWorld)

---A writer for the general macros `module` (or a part) keeps, asked for once as its file loads.
---The module's `OnReady`, when it has one, runs when macros can be made and changed at last, for
---it to look at its own again. Its functions:
---- `Want(name)` begins keeping macro `name`, from the module's OnEnable, and `Release(name)` stops,
---  by its OnDisable at the latest. The macro stays: removing a general one would empty slots on
---  other characters.
---- `Write(name, body, icon)` makes it or changes it, `Mark(name, state)` marks its buttons, and
---  `Pickup(name, make)` puts it on the cursor.
---@param module table
---@return table writer also the module's `macros`
function Macros.New(module)
    local writer = {}
    module.macros = writer
    writers[#writers + 1] = module
    local queueMarks = Frames.Coalesce(drawMarks, 0.1, module)
    local settle = Frames.Timer(module)

    local function onMacros()
        names = nil
        entered()
        queueMarks()
    end

    -- Everything that changes what the buttons hold, heard while the module is on.
    local function listen()
        names = nil
        module:On("UPDATE_MACROS", onMacros)
        module:On("ACTIONBAR_SLOT_CHANGED", queueMarks)
        module:On("ACTIONBAR_PAGE_CHANGED", queueMarks)
        module:On("UPDATE_BONUS_ACTIONBAR", queueMarks)
        module:On("PLAYER_REGEN_ENABLED", queueMarks) -- marks wanted in combat, on buttons without one yet
        ActionButtons.Watch(module, queueMarks) -- the controller interface's bars changing page
    end

    ---Begins keeping macro `name`. Nothing is written yet.
    ---@param name string
    function writer.Want(name)
        if not wanted[name] then
            wanted[name] = { module = module }
            listen()
        end
    end

    ---Stops keeping macro `name`, which stays as it is.
    ---@param name string
    function writer.Release(name)
        if wanted[name] then
            wanted[name], states[name] = nil, nil
            remember("left", name, nil)
            drawMarks()
        end
    end

    ---Marks the action buttons holding macro `name`: "none" when it has nothing to cast, "stale" when
    ---it's out of date until combat ends, nil for no mark.
    ---@param name string
    ---@param state? string
    function writer.Mark(name, state)
        if states[name] ~= state then
            states[name] = state
            queueMarks()
        end
    end

    ---Makes the general macro `name` with `body`, or changes it when it holds something else. Only
    ---while `Macros.Ready()`; returns whether the macro holds `body` now.
    ---@param name string
    ---@param body string
    ---@param icon? number its icon when it's made (a file in Interface\\Icons), else the question mark
    ---@return boolean
    function writer.Write(name, body, icon)
        if not Macros.Ready() or not kept(name) then
            return false
        end
        local index = lookup(name)
        adoptShipped(name, index)
        if not index or (index > 0 and not Macros.Managed(name)) then
            local text = index and GetMacroBody(index) or ""
            if record("left", name) ~= text then
                remember("left", name, text)
                Frames.ErrorMessage(format(L.MACROS_CONFLICT, name))
            end
            return false
        end
        remember("left", name, nil)
        if index == 0 then
            local wait = record("managed", name) and settledAt and settledAt - GetTime() or 0
            if wait > 0 then
                settle:Start(wait, function()
                    if module.enabled and module.OnReady then
                        module:OnReady()
                    end
                end)
                return false
            end
            remember("managed", name, nil)
            if lookup(name, true) ~= 0 then
                return false
            end
            local ok, made = pcall(CreateMacro, name, icon or ICON, body)
            if not (ok and made) then
                -- Said once on screen, like the game's own errors, with the game's reason when it gave one.
                if not saidFailed then
                    saidFailed = true
                    local reason = not ok and ns.IsText(made, true) and made or L.MACROS_FULL_REASON
                    Frames.ErrorMessage(format(L.MACROS_FAILED, name, reason))
                end
                return false
            end
            saidFailed = false
            index = lookup(name, true)
            if index ~= made or not index or index <= 0 or not holds(index, body) then
                return false
            end
            remember("managed", name, body)
            queueMarks()
        elseif record("managed", name) ~= body then
            if lookup(name, true) ~= index or not Macros.Managed(name) then
                return false
            end
            local ok = pcall(EditMacro, index, nil, nil, body) -- the icon is the player's to change
            if not ok or not holds(index, body) then
                return false
            end
            remember("managed", name, body)
        end
        return true
    end

    ---Puts macro `name` on the cursor, `make()` writing it first. It's also the explicit way to take
    ---over one the player edited, which asks; the answer never applies to a different text, profile, or
    ---character macro.
    ---@param name string
    ---@param make fun()
    function writer.Pickup(name, make)
        if InCombatLockdown() then
            Frames.ErrorMessage(L.MACROS_IN_COMBAT)
            return
        end
        if not kept(name) then
            Frames.ErrorMessage(format(L.MACROS_MISSING, name))
            return
        end
        inWorld, settledAt = true, nil
        local index = lookup(name, true)
        adoptShipped(name, index)
        local function refresh()
            saidFailed = false
            make()
            if Macros.Managed(name) then
                PickupMacro(GetMacroIndexByName(name))
            elseif not saidFailed then
                Frames.ErrorMessage(format(L.MACROS_MISSING, name))
            end
        end
        if not index then
            Frames.ErrorMessage(format(L.MACROS_CONFLICT, name))
        elseif index > 0 and not Macros.Managed(name) then
            local body, profile, token = GetMacroBody(index), ns.Store.profile, wanted[name]
            -- Confirm normally falls back to immediate acceptance without a popup. Never do
            -- that for a macro we didn't write.
            if type(body) == "string" and StaticPopupDialogs and StaticPopup_Show then
                ns.Confirm("ADOPT_MACRO", L.MACROS_ADOPT, function()
                    if kept(name) and wanted[name] == token and ns.Store.profile == profile and Macros.Ready()
                        and lookup(name, true) == index and GetMacroBody(index) == body then
                        remember("managed", name, body)
                        refresh()
                    end
                end, name)
            end
        else
            refresh()
        end
    end

    return writer
end
