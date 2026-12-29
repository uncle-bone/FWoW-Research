-- Loot Log's Scroll Back: what the log remembers, and where the wheel leads in it. The part's own
-- file is loaded onto a stand-in module.
local T = ...
local ns, eq = T.ns, T.eq

ns.modules = { Loot = { internal = {} } }
T.load("Modules/Items/Loot/LogHistory", ns)
local history = ns.modules.Loot.internal.logHistory

local entries = {}
local function fill(count)
    history:Clear()
    for i = 1, count do
        entries[i] = { id = i }
        history:Add(entries[i])
    end
end
local function view(offset, lines)
    local first, last = history:View(offset, lines)
    return first .. "-" .. last
end

fill(0)
eq(view(0, 8), "1-0", "view: nothing in an empty log")
eq(history:Step(nil, true, 8, 0), nil, "step: nothing to look back at")
fill(5)
eq(view(0, 8), "1-5", "view: fewer than the log's lines")
eq(history:Step(nil, true, 8, 5), nil, "step: every line is up")
eq(history:Step(nil, true, 8, 2), 0, "step: faded lines come back first")
eq(history:Step(0, true, 8, 5), 0, "step: no further than the oldest")
eq(history:Step(0, false, 8, 5), nil, "step: newer from there is the live log")
fill(20)
eq(view(0, 8), "13-20", "view: the newest")
eq(view(3, 8), "10-17", "view: scrolled")
eq(view(50, 8), "1-8", "view: never past the oldest")
eq(history:Step(nil, true, 8, 8), 1, "step: a full log goes straight to an older line")
eq(history:Step(nil, false, 8, 0), nil, "step: newer does nothing when not scrolled")
eq(history:Step(11, true, 8, 8), 12, "step: older")
eq(history:Step(12, true, 8, 8), 12, "step: stops at the oldest")
eq(history:Step(3, false, 8, 8), 2, "step: newer")
eq(history:Step(1, false, 8, 8), nil, "step: back at the newest")
eq(history:Step(30, false, 8, 8), 11, "step: from past the oldest, after Lines Shown grew")

-- New loot while scrolled leaves the lines in view where they are.
eq(history:Add({ id = 21 }, 3), 4, "add: a new line is under the view")
eq(view(4, 8), "10-17", "add: the view holds")
eq(history:Add({ id = 22 }, 0), 0, "add: at the newest the view follows")
eq(history:Add(entries[20], 4), 4, "add: one newer than the view, added to, moves nothing in it")
eq(history[#history], entries[20], "add: it's the newest now")
eq(#history, 22, "add: and is in once")
eq(history:Add(entries[15], 5), 6, "add: one in view leaves it")

fill(130)
eq(#history, 100, "limit: the oldest are forgotten")
eq(history[1].id, 31, "limit: from the old end")
history:Clear()
eq(#history, 0, "clear")

-- Clear the Log: what counts as leaving.
local function moved(when, ...)
    history.inside, history.grouped = nil, nil
    local out = {}
    for _, at in ipairs({ ... }) do
        out[#out + 1] = history:Moved(at[1], at[2], when) and "clear" or "-"
    end
    return table.concat(out, " ")
end
local OUT, IN, HIDDEN = { false, true }, { true, true }, { nil, true }
eq(moved("leave", OUT, IN, OUT), "- - clear", "clear: leaving an instance")
eq(moved("enter", OUT, IN, OUT, IN), "- clear - clear", "clear: entering one")
eq(moved("enter", IN), "-", "clear: not for being in one as it starts")
eq(moved("leave", IN, HIDDEN, IN), "- - -", "clear: a ghost running back hasn't left")
eq(moved("enter", IN, HIDDEN, IN), "- - -", "clear: nor come in again")
eq(moved("leave", IN, HIDDEN, OUT), "- - clear", "clear: alive again outside, it has")
eq(moved("group", IN, OUT, { false, false }), "- - clear", "clear: leaving the group alone")
eq(moved("either", IN, OUT, { false, false }), "- clear clear", "clear: either")
eq(moved("off", IN, OUT, { false, false }), "- - -", "clear: never")
eq(moved("group", { false, false }, OUT, { false, nil }, OUT), "- - - -", "clear: a group the game won't tell of hasn't ended")
