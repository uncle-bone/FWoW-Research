-- Bags' Auto Open Containers (a module of its own, AutoOpen, up to 1.10.0): opens the containers in
-- your bags (clams, sacks, lockboxes once unlocked) by themselves, one at a time, and says in chat
-- what it opened. A container is whatever the game says has loot (the bag item's `hasLoot`), so a
-- new one needs no list; a short list says which to leave for the player. It waits whenever opening
-- would get in the way: in combat or dead, while a loot, merchant, mail, bank, trade, auction,
-- quest, gossip, or trainer window is open, while stealthed (opening breaks stealth) or casting,
-- with something on the cursor or a spell waiting for an item, and while the bags are nearly full.
--
-- A lockbox a Rogue unlocks (Pick Locks on Right Click, PickLocks.lua) is opened as any other
-- container once its lock is off.
--
-- Probe: C_Container.UseContainerItem opens a container from a timer on Forever, with no click.
-- [addon] Open Sesame (github.com/Gogo1951/Open-Sesame, MIT, its Camelot TOC for interface 16001,
-- read 2026-11-11) opens them that way and owns no secure frames. Unverified in game by us.
local _, ns = ...

local format, pairs, ipairs, type, select, concat = string.format, pairs, ipairs, type, select, table.concat
local C_Container = C_Container
local InCombatLockdown, UnitIsDeadOrGhost, GetNumLootItems = InCombatLockdown, UnitIsDeadOrGhost, GetNumLootItems
local UnitClass = UnitClass

local L = ns.L

local NEXT = 0.5       -- seconds between one container and the next, for its loot to land
local RETRY = 1        -- seconds before looking again while something is in the way
local SETTLE = 0.5     -- bags change in bursts as loot arrives

local module = ns.modules.Bags:NewPart({
    key = "autoOpen", name = L.AUTOOPEN_TITLE, description = L.AUTOOPEN_DESC,
    section = L.AUTOOPEN_TITLE,
}, {
    autoOpen = false,
    freeSlots = 4, -- open nothing while fewer bag slots than this are free
    openSpecial = false, -- also open the containers in KEPT
    autoOpenChat = "global",
})
module.quickToggle = "loot"
module.added = "1.5.0"
module.chatKey = "autoOpenChat"

local PICK_LOCK = ns.Data.Spell("PICK_LOCK")

module:AddOptions({
    {
        key = "freeSlots", name = L.AUTOOPEN_FREE_SLOTS, description = L.AUTOOPEN_FREE_SLOTS_DESC,
        min = 1, max = 10, step = 1, format = "%d",
    },
    { key = "openSpecial", name = L.AUTOOPEN_SPECIAL, description = L.AUTOOPEN_SPECIAL_DESC },
    ns.ChatOption({ key = "autoOpenChat", description = L.AUTOOPEN_CHAT_DESC }),
})

-- What it waits out is a limit, so it's a notice, not the description.
module.notice = { text = L.AUTOOPEN_NOTICE, description = L.AUTOOPEN_NOTICE_DESC }

-- Containers left for the player to open, unless Open Special Containers is on: what's inside is
-- rolled on or traded in a raid, is a holiday gift, or is a quest's or a recipe's one chance.
-- The list is kept by hand in Data/Items.lua. Item IDs, so Self Test checks the client still has
-- them.
local KEPT = ns.GameData.New("autoOpenKept", ns.Data.autoOpenKept,
    { kind = "item", label = "Auto Open's containers to leave" })

-- When it's safe ---------------------------------------------------------------------------------

-- Blizzard's windows that use or take a bag item when it's right-clicked, or that opening a
-- container would close or replace.
local WINDOWS = { "LootFrame", "MerchantFrame", "MailFrame", "BankFrame", "TradeFrame", "AuctionHouseFrame",
    "AuctionFrame", "GossipFrame", "QuestFrame", "ClassTrainerFrame", "GuildBankFrame" }

local function windowOpen()
    for _, name in ipairs(WINDOWS) do
        local frame = _G[name]
        if frame and frame.IsShown and frame:IsShown() then
            return true
        end
    end
    -- Fast Loot and other addons hide the loot window while there's still loot in it.
    local loot = GetNumLootItems and GetNumLootItems()
    return ns.IsNumber(loot) and loot > 0
end

-- A cast or channel under way. One the game won't tell us about counts as one.
local casting = ns.Units.PlayerCasting

local freeSlots = ns.Bags.FreeSlots

local function safe()
    if InCombatLockdown() or (UnitIsDeadOrGhost and ns.IsTrueOrSecret(UnitIsDeadOrGhost("player"))) then
        return false
    end
    if windowOpen() or casting() or ns.Units.SpellWaits() then
        return false
    end
    if (IsStealthed and ns.IsTrueOrSecret(IsStealthed())) or (GetCursorInfo and GetCursorInfo() ~= nil) then
        return false
    end
    return freeSlots() >= module.db.freeSlots
end

-- What to open ---------------------------------------------------------------------------------

-- What was tried in each slot, as "itemID:count": one that didn't open (it needs a key, or the
-- game refused) isn't tried again until the slot holds something else. A stack loses one each
-- time, so the rest of it is still opened.
local tried = {}

