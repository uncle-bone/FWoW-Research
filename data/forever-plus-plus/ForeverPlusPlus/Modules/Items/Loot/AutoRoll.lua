-- Loot's Auto Roll: rolls on group loot by itself for the kinds of items the player picked, and says in
-- chat what it rolled and why. There are three kinds, each Greed, Pass, or off: gear the character can
-- never use, green items that bind when equipped, and everything else. One limit holds for them all,
-- the best quality rolled on. It never rolls Need. The game asks to confirm a Greed on an item that
-- binds when picked up (CONFIRM_LOOT_ROLL), and this answers for the rolls it made itself, no others.
-- AutoRollRules.lua has the rules; this file reads the roll and the item, and rolls.
--
-- From the `forever` branch of Gethe/wow-ui-source (2026-12-06): START_LOOT_ROLL (rollID, rollTime)
-- opens a roll (LootDocumentation.lua), GetLootRollItemInfo(rollID) gives the item's quality and
-- bindOnPickUp and whether the player may Greed (canGreed; while canTransmog, Blizzard's frame shows a
-- Transmog button in Greed's place, so Greed here is that roll then), and RollOnLoot(rollID,
-- rollType) is what Blizzard's own roll buttons call (GroupLootFrame.xml), with no confirm for
-- anything but a bind on pickup item. Once a roll is made the game takes its frame away
-- (CANCEL_LOOT_ROLL), as after a click. On Mainline RollOnLoot isn't protected and addons call it from
-- START_LOOT_ROLL; on Forever that is **Unverified**, so each call is noted (ns.Errors.Note) and a
-- refusal (ADDON_ACTION_BLOCKED or _FORBIDDEN) stops the part until /reload, with a notice saying so,
-- instead of repeating it on every roll.
local _, ns = ...

local format, pairs, ipairs, wipe, tostring = string.format, pairs, ipairs, wipe, tostring
local GetLootRollItemInfo, GetLootRollItemLink = GetLootRollItemInfo, GetLootRollItemLink
local RollOnLoot, ConfirmLootRoll = RollOnLoot, ConfirmLootRoll
local IsInRaid, C_Item = IsInRaid, C_Item

local L = ns.L
local Equipment = ns.Equipment
local internal = ns.modules.Loot.internal.autoRoll

local module = ns.modules.Loot:NewPart({
    key = "autoRoll", name = L.AUTOROLL_TITLE, description = L.AUTOROLL_DESC,
    section = L.AUTOROLL_TITLE,
}, {
    autoRoll = false, -- it rolls in the player's name
    -- What to roll on each kind: "greed", "pass", or "off". Only the one that can't cost the player
    -- gear starts on.
    autoRollUnusable = "greed", -- gear the character can never use
    autoRollGreens = "off", -- green items that bind when equipped
    autoRollRest = "off", -- anything else
    autoRollQuality = 3, -- the best quality rolled on (Enum.ItemQuality); better is the player's
    autoRollRaids = true, -- Not in Raids: leave every roll alone in a raid group
    autoRollSkipKey = "shift",
    autoRollChat = "global",
    autoRollLog = false,
})
module.added = "2.0.0"
module.quickToggle = "loot"
module.chatKey = "autoRollChat"

function module:IsAvailable()
    return RollOnLoot ~= nil and GetLootRollItemInfo ~= nil and GetLootRollItemLink ~= nil
        and C_Item ~= nil and C_Item.GetItemInfo ~= nil
end

local NOTE = "Auto Roll: RollOnLoot"
local refused = false -- the game refused a roll from an addon; stop until /reload

function module:Problem()
    return refused
end

module.notice = {
    -- A Greed on a bind on pickup item isn't made with the controller interface on (canConfirm below).
    ns.Gamepad.LimitedNotice(),
    { text = L.AUTOROLL_NOTICE, description = L.AUTOROLL_NOTICE_DESC },
    {
        text = L.AUTOROLL_REFUSED,
        description = L.AUTOROLL_REFUSED_DESC,
        shown = function()
            return refused
        end,
    },
}

-- Each kind's option and its name, which chat gives as the reason for a roll.
local KIND_OPTIONS = {
    unusable = { "autoRollUnusable", L.AUTOROLL_UNUSABLE },
    greens = { "autoRollGreens", L.AUTOROLL_GREENS },
    rest = { "autoRollRest", L.AUTOROLL_REST },
}

local function kindOption(kind, description)
    return {
        key = KIND_OPTIONS[kind][1],
        name = KIND_OPTIONS[kind][2],
        description = description,
        choices = {
            { "greed", L.AUTOROLL_GREED },
            { "pass", L.AUTOROLL_PASS },
            { "off", L.AUTOROLL_OFF },
        },
    }
end

