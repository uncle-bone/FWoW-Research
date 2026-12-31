-- Unit Frames' Bar Text: the health and power numbers on the player, target, focus, party, and pet
-- frames in a color of the player's, or in one that goes from white over yellow to red as the bar
-- empties; their size and outline; and moved in from the bars' ends, where Blizzard has them against
-- the border. The target's target has bars with no numbers. (Up to 1.10.0 the party frames' size was
-- a module of its own, PartyFrames.)
--
-- Health and power are secret, so the color by what's left is the client's to work out:
-- UnitHealthPercent and UnitPowerPercent put them through a color curve of ours, and what comes back,
-- which may be secret too, goes straight to SetTextColor. No value is ever read here.
--
-- Blizzard never colors or scales these texts. It places most of them once. The others are moved
-- again right after Blizzard has, in combat too, which a text allows, as it isn't protected as its bar
-- is: the target's and focus's right health text on every new target (Camelot's
-- TargetFrameMixin:UpdateHealthBarVisuals), and a party member's on every change of its art
-- (PartyMemberFrameMixin:UpdateHealthBarTextAnchors and UpdateManaBarTextAnchors). The focus frame's
-- two sizes give one text another font (FocusFrameMixin:SetSmallSize).
--
-- No frame of Blizzard's is moved, sized, or shown. A party frame's width, spacing, and layout aren't
-- offered for that reason: Blizzard redoes them on every roster change (docs/forever-api.md, "Party
-- frames").
local _, ns = ...

local _G, ipairs, pairs, type, setmetatable = _G, ipairs, pairs, type, setmetatable
local UnitExists, UnitPowerType = UnitExists, UnitPowerType
local UnitHealthPercent, UnitPowerPercent = UnitHealthPercent, UnitPowerPercent

local L = ns.L
local Colors, Fonts = ns.Colors, ns.Fonts
local internal = ns.modules.UnitFrames.internal

local module = ns.modules.UnitFrames:NewPart({
    key = "barText", name = L.BARTEXT_TITLE, description = L.BARTEXT_DESC, section = L.BARTEXT_TITLE,
    frames = { player = true, target = true, focus = true, party = true, pet = true },
}, {
    barText = false,
    healthTextColor = "left",
    powerTextColor = "default",
    textSize = 100, -- percent of Blizzard's
    textPadding = 3,
    barTextOutline = "global", -- ns.Fonts.GLOBAL, Text Style's, else the text's own
    barTextSmooth = "global",
})
module.added = "2.0.0"

-- Without the game's Status Text the numbers only show under the mouse.
module.notice = ns.CVars.OffNotice(module, "statusText", L.BARTEXT_STATUS_TEXT_OFF, L.BARTEXT_STATUS_TEXT_OFF_DESC)

-- By Amount Left: the color at each share of the bar, blended between.
local WHITE, YELLOW, RED = { 1, 1, 1 }, { 1, 0.82, 0 }, { 1, 0.25, 0.2 }
local LEFT = { { 0, RED }, { 0.2, RED }, { 0.55, YELLOW }, { 1, WHITE } }
local CHOICES = {
    { "default", L.BARTEXT_COLOR_DEFAULT }, -- Blizzard's own, white
    { "left", L.BARTEXT_COLOR_LEFT, rule = { WHITE, YELLOW, RED } },
    { "gold", L.BARTEXT_COLOR_GOLD, Colors.GOLD[1], Colors.GOLD[2], Colors.GOLD[3] },
}
module:AddOptions({
    Colors.Option("healthTextColor", CHOICES, { name = L.BARTEXT_HEALTH, description = L.BARTEXT_HEALTH_DESC }),
    Colors.Option("powerTextColor", CHOICES, { name = L.BARTEXT_POWER, description = L.BARTEXT_POWER_DESC }),
    ns.Frames.ScaleOption("textSize", { name = L.BARTEXT_SIZE, description = L.BARTEXT_SIZE_DESC }),
    { key = "textPadding", name = L.BARTEXT_PADDING, description = L.BARTEXT_PADDING_DESC,
        min = 0, max = 10, step = 1, format = L.ICONMARK_PIXELS },
    Fonts.TextOptions("barText"),
})

-- Each frame's bars: what has the texts, its middle text's key, where Blizzard puts the outer two in
-- from its ends, and what the numbers are: "mana" is Druid Mana Bar's, which is mana in every form.
-- Mainline's PlayerFrame.xml, TargetFrame.xml, and PetFrame.xml, Camelot's TargetFrame.lua, and
-- Mainline's PartyMemberFrame.lua (Gethe's `forever` branch, build 1.60.1.71619).
local PLAYER = {
    { kind = "health", middle = "HealthBarText", left = 2, right = -2, of = function(_, main)
        return main.HealthBarsContainer
    end },
    { kind = "power", middle = "ManaBarText", left = 2, right = -2, of = function(_, main)
        return main.ManaBarArea and main.ManaBarArea.ManaBar
    end },
    { kind = "mana", middle = "Text", left = 2, right = -2, of = function(frame)
        return internal.druidBar[frame.PlayerFrameContainer]
    end },
}
local TARGET = {
    { kind = "health", middle = "HealthBarText", left = 2, right = -3, of = function(_, main)
        return main.HealthBarsContainer
    end },
    { kind = "power", middle = "ManaBarText", left = 6, right = -7, of = function(_, main)
        return main.ManaBar
    end },
}
-- `party`: Blizzard raises these two by a language's own height, and moves the health's in and up on a
-- client that shows no power bars.
local PARTY = {
    { kind = "health", middle = "CenterText", left = 0, right = 0, party = true, of = function(frame)
        return frame.HealthBarContainer
    end },
    { kind = "power", middle = "CenterText", left = 4, right = 0, party = true, of = function(frame)
        return frame.ManaBar
    end },
}
local PET = {
    { kind = "health", middle = "TextString", left = 0, right = 0, of = function(frame)
        return frame.healthbar
    end },
    { kind = "power", middle = "TextString", left = 4, right = 0, of = function(frame)
        return frame.manabar
    end },
}
local BARS = { player = PLAYER, target = TARGET, focus = TARGET, party = PARTY, pet = PET }
-- The units whose bars each frame can show, one or two to a call, as OnUnit takes them. In a vehicle
-- Blizzard puts it on its driver's frame, and the driver on the frame of their pet.
local UNITS = {
    player = { { "player", "vehicle" } }, target = { { "target" } }, focus = { { "focus" } },
    pet = { { "pet", "player" } }, party = { { "party1", "party2" }, { "party3", "party4" },
        { "partypet1", "partypet2" }, { "partypet3", "partypet4" } },
}
local MEMBERS = 4
local MANA = 0 -- Enum.PowerType.Mana

