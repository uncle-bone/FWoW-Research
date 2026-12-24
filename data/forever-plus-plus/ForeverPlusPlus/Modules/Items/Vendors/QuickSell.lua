-- Vendors' Quick Sell: a panel beside the vendor's window, shaped as Quick Post's beside the auction
-- house (the layout Lib/AuctionPanel.lua keeps), listing the items in the bags a vendor pays at
-- least as much for as an auction would (QuickSellRules.lua). A row's click, or its Sell button,
-- sells one stack of the item; a right click hides the item for this character, and the Hidden
-- button at the bottom lists those to bring one back. Sell All, at the bottom under the Sell
-- buttons, asks first, naming what it will sell and for how much, and sells at most as many stacks
-- as the vendor's buyback list holds, so all of them can be bought back.
--
-- Selling is what Blizzard's own right click on a bag item does at a vendor
-- (C_Container.UseContainerItem while the Merchant tab shows), as Auto Sell Junk's is, and never by
-- itself. The slot is read again first, so a stack that moved is never sold in another's place, and
-- a click just after a sale sells nothing when another item has moved under the mouse. Whether the
-- game lets an addon sell in combat is Unverified, so it doesn't then.
local _, ns = ...

local _G, pairs, ipairs, format, concat = _G, pairs, ipairs, string.format, table.concat
local CreateFrame, GameTooltip, GetTime, InCombatLockdown = CreateFrame, GameTooltip, GetTime, InCombatLockdown
local C_Container, C_Item, time = C_Container, C_Item, time

local L = ns.L
local parent = ns.modules.Vendors
local internal = parent.internal
local Prices, AuctionPanel, ItemButtons = ns.Prices, ns.AuctionPanel, ns.ItemButtons

local module = parent:NewPart({
    key = "quickSell", name = L.QUICKSELL_TITLE, description = L.QUICKSELL_DESC,
    section = L.QUICKSELL_TITLE, added = "2.0.0",
}, {
    quickSell = false,
    quickSellMargin = 0, -- percent an auction may pay more than the vendor
    -- Data, per character: [itemID] = true for each item kept off the list.
    quickSellHidden = {},
})
module.perCharacter = { quickSellHidden = true }

module:AddOptions({
    {
        key = "quickSellMargin", name = L.QUICKSELL_MARGIN, description = L.QUICKSELL_MARGIN_DESC,
        min = 0, max = 50, step = 5, format = "%d%%",
    },
})

module.notice = {
    {
        text = L.AUCTIONPRICES_NEEDED,
        description = L.QUICKSELL_NO_PRICES_DESC,
        goTo = { module = "AuctionHouse", key = "auctionPrices" },
        shown = function()
            return not Prices.Available()
        end,
    },
    { text = L.QUICKSELL_LIMITS, description = L.QUICKSELL_LIMITS_DESC },
    ns.Gamepad.LimitedNotice(), -- hiding an item is a right click
}

-- As wide as the auction house's panel, so a row is taller than its rows: the name across the whole
-- row, then a line for each price, how many and "Auction" at their left and the prices in a column.
local ROW_HEIGHT = 50
local TEXT_LEFT = 7 + AuctionPanel.ROW_HEIGHT - 8 + 6 -- past the icon, as AuctionPanel.BuildRow sets it
local PRICE_RIGHT = -4 - AuctionPanel.BUTTON_WIDTH - 6 -- before the button
local VENDOR_Y, AUCTION_Y = 18, 5 -- the two lines, from the row's bottom
local PRICE_GAP = 6 -- least room between a line's label and its price
local BOTTOM = 50 -- the buyback count's line and the two buttons under it
-- The Sell buttons' right edge, from the panel's: the list's border and scroll bar (AuctionPanel.List).
local BUTTONS_RIGHT = -32
local TOGGLE_LEFT = 11
local BUTTONS_ROOM = AuctionPanel.WIDTH - TOGGLE_LEFT + BUTTONS_RIGHT - 6 -- for the bottom row's two
local SAME_PLACE = 0.5 -- seconds after a sale in which a click on another item sells nothing