module:AddOptions({
    kindOption("unusable", L.AUTOROLL_UNUSABLE_DESC),
    kindOption("greens", L.AUTOROLL_GREENS_DESC),
    kindOption("rest", L.AUTOROLL_REST_DESC),
    {
        key = "autoRollQuality",
        name = L.AUTOROLL_QUALITY,
        description = L.AUTOROLL_QUALITY_DESC,
        choices = {
            { 2, L.LOOTLOG_QUALITY_UNCOMMON },
            { 3, L.LOOTLOG_QUALITY_RARE },
            { 4, L.LOOTLOG_QUALITY_EPIC },
        },
    },
    { key = "autoRollRaids", name = L.AUTOROLL_RAIDS, description = L.AUTOROLL_RAIDS_DESC },
    ns.Keys.Option("autoRollSkipKey", { name = L.SKIP_KEY, description = L.AUTOROLL_KEY_DESC }),
    ns.ChatOption({ key = "autoRollChat", description = L.AUTOROLL_CHAT_DESC }),
    { key = "autoRollLog", name = L.AUTOROLL_LOG, description = L.AUTOROLL_LOG_DESC, debug = true,
        debugSection = L.DEBUG_SECTION_LOGGING },
})

-- The line a roll says in chat: what was rolled on the item, and the kind of item it is.
local LINES = {
    [internal.PASS] = L.AUTOROLL_LINE_PASS,
    [internal.GREED] = L.AUTOROLL_LINE_GREED,
    [internal.TRANSMOG] = L.AUTOROLL_LINE_TRANSMOG,
}
local function rolledText(rollType, kind, link)
    return format(LINES[rollType], link, KIND_OPTIONS[kind][2])
end

-- The options as AutoRollRules.lua reads them.
local function readRules(db)
    local rules = {
        quality = db.autoRollQuality,
        notInRaids = db.autoRollRaids,
    }
    for kind, option in pairs(KIND_OPTIONS) do
        rules[kind] = db[option[1]]
    end
    return rules
end

-- The Settings page's example: the roll the first kind that's on would make, on a made-up item, once
-- the client has the item.
function module:example()
    local rules = readRules(self.db)
    for _, kind in ipairs(internal.KINDS) do
        local action = rules[kind]
        if action ~= "off" then
            local link = ns.Previews.ItemLink(ns.Previews.ITEM.green)
            local rollType = action == "pass" and internal.PASS or internal.GREED
            return link and rolledText(rollType, kind, link) or nil
        end
    end
    return nil
end

-- What it did or didn't do with a roll, for finding out why (the Debug page's Logging).
local WHY = {
    key = L.AUTOROLL_LOG_KEY, raid = L.AUTOROLL_LOG_RAID, unknown = L.AUTOROLL_LOG_UNKNOWN,
    quest = L.AUTOROLL_LOG_QUEST, off = L.AUTOROLL_LOG_OFF, quality = L.AUTOROLL_LOG_QUALITY,
    button = L.AUTOROLL_LOG_BUTTON, confirm = L.AUTOROLL_LOG_CONFIRM,
    player = L.AUTOROLL_LOG_PLAYER, refused = L.AUTOROLL_LOG_REFUSED,
}
local function log(rollID, why, item)
    if not module.db.autoRollLog then
        return
    end
    local kind = KIND_OPTIONS[why]
    local facts = item and format(L.AUTOROLL_LOG_FACTS, item.link, tostring(item.quality),
        tostring(item.bindOnPickUp), tostring(item.canGreed), tostring(item.canTransmog),
        tostring(item.never)) or ""
    ns.Print(format(L.AUTOROLL_LOG_LINE, rollID, kind and kind[2] or WHY[why] or why, facts))
end

-- A flag from the game as true or false, or nil when it can't be read.
local function flag(value)
    if not ns.IsReadable(value) then
        return nil
    end
    return value and true or false
end

-- The roll and its item as AutoRollRules.lua reads them, or nil while the client hasn't loaded
-- the item (GET_ITEM_INFO_RECEIVED follows).
local function readRoll(rollID)
    local _, _, _, quality, bindOnPickUp, _, canGreed, _, _, _, _, _, canTransmog = GetLootRollItemInfo(rollID)
    local link = GetLootRollItemLink(rollID)
    if not ns.IsText(link, true) then
        return nil
    end
    local name, _, _, _, _, _, _, _, equipLoc, _, _, classID, subclassID = C_Item.GetItemInfo(link)
    if not name then
        return nil
    end
    local gear = (classID == Equipment.WEAPON or classID == Equipment.ARMOR)
        and ns.IsText(equipLoc, true) and equipLoc ~= "INVTYPE_NON_EQUIP_IGNORE"
    return {
        link = link,
        bindOnPickUp = flag(bindOnPickUp),
        canGreed = flag(canGreed),
        canTransmog = flag(canTransmog),
        quality = ns.IsNumber(quality) and quality or nil,
        gear = gear,
        never = gear and Equipment.NeverUse(link, classID, subclassID),
        quest = classID == internal.QUEST,
        bindsOnEquip = Equipment.BindsOnEquip(link) == true,
    }
