-- Upgrade Arrows' Hit Cap in the whole addon, turned on through the settings a player uses and
-- read through the public API: a caster's and a melee class's, on our weights and on Forever
-- Leveling BiS's. That addon prices gear's one hit once, so a caster's scores had no cap on it.
local T = ...
local eq, format = T.eq, string.format
local Client = assert(loadfile("tests/lib/client.lua"))()

-- Legs with nothing but hit, in rating: 10 is 1%.
local HIT = { [1] = 20, [2] = 40 }
local WORN, NEW = "item:1", "item:2"

-- `kind` is the hit the class goes by; the other one is far past any cap, to show it isn't read.
local function run(class, id, kind, before, room)
    local client
    local modifier = before
    local ns, env = T.Whole(function(e)
        client = Client.New(e, T.env)
        e.UnitClass = function() return class, class, id end
        e.UnitLevel = function() return 60 end
        e.CR_HIT_MELEE, e.CR_HIT_RANGED, e.CR_HIT_SPELL = 6, 7, 8
        e.GetCombatRatingBonus = function() return 2 end -- the worn legs'
        e.GetHitModifier = function() return kind == "melee" and modifier or 90 end
        e.GetSpellHitModifier = function() return kind == "spell" and modifier or 90 end
        e.GetInventoryItemLink = function(_, slot) return slot == 7 and WORN or nil end
        e.C_Item = {
            GetItemInfoInstant = function(link)
                local item = tonumber(tostring(link):match("%d+"))
                return item, "Armor", "Cloth", "INVTYPE_LEGS", 1, 4, 1
            end,
            GetItemInfo = function(link) return "Legs", link, 3, 60, 1 end,
            GetItemStats = function(link)
                return { ITEM_MOD_HIT_RATING_SHORT = HIT[tonumber(link:match("%d+"))] }
            end,
        }
        e.ForeverLevelingBiS_API = {
            version = 5,
            GetWeights = function() return { hitPct = 10, spldmg = 1, splpwr = 1 } end,
            OnChanged = function() end,
        }
    end)
    ns.ItemStats.PlayerRates = function() return {} end
    ns.Start()
    client.Wait(60)
    local function set(name, key, value)
        ns.SetOption(name, key, value)
        client.Wait(1)
        client.Wait(1)
    end
    ns.UsePreset("off")
    client.Wait(1)
    ns.SetEnabled("ItemMarks", true)
    ns.SetEnabled("CompatibleAddons", true)
    set("ItemMarks", "upgradeArrows", true)
    client.errors = {}
    local api = env.ForeverPlusPlusAPI.v1
    local function scores(new, worn, what)
        local info = api.GetItemUpgradeInfo(NEW) or {}
        eq(info.score and format("%.2f", info.score), format("%.2f", new), class .. ", " .. what .. ": the new legs")
        eq(info.equippedScore and format("%.2f", info.equippedScore), format("%.2f", worn),
            class .. ", " .. what .. ": the worn ones")
    end

    local ours = api.GetUpgradeProfile().weights[kind == "spell" and "SPELLHIT" or "HIT"]
    eq((ours or 0) > 0, true, class .. ": our weights price its hit")
    set("ItemMarks", "upgradeHitCap", true)
    scores(room * ours, 2 * ours, "our weights, capped")

    set("CompatibleAddons", "levelingBiS", true)
    eq(api.GetUpgradeProfile().weights.HIT, 10, class .. ": theirs in use")
    eq(api.GetUpgradeProfile().weights.SPELLHIT, nil, class .. ": which price hit once")
    scores(room * 10, 20, "their weights, capped")
    set("ItemMarks", "upgradeHitCap", false)
    scores(40, 20, "their weights, Hit Cap off")
    modifier = 30
    set("ItemMarks", "upgradeHitCap", true)
    scores(0, 0, "their weights, long past the cap")
    modifier = 0
    set("ItemMarks", "upgradeHitCap", false)
    set("ItemMarks", "upgradeHitCap", true)
    scores(40, 20, "their weights, far under the cap")
    eq(table.concat(client.errors, "\n  "), "", class .. ": no error on the way")
end

run("MAGE", 8, "spell", 14, 3) -- 17% cap: 14 without the legs, so 3 of the new ones' 4 count
run("WARRIOR", 1, "melee", 5, 3) -- 8% cap: 5 without them
