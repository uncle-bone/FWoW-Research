-- Macros: Smart Buff, Health and Mana, and Focus and Mark each maintain general macros.
-- Turning a part off leaves its macros on the player's bars. Characters share these macros,
-- so a character updates its own choices when it logs in or anything changes.
-- The game doesn't let addons make or change macros in combat, so a
-- change waits until combat ends, and a mark of ours over each action button holding the macro
-- says when it has nothing to cast (a red X) or is out of date until combat ends (a warning
-- triangle).
local _, ns = ...

local ipairs, pcall, format = ipairs, pcall, string.format
local InCombatLockdown, GetTime = InCombatLockdown, GetTime
local CreateMacro, EditMacro, GetMacroInfo, GetNumMacros = CreateMacro, EditMacro, GetMacroInfo, GetNumMacros
local GetMacroIndexByName, GetMacroBody, PickupMacro = GetMacroIndexByName, GetMacroBody, PickupMacro

local L = ns.L
local Frames, ActionButtons = ns.Frames, ns.ActionButtons

local module = ns.NewModule("Macros", L.MACROS_DESC, {
    enabled = false,
    managed = {}, -- general macro name -> last body written or explicitly adopted, account-wide
    -- General macro name -> the text it held (or "" with more than one of the name) when we said
    -- we leave it alone, so that's said once and not at every login.
    left = {},
})
module.title = L.SMARTMACROS_TITLE
module.group = "character"
module.presets = { developer = { enabled = true } }
module.added = "1.0.0-beta.1"
module.options = {} -- each part adds its section
module.actions = {} -- and its Pick Up button
-- The game's rule, not ours, so say it where the player turns macros on; a notice with no button,
-- always shown.
module.notice = {
    text = L.MACROS_NOTICE,
    description = L.MACROS_NOTICE_DESC,
}
module.internal = {}
local internal = module.internal

local ICON = 134400 -- the question mark; #showtooltip shows the spell the macro casts instead
local MARK_SIZE = 18
local NONE_ATLAS, NONE_FILE = "common-icon-redx", "Interface\\Buttons\\UI-GroupLoot-Pass-Up"
local STALE_ATLAS, STALE_FILE = "services-icon-warning", "Interface\\DialogFrame\\DialogAlertIcon"

-- Character macros may not be loaded before the player is in the world (or the game says they
-- changed), and a macro looked up too early would be made twice.
local inWorld = false
local wanted = {} -- macro name -> token for this period of maintenance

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

-- The name or index alone cannot establish ownership. Always re-read the body.
function internal.Managed(name)
    if not wanted[name] then
        return false
    end
    local index = lookup(name)
    return index and index > 0 and holds(index, module.db.managed[name]) or false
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
function internal.Shipped(name, fn, anyRecord)
    shipped[name], always[name] = fn, anyRecord
end

local function adoptShipped(name, index)
    local managed = module.db.managed
    if index and index > 0 and shipped[name] and (managed[name] == nil or always[name]) then
        local body = GetMacroBody(index)
        if type(body) == "string" and shipped[name](clean(body)) then
            managed[name] = body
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
    if not module.enabled then
        return
    end
    ActionButtons.Each(function(button)
        -- By name: a macro's slot gives the spell it shows, not its index.
        local kind = ActionButtons.Content(button)
        local name = kind == "macro" and ActionButtons.MacroName(button)
        local state = name and states[name] and internal.Managed(name) and states[name] or nil
        local frame = state and marks.Get(button) or marks.Find(button)
        if frame then
            frame:SetShown(state ~= nil)
            frame.none:SetShown(state == "none")
            frame.stale:SetShown(state == "stale")
        end
    end)
end

local queueMarks = Frames.Coalesce(drawMarks, 0.1, module)

---Whether macros can be made and changed now: the player is in the world and out of combat.
---@return boolean
function internal.Ready()
    return inWorld and not InCombatLockdown()
end

-- Tells the parts that are on to look at their macros again.
local function partsReady()
    for _, part in ipairs(module.parts or {}) do
        if part.enabled and part.OnReady then
            part:OnReady()
        end
    end
end

local settle = Frames.Timer(module)

