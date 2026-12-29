-- Loot: chat's loot, currency, and money lines read back with the client's format strings, in
-- English and in languages that move arguments or pick words as the game draws them.
local T = ...
local ns, eq, same = T.ns, T.eq, T.same

-- enUS, build 1.60.1.71139 (GlobalStrings.enUS).
LOOT_ITEM_SELF = "You receive loot: %s"
LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d"
LOOT_ITEM_PUSHED_SELF = "You receive item: %s"
LOOT_ITEM_PUSHED_SELF_MULTIPLE = "You receive item: %sx%d"
LOOT_ITEM_CREATED_SELF = "You create: %s."
LOOT_ITEM_CREATED_SELF_MULTIPLE = "You create: %sx%d."
LOOT_ITEM = "%s receives loot: %s."
LOOT_ITEM_MULTIPLE = "%s receives loot: %sx%d."
CURRENCY_GAINED = "You receive currency: %s"
CURRENCY_GAINED_MULTIPLE = "You receive currency: %sx%d"
CURRENCY_GAINED_MULTIPLE_OVERFLOW = "You receive currency: %sx%d (You've earned the maximum amount of %s)"
YOU_LOOT_MONEY = "You loot %s"
YOU_LOOT_MONEY_MOD = "You loot %s (+%s)"
LOOT_MONEY_SPLIT = "Your share of the loot is %s."
LOOT_MONEY = "%s loots %s."
GOLD_AMOUNT, SILVER_AMOUNT, COPPER_AMOUNT = "%d Gold", "%d Silver", "%d Copper"
FACTION_STANDING_INCREASED = "Reputation with %s increased by %d."
FACTION_STANDING_DECREASED = "Reputation with %s decreased by %d."
FACTION_STANDING_INCREASED_ACCOUNT_WIDE = "Your Account's reputation with %s increased by %d."
T.load("Lib/Loot")
local Loot = ns.Loot

local CLOTH = "|cffffffff|Hitem:2589::::::::60:::::|h[Linen Cloth]|h|r"
local HONOR = "|cffffffff|Hcurrency:1901:0|h[Honor]|h|r"

same(Loot.Parse("CHAT_MSG_LOOT", "You receive loot: " .. CLOTH),
    { kind = "item", link = CLOTH, count = 1 }, "loot: one item")
same(Loot.Parse("CHAT_MSG_LOOT", "You receive loot: " .. CLOTH .. "x4"),
    { kind = "item", link = CLOTH, count = 4 }, "loot: a stack, counted")
same(Loot.Parse("CHAT_MSG_LOOT", "You receive item: " .. CLOTH .. "x2"),
    { kind = "item", link = CLOTH, count = 2 }, "loot: an item given")
same(Loot.Parse("CHAT_MSG_LOOT", "You create: " .. CLOTH .. "."),
    { kind = "item", link = CLOTH, count = 1 }, "loot: an item made")
same(Loot.Parse("CHAT_MSG_LOOT", "Thrall receives loot: " .. CLOTH .. "x3."),
    { kind = "item", link = CLOTH, count = 3, who = "Thrall" }, "loot: someone else's, with their name")
eq(Loot.Parse("CHAT_MSG_LOOT", "Thrall rolls 42 on " .. CLOTH), nil, "loot: a line of another kind")
eq(Loot.Parse("CHAT_MSG_LOOT", "Some other text"), nil, "loot: plain text")
same(Loot.Parse("CHAT_MSG_CURRENCY", "You receive currency: " .. HONOR .. "x15"),
    { kind = "currency", link = HONOR, count = 15 }, "loot: currency")
same(Loot.Parse("CHAT_MSG_CURRENCY",
    "You receive currency: " .. HONOR .. "x15 (You've earned the maximum amount of Honor)"),
    { kind = "currency", link = HONOR, count = 15 }, "loot: currency at its cap")
same(Loot.Parse("CHAT_MSG_MONEY", "You loot 1 Gold, 23 Silver, 4 Copper"),
    { kind = "money", money = "1 Gold, 23 Silver, 4 Copper", copper = 12304 }, "loot: money")
