-- Loot's Auto Roll rules: which roll to make on group loot, and when to leave it to the player.
-- The part's own rules file is loaded onto a stand-in module, so these are its real rules.
local T = ...
local ns, eq = T.ns, T.eq

local internal = {}
ns.modules = { Loot = { internal = { autoRoll = internal } } }
T.load("Modules/Items/Loot/AutoRollRules", ns)

local decide = internal.Decide
eq(internal.PASS, 0, "roll types: Pass is 0, as Blizzard's Pass button")
eq(internal.GREED, 2, "roll types: Greed is 2, as Blizzard's Greed button")
eq(internal.TRANSMOG, 4, "roll types: Transmog is 4, as Blizzard's Transmog button")

local NONE = {} -- a field laid over as nil: something that can't be read, or isn't loaded

local function over(out, fields)
    for key, value in pairs(fields or {}) do
        if value == NONE then
            value = nil
        end
        out[key] = value
    end
    return out
end

-- A green sword the character can use, that binds to nobody, with Greed offered.
local function item(fields)
    return over({ bindOnPickUp = false, canGreed = true, canTransmog = false, quality = 2, gear = true,
        never = false, bindsOnEquip = false, quest = false }, fields)
end
-- The options as they ship.
local function rules(fields)
    return over({ unusable = "greed", greens = "off", rest = "off", quality = 3, notInRaids = true }, fields)
end
local function now(fields)
    return over({ inRaid = false, skip = false, canConfirm = true }, fields)
end

-- The result as one string, so a check reads both values.
local function roll(itemFields, ruleFields, nowFields)
    local rollType, why = decide(item(itemFields), rules(ruleFields), now(nowFields))
    return tostring(rollType) .. " " .. tostring(why)
end

-- Which kind an item is: always just one ---------------------------------------------------------

local function kind(fields)
    return internal.Kind(item(fields))
end
eq(kind({ never = true }), "unusable", "kind: gear the character can never use")
eq(kind({ never = true, bindsOnEquip = true }), "unusable", "kind: green and binding when equipped too")
eq(kind({ never = NONE }), nil, "kind: not known until the tooltip is loaded")
eq(kind({ bindsOnEquip = true }), "greens", "kind: a green that binds when equipped, though usable")
eq(kind({ bindsOnEquip = true, gear = false, never = NONE }), "greens", "kind: gear or not")
eq(kind({ bindsOnEquip = true, quality = 3 }), "rest", "kind: a blue isn't a green")
eq(kind({ bindsOnEquip = true, bindOnPickUp = true }), "rest", "kind: nor one that binds when picked up")
eq(kind({}), "rest", "kind: nor one that doesn't bind")
eq(kind({ gear = false, never = NONE }), "rest", "kind: a recipe waits for no tooltip")

-- What each kind's choice does --------------------------------------------------------------------

local UNUSABLE = { never = true }
local GREEN = { bindsOnEquip = true }
eq(roll(UNUSABLE), "2 unusable", "unusable: Greed, as it ships")
eq(roll(UNUSABLE, { unusable = "pass" }), "0 unusable", "unusable: Pass")
eq(roll(UNUSABLE, { unusable = "off" }), "nil off", "unusable: Off leaves it")
eq(roll({ never = NONE }), "nil wait", "unusable: not known yet, so ask again")
eq(roll(GREEN), "nil off", "greens: off as it ships")
eq(roll(GREEN, { greens = "greed" }), "2 greens", "greens: Greed")
eq(roll(GREEN, { greens = "pass" }), "0 greens", "greens: Pass")
eq(roll({}), "nil off", "rest: off as it ships")
eq(roll({}, { rest = "greed" }), "2 rest", "rest: Greed")
eq(roll({}, { rest = "pass" }), "0 rest", "rest: Pass")

-- Off means the player rolls, whatever the other kinds are set to.
eq(roll({ never = true, bindsOnEquip = true }, { unusable = "off", greens = "greed", rest = "pass" }), "nil off",
    "off: gear they can't use isn't taken by another kind")
