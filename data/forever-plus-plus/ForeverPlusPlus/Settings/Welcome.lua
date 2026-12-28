-- The one window a fresh install shows, at its first login: the presets side by side, each with
-- what it says it does, how many modules it turns on, and a few of them by name, and one Start
-- button. Every module is off until then, and closing the window (its X, or Escape) leaves them
-- off. What the cards say is worked out in Model.lua (Model.WelcomeCards).
--
-- With the controller interface on it's a popup instead (Lib/Confirm.lua), which the controller's
-- buttons reach.
local _, ns = ...

local CreateFrame, ipairs, max = CreateFrame, ipairs, math.max
local L = ns.L
local S = ns.SettingsUI
local Model = ns.SettingsModel
local Frames, Colors = ns.Frames, ns.Colors

local NAME = "ForeverPlusPlusWelcome" -- a global name, so Escape closes it
local CARD, GAP, SIDE, PAD = 252, 10, 14, 16 -- a card's width, between two, beside them, and inside one
local TOP, BOTTOM = 60, 28 -- the window's own art over and under its sunken box
local UNPICKED = { 0.4, 0.4, 0.4 } -- the border of a card that isn't picked
local window
local trying -- opened from the Debug page: Start changes nothing

-- What Start does with a card picked: the preset, and for All Modules Off the Settings page, where
-- the modules are turned on one at a time.
local function start(card)
    if card.preset == "off" then
        ns.UsePreset("off")
        ns.OpenSettings()
    elseif card.preset then
        ns.UsePreset(card.preset)
    else
        ns.ApplyPreset()
    end
end

local function text(card, font, y, words)
    local line = card:CreateFontString(nil, "OVERLAY", font)
    line:SetPoint("TOPLEFT", PAD, -y)
    line:SetWidth(CARD - PAD * 2)
    line:SetJustifyH("LEFT")
    line:SetText(words)
    return line, y + line:GetStringHeight()
end

-- One preset's card, a button as big as its box. Returns it and how high its text is.
local function newCard(parent, card, pick)
    -- The box is beside the button, not in it: a child would be drawn over the button's own text.
    local box = Frames.StyledBox(parent)
    local button = CreateFrame("Button", nil, parent)
    button:SetWidth(CARD)
    button:SetFrameLevel(box:GetFrameLevel() + 5)
    box:SetAllPoints(button)
    local function fill(layer, r, g, b, a)
        local texture = button:CreateTexture(nil, layer)
        texture:SetPoint("TOPLEFT", 4, -4)
        texture:SetPoint("BOTTOMRIGHT", -4, 4)
        texture:SetColorTexture(r, g, b, a)
        return texture
    end
    fill("HIGHLIGHT", 1, 1, 1, 0.05)
    local lit = fill("BACKGROUND", Colors.GOLD[1], Colors.GOLD[2], Colors.GOLD[3], 0.08)

    local y = PAD
    button.title, y = text(button, "GameFontNormalLarge", y, card.title)
    local count = button:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    count:SetPoint("TOPLEFT", PAD, -(y + 4))
    count:SetFormattedText(L.HOME_MODULES_ON, card.on, card.total)
    y = y + 4 + count:GetStringHeight()
    local _
    _, y = text(button, "GameFontHighlight", y + 10, card.text)
    button.textBottom = y
    button:SetScript("OnClick", pick)

    ---Lights the card up as the picked one, or not.
    function button.SetPicked(picked)
        local color = picked and Colors.GOLD or UNPICKED
        if box.SetBackdropBorderColor then
            box:SetBackdropBorderColor(color[1], color[2], color[3], 1)
        end
        local title = picked and Colors.GOLD or { 1, 1, 1 }
        button.title:SetTextColor(title[1], title[2], title[3])
        lit:SetShown(picked)
    end
    return button
end

-- The few modules a card names, each with the game's check mark, from `y` down. Returns where they end.
local function addNames(button, card, y)
    for _, name in ipairs(card.names) do
        local check = button:CreateTexture(nil, "ARTWORK")
        check:SetSize(16, 16)
        check:SetPoint("TOPLEFT", PAD - 2, -y)
        Frames.SetArt(check, "common-icon-checkmark", "Interface\\RaidFrame\\ReadyCheck-Ready")
        local line = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        line:SetPoint("LEFT", check, "RIGHT", 6, 0)
        line:SetWidth(CARD - PAD * 2 - 20)
        line:SetJustifyH("LEFT")
        line:SetWordWrap(false)
        line:SetText(name)
        y = y + 20
    end
    if card.more then
        local _
        _, y = text(button, "GameFontDisable", y + 2, card.more)
    end
    return y
end

local function build()
    local cards = Model.WelcomeCards()
    local f = Frames.PortraitWindow(NAME, L.WELCOME_TITLE, {
        width = #cards * (CARD + GAP) - GAP + SIDE * 2 + 10,
        height = 400, -- until the cards' text is measured, below
    })
    local heading = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    heading:SetPoint("TOP", 0, -34)
    heading:SetText(L.WELCOME_HEADING)

    local inset = f.Inset or Frames.Inset(f)
    inset:ClearAllPoints()
    inset:SetPoint("TOPLEFT", 4, -TOP)
    inset:SetPoint("BOTTOMRIGHT", -6, BOTTOM)

    local picked
    local buttons = {}
    local function pick(i)
        picked = i
        for n, button in ipairs(buttons) do
            button.SetPicked(n == i)
        end
    end
    -- The names of every card start on one line, under the longest text, and every card is as high
    -- as the tallest.
    local textBottom, height = 0, 0
    for i, card in ipairs(cards) do
        local button = newCard(inset, card, function() pick(i) end)
        button:SetPoint("TOPLEFT", SIDE + (i - 1) * (CARD + GAP), -SIDE)
        buttons[i] = button
        textBottom = max(textBottom, button.textBottom)
    end
    for i, card in ipairs(cards) do
        height = max(height, addNames(buttons[i], card, textBottom + 14) + PAD)
    end
    for i, button in ipairs(buttons) do
        button:SetHeight(height)
        if cards[i].recommended then
            pick(i)
        end
    end
    f:SetHeight(TOP + SIDE + height + SIDE + BOTTOM)

    local later = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    later:SetPoint("BOTTOMLEFT", 12, 9)
    later:SetText(L.WELCOME_LATER)
    local button = Frames.Button(f, L.WELCOME_START, 120, function()
        f:Hide()
        if not trying then
            start(cards[picked])
        end
    end)
    button:SetPoint("BOTTOMRIGHT", -7, 4)
    return f
end

---Shows the welcome window. `try` is the Debug page's look at it: Start only closes it.
---@param try? boolean
function S.ShowWelcome(try)
    window = window or build()
    trying = try and true or false
    window:Show()
end

---The off base is already in effect. Escape or dismissing the welcome keeps it.
---Called at login (Init.lua), after ns.Start marks the install fresh (`ns.db.pickPreset`).
function ns.OfferPresets()
    if not (ns.db and ns.db.pickPreset) then
        return
    end
    ns.db.pickPreset = nil -- asked once, whatever the answer
    ns.AfterCombat(function()
        if ns.Gamepad.On() then
            ns.ConfirmButtons("PRESETS_WELCOME", L.PRESETS_WELCOME, {
                { text = L.DEFAULTS_RECOMMENDED, fn = function() ns.ApplyPreset() end },
                ns.Presets.MenuButton(ns.UsePreset),
            }, L.PRESETS_OFF)
        else
            S.ShowWelcome()
        end
    end)
end
