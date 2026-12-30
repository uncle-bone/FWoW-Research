-- The small card while you play: where you are being led, what to do there, what was just collected. And the minimap button.
local _, B = ...
local J, L, K = B.J, B.L, B.K
local C = {}
B.Card = C
local card, foundAt
local DO = { v = "Open the shop", t = "Open the trainer", r = "Kill it, then see it alive again", e = "Let it hit you before you curse it", g = "Open the quest" }
local function build()
  card = CreateFrame("Frame", "DBBuilderCard", UIParent)
  C.frame = card
  card:SetSize(270, 150); card:SetPoint("RIGHT", -60, 160); card:SetFrameStrata("MEDIUM"); card:SetMovable(true); card:SetClampedToScreen(true); card:EnableMouse(true); card:RegisterForDrag("LeftButton")
  card:SetScript("OnDragStart", card.StartMoving)
  card:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); local a, _, b, x, y = self:GetPoint(); J.DB().card = { a, b, x, y } end)
  K.Box(card, "bg", "line")
  card.head = K.Text(card, 12, "gold", true); card.head:SetPoint("TOPLEFT", 12, -9); card.stop = K.Text(card, 12, "dim"); card.stop:SetPoint("TOPRIGHT", -12, -9)
  card.icon = K.Icon(card, "tick", 26, "good"); card.icon:SetPoint("TOPLEFT", 12, -38)
  card.name = K.Text(card, 16, "text", true); card.name:SetWidth(246); card.name:SetWordWrap(false)
  card.what = K.Text(card, 12, "dim"); card.what:SetPoint("TOPLEFT", card.name, "BOTTOMLEFT", 0, -3); card.what:SetWidth(246); card.what:SetWordWrap(false)
  card.count = K.Text(card, 12, "text"); card.count:SetPoint("TOPLEFT", 12, -76); card.bar = K.Bar(card, 246); card.bar:SetPoint("TOPLEFT", 12, -94)
  card.log = K.Text(card, 12, "dim"); card.log:SetPoint("TOPLEFT", 12, -104); card.log:SetWidth(246)
  card.a = K.Button(card, "Skip", 119, 28, function() L.Next() end); card.a:SetPoint("BOTTOMLEFT", 12, 12)
  card.b = K.Button(card, "Stop", 119, 28, function() L.Stop() end); card.b:SetPoint("BOTTOMRIGHT", -12, 12)
  local pos = J.DB().card
  if type(pos) == "table" and pos[1] then card:ClearAllPoints(); pcall(card.SetPoint, card, pos[1], UIParent, pos[2], pos[3], pos[4]) end
