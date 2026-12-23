-- Store: what no module has is set aside and comes back with its module, and the copy kept from
-- before an update's steps.
local T = ...
local ns, eq, same, game = T.ns, T.eq, T.same, T.game

local Store, GameData = ns.Store, ns.GameData
local DAY = 24 * 60 * 60

local DEFAULTS = { enabled = false, size = 1, prices = {}, spots = {}, mine = {} }

-- One login: `known` modules, each with its defaults.
local function login(db, char, known)
    Store.Restore(db, char)
    Store.Upgrade(db, char)
    Store.Prune(db, char, known)
    GameData.Prune(db)
    local views = {}
    for name, defaults in pairs(known) do
        views[name] = Store.Load(db, char, name, defaults, { mine = true }, nil, { spots = true })
    end
    return views
end

-- What a login finds after a /reload: the same tables written out and read in again.
local function reload(value)
    if type(value) ~= "table" then
        return value
    end
    local out = {}
    for key, each in pairs(value) do
        out[reload(key)] = reload(each)
    end
    return out
end

local function saved()
    return {
        version = Store.VERSION,
        settings = { Bags = { enabled = true, size = 4 }, Other = { size = 2 } },
        data = { Bags = { prices = { a = 1 }, spots = { b = 2 } } },
        unclaimed = { Bags = { mine = { G = { c = 3 } } } },
        gameData = { gone = { values = { x = 1 }, build = "7" } },
        profiles = { raid = { name = "Raid", settings = { Bags = { size = 9 } }, data = { Bags = { spots = { d = 4 } } } } },
    }, { version = Store.VERSION, data = { Bags = { mine = { e = 5 } } } }
end

-- A module that isn't there for a few logins, then is.
do
    game.clock = 100 * DAY
    local db, char = saved()
    login(db, char, { Other = DEFAULTS })
    eq(db.settings.Bags, nil, "held: a module that isn't there is out of the settings")
    eq(db.data.Bags, nil, "held: and the data")
    eq(db.profiles.raid.settings.Bags, nil, "held: in every profile")
    eq(char.data.Bags, nil, "held: and the character's")
    eq(db.gameData.gone, nil, "held: a game data set nothing makes too")
    eq(db.settings.Other.size, 2, "held: one that's there keeps its own")
    eq(db.held.settings.Bags.size.value, 4, "held: set aside, not lost")
    for _ = 1, 3 do
        game.clock = game.clock + 10 * DAY
        db, char = reload(db), reload(char)
        login(db, char, { Other = DEFAULTS })
    end
    eq(db.held.settings.Bags.size.at, 100 * DAY, "held: with the time it first was")

    db, char = reload(db), reload(char)
    local view = login(db, char, { Other = DEFAULTS, Bags = DEFAULTS }).Bags
    eq(view.enabled and view.size, 4, "held: the module is back, and so are its settings")
    eq(view.prices.a, 1, "held: its data")
    eq(view.spots.b, 2, "held: Default's profile data")
    eq(view.mine.e, 5, "held: and the character's")
    eq(db.unclaimed.Bags.mine.G.c, 3, "held: what waits for another character")
    Store.profile = "raid"
    eq(view.size .. "," .. view.spots.d, "9,4", "held: another profile has its own back")
    Store.profile = nil
    eq(db.held.settings, nil, "held: nothing of it is left aside")
    eq(db.profiles.raid.held, nil, "held: in the profile either")
end

-- Kept for a while, not for good.
do
    game.clock = 100 * DAY
    local db, char = saved()
    login(db, char, {})
    game.clock = 161 * DAY
    login(db, char, {})
    eq(db.held, nil, "held: forgotten after its time")
    eq(char.held, nil, "held: the character's too")
    eq(login(db, char, { Bags = DEFAULTS }).Bags.size, 1, "held: then the module starts at its defaults")

    -- A clock set back doesn't keep it longer than from now.
    game.clock = 500 * DAY
    db, char = saved()
    login(db, char, {})
    game.clock = 100 * DAY
    db = reload(db)
    login(db, reload(char), {})
    eq(db.held.settings.Bags.size.at, 100 * DAY, "held: a time ahead of the clock counts from now")
end

-- Never over something newer.
do
    game.clock = 100 * DAY
    local db, char = saved()
    login(db, char, {})
    db.settings.Bags = { size = 7 }
    db.data.Bags = { prices = { new = 1 }, spots = {} }
    local view = login(db, char, { Bags = DEFAULTS }).Bags
    eq(view.size, 7, "held: a newer setting stays")
    eq(view.enabled, true, "held: one with nothing newer comes back")
    same(view.prices, { new = 1 }, "held: newer data stays")
    eq(view.spots.b, 2, "held: an empty table isn't newer data")
end

-- One key of a module that's still there: a part whose file didn't load.
do
    game.clock = 100 * DAY
    local db, char = saved()
    local less = { enabled = false, prices = {} }
    login(db, char, { Bags = less })
    eq(db.settings.Bags.size, nil, "held: a key the defaults don't have is out")
    eq(db.data.Bags.spots, nil, "held: a data key too")
    local view = login(db, char, { Bags = DEFAULTS }).Bags
    eq(view.size .. "," .. view.spots.b .. "," .. view.mine.e, "4,2,5", "held: and back when it has it again")
    eq(db.profiles.raid.data.Bags.spots.d, 4, "held: in another profile")

    -- A key that changed kind is dropped, as what it held can't be read any more.
    login(db, char, { Bags = { enabled = false, size = {}, prices = 1 } })
    eq(db.settings.Bags.size, nil, "held: a setting that became data is dropped")
    eq(db.held and db.held.settings and db.held.settings.Bags and db.held.settings.Bags.size, nil,
        "held: not set aside")
