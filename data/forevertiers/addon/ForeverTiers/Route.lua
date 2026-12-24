-- How to get an item: the level it takes, and pointing the way to it.
--
-- With the Polestar addon (github.com/Polestar-Guides/polestar) the way is Polestar's own guide for the item: the quest and
-- what comes before it, the vendor, the boss, the recipe. Without it, or when it knows no source, the NPC the site's data
-- names gets a waypoint (Polestar's or TomTom's arrow, else the game's map pin).
-- Polestar's Lookup is not a published API, so every call to it is guarded: if it changes, the waypoint is used instead.
local _, ns = ...
local D = ns.data
local Route = {}
ns.Route = Route

local OWNER = "Forever Tiers"
local lastGuide -- the guide tab this addon opened in Polestar; the next one takes its place

local function addon(name)
	local a = rawget(_G, name)
	return type(a) == "table" and a or nil
end

-- Calls f and returns what it returned, or nil when it failed.
local function try(f, ...)
	if type(f) ~= "function" then
		return nil
	end
	local ok, a, b = pcall(f, ...)
	if ok then
		return a, b
	end
	return nil, "error"
end

local function codex(load)
	local P = addon("Polestar")
	local C = P and type(P.Codex) == "table" and P.Codex
	if not C then
		return nil
	end
	if try(C.IsLoaded) or (load and try(C.Load)) then
		return C
	end
	return nil
end

-- Loads Polestar's item and quest data (several MB, loaded on demand). Not in combat: it can take a moment.
function Route.Load()
	if not InCombatLockdown() then
		codex(true)
	end
end

-- The level an item can be had from: the one it takes to wear it or, when a quest gives it, to take the quest if that is
-- higher. Returns level, or nil and the quest's own level when the level that opens the quest is not known.
function Route.Level(itemID)
	local _, _, _, _, req = C_Item.GetItemInfo(itemID)
	local level = req and req > 0 and req or nil
	local s = D.src[itemID]
	local quest = s and s[1] == "quest" and s[4] ~= 0 and s[4] or nil
	local C = codex()
	if C then
		local item = try(C.Item, itemID)
		level = level or (item and item.reqLevel)
		if not quest and item and type(item.sources) == "table" then
			for _, x in ipairs(item.sources) do
				if x.type ~= "quest" then
					quest = nil -- it can be had without the quest
					break
				end
				quest = quest or x.quest
			end
		end
		local q = quest and try(C.Quest, quest)
		if q and q.minLevel then
			return math.max(level or 0, q.minLevel)
		end
	end
	if quest and D.quest[quest] and not (level and level >= D.quest[quest]) then
		return nil, D.quest[quest]
	end
	return level
end

-- Polestar's one line on where an item comes from, for the items the site has no source for.
function Route.Subtitle(itemID)
	local C = codex()
	local item = C and try(C.Item, itemID)
	if not (item and type(item.sources) == "table" and item.sources[1]) then
		return nil
	end
	local Lookup = addon("Polestar").Lookup
	local text = type(Lookup) == "table" and try(Lookup.Subtitle, item.kind or "item", itemID)
	return type(text) == "string" and text ~= "" and text or nil
end

local function closeGuide(id)
	local E = addon("Polestar").Engine
	local tabs = type(E) == "table" and try(E.GetTabs)
	for i, t in ipairs(type(tabs) == "table" and tabs or {}) do
		if t.guideId == id then
			try(E.CloseTab, i, true)
			return true
		end
	end
	return false
end

local function isOpen(id)
	local E = addon("Polestar").Engine
	local tabs = type(E) == "table" and try(E.GetTabs)
	for _, t in ipairs(type(tabs) == "table" and tabs or {}) do
		if t.guideId == id then
			return true
		end
	end
	return false
end

-- Opens Polestar's guide to `kind` `id`; the guide this addon opened before is closed, so clicks do not fill the tabs.
local function guide(kind, id)
	local Lookup = addon("Polestar").Lookup
	if type(Lookup) ~= "table" then
		return nil
	end
	if lastGuide and not isOpen(lastGuide) then
		lastGuide = nil -- the player closed it
	end
	local wasOpen = isOpen("lookup/" .. kind .. "/" .. id)
	local gid, why = try(Lookup.Guide, kind, id)
	if not gid and why == "tabs" and lastGuide and closeGuide(lastGuide) then
		lastGuide = nil
		gid, why = try(Lookup.Guide, kind, id)
	end
	if not gid then
		return nil, why
	end
	if gid ~= lastGuide then
		if lastGuide then
			closeGuide(lastGuide)
		end
		-- only a tab that was not the player's already is ours to close later
		lastGuide = not wasOpen and gid:find("^lookup/") and gid or nil
	end
	return gid
end

-- Polestar's guide to the door of a raid or dungeon, by its English name.
local function guideInstance(C, name)
	local key
	try(C.Each, "instance", function(k, n)
		if type(n) == "string" and n:lower() == name:lower() then
			key = k
			return false
		end
	end)
	if not key then
		return nil
	end
	return guide("instance", key)
end

-- The game's map of a zone, from the area id Wowhead uses: both have the zone's name in the client's language.
local function mapOf(area)
	local name = C_Map.GetAreaInfo(area)
	if not name then
		return nil
	end
	for _, m in ipairs(C_Map.GetMapChildrenInfo(947, Enum.UIMapType.Zone, true) or {}) do
		if m.name == name then
			return m.mapID, name
		end
	end
	return nil
end

local function waypoint(map, x, y, title)
	local P = addon("Polestar")
	local nav = P and type(P.Nav) == "table" and P.Nav.API
	if type(nav) == "table" and try(nav.Navigate, OWNER, map, x, y, title) then
		return true
	end
	local T = addon("TomTom")
	if T and T.AddWaypoint and try(T.AddWaypoint, T, map, x, y, { title = title, from = OWNER }) then
		return true
	end
	if not (C_Map.CanSetUserWaypointOnMap and C_Map.CanSetUserWaypointOnMap(map)) then
		return false
	end
	C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map, x, y))
	if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
		C_SuperTrack.SetSuperTrackedUserWaypoint(true)
	end
	return true
end

-- Points the way to an item. Returns "guide"; "raid", its name; "point", what was marked; "tabs" (Polestar's tabs are
-- full); or nil when nothing knows the way.
function Route.Go(itemID, name)
	local s, r = D.src[itemID], D.raidItem[itemID]
	local C = codex(true)
	if C then
		local item = try(C.Item, itemID)
		local gid, why = guide(item and item.kind or "item", itemID)
		if not gid and why ~= "tabs" and s and s[1] == "quest" and s[4] ~= 0 then
			gid, why = guide("quest", s[4])
		end
		if gid then
			return "guide"
		end
		if why == "tabs" then
			return "tabs"
		end
	end
	local n = s and s[1] == "npc" and D.npc[s[4]]
	if n then
		local map, zone = mapOf(n[1])
		if map and waypoint(map, n[2] / 100, n[3] / 100, s[2] .. " (" .. name .. ")") then
			return "point", s[2] .. " · " .. zone
		end
	end
	local place = s and s[3] ~= "" and s[3] or nil
	if r then
		for _, raid in ipairs(D.raids) do
			if raid.id == r[1] then
				place = raid.name
			end
		end
	end
	if C and place then
		local gid, why = guideInstance(C, place)
		if gid then
			return "raid", place
		end
		if why == "tabs" then
			return "tabs"
		end
	end
	local door = r and D.doors[r[1]]
	if door and waypoint(door[1], door[2] / 100, door[3] / 100, place) then
		return "point", place
	end
	return nil
end
