-- Hand-kept spell IDs more than one file depends on, each written once: `ns.Data.Spell("FISHING")`
-- gives the ID and has Self Test check the client still has it. Each is Classic's first rank
-- unless said; a spell's other ranks share its name, so code that needs them matches by name.
-- A spell only one file uses stays in that file, through ns.GameData.Spell.
local _, ns = ...

ns.Data = ns.Data or {}

ns.Data.spells = {
    -- Gathering. Forever's Mining arrives as 2576 (Journeyman), which shares the name.
    MINING = { 2575, "Mining" },
    HERB_GATHERING = { 2366, "Herb Gathering" },
    OPENING = { 3365, "Opening" },
    PICK_LOCK = { 1804, "Pick Lock" },
    FISHING = { 7620, "Fishing" },
    -- Enchanting's SkillLineAbility, build 70888.
    DISENCHANT = { 13262, "Disenchant" },
    -- Minimap tracking.
    FIND_HERBS = { 2383, "Find Herbs" },
    FIND_MINERALS = { 2580, "Find Minerals" },
    -- The Dwarf racial. Classic's ID, unverified on Forever.
    FIND_TREASURE = { 2481, "Find Treasure" },
}

-- The auras on you while you eat or drink (Lib/Consumables.lua), by spell ID, a spell for each name:
-- the many foods and drinks named Food, Drink, Nutritious Food, or Nutritious Drink have their own IDs.
-- The rest have an aura named after the item. From the auras the client's items give that end when you
-- stand up (ItemXItemEffect, ItemEffect, SpellEffect, SpellInterrupts, SpellName; wago.tools, build
-- 1.60.1.71619, read 2026-12-23).
ns.Data.eating = {
    [433] = "Food", [430] = "Drink", [1248377] = "Nutritious Food", [1249906] = "Nutritious Drink",
    [833] = "Green Tea", [18124] = "Blessed Sunfruit", [18140] = "Blessed Sunfruit Juice", [21149] = "Egg Nog",
    [23698] = "Alterac Spring Water", [25990] = "Graccu's Mince Meat Fruitcake", [26030] = "Windblossom Berries",
    [26263] = "Dim Sum", [29038] = "Fizzy Energy Drink", [29055] = "Refreshing Red Apple",
    [1269354] = "Ketharas' Hyjal Stew", [1312719] = "Restorative Bread",
}

---A shared spell's ID, registered for Self Test. Call it as a file loads, after Lib/GameData.lua.
---@param key string a key of `ns.Data.spells`
---@return number
function ns.Data.Spell(key)
    local spell = ns.Data.spells[key]
    return ns.GameData.Spell(spell[1], spell[2])
end
