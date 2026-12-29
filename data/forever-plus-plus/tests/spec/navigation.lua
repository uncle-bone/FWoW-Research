-- Navigation changed in 1.60.2. A protected API may still be present, so count calls even
-- when a caller catches errors. Drive the real toggles and quest item selection offline.
local T = ...
local eq = T.eq

local function client(interface)
    local state = { nav = 0, writes = 0, queries = 0, points = 0, directions = 0 }
    local function blocked()
        state.nav = state.nav + 1
        error("protected navigation")
    end
    local ns, env = T.Whole(function(e, stub)
        e.GetBuildInfo = function() return interface == 16001 and "1.60.1" or "1.60.2", "", "", interface end
        e.C_Navigation = { GetFrame = blocked, GetDistance = blocked, GetTargetState = blocked,
            HasValidScreenPosition = blocked, WasClampedToScreen = blocked }
        e.SuperTrackedFrame = { Icon = { SetAlpha = function() state.writes = state.writes + 1 end } }
        local pin = { uiMapID = 1, position = { x = 0.2, y = 0.3 } }
        e.C_Map = { HasUserWaypoint = function() return true end, GetUserWaypoint = function() return pin end }
        e.GetPlayerFacing = function() return 0 end
        e.UnitIsGhost = function() return false end
        e.GetTime = function() return state.now or 0 end
        local function up() return false end
        e.IsShiftKeyDown, e.IsControlKeyDown, e.IsAltKeyDown = up, up, up
        e.IsInInstance = function()
            if state.kind == "unknown" then return nil end
            return state.kind ~= nil, state.kind or "none"
        end
        e.C_QuestLog = {
            GetNumQuestLogEntries = function() return state.count or 1 end,
            GetInfo = function(i)
                local header = state.log and type(state.log[i]) == "string" and state.log[i]
                return header and { isHeader = true, title = header } or { questID = i }
            end,
            IsComplete = function() return false end,
            GetDistanceSqToQuest = function()
                state.queries = state.queries + 1
                if state.reject then error("position restricted") end
                return 100, true
            end,
        }
        e.GetInstanceInfo = function() return state.dungeon, state.kind, 1, "Normal", 5, 0, false, state.mapID end
        e.GetQuestLogSpecialItemInfo = function(i) return "item:" .. i end
        e.C_Item = setmetatable({ GetItemInfoInstant = function(link) return tonumber(link:match("%d+")) end },
            { __index = stub })
        e.C_Timer = { NewTimer = function(_, fn)
            state.run = fn
            return { Cancel = function() end }
        end }
        e.CreateFrame = function()
            return setmetatable({ SetAttribute = function(_, name, value)
                if name == "item" then state.item = value end
                if name == "type2" then state.type2 = value end
            end, SetScript = function(_, name, fn)
                if name == "PostClick" then state.click = fn end
            end }, { __index = stub })
        end
    end, function(path, addon, loaded)
        if not loaded and path == "Modules/Map/Waypoints.lua" then
            addon.WorldMap.FromPlayer = function(point)
                if point and point.uiMapID == 1 then state.directions = state.directions + 1 end
                return 50, 1
            end
        end
    end)
    ns.EditMode.IsActive = function() return false end
    ns.Quests.Selected = function() return nil end
    ns.Quests.IsInstance = function() return false end
    ns.AfterCombat = function() end
    ns.RefreshSetting = function() end
    ns.QuestieDB.OnReady = function() end
    ns.QuestieDB.IsReady = function() return false end
    ns.WorldMap.PlayerZonePosition = function() return 1, 0.5, 0.5 end
    ns.WorldMap.Size = function() return 1000, 1000 end
    ns.WorldMap.QuestPoint = function(id, source)
        if source == "game" then state.points = state.points + 1 end
        return { uiMapID = 1 }
    end
    ns.WorldMap.FromPlayer = function() return state.yards or 50 end
    ns.EditMode.RegisterModule = function() end
    ns.EditMode.Place = function() end
    ns.Frames.HasAtlas = function() return false end
    ns.Fonts.Apply = function() end
    return ns, state, env
