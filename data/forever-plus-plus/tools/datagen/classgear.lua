-- Lib/Generated/ClassGear.lua: the armor and weapon types each class can never use, at any level and
-- whatever it trains, so Auto Roll can tell plate for a Mage from plate for a Warrior not yet 40.
--   Armor: ChrClasses.ArmorTypeMask has a bit for each armor subclass the class ever wears (a
--   Warrior's has Plate, learned at 40; the librams, idols, and totems are a class's own).
--   Weapons: a SkillRaceClassInfo row on a weapon's skill line whose ClassMask has the class, for any
--   race and whether it's known from the start or trained (Availability), means the class can use it.
-- Only types with a proficiency are told: not a cloak or ring (Miscellaneous armor), a fishing pole,
-- or a miscellaneous weapon.
local CSV = require("csv")
local Lua = require("luaout")

local M = {
    path = "ForeverPlusPlus/Lib/Generated/ClassGear.lua",
    tables = { "ChrClasses", "SkillLine", "SkillRaceClassInfo" },
}

local Int = CSV.Int

local WEAPON, ARMOR = 2, 4 -- Enum.ItemClass
-- Enum.ItemArmorSubclass, each with its name for the file's comments.
local ARMOR_TYPES = { [1] = "Cloth", [2] = "Leather", [3] = "Mail", [4] = "Plate", [6] = "Shield",
    [7] = "Libram", [8] = "Idol", [9] = "Totem" }
-- SkillLine.ID -> Enum.ItemWeaponSubclass, and the line's name, checked against the table.
local WEAPON_LINES = {
    [44] = { 0, "Axes" }, [172] = { 1, "Two-Handed Axes" }, [45] = { 2, "Bows" }, [46] = { 3, "Guns" },
    [54] = { 4, "Maces" }, [160] = { 5, "Two-Handed Maces" }, [229] = { 6, "Polearms" },
    [43] = { 7, "Swords" }, [55] = { 8, "Two-Handed Swords" }, [136] = { 10, "Staves" },
    [473] = { 13, "Fist Weapons" }, [173] = { 15, "Daggers" }, [176] = { 16, "Thrown" },
    [226] = { 18, "Crossbows" }, [228] = { 19, "Wands" },
}
local CLASSES = { -- ChrClasses.ID of the classes Forever has
    [1] = true, [2] = true, [3] = true, [4] = true, [5] = true, [7] = true, [8] = true, [9] = true,
    [11] = true,
}

-- Whether bit `n` (0 up) is set in a 32-bit mask the CSV gives signed.
local function hasBit(mask, n)
    if mask < 0 then
        mask = mask + 4294967296
    end
    return math.floor(mask / 2 ^ n) % 2 == 1
end

-- For summary.lua: a class line's key (its token) and the line itself, by the item class it's under.
function M.Entry(line, state)
    local class = line:match("^    ([A-Z]+) = {")
    if class then
        state.class = class
    end
    local kind = line:match("^        %[(%d)%] = {")
    if kind and state.class then
        return state.class .. " " .. kind, line
    end
end

function M.Build(t, build, script)
    for _, row in ipairs(CSV.Records(t.SkillLine, "SkillLine", { "ID", "DisplayName_lang" })) do
        local line = WEAPON_LINES[Int(row.ID, "SkillLine.ID")]
        if line and row.DisplayName_lang ~= line[2] then
            error("skill line " .. row.ID .. " is " .. row.DisplayName_lang .. ", not " .. line[2])
        end
    end
    local masks = {} -- skill line -> its rows' class masks
    for _, row in ipairs(CSV.Records(t.SkillRaceClassInfo, "SkillRaceClassInfo", { "SkillID", "ClassMask" })) do
        local skill = Int(row.SkillID, "SkillID")
        if WEAPON_LINES[skill] then
            masks[skill] = masks[skill] or {}
            table.insert(masks[skill], Int(row.ClassMask, "SkillRaceClassInfo.ClassMask"))
        end
    end

    local list = {}
    for _, row in ipairs(CSV.Records(t.ChrClasses, "ChrClasses", { "ID", "Filename", "ArmorTypeMask" })) do
        local id = Int(row.ID, "ChrClasses.ID")
        if CLASSES[id] then
            local armor, weapons = {}, {}
            local worn = Int(row.ArmorTypeMask, "ArmorTypeMask")
            if not hasBit(worn, 1) then
                error(row.Filename .. "'s ArmorTypeMask has no Cloth, so it isn't what this reads it as")
            end
            for subclass, name in pairs(ARMOR_TYPES) do
                if not hasBit(worn, subclass) then
                    armor[#armor + 1] = { subclass, name }
                end
            end
            for skill, line in pairs(WEAPON_LINES) do
                if not masks[skill] then
                    error("no class has skill line " .. skill .. " (" .. line[2] .. ")")
                end
                local can = false
                for _, mask in ipairs(masks[skill]) do
                    can = can or hasBit(mask, id - 1)
                end
                if not can then
                    weapons[#weapons + 1] = line
                end
            end
            list[#list + 1] = { token = row.Filename, [WEAPON] = weapons, [ARMOR] = armor }
        end
    end
    table.sort(list, function(a, b)
        return a.token < b.token
    end)

    local out = {
        "-- The weapon and armor types each class can never use, at any level and whatever it trains, from",
        "-- the game's SkillRaceClassInfo (the weapon skills a class has or can train) and ChrClasses",
        "-- (ArmorTypeMask): class -> Enum.ItemClass (2 weapon, 4 armor) -> its subclass.",
        "--",
        "-- Generated by " .. script .. " from wago.tools' tables for build " .. build .. ".",
        "-- Don't edit it by hand: run the script again after a patch.",
        "local _, ns = ...",
        "",
        "ns.TableData = ns.TableData or {}",
        "ns.TableData.neverUse = {",
    }
    for _, entry in ipairs(list) do
        out[#out + 1] = "    " .. entry.token .. " = {"
        for _, kind in ipairs({ WEAPON, ARMOR }) do
            local types, names = {}, {}
            table.sort(entry[kind], function(a, b)
                return a[1] < b[1]
            end)
            for i, one in ipairs(entry[kind]) do
                types[i], names[i] = ("[%d] = true"):format(one[1]), one[2]
            end
            out[#out + 1] = "        -- " .. Lua.Comment(table.concat(names, ", "))
            out[#out + 1] = ("        [%d] = { %s },"):format(kind, table.concat(types, ", "))
        end
        out[#out + 1] = "    },"
    end
    out[#out + 1] = "}"
    return table.concat(out, "\n") .. "\n"
end

return M
