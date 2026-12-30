-- Mount Speed Gear with five full bags. Count real bag reads and item lookups across the
-- part's event queue, equipment swaps, and retries. Only the client is simulated.
local T = ...
local eq = T.eq
local riding = { [8] = "item:800:464", [10] = "item:1000:930", [14] = "item:11122" }
local original = { [8] = "item:81:31", [10] = "item:101:7:11:12:::-8", [14] = "item:7148" }
local bags, worn, locked = {}, {}, {}
local reads, lookups, swaps = 0, 0, 0
local mounted, cursor, run, busy, afterCombat, moveNext, refused, rejected, slotLocked
local unboundAt
local function index(bag, slot) return bag * 20 + slot end
for i = 1, 100 do
    bags[i] = "item:" .. (5000 + i) .. ":0:0:0:0:0:0:0:60:0:0:0:0:0"
end
for slot, link in pairs(original) do worn[slot] = link end
bags[98], bags[99], bags[100] = riding[8], riding[10], riding[14]
bags[1], bags[2], bags[3] = "item:801:464", "item:11122", "item:101:7:11:12:::-7"

local ns = T.Whole(function(e)
    e.IsMounted = function() return mounted end
    e.GetInventoryItemLink = function(_, slot) return worn[slot] end
    e.IsInventoryItemLocked = function(slot) return slot == slotLocked end
    e.ClearCursor = function() cursor = nil end
    e.GetCursorInfo = function() return nil end
    e.CursorHasItem = function() return cursor ~= nil end
    e.SpellCanTargetItem = function() return false end
    e.SpellCanTargetItemID = function() return false end
    e.C_PaperDollInfo = { CursorCanGoInSlot = function() return true end }
    e.C_Container = {
        GetContainerNumSlots = function() return 20 end,
        GetContainerNumFreeSlots = function() return 0, 0 end,
        GetContainerItemInfo = function(bag, slot)
            reads = reads + 1
            local i = index(bag, slot)
            if not bags[i] then return nil end
            return { hyperlink = bags[i], isBound = i ~= 2 and i ~= unboundAt and bags[i] ~= original[14], isLocked = locked[i] }
        end,
        PickupContainerItem = function(bag, slot)
            if type(cursor) == "string" then
                bags[index(bag, slot)], cursor = cursor, nil
            else
                cursor = index(bag, slot)
            end
        end,
    }
    e.PickupInventoryItem = function(slot)
        if not cursor then
            cursor, worn[slot] = worn[slot], nil
            return
        end
        if slot == refused then return end
        swaps = swaps + 1
        if slot == rejected then cursor = nil return end -- the client sent it, the server says no
        worn[slot], bags[cursor] = bags[cursor], worn[slot]
        if moveNext then
            -- Move another candidate before its turn, leaving an unrelated item behind.
            local other = cursor == 98 and 99 or 98
            bags[4], bags[other] = bags[other], bags[4]
            moveNext = false
        end
        cursor = nil
    end
    e.C_Item = { GetItemInfoInstant = function(link)
        lookups = lookups + 1
        local loc = link == riding[8] and "INVTYPE_FEET" or link == riding[10] and "INVTYPE_HAND" or ""
        return nil, nil, nil, loc
    end }
    e.C_Timer = { NewTimer = function(_, fn)
        run = function()
            run = nil
            fn()
        end
        return { Cancel = function() run = nil end }
    end }
end)
ns.Instances.Here = function() return nil end
ns.Units.PlayerBusy = function() return busy end
ns.AfterCombat = function(fn) afterCombat = fn end
local m = ns.modules.Mounts
local part = m.partsByKey.mountGear
part.db, part.enabled = m.defaults, true
part.db.mountGear, part.db.trinketNoUse = true, false
local events = {}
part.On = function(_, event, fn) events[event] = fn end
part:OnEnable()

local function change(on)
    reads, lookups, swaps = 0, 0, 0
    mounted = on
    events.PLAYER_MOUNT_DISPLAY_CHANGED()
    run()
end

