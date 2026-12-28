-- Tooltips' Health Bar: a unit's health written on the health bar under its tooltip, or the bar hidden.
local _, ns = ...

local ipairs, pcall = ipairs, pcall
local format = string.format
local Enum, UnitExists, GameTooltip, UnitHealth = Enum, UnitExists, GameTooltip, UnitHealth
local UnitHealthMax, UnitHealthPercent = UnitHealthMax, UnitHealthPercent
local UnitIsDeadOrGhost, CurveConstants = UnitIsDeadOrGhost, CurveConstants
local AbbreviateLargeNumbers, AbbreviateNumbers = AbbreviateLargeNumbers, AbbreviateNumbers

local L = ns.L
local readable = ns.IsReadable

local internal = ns.modules.Tooltips.internal
local module = ns.modules.Tooltips:NewPart({
    key = "healthBar", name = L.TOOLTIPS_HEALTH, description = L.TOOLTIPS_HEALTH_DESC,
    section = L.TOOLTIPS_HEALTH,
}, {
    hideHealthBar = false, -- hide the health bar under unit tooltips
    healthText = "both", -- on the health bar: "off", "percent", "value", "both"
    healthFit = "shorten", -- when the text is wider than the bar: "shorten" it, or "widen" the tooltip
    healthOutline = "global", -- ns.Fonts.GLOBAL: Text Style's, else the bar text's own (TextStatusBarText)
    healthSmooth = "global", -- Slug text on top of the outline: ns.Fonts.GLOBAL, "on", or "off"
})
ns.Fonts.Follow(module, function(self)
    self:OnOptionChanged("healthOutline")
end)

module:AddOptions(ns.Options({
    { key = "hideHealthBar", name = L.TOOLTIPS_HIDE_HEALTH_BAR,
        description = L.TOOLTIPS_HIDE_HEALTH_BAR_DESC, added = "0.9.0" },
    {
        key = "healthText", name = L.TOOLTIPS_HEALTH_TEXT, description = L.TOOLTIPS_HEALTH_TEXT_DESC,
        added = "1.10.0",
        choices = {
            { "off", L.TOOLTIPS_HEALTH_TEXT_OFF },
            { "percent", L.TOOLTIPS_HEALTH_TEXT_PERCENT },
            { "value", L.TOOLTIPS_HEALTH_TEXT_VALUE },
            { "both", L.TOOLTIPS_HEALTH_TEXT_BOTH },
        },
        conflicts = {
            { key = "hideHealthBar", text = L.TOOLTIPS_HEALTH_TEXT_CONFLICT,
                when = function(db) return db.healthText ~= "off" and db.hideHealthBar end },
        },
    },
    {
        key = "healthFit", name = L.TOOLTIPS_HEALTH_FIT, description = L.TOOLTIPS_HEALTH_FIT_DESC,
        added = "1.10.0", requires = "healthText",
        choices = {
            { "shorten", L.TOOLTIPS_HEALTH_FIT_SHORTEN },
            { "widen", L.TOOLTIPS_HEALTH_FIT_WIDEN },
        },
    },
    ns.Fonts.TextOptions("health",
        { requires = "healthText", added = "2.0.0" }),
}))

-- Health Text: a font string of ours on GameTooltip's health bar, with the health of the unit the
-- tooltip shows. Blizzard fills the bar from the unit's GUID every frame (GameTooltipUnitHealthBarMixin,
-- Blizzard_GameTooltip/Mainline/GameTooltip.lua), so the text is written again whenever its value
-- changes. Health is secret in combat and instances: it only ever goes to SetFormattedText, which
-- takes a secret, and to the game's own percent and number helpers, under pcall in case this
-- client's don't take one (as Druid Mana Bar does). Nothing here is compared or added up.
local healthString -- made the first time the option is on
local healthMeasure -- a hidden twin of healthString, for measuring plain text
local healthUnit -- the unit GameTooltip shows, while it shows one
local widened -- the minimum width we gave GameTooltip for the text, while it's ours

-- The text is wider than a tooltip with a short name ("Bor'dorc", "Level 60"), and hung out past
-- both its sides. So the tooltip is given a minimum width the text fits in (as Movable Windows'
-- steady tooltips give one, and take it off the same way). The game lays out what's inside the tooltip at that width and puts its
-- edges around it, and the bar spans those, so the bar comes out a little wider than the text.
-- The text itself may be secret, so it's never measured: a plain sample the same shape is, the
-- max in both places (the health under it is no wider) and 100%. A secret max is measured as
-- "888,888", wider than anything below a million and about as wide as a raid boss's.
--
-- If the Text Doesn't Fit says which: Shorten Text (the default) leaves the tooltip its size and
-- writes the text shorter, a step at a time until the sample fits the bar: the numbers in short
-- ("4.4K / 4.4K (100%)"), then the health without its max ("4.4K (100%)"), then the least there
-- is. Widen Tooltip gives the minimum width first, kept modest, and then shortens only if the
-- text still doesn't fit.
local HEALTH_MARGIN = 2 -- px each side between the text and the bar's ends
local SECRET_SAMPLE = 88888 -- a secret max is measured as this: wide enough for most of the game
local TOOLTIP_PADDING = 12 -- px the tooltip's edges add around its minimum width, less the bar's inset

