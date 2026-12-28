-- Forever Tiers: shows, for the player's build, the gear and consumables the WoWSims sim picked (data in Data.lua,
-- generated from the site's data/gear.json). A window (/ftiers) lists the pre-BiS, the best gear per raid, the BiS and the
-- consumables, slot by slot, with where each item drops, the level it takes and whether it is equipped. A click on an item
-- points the way to it (Route.lua) and opens a side panel with its alternatives. Item tooltips say what an item is for.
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
local panel, selected -- the side panel, and the row data it shows
local statsPanel, statsButton
local statsOpen = false -- the stats panel stays open from tab to tab until it is closed or an item is clicked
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
				local boss = raid.bosses[r[2]] or r[3]
				if not boss then
					return raid.name
				end
				if boss == "Trash Drops" then
					boss = L.trash
				end
				return boss .. " · " .. raid.name
			end
		end
	end
	local s = D.src[itemID]
	if not s then
		return ns.Route.Subtitle(itemID) or ""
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
	elseif kind == "pvp" then
		return L.pvp
	elseif name == "World Drop" then
		return L.world_drop
	end
	if name == "" then
		return zone
	end
	if zone ~= "" and kind == "npc" then
		return name .. " · " .. zone
	end
	return name
end

-- Some items are sold to one faction only, mostly with an equal one for the other: show the player's own. Items of the
-- other faction with no equal say so in their source line.
local function useFaction()
	local mine = UnitFactionGroup("player") == "Horde" and 2 or 1
	local function own(id)
		local f = D.faction[id]
		return f and f ~= mine and D.twin[id] or id
	end
	local function fix(part)
		for i, id in ipairs(part.gear) do
			part.gear[i] = own(id)
		end
		for _, lists in ipairs({ part.up or {}, part.alts or {} }) do
			for _, list in pairs(lists) do
				for _, c in ipairs(list) do
					c[1] = own(c[1])
				end
			end
		end
	end
	for _, b in pairs(D.builds) do
		fix(b.pre)
		fix(b.bis)
		for _, part in pairs(b.raids) do
			fix(part)
		end
	end
	ns.faction = mine
end

-- "Lv 57 · Prince Tortheldrin · Dire Maul"
local function levelText(itemID)
	local level, questLevel = ns.Route.Level(itemID)
	if questLevel then
		return L.quest_level:format(questLevel)
	end
	return level and L.level:format(level) or nil
end

local function levelAndWhere(itemID)
	local lv, where = levelText(itemID), whereText(itemID)
	local f = D.faction[itemID]
	if f and f ~= ns.faction then
		where = "|cffff6666" .. (f == 1 and L.only_alliance or L.only_horde) .. "|r" .. (where ~= "" and " · " .. where or "")
	end
	if lv and where ~= "" then
		return lv .. " · " .. where
	end
	return lv or where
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
	selected = nil
	ns.Refresh()
end

local function setBuild(id)
	char.build = id
	selected = nil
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
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine(L.go_hint, 0.7, 0.7, 0.7, true)
	GameTooltip:Show()
end

-- Points the way to an item, unless the player already has it, and says in chat what happened.
local function go(itemID)
	local name = itemInfo(itemID)
	if equippedIn(itemID) or owned(itemID) then
		Print(L.went_owned:format(name))
		return
	end
	local how, what = ns.Route.Go(itemID, name)
	if how == "guide" then
		Print(L.went_guide:format(name))
	elseif how == "raid" then
		Print(L.went_raid:format(name, what))
	elseif how == "point" then
		Print(L.went_point:format(name, what))
	elseif how == "tabs" then
		Print(L.went_tabs)
	else
		local where = whereText(itemID)
		Print(L.went_none:format(name, where ~= "" and where or L.unknown_src))
	end
end

local function rowClick(row, button)
	if not row.itemID then
		return
	end
	if IsModifiedClick("CHATLINK") then
		local _, link = C_Item.GetItemInfo(row.itemID)
		if link then
			if ChatFrameUtil and ChatFrameUtil.InsertLink then
				ChatFrameUtil.InsertLink(link)
			elseif ChatEdit_InsertLink then
				ChatEdit_InsertLink(link)
			end
		end
		return
	end
	if row.slotIndex ~= false then -- a row of the window; an alternative in the panel keeps the panel as it is
		statsOpen = false -- one side panel at a time
		if statsPanel then
			statsPanel:Hide()
			statsButton:UnlockHighlight()
		end
		selected = { itemID = row.itemID, alts = row.alts, lower = row.lower, unit = row.unit, label = row.label }
		ns.RefreshPanel()
	end
	if button ~= "RightButton" then
		go(row.itemID)
	end
end

local ALT_ROWS = 8

