-- Buffs and Debuffs' Buff Timers: the time left under your buff and debuff icons as a clock (1:23)
-- instead of Blizzard's rounded "2 m". Blizzard's text keeps running underneath at no alpha and ours
-- sits on top, so when a time can't be read (a secret value in combat) Blizzard's shows again as it
-- was.
local _, ns = ...

local ipairs, pairs, type, setmetatable, floor = ipairs, pairs, type, setmetatable, math.floor
local GetCVarBool = C_CVar and C_CVar.GetCVarBool or GetCVarBool

local L = ns.L
local readable = ns.IsReadable
local clock = ns.Text.Clock

local module = ns.modules.BuffTimers:NewPart({
    key = "timers", name = L.BUFFTIMERS_TITLE, description = L.BUFFTIMERS_DESC,
    section = L.BUFFTIMERS_TITLE,
}, {
    timers = true,
    limit = "10m", -- "1m", "10m", "hour", or "all": which auras get a clock
    outline = "global", -- the clocks: ns.Fonts.GLOBAL, Text Style's, else Blizzard's duration font's own
    smooth = "global", -- Slug text on top of the outline: ns.Fonts.GLOBAL, "on", or "off"
})
module.added = "0.8.0"
-- Blizzard shows its own Duration text only with this CVar on, and so do we (see below); and
-- secret aura times in combat, which we can't show.
module.notice = {
    ns.CVars.OffNotice(module, "buffDurations", L.BUFFTIMERS_BLIZZARD_OFF, L.BUFFTIMERS_BLIZZARD_OFF_DESC),
    { text = L.BUFFTIMERS_NOTICE, description = L.BUFFTIMERS_NOTICE_DESC },
}

module:AddOptions(ns.Options({
    {
        key = "limit", name = L.BUFFTIMERS_LIMIT, description = L.BUFFTIMERS_LIMIT_DESC,
        changed = "0.8.2",
        choices = {
            { "1m", L.BUFFTIMERS_LIMIT_1M },
            { "10m", L.BUFFTIMERS_LIMIT_10M },
            { "hour", L.BUFFTIMERS_LIMIT_1H },
            { "all", L.BUFFTIMERS_LIMIT_ALL },
        },
    },
    ns.Fonts.TextOptions(nil, { added = "2.0.0" }),
}))

local LIMITS = { ["1m"] = 60, ["10m"] = 600, hour = 3600 }
local WARNING = 31 -- Blizzard's BUFF_DURATION_WARNING_TIME, if it's missing

local weak = { __mode = "k" }
local texts = setmetatable({}, weak) -- aura button -> our FontString
-- Aura button -> what its clock shows (the rounded seconds and the color, as one number), or nil
-- while Blizzard's text shows. The clock changes once a second; it's looked at ten times a second.
local showing = setmetatable({}, weak)

-- Blizzard's own text is on: read at turning on and when the CVar changes, not every frame.
local durationsOn = false

local function readCVar()
    durationsOn = GetCVarBool("buffDurations") and true or false
end

local function restore(button)
    local text = texts[button]
    if text then
        text:Hide()
    end
    button.Duration:SetAlpha(1)
    showing[button] = nil
end

-- Sets a button's clock from the time left Blizzard keeps on it. Blizzard shows its Duration text
-- only with the "buffDurations" CVar on, so we do too; a `sample` on the module's page shows its
-- time whatever the CVar says.
local function update(button, timeLeft, sample)
    local limit = LIMITS[module.db.limit]
    if not (readable(timeLeft) and timeLeft and (durationsOn or sample)
        and (not limit or timeLeft < limit)) then
        if showing[button] then
            restore(button)
        end
        return
    end
    -- Blizzard's colors: white in the last half minute, gold before.
    local warn = timeLeft < (BUFF_DURATION_WARNING_TIME or WARNING)
    local shown = floor(timeLeft + 0.5) * 2 + (warn and 1 or 0)
    local duration = button.Duration
    if showing[button] == shown then
        duration:SetAlpha(0) -- in case Blizzard showed its text again; the rest is as it was
        return
    end
    showing[button] = shown
    local text = texts[button]
    if not text then
        text = button:CreateFontString(nil, "OVERLAY")
        text:SetPoint("TOP", duration, "TOP")
        text:SetFontObject(duration:GetFontObject())
        ns.Fonts.Apply(text, nil, nil, module.db.outline, module.db.smooth)
        texts[button] = text
    end
    text:SetText(clock(timeLeft))
    local color = warn and HIGHLIGHT_FONT_COLOR or NORMAL_FONT_COLOR
    text:SetTextColor(color.r, color.g, color.b)
    text:Show()
    duration:SetAlpha(0)
