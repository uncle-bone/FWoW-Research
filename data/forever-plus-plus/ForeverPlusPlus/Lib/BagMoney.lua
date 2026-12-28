-- The money at the bottom of Blizzard's bags as one thing to hover: one tooltip over all of its
-- coins, which every module with something to say there adds its lines to.
--
-- Blizzard draws the amount as a gold, a silver, and a copper button, 4 px apart, each with its own
-- OnEnter and OnLeave (Forever 1.60.1.71619, MoneyFrame.xml and MoneyFrame.lua). A tooltip on the
-- buttons closes in every gap and opens again over the next coin. So a frame of ours lies over the
-- three, and takes the mouse's motion alone: a click still reaches the coin under it, which opens
-- the Currency tab. It's hidden while no module has lines, so the coins are Blizzard's alone then.
local _, ns = ...

local _G, ipairs, max, tremove, tsort = _G, ipairs, math.max, table.remove, table.sort
local CreateFrame, GameTooltip = CreateFrame, GameTooltip

local BagMoney = {}
ns.BagMoney = BagMoney

-- The coins are 13 high in a coin box of 17: the hover is as high as the box.
local EDGE = 2

local hovers = {} -- a bag's name -> our frame over its coins

local function onEnter(hover)
    GameTooltip:SetOwner(hover, "ANCHOR_TOP")
    for index, entry in ipairs(hover.entries) do
        -- showTooltip is Blizzard's: true while the row had no room for every coin. Its own tooltip
        -- with the whole amount can't open under ours, so the first lines say it.
        entry.fn(index == 1 and hover.money.showTooltip == true)
    end
    GameTooltip:Show()
end

local function onLeave(hover)
    if GameTooltip:IsOwned(hover) then
        GameTooltip:Hide()
    end
end

-- Gold stays at the left end of the coins and copper at the right even while they're hidden
-- (MoneyFrame_Update), so the two hold our frame at any amount.
local function newHover(money)
    local gold, silver, copper = money.GoldButton, money.SilverButton, money.CopperButton
    local hover = CreateFrame("Frame", nil, money)
    hover.money, hover.entries = money, {}
    hover:SetPoint("TOPLEFT", gold, "TOPLEFT", 0, EDGE)
    hover:SetPoint("BOTTOMRIGHT", copper, "BOTTOMRIGHT", 0, -EDGE)
    hover:SetFrameLevel(max(gold:GetFrameLevel(), silver:GetFrameLevel(), copper:GetFrameLevel()) + 1)
    hover:SetScript("OnEnter", onEnter)
    hover:SetScript("OnLeave", onLeave)
    hover:SetScript("OnHide", onLeave) -- the bag closed, or the last lines went, under the mouse
    hover:SetMouseMotionEnabled(true)
    hover:SetMouseClickEnabled(false)
    hover:Hide()
    return hover
end

---Sets a module's lines in the tooltip on a bag's money, or takes them out with no `fn`. Does
---nothing on a client whose bag has no such coins.
---@param name string the bag: "ContainerFrame1" (the backpack on its own) or "ContainerFrameCombinedBags"
---@param owner table the module or part the lines are from
---@param order? number where they go among the others': lower is higher up; only with `fn`
---@param fn? function fn(short) adds them to GameTooltip; `short` is true when they come first and the row is too narrow for the whole amount, so they should start with it
function BagMoney.SetLines(name, owner, order, fn)
    local hover = hovers[name]
    if not hover then
        local bag = _G[name]
        local money = bag and bag.MoneyFrame
        if not (fn and money and money.GoldButton and money.SilverButton and money.CopperButton) then
            return
        end
        hover = newHover(money)
        hovers[name] = hover
    end
    local entries = hover.entries
    for index, entry in ipairs(entries) do
        if entry.owner == owner then
            tremove(entries, index)
            break
        end
    end
    if fn then
        entries[#entries + 1] = { owner = owner, order = order or 0, fn = fn }
        tsort(entries, function(a, b) return a.order < b.order end)
    end
    hover:SetShown(#entries > 0)
end