-- A change against the item of the row: green when better, red when worse (tanks: less damage taken is better).
local function fmtChange(gain, lower)
	local better = gain >= 0
	local plus = better
	if lower then
		plus = not better
	end
	return "|cff" .. (better and "33ff33" or "ff6666") .. (plus and "+" or "-") .. fmtGain(math.abs(gain)) .. "|r"
end

-- An empty panel to stand beside the window, with its close button in `close`.
local function sidePanel(name)
	local ok, p = pcall(CreateFrame, "Frame", name, frame, "BackdropTemplate")
	if not ok then
		p = CreateFrame("Frame", name, frame)
	end
	if p.SetBackdrop then
		p:SetBackdrop({
			bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			tile = true, tileSize = 32, edgeSize = 16,
			insets = { left = 4, right = 4, top = 4, bottom = 4 },
		})
	end
	p:SetSize(330, 150 + ALT_ROWS * 34)
	p:EnableMouse(true)
	p.close = CreateFrame("Button", nil, p, "UIPanelCloseButton")
	p.close:SetPoint("TOPRIGHT", 0, 0)
	return p
end

local function createPanel()
	local p = sidePanel("ForeverTiersPanel")
	p.close:SetScript("OnClick", function()
		selected = nil
		p:Hide()
	end)
	p.icon = p:CreateTexture(nil, "ARTWORK")
	p.icon:SetSize(36, 36)
	p.icon:SetPoint("TOPLEFT", 12, -12)
	local function text(font, y, x)
		local t = p:CreateFontString(nil, "OVERLAY", font)
		t:SetPoint("TOPLEFT", x or 12, y)
		t:SetWidth(x and 240 or 306)
		t:SetJustifyH("LEFT")
		return t
	end
	p.name = text("GameFontHighlight", -12, 56)
	p.slot = text("GameFontDisableSmall", -34, 56)
	p.level = text("GameFontNormalSmall", -56)
	p.where = text("GameFontHighlightSmall", -72)
	p.where:SetWordWrap(false)
	p.go = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
	p.go:SetSize(160, 22)
	p.go:SetPoint("TOPLEFT", 10, -90)
	p.go:SetText(L.go)
	p.go:SetScript("OnClick", function()
		if selected then
			go(selected.itemID)
		end
	end)
	p.title = text("GameFontNormalSmall", -122)
	p.rows = {}
	for i = 1, ALT_ROWS do
		local r = CreateFrame("Button", nil, p)
		r:SetSize(310, 32)
		r:SetPoint("TOPLEFT", 10, -138 - (i - 1) * 34)
		r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
		r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		r.slotIndex = false
		r.icon = r:CreateTexture(nil, "ARTWORK")
		r.icon:SetSize(24, 24)
		r.icon:SetPoint("LEFT", 2, 0)
		r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 6, 0)
		r.name:SetWidth(200)
		r.name:SetJustifyH("LEFT")
		r.name:SetWordWrap(false)
		r.where = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
		r.where:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -1)
		r.where:SetWidth(272)
		r.where:SetJustifyH("LEFT")
		r.where:SetWordWrap(false)
		r.gain = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		r.gain:SetPoint("TOPRIGHT", -4, -4)
		r.gain:SetWidth(76)
		r.gain:SetJustifyH("RIGHT")
		r:SetScript("OnEnter", rowEnter)
		r:SetScript("OnLeave", GameTooltip_Hide)
		r:SetScript("OnClick", rowClick)
		p.rows[i] = r
	end
	panel = p
end

-- Beside the window, on the side that has room.
local function placePanel(p)
	p:ClearAllPoints()
	local right = frame:GetRight()
	if right and right + 334 > UIParent:GetWidth() then
		p:SetPoint("TOPRIGHT", frame, "TOPLEFT", -2, 0)
	else
		p:SetPoint("TOPLEFT", frame, "TOPRIGHT", 2, 0)
	end
end

