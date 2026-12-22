-- Forever Tiers: shows, for the player's build, the gear and consumables the WoWSims sim picked (data in Data.lua,
-- generated from the site's data/gear.json). A window (/ftiers) lists the pre-BiS, the best gear per raid, the BiS and the
-- consumables, slot by slot, with where each item drops and whether it is equipped; item tooltips say what it is for.
local ADDON, ns = ...
local L, D = ns.L, ns.data

-- data slot order -> inventory slot id
local INV = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }
local PAIR = { [11] = 12, [12] = 11, [13] = 14, [14] = 13 }
local ROW_H = 30
local ROWS = 17 -- one per gear slot, more when a build has more consumables
for _, b in pairs(D.builds) do
	local n = 0
	for _, c in ipairs(b.cons) do
		n = n + #c[2]
	end
	if n > ROWS then
		ROWS = n
	end
end

local db, char, playerClass
local frame, rows, tabs, buildButton, valueText, noteText, footText
local tooltipIndex = {}
local pending = {}

local function Print(msg)
	DEFAULT_CHAT_FRAME:AddMessage("|cff33ccffForever Tiers|r: " .. msg)
end

local function fmt(v)
	if not v then
		return "-"
	end
	return BreakUpLargeNumbers and BreakUpLargeNumbers(math.floor(v + 0.5)) or tostring(math.floor(v + 0.5))
end

-- a gain: one decimal below 10, so a small upgrade does not read "+0"
local function fmtGain(v)
	if v and v < 10 then
		return string.format("%.1f", v)
	end
	return fmt(v)
end

local function raidName(id)
	for _, r in ipairs(D.raids) do
		if r.id == id then
			return r.name
		end
	end
	return id
end

local function className(cls)
	return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[cls]) or cls
end

local function buildLabel(id)
	local b = D.builds[id]
	return className(b.cls) .. " · " .. b.name
end

-- Where an item comes from: a raid boss, or the pre-BiS source (npc, quest, craft, reputation...).
local function whereText(itemID)
	local r = D.raidItem[itemID]
	if r then
		for _, raid in ipairs(D.raids) do
			if raid.id == r[1] then
				local boss = raid.bosses[r[2]] or ""
				if boss == "Trash Drops" then
					boss = L.trash
				end
				return boss .. " · " .. raid.name
			end
		end
	end
	local s = D.src[itemID]
	if not s then
		return ""
	end
	local kind, name, zone = s[1], s[2], s[3]
	if kind == "quest" then
		return L.quest .. ": " .. name
	elseif kind == "craft" then
		return L.craft .. ": " .. name
	elseif kind == "rep" then
		return L.rep .. ": " .. name
	elseif kind == "zone" then
		return zone
	end
	if zone ~= "" and kind == "npc" then
		return name .. " · " .. zone
	end
	return name
end

local function equippedIn(itemID)
	for i = 1, #INV do
		if GetInventoryItemID("player", INV[i]) == itemID then
			return true
		end
	end
	return false
end

local function owned(itemID)
	local n = C_Item.GetItemCount(itemID, true)
	return n and n > 0
end