-- Items the game refused to let us open (ADDON_ACTION_BLOCKED or ADDON_ACTION_FORBIDDEN after our
-- use of one): left for the player to open by hand, until a reload.
local NOTE = "Auto Open Containers: UseContainerItem"
local refused = {}
local last -- { itemID, link } of the container just used

local function slotKey(bag, slot)
    return bag * 100 + slot
end

-- The next container to open: its bag, slot, link, and what `tried` would say of it.
local function nextContainer()
    -- Not the reagent bag, which holds no containers.
    return ns.Bags.Each(function(bag, slot, info)
        local key = slotKey(bag, slot)
        if not info then
            tried[key] = nil
        elseif ns.IsTrue(info.hasLoot) and not info.isLocked and type(info.itemID) == "number" then
            local mark = info.itemID .. ":" .. (info.stackCount or 1)
            if tried[key] ~= mark and not refused[info.itemID]
                and (module.db.openSpecial or not KEPT:Get(info.itemID)) and not ns.Bags.LockedBox(bag, slot) then
                return bag, slot, info.hyperlink, mark
            end
        end
    end)
end

-- Opening ----------------------------------------------------------------------------------------

local opened, order = {}, {} -- link -> how many this run, and the links in the order opened
local timer = ns.Frames.Timer(module)

-- One chat line for a run: "Opened [Big-mouth Clam] x3, [Small Barnacled Clam]." `links` in the
-- order opened, and `counts` how many of each.
local function openedText(links, counts)
    local parts = {}
    for i, link in ipairs(links) do
        local count = counts[link]
        parts[i] = count > 1 and format(L.AUTOOPEN_COUNT, link, count) or link
    end
    return format(L.AUTOOPEN_OPENED, concat(parts, ", "))
end

-- The Settings page's example: two made-up lockboxes opened, once the client has the item.
function module:example()
    local link = ns.Previews.ItemLink(ns.Previews.ITEM.lockbox)
    return link and openedText({ link }, { [link] = 2 }) or nil
end

local function report()
    if #order == 0 then
        return
    end
    local text = openedText(order, opened)
    for i, link in ipairs(order) do
        opened[link] = nil
        order[i] = nil
    end
    module:Print(text)
end

local function step()
    local bag, slot, link, mark = nextContainer()
    if not bag then
        report()
        return
    end
    if not safe() then
        timer:Start(RETRY, step)
        return
    end
    tried[slotKey(bag, slot)] = mark
    last = { itemID = tonumber(mark:match("^%d+")), link = link }
    ns.Errors.Note(NOTE)
    C_Container.UseContainerItem(bag, slot)
    if ns.IsText(link, true) then
        if not opened[link] then
            order[#order + 1] = link
        end
        opened[link] = (opened[link] or 0) + 1
    end
    timer:Start(NEXT, step)
end

local look = ns.Frames.Coalesce(step, SETTLE, module)

-- The game refused the container just used: it isn't counted as opened, nor tried again, and the
-- run goes on to the next after the usual wait.
local function onRefused(_, addon)
    if not last or not ns.Errors.Refused(addon, NOTE) then
        return
    end
    if last.itemID then
        refused[last.itemID] = true
    end
    local link = last.link
    if ns.IsText(link, true) and opened[link] then
        opened[link] = opened[link] > 1 and opened[link] - 1 or nil
        if not opened[link] then
            for i, each in ipairs(order) do
                if each == link then
                    table.remove(order, i)
                    break
                end
            end
        end
    end
    last = nil
end

-- A box a Rogue just picked, by Pick Locks on Right Click or by hand: look again once its lock is
-- off, for it to be opened.
local function onCast(_, _, _, spellID)
    if ns.IsNumber(spellID) and spellID == PICK_LOCK then
        look()
    end
end

function module:OnEnable()
    self:On("BAG_UPDATE_DELAYED", look)
    self:On("PLAYER_REGEN_ENABLED", look)
    self:On("ADDON_ACTION_BLOCKED", onRefused)
    self:On("ADDON_ACTION_FORBIDDEN", onRefused)
    if select(2, UnitClass("player")) == "ROGUE" then
        self:OnUnit("UNIT_SPELLCAST_SUCCEEDED", { "player" }, onCast)
    end
    look()
end

function module:OnDisable()
    for key in pairs(tried) do
        tried[key] = nil
    end
    for link in pairs(opened) do
        opened[link] = nil
    end
    for i in ipairs(order) do
        order[i] = nil
    end
end

-- Turning Open Special Containers on opens the ones already in the bags.
function module:OnOptionChanged()
    if self.enabled then
        look()
    end
end