same(Loot.Parse("CHAT_MSG_MONEY", "Your share of the loot is 56 Copper."),
    { kind = "money", money = "56 Copper", copper = 56 }, "loot: a share of money")
same(Loot.Parse("CHAT_MSG_MONEY", "You loot 10 Silver (+1 Silver)"),
    { kind = "money", money = "10 Silver", copper = 1000 }, "loot: money with a bonus, without it")
eq(Loot.Parse("CHAT_MSG_MONEY", "Thrall loots 2 Silver."), nil, "loot: someone else's money")
eq(Loot.Copper("3|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t 7|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t"),
    307, "loot: money drawn with coin icons")
eq(Loot.Copper("nothing"), nil, "loot: text with no coins")

-- Reputation: the faction and how much, below zero for a loss.
local FACTION = "CHAT_MSG_COMBAT_FACTION_CHANGE"
same(Loot.Parse(FACTION, "Reputation with Argent Dawn increased by 25."),
    { kind = "reputation", name = "Argent Dawn", count = 25 }, "loot: reputation gained")
same(Loot.Parse(FACTION, "Reputation with Booty Bay decreased by 125."),
    { kind = "reputation", name = "Booty Bay", count = -125 }, "loot: reputation lost")
same(Loot.Parse(FACTION, "Your Account's reputation with Argent Dawn increased by 10."),
    { kind = "reputation", name = "Argent Dawn", count = 10 }, "loot: reputation for the account")
same(Loot.Parse(FACTION, "Reputation with Argent Dawn increased by 27. (+2.5 bonus)"),
    { kind = "reputation", name = "Argent Dawn", count = 27 }, "loot: reputation with a bonus after it")
eq(Loot.Parse(FACTION, "Reputation with Argent Dawn increased."), nil, "loot: reputation with no amount")
eq(Loot.Parse(FACTION, "You are now Honored with Argent Dawn."), nil, "loot: a new standing")

-- A secret line is never read.
T.game.secret = "secret"
eq(Loot.Parse("CHAT_MSG_LOOT", "secret"), nil, "loot: a secret line")
eq(Loot.ParseCached("CHAT_MSG_LOOT", "secret"), nil, "loot: a secret line, cached")
T.game.secret = nil
local first = Loot.ParseCached("CHAT_MSG_LOOT", "You receive loot: " .. CLOTH)
eq(Loot.ParseCached("CHAT_MSG_LOOT", "You receive loot: " .. CLOTH), first, "loot: the same line read once")

-- ruRU (GlobalStrings.ruRU, as UTF-8 bytes): the arguments numbered, and coins whose word the
-- game picks by the number (|4).
local GAINED = "\208\146\209\139 \208\191\208\190\208\187\209\131\209\135\208\176\208\181\209\130\208\181 "
    .. "\208\178\208\176\208\187\209\142\209\130\209\131 \226\128\147 " -- "You receive currency - "
local X = "\209\133" -- the Cyrillic letter, not "x"
local YOUR_LOOT = "\208\146\208\176\209\136\208\176 \208\180\208\190\208\177\209\139\209\135\208\176: "
local GOLDS = "\208\183\208\190\208\187\208\190\209\130\209\139\208\181" -- the plural form
local SILVERS = "\209\129\208\181\209\128\208\181\208\177\209\128\209\143\208\189\209\139\209\133"
local COPPER_FORMS = "\208\188\208\181\208\180\208\189\208\176\209\143 \208\188\208\190\208\189\208\181\209\130\208\176:"
    .. "\208\188\208\181\208\180\208\189\209\139\208\181 \208\188\208\190\208\189\208\181\209\130\209\139:"
    .. "\208\188\208\181\208\180\208\189\209\139\209\133 \208\188\208\190\208\189\208\181\209\130"
