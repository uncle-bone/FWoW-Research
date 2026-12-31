-- Unit Frames' Click Cast Exceptions (new in 2.0.0, never a module in a release): Blizzard's unit
-- frames the player picks (the player frame and the target frame by default) leave Blizzard's
-- click casting out, so a plain left click targets and a plain right click opens the menu there,
-- while the party and raid frames keep their healing clicks. Asked for on Discord by xh43k
-- (2026-12-01).
--
-- How click casting reaches a frame (wow-ui-source `forever` branch, checked 2026-12-01): there is
-- no list of frames. Every frame made from SecureUnitButtonTemplate runs SecureUnitButton_OnClick
-- (Blizzard_FrameXML/SecureTemplates.lua), which asks C_ClickBindings.GetBindingType about every
-- click and casts the binding itself (C_ClickBindings.ExecuteBinding) before the frame's own
-- `type` attributes are read. So a frame can't be taken out of it from outside: that would mean a
-- new OnClick on Blizzard's secure frame, which taints it and can't be undone.
--
-- What this does instead: a secure button of ours (SecureActionButtonTemplate, whose OnClick
-- never asks C_ClickBindings) lies over each ignored frame, as its child so it shows and hides
-- with it and follows Edit Mode's place and scale, sized to the frame's own clickable box (its hit
-- rect insets). Its attributes: an unmodified left click is `target`, an unmodified right click
-- is `togglemenu` (Blizzard's own action for a unit's menu), and every other click (`*type*`, so a
-- modifier key or another mouse button) is `click` on Blizzard's frame underneath, which then runs
-- its click casting as before. Nothing of Blizzard's is written or called: our button's attributes
-- are set out of combat only (ns.AfterCombat), and the secure click code reads them.
--
-- Mouse motion goes on to Blizzard's frame (SetPropagateMouseMotion), so its tooltip and highlight
-- still show. While Edit Mode is open the buttons are hidden, so Blizzard's frames can be picked
-- and dragged. A frame inside another (the pet frame in the player frame's, the target of target
-- in the target frame's) gets a button of ours whenever the outer one has, passing every click on
-- when it isn't ignored itself, so the outer frame's button never covers it.
--
-- The frames are picked in Settings only. A panel of ours beside Blizzard's click casting window
-- held the same six checkboxes at first, and was taken out: a whole second window for that.
local _, ns = ...

local _G, ipairs, setmetatable = _G, ipairs, setmetatable
local CreateFrame = CreateFrame

local L = ns.L

local module = ns.modules.UnitFrames:NewPart({
    key = "clickCastExceptions", name = L.CLICKCAST_TITLE, description = L.CLICKCAST_DESC,
    section = L.CLICKCAST_TITLE,
    frames = { player = true, target = true, focus = false, tot = false, party = false, pet = false },
}, {
    clickCastExceptions = false,
})
module.added = "2.0.0"

module.notice = {
    { text = L.CLICKCAST_NOTICE, description = L.CLICKCAST_NOTICE_DESC },
}

-- Blizzard's frames, by global name (the `forever` branch's Blizzard_UnitFrame: PlayerFrame.xml,
-- PetFrame.xml, TargetFrame.xml, and TargetFrameMixin:CreateTargetofTarget's "<name>ToT"), each
-- with its key in the module's frames, its unit, and the key of the frame it sits inside.
local FRAMES = {
    { key = "player", name = "PlayerFrame", unit = "player" },
    { key = "pet", name = "PetFrame", unit = "pet", inside = "player" },
    { key = "target", name = "TargetFrame", unit = "target" },
    { key = "tot", name = "TargetFrameToT", unit = "targettarget", inside = "target" },
    { key = "focus", name = "FocusFrame", unit = "focus" },
    { key = "tot", name = "FocusFrameToT", unit = "focustarget", inside = "focus" },
}
-- The party frames (not the raid-style ones): PartyFrame's pool of four, each kept under its
-- parentKey MemberFrame1 to 4 (Shared/PartyFrame.lua, InitializePartyMemberFrames).
for i = 1, 4 do
    FRAMES[#FRAMES + 1] = { key = "party", party = i, unit = "party" .. i }
end

-- How far above Blizzard's frame our button sits: over the bars and portrait inside it. The same
-- for every frame, so a frame inside another keeps its button above the outer one's.
local LEVEL = 20

-- Blizzard's frame -> our secure button over it, once made. By frame, not by entry: PartyFrame
-- hands its pooled member frames out again as the group changes, and a button stays with its frame.
local buttons = setmetatable({}, { __mode = "k" })

local function frameOf(entry)
    if entry.party then
        local party = _G.PartyFrame
        return party and party["MemberFrame" .. entry.party] -- Blizzard's parentKey, read only
    end
    return _G[entry.name]
end

function module:IsAvailable()
    return _G.C_ClickBindings ~= nil and _G.PlayerFrame ~= nil
end

local function editing()
    return ns.EditMode.IsActive()
end

-- Our button over one frame, made the first time it's needed. Out of combat only.
local function newButton(frame)
    local button = CreateFrame("Button", nil, frame, "SecureActionButtonTemplate")
    button:SetAllPoints(frame)
    button:RegisterForClicks("AnyUp")
    -- On the button's release, as Blizzard's unit frames act, whatever ActionButtonUseKeyDown is.
    button:SetAttribute("useOnKeyDown", false)
    button:SetAttribute("*type*", "click")
    button:SetAttribute("clickbutton", frame)
    if button.SetPropagateMouseMotion then
        button:SetPropagateMouseMotion(true)
    end
    return button
end

-- Puts one frame's button as the options say: over the frame and ignoring click casting, over it
-- and passing every click on, or hidden.
local function applyOne(entry)
    local frame = frameOf(entry)
    if not frame then
        return
    end
    local on = module.enabled and not editing()
    local ignore = on and module:Covers(entry.key)
    local cover = ignore or (on and entry.inside ~= nil and module:Covers(entry.inside))
    local button = buttons[frame]
    if not cover then
        if button then
            button:Hide()
        end
        return
    end
    if not button then
        button = newButton(frame)
        buttons[frame] = button
    end
    local unit = frame:GetAttribute("unit")
    button:SetAttribute("unit", ns.IsText(unit) and unit or entry.unit)
    button:SetAttribute("type1", ignore and "target" or nil)
    button:SetAttribute("type2", ignore and "togglemenu" or nil)
    local left, right, top, bottom = frame:GetHitRectInsets()
    if ns.IsNumber(left) then
        button:SetHitRectInsets(left, right, top, bottom)
    end
    button:SetFrameLevel(frame:GetFrameLevel() + LEVEL)
    button:Show()
end

local function applyAll()
    for _, entry in ipairs(FRAMES) do
        applyOne(entry)
    end
end

-- Our buttons are secure, so they change only out of combat; a change in combat waits for its end.
local function queueApply()
    ns.AfterCombat(applyAll)
end

-- The module's page: our buttons can't be seen in the game, so the sample frames that would have
-- one are outlined, by the options. On Unit Frames' page only: the outline is no part of how the
-- frames look, so another page's sample (Hide and Fade's) would show a box that means nothing there.
local outlines = setmetatable({}, { __mode = "k" }) -- a sample frame -> its outline's four edges

local function outline(sample, shown)
    local edges = outlines[sample]
    if not edges then
        if not shown then
            return
        end
        edges = {}
        for index, points in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
            { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
            local edge = sample.overlay:CreateTexture(nil, "OVERLAY")
            edge:SetColorTexture(1, 0.82, 0, 0.9)
            edge:SetPoint(points[1])
            edge:SetPoint(points[2])
            if index <= 2 then
                edge:SetHeight(2)
            else
                edge:SetWidth(2)
            end
            edges[index] = edge
        end
        outlines[sample] = edges
    end
    for _, edge in ipairs(edges) do
        edge:SetShown(shown)
    end
end

module.preview = {
    stage = "unitframes",
    situations = {},
    paint = function(stage, on)
        on = on and stage.page == ns.modules.UnitFrames
        for _, frame in ipairs(stage.frames) do
            outline(frame, on and module:Covers(frame.sample.part))
        end
    end,
}

function module:OnEnable()
    if _G.EditModeManagerFrame then
        self:Hook(_G.EditModeManagerFrame, "EnterEditMode", queueApply)
        self:Hook(_G.EditModeManagerFrame, "ExitEditMode", queueApply)
    end
    -- PartyFrame makes its member frames again when the group's layout changes.
    self:On("GROUP_ROSTER_UPDATE", queueApply)
    -- And each time it shows (PartyFrameMixin:OnShow, InitializePartyMemberFrames), which no
    -- roster event need go with.
    if _G.PartyFrame then
        self:HookScript(_G.PartyFrame, "OnShow", queueApply)
    end
    self:On("PLAYER_ENTERING_WORLD", queueApply)
    queueApply()
end

function module:OnDisable()
    queueApply()
end

function module:OnOptionChanged()
    queueApply()
end
