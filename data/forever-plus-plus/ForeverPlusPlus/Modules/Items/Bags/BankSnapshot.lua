-- Bags' Bank Snapshot: a small bank button in Blizzard's bag window that opens a window of the
-- bank as this character last saw it, slot by slot, from anywhere: each item's icon, count,
-- quality border, and tooltip, Shift click to link it, when it was seen ("Last seen 3h ago"), and
-- a dropdown for the account's other characters whose bank was seen while this was on.
--
-- It's laid out as the game's own bank is on Forever: the same size, art, and rows of eight, the
-- bank and its bags running on from each other, 88 slots to a page with a tab on the right side
-- for each page, the row of bag slots under a divider, and the character's gold in the corner
-- (see The bank's layout below). It's drawn with frames of our own, never Blizzard's BankFrame,
-- which would be tainted by opening it from here. Where the bank has its search box and Clean Up
-- it has the dropdown, and it leaves out what only works at the bank: buying a bag slot.
--
-- The bank is kept by Lib/Characters.lua (Characters.Use with `bankSlots`), which scans it each
-- time it opens and as its contents change while it's open; this part only draws it. The item
-- marks (Item Marks' item levels, upgrade arrows, the red of Unusable Items Tint, ...) are drawn
-- by their own modules, which mark the window's slots as they mark the bank's through
-- ItemButtons.Walk: the window only hands its slots over each time it draws them. A bag addon
-- that replaces Blizzard's bags hides Blizzard's bag window and the button with it, so the window
-- also opens with `/fpp bank`.
--
-- Where the button sits: Blizzard's bag window (ContainerFrame1, the backpack, or
-- ContainerFrameCombinedBags) has no room beside its search box and Clean Up button: the search
-- box runs from the portrait to within a few pixels of Clean Up (ContainerFrameMixin:
-- SetSearchBoxPoint and UpdateSearchBox, Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua,
-- wow-ui-source `forever` branch, read 2026-12-07). Taking room from Blizzard's search box would
-- mean moving Blizzard's frame, so the button goes in the title row above them instead: at its
-- right end, by the close button, or its left, by the portrait. It's a child of the bag window,
-- above everything Blizzard draws in the title row, and changes nothing of Blizzard's.
--
-- A key in Blizzard's Key Bindings opens the window too (Bindings.xml), for a bag addon's players
-- and anyone who'd rather not open the bags: it clicks a hidden button of ours, made the first
-- time the part turns on.
local _, ns = ...

local _G, ipairs, pairs, format, time, ceil, max, min, tostring, select, type, wipe = _G, ipairs, pairs,
    string.format, time, math.ceil, math.max, math.min, tostring, select, type, wipe
local CreateFrame, GameTooltip, IsModifiedClick, C_Item = CreateFrame, GameTooltip, IsModifiedClick, C_Item

local L = ns.L
local Characters, Frames, ItemButtons = ns.Characters, ns.Frames, ns.ItemButtons

-- The key's button, by name, and its line in Blizzard's Key Bindings.
local KEY_BUTTON = "ForeverPlusPlusBankSnapshotButton"
local BINDING = "CLICK " .. KEY_BUTTON .. ":LeftButton"
_G["BINDING_NAME_" .. BINDING] = L.BANKSNAPSHOT_BINDING

local module = ns.modules.Bags:NewPart({
    key = "bankSnapshot", name = L.BANKSNAPSHOT_TITLE, description = L.BANKSNAPSHOT_DESC,
    section = L.BANKSNAPSHOT_TITLE,
}, {
    bankSnapshot = false,
    bankButton = "topright", -- where the bag window's button sits: "topright", "topleft", or "off"
    bankSnapshotLayout = {}, -- data: where the window was left
})
module.added = "2.0.0"
module.keys = { { binding = BINDING, name = L.BANKSNAPSHOT_BINDING } }
module.notice = {
    { text = L.BANKSNAPSHOT_NOTICE, description = L.BANKSNAPSHOT_NOTICE_DESC },
    ns.Gamepad.LimitedNotice(), -- a plain button and window the controller's cursor may not reach
}

module:AddOptions({
    {
        key = "bankButton", name = L.BANKSNAPSHOT_BUTTON, description = L.BANKSNAPSHOT_BUTTON_DESC,
        choices = {
            { "topright", L.POSITION_TOPRIGHT },
            { "topleft", L.POSITION_TOPLEFT },
            { "off", L.BANKSNAPSHOT_BUTTON_OFF },
        },
    },
})

-- The bank's layout -----------------------------------------------------------------------------
-- Every number and piece of art here is the game's own bank's: BankFrame and its bag buttons in
-- Blizzard_UIPanels_Game/Camelot/BankFrame.lua and .xml, and BankFrameTemplate, BankPanelTemplate,
-- and BankPanelMixin's GenerateItemSlotsForSelectedTab in Mainline/BankFrameTemplates.lua and .xml
-- (wow-ui-source `forever` branch, build 71619, read 2026-12-25).
local WIDTH, HEIGHT = 480, 460 -- with up to HEIGHT_ROWS rows; each one more makes it a row taller
local HEIGHT_ROWS = 6
local COLUMNS, PAGE_SLOTS = 8, 88
local SLOT, GAP_X, GAP_Y = 37, 13, 10
local FIRST_X, FIRST_Y = 47, -63
local STRIP = 30 -- along the bottom, under the slots' sunken box
local BAG_SCALE, BAG_X, BAG_Y, BAG_STEP = 0.75, 200, 115, 50 -- the bag buttons, in their own scale
local BAG_SLOTS = 8 -- how many there are, for a bank kept without them
local PAGE_TAB = "LargeSideTabButtonTemplate"
local PAGE_ICONS = { -- by page, as the bank's own tabs; the first for any more
    "Interface\\ICONS\\INV_SideTab_Bank_c60",
    "Interface\\ICONS\\ACHIEVEMENT_GUILDPERK_MOBILEBANKING",
    "Interface\\ICONS\\TRADE_ARCHAEOLOGY_CHESTOFTINYGLASSANIMALS",
    "Interface\\ICONS\\Ability_Racial_PackHobgoblin",
}
local SLOT_ATLAS = "bags-item-bankslot64" -- behind a slot's item
local SLOT_FILE = "Interface\\PaperDoll\\UI-Backpack-EmptySlot"
local EMPTY_FRAME, ITEM_FRAME = "bank-frame-item-slotframe", "bank-frame-bag-slotframe" -- a slot's rim
local BAG_ATLAS = "bank-frame-bag-slot-bg" -- behind a bag slot's bag
local LOCK_ATLAS = "bankslot-icon-lock" -- over a bag slot not bought
local ICON_MASK = "Interface\\Common\\common-iconmask" -- rounds an item button's corners
local GLOW_FILE, GLOW_SIZE = "Interface\\Store\\store-item-highlight", 64 -- on a pointed at bag's slots
local BORDER_FILE = "Interface\\Common\\WhiteIconFrame" -- an item button's quality border
local HIGHLIGHT = "Interface\\Buttons\\ButtonHilight-Square"
local PUSHED = "Interface\\Buttons\\UI-Quickslot-Depress"
-- The bag window's button: the banker's icon from the minimap's tracking menu.
local BANK_ATLAS, BANK_FILE = "Banker", "Interface\\Minimap\\Tracking\\Banker"
local BUTTON_SIZE = 18
-- The room between it and the close button, whose red X fills its 24 pixel square: 3 pixels read
-- as touching. Blizzard gives a button of another look beside it about 5 (Housing Cornerstone's,
-- x -5 from the CloseButton's left); its own red buttons there (the world map's and professions'
-- Maximize) sit flush, as they share its art. 6 here, as our icon fills its square less.
local CLOSE_GAP = 6
-- Where the close button's left edge is, for a window without one to anchor to: it's 24 square at
-- TOPRIGHT (1, 0) (UIPanelCloseButtonDefaultAnchorsMixin, Blizzard_SharedXML/Mainline/
-- SharedUIPanelTemplates.lua, wow-ui-source `forever` branch, read 2026-12-08).
local CLOSE_LEFT = -23
local WINDOW_NAME = "ForeverPlusPlusBankSnapshot" -- named so Escape closes it

local window -- made the first time it opens
local viewing -- the key of the character the window shows
local page = 1 -- of its bank
local pointedBag -- the container of the bag slot the mouse is on, whose slots glow
local bagButtons = {} -- our button on each of Blizzard's bag windows, by the window
local loading = {} -- itemID -> true: an item of a kept bank whose data the game is still loading

-- The window ------------------------------------------------------------------------------------

local function seenText(seen)
    if not seen then
        return L.BANKSNAPSHOT_NEVER
    end
    return format(L.BANKSNAPSHOT_SEEN, ns.Text.Ago(max(0, time() - seen)))
end

-- A Shift click links the item in the chat box being typed in, the part of
-- HandleModifiedItemClick that links (ItemButtonTemplate.lua, wow-ui-source's `forever` branch).
local function onSlotClick(slot)
    local item = slot.item
    if not (item and IsModifiedClick("CHATLINK")) then
        return
    end
    local link = item.link or (C_Item.GetItemInfo and select(2, C_Item.GetItemInfo(item.id)))
    local util = _G.ChatFrameUtil
    local insert = util and util.InsertLink or _G.ChatEdit_InsertLink
    if ns.IsText(link, true) and insert then
        insert(link)
    end
end

local function onSlotEnter(slot)
    local item = slot.item
    if not item then
        return
    end
    GameTooltip:SetOwner(slot, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(item.link or ("item:" .. item.id))
    GameTooltip:Show()
end

local function onSlotLeave()
    GameTooltip:Hide()
end

-- An item button as the bank's are (ItemButton, Blizzard_ItemButton/Shared/ItemButtonTemplate.xml),
-- of our own, so none of Blizzard's code runs on it. Its rim is its normal texture, over the icon,
-- and gives way to the pressed one.
local function newItemButton(parent, backAtlas)
    local slot = CreateFrame("Button", nil, parent)
    slot:SetSize(SLOT, SLOT)
    slot:SetHighlightTexture(HIGHLIGHT, "ADD")
    slot:SetPushedTexture(PUSHED)
    local back = slot:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    Frames.SetArt(back, backAtlas, SLOT_FILE)
    slot.icon = slot:CreateTexture(nil, "BORDER")
    slot.icon:SetAllPoints()
    slot.border = slot:CreateTexture(nil, "OVERLAY")
    slot.border:SetAllPoints()
    slot.border:SetTexture(BORDER_FILE)
    slot.border:Hide()
    if Frames.HasAtlas(ITEM_FRAME) then
        slot:SetNormalAtlas(ITEM_FRAME)
    end
    local mask = slot:CreateMaskTexture()
    mask:SetTexture(ICON_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints()
    slot.icon:AddMaskTexture(mask)
    for _, art in pairs({ slot:GetNormalTexture(), slot:GetPushedTexture() }) do
        art:AddMaskTexture(mask)
    end
    slot:SetScript("OnClick", onSlotClick)
    return slot
end

-- The bank's slot `index` on a page.
local function newSlot(parent, index)
    local slot = newItemButton(parent, SLOT_ATLAS)
    local column = (index - 1) % COLUMNS
    local row = (index - 1 - column) / COLUMNS
    slot:SetPoint("TOPLEFT", FIRST_X + column * (SLOT + GAP_X), FIRST_Y - row * (SLOT + GAP_Y))
    slot.count = slot:CreateFontString(nil, "ARTWORK", "NumberFontNormal")
    slot.count:SetPoint("BOTTOMRIGHT", -5, 2)
    slot.glow = slot:CreateTexture(nil, "OVERLAY")
    slot.glow:SetTexture(GLOW_FILE)
    slot.glow:SetSize(GLOW_SIZE, GLOW_SIZE)
    slot.glow:SetPoint("CENTER")
    slot.glow:Hide()
    slot:SetScript("OnEnter", onSlotEnter)
    slot:SetScript("OnLeave", onSlotLeave)
    return slot
end

-- A button's icon and border for the item in it, or none.
local function paintItem(slot, item)
    slot.item = item
    slot.icon:SetTexture(item and (item.icon or (C_Item.GetItemIconByID and C_Item.GetItemIconByID(item.id)))
        or nil)
    local color = item and ns.Colors.ItemBorder(item.quality)
    slot.border:SetShown(color ~= nil)
    if color then
        slot.border:SetVertexColor(color.r, color.g, color.b)
    end
end

local function paintSlot(slot, bag, item)
    slot.bag = bag
    paintItem(slot, item)
    slot.count:SetText(item and item.count and item.count > 1 and tostring(item.count) or "")
    slot.glow:SetShown(bag ~= nil and bag == pointedBag)
    local frame = item and ITEM_FRAME or EMPTY_FRAME
    if Frames.HasAtlas(frame) then
        slot:SetNormalAtlas(frame)
    end
end

-- The bag slots under the bank ------------------------------------------------------------------

-- Lights up the slots of the bag the mouse is on, as the bank does, or puts them out with nil.
local function pointAt(bag)
    pointedBag = bag
    for index = 1, window.used do
        local slot = window.slots[index]
        slot.glow:SetShown(bag ~= nil and slot.bag == bag)
    end
end

local function onBagEnter(button)
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    local item = button.item
    if item then
        GameTooltip:SetHyperlink(item.link or ("item:" .. item.id))
    else
        GameTooltip:SetText(button.locked and L.BANKSNAPSHOT_BAG_LOCKED or L.BANKSNAPSHOT_BAG)
    end
    GameTooltip:Show()
    pointAt(button.bag)
end

local function onBagLeave()
    GameTooltip:Hide()
    pointAt(nil)
end

local function newBagButton(parent, index)
    local button = newItemButton(parent, BAG_ATLAS)
    button:SetScale(BAG_SCALE)
    button:SetPoint("LEFT", parent, "BOTTOMLEFT", BAG_X + (index - 1) * BAG_STEP, BAG_Y)
    button.lock = button:CreateTexture(nil, "ARTWORK", nil, 1)
    button.lock:SetAllPoints()
    Frames.SetArt(button.lock, LOCK_ATLAS)
    button:SetScript("OnEnter", onBagEnter)
    button:SetScript("OnLeave", onBagLeave)
    return button
end

-- The row for the character shown. A bank kept without it (seen before the row was kept, or never)
-- has the bank's usual number of them, plain.
local function fillBags()
    local kept = Characters.BankBagSlots(viewing)
    local count = kept and #kept or BAG_SLOTS
    for index = 1, count do
        local button = window.bags[index] or newBagButton(window, index)
        window.bags[index] = button
        local slot = kept and kept[index]
        button.bag = slot and slot.bag
        button.locked = slot and not slot.bought or false
        button.lock:SetShown(button.locked)
        paintItem(button, slot and slot.item)
        button:Show()
    end
    for index = count + 1, #window.bags do
        window.bags[index]:Hide()
    end
end

-- Each slot the window shows, for the marks every item mark module draws (ItemButtons.Walk): the
-- same ones as in the bank, by the bank's Show On checkboxes, so an item you can't use is red
-- here as it is there with Unusable Items Tint on. Nothing while the window is hidden.
local function eachSlot(fn)
    if not (window and window:IsShown()) then
        return
    end
    for index = 1, window.used do
        local slot = window.slots[index]
        fn(slot.icon, slot.item)
    end
end

-- Asks the game for the data of each item in a kept bank it doesn't have yet. A bank's items
-- aren't loaded until something asks (the bank isn't open), and the marks need it (an item's
-- level, its tooltip's red lines): asked for once the part turns on, this character's are in by
-- the time the window opens, so the marks are drawn as the window draws; an item still loading
-- then marks the window again as it arrives (onItemInfo). Probe: both are Mainline's.
local function loadItems(bags)
    local isCached, request = C_Item.IsItemDataCachedByID, C_Item.RequestLoadItemDataByID
    if not (isCached and request) then
        return
    end
    for _, bag in ipairs(bags or {}) do
        for _, item in pairs(bag.items) do
            if not loading[item.id] and not isCached(item.id) then
                loading[item.id] = true
                request(item.id)
            end
        end
    end
end

local fill

local function openPage(index)
    if index ~= page then
        page = index
        fill()
    end
end

-- A page's tab on the window's right side, in the template the bank's own tabs have. Probe:
-- Mainline's; without it, a plain button with the page's number.
local function newPageTab(index)
    local tab
    if Frames.HasTemplate(PAGE_TAB) then
        tab = CreateFrame("Frame", nil, window, PAGE_TAB)
        tab:EnableMouse(true)
        tab.tooltipText = format(L.BANKSNAPSHOT_PAGE, index)
        tab.Icon:SetTexture(PAGE_ICONS[index] or PAGE_ICONS[1])
        tab:SetFillToInterior(true)
        tab:SetCustomOnMouseUpHandler(function(_, button, upInside)
            if button == "LeftButton" and upInside then
                openPage(index)
            end
        end)
    else
        tab = Frames.Button(window, tostring(index), 30, function()
            openPage(index)
        end)
    end
    if index == 1 then
        tab:SetPoint("TOPLEFT", window, "TOPRIGHT", 0, -60)
        -- The tabs are beside the window, so they count for keeping it on the screen.
        window:SetClampRectInsets(0, tab:GetWidth(), 0, 0)
    else
        tab:SetPoint("TOPLEFT", window.tabs[index - 1], "BOTTOMLEFT", 0, -2)
    end
    return tab
end

-- A tab per page, the bank's one too when that's all it has, with the open one lit.
local function fillTabs(pages)
    for index = 1, pages do
        local tab = window.tabs[index] or newPageTab(index)
        window.tabs[index] = tab
        if tab.SetChecked then
            tab:SetChecked(index == page)
        end
        tab:Show()
    end
    for index = pages + 1, #window.tabs do
        window.tabs[index]:Hide()
    end
end

-- The gold of the character shown, as the bank has the player's.
local function moneyText()
    for _, character in ipairs(Characters.List()) do
        if character.key == viewing then
            return character.money and ns.Money(character.money) or ""
        end
    end
    return ""
end

-- Fills the window with the open page of the bank of the character it's showing.
function fill()
    if not window then
        return
    end
    local bags, seen = Characters.BankSlots(viewing)
    loadItems(bags)
    window.seen:SetText(seenText(seen))
    window.empty:SetShown(not bags or #bags == 0)
    window.money:SetText(moneyText())
    local total = 0
    for _, bag in ipairs(bags or {}) do
        total = total + bag.size
    end
    local pages = max(1, ceil(total / PAGE_SLOTS))
    page = min(page, pages)
    -- The bank's containers run on from each other, over the pages too.
    local used, before = 0, (page - 1) * PAGE_SLOTS
    for _, bag in ipairs(bags or {}) do
        for index = max(1, before + 1), min(bag.size, before + PAGE_SLOTS - used) do
            used = used + 1
            local slot = window.slots[used] or newSlot(window, used)
            window.slots[used] = slot
            paintSlot(slot, bag.bag, bag.items[index])
            slot:Show()
        end
        before = max(0, before - bag.size)
    end
    for index = used + 1, #window.slots do
        window.slots[index]:Hide()
        window.slots[index].item = nil
    end
    window.used = used
    window:SetHeight(HEIGHT + max(0, ceil(used / COLUMNS) - HEIGHT_ROWS) * (SLOT + GAP_Y))
    fillBags()
    fillTabs(pages)
    ItemButtons.SnapshotDrawn(eachSlot)
    if window.dropdown and window.dropdown.GenerateMenu then
        window.dropdown:GenerateMenu()
    end
end

-- The characters the dropdown offers: this one, and each other one whose bank was kept by slot.
local function characterChoices()
    local list, here = {}, Characters.Realm()
    for _, character in ipairs(Characters.List()) do
        if character.current or character.bankSeen then
            list[#list + 1] = { character.key, Characters.Label(character, here) }
        end
    end
    return list
end

-- The bank's art: its stone, the sunken box's border and the shadows inside it, and the divider
-- over the bag slots. Probes: this client's bank art, else what a plain window of ours has.
local function drawBank(f)
    local inset = f.Inset or Frames.Inset(f)
    inset:ClearAllPoints()
    inset:SetPoint("TOPLEFT", 0, -20)
    inset:SetPoint("BOTTOMRIGHT", 0, STRIP)
    if Frames.HasAtlas("bank-frame-background") then
        if inset.Bg then
            inset.Bg:SetAlpha(0) -- the box's own marble
        end
        local back = f:CreateTexture(nil, "BACKGROUND")
        back:SetHorizTile(true)
        back:SetVertTile(true)
        back:SetAtlas("bank-frame-background")
        back:SetAllPoints(inset)
    end
    if Frames.HasTemplate("BankPanelEdgeShadowTemplate") then -- textures alone, no code or names
        local shadows = CreateFrame("Frame", nil, f, "BankPanelEdgeShadowTemplate")
        shadows:ClearAllPoints()
        shadows:SetPoint("TOPLEFT")
        shadows:SetPoint("BOTTOMRIGHT", 0, STRIP)
    end
    if Frames.HasAtlas("bank-divider") then
        local divider = f:CreateTexture(nil, "ARTWORK")
        divider:SetAtlas("bank-divider", true)
        divider:SetScale(0.48)
        divider:SetPoint("BOTTOM", 0, 220)
    end
end

local function newWindow()
    local f = Frames.PortraitWindow(WINDOW_NAME, L.BANKSNAPSHOT_TITLE, {
        width = WIDTH,
        height = HEIGHT,
        template = "PortraitFrameTemplate",
        top = -40, -- held by its top, since a page with more rows is taller
        layout = function() return module.db.bankSnapshotLayout end,
    })
    f.slots, f.bags, f.tabs = {}, {}, {}
    f.used = 0 -- how many of the slots show
    drawBank(f)

    -- Which character's bank, in Blizzard's dropdown, where the bank has its search box and Clean
    -- Up: ending where Clean Up does, on the same line. Probe: Mainline's (Kit.NewDropdown).
    local dropdown = ns.SettingsKit.NewDropdown(f, 180, characterChoices, function()
        return viewing
    end, function(key)
        viewing, page = key, 1
        fill()
    end)
    if dropdown then
        dropdown:SetPoint("RIGHT", f, "TOPRIGHT", -20, -43)
        f.dropdown = dropdown
    end

    f.empty = f:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    f.empty:SetPoint("CENTER", f, "TOP", 0, -205) -- between the top and the divider
    f.empty:SetWidth(WIDTH - 80)
    f.empty:SetText(L.BANKSNAPSHOT_EMPTY)

    local bagText = f:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    bagText:SetSize(120, 40)
    bagText:SetPoint("BOTTOMLEFT", 15, 67)
    bagText:SetJustifyH("RIGHT")
    bagText:SetJustifyV("MIDDLE")
    bagText:SetWordWrap(true)
    bagText:SetMaxLines(2)
    bagText:SetText(L.BANKSNAPSHOT_BAG_SLOTS)

    -- The strip along the bottom: when the bank was seen, and the gold in its box.
    f.seen = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.seen:SetPoint("LEFT", f, "BOTTOMLEFT", 14, 16)
    local gold = CreateFrame("Frame", nil, f)
    gold:SetSize(178, 19)
    gold:SetPoint("BOTTOMRIGHT", -5, 6)
    Frames.GoldEdge(gold)
    f.money = gold:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    f.money:SetPoint("RIGHT", -13, 0)

    f:SetScript("OnShow", fill)
    -- Made shown, as every frame is: hidden here, so the Show that opens it is a change and its
    -- OnShow fills it the first time too.
    f:Hide()
    return f
end

---Shows the window at this character's bank, or hides it when it's open.
local function toggle()
    if window and window:IsShown() then
        window:Hide()
        return
    end
    window = window or newWindow()
    viewing, page = Characters.Current(), 1
    window:Show() -- its OnShow fills it
end

-- A change to a character's record while the window shows it (this character's bank as it
-- changes at the bank), a moment later for a burst. Made on first use.
local refill

local function onCharacterChanged(key)
    if module.enabled and window and window:IsShown() and (key == nil or key == viewing) then
        refill = refill or Frames.Coalesce(function()
            if window and window:IsShown() then
                fill()
            end
        end, 0.2, module)
        refill()
    end
end

-- An item the window shows came in: mark its slots again, a moment later for a burst. The marks'
-- modules would on their own too, but later. Made on first use.
local remark

local function onItemInfo(_, itemID)
    if not (itemID and loading[itemID]) then
        return
    end
    loading[itemID] = nil
    if window and window:IsShown() then
        remark = remark or Frames.Coalesce(function()
            if window and window:IsShown() then
                ItemButtons.SnapshotDrawn(eachSlot)
            end
        end, 0.05, module)
        remark()
    end
end

-- The bag window's button ----------------------------------------------------------------------

local function onButtonEnter(button)
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:SetText(L.BANKSNAPSHOT_TITLE, 1, 1, 1)
    local _, seen = Characters.BankSlots(Characters.Current())
    local gray = ns.Colors.GRAY
    GameTooltip:AddLine(seenText(seen), gray[1], gray[2], gray[3])
    local green = _G.GREEN_FONT_COLOR
    GameTooltip:AddLine(L.BANKSNAPSHOT_HINT, green and green.r or 0.1, green and green.g or 1,
        green and green.b or 0.1)
    GameTooltip:Show()
end

-- The level that puts our button over the title row: above the window's border (NineSlice, which
-- NineSlicePanelTemplate puts 500 levels over the window, and which draws the title bar) and the
-- title (TitleContainer, 510 over it), both from PortraitFrameBaseTemplate (Blizzard_SharedXML/
-- Mainline/SharedUIPanelTemplates.xml, wow-ui-source `forever` branch, read 2026-12-08). Read from
-- the window, so a patch that moves them moves us too; the button follows the window's level
-- from then on, as a child does.
local function titleLevel(bagWindow)
    local level = bagWindow:GetFrameLevel()
    for _, key in ipairs({ "NineSlice", "TitleContainer" }) do
        local part = bagWindow[key]
        if part and part.GetFrameLevel then
            level = max(level, part:GetFrameLevel())
        end
    end
    return level + 1
end

-- Our button on one of Blizzard's bag windows, made the first time it's needed.
local function buttonOn(bagWindow)
    local button = bagButtons[bagWindow]
    if button then
        return button
    end
    button = CreateFrame("Button", nil, bagWindow)
    button:SetSize(BUTTON_SIZE, BUTTON_SIZE)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    Frames.SetArt(icon, BANK_ATLAS, BANK_FILE)
    button:SetHighlightTexture(HIGHLIGHT, "ADD")
    button:SetScript("OnClick", toggle)
    button:SetScript("OnEnter", onButtonEnter)
    button:SetScript("OnLeave", onSlotLeave)
    bagButtons[bagWindow] = button
    return button
end

-- Puts the button where Place says on each bag window that has the search box (the backpack's and
-- the combined one), or hides it.
local function placeButtons()
    local place = module.enabled and module.db.bankButton or "off"
    for _, name in ipairs({ "ContainerFrame1", "ContainerFrameCombinedBags" }) do
        local bagWindow = _G[name]
        if bagWindow then
            if place == "off" then
                if bagButtons[bagWindow] then
                    bagButtons[bagWindow]:Hide()
                end
            else
                local button = buttonOn(bagWindow)
                -- Over the title bar's art, which hid it under the border, and over the title
                -- row's own button, which covers the row to open the bag's menu.
                button:SetFrameLevel(titleLevel(bagWindow))
                button:ClearAllPoints()
                local close = bagWindow.CloseButton
                if place == "topleft" then
                    button:SetPoint("TOPLEFT", bagWindow, "TOPLEFT", 60, -2)
                elseif type(close) == "table" and close.GetObjectType then
                    -- Level with the X, a little apart from it.
                    button:SetPoint("RIGHT", close, "LEFT", -CLOSE_GAP, 0)
                else
                    button:SetPoint("TOPRIGHT", bagWindow, "TOPRIGHT", CLOSE_LEFT - CLOSE_GAP, -3)
                end
                button:Show()
            end
        end
    end
end

-- /fpp bank and the key: the window, from anywhere, for a bag addon's players too.
local function openFromAnywhere()
    if not module.enabled then
        ns.Print(L.BANKSNAPSHOT_OFF)
        return
    end
    toggle()
end
ns.AddCommand("bank", "", L.BANKSNAPSHOT_COMMAND, openFromAnywhere, "Bags")

-- The button the key clicks, made once: hidden, since a binding's click doesn't need it shown,
-- and a plain Button, as the window it opens is ours. It stays once made; off, it says so.
local function makeKeyButton()
    if _G[KEY_BUTTON] then
        return
    end
    local button = CreateFrame("Button", KEY_BUTTON, UIParent)
    button:Hide()
    button:RegisterForClicks("LeftButtonUp") -- once a press, not on both the press and the release
    button:SetScript("OnClick", openFromAnywhere)
end

function module:OnEnable()
    -- Heard for good once added (it can't be taken back), so it checks that this is on.
    Characters.OnChanged(onCharacterChanged)
    Characters.Use(self, { bankSlots = true })
    self:On("GET_ITEM_INFO_RECEIVED", onItemInfo)
    loadItems(Characters.BankSlots(Characters.Current())) -- in before the window first opens
    makeKeyButton()
    placeButtons()
end

function module:OnDisable()
    Characters.Release(self)
    wipe(loading)
    placeButtons()
    if window then
        window:Hide()
    end
end

function module:OnOptionChanged(key)
    if key == "bankButton" then
        placeButtons()
    end
end
