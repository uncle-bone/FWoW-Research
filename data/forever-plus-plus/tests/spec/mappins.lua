-- MapPins: the size, opacity, and continent options every module with map icons shares, spots grouped
-- into icons, and a layer drawn only while the map is open. The rest of the file is frames.
local T = ...
local ns, eq, same = T.ns, T.eq, T.same
local L = ns.L

T.load("Lib/Frames", ns) -- the size slider is Frames.ScaleOption
T.load("Lib/MapPins", ns)
local MapPins = ns.MapPins

same(MapPins.SizeOption("mapSize", { section = "World Map" }), {
    key = "mapSize", name = L.MAPPINS_SIZE, description = L.MAPPINS_SIZE_DESC, section = "World Map",
    min = 50, max = 200, step = 10, format = "%d%%",
}, "mappins: the size slider")
same(MapPins.OpacityOption("mapAlpha", { section = "World Map" }), {
    key = "mapAlpha", name = L.MAPPINS_OPACITY, description = L.MAPPINS_OPACITY_DESC, section = "World Map",
    min = 10, max = 100, step = 5, format = "%d%%",
}, "mappins: the opacity slider")
same(MapPins.ContinentOption("mapContinents"), {
    key = "mapContinents", name = L.MAPPINS_CONTINENTS, description = L.MAPPINS_CONTINENTS_DESC,
}, "mappins: the continent checkbox, with no section")

local size = MapPins.SizeOption("size", { section = "Pins", requires = "pins", added = "1.7.0", description = "Pins." })
eq(size.requires, "pins", "mappins: extra fields are added")
eq(size.added, "1.7.0", "mappins: every one of them")
eq(size.description, "Pins.", "mappins: extra replaces the description")
eq(size.name, L.MAPPINS_SIZE, "mappins: and leaves the name it didn't give")
eq(size.max, 200, "mappins: and the range")
eq(MapPins.OpacityOption("alpha", { name = "Solid" }).name, "Solid", "mappins: extra replaces the name")
eq(MapPins.ContinentOption("worldMap", { section = "Pins", requires = "pins" }).requires, "pins",
    "mappins: the checkbox takes extra too")
eq(MapPins.SizeOption("a").name ~= nil and MapPins.SizeOption("a") ~= MapPins.SizeOption("a"), true,
    "mappins: each call builds its own table")

-- A layer's options: its checkbox, then Icon Size, Opacity, and On Continent Maps under it.
local function keys(list)
    local out = {}
    for i, option in ipairs(list) do
        out[i] = option.key .. (option.requires and ("<" .. option.requires) or "")
    end
    return table.concat(out, " ")
end
local layer = MapPins.LayerOptions({ key = "pins", name = "Pins", slider = "size" }, {
    section = "Pins", added = "1.7.0",
    continents = { key = "world", description = "Zones." }, opacity = "alpha", size = "size",
})
eq(keys(layer), "pins size<pins alpha<pins world<pins", "layer: the one order, nested under the checkbox")
eq(layer[1].slider .. layer[1].section .. layer[2].section .. layer[4].added, "sizePinsPins1.7.0",
    "layer: the shared fields on all, the checkbox's own kept")
eq(layer[4].description .. "|" .. layer[3].name, "Zones.|" .. L.MAPPINS_OPACITY,
    "layer: an option's own fields, and the shared names otherwise")
eq(keys(MapPins.LayerOptions("capitals", { size = "capitalSize", continents = "capitalsWorld" })),
    "capitalSize<capitals capitalsWorld<capitals", "layer: a checkbox listed elsewhere, and only what it has")
eq(MapPins.LayerOptions({ key = "a", added = "1.0.0" }, { added = "2.0.0", size = "s" })[1].added, "1.0.0",
    "layer: the checkbox's own field wins")

