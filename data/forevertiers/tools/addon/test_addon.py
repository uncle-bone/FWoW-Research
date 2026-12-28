"""Smoke test of the Forever Tiers addon outside the game: runs the built addon in Lua 5.1 (the game's Lua) against a
small fake of the WoW API, then drives it: login as every class, open the window, every build, every tab, row tooltips,
shift-click, the build menu and item tooltips, in English and Portuguese. Any Lua error, read of an unknown global or
global the addon should not create fails the test.

    pip install lupa
    python tools/addon/build_addon.py --out dist && python tools/addon/test_addon.py dist/ForeverTiers

It proves the code runs and uses the data right; it cannot prove the real client draws it as intended.
"""
import os
import sys

from lupa.lua51 import LuaRuntime

FAKE = r'''
local calls = {}
local function stub(name)
	local o = { _name = name, _shown = false, _text = "", _scripts = {}, _events = {} }
	return setmetatable(o, { __index = function(t, k)
		-- widget methods start with a capital letter; any other field the addon did not set is nil, as in the game
		if type(k) ~= "string" or not k:match("^%u") then return nil end
		local f = function(self, ...)
			calls[#calls + 1] = (rawget(t, "_name") or "?") .. ":" .. k
			return nil
		end
		rawset(t, k, f)
		return f
	end })
end
local function widget(name)
	local o = stub(name)
	function o:Show() self._shown = true; if self._scripts.OnShow then self._scripts.OnShow(self) end end
	function o:Hide() self._shown = false end
	function o:SetShown(v) if v then self:Show() else self:Hide() end end
	function o:IsShown() return self._shown end
	function o:SetText(t) self._text = t end
	function o:GetText() return self._text end
	function o:SetScript(k, f) self._scripts[k] = f end
	function o:GetScript(k) return self._scripts[k] end
	function o:RegisterEvent(e) self._events[e] = true end
	function o:UnregisterEvent(e) self._events[e] = nil end
	function o:SetEnabled(v) self._enabled = v end
	function o:SetHeight(h) self._h = h end
	function o:GetStringWidth() return #(self._text or "") * 6 end
	function o:GetWidth() return rawget(self, "_w") or 100 end
	function o:SetWidth(w) self._w = w end
	function o:GetPoint() return "CENTER", nil, "CENTER", 10, 20 end
	function o:CreateFontString(n) local f = widget("FontString"); return f end
	function o:CreateTexture() return widget("Texture") end
	function o:GetFontString() if not rawget(self, "_fs") then self._fs = widget("FontString") end; return self._fs end
	function o:SetText(t) self._text = t; if rawget(self, "_fs") then self._fs._text = t end end
	return o
end
FRAMES = {}
function CreateFrame(kind, name, parent, template)
	local f = widget(kind .. ":" .. tostring(name))
	FRAMES[#FRAMES + 1] = f
	return f
end
UIParent = widget("UIParent")
Minimap = widget("Minimap")
function Minimap:GetCenter() return 1000, 600 end
function Minimap:GetEffectiveScale() return 1 end
function Minimap:GetWidth() return 140 end
function GetCursorPosition() return 900, 700 end
function GetMinimapShape() return "ROUND" end
LOCALE = LOCALE or "enUS"
function GetLocale() return LOCALE end
EQUIPPED = {}
BAGS = {}
CLASS = "WARRIOR"
FACTION = "Horde"
function UnitFactionGroup() return FACTION, FACTION end
function UnitClass() return "Class", CLASS end
function UnitGUID() return "Player-1-" .. CLASS end
function GetInventoryItemID(unit, slot) return EQUIPPED[slot] end
LOADED = {}
C_Item = {
	GetItemInfo = function(id)
		if LOADED[id] then return "Item " .. id, "|Hitem:" .. id .. "|h[Item]|h", 4, 60, 60, "Armor", "Plate", 1, "INVTYPE_HEAD", 133000 end
	end,
	GetItemIconByID = function(id) return 134400 end,
	GetItemQualityColor = function(q) return 1, 1, 1, "ffa335ee" end,
	GetItemCount = function(id, bank) return BAGS[id] or 0 end,
}
PENDING = {}
Item = { CreateFromItemID = function(_, id)
	return { ContinueOnItemLoad = function(_, f) PENDING[#PENDING + 1] = function() LOADED[id] = true; f() end end }
end }
C_Timer = { After = function(t, f) f() end }
TOOLTIP_CALLS = {}
ALTS = 0
STATS, NO_STATS, TALLEST, STAT_SAMPLE = 0, 0, 0, false
TooltipDataProcessor = { AddTooltipPostCall = function(kind, f) TOOLTIP_CALLS[#TOOLTIP_CALLS + 1] = f end }
Enum = { TooltipDataType = { Item = 0 } }
GameTooltip = widget("GameTooltip")
TT_LINES = {}
function GameTooltip:AddLine(t) TT_LINES[#TT_LINES + 1] = t end
function GameTooltip:AddDoubleLine(a, b) TT_LINES[#TT_LINES + 1] = a .. " " .. b end
ItemRefTooltip = widget("ItemRefTooltip")
function GameTooltip_Hide() end
MENUS = 0
LAST_RADIOS = {}
PRINTED = ""
MenuUtil = { CreateContextMenu = function(owner, gen)
	local radios = {}
	local function node()
		local n = {}
		function n:CreateTitle(t) end
		function n:CreateRadio(t, isSel, setSel) radios[#radios + 1] = { t, isSel, setSel } end
		function n:CreateButton(t) return node() end
		return n
	end
	gen(owner, node())
	MENUS = MENUS + 1
	LAST_RADIOS = radios
end }
SHIFT = false
function IsModifiedClick() return SHIFT end
LINKS = {}
ChatFrameUtil = { InsertLink = function(l) LINKS[#LINKS + 1] = l end }
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) PRINTED = m end }
UISpecialFrames = {}
tinsert = table.insert
LOCALIZED_CLASS_NAMES_MALE = { WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue", PRIEST = "Priest",
	SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid" }
function BreakUpLargeNumbers(n) return tostring(n) end
SlashCmdList = {}
function issecretvalue(v) return false end
function InCombatLockdown() return false end
function UIParent:GetWidth() return 1920 end
Enum.UIMapType = { Zone = 3 }
PINS = {}
C_Map = {
	GetAreaInfo = function(a) return "Area " .. a end,
	GetMapChildrenInfo = function(root, kind, all)
		local t = {}
		for area in pairs(AREAS) do t[#t + 1] = { mapID = 1000 + area, name = "Area " .. area } end
		return t
	end,
	CanSetUserWaypointOnMap = function() return true end,
	SetUserWaypoint = function(p) PINS[#PINS + 1] = p end,
}
AREAS = {}
UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { m, x, y } end }
C_SuperTrack = { SetSuperTrackedUserWaypoint = function() end }
-- A fake of the parts of Polestar that Route.lua calls, with their real arguments and returns.
function fakePolestar(o)
	local P = { TABS = {}, CALLS = {}, NAV = {} }
	local loaded = false
	P.Codex = {
		IsLoaded = function() return loaded end, Load = function() loaded = true; return true end,
		Item = function(id) return o.items[id] end, Quest = function(id) return o.quests[id] end,
		Each = function(kind, fn) for k, n in pairs(o.instances) do if fn(k, n) == false then return end end end,
	}
	P.Lookup = {
		Guide = function(kind, id)
			P.CALLS[#P.CALLS + 1] = kind .. ":" .. tostring(id)
			if o.broken then error("changed") end
			if kind == "item" and not (o.items[id] and o.items[id].sources[1]) then return nil, "nosource" end
			if kind == "quest" and not o.quests[id] then return nil, "unknown" end
			local gid = "lookup/" .. kind .. "/" .. tostring(id)
			for _, t in ipairs(P.TABS) do if t.guideId == gid then return gid end end
			if #P.TABS >= 6 then return nil, "tabs" end
			P.TABS[#P.TABS + 1] = { guideId = gid }
			return gid
		end,
		Subtitle = function(kind, id) return "Vendor · Darnassus" end,
	}
	P.Engine = { GetTabs = function() local t = {} for i, x in ipairs(P.TABS) do t[i] = x end return t, 1 end,
		CloseTab = function(i, quiet) table.remove(P.TABS, i) end }
	P.Nav = { API = { Navigate = function(owner, map, x, y, title) P.NAV[#P.NAV + 1] = { map, x, y, title }; return true end } }
	return P
end
'''