local curve -- LEFT as the client's color curve, made when it's first needed; false without curves
local sampleOn = false -- whether the module's page shows the part on
local scales = setmetatable({}, { __mode = "k" }) -- text -> its scale before we first changed it
local keyOf = setmetatable({}, { __mode = "k" }) -- one of Blizzard's frames -> its key in BARS

-- Blizzard's frame for a unit, or nil. The party's come from a pool the first time PartyFrame shows.
local function frameOf(key, index)
    local frame
    if key == "party" then
        frame = _G.PartyFrame and _G.PartyFrame["MemberFrame" .. index]
    else
        frame = _G[key == "player" and "PlayerFrame" or key == "target" and "TargetFrame"
            or key == "focus" and "FocusFrame" or "PetFrame"]
    end
    if frame then
        keyOf[frame] = key
    end
    return frame
end

-- Calls `fn(frame)` for every frame of Blizzard's the part can change.
local function eachFrame(fn)
    for key in pairs(BARS) do
        for index = 1, key == "party" and MEMBERS or 1 do
            local frame = frameOf(key, index)
            if frame then
                fn(frame)
            end
        end
    end
end

-- The settings a frame's texts have now, or nil while they're Blizzard's.
local function settingsOf(frame)
    local sample = frame.sample
    local key = sample and sample.part or keyOf[frame]
    if sample and not sampleOn or not module:Covers(key) then
        return nil
    end
    return module:For(key)
end