-- Spread: one icon for each group of spots close together, on a 1000 by 500 pixel map.
local spots = {
    { x = 0.110, y = 0.101 }, { x = 0.114, y = 0.102 }, { x = 0.118, y = 0.104 }, -- one square of 32
    { x = 0.5, y = 0.5 },
    { x = 0.128, y = 0.101 }, -- the next square over, but within 16 of the first group's spot
    { x = 0.9, y = 0.9 },
}
local groups = MapPins.Spread(spots, 1000, 500, 32)
eq(#groups, 3, "mappins: Spread groups spots close together")
eq(groups[1].point, spots[2], "mappins: Spread stands a group at its point nearest its middle")
eq(#groups[1].points, 4, "mappins: Spread joins a group cut in two by a square's edge")
eq(groups[2].point == spots[4] and groups[3].point == spots[6], true, "mappins: Spread keeps the order spots came in")
groups = MapPins.Spread(spots, 1000, 500, 32, 2)
eq(#groups, 2, "mappins: Spread with a limit makes the squares bigger until it fits")
eq(#MapPins.Spread(spots, 1000, 500), 6, "mappins: Spread without spacing is a group for every spot")
eq(#MapPins.Spread({}, 1000, 500, 32, 3), 0, "mappins: Spread of nothing")

-- A layer on a world map that shows, hides, and changes map as Blizzard's does (MapCanvasMixin:OnShow
-- and SetMapID). What was asked for while it was closed is there once it's open, and drawn only then.
local QUIET = { __index = function(_, key) -- a method that does nothing; our own fields stay nil
    return key:find("^%u") and function() end or nil
end }
CreateFrame = function()
    local frame = setmetatable({ SetScript = function() end }, QUIET)
    frame.CreateTexture = function() return setmetatable({}, QUIET) end
    frame.Show = function(self) self.shown = true end
    frame.Hide = function(self) self.shown = false end
    frame.SetSize = function(self, width) self.size = width end
    frame.SetFrameLevel = function(self, level) self.level = level end
    frame.GetFrameLevel = function(self) return self.level or 0 end
    return frame
end
GameTooltip = { IsOwned = function() return false end }
InCombatLockdown = function() return false end
CreateFromMixins = function(mixin) return setmetatable({}, { __index = mixin }) end
MapCanvasDataProviderMixin = {}

local providers, shown, visible, mapID = {}, false, false, 1
local canvas = { GetWidth = function() return 1000 end, GetHeight = function() return 500 end }
WorldMapFrame = {
    IsShown = function() return shown end,
    IsVisible = function() return visible end,
    GetMapID = function() return mapID end,
    GetCanvas = function() return canvas end,
    AddDataProvider = function(self, provider)
        provider.GetMap = function() return self end
        providers[provider] = true
    end,
    RemoveDataProvider = function(_, provider)
        provider:RemoveAllData()
        providers[provider] = nil
    end,
}
local function refreshAll()
    for provider in pairs(providers) do
        provider:RefreshAllData()
    end
end
local function open()
    shown, visible = true, true
    refreshAll()
end
local function close()
    shown, visible = false, false
end
ns.AddOns = { IsLoaded = function() return true end }
ns.Gamepad = { On = function() return false end }
T.load("Lib/WorldMap", ns)
T.load("Lib/MapPins", ns)

local fills, iconSize = 0, 10
local spotsOn = { [1] = { 0.1, 0.2 }, [2] = { 0.7 } }
local icons = ns.MapPins.New(function(id, add)
    fills = fills + 1
    for _, x in ipairs(spotsOn[id]) do
        add(x, 0.5, { atlas = "icon", size = iconSize })
    end
end)
-- The icons that show: "x@size" for each.
local function showing()
    local out = {}
    for _, pin in ipairs(icons.pins) do
        if pin.shown then
            out[#out + 1] = pin.x .. "@" .. pin.size
        end
    end
    return table.concat(out, " ")
end

icons:Enable()
icons:Refresh()
eq(fills, 0, "refresh: a map never opened isn't drawn")
open()
eq(showing(), "0.1@10 0.2@10", "refresh: it's drawn as it opens")
fills = 0
spotsOn[1][3] = 0.3
icons:Refresh()
eq(fills .. ":" .. showing(), "1:0.1@10 0.2@10 0.3@10", "refresh: an open map is drawn at once")
visible = false -- the whole interface hidden, the map still open
icons:Refresh()
eq(fills, 2, "refresh: an open map is drawn while the interface is hidden")

close()
fills = 0
table.remove(spotsOn[1], 1)
iconSize = 20
icons:Refresh()
icons:Refresh()
eq(fills, 0, "refresh: a closed map isn't drawn")
open()
eq(fills .. ":" .. showing(), "1:0.2@20 0.3@20", "refresh: opened on the same map, it shows what changed while closed")

close()
mapID = 2
icons:Refresh()
open()
eq(showing(), "0.7@20", "refresh: opened on another map, it shows that one's")
close()
icons:Disable()
open()
eq(showing(), "", "refresh: turned off while closed, nothing shows")
close()
icons:Enable()
icons:Refresh()
open()
eq(showing(), "0.7@20", "refresh: turned on while closed, it shows")
icons:Disable()
icons:Refresh()
eq(showing(), "", "refresh: a layer that's off isn't drawn, open map or not")

-- Which icon draws over which: by frame level, on Blizzard's scale. `above` clears the ring of a
-- plain icon (a level over it), and an icon frame used again takes the level of what it shows now.
close()
WorldMapFrame.GetPinFrameLevelsManager = function()
    return { GetValidFrameLevel = function() return 2015 end }
end
ns.MinimapPins = { NewRing = function() return setmetatable({}, QUIET) end, PlaceRing = function() end }
local infos = { { ring = true }, { above = 1 }, { below = true }, { above = 2 } }
local stacked = ns.MapPins.New(function(_, add)
    for _, info in ipairs(infos) do
        info.atlas, info.size = "icon", 10
        add(0.5, 0.5, info)
    end
end)
local function levels()
    local out = {}
    for i, pin in ipairs(stacked.pins) do
        out[i] = pin.level - 2015
    end
    return table.concat(out, " ")
end
stacked:Enable()
open()
eq(levels(), "0 3 -1 4", "levels: above over the rest, a higher one over a lower, below under them")
eq(stacked.pins[2].level > stacked.pins[1].ringFrame.level, true, "levels: above is over a plain icon's ring")
infos[1], infos[2] = infos[2], infos[1]
stacked:Refresh()
eq(levels(), "3 0 -1 4", "levels: an icon used again takes its new level")
stacked:Disable()