---Makes the general macro `name` with `body`, or changes it when it holds something else. Only
---while `internal.Ready()`; returns whether the macro holds `body` now.
---@param name string
---@param body string
---@param icon? number its icon when it's made (a file in Interface\\Icons), else the question mark
---@return boolean
function internal.Write(name, body, icon)
    if not internal.Ready() then
        return false
    end
    if not module.enabled or not wanted[name] then
        return false
    end
    local index = lookup(name)
    local managed = module.db.managed
    adoptShipped(name, index)
    if not index or (index > 0 and not internal.Managed(name)) then
        local text = index and GetMacroBody(index) or ""
        if module.db.left[name] ~= text then
            module.db.left[name] = text
            Frames.ErrorMessage(format(L.MACROS_CONFLICT, name))
        end
        return false
    end
    module.db.left[name] = nil
    if index == 0 then
        local wait = managed[name] and settledAt and settledAt - GetTime() or 0
        if wait > 0 then
            settle:Start(wait, partsReady)
            return false
        end
        managed[name] = nil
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
        managed[name] = body
        queueMarks()
    elseif managed[name] ~= body then
        if lookup(name, true) ~= index or not internal.Managed(name) then
            return false
        end
        local ok = pcall(EditMacro, index, nil, nil, body) -- the icon is the player's to change
        if not ok or not holds(index, body) then
            return false
        end
        managed[name] = body
    end
    return true
end

function internal.Holds(name, body)
    return internal.Managed(name) and module.db.managed[name] == body
end

function internal.Want(name)
    wanted[name] = wanted[name] or {}
end

-- Off only stops maintenance. Removing a general macro would empty slots on other characters.
function internal.Release(name)
    wanted[name], states[name] = nil, nil
    module.db.left[name] = nil
    queueMarks()
end

---Marks the action buttons holding macro `name`: "none" when it has nothing to cast, "stale" when
---it's out of date until combat ends, nil for no mark.
---@param name string
---@param state? string
function internal.Mark(name, state)
    if states[name] ~= state then
        states[name] = state
        queueMarks()
    end
end

-- Pick Up is also the explicit way to adopt an edited general macro.
-- The confirmation never applies to a different body, profile or character macro.
function internal.Pickup(name, make)
    if InCombatLockdown() then
        Frames.ErrorMessage(L.MACROS_IN_COMBAT)
        return
    end
    if not module.enabled or not wanted[name] then
        Frames.ErrorMessage(format(L.MACROS_MISSING, name))
        return
    end
    inWorld, settledAt = true, nil
    local index = lookup(name, true)
    adoptShipped(name, index)
    local function refresh()
        saidFailed = false
        make()
        if internal.Managed(name) then
            PickupMacro(GetMacroIndexByName(name))
        elseif not saidFailed then
            Frames.ErrorMessage(format(L.MACROS_MISSING, name))
        end
    end
    if not index then
        Frames.ErrorMessage(format(L.MACROS_CONFLICT, name))
    elseif index > 0 and not internal.Managed(name) then
        local body, profile, token = GetMacroBody(index), ns.Store.profile, wanted[name]
        -- Confirm normally falls back to immediate acceptance without a popup. Never do
        -- that for a macro we didn't write.
        if type(body) == "string" and StaticPopupDialogs and StaticPopup_Show then
            ns.Confirm("ADOPT_MACRO", L.MACROS_ADOPT, function()
                if module.enabled and wanted[name] == token and ns.Store.profile == profile and internal.Ready()
                    and lookup(name, true) == index and GetMacroBody(index) == body then
                    module.db.managed[name] = body
                    refresh()
                end
            end, name)
        end
    else
        refresh()
    end
end

function module:OnLoad()
    local function entered()
        ns.Off("PLAYER_ENTERING_WORLD", entered)
        ns.Off("UPDATE_MACROS", entered)
        inWorld, settledAt = true, GetTime() + SETTLE
        partsReady()
    end
    ns.On("PLAYER_ENTERING_WORLD", entered)
    ns.On("UPDATE_MACROS", entered)
end

function module:OnEnable()
    self:On("ACTIONBAR_SLOT_CHANGED", queueMarks)
    self:On("ACTIONBAR_PAGE_CHANGED", queueMarks)
    self:On("UPDATE_BONUS_ACTIONBAR", queueMarks)
    names = nil
    self:On("UPDATE_MACROS", function()
        names = nil
        queueMarks()
    end)
    ActionButtons.Watch(self, queueMarks) -- the controller interface's bars changing page
    self:On("PLAYER_REGEN_ENABLED", queueMarks) -- marks wanted in combat, on buttons without one yet
    ns.Providers.Set("focusMarker", internal.focusMarker)
    queueMarks()
end

function module:OnDisable()
    ns.Providers.Set("focusMarker", nil)
    marks.HideAll()
end