CURRENCY_GAINED_MULTIPLE = GAINED .. "%1$s" .. X .. "%2$d"
YOU_LOOT_MONEY, YOU_LOOT_MONEY_MOD = YOUR_LOOT .. "%s.", nil
GOLD_AMOUNT = "%d |4\208\183\208\190\208\187\208\190\209\130\208\176\209\143:" .. GOLDS
    .. ":\208\183\208\190\208\187\208\190\209\130\209\139\209\133;"
SILVER_AMOUNT = "%d |4\209\129\208\181\209\128\208\181\208\177\209\128\209\143\208\189\208\176\209\143:"
    .. "\209\129\208\181\209\128\208\181\208\177\209\128\209\143\208\189\209\139\208\181:" .. SILVERS .. ";"
COPPER_AMOUNT = "%d |4" .. COPPER_FORMS .. ";"
same(Loot.Parse("CHAT_MSG_CURRENCY", GAINED .. HONOR .. X .. "7"),
    { kind = "currency", link = HONOR, count = 7 }, "loot: ruRU numbered arguments")
eq(Loot.Parse("CHAT_MSG_MONEY", YOUR_LOOT .. "2 " .. GOLDS .. ", 5 " .. SILVERS .. ".").copper, 20500,
    "loot: ruRU coins, the word picked")
eq(Loot.Parse("CHAT_MSG_MONEY", YOUR_LOOT .. "1 |4" .. COPPER_FORMS .. ";.").copper, 1,
    "loot: ruRU coins, the escape still in the line")

-- A language that puts the arguments the other way round.
LOOT_ITEM_MULTIPLE = "%2$sx%3$d bekommt %1$s."
same(Loot.Parse("CHAT_MSG_LOOT", CLOTH .. "x2 bekommt Thrall."),
    { kind = "item", link = CLOTH, count = 2, who = "Thrall" }, "loot: arguments moved")

-- koKR: a particle the game picks by the sound before it (|1).
local MADE = " \235\167\140\235\147\164\236\151\136\236\138\181\235\139\136\235\139\164." -- " made."
local EUL, REUL = "\236\157\132", "\235\165\188"
LOOT_ITEM_CREATED_SELF = "%s|1" .. EUL .. ";" .. REUL .. ";" .. MADE
same(Loot.Parse("CHAT_MSG_LOOT", CLOTH .. REUL .. MADE),
    { kind = "item", link = CLOTH, count = 1 }, "loot: koKR particle, the word picked")

-- Group rolls (enUS, build 1.60.1.71619): each line of one, then the whole roll put together.
local HISTORY = "|HlootHistory:%d|h[Loot]|h: "
LOOT_ROLL_GREED = HISTORY .. "%s has selected Greed for: %s"
LOOT_ROLL_GREED_SELF = HISTORY .. "You have selected Greed for: %s"
LOOT_ROLL_NEED = HISTORY .. "%s has selected Need for: %s"
LOOT_ROLL_PASSED = HISTORY .. "%s passed on: %s"
LOOT_ROLL_PASSED_SELF = HISTORY .. "You passed on: %s"
LOOT_ROLL_ALL_PASSED = HISTORY .. "Everyone passed on: %s"
LOOT_ROLL_ROLLED_NEED = HISTORY .. "Need Roll - %d for %s by %s"
LOOT_ROLL_ROLLED_GREED = HISTORY .. "Greed Roll - %d for %s by %s"
LOOT_ROLL_WON = HISTORY .. "%s won: %s"
LOOT_ROLL_YOU_WON = HISTORY .. "You won: %s"
LOOT_ROLL_WON_NO_SPAM_GREED = HISTORY .. "%s (Greed - %d) Won: %s"

local function roll(text)
    return Loot.Parse("CHAT_MSG_LOOT", "|HlootHistory:7|h[Loot]|h: " .. text)
end
same(roll("Billy Strange has selected Greed for: " .. CLOTH),
    { kind = "roll", step = "picked", choice = "greed", who = "Billy Strange", link = CLOTH }, "roll: a choice")
same(roll("You have selected Greed for: " .. CLOTH),
    { kind = "roll", step = "picked", choice = "greed", link = CLOTH }, "roll: your own choice")
