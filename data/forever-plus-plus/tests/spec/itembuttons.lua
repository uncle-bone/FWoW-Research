-- Lib/ItemButtons.lua: a bag window drawn at most once a frame (OncePerFrame, what HookBags hooks
-- UpdateItems through), since Blizzard's bags call UpdateItems once per bag as they open, and the
-- bank's buttons marked right by the end of the frame they're laid out in (HookBank).
local T = ...
local eq = T.eq

-- GetTime is the frame's time, the same for every call in one frame. ItemButtons keeps it at load.
local frameTime = 100
GetTime = function() return frameTime end

local c = T.Core()
local core, wait = c.ns, c.wait
T.load("Lib/OtherAddons", core)
T.load("Lib/ItemButtons", core)
local ItemButtons = core.ItemButtons

local marks = core.NewModule("Marks", "Marks items.", { enabled = true })
c.Login()

-- The next frame: the clock and the frame's time move on together.
local function nextFrame()
    frameTime = frameTime + 0.016
    wait(0)
end

local drawn = {}
local function update(frame)
    drawn[#drawn + 1] = frame
end
local draw = ItemButtons.OncePerFrame(marks, update)
local combined, single = {}, {}

-- The combined bags opening: UpdateItems once per bag, all in one frame.
for _ = 1, 5 do
    draw(combined)
end
eq(#drawn, 1, "once a frame: the first call draws at once")
nextFrame()
eq(#drawn, 2, "once a frame: the calls after it draw once more on the next frame")
nextFrame()
eq(#drawn, 2, "once a frame: and only once")

-- One call in a frame draws at once and nothing follows.
drawn = {}
nextFrame()
draw(combined)
eq(#drawn, 1, "once a frame: a lone call draws at once")
nextFrame()
eq(#drawn, 1, "once a frame: with nothing on the next frame")

-- Each window on its own: a second window in the same frame draws at once too.
drawn = {}
nextFrame()
draw(combined)
draw(single)
eq(#drawn, 2, "once a frame: each window's first call draws")
eq(drawn[2], single, "once a frame: the second window")
draw(single)
draw(combined)
nextFrame()
eq(#drawn, 4, "once a frame: each window's later calls draw once each on the next frame")

-- A call on the next frame, before the queued draw runs, draws at once and takes its place.
drawn = {}
nextFrame()
draw(combined)
draw(combined)
frameTime = frameTime + 0.016 -- the next frame, its timers not run yet
draw(combined)
eq(#drawn, 2, "once a frame: a new frame's call draws at once")
wait(0)
eq(#drawn, 2, "once a frame: and the queued draw has nothing left to do")

-- Off, the queued draw is dropped.
drawn = {}
nextFrame()
draw(combined)
draw(combined)
core.SetEnabled("Marks", false)
nextFrame()
eq(#drawn, 1, "once a frame: a queued draw is dropped while the module is off")

-- Multiple marks on the same bag addon share a single view of its pooled buttons per redraw.
local watches, scans, reads = {}, 0, 0
-- What the profiler is timing now, by the key it charges, and what it timed the last walk under.
local timing, walkedUnder = nil, nil
core.Profiler.SHARED = "shared"
core.Profiler.Wrap = function(key, fn)
    return function(...)
        local outer = timing
        timing = key
        fn(...)
        timing = outer
    end
end
local slot = 1
core.BagAddons = {
    Watch = function(part, fn) watches[fn] = part end,
    EachButton = function(visit)
        scans, walkedUnder = scans + 1, timing
        visit({ icon = "bag" }, 0, slot, false)
        visit({ icon = "bank" }, 6, 1, true)
    end,
}
C_Container = { GetContainerItemLink = function(bag, index)
    reads = reads + 1
    if bag == 0 then return "item:" .. index end
end }
local function makeMark()
    local part = { enabled = true, db = { bags = true, bank = true }, Hook = function() end }
    local walk = ItemButtons.Walk(part, function(icon, link)
        part[icon] = tostring(link)
    end, { places = { "bags", "bank" } })
    walk:Hook()
    return part, walk
end
local a, walk = makeMark()
local b = makeMark()
local function notify()
    for fn, part in pairs(watches) do
        if part.enabled then fn() end
    end
end
notify()
notify()
nextFrame()
eq(scans, 1, "bag addon: one enumeration for two marks and repeated view notifications")
eq(walkedUnder, "shared", "bag addon: the profiler times the walk two marks share")
eq(reads, 2, "bag addon: one link lookup per visible button, including an empty slot")
eq(a.bag, "item:1", "bag addon: first mark sees the item")
eq(b.bag, "item:1", "bag addon: second mark sees the item")
eq(b.bank, "nil", "bag addon: empty slot clears")
slot = 2
notify()
b.enabled = false
nextFrame()
eq(a.bag, "item:2", "bag addon: read a pooled button again after relayout")
eq(b.bag, "item:1", "bag addon: drop queued work on disable")
a.db.bank = false
walk:Refresh()
eq(a.bank, "false", "bag addon: an unchecked bank clears independently of bags")
slot = 3
notify()
nextFrame()
eq(a.bag, "item:3", "bag addon: the only remaining mark still follows the next layout")
b.enabled = true
notify()
nextFrame()
eq(a.bank, "false", "bag addon: shared redraw still honors the disabled bank")
eq(b.bank, "nil", "bag addon: another mark can still read that bank slot")
local before = scans
notify()
a.enabled, b.enabled = false, false
nextFrame()
eq(scans, before, "bag addon: skip the whole view if all queued marks are disabled")

-- The guild bank: marked by the Bank checkbox, or the Bags one for a mark without a bank.
do
    local loaded
    core.AddOns = { WhenLoaded = function(_, fn) loaded = fn end, Cancel = function() loaded = nil end }
    local function button(id)
        return { icon = "slot" .. id, GetID = function() return id end }
    end
    local shown = true
    GuildBankFrame = { mode = "bank", IsShown = function() return shown end,
        Columns = { { Buttons = { button(1), button(2) } }, { Buttons = { button(15) } } } }
    GetCurrentGuildBankTab = function() return 3 end
    GetGuildBankItemLink = function(tab, id) return id ~= 2 and "item:" .. tab .. id or nil end
    local function guildMark(places, db)
        local part = { enabled = true, db = db, seen = {} }
        function part:Hook(_, method, fn) self.hooked, self.draw = method, fn end
        local guildWalk = ItemButtons.Walk(part, function(icon, link)
            part.seen[icon] = tostring(link)
        end, { places = places })
        guildWalk:Hook()
        return part, guildWalk
    end
    local part, guildWalk = guildMark({ "guildbank", "bank" }, { bank = true })
    eq(next(part.seen), nil, "guild bank: nothing until its addon loads")
    loaded()
    eq(part.hooked, "Update", "guild bank: follows Blizzard's redraw")
    eq(part.seen.slot1, "item:31", "guild bank: the shown tab's slot")
    eq(part.seen.slot2, "nil", "guild bank: an empty slot clears")
    eq(part.seen.slot15, "item:315", "guild bank: every column")
    part.db.bank = false
    part.draw()
    eq(part.seen.slot1, "false", "guild bank: off with the Bank checkbox")
    part.seen, GuildBankFrame.mode = {}, "log"
    part.draw()
    eq(next(part.seen), nil, "guild bank: a log marks nothing")
    GuildBankFrame.mode = "bank"
    guildWalk:Stop()
    eq(loaded, nil, "guild bank: stops waiting")
    local known = guildMark({ "guildbank", "bags" }, { bags = true })
    loaded()
    eq(known.seen.slot1, "item:31", "guild bank: by Bags for a mark without a bank")
end

-- The bank, opening: laid out five times in one frame. Its buttons come from a pool, so each layout
-- hands them to other slots (Blizzard_SharedXMLBase/Pools.lua: a stack, the last in the first out).
do
    core.SetEnabled("Marks", true)
    marks.db = { bank = true }
    local hooks, shown, marked, buttons = {}, {}, 0, {}
    function marks:Hook(_, _, fn) hooks[fn] = true end
    for index = 1, 8 do
        buttons[index] = { icon = {}, GetBankTabID = function() return 6 end,
            GetContainerSlotID = function(self) return self.slot end }
    end
    BankPanel = { EnumerateValidItems = function()
        local index = 0
        return function()
            index = index + 1
            return buttons[index]
        end
    end }
    C_Container = { GetContainerItemLink = function(_, index) return "item:" .. index end }
    local function layOut()
        table.insert(buttons, 1, table.remove(buttons))
        for index, button in ipairs(buttons) do
            button.slot = index
        end
        for draw in pairs(hooks) do
            if marks.enabled then
                draw(BankPanel)
            end
        end
    end
    local function wrong()
        local count = 0
        for _, button in ipairs(buttons) do
            count = count + (shown[button.icon] == "item:" .. button.slot and 0 or 1)
        end
        return count
    end
    local bankWalk = ItemButtons.Walk(marks, function(icon, link)
        marked, shown[icon] = marked + 1, link
    end, { places = { "bank" } })
    bankWalk:Hook()
    bankWalk:Hook()
    local count = 0
    for _ in pairs(hooks) do
        count = count + 1
    end
    eq(count, 1, "bank: turned on twice, still the one hook")

    nextFrame()
    layOut()
    eq(marked, 8, "bank: one layout marks at once")
    eq(c.update(), 0, "bank: and leaves nothing to run")
    marked = 0
    nextFrame()
    for _ = 1, 5 do
        layOut()
    end
    c.update()
    eq(marked, 16, "bank: five layouts in a frame mark twice")
    eq(wrong(), 0, "bank: with every mark on its item by the end of that frame")
    nextFrame()
    eq(c.update(), 0, "bank: and nothing left for the next")

    layOut()
    layOut()
    core.SetEnabled("Marks", false)
    marked = 0
    c.update()
    eq(marked, 0, "bank: off drops the queued run")
    core.SetEnabled("Marks", true)
    layOut()
    c.update()
    eq(wrong(), 0, "bank: on again in that frame, every mark is on its item")
end
