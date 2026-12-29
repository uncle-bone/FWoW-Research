-- Loot's Auto Roll rules: which roll to make on group loot, from plain values in and out, with no
-- calls to the game, so the offline tests run them; AutoRoll.lua reads the roll and the item and
-- hands them here.
local _, ns = ...

local internal = ns.modules.Loot.internal.autoRoll

-- The roll types RollOnLoot takes, as Blizzard's own roll buttons pass them (GroupLootFrame.xml
-- and .lua, Gethe/wow-ui-source `forever`, 2026-12-06): Pass 0, Need 1, Greed 2, Disenchant 3,
-- Transmog 4. Auto Roll makes only these three: never Need, which is the player's call, and there is
-- no Disenchant button on Forever.
internal.PASS = 0
internal.GREED = 2
internal.TRANSMOG = 4
internal.QUEST = 12 -- Enum.ItemClass.Questitem

local UNCOMMON = 2 -- Enum.ItemQuality.Uncommon, a green item

-- The kinds of items the player picks a roll for, as Settings lists them. Every item is just one.
internal.KINDS = { "unusable", "greens", "rest" }

---The kind an item is: "unusable" (armor or a weapon the character can never use), "greens" (any other
---green item that binds when equipped), or "rest". Nil while it isn't known whether the character can
---use it (the item's tooltip isn't loaded).
---@param item table as Decide takes it
---@return string?
function internal.Kind(item)
    if item.gear and item.never == nil then
        return nil
    elseif item.gear and item.never then
        return "unusable"
    elseif item.bindOnPickUp == false and item.bindsOnEquip and item.quality == UNCOMMON then
        return "greens"
    end
    return "rest"
end

---Which roll to make and the kind of item it's for, or nil and why the roll is left to the player:
---"key" (the Skip Key is held), "raid" (Not in Raids), "unknown" (it can't be read whether the item
---binds when picked up), "quest" (a quest item), "off" (its kind is off), "quality" (better than
---Highest Quality, or of a quality that can't be read), "button" (the game offers neither Greed nor
---Transmog), "confirm" (the game would ask about it and the answer can't be given for the player), or
---"wait" (something about the item isn't loaded: ask again). Greed is the button the game shows in that
---place: Transmog where it offers that, else Greed.
---`item` is the roll and its item: `bindOnPickUp`, `canGreed`, `canTransmog`, `quality`
---(Enum.ItemQuality), `gear` (armor or a weapon), `never` (the character can never use it),
---`bindsOnEquip`, and `quest`. `rules` are the options: each kind's "greed", "pass", or "off",
---`quality` (the best quality rolled on), and `notInRaids`. `state` is now: `inRaid`, `skip` (the Skip
---Key is held), and `canConfirm` (the game's question about a bind on pickup roll can be answered for
---the player).
---@param item table
---@param rules table
---@param state table
---@return number? rollType internal.PASS, internal.GREED, or internal.TRANSMOG
---@return string why the item's kind, or why there's no roll
function internal.Decide(item, rules, state)
    if state.skip then
        return nil, "key"
    elseif rules.notInRaids and state.inRaid then
        return nil, "raid"
    elseif item.bindOnPickUp == nil then
        return nil, "unknown"
    elseif item.quest then
        return nil, "quest"
    end
    local kind = internal.Kind(item)
    if not kind then
        return nil, "wait"
    elseif rules[kind] == "off" then
        return nil, "off"
    elseif not item.quality or item.quality > rules.quality then
        return nil, "quality"
    elseif rules[kind] == "pass" then
        return internal.PASS, kind
    end
    local rollType = item.canTransmog and internal.TRANSMOG or item.canGreed and internal.GREED or nil
    if not rollType then
        return nil, "button"
    elseif item.bindOnPickUp and not state.canConfirm then
        return nil, "confirm"
    end
    return rollType, kind
end
