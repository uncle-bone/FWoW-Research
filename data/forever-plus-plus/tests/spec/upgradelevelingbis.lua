-- Upgrade Arrows on Forever Leveling BiS's weights, together with named profiles: the real
-- Lib/LevelingBiS.lua and Lib/OtherAddons.lua between them, against a stand-in for that addon's API.
local T = ...
local eq, same = T.eq, T.same
local function noop() end
local heard, theirs = {}, nil
local walk
local ns, env = T.Whole(function(e)
    e.UnitClass = function() return "Mage", "MAGE", 8 end
    e.UnitLevel = function() return 20 end
    e.QuestInfoFrame = false
    e.C_Timer = { NewTimer = function() return { Cancel = noop } end, After = noop }
    e.ForeverLevelingBiS_API = {
        version = 5,
        GetWeights = function() return theirs end,
        OnChanged = function(fn) heard[#heard + 1] = fn end,
    }
end, function(path, state, loaded)
    if path:match("/UpgradeArrows%.lua$") then
        if loaded == nil then
            walk = state.ItemButtons.Walk
            state.ItemButtons.Walk = function()
                return { Hook = noop, Stop = noop, Refresh = noop, Preview = noop }
            end
        else
            state.ItemButtons.Walk = walk
        end
    end
end)
local refreshed, shown = 0, 0
ns.RefreshSetting = function() refreshed = refreshed + 1 end
ns.HasEvent = function() return true end
ns.ItemTooltip.ReplaceLine, ns.ItemTooltip.OnInfo = noop, noop
ns.ItemStats.PlayerRates = function() return {} end
ns.Talents.Tabs = noop
ns.Talents.Group = function() return 1 end
ns.Equipment.HeaviestArmor = noop

local compatible = ns.modules.CompatibleAddons
compatible.db = { enabled = true, levelingBiS = false }
ns.PartOn = function(module, key) return module.db[key] and true or false end
ns.OtherAddons.Ready()

local arrows = ns.modules.ItemMarks.partsByKey.upgradeArrows
local internal = arrows.internal
arrows.db = { trees = { MAGE = "1" }, weights = { ["MAGE:1"] = { INT = 0.76 } }, gearProfiles = {},
    upgradeThreshold = 0 }
arrows.On, arrows.Hook = noop, noop
local mine = internal.Profile("MAGE", 1)
local named = internal.NewProfile(mine, "Mana", true)
named.enabled = true
internal.ProfileChanged = function() shown = shown + 1 end
arrows.enabled = true
arrows:OnEnable()

local function current() return internal.CurrentProfile() end
local function notice() return arrows.notice[2].shown() end
eq(current().weights.INT, 0.76, "off: the tree's own weights judge gear")
eq(notice(), false, "off: no notice of theirs")
eq(#heard, 0, "off: not listening to that addon")

-- Turned on before that addon knows the character, then it answers.
compatible.db.levelingBiS = true
shown = 0
ns.OtherAddons.Changed("levelingBiS")
eq(shown > 0, true, "on: the weights page hears of it before any answer")
eq(current().weights.INT, 0.76, "on, no answer: still the tree's own")
eq(#heard, 1, "on: listening")
theirs = { int = 0.27, spldmg = 1, splpwr = 1 }
shown, refreshed = 0, 0
heard[1]()
same(current().weights, { INT = 0.27, SP = 1 }, "answered: theirs judge gear, with a named profile enabled")
eq(notice(), true, "answered: the notice shows")
same({ shown > 0, refreshed > 0 }, { true, true }, "answered: the weights page and Settings draw again")

-- A named profile beside it keeps its own weights, and an edit of either leaves theirs in use.
eq(internal.ActiveProfiles(current())[2].weights.INT, 0.76, "a named profile keeps its own weights")
internal.SetWeight(internal.Profile("MAGE", 1, nil, named), "INT", 2)
internal.SetWeight(internal.Profile("MAGE", 1), "INT", 3)
eq(current().weights.INT, 0.27, "editing our weights leaves theirs in use")

-- An answer first met by another read (a talent change) still tells the page.
theirs = nil
heard[1]()
eq(notice(), false, "no answer again: ours, and no notice")
theirs, shown = { int = 0.3 }, 0
internal.WeightsChanged()
eq(shown, 1, "met by our own read: the page hears of it")

compatible.db.levelingBiS = false
shown = 0
ns.OtherAddons.Changed("levelingBiS")
eq(current().weights.INT, 3, "off again: the tree's own, with the edit made meanwhile")
same({ notice(), shown > 0 }, { false, true }, "off again: the notice goes")
