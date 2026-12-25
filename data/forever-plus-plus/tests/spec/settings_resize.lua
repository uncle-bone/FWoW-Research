-- When what is made again at each width is made again (Settings/Window.lua's S.whenSettled): once a
-- drag settles, never all through it, since the game never frees the frames each time leaves. Only
-- the timing: the window and its grip are frame code, for the client.
local T = ...
local eq = T.eq
local Client = assert(loadfile("tests/lib/client.lua"))()

local client
local ns, _, broken = T.Whole(function(env)
    client = Client.New(env, T.env)
end)
eq(table.concat(broken, "\n  "), "", "resize: every file loads")

-- Something whose size changes, and how often what follows it ran.
local function follow()
    local changed
    local it = { runs = 0 }
    ns.SettingsUI.whenSettled({ HookScript = function(_, _, fn) changed = fn end }, function()
        it.runs = it.runs + 1
    end)
    -- `count` changes of size, `gap` seconds apart.
    function it.Drag(count, gap)
        for _ = 1, count do
            changed()
            client.Wait(gap)
        end
    end
    return it
end

local page, other = follow(), follow()
page.Drag(180, 1 / 60)
eq(page.runs, 0, "resize: nothing runs while a drag goes on")
client.Wait(0.3)
eq(page.runs, 1, "resize: it runs once the drag settles")
client.Wait(5)
eq(page.runs, 1, "resize: and only once")

page.Drag(20, 0.15)
eq(page.runs, 1, "resize: nor during a slow PC's drag, at 7 frames a second")
client.Wait(0.3)
eq(page.runs, 2, "resize: which settles the same way")

other.Drag(1, 0.1)
page.Drag(1, 0.15)
eq(other.runs .. " " .. page.runs, "1 2", "resize: each settles by itself")
client.Wait(0.3)
eq(other.runs .. " " .. page.runs, "1 3", "resize: the later one later")
eq(table.concat(client.errors, "\n  "), "", "resize: with no error")
