-- World Map in the world map's filter menu (the funnel at its top right), under the Forever++
-- title: a Points of Interest checkbox for the part, with a submenu of a checkbox for each kind of
-- icon (as every layer of icons has there), then the Unexplored Areas and Zone Info parts. Each is
-- the same switch as its option in Settings. Sizes, continent maps, and the rest stay in Settings,
-- to keep the menu short. Ley lines aren't here: most characters can't see them.
local _, ns = ...

local ipairs = ipairs

local L = ns.L

local module = ns.modules.WorldMap

local KINDS = {
    { name = L.POI_DUNGEONS, key = "dungeons" },
    { name = L.POI_RAIDS, key = "raids" },
    { name = L.POI_FLIGHT, key = "flightMasters" },
    { name = L.POI_SHIPS, key = "ships" },
    { name = L.POI_ZEPPELINS, key = "zeppelins" },
    { name = L.POI_TRAMS, key = "trams" },
    { name = L.POI_CROSSINGS, key = "crossings" },
    { name = L.POI_SPIRIT, key = "spiritHealers" },
}

-- The parts the menu turns on and off, by their checkbox keys.
local PARTS = {
    { name = L.UNEXPLORED_TITLE, key = "unexploredAreas" },
    { name = L.ZONEINFO_TITLE, key = "zoneInfo" },
}

for _, kind in ipairs(KINDS) do
    kind.get = function() return module.db[kind.key] end
    kind.set = function(on) ns.SetOption(module.name, kind.key, on) end
end

local function addEntries(root)
    local layer = ns.WorldMap.FilterLayer(root, L.POI_TITLE, function()
        return ns.PartOn(module, "pointsOfInterest")
    end, function(on)
        ns.SetOption(module.name, "pointsOfInterest", on)
    end, KINDS)
    local cities = layer:CreateButton(L.POI_CAPITALS)
    for _, choice in ipairs(module.internal.capitalChoices) do
        cities:CreateRadio(choice[2], function()
            return module.db.capitals == choice[1]
        end, function()
            ns.SetOption(module.name, "capitals", choice[1])
        end)
    end
    for _, part in ipairs(PARTS) do
        root:CreateCheckbox(part.name, function()
            return ns.PartOn(module, part.key)
        end, function()
            ns.SetOption(module.name, part.key, not ns.PartOn(module, part.key))
        end)
    end
end

-- First under the Forever++ title (Lib/WorldMap's AddFilter), while World Map is on.
ns.WorldMap.AddFilter(1, function()
    return module.enabled and true or false
end, addEntries)