# Route.lua with and without Polestar and TomTom: where a click leads.
ROUTES = r'''function(ns)
	local D, R, n = ns.data, ns.Route, 0
	local function eq(got, want, what)
		n = n + 1
		assert(got == want, what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
	end
	local npc, quest, raid
	for id, s in pairs(D.src) do
		if s[1] == "npc" and D.npc[s[4]] and not npc then npc = id end
		if s[1] == "quest" and D.quest[s[4]] and not quest then quest = id end
	end
	raid = next(D.raidItem)
	assert(npc and quest and raid, "no sample items in the data")
	local s = D.src[npc]
	local at = D.npc[s[4]]
	local qid = D.src[quest][4]
	-- faction: as Horde, no Alliance item that has a Horde equal is left in any list, and back again
	local function left(f)
		local bad = 0
		local function see(id) if D.faction[id] == f and D.twin[id] then bad = bad + 1 end end
		for _, b in pairs(D.builds) do
			for _, p in ipairs({ b.pre, b.bis }) do
				for _, id in ipairs(p.gear) do see(id) end
				for _, l in pairs(p.alts or {}) do for _, c in ipairs(l) do see(c[1]) end end
			end
		end
		return bad
	end
	eq(left(1), 0, "Alliance items shown to a Horde player")
	FACTION = "Alliance"
	ns.frame:GetScript("OnEvent")(ns.frame, "PLAYER_LOGIN")
	eq(left(2), 0, "Horde items shown to an Alliance player")
	FACTION = "Horde"
	ns.frame:GetScript("OnEvent")(ns.frame, "PLAYER_LOGIN")
	-- alone: the game's own map pin, or nothing
	AREAS = { [at[1]] = true }
	eq(R.Go(npc, "X"), "point", "npc alone")
	eq(#PINS, 1, "pins"); eq(PINS[1][1], 1000 + at[1], "pin map"); eq(PINS[1][2], at[2] / 100, "pin x")
	eq(R.Go(quest, "X"), nil, "quest alone"); eq(R.Go(raid, "X"), "point", "raid alone"); eq(#PINS, 2, "raid door pin")
	LOADED[quest] = nil
	local lv, ql = R.Level(quest)
	eq(lv, nil, "quest level unknown"); eq(ql, D.quest[qid], "quest's own level")
	LOADED[npc] = true
	eq(R.Level(npc), 60, "level to wear it")
	AREAS = {}
	eq(R.Go(npc, "X"), nil, "npc on no zone map")
	-- TomTom
	AREAS = { [at[1]] = true }
	local tom = 0
	TomTom = { AddWaypoint = function(self, m, x, y, o) assert(self == TomTom and o.title); tom = tom + 1; return {} end }
	eq(R.Go(npc, "X"), "point", "tomtom"); eq(tom, 1, "tomtom waypoints"); eq(#PINS, 2, "no pin with TomTom")
	-- Polestar: a guide per item, one tab at a time, the player's own tabs left alone
	local raidName
	for _, r in ipairs(D.raids) do if r.id == D.raidItem[raid][1] then raidName = r.name end end
	local P = fakePolestar({
		items = { [quest] = { kind = "item", sources = { { type = "quest", quest = qid } } } },
		quests = { [qid] = { minLevel = 41 } }, instances = { theraid = raidName, other = "Elsewhere" },
	})
	Polestar = P
	P.TABS[1] = { guideId = "leveling" }
	eq(R.Go(quest, "X"), "guide", "quest guide"); eq(P.TABS[2].guideId, "lookup/item/" .. quest, "tab")
	eq(R.Level(quest), 41, "level that opens the quest")
	eq(R.Go(raid, "X"), "raid", "raid door"); eq(#P.TABS, 2, "old tab replaced"); eq(P.TABS[2].guideId, "lookup/instance/theraid", "raid tab")
	eq(R.Go(npc, "X"), "point", "npc through Polestar"); eq(#P.NAV, 1, "Polestar arrow"); eq(tom, 1, "TomTom not used")
	for i = #P.TABS + 1, 6 do P.TABS[i] = { guideId = "g" .. i } end
	eq(R.Go(quest, "X"), "guide", "full tabs: ours gives way"); eq(P.TABS[1].guideId, "leveling", "leveling tab kept"); eq(#P.TABS, 6, "tabs")
	for i = 1, 6 do P.TABS[i] = { guideId = "g" .. i } end
	eq(R.Go(quest, "X"), "tabs", "full tabs, none ours"); eq(#P.TABS, 6, "tabs untouched")
	-- a guide the player already had open is never closed
	P.TABS[1] = { guideId = "lookup/item/" .. quest }; P.TABS[6] = nil
	eq(R.Go(quest, "X"), "guide", "already open"); eq(R.Go(raid, "X"), "raid", "then a raid"); eq(P.TABS[1].guideId, "lookup/item/" .. quest, "kept")
	-- a Polestar that changed: no error, the waypoint still works
	Polestar = fakePolestar({ items = {}, quests = {}, instances = {}, broken = true })
	eq(R.Go(npc, "X"), "point", "broken Polestar"); eq(R.Go(quest, "X"), nil, "broken Polestar quest")
	Polestar = {}
	eq(R.Go(npc, "X"), "point", "empty Polestar"); eq(R.Subtitle(npc), nil, "no subtitle")
	-- clicks in the window, through the addon's own handlers
	Polestar = P
	local row
	for _, f in ipairs(FRAMES) do if rawget(f, "itemID") and rawget(f, "slotIndex") == nil and f:IsShown() then row = row or f end end
	if not row then SlashCmdList.FOREVERTIERS(""); for _, f in ipairs(FRAMES) do if rawget(f, "itemID") and rawget(f, "slotIndex") == nil and f:IsShown() then row = row or f end end end
	PRINTED = ""
	EQUIPPED, BAGS = {}, {}
	row._scripts.OnClick(row, "RightButton"); eq(PRINTED, "", "right click only shows")
	row._scripts.OnClick(row, "LeftButton"); assert(PRINTED ~= "", "left click says nothing")
	BAGS = { [row.itemID] = 1 }
	local calls = #P.CALLS
	row._scripts.OnClick(row, "LeftButton"); eq(#P.CALLS, calls, "an owned item is not guided")
	Polestar, TomTom = nil, nil
	return n
end'''


