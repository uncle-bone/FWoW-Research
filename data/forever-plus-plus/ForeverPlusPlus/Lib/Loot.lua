-- Loot as the game says it in chat: the lines of CHAT_MSG_LOOT, CHAT_MSG_CURRENCY, and
-- CHAT_MSG_MONEY read back into what was got, by whom, and how many, and those of
-- CHAT_MSG_COMBAT_FACTION_CHANGE into the reputation gained or lost. They're read with the
-- client's own format strings (LOOT_ITEM_SELF and the rest, GlobalStrings), so this works in any
-- language the client is in and never matches English text. A group roll's lines (who picked what,
-- each roll, and who won) are read too, and `Loot.NewRolls` puts them together. Pure logic: nothing
-- here makes a frame or listens to an event, and the one call to the game is `Loot.ConfirmRoll`'s:
-- the answer to its question about a roll, shared by the two parts that give it.
local _, ns = ...

local _G, ipairs, tonumber, type = _G, ipairs, tonumber, type
local find, gmatch, gsub, match, sub = string.find, string.gmatch, string.gsub, string.match, string.sub
local sort = table.sort

local Loot = {}
ns.Loot = Loot

local confirmedID, confirmedType, confirmedAt -- the last roll answered

---Says Okay for the player to the game's question about a roll on a bind on pickup item. Two parts
---may answer the same question (Auto Confirm Rolls, and Auto Roll for a roll it made): the second
---within a second does nothing. The caller notes the call first (ns.Errors.Note), and closes the
---popup after unless the game refused it, so the player can still answer.
---@param rollID number
---@param rollType number
---@return boolean made whether this call made the answer
function Loot.ConfirmRoll(rollID, rollType)
    local now = _G.GetTime()
    if confirmedID == rollID and confirmedType == rollType and now - confirmedAt < 1 then
        return false
    end
    confirmedID, confirmedType, confirmedAt = rollID, rollType, now
    return (_G.pcall(_G.ConfirmLootRoll, rollID, rollType))
end