end

local function onCVarUpdate(_, name)
    if type(name) == "string" and name:lower() == "buffdurations" then
        readCVar()
    end
end

-- An aura with no end hides Blizzard's text and stops counting without UpdateDuration.
-- A secret time left (in combat) leaves Blizzard's own text, as `update` does.
local function expiration(button)
    local timeLeft = button.timeLeft
    if not readable(timeLeft) or not timeLeft then
        restore(button)
    end
end

-- Blizzard's buff and debuff buttons (made once when the frames load) and the big deadly debuff.
local function buttons()
    local list = {}
    for _, frame in ipairs({ BuffFrame, DebuffFrame }) do
        for _, button in ipairs(frame and frame.auraFrames or {}) do
            list[#list + 1] = button
        end
    end
    if DeadlyDebuffFrame then
        list[#list + 1] = DeadlyDebuffFrame.Debuff
    end
    return list
end

-- The clocks are set a few times a second, not after each of Blizzard's own updates: each button
-- counting down runs AuraButtonMixin:OnUpdate every frame, writing `button.timeLeft` (nil for an
-- aura with no end) and calling UpdateDuration (Blizzard_BuffFrame/BuffFrame.lua, `forever`
-- branch), so a hook on UpdateDuration ran ~360 times a second with a few buffs up (the Profiler,
-- 2026-11-29). The clock shows whole seconds, so a tenth of a second late is never seen.
local TICK = 0.1
local auraButtons = {} -- the buttons whose clocks we set, read at turning on
local ticker

local function tick()
    for _, button in ipairs(auraButtons) do
        if button:IsShown() then
            update(button, button.timeLeft)
        elseif showing[button] then
            restore(button)
        end
    end
end

-- Edit Mode's example auras, and buttons left without an aura, don't count down through
-- UpdateDuration, so our clock would stay as it was.
local function afterAuraButtons(frame)
    for _, button in ipairs(frame.auraFrames or {}) do
        if texts[button] and (button.isExample or not button:IsShown()) then
            restore(button)
        end
    end
end

-- The sample buffs on the module's page: each one's clock set by `update` from the time the stage
-- counts down.
function ns.modules.BuffTimers.internal.PaintClocks(stage, on)
    for _, button in ipairs(stage.buffs) do
        if on then
            update(button, button.timeLeft, true)
        else
            restore(button)
        end
    end
end

function module:OnEnable()
    readCVar()
    self:On("CVAR_UPDATE", onCVarUpdate)
    auraButtons = {}
    for _, button in ipairs(buttons()) do
        if type(button.UpdateDuration) == "function" and button.Duration then
            auraButtons[#auraButtons + 1] = button
            self:Hook(button, "UpdateExpirationTime", expiration)
        end
    end
    ticker = ticker or ns.Frames.Watcher(self, TICK, tick)
    ticker:Show()
    self:Hook(BuffFrame, "UpdateAuraButtons", afterAuraButtons)
    self:Hook(DebuffFrame, "UpdateAuraButtons", afterAuraButtons)
end

-- Every clock made so far, at the Outline and Smooth Text set now.
local function styleTexts()
    for _, text in pairs(texts) do
        ns.Fonts.Apply(text, nil, nil, module.db.outline, module.db.smooth)
    end
end
ns.Fonts.Follow(module, styleTexts)

function module:OnOptionChanged(key)
    if key == "outline" or key == "smooth" then
        styleTexts()
    end
end

function module:OnDisable()
    if ticker then
        ticker:Hide()
    end
    for button in pairs(texts) do
        restore(button)
    end
end