end
function C.Show() if not card then build() end C.Paint() end
function C.Paint()
  if not card then return end
  if foundAt then return end                              -- (what was collected stays up a moment)
  local j = L.Now()
  card:SetShown(j ~= nil)
  if not j then return end
  card.box:Set("bg", "line")
  card.icon:Hide()
  card.head:SetText("DB-Builder"); card.stop:SetText(L.trip and ("Stop %d of %d"):format(L.at, #L.trip) or ("%d, %d"):format(j.x / 10 + 0.5, j.y / 10 + 0.5))
  card.name:ClearAllPoints(); card.name:SetPoint("TOPLEFT", 12, -34); card.name:SetWidth(246); card.name:SetText(j.title)
  card.what:SetWidth(246)
  local killed = j.kind == "r" and J.Killed(j.npc)
  card.what:SetText(killed and "Killed " .. (date and date("%H:%M", killed) or "") .. ". See it alive again" or DO[j.kind] or "")
  local e = j.kind == "e"
  card.count:SetShown(e); card.bar:SetShown(e); card.log:SetShown(e)
  if e then
    local n, on = J.Fought(j.npc), J.LogOn()
    card.count:SetText("Fought: |cfff0c060" .. n .. " of " .. J.FIGHTS .. "|r"); card.bar:Set(n / J.FIGHTS)
    card.log:SetText(on and "Combat log is on" or on == false and "Combat log is off: type /combatlog" or ""); card.log:Color(on and "dim" or "gold")
  end
  card.a:SetShown(true); card.b:SetShown(true)
  card.a:Text(L.trip and "Skip" or "Show list"); card.b:Text(L.trip and "Stop trip" or "Stop")
  card.a:SetScript("OnClick", function() if L.trip then L.Next() else B.Toggle("Jobs") end end)
  card:SetHeight(e and 168 or 116)
end
-- "Collected", for a few seconds: also when it wasn't the one you were led to
function C.Found(id)
  if not card then build() end
  local f = J.DB().finds[id]
  if not f then return end
  local mark = {}
  foundAt = mark
  card:Show(); card.box:Set("bg", "good")
  card.head:SetText("Collected"); card.stop:SetText("")
  card.icon:Show()
  card.name:ClearAllPoints(); card.name:SetPoint("TOPLEFT", 48, -34); card.name:SetWidth(208); card.name:SetText(tostring(f.n or id))
  card.what:SetWidth(208); card.what:SetText(J.GOT[id:sub(1, 1)] or "")
  card.count:Hide(); card.bar:Hide(); card.a:Hide(); card.b:Hide()
  card.log:Show(); card.log:Color("dim"); card.log:ClearAllPoints(); card.log:SetPoint("TOPLEFT", 12, -78)
  card.log:SetText(J.HasApp() and "Goes to the database with your next sync." or "Kept here until ForeverDB Sync is on this PC.")
  card:SetHeight(104)
  if PlaySound and SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_COMPLETE then pcall(PlaySound, SOUNDKIT.IG_QUEST_LIST_COMPLETE) end
  B.After(4, function() if foundAt == mark then foundAt = nil; card.log:ClearAllPoints(); card.log:SetPoint("TOPLEFT", 12, -104); C.Paint() end end)
end

-- ---- minimap button, slash command, Command Center tile
local function minimap()
  if not Minimap or C.mini then return end
  local db = J.DB()
  local b = CreateFrame("Button", "DBBuilder_MinimapButton", Minimap)
  C.mini = b
  b:SetSize(31, 31); b:SetFrameStrata("MEDIUM"); b:SetFrameLevel(8); b:RegisterForClicks("LeftButtonUp"); b:RegisterForDrag("LeftButton")
  local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetSize(22, 22); bg:SetPoint("CENTER", 0, 1); bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
  local i = b:CreateTexture(nil, "ARTWORK"); i:SetSize(19, 19); i:SetPoint("CENTER", 0, 1); i:SetTexture(B.MEDIA .. "icon")
  local ring = b:CreateTexture(nil, "OVERLAY"); ring:SetSize(53, 53); ring:SetPoint("TOPLEFT"); ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  local function place() local a, r = math.rad(db.angle or 205), (Minimap:GetWidth() or 140) / 2 + 10; b:ClearAllPoints(); b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r) end
  b:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", function()
    local mx, my = Minimap:GetCenter(); local cx, cy = GetCursorPosition(); local s = Minimap:GetEffectiveScale()
    db.angle = math.deg(math.atan2(cy / s - my, cx / s - mx)); place()
  end) end)
  b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  b:SetScript("OnClick", function() B.Toggle() end)
  b:SetScript("OnEnter", function(self) K.Tip(self, "DB-Builder", "What ForeverDB still needs, and where to go for it.", "Click: open. Drag: move this button.") end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  place(); b:SetShown(not db.nomini)
end
function B.Ready()
  local CC, tile = rawget(_G, "CommandCenter"), false
  if type(CC) == "table" and CC.RegisterTool then
    local ok, res = pcall(CC.RegisterTool, CC, { label = "DB-Builder", desc = "What ForeverDB still needs, and where to go for it", icon = B.MEDIA .. "i_dbbuilder", tint = true, window = "DBBuilderWindow",
      available = function() return true end, isOn = function() return B.W.win ~= nil and B.W.win:IsShown() or false end,
      set = function(on) if on ~= (B.W.win ~= nil and B.W.win:IsShown() or false) then B.Toggle() end end })
    tile = ok and res and true or false
  end
  if not tile then minimap() end
  C.tile = tile
end
SLASH_DBBUILDER1, SLASH_DBBUILDER2 = "/dbbuilder", "/dbb"
SlashCmdList.DBBUILDER = function(msg)
  msg = tostring(msg or ""):lower():match("^%s*(.-)%s*$")
  if msg == "minimap" then local db = J.DB(); db.nomini = not db.nomini; if C.mini then C.mini:SetShown(not db.nomini) elseif not db.nomini then minimap() end
  elseif msg == "stop" then L.Stop()
  elseif msg == "login" then B.Toggle("My finds"); B.W.LogIn()
  else B.Toggle() end
end
