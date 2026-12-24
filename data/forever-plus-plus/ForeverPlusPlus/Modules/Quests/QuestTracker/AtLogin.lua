-- Quest Tracker's At Login: the tracker starts the session collapsed, or as the player left it.
--
-- Blizzard keeps no setting for it (the container's `isCollapsed` is a plain field, false as it
-- loads) and has one way to collapse it, the container's SetCollapsed. Called from an addon, now or
-- after any delay, that runs Blizzard's update as our code and leaves `isCollapsed` and
-- `topModulePadding` tainted until a reload, and the next update while auras are secret errors in
-- ShouldShowMawBuffs and stops there (docs/forever-api.md). 1.8.0 to 1.10.0 did that, as other
-- addons do. Hiding or reparenting the sections, the other way addons take, runs the OnHide and
-- OnShow of the map and item buttons in them in our call, so it isn't clean either.
--
-- So this only makes it look collapsed, and Blizzard's tracker stays open underneath, laying itself
-- out as always:
--   - each section is see-through (SetAlpha, which nothing of the tracker's sets on a section), and
--     so is its background (Edit Mode's Opacity)
--   - what's in the sections lets the mouse through (EnableMouse), so a click there reaches the world
--   - a button of ours with Blizzard's + art covers its - button
-- These are the widgets' own setters: no function of Blizzard's is called, no field of its frames
-- written, and nothing shown, hidden, moved, or resized but our button, so none of its scripts run
-- in our code. A click on our + puts all of it back, and from then on Blizzard's own button does it.
-- The game opens a collapsed tracker for a scenario's timer or a finished auto quest (ForceExpand);
-- that opens ours as well. Nothing here is protected, so it all works in combat.
--
-- Idea from afrayedknot1337 on CurseForge; As You Left It from a player on Discord, who collapses
-- the tracker while a leveling guide addon shows the way.
local _, ns = ...

local pairs, ipairs, type, setmetatable = pairs, ipairs, type, setmetatable
local CreateFrame, InCombatLockdown, PlaySound, SOUNDKIT = CreateFrame, InCombatLockdown, PlaySound, SOUNDKIT

local module = ns.modules.QuestTracker
local internal = module.internal

local RETRY = 0.2 -- seconds; when to look again at the frames a pass had to leave, or that came late
local CLICK, MOTION = 1, 2

local tucked = false -- the tracker looks collapsed, by us
local expand -- our + button, made the first time it's needed
local backdrop = 0 -- the background's own alpha, Edit Mode's Opacity
local faint = setmetatable({}, { __mode = "k" }) -- section -> true while we hold it at 0
-- frame -> CLICK, MOTION, or both added: what of the mouse it took before we let it through
local muted = setmetatable({}, { __mode = "k" })

-- The container's collapse button, or nil on a client whose tracker isn't built this way.
local function minimizeButton()
    local header = ObjectiveTrackerFrame.Header
    local button = type(header) == "table" and header.MinimizeButton
    return type(button) == "table" and button.HookScript and button or nil
end

---Whether the tracker looks collapsed because of At Login, while Blizzard's own is open.
---@return boolean
function internal.tucked()
    return tucked
end

-- The mouse ---------------------------------------------------------------------------------------
-- A see-through frame still takes the mouse. Each section update can bring new frames, so they're
-- gone over again after one. A frame under the cursor waits until the cursor has left it: a change
-- there could run Blizzard's OnEnter or OnLeave in our call, and a quest's writes a field
-- (`isHighlighted`) its next layout reads.

local waiting = false -- the last pass left a frame for later

---Whether a frame's mouse can be changed now. Another addon may have put a protected frame there.
---@param frame table
---@return boolean
local function ready(frame)
    if frame:IsVisible() and ns.IsTrue(frame:IsMouseOver())
        or InCombatLockdown() and frame:IsProtected() then
        waiting = true
        return false
    end
    return true
end

local function mute(frame)
    if frame:IsForbidden() then
        return
    end
    local taken = (frame:IsMouseClickEnabled() and CLICK or 0) + (frame:IsMouseMotionEnabled() and MOTION or 0)
    if taken > 0 and ready(frame) then
        muted[frame] = taken
        frame:EnableMouse(false)
    end
    for _, child in ipairs({ frame:GetChildren() }) do
        mute(child)
    end
end

---Gives the frames their mouse back.
---@param now boolean? without waiting for the cursor to leave one, as the module turns off
local function unmute(now)
    for frame, taken in pairs(muted) do
        if now or ready(frame) then
            muted[frame] = nil
            frame:SetMouseClickEnabled(taken ~= MOTION)
            frame:SetMouseMotionEnabled(taken ~= CLICK)
        end
    end
end

local later
local function settle()
    waiting = false
    if tucked then
        for section in pairs(faint) do
            mute(section)
        end
    else
        unmute()
    end
    if waiting then
        later()
    end
end
local soon = ns.Frames.Coalesce(settle, nil, module)
later = ns.Frames.Coalesce(settle, RETRY, module)

-- After a section's update: next frame, and once more for what the tracker adds a moment later.
local function onSectionUpdate()
    if tucked then
        soon()
        later()
    end
end

-- The look ----------------------------------------------------------------------------------------

local function tuckSection(section)
    faint[section] = true
    section:SetAlpha(0)
    module:Hook(section, "Update", onSectionUpdate)
    soon()
end

---Shows the tracker as Blizzard has it.
---@param now boolean? the module is turning off
function internal.untuck(now)
    if tucked then
        tucked = false
        for section in pairs(faint) do
            faint[section] = nil
            section:SetAlpha(1)
        end
        local art, button = ObjectiveTrackerFrame.NineSlice, minimizeButton()
        if art then
            art:SetAlpha(backdrop)
        end
        if button then
            button:SetAlpha(1)
        end
        expand:Hide()
        internal.updateButtonOnly()
        soon()
    end
    if now then
        unmute(true)
    end
end

-- Blizzard's own tracker was opened or closed, by the game or another addon: that's what shows now.
local function onBlizzard()
    internal.untuck()
end

local function onExpandClick()
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON) -- as Blizzard's button does
    module.db.state.collapsed = nil
    internal.untuck()
end

-- Blizzard's button in its collapsed look (ObjectiveTrackerContainerMinimizeButtonTemplate and the
-- header's SetCollapsed), over the real one.
local function newExpand(button)
    local b = CreateFrame("Button", nil, button:GetParent())
    b:SetAllPoints(button)
    b:SetNormalAtlas("ui-questtrackerbutton-expand-all")
    b:SetPushedAtlas("ui-questtrackerbutton-expand-all-pressed")
    b:SetHighlightAtlas("ui-questtrackerbutton-red-highlight", "ADD")
    b:SetScript("OnClick", onExpandClick)
    return b
end

-- The controller interface hides Blizzard's button, and ours is no use there.
local function onButtonHide()
    if ns.Gamepad.On() then
        internal.untuck()
    end
end

local function onAddModule(_, section)
    if tucked then
        tuckSection(section)
    end
end

-- Edit Mode's Opacity, set as a layout is applied: kept for when the tracker opens.
local function onBackgroundAlpha(frame, alpha)
    if tucked and frame.NineSlice then
        backdrop = alpha
        frame.NineSlice:SetAlpha(0)
    end
end

local function tuck()
    local frame, button = ObjectiveTrackerFrame, minimizeButton()
    if tucked or not button or type(frame.modules) ~= "table" or not frame.IsCollapsed or frame:IsCollapsed() then
        return
    end
    tucked = true
    expand = expand or newExpand(button)
    expand:SetFrameLevel(button:GetFrameLevel() + 2)
    expand:Show()
    button:SetAlpha(0)
    -- The sections join the tracker as the world loads, before or after this.
    for _, section in ipairs(frame.modules) do
        tuckSection(section)
    end
    if frame.NineSlice then
        backdrop = frame.NineSlice:GetAlpha()
        frame.NineSlice:SetAlpha(0)
    end
    module:Hook(frame, "AddModule", onAddModule)
    module:Hook(frame, "SetBackgroundAlpha", onBackgroundAlpha)
    module:Hook(frame, "SetCollapsed", onBlizzard)
    module:Hook(frame, "ForceExpand", onBlizzard)
    module:HookScript(button, "OnHide", onButtonHide)
    internal.updateButtonOnly()
end

-- When --------------------------------------------------------------------------------------------

---Whether the tracker should start collapsed, by At Login.
---@return boolean
local function startCollapsed()
    local db = module.db
    if db.login == "collapse" then
        return true
    end
    return db.login == "remember" and db.state.collapsed == true
end

-- At login and after a reload, not on other loading screens, before the tracker first lays itself
-- out, so it's never seen open. Not with the controller interface on (see `tuck`).
module:OnWhile(function(db) return db.login ~= "off" end, {
    PLAYER_ENTERING_WORLD = function(_, isLogin, isReload)
        if (isLogin or isReload) and not ns.Gamepad.On() and startCollapsed() then
            tuck()
        end
    end,
})

-- As You Left It saves what the player's own clicks leave the tracker at: Blizzard's button, heard
-- on its OnClick (which the controller's Minimize also clicks), and our +. What else opens or closes
-- it (a scenario, another addon) makes no click, so none of that is saved.
local function onMinimizeClick()
    if module.db.login == "remember" and ObjectiveTrackerFrame.IsCollapsed then
        module.db.state.collapsed = ObjectiveTrackerFrame:IsCollapsed() and true or nil
    end
end

---Listens for the button's clicks once As You Left It is first chosen. With `chosen` (the player
---just picked it) it also saves the state the tracker is in now, so choosing it keeps the tracker
---as it is. Never as the module turns on at login: the tracker isn't collapsed yet then, and saving
---that would forget the collapse At Login is about to put back.
---@param chosen boolean?
function internal.rememberClicks(chosen)
    local button = minimizeButton()
    if module.db.login ~= "remember" or not button then
        return
    end
    module:HookScript(button, "OnClick", onMinimizeClick)
    if chosen and tucked then
        module.db.state.collapsed = true
    elseif chosen then
        onMinimizeClick()
    end
end
