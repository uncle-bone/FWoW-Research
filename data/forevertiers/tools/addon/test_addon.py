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
'''


def run(addon, locale):
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute(f'LOCALE = "{locale}"')
    lua.execute(FAKE)
    before = set(lua.eval('(function() local t = {} for k in pairs(_G) do t[#t+1] = k end return t end)()').values())
    # reading an unknown global is an error from here on (catches typos and APIs the fake does not know)
    # (the SavedVariables table is nil on a first login, like in the game)
    lua.execute('setmetatable(_G, { __index = function(_, k) if k == "ForeverTiersDB" then return nil end '
                'error("unknown global: " .. tostring(k), 2) end })')
    ns = lua.eval('{}')
    for f in ['Locale.lua', 'Data.lua', 'Core.lua']:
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
							r._scripts.OnClick(r)
							SHIFT = false
						end
					end
				end
			end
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
    after = set(lua.eval('(function() local t = {} for k in pairs(rawequal and _G or {}) do t[#t+1] = k end return t end)()').values())
    extra = sorted(after - before - {'ForeverTiersDB', 'SLASH_FOREVERTIERS1', 'SLASH_FOREVERTIERS2',
                                     'ForeverTiers_OnCompartmentClick'})
    if extra:
        raise SystemExit(f'globals the addon should not create: {extra}')
    db = lua.eval('ForeverTiersDB')
    print(f'{locale}: {res[0]} builds, {res[1]} rows shown, {res[2]} tooltip lines, {res[3]} links, '
          f'{res[4]} item loads; saved chars: {len(list(db["chars"].keys()))}')
    sample = [x for x in lua.eval('TT_LINES').values() if 'Forever Tiers' in str(x)][:2]
    print('  tooltip sample:', sample)


if __name__ == '__main__':
    addon = sys.argv[1] if len(sys.argv) > 1 else 'dist/ForeverTiers'
    for loc in ['enUS', 'ptBR']:
        run(addon, loc)
    print('ok')