end

local ns, state = client(16002)
local way = ns.modules.Waypoints
way.enabled, way.db = true, way.defaults
local show = ns.GameToggles.Get("waypoints")
local style = ns.GameToggles.Get("waypointStyle")
local arrow = show.Icon()
for _, saved in ipairs({ "world", "both" }) do
    way.db.style = saved
    eq(style:Usable(), false, "no style cycling on 1.60.2")
    eq(style.IsOn(), false, "effective style is arrow")
    eq(show.Icon(), arrow, "tracker icon follows the fallback")
    local ok, err = pcall(way.OnOptionChanged, way, "style")
    eq(ok, true, err or "load saved " .. saved)
    eq(way.db.style, saved, "retain the saved preference")
end
for _, option in ipairs(way.options) do
    if option.key == "style" or option.key == "hideGame" or option.key == "markerScale" then
        eq(not option.shown or option.shown(way.db), false, "hide unsupported option " .. option.key)
    end
end
eq(state.directions, 2, "both saved styles follow the pin with the screen arrow")
show:Click()
eq(way.db.hidden.on, true, "hide the addon's arrow")
eq(state.writes, 0, "leave Blizzard's marker alone")
eq(state.nav, 0, "never query the protected navigation API")
show:Click()
eq(state.directions, 3, "showing the arrow resumes navigation")
eq(state.writes, 0, "no marker restore on the restricted client")
local unknown = client(nil)
eq(unknown.WorldMap.RESTRICTED_NAVIGATION, true, "unreadable client version disables markers")
local old, _, env = client(16001)
local oldWay = old.modules.Waypoints
oldWay.enabled, oldWay.db = true, oldWay.defaults
oldWay.db.style = "both"
eq(old.GameToggles.Get("waypointStyle"):Usable(), true, "legacy markers remain available")
env.C_Navigation.GetFrame = nil
eq(old.GameToggles.Get("waypointStyle"):Usable(), false, "missing legacy API")

local function selectItem(interface, kind, near, count, reject, yards)
    local addon, s = client(interface)
    s.kind, s.reject, s.count, s.yards = kind, reject, count, yards
    local part = addon.modules.QuestItemButton
    part.enabled, part.db = true, part.defaults
    part.db.near, part.db.bags = near, false
    part.On = function() end
    -- Let the initial apply finish without building a secure button. A chosen item
    -- then queues a new apply, which we can observe without simulating combat.
    addon.AfterCombat = function(fn) s.pending = fn end
    part:OnEnable()
    s.pending()
    s.pending = nil
    eq(pcall(s.run), true, "choose in " .. (kind or "the world"))
    return s
end
for _, kind in ipairs({ "party", "raid" }) do
    local s = selectItem(16002, kind, true, 1, true)
    eq(s.queries, 0, kind .. " skips quest distance")
    eq(s.points, 1, kind .. " uses the map fallback")
    eq(s.pending ~= nil, true, kind .. " queues the nearby item for the button")
end
eq(selectItem(16002, "party", true, 1, true, 600).pending, nil, "a distant map point fails the range limit")
local several = selectItem(16002, "party", false, 2, true)
eq(several.queries, 0, "nearest selection also skips restricted calls without a distance limit")
eq(several.points, 2, "compare both candidates by their map points")
eq(selectItem(16002, "unknown", true).queries, 0, "unreadable instance skips quest distance")
eq(selectItem(16002, "pvp", true).queries, 1, "keep battleground distance")
eq(selectItem(16002, nil, true).queries, 1, "keep open-world distance")
eq(selectItem(16001, "party", true).queries, 1, "keep legacy dungeon distance")
eq(selectItem(16002, nil, true, 1, true).points, 1, "unexpected refusal falls back to map")

