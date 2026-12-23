-- Bags' Auction Value shares the money row in the backpack and combined bags. No searches:
-- only prices already known to Auction Prices count.
local _, ns = ...

local _G, ipairs, format, time, max, CreateFrame = _G, ipairs, string.format, time, math.max, CreateFrame
local L, Frames, Prices = ns.L, ns.Frames, ns.Prices

local module = ns.modules.Bags:NewPart({
    key = "bagValue", name = L.BAGVALUE_TITLE, description = L.BAGVALUE_DESC,
}, {
    bagValue = false,
})
module.added = "2.0.0"

function module:IsAvailable()
    local house, locations = _G.C_AuctionHouse, _G.ItemLocation
    return house and house.IsSellItemValid and locations and locations.CreateFromBagAndSlot and true or false
end

function module:Problem()
    return not Prices.Available()
end

module.notice = {
    { text = L.BAGVALUE_LIMIT },
    {
        text = L.AUCTIONPRICES_NEEDED,
        goTo = { module = "AuctionHouse", key = "auctionPrices" },
        shown = function() return not Prices.Available() end,
    },
}

-- The same font as Camelot's watched currencies. The existing coin border supplies the art.
-- Stay within SmallMoneyFrameTemplate even when a gamepad bag dropdown extends below its slot.
local HEIGHT = 13
-- Auctionator gives a price's age in whole days, so one a day old always looks about to run out.
local AUCTIONATOR_CHECK = 60 -- seconds

local function newFooter(parent)
    local footer = CreateFrame("Frame", nil, parent)
    footer:SetHeight(HEIGHT)
    footer:EnableMouse(false)
    footer:SetClipsChildren(true)
    footer.label = footer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    footer.label:SetPoint("LEFT")
    footer.label:SetWordWrap(false)
    -- The font is 15 high on the Chinese clients (Blizzard_Fonts_Shared, Fonts.xml).
    local _, size = footer.label:GetFont()
    if ns.IsNumber(size) and size > HEIGHT then
        footer:SetHeight(size)
    end
    return footer
end

-- Never cut a price or its partial marker in half. A big wallet can leave almost no room
-- in the separate backpack. Fit our own text again as the coin buttons change width.
local function fit(footer)
    local label, width = footer.label, footer:GetWidth()
    label:Hide()
    if not footer.full or not ns.IsNumber(width) or width <= 0 then
        return
    end
    label:SetText(footer.full)
    if label:GetStringWidth() > width then
        label:SetText(footer.short)
    end
    if label:GetStringWidth() <= width then
        label:Show()
    end
end

local function draw(footer, copper, priced, eligible)
    if not eligible then
        footer.full, footer.short = L.AUCTIONPRICES_NEEDED, L.BAGVALUE_SHORT_UNKNOWN
    elseif eligible == 0 then
        footer.full, footer.short = L.BAGVALUE_EMPTY, L.BAGVALUE_SHORT_EMPTY
    elseif not copper then
        footer.full, footer.short = L.BAGVALUE_UNKNOWN, L.BAGVALUE_SHORT_UNKNOWN
    elseif priced < eligible then
        footer.full = format(L.BAGVALUE_PARTIAL, ns.Money(copper), priced, eligible)
        footer.short = format(L.BAGVALUE_SHORT_PARTIAL, ns.MoneyShort(copper))
    else
        footer.full = format(L.BAGVALUE_TOTAL, ns.Money(copper))
        footer.short = format(L.BAGVALUE_TOTAL, ns.MoneyShort(copper))
    end
    fit(footer)
end

module.preview = {
    stage = "frame",
    build = function(parent)
        local sample = newFooter(parent)
        sample:SetWidth(220)
        return sample
    end,
    paint = function(stage)
        draw(stage.sample, 125000, 7, 9)
    end,
}

local footers = {}
local expiry = Frames.Timer(module)

local function visibleFooter()
    for _, footer in ipairs(footers) do
        if footer:IsVisible() then
            return footer
        end
    end
end

local function refresh()
    expiry:Cancel()
    local footer = visibleFooter()
    if not footer then
        return
    end
    local copper, priced, eligible, oldest = Prices.BagValue()
    draw(footer, copper, priced, eligible)
    -- The price can age out while the bags stay open and nothing in them changes.
    if oldest then
        local soonest = Prices.UsingAuctionator() and AUCTIONATOR_CHECK or 1
        expiry:Start(max(soonest, oldest + Prices.POST_AGE + 1 - time()), refresh)
    end
end

local queue = Frames.Coalesce(refresh, 0.2, module)
local function changed()
    if visibleFooter() then
        queue()
    end
end

local hadPrices
Prices.OnChanged(function()
    if module.enabled then
        if hadPrices ~= Prices.Available() then
            hadPrices = Prices.Available()
            ns.RefreshSetting(module.name)
        end
        changed()
    end
end)

-- Forever 1.60.1 (71346), ContainerFrame.lua and MoneyFrame.lua: Blizzard moves MoneyFrame
-- above watched tokens and lays items out above it. GoldButton stays at the left end of the
-- right-aligned chain even when hidden. The coin buttons themselves open the currency tab.
local function addFooter(bag)
    local money = bag and bag.MoneyFrame
    if not (money and money.Border and money.GoldButton and money.SilverButton and money.CopperButton) then
        return
    end
    local footer = newFooter(money)
    footer:Hide()
    footer:SetPoint("LEFT", money, "LEFT", 8, 0)
    footer:SetPoint("RIGHT", money.GoldButton, "LEFT", -6, 0)
    footer:SetScript("OnSizeChanged", fit)
    footer:SetScript("OnShow", refresh)
    footer:SetScript("OnHide", function() expiry:Cancel() end)
    footers[#footers + 1] = footer
end

function module:OnEnable()
    hadPrices = Prices.Available()
    if #footers == 0 then
        addFooter(_G.ContainerFrame1)
        addFooter(_G.ContainerFrameCombinedBags)
    end
    for _, footer in ipairs(footers) do
        footer:Show()
    end
    self:On("BAG_UPDATE_DELAYED", changed)
    self:On("ITEM_LOCK_CHANGED", changed)
    self:On("GET_ITEM_INFO_RECEIVED", changed)
end

function module:OnDisable()
    for _, footer in ipairs(footers) do
        footer:Hide()
    end
end