function ns.RefreshPanel()
	if not selected then
		if panel then
			panel:Hide()
		end
		return
	end
	if not panel then
		createPanel()
	end
	local id = selected.itemID
	local name, _, icon, color = itemInfo(id)
	panel.icon:SetTexture(icon)
	panel.name:SetText("|c" .. color .. name .. "|r")
	panel.slot:SetText(selected.label or "")
	local level, questLevel = ns.Route.Level(id)
	if questLevel then
		panel.level:SetText(L.from_level_q:format(questLevel))
	else
		panel.level:SetText(level and L.from_level:format(level) or L.no_level)
	end
	panel.where:SetText(whereText(id))
	local alts = selected.alts or {}
	panel.title:SetText(#alts > 0 and L.alts or L.no_alts)
	for i, r in ipairs(panel.rows) do
		local c = alts[i]
		if c then
			local n, _, ic, col = itemInfo(c[1])
			r.itemID = c[1]
			r.icon:SetTexture(ic)
			r.name:SetText("|c" .. col .. n .. "|r")
			r.where:SetText(levelAndWhere(c[1]))
			r.gain:SetText(fmtChange(c[2], selected.lower) .. " " .. selected.unit)
			r:Show()
		else
			r.itemID = nil
			r:Hide()
		end
	end
	placePanel(panel)
	panel:Show()
end

---------------------------------------------------------------------------------------------------------------------
-- Stats panel: the character sheet WoWSims works out for the gear of the open tab (tools/sims/stats.py), alone and in
-- the raid the build is simmed in. It takes the place of the item panel.

-- key, "%" for a percentage; the groups and their order are the ones of WoWSims' own stats panel
local STAT_GROUPS = {
	{ "attributes", { "hp" }, { "mana" }, { "hp5" }, { "str" }, { "agi" }, { "sta" }, { "int" }, { "spi" } },
	{ "melee", { "ap" }, { "mHit", "%" }, { "mCrit", "%" }, { "ohHit", "%" }, { "ohCrit", "%" }, { "mHaste", "%" }, { "exp", "%" }, { "arp" } },
	{ "ranged", { "rap" }, { "rHit", "%" }, { "rCrit", "%" }, { "rHaste", "%" } },
	{ "spell", { "sp" }, { "heal" }, { "arcane" }, { "fire" }, { "frost" }, { "holy" }, { "nature" }, { "shadow" },
		{ "sHit", "%" }, { "sCrit", "%" }, { "sHaste", "%" }, { "pierce" }, { "mp5" } },
	{ "defense", { "armor" }, { "def" }, { "dodge", "%" }, { "parry", "%" }, { "block", "%" }, { "blockValue" } },
	{ "resist", { "rArcane" }, { "rFire" }, { "rFrost" }, { "rNature" }, { "rShadow" } },
}
-- groups that say nothing for a class are left out
local GROUP_FOR = {
	ranged = { HUNTER = true, WARRIOR = true, ROGUE = true },
	melee = { HUNTER = true, WARRIOR = true, ROGUE = true, PALADIN = true, SHAMAN = true, DRUID = true },
}
local STAT_H = 14

local function statText(v, percent)
	if percent then
		return string.format("%.2f%%", v or 0)
	end
	return fmt(v or 0)
end

-- The lines of the panel: { heading } or { name, solo, raid }. A stat that is zero in both columns has no line.
local function statLines(b, stats)
	local lines = {}
	local at = {}
	for i, key in ipairs(D.statKeys or {}) do
		at[key] = i
	end
	for _, group in ipairs(STAT_GROUPS) do
		local only = GROUP_FOR[group[1]]
		if not only or only[b.cls] then
			local head = false
			for i = 2, #group do
				local key, percent = group[i][1], group[i][2]
				local solo, raid = stats.solo[at[key]] or 0, stats.raid[at[key]] or 0
				if solo ~= 0 or raid ~= 0 then
					if not head then
						head = true
						lines[#lines + 1] = { L.stat_groups[group[1]] }
					end
					lines[#lines + 1] = { L.stats[key], statText(solo, percent), statText(raid, percent) }
				end
			end
		end
	end
	return lines
end

local function statLine(p, i)
	local line = p.lines[i]
	if line then
		return line
	end
	line = {}
	local y = -78 - (i - 1) * STAT_H
	local function cell(x, width, justify)
		local t = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		t:SetPoint("TOPLEFT", x, y)
		t:SetWidth(width)
		t:SetJustifyH(justify)
		t:SetWordWrap(false)
		return t
	end
	line.name, line.solo, line.raid = cell(14, 150, "LEFT"), cell(164, 72, "RIGHT"), cell(240, 72, "RIGHT")
	p.lines[i] = line
	return line
end

local function createStatsPanel()
	local p = sidePanel("ForeverTiersStats")
	p.close:SetScript("OnClick", function()
		statsOpen = false
		ns.Refresh()
	end)
	local function text(font, x, y, width, justify)
		local t = p:CreateFontString(nil, "OVERLAY", font)
		t:SetPoint("TOPLEFT", x, y)
		t:SetWidth(width)
		t:SetJustifyH(justify)
		return t
	end
	p.title = text("GameFontNormal", 14, -12, 280, "LEFT")
	p.title:SetWordWrap(false)
	p.who = text("GameFontDisableSmall", 14, -30, 300, "LEFT")
	p.who:SetWordWrap(false)
	p.solo = text("GameFontNormalSmall", 164, -56, 72, "RIGHT")
	p.solo:SetText(L.col_solo)
	p.raid = text("GameFontNormalSmall", 240, -56, 72, "RIGHT")
	p.raid:SetText(L.col_raid)
	p.note = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	p.note:SetPoint("BOTTOMLEFT", 14, 12)
	p.note:SetWidth(302)
	p.note:SetJustifyH("LEFT")
	p.lines = {}
	statsPanel = p
end

function ns.RefreshStats(b, part, tabLabel)
	statsButton:SetEnabled(part ~= nil)
	if statsOpen then
		statsButton:LockHighlight()
	else
		statsButton:UnlockHighlight()
	end
	if not statsOpen or not part then
		if statsPanel then
			statsPanel:Hide()
		end
		return
	end
	if not statsPanel then
		createStatsPanel()
	end
	local p = statsPanel
	p.title:SetText(L.stats_title:format(tabLabel))
	p.who:SetText(b.name .. (b.race and (" · " .. (L.races[b.race] or b.race)) or ""))
	local lines = part.stats and statLines(b, part.stats) or {}
	for i, l in ipairs(lines) do
		local line = statLine(p, i)
		line.name:SetText(l[2] and l[1] or ("|cffffd100" .. l[1] .. "|r"))
		line.solo:SetText(l[2] or "")
		line.raid:SetText(l[3] or "")
	end
	for i = #lines + 1, #p.lines do
		p.lines[i].name:SetText("")
		p.lines[i].solo:SetText("")
		p.lines[i].raid:SetText("")
	end
	p.note:SetText(part.stats and L.stats_note or L.stats_none)
	p:SetHeight(78 + #lines * STAT_H + 72)
	placePanel(p)
	p:Show()
end

local function createRow(parent, i)
	local row = CreateFrame("Button", nil, parent)
	row:SetSize(520, ROW_H)
	row:SetPoint("TOPLEFT", 16, -104 - (i - 1) * ROW_H)
	row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(24, 24)
	row.icon:SetPoint("LEFT", 2, 0)
	row.slot = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	row.slot:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, 1)
	row.slot:SetWidth(110)
	row.slot:SetJustifyH("LEFT")
	row.more = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	row.more:SetPoint("TOPLEFT", row.slot, "BOTTOMLEFT", 0, -1)
	row.more:SetWidth(110)
	row.more:SetJustifyH("LEFT")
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
		ns.Route.Load() -- Polestar's data, when it is there: quest levels and sources
		ns.Refresh()
	end)
	tinsert(UISpecialFrames, "ForeverTiersFrame") -- Esc closes it

	local title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	title:SetPoint("TOP", 0, -6)
	title:SetText(L.title)

	buildButton = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	buildButton:SetSize(290, 24)
	buildButton:SetPoint("TOPLEFT", 16, -30)
	buildButton:SetScript("OnClick", openBuildMenu)

	statsButton = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	statsButton:SetSize(84, 24)
	statsButton:SetPoint("LEFT", buildButton, "RIGHT", 6, 0)
	statsButton:SetText(L.stats_button)
	statsButton:SetScript("OnClick", function()
		statsOpen = not statsOpen
		selected = nil
		ns.Refresh()
	end)
	statsButton:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(L.stats_button)
		GameTooltip:AddLine(L.stats_hint, 0.7, 0.7, 0.7, true)
		GameTooltip:Show()
	end)
	statsButton:SetScript("OnLeave", GameTooltip_Hide)

	valueText = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	valueText:SetPoint("LEFT", statsButton, "RIGHT", 6, 0)
	valueText:SetWidth(132)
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
	row.lower = b.lower
	row.label = label or L.slots[slotIndex] or ""
	local name, _, icon, color = itemInfo(itemID)
	row.icon:SetTexture(icon)
	row.slot:SetText(row.label)
	local n = alts and #alts or 0
	row.more:SetText(n == 0 and "" or n == 1 and L.n_alt1 or L.n_alts:format(n))
	row.name:SetText("|c" .. color .. name .. "|r")
	row.where:SetText(levelAndWhere(itemID))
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
	local shownPart, shownLabel -- the gear set of the tab, for the stats panel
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
		shownPart = part
		shownLabel = (tab == "pre" and L.tab_pre) or (tab == "bis" and L.tab_bis) or raidName(tab)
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
				for _, c in ipairs(part.up and part.up[i] or {}) do
					if c[1] == itemID then
						status = status .. "  |cff33ff33" .. (b.lower and "-" or "+") .. fmtGain(c[2]) .. "|r"
					end
				end
				local alts = part.alts and part.alts[i] -- against this item, the rest of the gear unchanged
				fillRow(rows[i], i, itemID, nil, status, alts, b)
			end
		end
		noteText:SetText(note .. "  " .. L.have:format(worn, total))
	end
	local date = (D.generated or ""):sub(1, 10)
	footText:SetText(L.footer:format(D.sim or "?", date))
	ns.RefreshPanel()
	ns.RefreshStats(b, shownPart, shownLabel)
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
	useFaction()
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