change(true)
T.same(worn, riding, "equip all three, skipping unbound and wrong-type items")
eq(swaps, 3, "one swap per slot")
T.ok(reads <= 103, "one bag pass plus a check per swap, got " .. reads)
T.ok(lookups <= 3, "only riding enchants need slot checks, got " .. lookups)
change(true)
eq(reads, 0, "duplicate mount event needs no bag walk")
change(false)
T.same(worn, original, "restore exact suffix and the never-binding trinket")
eq(swaps, 3, "restore each slot once")
T.ok(reads <= 103, "restore in one pass plus checks, got " .. reads)
run()
eq(next(part.db.worn), nil, "all records cleared once the swaps have landed")
change(false)
eq(reads, 0, "unmounted with no pending restore")

busy = "combat"
change(true)
eq(reads, 0, "no work in combat")
busy = nil
locked[98] = true
afterCombat()
eq(worn[8], original[8], "leave locked boots")
eq(swaps, 2, "other unlocked slots still swap")
locked[98] = nil
run()
T.same(worn, riding, "fresh search after unlocking")
refused = 10
change(false)
eq(worn[10], riding[10], "refused restoration leaves the gloves on")
eq(cursor, nil, "refused restoration clears the cursor")
refused = nil
run()
T.same(worn, original, "retry the refused restoration")

moveNext = true
change(true)
eq(swaps, 2, "do not pick up an unrelated item after another swap moved a match")
run()
T.same(worn, riding, "retry finds the moved item")
moveNext = true
change(false)
eq(swaps, 2, "recheck the original gear before restoring it too")
run()
T.same(worn, original, "restore after the item moves")

change(true)
worn[10] = "item:9999"
change(false)
eq(worn[10], "item:9999", "leave a manual gear change alone")
run()
eq(next(part.db.worn), nil, "forget replaced gear")
worn[10] = original[10]

change(true)
rejected = 14
change(false)
eq(worn[14], riding[14], "the server refused the trinket's swap")
rejected = nil
run()
T.same(worn, original, "a swap the server refused is tried again")
run()
eq(next(part.db.worn), nil, "then forgotten")

-- Mounted again while the trinket's restore is still on its way.
change(true)
rejected = 14
change(false)
slotLocked, rejected = 14, nil
change(true)
eq(worn[8], riding[8], "the boots go back on")
local at
for i, link in pairs(bags) do at = link == original[14] and i or at end
worn[14], bags[at], slotLocked = original[14], riding[14], nil -- it lands
run()
eq(worn[14], riding[14], "the trinket goes back on for the new ride")
change(false)
run()
T.same(worn, original, "and the original comes back after it")

-- A spare of the original that isn't bound yet sits ahead of it in the bags.
change(true)
local spare = bags[1]
bags[1] = original[8]
unboundAt = 1
change(false)
run()
eq(bags[1], original[8], "the unbound spare stays in the bags")
eq(worn[8], original[8], "the bound original comes back")
bags[1], unboundAt = spare, nil

part.db.boots, part.db.gloves = false, false
worn[13] = "item:1313"
change(true)
eq(worn[14], riding[14], "choose the configured trinket slot")
part.db.trinketSlot = "13"
change(true)
eq(worn[14], original[14], "restore the old slot first")
eq(worn[13], riding[14], "find the trinket put back in the bag during this update")
part:OnDisable()
eq(worn[13], "item:1313", "restore the second slot on disable")

worn[13] = nil
part.db.trinketSlot, part.db.trinketNoUse = "14", true
ns.Equipment.HasUse = function() return true end
change(true)
eq(worn[13], riding[14], "use an empty trinket slot before replacing a trinket")
change(false)
eq(worn[13], nil, "return a borrowed trinket slot to empty")
eq(worn[14], original[14], "leave the chosen slot untouched when the other was empty")
part.db.gloves, part.db.boots = true, true
for index, link in pairs(bags) do
    if link == riding[14] or link == riding[8] then bags[index] = nil end
end
change(true)
eq(reads, 100, "one walk even when none of the requested items are present")
eq(swaps, 0, "missing gear causes no swaps")