-- The steps of each Health Text choice, longest first: the format, whether its numbers are in
-- short, and how many of health and max it writes before the percent.
local HEALTH_STEPS = {
    both = {
        { text = "%s / %s (%.0f%%)", short = false, count = 2 },
        { text = "%s / %s (%.0f%%)", short = true, count = 2 },
        { text = "%s (%.0f%%)", short = true, count = 1 },
        { text = "%.0f%%", short = true, count = 0 },
    },
    value = {
        { text = "%s / %s", short = false, count = 2 },
        { text = "%s / %s", short = true, count = 2 },
        { text = "%s", short = true, count = 1 },
    },
    percent = {
        { text = "%.0f%%", short = true, count = 0 },
    },
}
local healthStep = 1 -- the step the tooltip's unit is written at

-- A number as a step writes it: in short ("4.4K") or as the game's bars do ("4,365"). Under
-- pcall, since the value may be secret and this client's helper may not take one; nil then.
---@return boolean ok
---@return any text never tested here: it may be secret
local function healthNumber(value, short)
    local fn = short and AbbreviateNumbers or AbbreviateLargeNumbers
    if not fn then
        return false, nil
    end
    return pcall(fn, value)
end

-- A plain text the shape and width of a step's, for measuring.
local function healthSample(step, unit)
    local maxHealth = UnitHealthMax(unit)
    if not ns.IsNumber(maxHealth) then
        maxHealth = SECRET_SAMPLE
    end
    local ok, shown = healthNumber(maxHealth, step.short)
    if not (ok and ns.IsText(shown, true)) then
        shown = ns.Text.Number(maxHealth)
    end
    if step.count == 2 then
        return format(step.text, shown, shown, 100)
    elseif step.count == 1 then
        return format(step.text, shown, 100)
    end
    return format(step.text, 100)
end

local function sampleWidth(step, unit)
    healthMeasure:SetText(healthSample(step, unit))
    local width = healthMeasure:GetStringWidth() -- no width set, so never cut short
    return ns.IsNumber(width) and math.ceil(width) or nil
end

local function unwiden()
    if widened then
        local minimum = GameTooltip:GetMinimumWidth()
        if ns.IsNumber(minimum) and minimum == widened then
            GameTooltip:SetMinimumWidth(0)
        end
        widened = nil
    end
end

-- Runs in the unit tooltip's post call, before the game shows (and lays out) the tooltip.
local function widenForHealth(mode, unit)
    local width = sampleWidth(HEALTH_STEPS[mode][1], unit)
    local minimum = GameTooltip:GetMinimumWidth()
    if not (width and ns.IsNumber(minimum)) then
        return
    end
    local wanted = width + 2 * HEALTH_MARGIN - TOOLTIP_PADDING
    if wanted > minimum then
        GameTooltip:SetMinimumWidth(wanted)
        widened = GameTooltip:GetMinimumWidth() -- as the game keeps it
    end
end

