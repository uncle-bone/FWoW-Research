-- Smart Buff after the buffs: Elixirs and Stones' elixirs and weapon stones, Food Buff's
-- food, and Sleeping Bag's bag, which the macro uses out of combat once nobody needs a buff from
-- you (SmartBuff.lua writes them as its `[nocombat] item:ID` clause). The bag first, for its
-- experience (a tester asked, 2026-12), then elixirs and stones, then food: an elixir is a moment's
-- drink, a stone a few seconds' cast, and food 10 seconds sitting. While you rest in the bag for a
-- bonus you still want, or eat or drink anything, nothing else is offered, as it would end that.
--
-- Elixirs and Stones: the best elixir in your bags (Lib/Consumables.lua: the highest item level
-- your level can drink) that raises nothing an elixir on you raises now, since the game replaces an
-- elixir with another of the same stat, and none that only the other role wants (ROLES); then the
-- best sharpening stone or weightstone that goes on a weapon of yours without a temporary buff,
-- main hand first. The macro's second line, `/use [nocombat] 16` (or 17), puts the stone on that
-- weapon. Whether Forever's elixirs stack as Classic's do (one of each stat) is Unverified.
--
-- Food Buff: the best food in your bags that makes you Well Fed (Lib/Consumables.lua: the highest
-- item level your level can eat), while you aren't. Forever's cooked food and drink make you Well
-- Fed once you've eaten for 10 seconds, and while leveling a second buff goes with it, Well Fed XP
-- Boost (spell 1243969, more experience from kills). The client's tables don't say what gives that
-- one (the server does, beside Well Fed), so missing the boost counts as missing Well Fed. With Only
-- While Leveling, only below the level cap.
--
-- Sleeping Bag: using a Cozy Sleeping Bag (Data/Items.lua) casts Unroll Bag; resting inside for a
-- minute gives Well-Rested, more experience, stacking to 3 (a minute each, from a tracking aura,
-- 429960, that's on you while you rest in it). It's used below the level cap while a bag is in
-- your bags, you have no Well-Rested, you aren't resting in a bag already, and the bag's cooldown is
-- over; with Until Fully Rested, also while Well-Rested has fewer than 3 stacks. Whether Forever
-- players can get the bag is Unverified: with none in the bags, it's never used.
--
-- Campfire Buffs: only a reminder, on the Reminder Button and never in the macro, since no press gives
-- the buff: sitting near a campfire for a minute does, from what others and you placed around it.
-- Every bonus a camp gives comes with the one aura Camp Benefits, for an hour (docs/forever-api.md).
-- It shows while you don't have that, aren't sitting at a fire for it already, and are out in the
-- world: never in an instance of any kind, or where the client won't say.
-- With its Only While Leveling, only below the level cap.
--
-- Auras that can't be read (secret, in combat mostly) count as there, so nothing is used for them.
local _, ns = ...

local pcall, next, huge, min, ipairs, GetTime = pcall, next, math.huge, math.min, ipairs, GetTime
local C_UnitAuras, C_Container, UnitLevel = C_UnitAuras, C_Container, UnitLevel
local UnitClass, GetInventoryItemLink = UnitClass, GetInventoryItemLink
local UnitIsDeadOrGhost = UnitIsDeadOrGhost
local IsXPUserDisabled, GetMaxPlayerLevel = IsXPUserDisabled, GetMaxPlayerLevel

local Consumables = ns.Consumables
local internal = ns.modules.SmartBuff.internal

-- The Well Fed aura Forever's foods give, for its name in the player's language on the button.
local WELL_FED = ns.GameData.Spell(1248406, "Well Fed")
local BAGS = ns.GameData.New("sleepingBags", ns.Data.sleepingBags, { kind = "item", label = "Sleeping bags" })
local RESTED = ns.GameData.Spell(429959, "Well-Rested")
local RESTING = ns.GameData.Spell(429960, "Well-Rested Tracking Aura") -- on you while you rest in the bag
local MOST = 3 -- Well-Rested's stacks: Unroll Bag's text, "stacking up to 3 times"
local CAMP = ns.GameData.Spell(1229741, "Camp Benefits")
-- On you for the minute you sit at a campfire; the second is the one whose text allows crafting too.
local CAMPING = {
    ns.GameData.Spell(1229739, "Welcoming Campfire"),
    ns.GameData.Spell(1289723, "Welcoming Campfire"),
}
local MIN_COOLDOWN = 2 -- seconds; shorter is the global cooldown, not the bag's own

local levelSeen = 0 -- PLAYER_LEVEL_UP's level, which UnitLevel can lag behind

---Notes the level PLAYER_LEVEL_UP gave, or forgets it with nil (the part turning off).
---@param level? number
function internal.SeeLevel(level)
    levelSeen = ns.IsNumber(level) and level or 0
end

local function playerLevel()
    local now = UnitLevel("player")
    now = ns.IsNumber(now) and now or 0
    return now > levelSeen and now or levelSeen
end

-- Whether you're still leveling: below the level cap, with experience gains on. A level that can't
-- be read counts as leveling.
local function leveling()
    if IsXPUserDisabled and IsXPUserDisabled() then
        return false
    end
    local cap = GetMaxPlayerLevel and GetMaxPlayerLevel()
    return not (ns.IsNumber(cap) and playerLevel() >= cap)
end

-- An aura of yours by spell ID: the aura, false for none, or nil when it can't be read.
local function aura(spellID)
    local get = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
    if not (get and ns.AurasReadable()) then
        return nil
    end
    local ok, found = pcall(get, spellID)
    if not (ok and ns.IsReadable(found)) then
        return nil
    end
    return found or false
end

-- Whether you'd gain from resting in the bag: true, or false when you're rested enough or it can't
-- be told.
local function wantsRest(db)
    local rested = aura(RESTED)
    if rested == false then
        return true
    end
    if not (rested and db.smartBuffBagStacks) then
        return false
    end
    local stacks = rested.applications
    return ns.IsNumber(stacks) and stacks < MOST
end

-- The seconds until an item's cooldown is over, or nil when it isn't cooling down.
local function cooldownLeft(itemID)
    if not (C_Container and C_Container.GetItemCooldown) then
        return nil
    end
    local start, duration, enable = C_Container.GetItemCooldown(itemID)
    if not (ns.IsNumber(start) and ns.IsNumber(duration) and ns.IsReadable(enable))
        or enable == 0 or enable == false or start <= 0 or duration <= MIN_COOLDOWN then
        return nil
    end
    local left = start + duration - GetTime()
    return left > 0 and left or nil
end

-- The sleeping bag in your bags, its item ID, or nil.
local function bagInBags()
    return ns.Bags.Each(function(_, _, info)
        local id = info and info.itemID
        if ns.IsNumber(id) and BAGS:Get(id) then
            return id
        end
    end)
end

-- Elixirs and Stones: whom an elixir is for, by class. Warriors and Rogues use no mana, and Mages,
-- Priests, and Warlocks fight with spells; anyone else (a hybrid, a Hunter) takes either kind.
local ROLES = { WARRIOR = "physical", ROGUE = "physical", MAGE = "mana", PRIEST = "mana", WARLOCK = "mana" }
local WEAPON_SLOTS = { 16, 17 } -- main hand, off hand

-- The best elixir in your bags to drink now (Lib/Consumables.lua's rule), as a choice, or nil.
-- Nothing while your auras can't all be read: a buff that's already on is never wasted.
local function elixirChoice(level)
    local active = Consumables.ElixirKinds()
    if not active then
        return nil
    end
    local _, class = UnitClass("player")
    local best = Consumables.BestElixir(Consumables.ElixirsInBags(), level, active,
        ns.IsText(class) and ROLES[class] or nil)
    return best and { item = best.id, unit = "player", id = best.spell, buff = "elixir" } or nil
end

-- The best stone in your bags for a weapon without a temporary buff, main hand first, as a choice
-- with the `slot` it goes on, or nil. A weapon with a Use: effect is passed over, as the macro's
-- `/use` of its slot would use that instead when the stone isn't cast. The second result is when
-- to look again, in seconds: the soonest weapon buff running out.
local function stoneChoice(level)
    local items, wait = nil, huge
    for _, slot in ipairs(WEAPON_SLOTS) do
        local subclass = ns.Equipment.WeaponSubclass(slot)
        local left = subclass and ns.Equipment.WeaponBuffLeft(slot)
        if left then
            wait = left > 0 and min(wait, left / 1000) or wait
        elseif subclass and ns.Equipment.HasUse(GetInventoryItemLink("player", slot)) == false then
            items = items or Consumables.StonesInBags()
            local best = Consumables.BestStone(items, level, subclass)
            if best then
                return { item = best.id, unit = "player", id = best.id, buff = "stone", slot = slot }, wait
            end
        end
    end
    return nil, wait
end

-- Sleeping Bag's bag, as ItemChoice gives it, or nil, the seconds to look again, and whether you're
-- resting in one now for a bonus you still want, so nothing else may end it.
local function bagChoice(db, skip)
    if not db.smartBuffBag or (skip and skip.bag) or not leveling() or not wantsRest(db) then
        return nil, huge, false
    end
    local resting = aura(RESTING)
    local bag = resting == false and bagInBags()
    if not bag then
        return nil, huge, resting and true or false
    end
    local wait = cooldownLeft(bag)
    if wait then
        return nil, wait, false
    end
    return { item = bag, unit = "player", id = RESTED, buff = "bag" }, huge, false
end

-- Food Buff's food, as ItemChoice gives it, or nil.
local function foodChoice(db, skip)
    if db.smartBuffFood and not (skip and skip.food)
        and not (db.smartBuffFoodLeveling and not leveling())
        and Consumables.WellFed() == false then -- only when sure: unknown (secret) gives nothing
        local best = Consumables.BestWellFed(Consumables.WellFedInBags(), playerLevel())
        return best and { item = best.id, unit = "player", id = WELL_FED, buff = "food" } or nil
    end
    return nil
end

---What you use once nobody needs a buff, as { item, unit, id, buff, slot }: `id` the aura it gives,
---for the button's line, `buff` "elixir", "stone", "food", or "bag", what a right click on the
---Reminder Button hides, and for a stone the weapon `slot` it goes on. The bag first, then
---elixirs and stones, then food, and nothing while you rest or eat. The second result is when to look again, in seconds: a weapon's buff
---running out, or the bag's cooldown ending. Out of combat only, where your auras can be read.
---@param db table Smart Buff's settings
---@param skip? table a set of "elixir", "stone", "food", and "bag", the Reminder Button's hidden ones
---@return table? choice
---@return number wait
function internal.ItemChoice(db, skip)
    if Consumables.Eating() then
        return nil, huge -- the aura ending looks again
    end
    local bag, soonest, resting = bagChoice(db, skip)
    if bag or resting then
        return bag, soonest
    end
    if db.smartBuffElixirs then
        local level = playerLevel()
        local elixir = not (skip and skip.elixir) and elixirChoice(level)
        if elixir then
            return elixir, soonest
        end
        if not (skip and skip.stone) then
            local stone, wait = stoneChoice(level)
            if stone then
                return stone, soonest
            end
            soonest = min(soonest, wait)
        end
    end
    return foodChoice(db, skip), soonest
end

---What the Reminder Button shows for Campfire Buffs once there's nothing to cast or use, as { unit, id,
---buff }: with no `cast` and no `item`, so a click on it does nothing. Nil while you have the buff or
---are getting it, can't sit at a fire, are in an instance, or, with Only While Leveling, are at the cap.
---@param db table Smart Buff's settings
---@param skip? table the Reminder Button's hidden ones, "campfire" among them
---@return table? choice
function internal.CampChoice(db, skip)
    if not db.smartBuffCampfire or (skip and skip.campfire) or not ns.Instances.InWorld()
        or (db.smartBuffCampfireLeveling and not leveling())
        or ns.IsTrueOrSecret(UnitIsDeadOrGhost("player")) or aura(CAMP) ~= false then
        return nil
    end
    for _, id in ipairs(CAMPING) do
        if aura(id) ~= false then
            return nil
        end
    end
    return { unit = "player", id = CAMP, buff = "campfire" }
end

---A sample for the Settings preview while there's nothing of yours to show: the sleeping bag,
---elixir, or food in your bags, else any that the game knows, as ItemChoice gives them, or Campfire
---Buffs' as CampChoice does. Nil with all four off.
---@param db table Smart Buff's settings
---@return table? choice
function internal.ItemSample(db)
    if db.smartBuffBag then
        return { item = bagInBags() or next(ns.Data.sleepingBags), unit = "player", id = RESTED, buff = "bag" }
    end
    if db.smartBuffElixirs then
        local best = Consumables.BestElixir(Consumables.ElixirsInBags(), playerLevel(), {})
        local id = best and best.id or next(ns.TableData and ns.TableData.elixirs or {})
        if id then
            local _, _, spell = Consumables.ElixirInfo(id)
            return { item = id, unit = "player", id = spell, buff = "elixir" }
        end
    end
    if db.smartBuffFood then
        local best = Consumables.BestWellFed(Consumables.WellFedInBags(), playerLevel())
        local id = best and best.id or next(ns.TableData and ns.TableData.wellFedFoods or {})
        if id then
            return { item = id, unit = "player", id = WELL_FED, buff = "food" }
        end
    end
    return db.smartBuffCampfire and { unit = "player", id = CAMP, buff = "campfire" } or nil
end
