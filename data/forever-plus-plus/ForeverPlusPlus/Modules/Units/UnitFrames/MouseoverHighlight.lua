-- Unit Frames' Mouseover Highlight: the party or raid frame under the mouse lit, as Nameplate
-- Highlight lights a nameplate, so a healer who casts at the mouse sees who the spell will go to. A
-- player's request (2026-12-30).
--
-- Blizzard has no setting for it. Its CompactUnitFrame_UpdateSelectionHighlight lights the frame under
-- the mouse only with `displaySelectionHighlightOnMouseover`, which the Classic nameplates have and
-- the raid-style frames don't, and the frames with portraits have nothing like it (Gethe's `forever`
-- branch, build 1.60.1.71619).
--
-- What's lit is a frame, never a unit: the one whose OnEnter ran last. So nothing here reads who is on
-- it, no value is secret, and a frame that's given to someone else under the mouse stays right. Only
-- textures of ours are drawn on Blizzard's frames, and scripts of theirs hooked: neither is
-- protected, so it works in combat, and there's nothing of ours to take a click.
--
-- The mouse can leave a frame and still be on it: over the health and mana bars of a frame with a
-- portrait, which take the mouse themselves and pass their clicks on, and over the aura icons of a
-- raid-style one, which are the client's own frames, closed to addons. The bars' scripts are hooked
-- too. For the rest, a watcher looks at what's under the mouse until it's off the frame, or back.
local _, ns = ...

local _G, ipairs, pairs, setmetatable = _G, ipairs, pairs, setmetatable
local GetMouseFoci = GetMouseFoci

local L = ns.L
local Colors, Frames = ns.Colors, ns.Frames

local module = ns.modules.UnitFrames:NewPart({
    key = "mouseoverHighlight", name = L.MOUSEOVERHIGHLIGHT_TITLE, description = L.MOUSEOVERHIGHLIGHT_DESC,
    section = L.MOUSEOVERHIGHLIGHT_TITLE,
    frames = { party = true, raid = true },
}, {
    mouseoverHighlight = false,
    highlightStyle = "both",
    highlightColor = "white", -- the target's border is a pale yellow, the aggro one yellow to red
    highlightStrength = 25, -- as Nameplate Highlight's
})
module.added = "2.0.0"

local COLORS = {
    { "white", L.MOUSEOVERHIGHLIGHT_COLOR_WHITE, 1, 1, 1 },
    { "blue", L.MOUSEOVERHIGHLIGHT_COLOR_BLUE, 0.3, 0.7, 1 },
    { "green", L.MOUSEOVERHIGHLIGHT_COLOR_GREEN, 0.3, 1, 0.3 },
}
module:AddOptions({
    { key = "highlightStyle", name = L.MOUSEOVERHIGHLIGHT_STYLE, description = L.MOUSEOVERHIGHLIGHT_STYLE_DESC,
        choices = {
            { "both", L.MOUSEOVERHIGHLIGHT_STYLE_BOTH },
            { "bright", L.MOUSEOVERHIGHLIGHT_STYLE_BRIGHT },
            { "border", L.MOUSEOVERHIGHLIGHT_STYLE_BORDER },
        } },
    Colors.Option("highlightColor", COLORS, {
        name = L.MOUSEOVERHIGHLIGHT_COLOR, description = L.MOUSEOVERHIGHLIGHT_COLOR_DESC,
    }),
    -- Past 60 a bar is white, and the white name on it can't be read.
    Frames.OpacityOption("highlightStrength", {
        name = L.MOUSEOVERHIGHLIGHT_STRENGTH, description = L.MOUSEOVERHIGHLIGHT_STRENGTH_DESC, max = 60,
        shown = function(db) return db.highlightStyle ~= "border" end,
    }),
})

-- Blizzard's own 2 pixel border, white, which its raid-style frames have for a debuff to dispel; else
-- the target's, whose yellow shows through a color.
local BORDER = Frames.FirstAtlas("RaidFrame-DispelHighlight", "RaidFrame-TargetFrame")
local INTERVAL = 0.1 -- seconds between the watcher's looks
local MAX_DEPTH = 10 -- frames to walk up from the one under the mouse
local PARTY_SIZE, RAID_GROUPS, GROUP_SIZE = 4, 8, 5

local marks = setmetatable({}, { __mode = "k" }) -- a unit frame, or a sample -> its textures
local keyOf = setmetatable({}, { __mode = "k" }) -- a unit frame -> "party" or "raid"
local frameOf = setmetatable({}, { __mode = "k" }) -- what takes its mouse, itself or a bar -> the unit frame
local lit -- the frame lit now, or nil
local watcher -- made the first time the part turns on

