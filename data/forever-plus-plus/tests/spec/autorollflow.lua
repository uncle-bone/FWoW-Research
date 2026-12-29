-- Loot's Auto Roll as rolls open, load, and close: which calls it makes to the game and when.
-- tests/spec/autoroll.lua has the rules themselves.
local T = ...
local eq = T.eq

local clock = 100
local calls = {} -- what was called on the game: "roll 1 2", "confirm 1 2"
local loaded, rolls = {}, {} -- link -> its data is in; rollID -> { bound, greed, transmog, link }
local down, inRaid, refuse = false, false, false
local fire

local ns, env, broken = T.Whole(function(e)
    e.GetTime = function() return clock end
    e.RollOnLoot = function(rollID, rollType)
        calls[#calls + 1] = "roll " .. rollID .. " " .. rollType
        if refuse then
            fire("ADDON_ACTION_BLOCKED", "ForeverPlusPlus", "UNKNOWN()")
        end
    end
    e.ConfirmLootRoll = function(rollID, rollType)
        calls[#calls + 1] = "confirm " .. rollID .. " " .. rollType
    end
    e.IsInRaid = function() return inRaid end
    e.GetLootRollItemLink = function(rollID) return rolls[rollID].link end
    e.GetLootRollItemInfo = function(rollID)
        local roll = rolls[rollID]
        return 1, "Item", 1, 3, roll.bound, true, roll.greed ~= false, false, 0, 0, 0, 0, roll.transmog or false
    end
    e.C_Item.GetItemInfo = function(link)
        if loaded[link] then
            return "Item", link, 3, 20, 15, "", "", 1, "INVTYPE_CHEST", 1, 1, 4, 4, 1
        end
    end
end)
eq(#broken, 0, "auto roll: the whole addon loads")

local parent = ns.modules.Loot
local module = parent.partsByKey.autoRoll
local heard, hooked = {}, {}
module.On = function(_, event, fn) heard[event] = fn end
module.Off = function(_, event) heard[event] = nil end
module.Hook = function(_, name, fn) hooked[name] = fn end
local said = {}
module.Print = function(_, text) said[#said + 1] = text end
ns.HasEvent = function() return true end
ns.RefreshSetting = function() end
ns.ClosePopup = function() end
ns.Gamepad.On = function() return false end
ns.Keys.IsDown = function() return down end
local never = true
ns.Equipment.NeverUse = function() return never end

local db = setmetatable({}, { __index = parent.defaults })
module.enabled, module.db = true, db
module:OnEnable()

function fire(event, ...)
    if heard[event] then
        heard[event](event, ...)
    end
end
-- The calls made since the last look, as one string.
local function made()
    local out = table.concat(calls, ", ")
    calls = {}
    return out
end
local function open(rollID, fields)
    rolls[rollID] = fields or {}
    rolls[rollID].link = rolls[rollID].link or "item:1"
    fire("START_LOOT_ROLL", rollID, 60000)
end
loaded["item:1"] = true

-- The roll, and what the game asks after.
open(1)
eq(made(), "roll 1 2", "rolls as the roll opens")
eq(#said, 1, "and says so")
fire("CONFIRM_LOOT_ROLL", 1, 2, "")
eq(made(), "", "a question about a roll that doesn't bind isn't one it expects")
open(2, { bound = true })
fire("CONFIRM_LOOT_ROLL", 2, 2, "")
eq(made(), "roll 2 2, confirm 2 2", "answers the question about its own roll")
clock = clock + 5
fire("CONFIRM_LOOT_ROLL", 2, 2, "")
eq(made(), "", "once")
open(3, { bound = true })
fire("CONFIRM_LOOT_ROLL", 3, 1, "")
eq(made(), "roll 3 2", "never answers for a Need")
fire("CONFIRM_LOOT_ROLL", 9, 2, "")
eq(made(), "", "nor for a roll the player made")
open(4, { bound = true, transmog = true })
fire("CONFIRM_LOOT_ROLL", 4, 4, "")
eq(made(), "roll 4 4, confirm 4 4", "Transmog in Greed's place, answered too")

-- Items the client hasn't loaded.
open(12, { link = "item:2" })
eq(made(), "", "waits for the item")
eq(heard.GET_ITEM_INFO_RECEIVED ~= nil, true, "listening for it")
loaded["item:2"], never = true, nil
fire("GET_ITEM_INFO_RECEIVED", 2, true)
eq(made(), "", "and for its tooltip")
never = true
fire("GET_ITEM_INFO_RECEIVED", 2, true)
eq(made(), "roll 12 2", "then rolls")
eq(heard.GET_ITEM_INFO_RECEIVED, nil, "and stops listening")
down = true
open(5, { link = "item:3" })
down = false
open(6, { link = "item:3" })
open(7, { link = "item:3" })
open(8, { link = "item:3" })
hooked.RollOnLoot(6, 1)
fire("CANCEL_LOOT_ROLL", 7)
loaded["item:3"] = true
fire("GET_ITEM_INFO_RECEIVED", 3, true)
eq(made(), "roll 8 2", "meanwhile: not one with the Skip Key held as it opened, rolled on by the player, or closed")

-- Raids.
inRaid = true
open(13)
eq(made(), "", "not in raids")
inRaid = false

-- The game refuses: one try, then nothing until a reload.
open(14, { link = "item:4" })
open(15, { link = "item:4" })
refuse, loaded["item:4"] = true, true
fire("GET_ITEM_INFO_RECEIVED", 4, true)
eq(#calls, 1, "a refusal stops it, for the roll beside it too")
eq(module:Problem(), true, "and Settings says so")
calls = {}
open(16)
eq(made(), "", "no more rolls after")
