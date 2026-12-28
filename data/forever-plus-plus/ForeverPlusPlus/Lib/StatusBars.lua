-- Blizzard's status tracking bars (experience, reputation): the divider lines over them, which a
-- module can take off its bar. The lines belong to a bar's container, not the bar (Edit Mode's
-- two containers each show one bar at a time), so one place decides for each container: its lines
-- are faded out while the bar it shows is one a module wants solid. Nothing is hooked until a
-- module asks. From Blizzard_StatusTrackingBar (Mainline/StatusTrackingManagerOverrides.lua,
-- Forever build 70938). And a font string of ours over each bar of a kind, for a module that
-- shows its own bar text (see Our text over a bar).
local _, ns = ...

local ipairs, pairs, setmetatable, hooksecurefunc = ipairs, pairs, setmetatable, hooksecurefunc
local CreateFrame, type = CreateFrame, type

local StatusBars = {}
ns.StatusBars = StatusBars

-- Bar kind ("Experience", "Reputation") -> { module, key }: whose setting says its bar is solid.
local wanted = {}

-- Whether the module that owns a kind of bar has it solid.
local function wantsSolid(kind)
    local owner = wanted[kind]
    return owner and owner.module.enabled and owner.module.db[owner.key] and true or false
end
local hooked = setmetatable({}, { __mode = "k" }) -- containers and bars already hooked

-- Whether the container shows a bar its module wants solid.
local function solid(container)
    local kinds = StatusTrackingBarInfo and StatusTrackingBarInfo.BarsEnum
    if not (kinds and container.bars) then
        return false
    end
    for kind in pairs(wanted) do
        local bar = kinds[kind] and container.bars[kinds[kind]]
        if bar and bar:IsShown() and wantsSolid(kind) then
            return true
        end
    end
    return false
end

local apply

-- At login the lines came back after ours were faded, with nothing of the above run again
-- (in game, 2026-11-16: 19 lines at alpha 1 beside a shown bar that was solid; reported again
-- 2026-12-02, on a first login). So every change is also looked at a frame later and a second
-- later, the container's own fades say when they start and end, and while a bar is solid a watcher
-- looks twice a second (see watch), so whatever puts the lines back, they don't stay.
local nextFrame = ns.Frames.Coalesce(function() apply() end)
local settled = ns.Frames.Coalesce(function() apply() end, 1)
local function onChange()
    apply()
    nextFrame()
    settled()
end

local WATCH = 0.5 -- seconds between the watcher's looks
local ANIMATIONS = { "FadeInAnimation", "FadeOutAnimation", "MaxLevelFadeOutAnimation" }

local listening
local watcher -- our own frame, shown (so its OnUpdate runs) only while a bar is solid

-- Whether any bar is wanted solid.
local function anyWanted()
    for kind in pairs(wanted) do
        if wantsSolid(kind) then
            return true
        end
    end
    return false
end

-- Sets each container's lines to what its bar wants. Only a line that's wrong is written.
local function paint(manager)
    for _, container in ipairs(manager.barContainers) do
        -- Made by UpdateDividers the first time it runs, not in the container's XML.
        local pool = container["HorizontalDividersPool"] ---@type table?
        if pool then
            local alpha = solid(container) and 0 or 1
            for divider in pool:EnumerateActive() do
                if divider:GetAlpha() ~= alpha then
                    divider:SetAlpha(alpha)
                end
            end
        end
    end
end

-- The watcher's look: the lines again, with nothing hooked or queued.
local function watch()
    local manager = StatusTrackingBarManager
    if manager and manager.barContainers then
        paint(manager)
    end
end

local function hook(manager)
    if not hooked[manager] then
        hooked[manager] = true
        -- Blizzard picks each container's bar here, and lays the lines out again here.
        if manager.UpdateBarsShown then
            hooksecurefunc(manager, "UpdateBarsShown", onChange)
        end
        if manager.CheckForLayoutChange then
            hooksecurefunc(manager, "CheckForLayoutChange", onChange)
        end
    end
    for _, container in ipairs(manager.barContainers) do
        if not hooked[container] then
            hooked[container] = true
            -- Blizzard lays the lines out again when the bar's width changes.
            hooksecurefunc(container, "UpdateDividers", onChange)
            -- The bar is swapped inside the container's fades, which outlast a fixed wait.
            for _, key in ipairs(ANIMATIONS) do
                local animation = container[key]
                if animation and animation.HookScript then
                    animation:HookScript("OnPlay", onChange)
                    animation:HookScript("OnFinished", onChange)
                    animation:HookScript("OnStop", onChange)
                end
            end
        end
        -- Each bar by itself: a container found before its bars were made gets them later.
        for _, bar in pairs(container.bars or {}) do
            if not hooked[bar] then
                hooked[bar] = true
                bar:HookScript("OnShow", onChange)
                bar:HookScript("OnHide", onChange)
            end
        end
    end
end

function apply()
    local manager = StatusTrackingBarManager
    if not (manager and manager.barContainers) then
        return
    end
    if not listening then
        listening = true
        -- Blizzard picks and shows the bars here, after the modules have turned on.
        ns.On("PLAYER_ENTERING_WORLD", onChange)
        ns.On("LOADING_SCREEN_DISABLED", onChange)
    end
    hook(manager)
    paint(manager)
    local wants = anyWanted()
    if wants and not watcher then
        watcher = CreateFrame("Frame")
        watcher:SetScript("OnUpdate", ns.Frames.Throttled(WATCH, watch))
    end
    if watcher then
        watcher:SetShown(wants)
    end
