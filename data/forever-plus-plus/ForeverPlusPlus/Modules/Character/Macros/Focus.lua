-- Focus and Mark: a macro that marks with the marker its Marker dropdown picks. With a living target
-- it focuses and marks it: both lines check the target, so a failed focus never puts a marker on an
-- old focus. With no target it takes the focus's marker off and clears the focus, as the game's own
-- Focus Target key clears it; a dead target changes nothing. Its key in Key Bindings does the same
-- without the macro on a bar, and with Key Only no macro is made at all.
local _, ns = ...

local L = ns.L
local internal = ns.modules.Macros.internal
local name = L.MACROS_FOCUS_MACRO
local choices = {}
local bodies = {}
-- Hunter's Mark's icon. The markers' own art isn't in Interface\Icons, where a macro's icon has to
-- be, and a macro given it has no icon at all (a player's report, 2026-12-23).
local ICON = 132212
local BODY = "/focus [@target,exists,nodead]\n/tm [@target,exists,nodead] !%s; [@target,exists]; [@focus,exists] 0"
    .. "\n/clearfocus [@target,noexists]"
for i = 1, 8 do
    local key = tostring(i)
    local icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. key
    bodies[key] = BODY:format(key)
    choices[#choices + 1] = { key, "|T" .. icon .. ":16|t " .. (_G["RAID_TARGET_" .. key] or key) }
end

local module = ns.modules.Macros:NewPart({
    key = "focusMark", name = L.MACROS_FOCUS, description = L.MACROS_FOCUS_DESC,
    section = L.MACROS_FOCUS, added = "2.0.0",
}, {
    focusMark = false,
    focusMarker = "8", -- the marker's number, "1" to "8"
    focusMarkKeyOnly = false, -- the key alone: no macro is made or changed
})

module:AddOptions({
    {
        key = "focusMarker", name = L.MACROS_FOCUS_MARKER, description = L.MACROS_FOCUS_MARKER_DESC,
        choices = choices, prepare = true, added = "2.0.0",
    },
    {
        key = "focusMarkKeyOnly", name = L.MACROS_FOCUS_KEY_ONLY,
        description = L.MACROS_FOCUS_KEY_ONLY_DESC, prepare = true, added = "2.0.0",
    },
})

-- Layout 53: the part was a dropdown with an Off in 2.0.0's test builds. Never in a release, but
-- its testers keep the marker they picked.
ns.Store.Move(53, function(root)
    ns.Store.ChoiceToCheckbox(root, "Macros", "focusMark", "focusMarker")
end)

local KEY_BUTTON = "ForeverPlusPlusFocusMarkButton"
local BINDING = "CLICK " .. KEY_BUTTON .. ":LeftButton"
_G["BINDING_NAME_" .. BINDING] = L.MACROS_FOCUS
module.keys = { { binding = BINDING, name = L.MACROS_FOCUS } }
local keyButton

-- Out of combat only: the button is secure. It acts on one edge of the key (ActionButtonUseKeyDown).
local function arm(text)
    if not keyButton then
        keyButton = CreateFrame("Button", KEY_BUTTON, UIParent, "SecureActionButtonTemplate")
        keyButton:Hide() -- only the binding clicks it
        keyButton:RegisterForClicks("AnyUp", "AnyDown")
        keyButton:SetAttribute("type", "macro")
    end
    keyButton:SetAttribute("macrotext", text)
end

local function disarm()
    if keyButton and not module.enabled then
        keyButton:SetAttribute("macrotext", nil)
    end
end

local function refresh()
    local body = bodies[module.db.focusMarker]
    if not body then
        return
    end
    -- Forever's /tm keeps a matching marker in place with ! before the number.
    if internal.Ready() then
        arm(body)
        if not module.db.focusMarkKeyOnly then
            internal.Write(name, body, ICON)
        end
        internal.Mark(name, nil)
    elseif module.db.focusMarkKeyOnly then
        return
    elseif InCombatLockdown() then
        internal.Mark(name, not internal.Holds(name, body) and "stale" or nil)
    end
end

local queue = ns.Frames.Coalesce(refresh, 0, module)

function module:OnEnable()
    if not self.db.focusMarkKeyOnly then
        internal.Want(name)
    end
    self:On("UPDATE_MACROS", queue)
    self:On("PLAYER_REGEN_ENABLED", queue)
    queue()
end

function module:OnReady()
    queue()
end

function module:OnOptionChanged(key)
    if key == "focusMarkKeyOnly" and self.enabled then
        if self.db.focusMarkKeyOnly then
            internal.Release(name)
        else
            internal.Want(name)
        end
    end
    queue()
end

function module:OnDisable()
    internal.Release(name)
    ns.AfterCombat(disarm)
end

-- For the Minimap Button's Focus Marker submenu, while Smart Macros is on: Off and each marker, as
-- value and text, the picked one, and picking one. A marker turns the part on, Off turns it off.
local menu = { { "off", L.SETTINGS_STATE_OFF } }
for i, choice in ipairs(choices) do
    menu[i + 1] = choice
end
internal.focusMarker = {
    choices = menu,
    Picked = function() return module.db.focusMark and module.db.focusMarker or "off" end,
    Pick = function(value)
        if value ~= "off" then
            ns.SetOption("Macros", "focusMarker", value)
        end
        ns.PartControl(ns.modules.Macros, "focusMark").Set(value ~= "off")
    end,
}

module.actions = {
    { name = name, button = L.MACROS_PICKUP_BUTTON, description = L.MACROS_FOCUS_PICKUP_DESC,
        shown = function(db) return not db.focusMarkKeyOnly end,
        fn = function() internal.Pickup(name, refresh) end },
}
