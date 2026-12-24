-- Setting the addon's own keys from Settings: what a key in Bindings.xml is bound to, waiting for
-- the player to press a new one, and saving it. The keys are the game's own bindings, the same ones
-- its Key Bindings list shows under Forever++, so nothing of them is saved here, and they stay with
-- the account or the character as the player set there (GetCurrentBindingSet).
--
-- It does what Blizzard's KeybindListener does (Blizzard_Settings_Shared/Blizzard_Keybindings.lua,
-- `forever` branch) without calling it: that frame keeps what it's waiting for on itself, so our
-- call would leave it tainted for the player's next key there. One difference: a key something else
-- uses is never taken without asking (`Bindings.UsedBy`, which Settings asks about).
--
-- A module says which keys are its own with `module.keys` (docs/settings.md).
-- The game refuses an addon's SetBinding in combat, so nothing here runs then.
local _, ns = ...

local _G, type, CreateFrame, InCombatLockdown = _G, type, CreateFrame, InCombatLockdown
local GetBindingKey, GetBindingText, GetBindingAction = GetBindingKey, GetBindingText, GetBindingAction
local SetBinding, SaveBindings, GetCurrentBindingSet = SetBinding, SaveBindings, GetCurrentBindingSet

local Bindings = {}
ns.Bindings = Bindings

-- The set of keys a binding is in: nil for the usual one, which every key of ours is in. Asked as
-- Blizzard asks it. Probe: C_KeyBindings is Mainline's.
local function contextOf(binding)
    local C_KeyBindings = _G.C_KeyBindings
    return C_KeyBindings and C_KeyBindings.GetBindingContextForAction
        and C_KeyBindings.GetBindingContextForAction(binding) or nil
end

---The first key bound to `binding`, as the game writes it ("SHIFT-F" as "Shift-F"), or nil.
---@param binding string a binding's name in Bindings.xml
---@return string?
function Bindings.Text(binding)
    local key = GetBindingKey(binding)
    return key and (GetBindingText(key) or key) or nil
end

---What else `key` is bound to, by its name in Key Bindings, or nil when it's free or already
---`binding`'s.
---@param key string as the game stores it ("SHIFT-F")
---@param binding string
---@return string?
function Bindings.UsedBy(key, binding)
    local action = GetBindingAction(key, nil, contextOf(binding))
    if not action or action == "" or action == binding then
        return nil
    end
    local name = _G["BINDING_NAME_" .. action]
    return type(name) == "string" and name or action
end

---Binds `key` to `binding` in place of its first key, and saves it. A second key the player gave
---it in Key Bindings stays, and whatever else had `key` loses it. When the game refuses the key
---(the mouse wheel, for a key that's held), everything is put back.
---@param binding string
---@param key string
---@return boolean set false in combat, or for a key the game refuses
function Bindings.Set(binding, key)
    if InCombatLockdown() then
        return false
    end
    local context = contextOf(binding)
    local had = GetBindingAction(key, nil, context)
    local first, second = GetBindingKey(binding, nil, context)
    -- Cleared first and bound again in order, since the game lists keys in the order they're bound.
    local function clear(each)
        if each then
            SetBinding(each, nil, context)
        end
    end
    clear(first)
    clear(second)
    local set = SetBinding(key, binding, context) and true or false
    if not set then
        if had and had ~= "" and had ~= binding then
            SetBinding(key, had, context)
        end
        if first then
            SetBinding(first, binding, context)
        end
    end
    if second and not (set and second == key) then
        SetBinding(second, binding, context)
    end
    SaveBindings(GetCurrentBindingSet())
    return set
end

---Takes the first key off `binding`, and saves it. A second one becomes the first.
---@param binding string
---@return boolean cleared false in combat, or with no key bound
function Bindings.Clear(binding)
    local context = contextOf(binding)
    local key = GetBindingKey(binding, nil, context)
    if not key or InCombatLockdown() then
        return false
    end
    SetBinding(key, nil, context)
    SaveBindings(GetCurrentBindingSet())
    return true
end

-- Waiting for a key -----------------------------------------------------------------------------
-- A clear frame over the whole screen while it waits, so every key and mouse button comes to it and
-- nothing under it is clicked. Escape, a left or right click, and combat stop the wait.

local catcher
local waiting -- { binding, onKey, onStop } while it waits

---The binding a key is being waited for, or nil.
---@return string?
function Bindings.Waiting()
    return waiting and waiting.binding
end

---Stops waiting, with nothing bound.
function Bindings.Stop()
    local was = waiting
    if not was then
        return
    end
    waiting = nil
    ns.Off("PLAYER_REGEN_DISABLED", Bindings.Stop)
    catcher:Hide()
    was.onStop()
end

-- A key or mouse button, as the script names it. A modifier alone waits for the key it's held with.
local function take(input)
    -- The screenshot key still takes one, as it does while Blizzard's list waits.
    if _G.GetBindingFromClick and _G.GetBindingFromClick(input) == "SCREENSHOT" then
        _G.Screenshot()
        return
    end
    if input == "ESCAPE" then
        Bindings.Stop()
        return
    end
    local key = _G.GetConvertedKeyOrButton(input)
    if not waiting or _G.IsKeyPressIgnoredForBinding(key) then
        return
    end
    local onKey = waiting.onKey
    key = _G.CreateKeyChordStringUsingMetaKeyState(key)
    Bindings.Stop()
    onKey(key)
end

local function makeCatcher()
    local frame = CreateFrame("Frame", nil, UIParent)
    frame:Hide()
    frame:SetAllPoints()
    frame:SetFrameStrata("FULLSCREEN_DIALOG") -- over both places Settings is drawn
    frame:EnableMouse(true)
    frame:EnableMouseWheel(true)
    frame:EnableKeyboard(true)
    frame:SetScript("OnKeyDown", function(_, key) take(key) end)
    frame:SetScript("OnMouseWheel", function(_, delta)
        take(delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN")
    end)
    -- On the way up, so the release doesn't reach what's under it.
    frame:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" or button == "RightButton" then
            Bindings.Stop()
        else
            take(button)
        end
    end)
    if frame.EnableGamePadButton then
        frame:EnableGamePadButton(true)
        frame:SetScript("OnGamePadButtonDown", function(_, button) take(button) end)
    end
    return frame
end

---Waits for the player to press a key for `binding`: `onStop()` once the wait ends, however it
---does, then `onKey(key)` with the key as the game stores it ("SHIFT-F"), unless it was stopped.
---Binds nothing by itself. A wait for another binding stops first.
---@param binding string
---@param onKey fun(key: string)
---@param onStop fun()
---@return boolean started false in combat
function Bindings.Wait(binding, onKey, onStop)
    Bindings.Stop()
    if InCombatLockdown() then
        return false
    end
    catcher = catcher or makeCatcher()
    waiting = { binding = binding, onKey = onKey, onStop = onStop }
    ns.On("PLAYER_REGEN_DISABLED", Bindings.Stop)
    catcher:Show()
    return true
end