def run(addon, locale):
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute(f'LOCALE = "{locale}"')
    lua.execute(FAKE)
    before = set(lua.eval('(function() local t = {} for k in pairs(_G) do t[#t+1] = k end return t end)()').values())
    # reading an unknown global is an error from here on (catches typos and APIs the fake does not know)
    # (the SavedVariables table is nil on a first login, like in the game)
    lua.execute('setmetatable(_G, { __index = function(_, k) if k == "ForeverTiersDB" or k == "Polestar" or k == "TomTom" then return nil end '
                'error("unknown global: " .. tostring(k), 2) end })')
    ns = lua.eval('{}')
    for f in ['Locale.lua', 'Data.lua', 'Route.lua', 'Core.lua']:
        chunk = lua.execute('return loadfile(...)', os.path.join(addon, f))
        if chunk is None:
            src = open(os.path.join(addon, f), encoding='utf-8').read()
            fn, err = lua.execute('return loadstring(...)', src, f)
            raise SystemExit(f'{f}: {err}')
        chunk('ForeverTiers', ns)
    drive = lua.eval(r'''function(ns)
		local frame = ns.frame
		local function fire(e, ...) frame:GetScript("OnEvent")(frame, e, ...) end
		fire("ADDON_LOADED", "SomethingElse")
		fire("ADDON_LOADED", "ForeverTiers")
		local D = ns.data
		local checked = 0
		local classes = {}
		for _, id in ipairs(D.order) do classes[D.builds[id].cls] = true end
		for cls in pairs(classes) do
			CLASS = cls
			fire("PLAYER_LOGIN")
			-- equip the first pre-BiS item of the class's default build, put another in the bags
			local first
			for _, id in ipairs(D.order) do if D.builds[id].cls == cls then first = D.builds[id]; break end end
			EQUIPPED = { [1] = first.pre.gear[1] }
			BAGS = { [first.pre.gear[2]] = 1 }
			SlashCmdList.FOREVERTIERS("")
		end
		return checked
	end''')
    drive(ns)
    # second pass, explicit: every build and every tab through the addon's own controls
    res = lua.eval(r'''function(ns)
		local D = ns.data
		local frame = ns.frame
		local function fire(e, ...) frame:GetScript("OnEvent")(frame, e, ...) end
		local n, rowsSeen, tips = 0, 0, 0
		-- the window frame is the first CreateFrame made after the event frame with a big size; find it by its rows
		for _, id in ipairs(D.order) do
			local b = D.builds[id]
			CLASS = b.cls
			fire("PLAYER_LOGIN")
			-- open the build menu from the build button and pick this build
			local win
			for _, f in ipairs(FRAMES) do if f._name == "Frame:ForeverTiersFrame" then win = f end end
			if not win:IsShown() then SlashCmdList.FOREVERTIERS("") end
			local bb
			-- build button = the button whose text is a build label
			for _, f in ipairs(FRAMES) do
				if f._name == "Button:nil" and type(rawget(f, "_text")) == "string" and f._text:find(" · ", 1, true) then bb = f end
			end
			assert(bb, "build button not found")
			bb._scripts.OnClick(bb)
			local picked = false
			for _, r in ipairs(LAST_RADIOS) do
				if r[1] == b.name and not picked then
					-- radios of other classes share names (Holy, Protection): pick the one of this class through the label
					r[3]()
					picked = (bb._text == (LOCALIZED_CLASS_NAMES_MALE[b.cls] .. " · " .. b.name))
				end
			end
			assert(picked, "could not pick " .. id .. " (button says " .. tostring(bb._text) .. ")")
			-- every tab
			local tabsSeen = 0
			for _, f in ipairs(FRAMES) do
				if f._name == "Button:nil" and rawget(f, "key") and f:IsShown() then
					f._scripts.OnClick(f)
					tabsSeen = tabsSeen + 1
					-- hover and shift-click every shown row
					for _, r in ipairs(FRAMES) do
						if r._name == "Button:nil" and rawget(r, "itemID") and r:IsShown() then
							rowsSeen = rowsSeen + 1
							r._scripts.OnEnter(r)
							SHIFT = true; LOADED[r.itemID] = true
							r._scripts.OnClick(r, "LeftButton")
							SHIFT = false
							if rawget(r, "slotIndex") ~= false then -- open the side panel, look at its alternatives
								r._scripts.OnClick(r, "RightButton")
								local shown = 0
								for _, a in ipairs(FRAMES) do
									if rawget(a, "slotIndex") == false and a:IsShown() then
										shown = shown + 1
										a._scripts.OnEnter(a)
										assert(a.itemID ~= r.itemID, "an item is its own alternative: " .. a.itemID)
									end
								end
								assert(shown == math.min(#(r.alts or {}), 8), "alternatives shown " .. shown)
								ALTS = ALTS + shown
							end
						end
					end
				end
			end
			-- the stats button: on every tab with gear, the panel shows the sheet of that tab's set
			local sb
			for _, f in ipairs(FRAMES) do if f._name == "Button:nil" and rawget(f, "_text") == ns.L.stats_button then sb = f end end
			assert(sb, "stats button not found")
			sb._scripts.OnEnter(sb)
			sb._scripts.OnClick(sb)
			local sp
			local function look() for _, f in ipairs(FRAMES) do if f._name == "Frame:ForeverTiersStats" then sp = f end end end
			for _, f in ipairs(FRAMES) do
				if f._name == "Button:nil" and rawget(f, "key") and f:IsShown() then
					f._scripts.OnClick(f)
					look()
					local part = (f.key == "pre" and b.pre) or (f.key == "bis" and b.bis) or b.raids[f.key]
					assert(sb._enabled == (part ~= nil), "stats button on " .. f.key)
					if not part then
						assert(not sp or not sp:IsShown(), "stats shown for the consumables")
					else
						assert(sp and sp:IsShown(), "no stats panel on " .. f.key)
						if part.stats then
							STATS = STATS + 1
							local seen, n = {}, 0
							for _, l in ipairs(sp.lines) do
								if l.solo._text ~= "" and l.solo._text ~= nil then n = n + 1; seen[l.name._text] = l end
							end
							assert(n >= 12, id .. " " .. f.key .. ": only " .. n .. " stats")
							for i, key in ipairs(D.statKeys) do
								if key == "hp" or key == "sta" then
									local l = seen[ns.L.stats[key]]
									assert(l and l.solo._text == tostring(part.stats.solo[i]) and l.raid._text == tostring(part.stats.raid[i]), "wrong " .. key)
								end
								assert(ns.L.stats[key], "stat without a name: " .. key)
							end
							TALLEST = math.max(TALLEST, sp._h)
							STAT_SAMPLE = sp
						else
							NO_STATS = NO_STATS + 1
							assert(sp.note._text == ns.L.stats_none, "no word about the missing stats")
						end
					end
				end
			end
			-- an item click takes the panel's place, and the button brings it back; a second press closes it
			for _, f in ipairs(FRAMES) do if f._name == "Button:nil" and rawget(f, "key") == "pre" then f._scripts.OnClick(f) end end
			assert(sp:IsShown(), "stats gone on the way back")
			for _, r in ipairs(FRAMES) do
				if r._name == "Button:nil" and rawget(r, "itemID") and rawget(r, "slotIndex") == nil and r:IsShown() then r._scripts.OnClick(r, "RightButton") break end
			end
			assert(not sp:IsShown(), "stats still shown beside the item panel")
			sb._scripts.OnClick(sb); assert(sp:IsShown(), "stats not back")
			for _, f in ipairs(FRAMES) do if f._name == "Frame:ForeverTiersPanel" then assert(not f:IsShown(), "both panels shown") end end
			sb._scripts.OnClick(sb); assert(not sp:IsShown(), "stats not closed")
			assert(tabsSeen >= 3, id .. ": only " .. tabsSeen .. " tabs")
			-- item tooltip for the build's BiS chest
			for _, f in ipairs(TOOLTIP_CALLS) do
				f(GameTooltip, { id = b.bis.gear[5] })
				f(GameTooltip, { id = 999999999 })
				f(GameTooltip, nil)
			end
			tips = tips + 1
			n = n + 1
		end
		-- items arriving from the server refresh the window
		for _, p in ipairs(PENDING) do p() end
		fire("PLAYER_EQUIPMENT_CHANGED")
		fire("BAG_UPDATE_DELAYED")
		SlashCmdList.FOREVERTIERS("help")
		-- minimap button: hover, left and right click, drag, hide and show
		local mm
		for _, f in ipairs(FRAMES) do if f._name == "Button:ForeverTiersMinimapButton" then mm = f end end
		assert(mm, "no minimap button")
		mm._scripts.OnEnter(mm)
		mm._scripts.OnClick(mm, "LeftButton")
		mm._scripts.OnClick(mm, "RightButton")
		mm._scripts.OnDragStart(mm)
		mm._scripts.OnUpdate(mm)
		mm._scripts.OnDragStop(mm)
		assert(math.abs(ForeverTiersDB.minimap.angle - 135) < 0.01, "drag angle " .. tostring(ForeverTiersDB.minimap.angle))
		SlashCmdList.FOREVERTIERS("minimap")
		assert(ForeverTiersDB.minimap.hide == true and not mm:IsShown(), "minimap hide")
		SlashCmdList.FOREVERTIERS("minimap")
		assert(ForeverTiersDB.minimap.hide == false and mm:IsShown(), "minimap show")
		ForeverTiers_OnCompartmentClick()
		ForeverTiers_OnCompartmentClick()
		return n, rowsSeen, #TT_LINES, #LINKS, #PENDING
	end''')(ns)
    routes = lua.eval(ROUTES)(ns)
    after = set(lua.eval('(function() local t = {} for k in pairs(rawequal and _G or {}) do t[#t+1] = k end return t end)()').values())
    extra = sorted(after - before - {'ForeverTiersDB', 'Polestar', 'TomTom', 'SLASH_FOREVERTIERS1', 'SLASH_FOREVERTIERS2',
                                     'ForeverTiers_OnCompartmentClick'})
    if extra:
        raise SystemExit(f'globals the addon should not create: {extra}')
    db = lua.eval('ForeverTiersDB')
    print(f'{locale}: {res[0]} builds, {res[1]} rows shown, {res[2]} tooltip lines, {res[3]} links, '
          f'{res[4]} item loads; saved chars: {len(list(db["chars"].keys()))}')
    print(f'  {lua.eval("ALTS")} alternatives shown; {routes} route checks')
    print(f'  stats: {lua.eval("STATS")} sets shown, {lua.eval("NO_STATS")} without, tallest panel {lua.eval("TALLEST")}')
    sample = [x for x in lua.eval('TT_LINES').values() if 'Forever Tiers' in str(x)][:2]
    print('  tooltip sample:', sample)


if __name__ == '__main__':
    addon = sys.argv[1] if len(sys.argv) > 1 else 'dist/ForeverTiers'
    for loc in ['enUS', 'ptBR']:
        run(addon, loc)
    print('ok')