eq(roll(GREEN, { rest = "pass" }), "nil off", "off: nor a green by Everything Else")

-- Highest Quality: the same for every kind --------------------------------------------------------------

local ALL = { unusable = "greed", greens = "greed", rest = "greed" }
for _, bound in ipairs({ true, false }) do
    for _, never in ipairs({ true, false }) do
        local function of(quality, limit)
            return roll({ never = never, bindOnPickUp = bound, quality = quality }, over({ quality = limit }, ALL))
        end
        local name = never and "unusable" or "rest"
        eq(of(3, 3), "2 " .. name, "quality: a blue up to Rare")
        eq(of(4, 3), "nil quality", "quality: an epic is left alone up to Rare")
        eq(of(4, 4), "2 " .. name, "quality: an epic up to Epic")
        eq(of(5, 4), "nil quality", "quality: a legendary is always left alone")
        eq(of(3, 2), "nil quality", "quality: a blue is left alone up to Uncommon")
        eq(of(NONE, 4), "nil quality", "quality: one that can't be read is left alone")
    end
end
eq(roll({ never = true, bindsOnEquip = true, quality = 4 }, { unusable = "pass" }), "nil quality",
    "quality: an epic isn't passed on either")

-- What's always the player's ------------------------------------------------------------------------------

eq(roll({ gear = false, quest = true }, ALL), "nil quest", "a quest item")
eq(roll({ never = true, bindOnPickUp = NONE }, ALL), "nil unknown", "an item whose binding can't be read")
eq(roll(UNUSABLE, nil, { inRaid = true }), "nil raid", "raids: Not in Raids leaves it")
eq(roll(UNUSABLE, { notInRaids = false }, { inRaid = true }), "2 unusable", "raids: with it off, rolls there too")
eq(roll(UNUSABLE, nil, { skip = true }), "nil key", "skip key: held leaves it")

-- The buttons the game offers -------------------------------------------------------------------------------

eq(roll({ never = true, canGreed = false }), "nil button", "buttons: no Greed, no roll")
eq(roll({ never = true, canGreed = NONE }), "nil button", "buttons: Greed that can't be read, no roll")
eq(roll({ never = true, canGreed = false }, { unusable = "pass" }), "0 unusable", "buttons: Pass needs none")
eq(roll({ never = true, canTransmog = true }), "4 unusable", "buttons: Transmog in Greed's place")
eq(roll({ never = true, canTransmog = true, canGreed = false }), "4 unusable", "buttons: Transmog alone")
eq(roll({ never = true, canTransmog = NONE }), "2 unusable", "buttons: Transmog that can't be read is no Transmog")
eq(roll({ never = true, bindOnPickUp = true }, nil, { canConfirm = false }), "nil confirm",
    "confirm: no Greed where the game's question can't be answered")
eq(roll({ never = true, bindOnPickUp = true }, { unusable = "pass" }, { canConfirm = false }), "0 unusable",
    "confirm: Pass asks nothing")
eq(roll(UNUSABLE, nil, { canConfirm = false }), "2 unusable", "confirm: only a bind on pickup item asks")

-- Never Need ---------------------------------------------------------------------------------------------------

local seen = {}
for _, choice in ipairs({ "greed", "pass", "off" }) do
    for bits = 0, 31 do
        local function bit(n)
            return math.floor(bits / 2 ^ n) % 2 == 1
        end
        local rollType = decide(item({ never = bit(0), bindsOnEquip = bit(1), bindOnPickUp = bit(2),
            canTransmog = bit(3), gear = bit(4) }), rules({ unusable = choice, greens = choice, rest = choice }), now())
        seen[tostring(rollType)] = true
    end
end
eq(seen["1"], nil, "never Need, whatever the options")
eq(seen["3"], nil, "never Disenchant")
eq(seen["0"] and seen["2"] and seen["4"], true, "the others were all seen, so the loop above checks something")
