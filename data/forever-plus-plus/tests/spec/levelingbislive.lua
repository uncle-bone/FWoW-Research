-- Forever Leveling BiS's weights from its checkbox to Upgrade Arrows, in the whole addon turned on
-- in the quiet client (tests/lib/client.lua): on a profile of each preset and of none, beside
-- another item mark that has no bank place (Already Known) and a named weight profile. A tester's
-- arrows stayed on our weights with the checkbox on (2026-12-23): Already Known errored on hearing
-- of the change, so Upgrade Arrows never did.
local T = ...
local eq, same = T.eq, T.same
local Client = assert(loadfile("tests/lib/client.lua"))()

local function run(preset)
    local client
    local ns = T.Whole(function(env)
        client = Client.New(env, T.env)
        env.UnitClass = function() return "Mage", "MAGE", 8 end
        env.ForeverLevelingBiS_API = {
            version = 5,
            GetWeights = function() return { int = 0.27, spldmg = 1, splpwr = 1 } end,
            OnChanged = function() end,
        }
    end)
    ns.ItemStats.PlayerRates = function() return {} end
    ns.Start()
    client.Wait(60)
    local function base()
        if preset then
            ns.UsePreset(preset)
        else
            ns.ApplyPreset()
        end
        client.Wait(1)
    end
    local function set(name, key, value)
        ns.SetOption(name, key, value)
        client.Wait(1)
        client.Wait(1)
    end
    base()
    local arrows = ns.modules.ItemMarks.partsByKey.upgradeArrows
    local internal = arrows.internal
    local function theirs()
        local current = internal.CurrentProfile()
        return current ~= nil and current.levelingBiS == true
    end
    local function on()
        ns.SetEnabled("ItemMarks", true)
        ns.SetEnabled("CompatibleAddons", true)
        set("ItemMarks", "alreadyKnown", true)
        set("ItemMarks", "upgradeArrows", true)
    end
    local at = (preset or "no preset") .. ": "
    on()
    internal.NewProfile(internal.CurrentProfile(), "Mana", true).enabled = true
    client.errors = {}
    eq(theirs(), false, at .. "our weights while the checkbox is off")

    set("CompatibleAddons", "levelingBiS", true)
    eq(theirs(), true, at .. "theirs once it's on")
    same(internal.CurrentProfile().weights, { INT = 0.27, SP = 1 }, at .. "and as that addon gives them")
    set("CompatibleAddons", "levelingBiS", false)
    eq(theirs(), false, at .. "ours once it's off")

    set("CompatibleAddons", "levelingBiS", true)
    base()
    client.Wait(1)
    eq(ns.OtherAddons.On("levelingBiS"), false, at .. "a reset turns the checkbox off")
    eq(theirs(), false, at .. "and arrows it leaves on go back to ours")
    eq(table.concat(client.errors, "\n  "), "", at .. "no error on the way")
end

run(nil)
run("off")
run("developer")