-- Writes the health at the step chosen. The values may be secret: they only go to the game's
-- number helpers and SetFormattedText.
local function setHealth(mode, health, maxHealth, percent)
    local steps = HEALTH_STEPS[mode]
    local step = steps[healthStep] or steps[#steps]
    if step.count == 0 then
        healthString:SetFormattedText(step.text, percent)
        return
    end
    local okHealth, shownHealth = healthNumber(health, step.short)
    local okMax, shownMax = healthNumber(maxHealth, step.short)
    if not okHealth then
        shownHealth = health
    end
    if not okMax then
        shownMax = maxHealth
    end
    if step.count == 2 then
        healthString:SetFormattedText(step.text, shownHealth, shownMax, percent)
    else
        healthString:SetFormattedText(step.text, shownHealth, percent)
    end
end

local function updateHealthText()
    if not healthString then
        return
    end
    local mode = module.enabled and module.db.healthText or "off"
    local unit = healthUnit
    if mode == "off" or not unit then
        healthString:SetText("")
        return
    end
    local exists = UnitExists(unit)
    if not (readable(exists) and exists) then
        return -- the mouse has left the unit: the bar and its text are on their way out
    end
    -- A corpse or a ghost gets no text: "0 / 3,351" on an empty bar says nothing. The bar's value
    -- changes when the unit dies or comes back, which writes the text again. The game doesn't mark
    -- this flag secret, but a secret one leaves the text on rather than guess.
    if ns.IsTrue(UnitIsDeadOrGhost(unit)) then
        healthString:SetText("")
        return
    end
    local percentOk, percent = false, nil
    if mode ~= "value" then
        local scale = CurveConstants and CurveConstants.ScaleTo100
        if UnitHealthPercent and scale then
            percentOk, percent = pcall(UnitHealthPercent, unit, true, scale)
        end
    end
    if mode == "percent" then
        if not percentOk then
            healthString:SetText("")
            return
        end
        healthString:SetFormattedText("%.0f%%", percent)
    elseif mode == "both" and percentOk then
        setHealth("both", UnitHealth(unit), UnitHealthMax(unit), percent)
    else
        mode = "value" -- Both with no percent to be had is written as the numbers alone
        setHealth("value", UnitHealth(unit), UnitHealthMax(unit))
    end
    return mode -- the text is on, written as this choice
end

-- Picks the longest step whose sample fits the bar as it is now, and writes the text at it. The
-- bar's width is the tooltip's, known only once the game has laid the tooltip out, so this runs
-- again whenever the bar changes size.
local function fitHealthText()
    local unit = healthUnit
    if not (healthString and unit) then
        return
    end
    local mode = updateHealthText()
    local steps = mode and HEALTH_STEPS[mode]
    local width = GameTooltip.StatusBar:GetWidth()
    if not (steps and ns.IsNumber(width) and width > 0) then
        return
    end
    local step = #steps
    for i = 1, #steps do
        local needs = sampleWidth(steps[i], unit)
        if not needs or needs + 2 * HEALTH_MARGIN <= width then
            step = i
            break
        end
    end
    if step ~= healthStep then
        healthStep = step
        updateHealthText()
    end
end

-- The text's Outline and Smooth Text, on the one measured with too so the fit stays true.
local function styleHealthText()
    if not healthString then
        return
    end
    local db = module.db
    for _, text in ipairs({ healthString, healthMeasure }) do
        ns.Fonts.Set(text, nil, nil, db.healthOutline, db.healthSmooth)
    end
end

local function healthTextFor(unit)
    healthUnit = unit
    if not healthString and module.db.healthText ~= "off" then
        local bar = GameTooltip.StatusBar
        if not bar then
            return
        end
        healthString = bar:CreateFontString(nil, "OVERLAY", "TextStatusBarText")
        healthString:SetPoint("CENTER", bar, "CENTER", 0, 0)
        healthMeasure = bar:CreateFontString(nil, "OVERLAY", "TextStatusBarText")
        healthMeasure:Hide()
        module:HookScript(bar, "OnValueChanged", updateHealthText)
        module:HookScript(bar, "OnSizeChanged", fitHealthText)
        styleHealthText()
    end
    healthStep = 1
    local mode = updateHealthText()
    -- A faded bar (Hide Health Bar) shows no text, so there's nothing to make room for.
    if mode and not module.db.hideHealthBar then
        if module.db.healthFit == "widen" then
            widenForHealth(mode, unit)
        end
        -- At the bar's width from the last tooltip, until the game lays this one out and the
        -- bar's size change fits it again; a tooltip the same width as the last gets no change.
        fitHealthText()
    end
end

-- On every OnTooltipCleared, before the next thing the tooltip shows, which may have no bar.
local function clearHealthText()
    healthUnit = nil
    unwiden()
    if healthString then
        healthString:SetText("")
    end
end

-- Hide Health Bar: GameTooltip.StatusBar hangs under the tooltip and shows, hides, and fills
-- itself from a unit's GUID on every unit tooltip (GameTooltipUnitHealthBarMixin, with secure
-- methods because the health may be secret). Fading it leaves all of that to Blizzard: nothing
-- reads the bar, hooks it, or runs when it shows.
local function fadeHealthBar(hide)
    local bar = GameTooltip.StatusBar
    if bar then
        bar:SetAlpha(hide and 0 or 1)
    end
end

local function onUnit(tooltip, data)
    if tooltip ~= GameTooltip or internal.HiddenInCombat(tooltip)
        or not (healthString or module.db.healthText ~= "off") then
        return
    end
    local unit = data and internal.Unit(tooltip)
    if unit then
        healthTextFor(unit)
    end
end

function module:OnEnable()
    styleHealthText() -- made before, under another profile's options
    self:TooltipPostCall(Enum.TooltipDataType.Unit, onUnit)
    self:HookScript(GameTooltip, "OnTooltipCleared", clearHealthText)
    fadeHealthBar(self.db.hideHealthBar)
end

function module:OnDisable()
    fadeHealthBar(false)
    clearHealthText()
end

function module:OnOptionChanged(key)
    if key == "hideHealthBar" then
        fadeHealthBar(self.db.hideHealthBar)
        if self.db.hideHealthBar then
            unwiden()
        end
    elseif key == "healthText" or key == "healthFit" then
        if self.db.healthText == "off" or self.db.healthFit ~= "widen" then
            unwiden()
        end
        healthStep = 1
        fitHealthText()
        updateHealthText()
    elseif key == "healthOutline" or key == "healthSmooth" then
        styleHealthText()
        healthStep = 1
        fitHealthText()
    end
end
