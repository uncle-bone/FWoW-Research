-- The Forever++ window: the Settings page (Page.lua) in a window of our own, bigger than Blizzard's
-- panel gives it, opened by /fpp and the Minimap Button. Blizzard's panel keeps the same page, so
-- its search and the game menu's AddOns list still reach us, and both are drawn from the same
-- data. Where the window was left, and the size its corner was dragged to, are kept for the
-- account (`ns.db.settingsWindow`).
--
-- Nothing is made until the window is first opened. The page puts the profile in use and its
-- search box in the strip under the window's title, and has Key Bindings, Profiles, the Changelog,
-- and About as tabs at the right end of its tab row (Page.lua's `window` form).
local _, ns = ...

local pairs, type, rawget, max, min, floor = pairs, type, rawget, math.max, math.min, math.floor
local CreateFrame = CreateFrame
local L = ns.L
local S = ns.SettingsUI

local NAME = "ForeverPlusPlusSettings" -- a global name, so Escape closes it
-- To start with: the player drags its corner, and it's kept. Wide enough that a tall preview goes
-- beside the options (Page.lua's SIDE_OPTIONS), which a window under about 1100 has no room for.
local WIDTH, HEIGHT = 1160, 700
local MIN_WIDTH, MIN_HEIGHT, MAX_WIDTH, MAX_HEIGHT = 960, 460, 1800, 1300
local TOP, BOTTOM, SIDE = 62, 10, 8 -- the window's art around the page: its title, portrait, and the strip under them
local SETTLE = 0.2 -- seconds with no change of size before what's made at a width is made again
local window, page
local settling = {} -- what waits for a drag to settle: its timer -> what to run

-- Where the window was left.
local function saved()
    if type(ns.db.settingsWindow) ~= "table" then
        ns.db.settingsWindow = {}
    end
    return ns.db.settingsWindow
end

---Whether the window is on screen.
---@return boolean
function S.windowShown()
    return window ~= nil and window:IsShown() and true or false
end

---Runs `fn` once `frame` has kept one size for a moment, or as soon as the window's grip is let go.
---For what is made again at each width: the game never frees a frame, so doing that all through a
---drag would leave every one of them behind. Frames.Coalesce won't do, since it counts from the
---first change and so runs over and over while the drag goes on.
---@param frame table
---@param fn fun()
function S.whenSettled(frame, fn)
    local timer = ns.Frames.Timer()
    local function run()
        settling[timer] = nil
        fn()
    end
    frame:HookScript("OnSizeChanged", function()
        settling[timer] = run
        timer:Start(SETTLE, run)
    end)
end

-- The grip was let go: what waits runs now.
local function settle()
    local waiting = settling
    settling = {}
    for timer, run in pairs(waiting) do
        timer:Cancel()
        run()
    end
end

---Shows the window, made the first time, and returns its page (S.NewPage's).
---@return table page
function S.showWindow()
    if not window then
        -- No narrower than its tabs, which a language's longer words can make wider than MIN_WIDTH,
        -- but never wider than the screen for it (the tabs scroll then).
        local least = max(MIN_WIDTH, min(S.LeastWidth() + SIDE * 2, floor(UIParent:GetWidth())))
        window = ns.Frames.PortraitWindow(NAME, L.CHANGELOG_SETTINGS, {
            width = max(WIDTH, least),
            height = HEIGHT,
            strata = "HIGH", -- as Blizzard's panel is: under the popups and menus the page opens
            layout = saved,
            resize = { least, MIN_HEIGHT, max(MAX_WIDTH, least), MAX_HEIGHT }, -- the grip in its bottom right corner
            resized = settle,
        })
        -- Blizzard's Settings panel is a flat dark panel the game shows through a little
        -- (SettingsFrameTemplate's FlatPanelBackgroundTemplate, in PANEL_BACKGROUND_COLOR), not
        -- the rock of a portrait window. Ours takes that look: the rock becomes that color, its
        -- streaks go, and the template's own sunken box, which the page's two replace, is hidden.
        -- The frame is ours, made from Blizzard's template, so changing its regions taints nothing.
        local color = rawget(_G, "PANEL_BACKGROUND_COLOR")
        local r, g, b, a = 0, 0, 0, 0.8
        if type(color) == "table" and type(color.GetRGBA) == "function" then
            r, g, b, a = color:GetRGBA()
        end
        local bg = window.Bg
        if type(bg) == "table" and bg.SetColorTexture then
            bg:SetColorTexture(r, g, b, a)
        end
        if window.TopTileStreaks then
            window.TopTileStreaks:SetAlpha(0)
        end
        if window.Inset then
            window.Inset:Hide()
        end
        local content = CreateFrame("Frame", nil, window)
        content:SetPoint("TOPLEFT", SIDE, -TOP)
        content:SetPoint("BOTTOMRIGHT", -SIDE, BOTTOM)
        -- Over the window's own sunken box, with a level under it free for the page's boxes.
        content:SetFrameLevel(window:GetFrameLevel() + 3)
        -- Sized here too: anchors alone give no width until the next frame, and the page is made
        -- at its frame's width.
        content:SetSize(window:GetWidth() - SIDE * 2, window:GetHeight() - TOP - BOTTOM)
        page = S.NewPage(content, "window")
        S.addLive(page)
        -- The page's rows are made at its width: once a drag of the grip settles, it fits them to
        -- the new one. Its height follows by itself.
        S.whenSettled(content, page.Resize)
    end
    window:Show()
    return page
end
