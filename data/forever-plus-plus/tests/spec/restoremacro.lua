-- Health and Mana Macros: what each macro's combat lines hold, Potion After the Stone's
-- sequence too. No game macros touched.
local T = ...
local eq = T.eq

local cooling = {} -- itemID -> seconds left
local ns, _, broken = T.Whole(function(e)
    e.GetTime = function() return 100 end
    e.UnitLevel = function() return 60 end
    e.UnitPowerMax = function() return 1000 end
    e.UnitClass = function() return "Warlock", "WARLOCK" end
    e.C_Container.GetItemCooldown = function(id)
        local left = cooling[id]
        return left and 90 or 0, left and left + 10 or 0, 1
    end
end, function(path, whole, loaded)
    -- Refreshes at once instead of a moment later.
    if path:find("Modules/Character/Macros", 1, true) then
        if loaded == nil then
            whole.realCoalesce, whole.Frames.Coalesce = whole.Frames.Coalesce, function(fn) return fn end
        else
            whole.Frames.Coalesce = whole.realCoalesce
        end
    end
end)
assert(#broken == 0, table.concat(broken))

local part = ns.modules.Macros
local macros = part.macros

local STONE, POTION, FOOD = { id = 1, kind = "stone" }, { id = 2, kind = "potion" }, { id = 3, kind = "food" }
local plan, text = {}, {}
ns.Consumables.InBags = function() return {} end
ns.Consumables.Plan = function() return plan[1], plan[2], plan[3] end
ns.Macros.Ready = function() return true end
macros.Want = function() end
macros.Mark = function() end
macros.Write = function(name, body)
    text[name] = body
    return true
end
part.enabled = true
part.db = { restoreHealth = true, restoreStones = true, restoreSequence = false }

local function body(first, second, rest)
    plan, text = { first, second, rest }, {}
    part:OnReady()
    local _, written = next(text)
    return written
end

eq(body(STONE, POTION, FOOD), "#showtooltip\n/use [combat] item:1; item:3\n/use [combat] item:2",
    "macro: the stone, then the potion")
part.db.restoreSequence = true
eq(body(STONE, POTION, FOOD),
    "#showtooltip\n/castsequence [combat] reset=combat item:1, item:2\n/use [nocombat] item:3",
    "macro: a sequence with Potion After the Stone")
cooling[1] = 60
eq(body(STONE, POTION, FOOD), "#showtooltip\n/use [combat] item:2; item:3",
    "macro: the potion alone while the stone cools")
eq(body(STONE, nil, FOOD), "#showtooltip\n/use [combat] item:1; item:3",
    "macro: a cooling stone stays with no potion to use instead")
eq(body(STONE), "#showtooltip\n/use [combat] item:1", "macro: and with nothing to eat either")
part.db.restoreSequence = false
eq(body(STONE, POTION, FOOD), "#showtooltip\n/use [combat] item:1; item:3\n/use [combat] item:2",
    "macro: a cooling stone changes nothing without the sequence")