-- Calls `fn(holder, bar, settings, frame)` for each bar of a frame with numbers on it.
local function eachBar(frame, fn)
    local bars = BARS[frame.sample and frame.sample.part or keyOf[frame]]
    local content = frame.PlayerFrameContent or frame.TargetFrameContent
    local main = content and (content.PlayerFrameContentMain or content.TargetFrameContentMain)
    local settings = settingsOf(frame)
    for _, bar in ipairs(bars or {}) do
        local holder = (main or not content) and bar.of(frame, main)
        if holder and holder.LeftText and holder.RightText then
            fn(holder, bar, settings, frame)
        end
    end
end

-- How full a sample frame's bar is, 0 to 1, or nil for power that isn't mana.
local function sampleLeft(frame, kind)
    local sample = frame.sample
    if kind == "mana" then
        return sample.mana / sample.manaMax
    elseif kind == "power" and (sample.power or "MANA") ~= "MANA" then
        return nil
    end
    local shown = frame.bars[kind == "health" and 1 or 2]
    return shown.value / shown.max
end

-- The color for a bar's text: whether there's one, then r, g, b, which may be secret.
local function colorOf(frame, kind, settings)
    local choice = settings[kind == "health" and "healthTextColor" or "powerTextColor"]
    if choice ~= "left" then
        local r, g, b = Colors.Read(CHOICES, choice)
        return r ~= nil, r, g, b
    elseif frame.sample then
        local left = sampleLeft(frame, kind)
        if not left then
            return false
        end
        return true, Colors.Along(LEFT, left)
    end
    local unit = frame.unit
    if not (unit and UnitExists(unit)) then
        return false
    end
    -- Rage and energy rest at one end and swing all fight long, so only mana is colored by it.
    if kind == "power" then
        local power = UnitPowerType(unit)
        if not (ns.IsReadable(power) and power == MANA) then
            return false
        end
    end
    if curve == nil then
        curve = ns.ColorCurve(LEFT) or false
    end
    if not curve then
        return false
    end
    local color
    if kind == "health" then
        color = UnitHealthPercent(unit, true, curve)
    else
        color = UnitPowerPercent(unit, MANA, false, curve)
    end
    -- What's hidden is the color's numbers, not the color itself.
    if not ns.IsReadable(color) or type(color) ~= "table" or not color.GetRGB then
        return false
    end
    return true, color:GetRGB()
end

-- A bar's three texts, the middle one only where there is one.
local function textsOf(holder, bar)
    return { holder.LeftText, holder.RightText, holder[bar.middle] }
end

local function paintBar(holder, bar, settings, frame)
    local on, r, g, b = false, nil, nil, nil
    if settings then
        on, r, g, b = colorOf(frame, bar.kind, settings)
    end
    for _, text in ipairs(textsOf(holder, bar)) do
        internal.ColorText(text, on, r, g, b)
    end
end

-- What Blizzard adds to a party member's text for the client's language, and on a client without power
-- bars: how far in from each end, and up.
local function partyOffset(bar)
    local up = _G.LOCALE_koKR and 1 or _G.LOCALE_zhCN and 2 or 0
    if _G.UNIT_FRAME_SHOW_HEALTH_ONLY and bar.kind == "health" then
        return 2, up + 3
    end
    return 0, up
end

local function placeBar(holder, bar, settings, frame)
    local by, up = settings and settings.textPadding or 0, 0
    local left = bar.left
    if bar.party and not frame.sample then
        local across
        across, up = partyOffset(bar)
        by = by + across
        if bar.kind == "power" and frame.state ~= "player" then
            left = 3 -- its art for a vehicle, or for one of the game's characters in the party
        end
    end
    holder.LeftText:SetPoint("LEFT", holder, "LEFT", left + by, up)
    holder.RightText:SetPoint("RIGHT", holder, "RIGHT", bar.right - by, up)
end