end

---Fades each container's divider lines out or back in, for what it shows now. A module calls it
---when it turns on or off and when an option it gave `StatusBars.Solid` changes.
function StatusBars.Refresh()
    onChange()
end

---Says whose setting takes the divider lines off a kind of bar: they're off while the module is on
---with the setting true. The module calls `StatusBars.Refresh()` as above.
---@param module table the module, or the part
---@param kind string a key of `StatusTrackingBarInfo.BarsEnum`: "Experience" or "Reputation"
---@param key string the setting
function StatusBars.Solid(module, kind, key)
    wanted[kind] = { module = module, key = key }
end

-- Our text over a bar ------------------------------------------------------------------------------
-- A module that shows its own text on a bar (XP Bar Text, Reputation Bar Text) hides Blizzard's
-- bar text's frame and shows a font string of ours, in the same font and spot, instead. Each
-- container has its own bar of each kind, so each gets one.

local textsOf = {} -- bar kind -> { bars = the bars found, in order, texts = bar -> our font string }

---A font string of ours over one bar, hidden, in Blizzard's bar text's font and spot: for a bar of
---Blizzard's (`Texts` makes them) and for a sample of one (`Lib/Previews.lua`'s status bar stage).
---@param bar table a bar with `OverlayFrame`
---@param sample? boolean a sample on a Settings page, which stays in the page's strata
---@return table text
function StatusBars.NewText(bar, sample)
    -- Our own frame like Blizzard's OverlayFrame, so that one (holding only Blizzard's
    -- text) can be hidden while ours shows. Hidden, not alpha 0: on Forever something
    -- outside Lua put its alpha back to 1 just after login (2026-10-13).
    local holder = CreateFrame("Frame", nil, bar)
    if not sample then
        holder:SetFrameStrata("MEDIUM") -- Blizzard's bar text's
    end
    holder:SetAllPoints(bar.OverlayFrame)
    -- Above the bar's divider lines and border, as Blizzard's text is.
    holder:SetFrameLevel(bar.OverlayFrame:GetFrameLevel() + 1)
    local ours = holder:CreateFontString(nil, "ARTWORK", "TextStatusBarText")
    ours:SetDrawLayer("ARTWORK", 5)
    ours:SetPoint("CENTER", holder, "CENTER", 0, 0)
    ours:Hide()
    return ours
end

---A sample bar's divider lines, off while it's `solid`: the status bar stage's bars, in a module's
---`preview.paint`.
---@param bar table a sample bar with `dividers`
---@param solid any
function StatusBars.SampleSolid(bar, solid)
    local alpha = solid and 0 or 1
    for _, line in ipairs(bar.dividers) do
        line:SetAlpha(alpha)
    end
end

local SAMPLE_MARGIN = 24 -- the bar's room past a sample's text, both ends together

---Makes the status bar stage's bars wide enough for a sample's text of ours, where it's wider
---than they are: a sample bar is as wide as the page, narrower than the game's, which has room
---for the longest line. The stage then slides the wider bars from end to end (`stage.Widen`), so
---the text keeps its size and its one line. In a module's `preview.paint`, after it writes the
---text. Returns whether the bars grew, for the module to draw again what it sized to the bar.
---@param stage table the status bar stage
---@param text table|number the font string `NewText(bar, true)` made, or how wide the text is
---@return boolean
function StatusBars.FitSample(stage, text)
    local wide = type(text) == "number" and text or text:GetStringWidth()
    return ns.IsNumber(wide) and stage.Widen(wide + SAMPLE_MARGIN) or false
end

---Our font string over each container's bar of `kind`, made the first time a bar is found, so
---calling it again makes only what's missing. Nil when the bars can't be found yet (before
---Blizzard_StatusTrackingBar has loaded). The tables are the same on every call: the module hooks
---the bars in `bars`, sets and shows its text in `texts[bar]`, and hides it again with
---`bar.OverlayFrame` shown once it turns off.
---@param kind string a key of `StatusTrackingBarInfo.BarsEnum`: "Experience" or "Reputation"
---@param needs? fun(bar: table): any more a bar must have to get one
---@param made? fun(bar: table) called right after a bar gets its font string
---@return table? bars
---@return table? texts
function StatusBars.Texts(kind, needs, made)
    local manager = StatusTrackingBarManager
    local index = StatusTrackingBarInfo and StatusTrackingBarInfo.BarsEnum
        and StatusTrackingBarInfo.BarsEnum[kind]
    if not (manager and manager.barContainers and index) then
        return nil, nil
    end
    local own = textsOf[kind]
    if not own then
        own = { bars = {}, texts = setmetatable({}, { __mode = "k" }) }
        textsOf[kind] = own
    end
    local bars, texts = own.bars, own.texts
    for _, container in ipairs(manager.barContainers) do
        local bar = container.bars and container.bars[index]
        if bar and bar.OverlayFrame and bar.OverlayFrame.Text and not texts[bar]
            and (not needs or needs(bar)) then
            texts[bar] = StatusBars.NewText(bar)
            if made then
                made(bar)
            end
            bars[#bars + 1] = bar
        end
    end
    return bars, texts
end