end

-- The rolls whose item isn't loaded yet: rollID -> { inRaid, skip }, as things were when it opened.
local waiting = {}
local rolling -- the roll being made here right now, whose events aren't the player's doing
local settle

-- Rolls of ours on bind on pickup items, by rollID the roll made, whose question the game hasn't
-- asked yet. Not cleared by CANCEL_LOOT_ROLL, which might come before the question (not known on
-- Forever), but as a new roll takes the ID.
local confirming = {}

-- Whether the game's question about such a roll can be answered here. Not with the controller
-- interface on, where its popup can't be closed for the player (ns.ClosePopup).
local function canConfirm()
    return ConfirmLootRoll ~= nil and ns.HasEvent("CONFIRM_LOOT_ROLL") and not ns.Gamepad.On()
end

-- Rolls on `rollID` as the rules say, with the state it opened in. False while something about its
-- item isn't loaded yet.
local function try(rollID, state)
    local item = readRoll(rollID)
    if not item then
        return false
    end
    state.canConfirm = canConfirm()
    local rollType, why = internal.Decide(item, readRules(module.db), state)
    if why == "wait" then
        return false
    end
    log(rollID, why, item)
    if rollType then
        ns.Errors.Note(NOTE)
        -- Before the call, in case the game asks inside it.
        confirming[rollID] = item.bindOnPickUp and rollType ~= internal.PASS and rollType or nil
        rolling = rollID
        RollOnLoot(rollID, rollType)
        rolling = nil
        if not refused then
            module:Print(rolledText(rollType, why, item.link))
        end
    end
    return true
end

local function onItemInfo()
    settle()
end

-- Tries every roll, again as item data arrives while an item lacks it.
function settle()
    local loading = false
    for rollID, state in pairs(waiting) do
        if refused or try(rollID, state) then
            waiting[rollID] = nil
        else
            loading = true
        end
    end
    if loading then
        module:On("GET_ITEM_INFO_RECEIVED", onItemInfo)
    else
        module:Off("GET_ITEM_INFO_RECEIVED", onItemInfo)
    end
end

-- Leaves a roll that's waiting to the player: they picked something (RollOnLoot, hooked, so a Need the
-- game then asks about counts too), or it closed.
local function drop(rollID)
    if ns.IsNumber(rollID) and rollID ~= rolling and waiting[rollID] then
        waiting[rollID] = nil
        log(rollID, "player")
        settle()
    end
end

local function onStart(_, rollID)
    if not ns.IsNumber(rollID) then
        return
    end
    confirming[rollID] = nil
    if refused then
        log(rollID, "refused")
        return
    end
    waiting[rollID] = {
        inRaid = ns.IsTrue(IsInRaid()),
        skip = ns.Keys.IsDown(module.db.autoRollSkipKey),
    }
    settle()
end

-- The game's question about a roll made here is answered. One about any other roll is the player's
-- (or Auto Confirm Rolls').
local function onConfirm(_, rollID, rollType)
    local ours = ns.IsNumber(rollID) and confirming[rollID]
    if not ours then
        return
    end
    confirming[rollID] = nil
    if not refused and ns.IsNumber(rollType) and rollType == ours then
        ns.Errors.Note(NOTE)
        if ns.Loot.ConfirmRoll(rollID, rollType) and not refused then
            ns.ClosePopup("CONFIRM_LOOT_ROLL")
        end
    end
end

local function onCancel(_, rollID)
    drop(rollID)
end

local function onCancelAll()
    wipe(waiting)
    settle()
end

local function onRefused(_, addon)
    if not refused and ns.Errors.Refused(addon, NOTE) then
        refused = true
        onCancelAll()
        ns.RefreshSetting(module.name)
    end
end

function module:OnEnable()
    self:Hook("RollOnLoot", drop) -- not run by the call above, which is to the game's own function
    self:On("START_LOOT_ROLL", onStart)
    self:On("CANCEL_LOOT_ROLL", onCancel)
    if ns.HasEvent("CANCEL_ALL_LOOT_ROLLS") then
        self:On("CANCEL_ALL_LOOT_ROLLS", onCancelAll)
    end
    if ns.HasEvent("CONFIRM_LOOT_ROLL") then
        self:On("CONFIRM_LOOT_ROLL", onConfirm)
    end
    self:On("ADDON_ACTION_BLOCKED", onRefused)
    self:On("ADDON_ACTION_FORBIDDEN", onRefused)
end

function module:OnDisable()
    wipe(confirming)
    wipe(waiting)
end