-- What each event's lines are made from: a format string's name and what its arguments are, in
-- the English string's order (a language that moves them says so with "%2$s"). A string with a
-- count goes before the same one without, since the one without would match it too. Read in
-- GlobalStrings.enUS, build 1.60.1.71139.
local SELF_ITEMS = {
    { "LOOT_ITEM_SELF_MULTIPLE", { "link", "count" } },
    { "LOOT_ITEM_SELF", { "link" } },
    { "LOOT_ITEM_PUSHED_SELF_MULTIPLE", { "link", "count" } }, -- quest rewards, purchases, mail
    { "LOOT_ITEM_PUSHED_SELF", { "link" } },
    { "LOOT_ITEM_BONUS_ROLL_SELF_MULTIPLE", { "link", "count" } },
    { "LOOT_ITEM_BONUS_ROLL_SELF", { "link" } },
    { "LOOT_ITEM_CREATED_SELF_MULTIPLE", { "link", "count" } }, -- crafted
    { "LOOT_ITEM_CREATED_SELF", { "link" } },
}
local GROUP_ITEMS = {
    { "LOOT_ITEM_MULTIPLE", { "who", "link", "count" } },
    { "LOOT_ITEM", { "who", "link" } },
    { "LOOT_ITEM_PUSHED_MULTIPLE", { "who", "link", "count" } },
    { "LOOT_ITEM_PUSHED", { "who", "link" } },
    { "LOOT_ITEM_BONUS_ROLL_MULTIPLE", { "who", "link", "count" } },
    { "LOOT_ITEM_BONUS_ROLL", { "who", "link" } },
}
local CURRENCY = {
    { "CURRENCY_GAINED_MULTIPLE_OVERFLOW", { "link", "count", "name" } },
    { "CURRENCY_GAINED_MULTIPLE_BONUS", { "link", "count" } },
    { "CURRENCY_GAINED_MULTIPLE", { "link", "count" } },
    { "CURRENCY_GAINED", { "link" } },
    { "ACCOUNT_CURRENCY_GAINED_MULTIPLE_OVERFLOW", { "link", "count", "name" } },
    { "ACCOUNT_CURRENCY_GAINED_MULTIPLE_BONUS", { "link", "count" } },
    { "ACCOUNT_CURRENCY_GAINED_MULTIPLE", { "link", "count" } },
}
-- Only the player's own money: "%s loots %s." (LOOT_MONEY) is someone else's.
local MONEY = {
    { "YOU_LOOT_MONEY_GUILD", { "money", "guild" } },
    { "YOU_LOOT_MONEY_MOD", { "money", "bonus" } },
    { "YOU_LOOT_MONEY", { "money" } },
    { "LOOT_MONEY_SPLIT_GUILD", { "money", "guild" } },
    { "LOOT_MONEY_SPLIT_MOD", { "money", "bonus" } },
    { "LOOT_MONEY_SPLIT", { "money" } },
}
-- Reputation gained and lost, with how much. The lines without an amount ("Reputation with %s
-- increased.") aren't read: there's nothing to count.
local REPUTATION_UP = {
    { "FACTION_STANDING_INCREASED", { "name", "count" } },
    { "FACTION_STANDING_INCREASED_ACCOUNT_WIDE", { "name", "count" } },
}
local REPUTATION_DOWN = {
    { "FACTION_STANDING_DECREASED", { "name", "count" } },
    { "FACTION_STANDING_DECREASED_ACCOUNT_WIDE", { "name", "count" } },
}
-- Group rolls, which CHAT_MSG_LOOT tells of as well: what a line says (`step`) and the choice it
-- names, if any. A string that would also match another's lines goes after it: the player's own
-- before anyone's, and the winner with their roll (what the game writes with showLootSpam off)
-- before the winner alone. LOOT_ROLL_STARTED isn't here: it's only an item after "[Loot]:", so its
-- pattern matches every other line. Read in GlobalStrings, build 1.60.1.71619.
local SELF_ROLL, OTHER_ROLL = { "id", "roll", "link" }, { "id", "who", "roll", "link" }
local SELF_PICK, OTHER_PICK = { "id", "link" }, { "id", "who", "link" }
local ROLLED = { "id", "roll", "link", "who" }
local ROLLS = {
    { "LOOT_ROLL_YOU_WON_NO_SPAM_NEED", SELF_ROLL, "won", "need" },
    { "LOOT_ROLL_YOU_WON_NO_SPAM_NEED_OFF_SPEC", SELF_ROLL, "won", "need" },
    { "LOOT_ROLL_YOU_WON_NO_SPAM_GREED", SELF_ROLL, "won", "greed" },
    { "LOOT_ROLL_YOU_WON_NO_SPAM_DE", SELF_ROLL, "won", "disenchant" },
    { "LOOT_ROLL_YOU_WON_NO_SPAM_TRANSMOG", SELF_ROLL, "won", "transmog" },
    { "LOOT_ROLL_WON_NO_SPAM_NEED", OTHER_ROLL, "won", "need" },
    { "LOOT_ROLL_WON_NO_SPAM_NEED_OFF_SPEC", OTHER_ROLL, "won", "need" },
    { "LOOT_ROLL_WON_NO_SPAM_GREED", OTHER_ROLL, "won", "greed" },
    { "LOOT_ROLL_WON_NO_SPAM_DE", OTHER_ROLL, "won", "disenchant" },
    { "LOOT_ROLL_WON_NO_SPAM_TRANSMOGRIFICATION", OTHER_ROLL, "won", "transmog" },
    { "LOOT_ROLL_ROLLED_NEED_ROLE_BONUS", { "roll", "link", "who" }, "rolled", "need" },
    { "LOOT_ROLL_ROLLED_NEED", ROLLED, "rolled", "need" },
    { "LOOT_ROLL_ROLLED_GREED", ROLLED, "rolled", "greed" },
    { "LOOT_ROLL_ROLLED_TRANSMOG", ROLLED, "rolled", "transmog" },
    { "LOOT_ROLL_ROLLED_DE", { "roll", "link", "who" }, "rolled", "disenchant" },
    { "LOOT_ROLL_LOST_ROLL", { "id", "type", "roll", "link" }, "lost" },
    { "LOOT_ROLL_YOU_WON", SELF_PICK, "won" },
    { "LOOT_ROLL_ALL_PASSED", SELF_PICK, "allPassed" },
    { "LOOT_ROLL_NEED_SELF", SELF_PICK, "picked", "need" },
    { "LOOT_ROLL_NEED_SELF_OFF_SPEC", SELF_PICK, "picked", "need" },
    { "LOOT_ROLL_GREED_SELF", SELF_PICK, "picked", "greed" },
    { "LOOT_ROLL_DISENCHANT_SELF", SELF_PICK, "picked", "disenchant" },
    { "LOOT_ROLL_PASSED_SELF_AUTO", SELF_PICK, "picked", "pass" },
    { "LOOT_ROLL_PASSED_SELF", SELF_PICK, "picked", "pass" },
    { "LOOT_ROLL_NEED", OTHER_PICK, "picked", "need" },
    { "LOOT_ROLL_GREED", OTHER_PICK, "picked", "greed" },
    { "LOOT_ROLL_DISENCHANT", { "who", "link" }, "picked", "disenchant" },
    { "LOOT_ROLL_PASSED_AUTO", { "who", "link" }, "picked", "pass" },
    { "LOOT_ROLL_PASSED_AUTO_FEMALE", { "who", "link" }, "picked", "pass" },
    { "LOOT_ROLL_PASSED", OTHER_PICK, "picked", "pass" },
    { "LOOT_ROLL_WON", OTHER_PICK, "won" },
}
-- A coin's name in money text ("12 Silver"), and the copper it's worth.
local COINS = { { "GOLD_AMOUNT", 10000 }, { "SILVER_AMOUNT", 100 }, { "COPPER_AMOUNT", 1 } }
-- The coin icons GetCoinTextureString writes, for money text drawn with them instead of words.
local COIN_ICONS = { { "UI%-GoldIcon", 10000 }, { "UI%-SilverIcon", 100 }, { "UI%-CopperIcon", 1 } }

-- Grammar escapes ------------------------------------------------------------------------------
-- Some languages' strings hold a choice of words the game picks as it draws the text: "|4a:b:c;"
-- by the number before it (ruRU's coins) and "|1a;b;" by the sound before it (koKR's particles).
-- A line in chat may still hold the escape or may hold the word it picked, so a string gives one
-- pattern as written and one for each word it could pick.

-- The first escape in `text`: where it starts and ends, and its words.
local function firstEscape(text)
    local s, e, words = find(text, "|4([^;]*);")
    local s1, e1, a, b = find(text, "|1([^;]*);([^;]*);")
    if s1 and (not s or s1 < s) then
        return s1, e1, { a, b }
    end
    if not s then
        return nil
    end
    local list = {}
    for word in gmatch(words, "[^:]+") do
        list[#list + 1] = word
    end
    return s, e, list
end

-- `text` with each escape replaced by each of its words, every way, after `text` as written.
local function variants(text)
    local list, todo = { text }, { text }
    while #todo > 0 do
        local nextTodo = {}
        for _, item in ipairs(todo) do
            local s, e, words = firstEscape(item)
            if s then
                for _, word in ipairs(words) do
                    local made = sub(item, 1, s - 1) .. word .. sub(item, e + 1)
                    nextTodo[#nextTodo + 1] = made
                    if not firstEscape(made) then
                        list[#list + 1] = made
                    end
                end
            end
        end
        todo = nextTodo
    end
    return list
end

-- Format strings as patterns ---------------------------------------------------------------------

-- Which argument each capture is, in order: "%2$s" is the second, a plain "%s" the next one.
local function argumentOrder(formatString)
    local order, count = {}, 0
    for position in gmatch(formatString, "%%(%d*)%$?[sd]") do
        count = count + 1
        order[#order + 1] = tonumber(position) or count
    end
    return order
end

local compiled = {} -- format string -> { patterns, order }

-- The anchored patterns that read a line made from `formatString`, and its argument order.
local function compile(formatString)
    local entry = compiled[formatString]
    if not entry then
        local patterns = {}
        for _, text in ipairs(variants(formatString)) do
            patterns[#patterns + 1] = "^" .. ns.Text.FormatPattern(text, true) .. "$"
        end
        entry = { patterns, argumentOrder(formatString) }
        compiled[formatString] = entry
    end
    return entry
end

-- What `text` says by the first of `list`'s strings it was made from: its arguments by name, and
-- that string's entry in `list`. Nil when it's none of them.
local function read(list, text)
    for _, item in ipairs(list) do
        local formatString = _G[item[1]]
        if type(formatString) == "string" then
            local entry = compile(formatString)
            for _, pattern in ipairs(entry[1]) do
                local found = { match(text, pattern) }
                if found[1] then
                    local result, names = {}, item[2]
                    for i, argument in ipairs(entry[2]) do
                        local name = names[argument]
                        if name then
                            result[name] = found[i]
                        end
                    end
                    return result, item
                end
            end
        end
    end
end

local ITEM_LINK = "|Hitem:"

-- What a line about a group roll says, or nil.
local function readRoll(text)
    local result, item = read(ROLLS, text)
    if not result then
        return nil
    end
    local who, link = result.who, result.link
    -- ruRU's strings name the item before the player without numbering them, so which is which is
    -- told by the item's link.
    if who and find(who, ITEM_LINK, 1, true) then
        who, link = link, who
    end
    if not find(link, ITEM_LINK, 1, true) then
        return nil
    end
    return { kind = "roll", step = item[3], choice = item[4], who = who, link = link,
        roll = tonumber(result.roll) }
end

---How much copper money text such as "1 Gold, 23 Silver, 4 Copper" is, in the client's words for
---its coins (GOLD_AMOUNT and the rest), or drawn with coin icons. Nil when it names no coin.
---@param text string
---@return number?
function Loot.Copper(text)
    if not ns.IsText(text, true) then
        return nil
    end
    local copper, found = 0, false
    for _, coin in ipairs(COINS) do
        local formatString = _G[coin[1]]
        if type(formatString) == "string" then
            for _, variant in ipairs(variants(formatString)) do
                local amount = match(text, ns.Text.FormatPattern(variant, true))
                if amount then
                    copper, found = copper + tonumber(amount) * coin[2], true
                    break
                end
            end
        end
    end
    if not found then
        for _, coin in ipairs(COIN_ICONS) do
            local amount = match(text, "(%d+)%s*|T[^|]*" .. coin[1])
            if amount then
                copper, found = copper + tonumber(amount) * coin[2], true
            end
        end
    end
    return found and copper or nil
end

---What a loot line in chat says, or nil when it isn't one this reads (or can't be read). For
---CHAT_MSG_LOOT: `{ kind = "item", link, count }`, with `who` when it's someone else's. For
---CHAT_MSG_CURRENCY: `{ kind = "currency", link, count }`. For CHAT_MSG_MONEY, the player's own
---only: `{ kind = "money", money (the text), copper (nil when its coins can't be read) }`. For
---CHAT_MSG_COMBAT_FACTION_CHANGE: `{ kind = "reputation", name (the faction), count }`, `count`
---below zero for reputation lost. A CHAT_MSG_LOOT line about a group roll is `{ kind = "roll",
---step, choice, who, link, roll }`: `step` is "picked", "rolled", "lost" (your own losing roll),
---"won", or "allPassed"; `choice` "need", "greed", "transmog", "disenchant", or "pass", when the
---line names it; and `who` nil for the player where the game writes "You".
---@param event string
---@param text any the event's first argument, which may be secret
---@return table?
function Loot.Parse(event, text)
    if not ns.IsText(text, true) then
        return nil
    end
    local result, kind
    if event == "CHAT_MSG_COMBAT_FACTION_CHANGE" then
        -- A bonus is written after the line in brackets ("(+2.5 bonus)",
        -- FACTION_STANDING_INCREASED_ACH_PART and the rest): read without them. The amount is the
        -- whole gain, bonus and all.
        local line, cut = text, 1
        while cut > 0 do
            line, cut = gsub(line, "%s*%([^()]*%)$", "")
        end
        local sign = 1
        result = read(REPUTATION_UP, line)
        if not result then
            result, sign = read(REPUTATION_DOWN, line), -1
        end
        local amount = result and tonumber(result.count)
        if not (amount and result.name) then
            return nil
        end
        return { kind = "reputation", name = result.name, count = amount * sign }
    elseif event == "CHAT_MSG_LOOT" then
        kind = "item"
        result = read(SELF_ITEMS, text) or read(GROUP_ITEMS, text)
        if not result then
            return readRoll(text)
        end
    elseif event == "CHAT_MSG_CURRENCY" then
        kind = "currency"
        result = read(CURRENCY, text)
    elseif event == "CHAT_MSG_MONEY" then
        result = read(MONEY, text)
        if result then
            result.kind = "money"
            result.copper = Loot.Copper(result.money)
            result.bonus, result.guild = nil, nil
        end
        return result
    end
    if not (result and result.link) then
        return nil
    end
    result.kind = kind
    result.count = tonumber(result.count) or 1
    result.name = nil
    return result
end

-- A loot line read once is kept, since a chat filter asks again for each chat window that shows it.
local lastEvent, lastText, lastResult

---Loot.Parse, remembering the last line read, for a chat filter that's asked once per window.
---@param event string
---@param text any
---@return table?
function Loot.ParseCached(event, text)
    if not ns.IsText(text, true) then
        return nil
    end
    if event ~= lastEvent or text ~= lastText then
        lastEvent, lastText, lastResult = event, text, Loot.Parse(event, text)
    end
    return lastResult
end

-- Group rolls ------------------------------------------------------------------------------------

local ROLL_AGE = 600 -- seconds: a roll with no end heard by then is forgotten
-- The order a finished roll lists its players in: by choice, then the highest roll.
local RANK = { need = 1, transmog = 2, greed = 3, disenchant = 3, pass = 4 }

---@class LootRoller
---@field who string
---@field choice string? "need", "greed", "transmog", "disenchant", or "pass"
---@field roll number? nil for someone who didn't roll
---@field won boolean?

---@class LootRollResult
---@field link string
---@field who string? the winner, nil for the player or when everyone passed
---@field choice string? the winner's
---@field roll number? the winner's
---@field allPassed boolean
---@field players LootRoller[] the winner first

---Puts a group roll's chat lines together. `rolls:Add(entry, now, me)` takes each "roll" entry
---Loot.Parse gives, with GetTime() and the player's own name, and returns the whole roll
---(LootRollResult) on the line that ends it, else nil. A roll is known by its item's link, so two
---of one item rolled on at once can mix up who passed; each one's rolls and winner come together,
---so those stay right. `rolls:Clear()` forgets the ones not finished.
---@return table
function Loot.NewRolls()
    local open = {} -- item link -> { at, players }
    local rolls = {}

    local function playerOf(players, who)
        for _, player in ipairs(players) do
            if player.who == who then
                return player
            end
        end
        local player = { who = who }
        players[#players + 1] = player
        return player
    end

    function rolls:Add(entry, now, me)
        local drop = open[entry.link]
        if not drop or now - drop.at > ROLL_AGE then
            drop = { players = {} }
            open[entry.link] = drop
        end
        drop.at = now
        local players = drop.players
        local who = entry.who or me
        local player = entry.step ~= "allPassed" and who and playerOf(players, who) or nil
        if player then
            player.choice = entry.choice or player.choice
            player.roll = entry.roll or player.roll
        end
        if entry.step ~= "won" and entry.step ~= "allPassed" then
            return nil
        end
        open[entry.link] = nil
        for i, other in ipairs(players) do
            other.won = other == player or nil
            other.at = i
        end
        sort(players, function(a, b)
            if a.won ~= b.won then
                return a.won == true
            end
            local rankA, rankB = RANK[a.choice] or 5, RANK[b.choice] or 5
            if rankA ~= rankB then
                return rankA < rankB
            end
            local rollA, rollB = a.roll or 0, b.roll or 0
            if rollA ~= rollB then
                return rollA > rollB
            end
            return a.at < b.at
        end)
        for _, other in ipairs(players) do
            other.at = nil
        end
        return { link = entry.link, who = entry.who, choice = player and player.choice,
            roll = player and player.roll, allPassed = entry.step == "allPassed", players = players }
    end

    function rolls:Clear()
        open = {}
    end

    return rolls
end
