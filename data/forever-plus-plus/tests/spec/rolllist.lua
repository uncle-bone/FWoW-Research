-- Loot Rolls' Roll List: what a drop in the loot history says, and where rolls and their boxes go.
-- The part's own file is loaded onto a stand-in module.
local T = ...
local ns, eq = T.ns, T.eq

local list = {}
ns.modules = { Loot = { internal = { rollList = list } } }
T.load("Modules/Items/Loot/RollList", ns)

-- View ---------------------------------------------------------------------------------------------

local function drop(states, fields)
    local out = { rollInfos = {}, allPassed = false }
    for i, state in ipairs(states) do
        out.rollInfos[i] = { playerName = "P" .. i, playerClass = "MAGE", state = state }
    end
    for key, value in pairs(fields or {}) do
        out[key] = value
    end
    return out
end
local function counts(view)
    return view.need .. " " .. view.greed .. " " .. view.pass .. " " .. view.waiting
end

local view = list.View(drop({ 0, 1, 2, 3, 4, 4, 5 }))
eq(counts(view), "2 2 1 2", "view: off spec Need is Need, Transmog is with Greed, and who's still choosing")
eq(view.rollers[3].choice, "transmog", "view: a roller keeps their own choice")
eq(view.rollers[5].choice, "waiting", "view: still choosing")
eq(view.over, false, "view: not over while nobody won")

view = list.View(drop({ 3, 5 }, { winner = { playerName = "P1", state = 3, roll = 72 } }))
eq(view.over, true, "view: over once won")
eq(view.won, "greed", "view: what it was won with")
view = list.View(drop({ 5, 5 }, { allPassed = true }))
eq(view.over and view.allPassed, true, "view: over once everyone passed")
eq(view.winner, nil, "view: with no winner")
eq(list.View({ allPassed = false }), nil, "view: nothing without rollers")

local function names(rollers)
    local out = {}
    for i, roller in ipairs(rollers) do
        out[i] = roller.info.playerName
    end
    return table.concat(out, " ")
end
local ranked = drop({ 5, 4, 3, 0, 0, 2 })
ranked.rollInfos[4].roll, ranked.rollInfos[5].roll = 12, 80
eq(names(list.View(ranked).rollers), "P5 P4 P6 P3 P2 P1", "view: Need by roll, then Transmog, Greed, choosing, passed")
ranked.rollInfos[3].isWinner = true
eq(names(list.View(ranked).rollers), "P3 P5 P4 P6 P2 P1", "view: the winner first, whatever they picked")

local raid = {}
for i = 1, 40 do
    raid[i] = i % 4 == 0 and 5 or 3
end
view = list.View(drop(raid))
eq(counts(view), "0 30 10 0", "view: a raid of 40")
eq(names(list.Shown(view.rollers, 5)), "P1 P2 P3 P5 P6", "shown: the first five of 40")
view.rollers[40].info.isSelf = true
eq(names(list.Shown(view.rollers, 5)), "P1 P2 P3 P5 P40", "shown: the player takes the last row when they come later")
eq(#list.Shown(view.rollers, 40), 40, "shown: everyone once asked for")
eq(#list.Shown(view.rollers, 0), 0, "shown: nobody in a one line box")
eq(#list.View(drop({ 9 })).rollers, 0, "view: a choice this client added is left out")

-- Heights ------------------------------------------------------------------------------------------

local function heights(...)
    return table.concat(list.Heights(...), " ")
end
eq(heights(67, 30, false), "67 30", "heights: the box under its roll")
eq(heights(67, 30, true), "30 67", "heights: the box over its roll")
eq(heights(nil, 30, false), "16 30", "heights: under where the roll was, the item's name over the box")
eq(heights(nil, 30, true), "46 0", "heights: over where the roll was, the item's name still over the box")
eq(heights(67, 0, true), "0 67", "heights: a roll with no box")

-- Stack --------------------------------------------------------------------------------------------

local function stack(...)
    local out = {}
    for i, place in ipairs(list.Stack(...)) do
        out[i] = place[1] .. "," .. place[2]
    end
    return table.concat(out, " ")
end
local BARE, LISTED = { 67, 0 }, { 67, 30 }
eq(stack({ BARE, BARE, BARE }, "up", 4, 277), "0,0 0,71 0,142", "stack: up, as rolls with no boxes always were")
eq(stack({ BARE, BARE }, "down", 4, 277), "0,0 0,-71", "stack: down, the same")
eq(stack({ LISTED, LISTED }, "up", 4, 277), "0,0 0,101", "stack: up leaves room for the next one's box")
eq(stack({ LISTED, { 16, 30 } }, "down", 4, 277), "0,0 0,-50", "stack: down passes the box, then the item's name")
eq(stack({ LISTED, LISTED }, "left", 4, 277), "0,0 -281,0", "stack: left stays level")
eq(stack({ LISTED, BARE }, "right", 4, 277), "0,0 281,0", "stack: right stays level")
local OVER, OVER_ALONE = { 30, 67 }, { 46, 0 }
eq(stack({ OVER, OVER }, "up", 4, 277), "0,0 0,101", "stack: up with boxes over, each roll clears the box before it")
eq(stack({ OVER, OVER_ALONE }, "up", 4, 277), "0,0 0,34", "stack: up, a box alone sits right over the one before")
eq(stack({ OVER, OVER }, "down", 4, 277), "0,0 0,-101", "stack: down with boxes over leaves room for the next one's")
eq(stack({}, "up", 4, 277), "", "stack: nothing up")