end

-- Junk in the saved file.
do
    local db, char = { version = Store.VERSION, held = 5, settings = { Bags = "junk" } }, { held = { data = 1 } }
    login(db, char, {})
    eq(db.held, nil, "held: junk is let go")
    db.held = { settings = { Bags = { size = 5, enabled = { value = true } }, Other = 1 } }
    eq(login(db, char, { Bags = DEFAULTS }).Bags.size, 1, "held: an entry that isn't one is let go")
end

-- What was set aside is there for a step that has a use for it.
do
    local version = Store.VERSION
    game.clock = 100 * DAY
    local db, char = saved()
    login(db, char, {})
    Store.VERSION = version + 1
    Store.Move(version + 1, function(root, account)
        Store.MoveModule(root, "Bags", "Sacks", { "size" }, account)
    end)
    login(db, char, { Sacks = DEFAULTS })
    eq(db.settings.Sacks.size, 4, "held: a later release's move finds it")
end

-- The copy from before an update ------------------------------------------------------------------

local function older()
    local db, char = saved()
    db.version, char.version = Store.VERSION - 1, Store.VERSION - 1
    return db, char
end

-- A new step above every other, in place of the last one.
local step
local top = Store.VERSION + 1
Store.VERSION = top
Store.Move(top, function(root, db)
    if step then
        step(root, db)
    end
end)
local reported = 0
ns.Call = function(fn, ...)
    local ok, result = pcall(fn, ...)
    if not ok then
        reported = reported + 1
        return nil
    end
    return result
end

do
    game.clock = 100 * DAY
    local fresh = {}
    Store.Upgrade(fresh, {})
    eq(fresh.beforeUpgrade, nil, "backup: a fresh install has nothing to copy")

    local db, char = saved()
    db.version, char.version = top, top
    Store.Upgrade(db, char)
    eq(db.beforeUpgrade, nil, "backup: none with no step to run")

    db, char = older()
    db.preset = "developer"
    step = function(root)
        root.settings.Bags.size = 100
        if root.data.Bags.prices then
            root.data.Bags.prices.a = 50 -- in place
        end
        root.data.Bags.spots = nil -- let go
    end
    db.data.Bags.big = { 1, 2, 3 }
    Store.Upgrade(db, char)
    local copy = db.beforeUpgrade
    eq(copy.version .. "," .. copy.at .. "," .. copy.preset, (top - 1) .. "," .. 100 * DAY .. ",developer",
        "backup: which version, when, and the preset")
    same(copy.settings.Bags, { enabled = true, size = 4 }, "backup: the settings as they were")
    eq(copy.profiles.raid.name .. copy.profiles.raid.settings.Bags.size, "Raid9", "backup: every profile's")
    same(copy.data.Bags, { prices = { a = 1 }, spots = { b = 2 } }, "backup: the data a step changed or let go")
    eq(copy.data.Bags.big, nil, "backup: not what it left alone")
    eq(copy.unclaimed, nil, "backup: nor unclaimed data left alone")
    eq(copy.failed, nil, "backup: nothing went wrong")
    eq(db.settings.Bags.size, 100, "backup: the step ran")

    -- Data that only moved is left out too.
    db, char = older()
    step = function(root)
        root.data.Sacks, root.data.Bags = root.data.Bags, nil
    end
    Store.Upgrade(db, char)
    eq(db.beforeUpgrade.data, nil, "backup: data that only moved is still there to find")
end

-- An error in one profile leaves the others, and its copy isn't replaced.
do
    local db, char = older()
    step = function(root)
        if root.name == "Raid" then
            error("broken")
        end
        root.settings.Bags.size = 100
    end
    db.profiles.alt = { name = "Alt", settings = { Bags = { size = 3 } }, data = {} }
    reported = 0
    Store.Upgrade(db, char)
    eq(reported, 1, "backup: the error is reported once")
    eq(db.settings.Bags.size .. "," .. db.profiles.alt.settings.Bags.size, "100,100",
        "backup: a step that fails in one profile runs in the others")
    eq(db.beforeUpgrade.failed, true, "backup: the copy says a step failed")
    db.version = top - 1
    step = nil
    game.clock = game.clock + DAY
    Store.Upgrade(db, char)
    eq(db.beforeUpgrade.settings.Bags.size, 4, "backup: the next upgrade doesn't take its place")
    game.clock = game.clock + 100 * DAY
    Store.Upgrade(db, char)
    eq(db.beforeUpgrade, nil, "backup: forgotten after its time")
end

-- A character's own data, and what it takes of the account's.
do
    Store.CharacterStep(top, function(char, db)
        Store.Claim(char, db, "Bags", "mine", function(entries)
            local mine = entries.G
            entries.G = nil
            return mine
        end)
    end)
    local db, char = saved()
    db.version, char.version = top, top - 1
    Store.Upgrade(db, char)
    eq(char.data.Bags.mine.c, 3, "backup: the character took its own")
    eq(char.beforeUpgrade.data.Bags.mine.e, 5, "backup: what the character had is copied")
    eq(char.beforeUpgrade.unclaimed.Bags.mine.G.c, 3, "backup: and what it took from")
    eq(db.beforeUpgrade, nil, "backup: the account had nothing to run")
end
