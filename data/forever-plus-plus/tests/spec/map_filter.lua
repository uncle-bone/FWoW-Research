local T = ...
local ns = T.Whole()
local map = ns.modules.WorldMap
local entries, build = {}, nil
ns.WorldMap.AddFilter = function(_, _, fn) build = fn end
T.load("Modules/Map/WorldMap/Filter", ns)
local menu = {}
function menu:CreateCheckbox(name, get, set)
    entries[name] = { get = get, set = set }
    return self
end
function menu:CreateButton() return self end
menu.CreateRadio = menu.CreateCheckbox
map.db = {}
ns.SetOption = function(_, key, value) map.db[key] = value end
build(menu)
local keys = { "ships", "zeppelins", "trams" }
local labels = { ns.L.POI_SHIPS, ns.L.POI_ZEPPELINS, ns.L.POI_TRAMS }
for mask = 0, 7 do
    for i, key in ipairs(keys) do
        map.db[key] = math.floor(mask / 2 ^ (i - 1)) % 2 == 1
    end
    for i, label in ipairs(labels) do
        entries[label].set()
        for j, key in ipairs(keys) do
            local was = math.floor(mask / 2 ^ (j - 1)) % 2 == 1
            T.eq(map.db[key], was ~= (i == j), "filter: only the selected transport changes")
        end
        entries[label].set()
    end
end
for _, choice in ipairs(map.internal.capitalChoices) do
    entries[choice[2]].set()
    T.eq(map.db.capitals, choice[1], "capital style " .. choice[1])
    T.eq(entries[choice[2]].get(), true, "the active radio is checked")
end