-- Size, outline, and Smooth Text. Druid Mana Bar's text has an outline option of its own.
local function styleBar(holder, bar, settings)
    local size = settings and settings.textSize or 100
    local outline, smooth = settings and settings.barTextOutline, settings and settings.barTextSmooth
    for _, text in ipairs(textsOf(holder, bar)) do
        if size ~= 100 then
            scales[text] = scales[text] or text:GetTextScale()
            text:SetTextScale(scales[text] * size / 100)
        elseif scales[text] then
            text:SetTextScale(scales[text])
            scales[text] = nil
        end
        if bar.kind ~= "mana" then
            if settings and Fonts.Changes(Fonts.KEEP, outline, smooth) then
                Fonts.Set(text, nil, nil, outline, smooth)
            else
                Fonts.Restore(text)
            end
        end
    end
end

local function paint(frame)
    eachBar(frame, paintBar)
end

-- All but the color. Taller Health Bar hangs the target's texts by their size.
local function lay(frame)
    eachBar(frame, placeBar)
    eachBar(frame, styleBar)
    internal.Tall.PlaceTexts(frame)
end

module.preview = {
    stage = "unitframes",
    situations = { "target", "low" },
    show = { low = false }, -- it's worth a look, but the numbers are to be seen in their other colors first
    paint = function(stage, on)
        sampleOn = on
        for _, frame in ipairs(stage.frames) do
            paint(frame)
            lay(frame)
        end
    end,
}

local function layAll()
    eachFrame(lay)
end

local function update()
    eachFrame(paint)
    ns.AfterCombat(layAll)
end

---Gives the texts of a frame's bars the look the options say, for Druid Mana Bar once it has made its
---own.
---@param frame table PlayerFrame or the preview's sample player
function internal.StyleBarText(frame)
    if not frame.sample then
        frameOf("player")
    end
    if settingsOf(frame) then
        paint(frame)
        lay(frame)
    end
end

-- Only one kind of bar's color, on its unit's event.
local function paintKind(unit, health)
    eachFrame(function(frame)
        if frame.unit == unit then
            eachBar(frame, function(holder, bar, settings)
                if (bar.kind == "health") == health then
                    paintBar(holder, bar, settings, frame)
                end
            end)
        end
    end)
end

local function onHealth(_, unit)
    paintKind(unit, true)
end

local function onPower(_, unit)
    paintKind(unit, false)
end

-- Someone else on the frame, which no health or power event may follow.
local function onUnit(frame)
    if keyOf[frame] then
        paint(frame)
    end
end

-- Blizzard has just put a text back where it has it.
local function onPlaced(frame)
    if settingsOf(frame) then
        eachBar(frame, placeBar)
    end
end

local function onFocusSize(frame)
    if settingsOf(frame) then
        paint(frame) -- a new font brings its own color
        lay(frame)
    end
end

local function hookFrames()
    for _, name in ipairs({ "TargetFrame", "FocusFrame" }) do
        module:Hook(_G[name], "UpdateHealthBarVisuals", onPlaced)
    end
    module:Hook(_G.FocusFrame, "SetSmallSize", onFocusSize)
    for index = 1, MEMBERS do
        local member = frameOf("party", index)
        module:Hook(member, "UpdateHealthBarTextAnchors", onPlaced)
        module:Hook(member, "UpdateManaBarTextAnchors", onPlaced)
    end
end

-- The party's frames were made, or there are more of them.
local function onPartyShow()
    hookFrames()
    update()
end

-- The bars' events are heard only for the frames whose color follows them.
local HEALTH_EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH" }
local POWER_EVENTS = { "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }
local function listen(events, fn, option)
    for _, event in ipairs(events) do
        module:Off(event, fn)
        for key, groups in pairs(UNITS) do
            if module:Covers(key) and module:For(key)[option] == "left" and ns.HasEvent(event) then
                for _, units in ipairs(groups) do
                    module:OnUnit(event, units, fn)
                end
            end
        end
    end
end

local function syncEvents()
    listen(HEALTH_EVENTS, onHealth, "healthTextColor")
    listen(POWER_EVENTS, onPower, "powerTextColor")
end

function module:OnEnable()
    hookFrames()
    self:Hook("UnitFrame_Update", onUnit)
    self:HookScript(_G.PartyFrame, "OnShow", onPartyShow)
    syncEvents()
    update()
end

function module:OnOptionChanged()
    syncEvents()
    update()
end
Fonts.Follow(module, update)

-- module.enabled is already false here, so every text goes back to Blizzard's.
function module:OnDisable()
    update()
end