same(roll("Greed Roll - 72 for " .. CLOTH .. " by Skyda Ulfson"),
    { kind = "roll", step = "rolled", choice = "greed", who = "Skyda Ulfson", link = CLOTH, roll = 72 },
    "roll: a number")
same(roll("Billy Strange (Greed - 72) Won: " .. CLOTH),
    { kind = "roll", step = "won", choice = "greed", who = "Billy Strange", link = CLOTH, roll = 72 },
    "roll: the winner with their roll")
same(roll("Everyone passed on: " .. CLOTH), { kind = "roll", step = "allPassed", link = CLOTH },
    "roll: everyone passed")
eq(roll("Billy Strange won: nothing"), nil, "roll: a line with no item")

local rolls = Loot.NewRolls()
local function feed(now, ...)
    local result
    for _, text in ipairs({ ... }) do
        result = rolls:Add(roll(text), now, "Xh Awk")
    end
    return result
end
-- Two players tied: the one the game says won comes first.
same(feed(1, "You have selected Greed for: " .. CLOTH, "Godly One passed on: " .. CLOTH,
    "Greed Roll - 72 for " .. CLOTH .. " by Skyda Ulfson",
    "Greed Roll - 72 for " .. CLOTH .. " by Billy Strange",
    "Greed Roll - 1 for " .. CLOTH .. " by Xh Awk", "Billy Strange won: " .. CLOTH),
    { link = CLOTH, who = "Billy Strange", choice = "greed", roll = 72, allPassed = false, players = {
        { who = "Billy Strange", choice = "greed", roll = 72, won = true },
        { who = "Skyda Ulfson", choice = "greed", roll = 72 },
        { who = "Xh Awk", choice = "greed", roll = 1 },
        { who = "Godly One", choice = "pass" },
    } }, "rolls: a whole roll, a tie won by one")
-- A Need over a Greed, won by the player: `who` is left out as in the game's own loot lines.
same(feed(2, "Billy Strange has selected Greed for: " .. CLOTH,
    "Need Roll - 5 for " .. CLOTH .. " by Xh Awk", "You won: " .. CLOTH),
    { link = CLOTH, choice = "need", roll = 5, allPassed = false, players = {
        { who = "Xh Awk", choice = "need", roll = 5, won = true },
        { who = "Billy Strange", choice = "greed" },
    } }, "rolls: your own win, nothing left of the roll before")
eq(feed(3, "You passed on: " .. CLOTH), nil, "rolls: nothing until it ends")
eq(#feed(2000, "Everyone passed on: " .. CLOTH).players, 0, "rolls: one long unfinished is forgotten")
eq(feed(2001, "You passed on: " .. CLOTH), nil, "rolls: another begins")
rolls:Clear()
local passed = feed(2002, "Everyone passed on: " .. CLOTH)
eq(passed.allPassed and #passed.players, 0, "rolls: cleared")

-- ruRU's unnumbered choice names the item first.
LOOT_ROLL_GREED = HISTORY .. "%s. %s: Greed."
same(roll(CLOTH .. ". Billy Strange: Greed."),
    { kind = "roll", step = "picked", choice = "greed", who = "Billy Strange", link = CLOTH },
    "roll: the item before the player, unnumbered")

-- The game's question about a roll, answered once when two parts answer it.
local now, answers = 100, {}
GetTime = function() return now end
ConfirmLootRoll = function(rollID, rollType) answers[#answers + 1] = rollID .. ":" .. rollType end
eq(Loot.ConfirmRoll(7, 2), true, "confirm: the first answer is made")
eq(Loot.ConfirmRoll(7, 2), false, "confirm: the second of the same roll isn't")
eq(Loot.ConfirmRoll(8, 2), true, "confirm: another roll's is")
now = 102
eq(Loot.ConfirmRoll(8, 2), true, "confirm: asked again later, answered again")
same(answers, { "7:2", "8:2", "8:2" }, "confirm: what the game was told")
ConfirmLootRoll = function() error("refused") end
eq(Loot.ConfirmRoll(9, 2), false, "confirm: a call that fails says so")
