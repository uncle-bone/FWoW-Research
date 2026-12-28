-- Action Bars' Hide Macro Names: the macro's name Blizzard writes across the bottom of a button
-- holding one, its Name font string (ActionBarActionButtonMixin:Update writes it from
-- C_ActionBar.GetActionText; nothing of Blizzard's sets its alpha, shows, or hides it:
-- Blizzard_ActionBar's ActionButton.lua and Mainline/ActionButtonTemplate.xml on the forever
-- branch, read 2026-12-06). It's faded out with its alpha, which isn't protected, so this works in
-- combat too, and its alpha goes back when this turns off. Its text is left as Blizzard writes it.
-- Edit Mode has no setting for it (EditModeSettingDisplayInfo.lua, same branch).
--
-- New in 2.0.0. In its test builds it was an option of Keybind Text's, so layout 55 leaves it off
-- where that part was.
local _, ns = ...

local ipairs, setmetatable = ipairs, setmetatable

local L = ns.L
local ActionButtons = ns.ActionButtons

local module = ns.modules.ActionBars:NewPart({
    key = "hideMacroNames", name = L.MACRONAMES_TITLE, description = L.MACRONAMES_DESC,
    added = "2.0.0",
}, {
    hideMacroNames = false,
})
ns.Store.MovePart(55, { from = "ActionBars", to = "ActionBars", part = "hideMacroNames", default = false,
    under = { part = "keybindText", default = false, presets = { developer = true } } })

local hiddenNames = setmetatable({}, { __mode = "k" }) -- a button's Name -> its alpha before we hid it

-- A button's macro name hidden, or back while the part is off.
local function syncName(button)
    local name = button.Name
    if not (name and name.SetAlpha) then
        return
    end
    local hide = module.enabled
    if hide and hiddenNames[name] == nil then
        local before = name:GetAlpha()
        hiddenNames[name] = ns.IsNumber(before) and before or 1
        name:SetAlpha(0)
    elseif not hide and hiddenNames[name] ~= nil then
        name:SetAlpha(hiddenNames[name])
        hiddenNames[name] = nil
    end
end

-- Every action button's, the controller interface's too.
local function syncNames()
    ActionButtons.Each(syncName, true)
end

-- The sample bar (Lib/Previews.lua), whose names the stage has just shown as Blizzard would.
module.preview = {
    stage = "actionbar",
    situations = {},
    paint = function(stage, on)
        for _, button in ipairs(stage.buttons) do
            if on and button.Name then
                button.Name:SetAlpha(0)
            end
        end
    end,
}

function module:OnEnable()
    syncNames()
end

function module:OnDisable()
    syncNames()
end