local panel -- the panel beside the vendor's window, once it's built
local parts = {} -- its summary, list, and bottom row
local closed = false -- the player closed it for this visit
local showingHidden = false -- the panel lists the hidden items
local queueRefresh
local soldID, soldAt -- the item last sold (nil after Sell All), and when
local items = {} -- the items to sell the list shows, none while it shows the hidden ones
local CONFIRM = "QUICKSELL_ALL"
local asking = false -- Sell All's question was asked this visit

-- Selling --------------------------------------------------------------------------------------

-- Why nothing can be sold now, or nil.
local function sellBlocked()
    if InCombatLockdown() then
        return L.QUICKSELL_COMBAT
    end
    if _G.GetCursorInfo() or _G.SpellIsTargeting and _G.SpellIsTargeting() then
        return L.QUICKSELL_CURSOR
    end
    return nil
end

-- The item the next sale would push off the full buyback list (its first, the oldest), or nil.
local function buybackLoses()
    local count = _G.GetNumBuybackItems and _G.GetNumBuybackItems() or 0
    return count >= internal.BUYBACK_SLOTS and _G.GetBuybackItemLink(1) or nil
end

-- Sells the first stack of a row's item, from the click on it.
local function sell(entry)
    local now = GetTime()
    if soldAt and now - soldAt < SAME_PLACE and soldID ~= entry.itemID then
        return
    end
    local stack = entry.stacks[1]
    if sellBlocked() or not ItemButtons.MerchantShown() or not internal.StillThere(stack, entry.itemID) then
        queueRefresh()
        return
    end
    soldID, soldAt = entry.itemID, now
    C_Container.UseContainerItem(stack.bag, stack.slot)
    queueRefresh()
end

-- Sells what the player said yes to, each stack read again first. What was hidden, moved, or put in
-- a set while the question was up stays.
local function sellPlan(plan)
    asking = false
    if not module.enabled or sellBlocked() or not ItemButtons.MerchantShown() then
        return
    end
    local hidden = module.db.quickSellHidden
    soldID, soldAt = nil, GetTime()
    for _, each in ipairs(plan) do
        if not hidden[each.itemID] and internal.StillThere(each.stack, each.itemID) then
            C_Container.UseContainerItem(each.stack.bag, each.stack.slot)
        end
    end
    queueRefresh()
end