-- What's drawn -------------------------------------------------------------------------------------

-- A texture that brightens what's in `region`, inside `mask` where it has one. `parent` is whose layer
-- it's in.
local function newGlow(parent, region, layer, level, mask)
    local glow = parent:CreateTexture(nil, layer, nil, level)
    glow:SetColorTexture(1, 1, 1)
    glow:SetBlendMode("ADD")
    glow:SetAllPoints(region)
    if mask then
        glow:AddMaskTexture(mask)
    end
    return glow
end

-- What's ours on a frame, made the first time it's lit. They fade with the frame, never by themselves,
-- so one that's hidden by its alpha (Hide Unit Frames) or out of range stays so.
local function marksOf(frame)
    local mark = marks[frame]
    if mark then
        return mark
    end
    if frame.healthBar then
        -- Raid-style. Over the health, the heals on their way, and the shields, and under the name
        -- and the icons: also over the health that's missing, or a member nearly dead would hardly
        -- light up. The border is over the target's, which has the same place.
        mark = { glows = { newGlow(frame, frame.healthBar, "BORDER", 7) } }
        mark.border = frame:CreateTexture(nil, "OVERLAY", nil, 1)
        mark.border:SetAllPoints()
        if BORDER then
            mark.border:SetAtlas(BORDER)
        end
    else
        -- With a portrait, or the pet's beside it. The portrait lights up too, since Blizzard's list of
        -- the member's buffs covers most of the bar while the mouse is on the frame. The border is
        -- the shape of Blizzard's aggro glow, whose art follows the frame's (a vehicle's).
        local container = frame.HealthBarContainer
        local bar = container and container.HealthBar or frame.HealthBar
        mark = { glows = {
            newGlow(bar, bar, "OVERLAY", 0, container and container.HealthBarMask),
            newGlow(frame, frame.Portrait, "BACKGROUND", 1, frame.PortraitMask),
        } }
        mark.border = frame:CreateTexture(nil, "ARTWORK", nil, 1)
        mark.border:SetAllPoints(frame.Flash)
        mark.shape = frame.Flash
    end
    marks[frame] = mark
    return mark
end

-- Lights a frame, or puts it out with no `settings`.
local function draw(frame, settings)
    local mark = settings and marksOf(frame) or marks[frame]
    if not mark then
        return
    end
    local style = settings and settings.highlightStyle
    local r, g, b
    if settings then
        r, g, b = Colors.Read(COLORS, settings.highlightColor)
        r, g, b = r or 1, g or 1, b or 1
    end
    local bright = style == "bright" or style == "both"
    for _, glow in ipairs(mark.glows) do
        if bright then
            glow:SetVertexColor(r, g, b)
            glow:SetAlpha(settings.highlightStrength / 100)
        end
        glow:SetShown(bright)
    end
    local border = style == "border" or style == "both"
    if border then
        local atlas = mark.shape and mark.shape:GetAtlas()
        if atlas then
            mark.border:SetAtlas(atlas)
        end
        mark.border:SetVertexColor(r, g, b)
    end
    mark.border:SetShown(border)
end

local function light(frame)
    if lit and lit ~= frame then
        draw(lit)
    end
    lit = frame
    if frame then
        draw(frame, module:For(keyOf[frame]))
    end
    watcher:Hide()
end

-- The mouse ---------------------------------------------------------------------------------------

-- Whether the mouse, just off a frame but inside its box, is on something of the frame's own. The
-- client's aura icons are closed to addons, and nothing else of that kind lies over a frame.
local function onSomethingOf(frame)
    local foci = GetMouseFoci and GetMouseFoci() or {}
    for _, focus in ipairs(foci) do
        for _ = 1, MAX_DEPTH do
            if not focus then
                break
            elseif focus == frame or focus.IsForbidden and focus:IsForbidden() then
                return true
            end
            focus = focus.GetParent and focus:GetParent()
        end
    end
    return #foci == 0
end

-- While the mouse is off the lit frame's own scripts, and may still be on it.
local function look()
    if not lit or not (ns.IsTrue(lit:IsMouseOver()) and onSomethingOf(lit)) then
        light(nil)
    end
end

local function onEnter(host)
    local frame = frameOf[host]
    -- Blizzard's Edit Mode shows these frames with nobody on them.
    if module:Covers(keyOf[frame]) and not ns.EditMode.IsActive() then
        light(frame)
    elseif lit then
        light(nil)
    end
end

local function onLeave(host)
    local frame = frameOf[host]
    if frame ~= lit then
        return
    elseif ns.IsTrue(frame:IsMouseOver()) then
        watcher:Show() -- what it went onto is only known once the client is done with this
    else
        light(nil)
    end
end

-- A member gone from under the mouse: the frame may come back for another with the mouse elsewhere.
local function onHide(host)
    if frameOf[host] == lit then
        light(nil)
    end
end

-- Hears the mouse come and go. Giving a frame a mouse script can turn its clicks on too (SetScript
-- does), and the pet's health bar must go on letting them through to the pet's frame, so they're put
-- back as they were: at once, or after a fight should the game count that bar as protected.
local function listen(host)
    local clicks = host:IsMouseClickEnabled()
    module:HookScript(host, "OnEnter", onEnter)
    module:HookScript(host, "OnLeave", onLeave)
    if clicks or not host:IsMouseClickEnabled() then
        return
    end
    local function letThrough()
        host:SetMouseClickEnabled(false)
    end
    if ns.IsTrueOrSecret(host:IsProtected()) then
        ns.AfterCombat(letThrough)
    else
        letThrough()
    end
end

-- Has a unit frame tell of the mouse. `...` are the bars on it that take the mouse themselves.
local function watch(frame, key, ...)
    if keyOf[frame] then
        return
    end
    keyOf[frame] = key
    for _, host in ipairs({ frame, ... }) do
        frameOf[host] = frame
        listen(host)
    end
    module:HookScript(frame, "OnHide", onHide)
end

-- The frames --------------------------------------------------------------------------------------

-- A raid-style frame Blizzard has just set up, which it does with each as it's made and again as the
-- group changes. Nameplates are set up here too, and arena enemies: neither is of these two kinds.
local function onSetUp(frame)
    if not frame or frame.IsForbidden and frame:IsForbidden() then
        return
    end
    local kinds = _G.CompactRaidGroupTypeEnum
    local kind = kinds and frame.groupType
    if kind and kind == kinds.Party then
        watch(frame, "party")
    elseif kind and kind == kinds.Raid then
        watch(frame, "raid")
    end
end

-- The raid-style frames there already are, by Blizzard's names for them: the party's, each group's,
-- and the ones it numbers as it makes them (groups in one block, pets, tanks and their targets).
local function eachMade(fn)
    for i = 1, GROUP_SIZE do
        fn(_G["CompactPartyFrameMember" .. i])
        fn(_G["CompactPartyFramePet" .. i])
        for group = 1, RAID_GROUPS do
            fn(_G["CompactRaidGroup" .. group .. "Member" .. i])
        end
    end
    local i = 1
    while _G["CompactRaidFrame" .. i] do
        fn(_G["CompactRaidFrame" .. i])
        i = i + 1
    end
end

-- The frames with portraits, which PartyFrame makes the first time it shows (its MemberFrame1 to 4),
-- each with its pet's.
local function watchParty()
    local party = _G.PartyFrame
    for i = 1, PARTY_SIZE do
        local frame = party and party["MemberFrame" .. i]
        local container = frame and frame.HealthBarContainer
        if container then
            watch(frame, "party", container.HealthBar, frame.ManaBar)
            if frame.PetFrame then
                watch(frame.PetFrame, "party", frame.PetFrame.HealthBar)
            end
        end
    end
end

function module:OnEnable()
    if not watcher then
        watcher = Frames.Watcher(self, INTERVAL, look)
    end
    self:Hook("CompactUnitFrame_SetUpFrame", onSetUp)
    self:HookScript(_G.PartyFrame, "OnShow", watchParty)
    eachMade(onSetUp)
    watchParty()
end

function module:OnDisable()
    light(nil)
end

function module:OnOptionChanged()
    if lit then
        light(module:Covers(keyOf[lit]) and lit or nil)
    end
end

-- The preview --------------------------------------------------------------------------------------
-- A raid-style group in the part's band, one of it lit until the mouse is on another, and the party
-- frame of the page's own sample while the mouse is on it.

local function paintGroup(group, key)
    local settings = module:For(key)
    for _, member in ipairs(group.members) do
        draw(member, member == (group.hovered or group.members[group.first]) and settings or nil)
    end
end

module.preview = {
    stage = "frame",
    build = function(parent)
        return ns.Previews.NewRaidGroup(parent, function(group)
            paintGroup(group, group.key)
        end)
    end,
    paint = function(stage)
        local group = stage.sample
        group.key = stage.pageFrame == "party" and "party" or "raid"
        group.Reset()
        paintGroup(group, group.key)
    end,
    also = {
        unitframes = function(stage, on)
            local shown = on and stage.hovered == stage.party and module:Covers("party")
            draw(stage.party, shown and module:For("party") or nil)
        end,
    },
}