local function classBuilds(cls)
	local list = {}
	for _, id in ipairs(D.order) do
		if D.builds[id].cls == cls then
			list[#list + 1] = id
		end
	end
	return list
end

local function currentBuild()
	local id = char and char.build
	if id and D.builds[id] then
		return id, D.builds[id]
	end
	id = classBuilds(playerClass)[1] or D.order[1]
	return id, D.builds[id]
end

local function tabList(b)
	local list = { { key = "pre", label = L.tab_pre } }
	for _, r in ipairs(D.raids) do
		if b.raids[r.id] then
			list[#list + 1] = { key = r.id, label = r.name, raid = true }
		end
	end
	list[#list + 1] = { key = "bis", label = L.tab_bis }
	list[#list + 1] = { key = "cons", label = L.tab_cons }
	return list
end

-- Item name, quality colour and icon; asks the server once for items not cached yet and refreshes when they arrive.
local function itemInfo(itemID)
	local name, link, quality, _, _, _, _, _, _, icon = C_Item.GetItemInfo(itemID)
	if not name and not pending[itemID] then
		pending[itemID] = true
		Item:CreateFromItemID(itemID):ContinueOnItemLoad(function()
			pending[itemID] = nil
			if frame and frame:IsShown() then
				ns.Refresh()
			end
		end)
	end
	icon = icon or C_Item.GetItemIconByID(itemID)
	local color = "ffffffff"
	if quality then
		local _, _, _, hex = C_Item.GetItemQualityColor(quality)
		color = hex or color
	end
	return name or ("item " .. itemID), link, icon, color
end

-- Tooltip lines: for the active build, what each item is (pre-BiS, best in a raid, an upgrade, BiS, a consumable).
local function indexBuild()
	tooltipIndex = {}
	local _, b = currentBuild()
	if not b then
		return
	end
	local unit = L.metric[b.role] or "DPS"
	local function add(id, text)
		if not id or id == 0 then
			return
		end
		local t = tooltipIndex[id]
		if not t then
			t = {}
			tooltipIndex[id] = t
		end
		for _, x in ipairs(t) do
			if x == text then
				return
			end
		end
		t[#t + 1] = text
	end
	for _, id in ipairs(b.pre.gear) do
		add(id, L.tt_pre)
	end
	for _, r in ipairs(D.raids) do
		local p = b.raids[r.id]
		if p then
			for _, id in ipairs(p.gear) do
				if D.raidItem[id] then
					add(id, L.tt_raid:format(r.name))
				end
			end
			for _, ups in pairs(p.up or {}) do
				for _, c in ipairs(ups) do
					add(c[1], L.tt_gain:format((b.lower and "-" or "+") .. fmtGain(c[2]), unit, r.name))
				end
			end
		end
	end
	for _, id in ipairs(b.bis.gear) do
		add(id, L.tt_bis)
	end
	for _, c in ipairs(b.cons) do
		for _, id in ipairs(c[2]) do
			add(id, L.tt_cons)
		end
	end
end

local function onTooltip(tooltip, data)
	if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then
		return
	end
	local id = data and data.id
	if not id or (issecretvalue and issecretvalue(id)) then
		return
	end
	local t = tooltipIndex[id]
	if not t then
		return
	end
	local _, b = currentBuild()
	tooltip:AddLine("Forever Tiers (" .. b.name .. "): " .. table.concat(t, ", "), 0.2, 0.8, 1, true)
end

---------------------------------------------------------------------------------------------------------------------
-- Window

local function setTab(key)
	char.tab = key
	ns.Refresh()
end

local function setBuild(id)
	char.build = id
	indexBuild()
	ns.Refresh()
end

local function openBuildMenu(owner)
	if not (MenuUtil and MenuUtil.CreateContextMenu) then
		-- no menu system: cycle through the class builds
		local list = classBuilds(playerClass)
		local cur = currentBuild()
		for i, id in ipairs(list) do
			if id == cur then
				setBuild(list[i % #list + 1])
				return
			end
		end
		setBuild(list[1] or D.order[1])
		return
	end
	MenuUtil.CreateContextMenu(owner, function(_, root)
		local cur = currentBuild()
		local function radio(parent, id, label)
			parent:CreateRadio(label, function()
				return id == cur
			end, function()
				setBuild(id)
			end)
		end
		root:CreateTitle(className(playerClass))
		for _, id in ipairs(classBuilds(playerClass)) do
			radio(root, id, D.builds[id].name)
		end
		local other = root:CreateButton(L.other_classes)
		local seen = {}
		for _, id in ipairs(D.order) do
			local cls = D.builds[id].cls
			if cls ~= playerClass and not seen[cls] then
				seen[cls] = true
				local sub = other:CreateButton(className(cls))
				for _, bid in ipairs(classBuilds(cls)) do
					radio(sub, bid, D.builds[bid].name)
				end
			end
		end
	end)
end

local function rowEnter(row)
	if not row.itemID then
		return
	end
	GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
	GameTooltip:SetItemByID(row.itemID)
	if row.alts and #row.alts > 0 then
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(L.also, 1, 0.82, 0)
		for _, c in ipairs(row.alts) do
			local name, _, _, color = itemInfo(c[1])
			GameTooltip:AddDoubleLine("|c" .. color .. name .. "|r", row.sign .. fmtGain(c[2]) .. " " .. row.unit, 1, 1, 1, 0.2, 1, 0.2)
		end
	end
	GameTooltip:Show()
end

local function rowClick(row)
	if not row.itemID or not IsModifiedClick("CHATLINK") then
		return
	end
	local _, link = C_Item.GetItemInfo(row.itemID)
	if link then
		if ChatFrameUtil and ChatFrameUtil.InsertLink then
			ChatFrameUtil.InsertLink(link)
		elseif ChatEdit_InsertLink then
			ChatEdit_InsertLink(link)
		end
	end
end

local function createRow(parent, i)
	local row = CreateFrame("Button", nil, parent)
	row:SetSize(520, ROW_H)
	row:SetPoint("TOPLEFT", 16, -104 - (i - 1) * ROW_H)
	row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(24, 24)
	row.icon:SetPoint("LEFT", 2, 0)
	row.slot = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	row.slot:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, 1)
	row.slot:SetWidth(110)
	row.slot:SetJustifyH("LEFT")
	row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 120, 1)
	row.name:SetWidth(270)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.where = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	row.where:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -1)
	row.where:SetWidth(270)
	row.where:SetJustifyH("LEFT")
	row.where:SetWordWrap(false)
	row.status = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	row.status:SetPoint("RIGHT", -4, 0)
	row.status:SetWidth(90)
	row.status:SetJustifyH("RIGHT")
	row:SetScript("OnEnter", rowEnter)
	row:SetScript("OnLeave", GameTooltip_Hide)
	row:SetScript("OnClick", rowClick)
	return row
end

local function createFrame()
	local ok, f = pcall(CreateFrame, "Frame", "ForeverTiersFrame", UIParent, "BasicFrameTemplateWithInset")
	if not ok then
		f = CreateFrame("Frame", "ForeverTiersFrame", UIParent, "BackdropTemplate")
		f:SetBackdrop({
			bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
			edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
			tile = true, tileSize = 32, edgeSize = 32,
			insets = { left = 8, right = 8, top = 8, bottom = 8 },
		})
		local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
		close:SetPoint("TOPRIGHT", -4, -4)
	end
	f:SetSize(552, 104 + ROWS * ROW_H + 56)
	f:SetFrameStrata("HIGH")
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local point, _, rel, x, y = self:GetPoint()
		db.point = { point, rel, x, y }
	end)
	f:ClearAllPoints()
	if db.point then
		f:SetPoint(db.point[1], UIParent, db.point[2], db.point[3], db.point[4])
	else
		f:SetPoint("CENTER")
	end
	f:Hide()
	f:SetScript("OnShow", function()
		ns.Refresh()
	end)
	tinsert(UISpecialFrames, "ForeverTiersFrame") -- Esc closes it

	local title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	title:SetPoint("TOP", 0, -6)
	title:SetText(L.title)

	buildButton = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	buildButton:SetSize(330, 24)
	buildButton:SetPoint("TOPLEFT", 16, -30)
	buildButton:SetScript("OnClick", openBuildMenu)

	valueText = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	valueText:SetPoint("LEFT", buildButton, "RIGHT", 14, 0)
	valueText:SetWidth(170)
	valueText:SetJustifyH("RIGHT")

	tabs = {}
	for i = 1, 6 do
		local t = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
		t:SetHeight(22)
		t:SetScript("OnClick", function(self)
			setTab(self.key)
		end)
		tabs[i] = t
	end

	noteText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	noteText:SetPoint("TOPLEFT", 18, -86)
	noteText:SetWidth(516)
	noteText:SetJustifyH("LEFT")

	rows = {}
	for i = 1, ROWS do
		rows[i] = createRow(f, i)
	end

	footText = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	footText:SetPoint("BOTTOMLEFT", 18, 14)
	footText:SetWidth(516)
	footText:SetJustifyH("LEFT")
	frame = f
end

local function fillRow(row, slotIndex, itemID, label, status, alts, b)
	row:Show()
	row.itemID = itemID
	row.alts = alts
	row.unit = L.metric[b.role] or "DPS"
	row.sign = b.lower and "-" or "+"
	local name, _, icon, color = itemInfo(itemID)
	row.icon:SetTexture(icon)
	row.slot:SetText(label or L.slots[slotIndex] or "")
	row.name:SetText("|c" .. color .. name .. "|r")
	row.where:SetText(whereText(itemID))
	row.status:SetText(status or "")
end

local function statusOf(itemID, slotIndex)
	local inv = INV[slotIndex]
	local here = inv and GetInventoryItemID("player", inv) == itemID
	local pair = PAIR[slotIndex]
	if here or (pair and GetInventoryItemID("player", INV[pair]) == itemID) or (not slotIndex and equippedIn(itemID)) then
		return "|cff33ff33" .. L.equipped .. "|r", true
	end
	if owned(itemID) then
		return "|cffffd100" .. L.in_bags .. "|r", false
	end
	return "|cff999999" .. L.missing .. "|r", false
end

function ns.Refresh()
	if not frame or not frame:IsShown() then
		return
	end
	local id, b = currentBuild()
	buildButton:SetText(buildLabel(id))
	local list = tabList(b)
	local tab = char.tab or "pre"
	local found = false
	for _, t in ipairs(list) do
		found = found or t.key == tab
	end
	if not found then
		tab = "pre"
	end

	local x = 16
	for i, t in ipairs(tabs) do
		local info = list[i]
		if info then
			t.key = info.key
			t:SetText(info.label)
			t:SetWidth(math.min(math.max(t:GetFontString():GetStringWidth() + 20, 60), 120))
			t:ClearAllPoints()
			t:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -58)
			x = x + t:GetWidth() + 2
			if info.key == tab then
				t:LockHighlight()
			else
				t:UnlockHighlight()
			end
			t:Show()
		else
			t:Hide()
		end
	end

	local unit = L.metric[b.role] or "DPS"
	for _, row in ipairs(rows) do
		row:Hide()
	end
	if tab == "cons" then
		valueText:SetText("")
		noteText:SetText(L.note_cons)
		local i = 0
		for _, c in ipairs(b.cons) do
			for _, itemID in ipairs(c[2]) do
				i = i + 1
				if rows[i] then
					local status = owned(itemID) and ("|cffffd100" .. L.in_bags .. "|r") or ("|cff999999" .. L.missing .. "|r")
					fillRow(rows[i], nil, itemID, L.cons[c[1]] or c[1], status, nil, b)
				end
			end
		end
	else
		local part = (tab == "pre" and b.pre) or (tab == "bis" and b.bis) or b.raids[tab]
		valueText:SetText(fmt(part.value) .. " " .. unit)
		local note
		if tab == "pre" then
			note = L.note_pre
		elseif tab == "bis" then
			note = L.note_bis:format(fmt(part.base))
		else
			note = L.note_raid:format(raidName(tab), fmt(part.base))
		end
		if b.lower then
			note = note .. " " .. L.tank_note
		end
		noteText:SetText(note)
		local worn, total = 0, 0
		for i, itemID in ipairs(part.gear) do
			if itemID and itemID ~= 0 then
				total = total + 1
				local status, isWorn = statusOf(itemID, i)
				if isWorn then
					worn = worn + 1
				end
				local alts
				if part.up and part.up[i] then
					alts = {}
					for _, c in ipairs(part.up[i]) do
						if c[1] ~= itemID then
							alts[#alts + 1] = c
						else
							status = status .. "  |cff33ff33" .. (b.lower and "-" or "+") .. fmtGain(c[2]) .. "|r"
						end
					end
				end
				fillRow(rows[i], i, itemID, nil, status, alts, b)
			end
		end
		noteText:SetText(note .. "  " .. L.have:format(worn, total))
	end
	local date = (D.generated or ""):sub(1, 10)
	footText:SetText(L.footer:format(D.sim or "?", date))
end

function ns.Toggle()
	if not frame then
		createFrame()
	end
	frame:SetShown(not frame:IsShown())
end

---------------------------------------------------------------------------------------------------------------------
-- Minimap button: click opens the window, drag moves it around the minimap; /ftiers minimap hides or shows it.

local ICON = "Interface\\AddOns\\ForeverTiers\\icon"
local minimapButton

local function placeMinimapButton()
	local angle = math.rad(db.minimap.angle or 220)
	local x, y = math.cos(angle), math.sin(angle)
	local r = (Minimap:GetWidth() / 2) + 10
	if GetMinimapShape and GetMinimapShape() == "SQUARE" then
		-- on a square minimap, push the button out to the edge
		x = math.max(-1, math.min(1, x * 1.42))
		y = math.max(-1, math.min(1, y * 1.42))
	end
	minimapButton:ClearAllPoints()
	minimapButton:SetPoint("CENTER", Minimap, "CENTER", x * r, y * r)
end

local function dragMinimapButton()
	local mx, my = Minimap:GetCenter()
	local cx, cy = GetCursorPosition()
	local scale = Minimap:GetEffectiveScale()
	db.minimap.angle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
	placeMinimapButton()
end

local function createMinimapButton()
	local b = CreateFrame("Button", "ForeverTiersMinimapButton", Minimap)
	b:SetSize(31, 31)
	b:SetFrameStrata("MEDIUM")
	b:SetFrameLevel(8)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:RegisterForDrag("LeftButton")
	b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	local bg = b:CreateTexture(nil, "BACKGROUND")
	bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	bg:SetSize(22, 22)
	bg:SetPoint("CENTER")
	local icon = b:CreateTexture(nil, "ARTWORK")
	icon:SetTexture(ICON)
	icon:SetSize(21, 21)
	icon:SetPoint("CENTER", 0, 1)
	local border = b:CreateTexture(nil, "OVERLAY")
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	border:SetSize(53, 53)
	border:SetPoint("TOPLEFT")
	b:SetScript("OnClick", function(self, button)
		if button == "RightButton" then
			if not frame then
				createFrame()
			end
			openBuildMenu(self)
		else
			ns.Toggle()
		end
	end)
	b:SetScript("OnDragStart", function(self)
		self:SetScript("OnUpdate", dragMinimapButton)
	end)
	b:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil)
	end)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:AddLine(L.title)
		local id = currentBuild()
		GameTooltip:AddLine(buildLabel(id), 1, 1, 1)
		GameTooltip:AddLine(L.mm_hint, 0.7, 0.7, 0.7, true)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", GameTooltip_Hide)
	minimapButton = b
	placeMinimapButton()
	b:SetShown(not db.minimap.hide)
end

---------------------------------------------------------------------------------------------------------------------
-- Events

local events = {}

function events.ADDON_LOADED(name)
	if name ~= ADDON then
		return
	end
	if type(ForeverTiersDB) ~= "table" then
		ForeverTiersDB = {}
	end
	db = ForeverTiersDB
	db.version = 1
	if type(db.chars) ~= "table" then
		db.chars = {}
	end
	if type(db.minimap) ~= "table" then
		db.minimap = { angle = 220, hide = false }
	end
	ns.frame:UnregisterEvent("ADDON_LOADED")
end

function events.PLAYER_LOGIN()
	playerClass = select(2, UnitClass("player"))
	local guid = UnitGUID("player") or "player"
	if type(db.chars[guid]) ~= "table" then
		db.chars[guid] = {}
		C_Timer.After(8, function()
			Print(L.hint)
		end)
	end
	char = db.chars[guid]
	if char.build and not D.builds[char.build] then
		char.build = nil -- a build the data no longer has
	end
	indexBuild()
	createMinimapButton()
	if TooltipDataProcessor and Enum.TooltipDataType then
		TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, onTooltip)
	end
end

function events.PLAYER_EQUIPMENT_CHANGED()
	ns.Refresh()
end

function events.BAG_UPDATE_DELAYED()
	ns.Refresh()
end

ns.frame = CreateFrame("Frame")
ns.frame:SetScript("OnEvent", function(_, event, ...)
	events[event](...)
end)
for event in pairs(events) do
	ns.frame:RegisterEvent(event)
end

SLASH_FOREVERTIERS1 = "/ftiers"
SLASH_FOREVERTIERS2 = "/forevertiers"
SlashCmdList.FOREVERTIERS = function(msg)
	if msg and msg:lower():match("minimap") then
		db.minimap.hide = not db.minimap.hide
		minimapButton:SetShown(not db.minimap.hide)
		return
	end
	if msg and msg:lower():match("help") then
		Print(L.help)
		return
	end
	ns.Toggle()
end

function ForeverTiers_OnCompartmentClick()
	ns.Toggle()
end