-- Sell All's click: asks, naming every stack and what they bring together.
local function askSellAll()
    local plan, total, left = internal.PlanSellAll(items)
    if #plan == 0 or sellBlocked() then
        return
    end
    local lines = { format(ns.Text.Plural(L.QUICKSELL_ALL_CONFIRM, #plan), #plan, ns.Money(total)), "" }
    for _, each in ipairs(plan) do
        lines[#lines + 1] = format(L.MAIL_ITEM_COUNT, each.name, each.stack.count)
    end
    if left > 0 then
        lines[#lines + 1] = ""
        lines[#lines + 1] = format(ns.Text.Plural(L.QUICKSELL_ALL_LEFT, left), left)
    end
    local sold = _G.GetNumBuybackItems and _G.GetNumBuybackItems() or 0
    if sold + #plan > internal.BUYBACK_SLOTS then
        lines[#lines + 1] = ""
        lines[#lines + 1] = L.QUICKSELL_ALL_BUYBACK
    end
    asking = true
    -- The whole question as the argument: a name in it is never read as a format.
    ns.Confirm(CONFIRM, "%s", function()
        sellPlan(plan)
    end, concat(lines, "\n"))
end

local function toggleHidden(entry)
    local hidden = module.db.quickSellHidden
    hidden[entry.itemID] = not hidden[entry.itemID] or nil
    queueRefresh()
end

-- The rows -------------------------------------------------------------------------------------

local function hint(text)
    GameTooltip:AddLine(text, _G.GREEN_FONT_COLOR:GetRGB())
end

local function red(text)
    local color = _G.RED_FONT_COLOR
    GameTooltip:AddLine(text, color.r, color.g, color.b, true)
end

-- The button's tooltip: what the click sells, and what an auction would have paid for it.
local function showSellTooltip(button)
    local entry = button:GetParent().entry
    if not entry or entry.hidden then
        return
    end
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:SetText(L.QUICKSELL_SELL)
    local count = entry.stacks[1].count
    GameTooltip:AddLine(format(L.QUICKSELL_STACK, entry.name, count), 1, 1, 1, true)
    GameTooltip:AddDoubleLine(L.QUICKPOST_RECEIVE, ns.Money(entry.vendor * count), 1, 1, 1, 1, 1, 1)
    local age = entry.seenAt and time() - entry.seenAt
    local seen = age and " " .. ns.ItemTooltip.ColorText(Prices.AgeText(age), Prices.AgeColor(age)) or ""
    GameTooltip:AddDoubleLine(L.QUICKSELL_AUCTION, ns.Money(entry.price * count) .. seen, 1, 1, 1, 1, 1, 1)
    local blocked = not entry.sample and sellBlocked()
    local loses = not entry.sample and buybackLoses()
    if blocked then
        red(blocked)
    elseif loses then
        red(format(L.QUICKSELL_BUYBACK_FULL, loses))
    end
    GameTooltip:Show()
end

local function onRowEnter(row)
    local entry = row.entry
    if not entry then
        return
    end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if entry.hidden or entry.sample then
        GameTooltip:SetItemByID(entry.itemID)
    else
        GameTooltip:SetBagItem(entry.bag, entry.slot)
    end
    if not entry.hidden then
        hint(L.QUICKSELL_HINT_SELL)
    end
    if not ns.Gamepad.On() then
        hint(entry.hidden and L.QUICKPOST_HINT_UNHIDE or L.QUICKPOST_HINT_HIDE)
    end
    GameTooltip:Show()
end

-- A Shift click links the item in a chat box being typed in, as a bag item's does, and with none
-- open does nothing: never a sale.
local function linkInChat(entry)
    if not _G.IsModifiedClick("CHATLINK") then
        return false
    end
    local util = _G.ChatFrameUtil
    if util and util.InsertLink and entry.link and util.GetActiveWindow and util.GetActiveWindow() then
        util.InsertLink(entry.link)
    end
    return true
end

local function onRowClick(row, button)
    local entry = row.entry
    if not entry or entry.sample then
        return
    end
    if button == "RightButton" then
        toggleHidden(entry)
    elseif not entry.hidden and not linkInChat(entry) then
        sell(entry)
    end
end

local function onSellClick(button)
    local entry = button:GetParent().entry
    if not entry or entry.sample then
        return
    end
    if entry.hidden then
        toggleHidden(entry)
    else
        sell(entry)
    end
end

local function updateRow(row)
    local entry = row.entry
    if entry then
        row.button:SetEnabled((entry.sample or entry.hidden or not sellBlocked()) and true or false)
    end
end

-- Lays out Quick Post's row (AuctionPanel.BuildRow) for two prices.
local function layoutRow(row)
    row.button:ClearAllPoints()
    row.button:SetPoint("BOTTOMRIGHT", -4, 5)
    row.name:ClearAllPoints()
    row.name:SetPoint("TOPLEFT", TEXT_LEFT, -5)
    row.name:SetPoint("RIGHT", -6, 0)
    row.info:ClearAllPoints()
    row.info:SetPoint("BOTTOMLEFT", TEXT_LEFT, VENDOR_Y)
    row.auctionLabel = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.auctionLabel:SetPoint("BOTTOMLEFT", TEXT_LEFT, AUCTION_Y)
    row.vendor = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.vendor:SetPoint("BOTTOMRIGHT", PRICE_RIGHT, VENDOR_Y)
    row.auction = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.auction:SetPoint("BOTTOMRIGHT", PRICE_RIGHT, AUCTION_Y)
end

-- Both prices in full, or both short when either would run into its label.
local function setPrices(row, entry, money)
    row.vendor:SetText(money(entry.vendor * entry.count))
    row.auction:SetText(money(entry.price * entry.count))
    local room = AuctionPanel.INFO_WIDTH - PRICE_GAP
    return row.info:GetStringWidth() + row.vendor:GetStringWidth() <= room
        and row.auctionLabel:GetStringWidth() + row.auction:GetStringWidth() <= room
end

local function initRow(row, entry)
    if not row.icon then
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetScript("OnClick", onRowClick)
        row:SetScript("OnEnter", onRowEnter)
        row:SetScript("OnLeave", _G.GameTooltip_Hide)
        AuctionPanel.BuildRow(row, L.QUICKSELL_SELL)
        layoutRow(row)
        row.button:SetScript("OnClick", onSellClick)
        row.button:SetScript("OnEnter", showSellTooltip)
        row.button:SetScript("OnLeave", _G.GameTooltip_Hide)
    end
    row.entry = entry
    row.icon:SetTexture(entry.icon or 134400) -- the question mark, while the item loads
    row.name:SetText(entry.name)
    local color = ns.Colors.Quality(entry.quality)
    row.name:SetTextColor(color.r, color.g, color.b)
    if entry.hidden then
        row.info:SetText(format(L.QUICKPOST_HIDDEN_INFO, entry.count or 0))
        row.vendor:SetText("")
        row.auction:SetText("")
        row.auctionLabel:SetText("")
        row.button:SetText(L.QUICKPOST_UNHIDE)
    else
        row.info:SetText(format(L.QUICKSELL_ROW_INFO, entry.count))
        row.auctionLabel:SetText(L.AUCTIONPRICES_LINE)
        if not setPrices(row, entry, ns.Money) then
            setPrices(row, entry, ns.MoneyShort)
        end
        row.button:SetText(L.QUICKSELL_SELL)
    end
    updateRow(row)
    if GameTooltip:IsOwned(row.button) then -- the row under the mouse holds another item now
        GameTooltip:Hide()
        showSellTooltip(row.button)
    end
end

-- The panel ------------------------------------------------------------------------------------

-- The top row, the bottom row, and the empty list's line.
local function drawTexts(into, list, stale, hiddenCount, buyback)
    local empty = ""
    if into.showingHidden then
        into.setSummary(format(ns.Text.Plural(L.QUICKPOST_HIDDEN_SUMMARY, #list), #list))
        empty = L.QUICKPOST_HIDDEN_EMPTY
    elseif #list > 0 then
        local total = 0
        for _, entry in ipairs(list) do
            total = total + entry.vendor * entry.count
        end
        into.setSummary(format(ns.Text.Plural(L.QUICKSELL_SUMMARY, #list), #list),
            format(L.QUICKSELL_TOTAL, ns.Money(total)))
    else
        into.setSummary()
        empty = not Prices.Available() and L.QUICKPOST_EMPTY_NO_PRICES
            or stale > 0 and L.QUICKSELL_EMPTY_STALE or L.QUICKSELL_EMPTY
    end
    into.empty:SetText(#list == 0 and empty or "")
    local toggle = AuctionPanel.FitButton(into.toggle, into.showingHidden and L.QUICKPOST_BACK
        or format(L.QUICKPOST_HIDDEN, hiddenCount), 80)
    local sellAll = AuctionPanel.FitButton(into.sellAll, L.QUICKSELL_ALL, AuctionPanel.BUTTON_WIDTH)
    local over = toggle + sellAll - BUTTONS_ROOM
    if over > 0 then -- German's two: each gives up some of the air round its text
        into.toggle:SetWidth(toggle - over / 2)
        into.sellAll:SetWidth(sellAll - over / 2)
    end
    into.buyback:SetText(format(L.QUICKSELL_BUYBACK, buyback, internal.BUYBACK_SLOTS))
end

local function showSellAllTooltip(button)
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:SetText(L.QUICKSELL_ALL)
    GameTooltip:AddLine(format(L.QUICKSELL_ALL_DESC, internal.BUYBACK_SLOTS), 1, 1, 1, true)
    local blocked = sellBlocked()
    if blocked then
        red(blocked)
    end
    GameTooltip:Show()
end

local function refreshButtons()
    if panel and panel:IsShown() then
        parts.sellAll:SetEnabled(#items > 0 and not sellBlocked())
        parts.scrollBox:ForEachFrame(updateRow)
    end
end

local function refresh()
    if not (panel and panel:IsShown()) then
        return
    end
    local hidden = module.db.quickSellHidden
    local list, stale
    if showingHidden then
        list, stale = AuctionPanel.HiddenItems(hidden), 0
    else
        list, stale = internal.ToSell(hidden, module.db.quickSellMargin)
    end
    -- RetainScrollPosition alone can still leave the list at the top after a refresh (#92).
    local box = parts.scrollBox
    local offset = box:GetDerivedScrollOffset()
    box:SetDataProvider(_G.CreateDataProvider(list), _G.ScrollBoxConstants.RetainScrollPosition)
    box:ScrollToOffset(offset, _G.ScrollBoxConstants.NoScrollInterpolation)
    local count = 0
    for _ in pairs(hidden) do
        count = count + 1
    end
    parts.showingHidden = showingHidden
    items = showingHidden and {} or list
    drawTexts(parts, list, stale, count, _G.GetNumBuybackItems and _G.GetNumBuybackItems() or 0)
    refreshButtons()
end
queueRefresh = ns.Frames.Coalesce(refresh, 0.1, module)

-- The panel's content, for the real panel and the Settings page's sample (its buttons do nothing).
local function buildContent(content, into, sample)
    -- No button in the top row: Sell All is at the bottom, away from the window's close button.
    local button, setSummary = AuctionPanel.TopRow(content, "")
    button:Hide()
    button:SetWidth(1) -- the summary runs up to it
    into.setSummary = setSummary
    into.scrollBox, into.empty = AuctionPanel.List(content, initRow, ROW_HEIGHT, BOTTOM)
    local toggle = ns.Frames.Button(content, nil, 80, not sample and function()
        showingHidden = not showingHidden
        refresh()
    end or nil)
    toggle:SetPoint("BOTTOMLEFT", TOGGLE_LEFT, 7)
    into.toggle = toggle
    local sellAll = ns.Frames.Button(content, nil, AuctionPanel.BUTTON_WIDTH, not sample and askSellAll or nil)
    sellAll:SetPoint("BOTTOMRIGHT", BUTTONS_RIGHT, 7)
    sellAll:SetMotionScriptsWhileDisabled(true)
    if not sample then
        sellAll:SetScript("OnEnter", showSellAllTooltip)
        sellAll:SetScript("OnLeave", _G.GameTooltip_Hide)
    end
    into.sellAll = sellAll
    -- The buyback count, on a line of its own: beside the buttons a longer language has no room.
    into.buyback = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    into.buyback:SetPoint("BOTTOMRIGHT", BUTTONS_RIGHT, 34)
end

local function newShell(at, into, sample)
    local shell = AuctionPanel.NewShell(at)
    AuctionPanel.SetTitle(shell, L.QUICKSELL_TITLE)
    local content = CreateFrame("Frame", nil, shell)
    content:SetAllPoints(shell)
    buildContent(content, into, sample)
    return shell
end

local function build()
    local merchant = _G.MerchantFrame
    if panel or not merchant then
        return
    end
    panel = newShell(merchant, parts)
    panel:SetPoint("TOPLEFT", merchant, "TOPRIGHT", 0, 0)
    panel:SetPoint("BOTTOMLEFT", merchant, "BOTTOMRIGHT", 0, 0)
    if panel.CloseButton then
        panel.CloseButton:HookScript("OnClick", function()
            closed = true
            module:Update()
        end)
    end
end

-- Listened to only while the panel shows.
local SHOWN_EVENTS = {
    BAG_UPDATE_DELAYED = function() queueRefresh() end,
    ITEM_LOCK_CHANGED = function() queueRefresh() end,
    GET_ITEM_INFO_RECEIVED = function() queueRefresh() end,
    MERCHANT_UPDATE = function() queueRefresh() end, -- the buyback list changed
    QUEST_LOG_UPDATE = function() queueRefresh() end,
    EQUIPMENT_SETS_CHANGED = function() queueRefresh() end,
    PLAYER_EQUIPMENT_CHANGED = function() queueRefresh() end,
    CURSOR_CHANGED = refreshButtons,
    PLAYER_REGEN_DISABLED = refreshButtons,
    PLAYER_REGEN_ENABLED = refreshButtons,
}
local listening = false

local function listen(on)
    if on == listening then
        return
    end
    listening = on
    for event, fn in pairs(SHOWN_EVENTS) do
        if not on then
            module:Off(event, fn)
        elseif ns.HasEvent(event) then
            module:On(event, fn)
        end
    end
end

-- Shows the panel while the Merchant tab does, unless the player closed it this visit. Blizzard
-- draws that tab again after every sale, so nothing is done when nothing changed.
function module:Update()
    local show = self.enabled and not closed and ItemButtons.MerchantShown() and true or false
    if show then
        build()
    end
    show = show and panel ~= nil
    if show == listening then
        return
    end
    listen(show)
    if panel then
        panel:SetShown(show)
    end
    if show then
        refresh()
    end
end

local function update()
    module:Update()
end

local function onClosed()
    closed, showingHidden, soldAt, items = false, false, nil, {}
    if asking then
        asking = false
        ns.ClosePopup("FOREVERPLUSPLUS_" .. CONFIRM)
    end
    if panel and listening then
        panel:Hide()
    end
    listen(false)
end

-- Prices change while the auction house is browsed, and their coming or going changes the notice.
local hadPrices
Prices.OnChanged(function()
    if not module.enabled then
        return
    end
    local has = Prices.Available()
    if has ~= hadPrices then
        hadPrices = has
        ns.RefreshSetting(parent.name)
    end
    queueRefresh()
end)

ns.OtherAddons.OnChanged(function(key)
    if listening and key == "polestar" then
        queueRefresh()
    end
end)

function module:OnOptionChanged()
    queueRefresh()
end

-- The preview ----------------------------------------------------------------------------------
-- The panel on the part's band: a second one, built by the real panel's builder, with made-up
-- items at made-up prices drawn by the real rows.

local SAMPLE_ROWS = 3
local SAMPLE = {
    { id = ns.Previews.ITEM.green, count = 1, vendor = 1840, price = 1520 },
    { id = ns.Previews.ITEM.cloth, count = 40, vendor = 33, price = 30 },
    { id = ns.Previews.ITEM.thread, count = 10, vendor = 100, price = 95 },
}

local function sampleList()
    local list = {}
    for i, sample in ipairs(SAMPLE) do
        list[i] = {
            sample = true, itemID = sample.id, count = sample.count, vendor = sample.vendor, price = sample.price,
            name = C_Item.GetItemNameByID(sample.id) or "", icon = C_Item.GetItemIconByID(sample.id),
            quality = C_Item.GetItemQualityByID(sample.id),
            stacks = { { bag = 0, slot = i, count = sample.count > 20 and 20 or sample.count } },
        }
    end
    return list
end

module.preview = {
    stage = "frame",
    side = true, -- a tall panel: beside the options where the page has the room
    build = function(at)
        local into = {}
        local shell = newShell(at, into, true)
        -- As tall as the top row, SAMPLE_ROWS rows, and the bottom row (AuctionPanel.List).
        shell:SetHeight(AuctionPanel.TOP + AuctionPanel.ROW_HEIGHT + ROW_HEIGHT * SAMPLE_ROWS + 2 + 6 + BOTTOM)
        if shell.CloseButton then
            shell.CloseButton:EnableMouse(false) -- it would hide the sample
        end
        shell.parts = into
        if C_Item.RequestLoadItemDataByID then
            for _, sample in ipairs(SAMPLE) do
                C_Item.RequestLoadItemDataByID(sample.id)
            end
        end
        return shell
    end,
    paint = function(stage)
        local into, list = stage.sample.parts, sampleList()
        into.scrollBox:SetDataProvider(_G.CreateDataProvider(list))
        drawTexts(into, list, 0, 2, 3)
    end,
}

function module:OnEnable()
    if not (C_Container and C_Container.UseContainerItem and _G.MerchantFrame) then
        return
    end
    hadPrices = Prices.Available()
    self:On("MERCHANT_SHOW", update)
    self:On("MERCHANT_CLOSED", onClosed)
    self:Hook("MerchantFrame_UpdateMerchantInfo", update)
    self:Hook("MerchantFrame_UpdateBuybackInfo", update)
    self:HookScript(_G.MerchantFrame, "OnHide", onClosed) -- as MERCHANT_CLOSED
    self:Update()
end

function module:OnDisable()
    onClosed()
end
