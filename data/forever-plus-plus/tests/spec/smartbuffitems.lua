-- What Smart Buff uses once nobody needs a buff (Items.lua), and when the Reminder Button's
-- options hide it or cut its text (Face.lua).
local T = ...
local eq = T.eq
local level, inn, mounted, cooldown = 20, false, false, 0
local inside, dead = false, false
local mine, list = {}, {} -- your auras by spell ID, and as EachAura gives them
local ns = T.Whole(function(env)
    env.UnitLevel = function() return level end
    env.UnitClass = function() return "Mage", "MAGE" end
    env.GetMaxPlayerLevel = function() return 60 end
    env.IsXPUserDisabled = function() return false end
    env.GetTime = function() return 100 end
    env.IsResting = function() return inn end
    env.IsMounted = function() return mounted end
    env.IsInInstance = function() return inside, inside and "party" or "none" end
    env.UnitIsDeadOrGhost = function() return dead end
    env.UnitOnTaxi = function() return false end
    env.UnitInVehicle = function() return false end
    env.C_Spell = { GetSpellName = function(id)
        return id == 1248377 and "Nutritious Food" or "Spell " .. id
    end }
    env.C_UnitAuras = { GetPlayerAuraBySpellID = function(id) return mine[id] end }
    env.C_Container = { GetItemCooldown = function() return cooldown > 0 and 90 or 0, cooldown, 1 end }
end)
local internal, Consumables = ns.modules.SmartBuff.internal, ns.Consumables
local canRead = true
ns.AurasReadable = function() return canRead end
ns.EachAura = function(_, _, fn)
    for _, one in ipairs(list) do
        fn(one)
    end
    return true
end
eq(Consumables.Eating(), false, "not eating")
list = { { name = "Nutritious Food", spellId = 1248380 } }
eq(Consumables.Eating(), true, "eating Well Fed food, whatever its spell ID")
list = { { name = "Spell 23698", spellId = 23698 } }
eq(Consumables.Eating(), true, "drinking what has an aura named after itself")
canRead = false
eq(Consumables.Eating(), nil, "eating can't be told while auras are withheld")
canRead = true

local BAG, RESTED, RESTING = 211527, 429959, 429960
Consumables.ElixirKinds = function() return {} end
Consumables.ElixirsInBags = function() return {} end
Consumables.BestElixir = function() return { id = 11, spell = 12 } end
Consumables.StonesInBags = function() return {} end
Consumables.WellFed = function() return false end
Consumables.WellFedInBags = function() return {} end
Consumables.BestWellFed = function() return { id = 21 } end
ns.Equipment.WeaponSubclass = function() end
ns.Bags.Each = function(fn) return fn(0, 1, { itemID = BAG }) end
local db = { smartBuffElixirs = true, smartBuffFood = true, smartBuffBag = true }
local function used(skip)
    local choice, wait = internal.ItemChoice(db, skip)
    return choice and choice.buff, wait
end
eq((used()), nil, "nothing while eating")
list = {}
eq((used()), "bag", "the sleeping bag comes first")
eq((used({ bag = true })), "elixir", "hidden, the elixir is next")
eq((used({ bag = true, elixir = true, stone = true })), "food", "then food")
mine[RESTING] = {}
eq((used()), nil, "nothing while resting in the bag")
mine[RESTED] = { applications = 1 }
eq((used()), "elixir", "the rest once rested")
db.smartBuffBagStacks = true
eq((used()), nil, "still resting until 3 stacks")
mine[RESTING] = nil
eq((used()), "bag", "out of the bag too early, it's back")
mine[RESTED].applications = 3
eq((used()), "elixir", "fully rested")
mine, cooldown = {}, 60
local buff, wait = used()
eq(buff, "elixir", "the bag cooling down holds up nothing")
eq(wait, 50, "and is looked at again once it's ready")
level, cooldown = 60, 0
eq((used()), "elixir", "no bag at the highest level")

-- Campfire Buffs: only the reminder's, out in the world, while the buff is missing.
local CAMP, SITTING, CRAFTING = 1229741, 1229739, 1289723
local function camp(skip)
    local choice = internal.CampChoice(db, skip)
    return choice and choice.buff
end
eq(camp(), nil, "no campfire while the option is off")
eq(internal.ItemSample({}), nil, "and no sample of it")
db.smartBuffCampfire = true
eq(camp(), "campfire", "the campfire's buff is missing")
local shownCamp = internal.CampChoice(db)
eq(shownCamp.id, CAMP, "shown as Camp Benefits")
eq(shownCamp.cast or shownCamp.item, nil, "with nothing for a click to cast or use")
eq(internal.ItemSample({ smartBuffCampfire = true }).buff, "campfire", "the preview has a sample")
eq((used()), "elixir", "the macro never holds it")
eq(camp({ campfire = true }), nil, "hidden by a right click")
inside = true
eq(camp(), nil, "never in an instance")
inside = nil
eq(camp(), nil, "nor where the client doesn't say")
inside, dead = false, true
eq(camp(), nil, "nor while dead")
dead = false
mine[SITTING] = {}
eq(camp(), nil, "sitting at the fire already")
mine = { [CRAFTING] = {} }
eq(camp(), nil, "crafting at the fire already")
mine = { [CAMP] = {} }
eq(camp(), nil, "you have it")
mine, canRead = {}, false
eq(camp(), nil, "auras withheld say nothing")
canRead = true
eq(level, 60, "at the highest level")
eq(camp(), "campfire", "still shown there by default")
db.smartBuffCampfireLeveling = true
eq(camp(), nil, "not with Only While Leveling")
level = 59
eq(camp(), "campfire", "but below it")
internal.SeeLevel(60)
eq(camp(), nil, "gone as you reach it, before UnitLevel says so")
internal.SeeLevel(nil)
level, db.smartBuffCampfireLeveling = 60, nil

-- The options that hide the button.
local Face = internal.Face
local item, spell = { item = 11 }, { cast = "Arcane Intellect" }
local hide = {}
Face.SeeMoving(true)
inn, mounted = true, true
eq(Face.Held(hide, item), false, "nothing hides it by default")
hide.smartBuffHideMoving = true
eq(Face.Held(hide, item), true, "moving with an item on it")
eq(Face.Held(hide, spell), false, "a buff still shows while moving")
eq(Face.Held(hide, shownCamp), true, "moving with a campfire's buff on it")
Face.SeeMoving(false)
eq(Face.Held(hide, item), false, "standing still")
hide.smartBuffHideResting = true
eq(Face.Held(hide, spell), true, "in a rest area")
inn = false
eq(Face.Held(hide, spell), false, "outside")
hide.smartBuffHideMounted = true
eq(Face.Held(hide, spell), true, "mounted")

-- Text Width.
local set
local text = { SetWidth = function(_, w) set = w end, SetText = function() end,
    GetStringWidth = function() return 150 end }
eq(Face.SetText(text, "Name", 100), 100, "cut off")
eq(set, 100, "at the width chosen")
eq(Face.SetText(text, "Name", 200), 150, "narrower text keeps its own width")
eq(set, 0, "uncut")