-- In a dungeon nothing gives a distance to a quest, and the first in the quest log used to win: in
-- Stratholme, the item for a Blackrock Depths quest, filed above Stratholme's own. `log` is the
-- quest log's entries: a zone header, or true for a quest, whose item is its place in the log.
local function pick(log, options)
    options = options or {}
    local addon, s = client(16002)
    s.kind, s.dungeon, s.mapID = options.kind or "party", "Stratholme", 329
    s.log, s.count = log, #log
    addon.WorldMap.PlayerZonePosition = function() return nil end
    addon.WorldMap.QuestPoint = function() return options.yards and { uiMapID = 1 } or nil end
    addon.WorldMap.FromPlayer = function() return options.yards end
    addon.Quests.Selected = function() return options.selected end
    addon.AfterCombat = function(fn) fn() end
    local part = addon.modules.QuestItemButton
    part.enabled, part.db = true, part.defaults
    part.db.near, part.db.bags = options.near ~= false, false
    part.On = function() end
    part:OnEnable()
    s.run()
    return s.item
end
local both = { "Blackrock Depths", true, "Stratholme", true }
eq(pick(both), "item:4", "this dungeon's quest, not the first in the log")
eq(pick(both, { near = false }), "item:4", "this dungeon's quest first with Only Near Its Quest off too")
eq(pick({ "Blackrock Depths", true }), nil, "another dungeon's quest is left out")
eq(pick({ "Blackrock Depths", true }, { near = false }), "item:2", "and kept with Only Near Its Quest off")
eq(pick(both, { selected = 2 }), "item:4", "another dungeon's quest is left out when it's selected too")
eq(pick({ "Stratholme", true, true }, { selected = 3 }), "item:3", "the selected quest first in its dungeon")
eq(pick({ "Booty Bay", true, "Stratholme", true }), "item:4", "a quest filed under a zone outside comes after")
eq(pick({ "Booty Bay", true }), "item:2", "and stays, as it may send you into this dungeon")
eq(pick({ "Stratholme", true }, { yards = 5000 }), "item:2", "no limit in yards in the quest's own dungeon")
eq(pick(both, { kind = "pvp" }), "item:2", "a battleground is neither")

-- Right Click to Dismiss: a plain right click uses the item while it's off. While it's on it has no
-- secure action, and leaves the item out until its time is up or the option turns off.
local function dismissing(minutes)
    local addon, s = client(16002)
    s.now, s.count = 100, 1
    addon.AfterCombat = function(fn) if s.combat then s.after = fn else fn() end end
    local part = addon.modules.QuestItemButton
    part.enabled, part.db = true, part.defaults
    part.db.near, part.db.bags, part.db.dismissFor = false, false, minutes
    part.On = function() end
    part:OnEnable()
    s.run()
    return part, s
end
local quest, d = dismissing(5)
eq(d.type2, "item", "a right click uses the item with the option off")
d.click(nil, "RightButton", false)
eq(d.item, "item:1", "and hides nothing")
d.combat, quest.db.dismiss = true, true
quest:OnOptionChanged("dismiss")
d.click(nil, "RightButton", false)
d.run()
d.combat = false
d.after()
eq(d.item, "item:1", "nor while combat keeps the old click")
eq(d.type2, nil, "with it on, a right click has no secure action")
d.click(nil, "RightButton", true)
eq(d.item, "item:1", "the press does nothing")
d.click(nil, "RightButton", false)
eq(d.item, nil, "the release leaves the item out")
d.now = 100 + 5 * 60 + 1
d.run()
eq(d.item, "item:1", "and it comes back when the time is up")
eq(d.type2, nil, "still with no secure action")
quest, d = dismissing(31)
quest.db.dismiss = true
quest:OnOptionChanged("dismiss")
d.click(nil, "RightButton", false)
eq(d.item, nil, "left out until the reload")
quest.db.dismiss = false
quest:OnOptionChanged("dismiss")
d.run()
eq(d.item, "item:1", "turning the option off brings it back")
eq(d.type2, "item", "and a right click uses it again")
