-- The window: Jobs, Round trip, Map, Tests, My finds, and logging in.
local _, B = ...
local J, L, K = B.J, B.L, B.K
local W = {}
B.W = W
local WIDTH, HEIGHT, TOP = 1000, 620, 72
local WHITE = "Interface\\Buttons\\WHITE8x8"
local TABS = { "Jobs", "Round trip", "Map", "Tests", "My finds" }
local LINK = "https://github.com/foreverfraddons/forever-db/releases"
local win, pages = nil, {}
W.tab, W.kind, W.minutes = "Jobs", "here", 30
W.trip = { v = true, t = true, r = true, e = true, g = true }

local function fmt(n) n = tostring(n or 0) while true do local a, k = n:gsub("^(%d+)(%d%d%d)", "%1,%2") n = a if k == 0 then return n end end end
local function when(t)
  if not t then return "" end
  local s = date and date("%H:%M", t) or ""
  return date and date("%Y%m%d", t) == date("%Y%m%d") and "Today, " .. s or date and date("%d %b, %H:%M", t) or s
end
local function plural(n, one, many) return n .. " " .. (n == 1 and one or many) end

-- ---- a job's row, used by the Jobs page and the trip's list
local function jobRow(parent)
  local r = CreateFrame("Button", nil, parent)
  K.Box(r, "bg2", nil)
  r.icon = K.Icon(r, nil, 20); r.icon:SetPoint("LEFT", 12, 0)
  r.name = K.Text(r, 14, "text"); r.name:SetPoint("TOPLEFT", 44, -8); r.name:SetPoint("RIGHT", -170, 0); r.name:SetWordWrap(false)
  r.what = K.Text(r, 12, "dim"); r.what:SetPoint("BOTTOMLEFT", 44, 8); r.what:SetPoint("RIGHT", -170, 0); r.what:SetWordWrap(false)
  r.at = K.Text(r, 12, "dim"); r.at:SetPoint("RIGHT", -118, 0); r.at:SetWidth(48); r.at:SetJustifyH("RIGHT")
  r.state = K.Text(r, 12, "dim"); r.state:SetPoint("RIGHT", -12, 0); r.state:SetWidth(98); r.state:SetJustifyH("RIGHT")
  r.bar = K.Bar(r, 78); r.bar:SetPoint("BOTTOMRIGHT", -12, 9)
  r:RegisterForClicks("LeftButtonUp")
  r:SetScript("OnClick", function(self) W.job = self.o; W.Paint() end)
  r:SetScript("OnDoubleClick", function(self) if not J.Done(self.o.id) and self.o.map then L.Lead(self.o) end end)
  r:SetScript("OnEnter", function(self) self.box:Set(self.on and "sel" or "bg2", self.on and "accent" or "line") end)
  r:SetScript("OnLeave", function(self) self.box:Set(self.on and "sel" or "bg2", self.on and "accent" or nil) end)
  return r
end
local function paintJob(r, o)
  r.on = W.job and W.job.id == o.id and W.job.map == o.map
  r.box:Set(r.on and "sel" or "bg2", r.on and "accent" or nil)
  r.icon:Set(J.ICON[o.kind])
  r.name:SetText(o.title .. (o.elite and "  |cffa6a6a6elite|r" or ""))
  r.what:SetText(o.what)
  r.at:SetText(o.x and ("%d, %d"):format(o.x / 10 + 0.5, o.y / 10 + 0.5) or "")
  local have, need = o.have, o.need
  if o.kind == "e" then have, need = J.Fought(o.npc), J.FIGHTS end
  local killed = o.kind == "r" and J.Killed(o.npc)
  local bar = false
  if J.Done(o.id) then r.state:SetText("Collected"); r.state:Color("good")
  elseif have and have > 0 then r.state:SetText(have .. " of " .. need); r.state:Color("gold"); r.bar:Set(have / need); bar = true
  elseif killed then r.state:SetText("Killed " .. (date and date("%H:%M", killed) or "")); r.state:Color("gold")
  else r.state:SetText(o.x and "Not started" or o.kind == "s" and "Not started" or "Place not known"); r.state:Color("dim") end
  r.bar:SetShown(bar)
  r.state:ClearAllPoints(); r.state:SetPoint("RIGHT", -12, bar and 5 or 0)
end

-- ---- Jobs
function pages.Jobs(p)
  local rail = CreateFrame("Frame", nil, p); rail:SetPoint("TOPLEFT"); rail:SetSize(216, HEIGHT - TOP)
  p.kinds = {}
  local y = -10
  for _, k in ipairs({ "here", "v", "t", "r", "e", "g", "s" }) do
    local b = CreateFrame("Button", nil, rail)
    b:SetSize(200, 34); b:SetPoint("TOPLEFT", 8, y); y = y - 37
    K.Box(b, nil, nil)
    b.icon = K.Icon(b, k == "here" and "pin" or J.ICON[k], 16); b.icon:SetPoint("LEFT", 9, 0)
    b.name = K.Text(b, 13, "text"); b.name:SetPoint("LEFT", 34, 0); b.name:SetText(k == "here" and "Here, right now" or J.NAME[k])
    b.n = K.Text(b, 12, "dim"); b.n:SetPoint("RIGHT", -9, 0)
    b.k = k
    b:SetScript("OnClick", function() W.kind, W.job = k, nil; W.Paint() end)
    p.kinds[#p.kinds + 1] = b
  end
  local note = K.Text(rail, 12, "dim"); note:SetPoint("BOTTOMLEFT", 14, 14); note:SetWidth(188); note:SetSpacing(2)
  p.note = note
  local line = p:CreateTexture(nil, "BORDER"); line:SetTexture(WHITE); line:SetPoint("TOPLEFT", 216, 0); line:SetPoint("BOTTOMLEFT", 216, 0); line:SetWidth(1); local c = K.c("line"); line:SetVertexColor(c[1], c[2], c[3])
  p.head = K.Text(p, 18, "text", true); p.head:SetPoint("TOPLEFT", 232, -18); p.head:SetWidth(320); p.head:SetWordWrap(false)
  p.go = K.Button(p, "Make a round trip of these", 190, 30, function() W.tab = "Round trip"; W.Paint() end); p.go:SetPoint("TOPRIGHT", -266, -12)
  p.list = K.List(p, 510, HEIGHT - TOP - 64, 50, 6, jobRow); p.list:SetPoint("TOPLEFT", 232, -54)
  p.empty = K.Text(p, 14, "dim"); p.empty:SetPoint("TOPLEFT", 232, -66); p.empty:SetWidth(480); p.empty:SetSpacing(3)
  -- the picked one
  local s = CreateFrame("Frame", nil, p); s:SetPoint("TOPRIGHT"); s:SetSize(248, HEIGHT - TOP)
  K.Box(s, "bg2", nil)
  p.side = s
  s.name = K.Text(s, 18, "gold", true); s.name:SetPoint("TOPLEFT", 16, -16); s.name:SetWidth(216)
  s.sub = K.Text(s, 12, "dim"); s.sub:SetPoint("TOPLEFT", s.name, "BOTTOMLEFT", 0, -4); s.sub:SetWidth(216); s.sub:SetSpacing(2)
  s.facts = {}
  for i = 1, 6 do
    local ff = CreateFrame("Frame", nil, s); ff:SetSize(216, 20)
    ff.ic = K.Icon(ff, "tick", 14, "good"); ff.ic:SetPoint("LEFT")
    ff.t = K.Text(ff, 13, "text"); ff.t:SetPoint("LEFT", 22, 0)
    ff:SetPoint("TOPLEFT", s.sub, "BOTTOMLEFT", 0, -10 - (i - 1) * 22)
    s.facts[i] = ff
  end
  s.count = K.Text(s, 13, "text"); s.bar = K.Bar(s, 216)
  s.count:SetPoint("TOPLEFT", s.sub, "BOTTOMLEFT", 0, -150); s.bar:SetPoint("TOPLEFT", s.count, "BOTTOMLEFT", 0, -6)
  s.tip = K.Text(s, 12, "dim"); s.tip:SetWidth(216); s.tip:SetSpacing(3)
  s.skip = K.Button(s, "Not now", 216, 30, function() if W.job then J.DB().skip[W.job.id] = B.Now(); W.job = nil; W.Paint() end end); s.skip:SetPoint("BOTTOM", 0, 16)
  s.lead = K.Button(s, "Lead me there", 216, 32, function()
    if L.Now() and W.job and L.Now().id == W.job.id then L.Stop() elseif W.job then L.Lead(W.job) end end, true)
  s.lead:SetPoint("BOTTOM", s.skip, "TOP", 0, 8)
end
local TIPS = {
  e = "Let each one hit you a few times before you use a curse, a shout or Sunder Armor. That is the only way to see its own armor. ForeverDB Sync reads the numbers from the combat log.",
  r = "Kill it and stay near, or come back later. It counts when you see it alive again on the same layer.",
  v = "Open the shop window and wait a second. That is all.",
  t = "Open the training window and wait a second. You don't have to buy anything.",
  g = "Open the quest at the person who gives or takes it.",
  s = "Every try counts, with and without a point, as long as you are below your maximum. ForeverDB needs 30 around your skill, from everybody together.",
}
local function visible(j) local t = J.DB().skip[j.id] return not (t and B.Now() - t < 86400) end
function W.JobsList()
  local out, k = {}, W.kind
  if k == "s" then return J.Crafts(), "Crafts you know" end
  if k == "here" or k == "g" then
    local m = L.ZoneMap()
    if k == "here" then
      for _, j in ipairs(m and J.Zone(m) or {}) do if visible(j) then out[#out + 1] = j end end
      return out, m and L.MapName(m) or "Nothing here"
    end
    for map in pairs(J.D.todo) do if map ~= 0 then for _, j in ipairs(J.Zone(map, { g = true })) do if visible(j) then out[#out + 1] = j end end end end
    for _, j in ipairs(J.Nowhere()) do if visible(j) then out[#out + 1] = j end end
    return out, J.NAME.g
  end
  -- one kind: the zone you are in first, then the others by how much there is to do
  local maps, m = {}, L.ZoneMap()
  local _, by = J.Counts()
  for map in pairs(J.D.todo) do if map ~= 0 and map ~= m then maps[#maps + 1] = map end end
  table.sort(maps, function(a, b) if (by[a] or 0) ~= (by[b] or 0) then return (by[a] or 0) > (by[b] or 0) end return a < b end)
  if m then table.insert(maps, 1, m) end
  for _, map in ipairs(maps) do
    for _, j in ipairs(J.Zone(map, { [k] = true })) do
      if visible(j) and not J.Done(j.id) then j.what = L.MapName(map) .. (j.sub and ", " .. j.sub or ""); out[#out + 1] = j end
    end
  end
  return out, J.NAME[k]
end
local ORDER = { v = 1, t = 2, g = 3, r = 4, e = 5, s = 6 }
local function sorted(list)
  table.sort(list, function(a, b)
    local x, y = J.Done(a.id) and 1 or 0, J.Done(b.id) and 1 or 0
    if x ~= y then return x < y end
    if a.kind ~= b.kind then return ORDER[a.kind] < ORDER[b.kind] end
    if a.title ~= b.title then return a.title < b.title end
    return a.id < b.id
  end)
  return list
end
local shown
local function paintJobs(p)
  local counts = J.Counts()
  local list, head = W.JobsList()
  local open = 0
  for _, j in ipairs(list) do if not J.Done(j.id) then open = open + 1 end end
  if W.kind == "here" then sorted(list) end
  for _, b in ipairs(p.kinds) do
    local on = b.k == W.kind
    b.box:Set(on and "sel" or nil, nil)
    b.icon:Set(b.k == "here" and "pin" or J.ICON[b.k], on and "accent" or "dim")
    local n = b.k == "here" and (on and open or nil) or b.k == "s" and (on and #list or nil) or counts[b.k] or 0
    b.n:SetText(n and fmt(n) or ""); b.n:Color(on and "gold" or "dim")
  end
  p.note:SetText(("Only jobs you can do: %s, level %d.%s"):format(J.me.side == "H" and "Horde" or "Alliance", J.me.level,
    J.LogsRead() and "" or "\n\nEnemies to fight need ForeverDB Sync: it reads the numbers from the combat log."))
  p.head:SetText(head)
  p.go:SetShown(W.kind == "here" and open > 1)
  p.list:SetShown(#list > 0); p.empty:SetShown(#list == 0)
  p.empty:SetText(W.kind == "s" and "No recipe you know can still give you a point, or ForeverDB has enough tries of all of them." or "Nothing left here that you can do. Pick a kind on the left, or look at the Map for another zone.")
  local key = W.kind .. head
  p.list:Fill(list, paintJob, shown == key); shown = key
  -- the picked one
  local s, j = p.side, W.job
  s:SetShown(j ~= nil)
  if not j then return end
  s.name:SetText(j.title)
  s.sub:SetText(j.npc and ((j.lo and ("Level " .. (j.lo == j.hi and j.lo or j.lo .. " to " .. (j.hi or j.lo))) or "") .. (j.sub and (j.lo and ", " or "") .. j.sub or "")
    .. (j.spots and j.spots > 1 and ", " .. j.spots .. " known spots" or "")) or j.what)
  local facts = j.kind == "e" and J.Facts(j.npc) or {}
  for i, f in ipairs(s.facts) do
    local x = facts[i]
    f:SetShown(x ~= nil)
    if x then f.ic:Set(x[2] and "tick" or "ring", x[2] and "good" or "dim"); f.t:SetText(x[1]); f.t:Color(x[2] and "text" or "dim") end
  end
  local have, need = j.have, j.need
  if j.kind == "e" then have, need = J.Fought(j.npc), J.FIGHTS end
  s.count:SetShown(have ~= nil); s.bar:SetShown(have ~= nil)
  s.count:ClearAllPoints(); s.count:SetPoint("TOPLEFT", s.sub, "BOTTOMLEFT", 0, -12 - #facts * 22 - (#facts > 0 and 8 or 0))
  if have then s.count:SetText((j.kind == "e" and "Fought: " or "Tries near your skill: ") .. "|cfff0c060" .. have .. " of " .. need .. "|r"); s.bar:Set(have / need) end
  s.tip:ClearAllPoints()
  if have then s.tip:SetPoint("TOPLEFT", s.bar, "BOTTOMLEFT", 0, -14) else s.tip:SetPoint("TOPLEFT", s.sub, "BOTTOMLEFT", 0, -14) end
  s.tip:SetText((J.Done(j.id) and "|cff40ff59Collected.|r " or "") .. (#facts > 0 and "Ticks are what your installed ForeverDB has.\n\n" or "") .. (TIPS[j.kind] or ""))
  local on = L.Now() and L.Now().id == j.id
  s.lead:SetShown(j.x ~= nil and (on or not J.Done(j.id)))
  s.lead:Text(on and "Stop leading" or "Lead me there"); s.lead:Main(not on)
end

-- ---- a zone's map, drawn from the game's own art
local function mapArt(parent, w, h)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(w, h); K.Box(f, "map", "line")
  f.tiles, f.pins = {}, {}
  if f.SetClipsChildren then f:SetClipsChildren(true) end
  function f:Zone(m)
    if self.m == m then return end
    self.m = m
    for _, t in ipairs(self.tiles) do t:Hide() end
    local ok, layers = pcall(C_Map.GetMapArtLayers, m)
    local okT, tex = pcall(C_Map.GetMapArtLayerTextures, m, 1)
    local a = ok and type(layers) == "table" and layers[1]
    if not a or not okT or type(tex) ~= "table" or not a.layerWidth or a.layerWidth <= 0 then return end
    local sx, sy = w / a.layerWidth, h / a.layerHeight
    local cols = math.ceil(a.layerWidth / a.tileWidth)
    for i, id in ipairs(tex) do
      local t = self.tiles[i]
      if not t then t = self:CreateTexture(nil, "ARTWORK", nil, -5); self.tiles[i] = t end
      local cx, cy = (i - 1) % cols, math.floor((i - 1) / cols)
      t:SetTexture(id); t:SetSize(a.tileWidth * sx, a.tileHeight * sy)
      t:ClearAllPoints(); t:SetPoint("TOPLEFT", cx * a.tileWidth * sx, -cy * a.tileHeight * sy); t:Show()
    end
  end
  function f:Clear() for _, p in ipairs(self.pins) do p:Hide() end self.n = 0 end
  function f:Pin(job, size, color, text)
    self.n = (self.n or 0) + 1
    local p = self.pins[self.n]
    if not p then
      p = CreateFrame("Button", nil, self)
      p.back = p:CreateTexture(nil, "ARTWORK", nil, 1); p.back:SetAllPoints(); p.back:SetTexture(B.MEDIA .. "dot"); p.back:SetVertexColor(0.07, 0.07, 0.06)
      p.dot = p:CreateTexture(nil, "ARTWORK", nil, 2); p.dot:SetPoint("TOPLEFT", 2, -2); p.dot:SetPoint("BOTTOMRIGHT", -2, 2); p.dot:SetTexture(B.MEDIA .. "dot")
      p.t = K.Text(p, 12, "dark"); p.t:SetPoint("CENTER")
      p:SetScript("OnEnter", function(self_) K.Tip(self_, self_.o.title, self_.o.what, self_.hint) end)
      p:SetScript("OnLeave", function() GameTooltip:Hide() end)
      p:SetScript("OnClick", function(self_) if f.OnPin then f.OnPin(self_.o) end end)
      self.pins[self.n] = p
    end
    p.o = job; p:SetSize(size, size); local c = K.c(color); p.dot:SetVertexColor(c[1], c[2], c[3])
    p.t:SetText(text or ""); p:ClearAllPoints(); p:SetPoint("CENTER", self, "TOPLEFT", job.x / 1000 * w, -job.y / 1000 * h)
    p:SetFrameLevel(self:GetFrameLevel() + 2 + (text and 2 or 0)); p.hint = nil; p:Show()
    return p
  end
  return f
end
local PIN = { v = "gold", t = "gold", g = "good", r = "text", e = "accent" }

-- ---- Round trip
pages["Round trip"] = function(p)
  local a = K.Text(p, 12, "dim"); a:SetPoint("TOPLEFT", 18, -14); a:SetText("I have")
  p.mins = {}
  for i, m in ipairs({ 15, 30, 60 }) do
    local b = K.Button(p, m == 60 and "1 hour" or m .. " min", 74, 30, function() W.minutes, W.plan = m, nil; W.Paint() end); b:SetPoint("TOPLEFT", 18 + (i - 1) * 80, -34); b.m = m; p.mins[i] = b
  end
  local c = K.Text(p, 12, "dim"); c:SetPoint("TOPLEFT", 290, -14); c:SetText("and feel like")
  p.likes = {}
  for i, k in ipairs({ { "Shops", "v", "t", "g" }, { "Fighting", "e" }, { "Rares", "r" } }) do
    local b = K.Button(p, k[1], 84, 30, function()
      local on = not W.trip[k[2]]
      for n = 2, #k do W.trip[k[n]] = on end
      W.plan = nil; W.Paint()
    end)
    b:SetPoint("TOPLEFT", 290 + (i - 1) * 90, -34); b.k = k[2]; p.likes[i] = b
  end
  p.map = mapArt(p, 612, 408); p.map:SetPoint("TOPLEFT", 18, -78)
  p.under = K.Text(p, 12, "dim"); p.under:SetPoint("TOPLEFT", 18, -496); p.under:SetWidth(612)
  local s = CreateFrame("Frame", nil, p); s:SetPoint("TOPRIGHT"); s:SetSize(350, HEIGHT - TOP); K.Box(s, "bg2", nil)
  p.head = K.Text(s, 18, "text", true); p.head:SetPoint("TOPLEFT", 16, -16); p.head:SetWidth(318)
  p.list = K.List(s, 326, HEIGHT - TOP - 122, 44, 2, function(parent)
    local r = CreateFrame("Button", nil, parent)
    r.no = CreateFrame("Frame", nil, r); r.no:SetSize(24, 24); r.no:SetPoint("LEFT", 2, 0)
    r.no.d = r.no:CreateTexture(nil, "ARTWORK"); r.no.d:SetAllPoints(); r.no.d:SetTexture(B.MEDIA .. "dot")
    r.no.t = K.Text(r.no, 12, "dark"); r.no.t:SetPoint("CENTER")
    r.name = K.Text(r, 14, "text"); r.name:SetPoint("TOPLEFT", 36, -5); r.name:SetPoint("RIGHT", -52, 0); r.name:SetWordWrap(false)
    r.what = K.Text(r, 12, "dim"); r.what:SetPoint("BOTTOMLEFT", 36, 4); r.what:SetPoint("RIGHT", -52, 0); r.what:SetWordWrap(false)
    r.x = CreateFrame("Button", nil, r); r.x:SetSize(24, 24); r.x:SetPoint("RIGHT", -2, 0); local i = K.Icon(r.x, "x", 12, "dim"); i:SetPoint("CENTER")
    r.x:SetScript("OnClick", function() W.Drop(r.n) end)
    r.x:SetScript("OnEnter", function(self) K.Tip(self, "Leave this stop out") end); r.x:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return r
  end)
  p.list:SetPoint("TOPLEFT", 14, -52)
  p.go = K.Button(s, "", 206, 32, function() if L.trip then L.Next() else L.Start(W.plan) W.plan = nil W.Paint() end end, true); p.go:SetPoint("BOTTOMLEFT", 16, 16)
  p.stop = K.Button(s, "", 104, 32, function() if L.trip then L.Stop() else W.plan = nil end W.Paint() end); p.stop:SetPoint("LEFT", p.go, "RIGHT", 8, 0)
end
function W.Drop(n)
  if L.trip then
    if n > L.at then table.remove(L.trip, n) elseif n == L.at then L.Next() end
  elseif W.plan then table.remove(W.plan, n); W.plan, W.planTime = L.Plan(W.planMap, W.plan, math.huge) end
  W.Paint()
end
local SHORT = { v = "Open the shop", t = "Open the trainer", r = "Kill it if it is up", e = "Fight 5", g = "Open the quest" }
local function paintTrip(p)
  local m = L.trip and L.trip[1] and L.trip[1].map or L.ZoneMap()
  for _, b in ipairs(p.mins) do b:Main(b.m == W.minutes); b:SetEnabled(not L.trip) end
  for _, b in ipairs(p.likes) do b:Main(W.trip[b.k]); b:SetEnabled(not L.trip) end
  p.map:Clear()
  if m then p.map:Zone(m) end
  if not L.trip and (not W.plan or W.planMap ~= m) then
    local jobs = {}
    for _, j in ipairs(m and J.Zone(m, W.trip) or {}) do if visible(j) then jobs[#jobs + 1] = j end end
    W.plan, W.planTime = nil, nil
    if m then W.plan, W.planTime = L.Plan(m, jobs, W.minutes) end
    W.plan, W.planMap = W.plan or {}, m
  end
  local list = L.trip or W.plan
  local rows, seen = {}, {}
  for i, j in ipairs(list) do rows[i] = { j = j, n = i, again = seen[j.id] or j.kind == "r" and J.Killed(j.npc) ~= nil }; seen[j.id] = true end
  p.head:SetText(#list == 0 and "No stops" or L.trip and ("Stop %d of %d"):format(math.max(1, L.at), #list) or plural(#list, "stop", "stops") .. (W.planTime and (", about %d min"):format(math.ceil(W.planTime)) or ""))
  p.list:Fill(rows, function(r, o)
    r.n = o.n
    local done, now = J.Done(o.j.id) or L.trip and o.n < L.at, L.trip and o.n == L.at
    local c = K.c(done and "good" or (now or not L.trip) and "accent" or "track"); r.no.d:SetVertexColor(c[1], c[2], c[3])
    r.no.t:SetText(o.n); r.no.t:Color((done or now or not L.trip) and "dark" or "text")
    r.name:SetText(o.j.title); r.name:Color(done and "dim" or "text")
    r.what:SetText(o.again and not done and "Back? Seeing it alive is enough" or SHORT[o.j.kind]); r.x:SetShown(not done)
  end, true)
  if #list > 0 then for i = #list, 1, -1 do
    local j = list[i]
    if j.map == m then local x = p.map:Pin(j, 24, J.Done(j.id) and "good" or "accent", tostring(i)); x.hint = SHORT[j.kind] end
  end end
  p.under:SetText(#list == 0 and "Nothing to do here for what you picked. Try another kind, more time, or another zone." or rawget(_G, "EverArrow") and "EverArrow walks you from stop to stop. The time is a rough guide." or "Without EverArrow only the game's own map pin shows the way.")
  local nxt = L.trip and L.trip[L.at + 1]
  p.go:SetShown(#list > 0); p.stop:SetShown(#list > 0)
  p.go:Text(L.trip and (nxt and "Next: " .. nxt.title or "Finish") or "Start"); p.stop:Text(L.trip and "Stop trip" or "New trip")
end

-- ---- Map
function pages.Map(p)
  local s = CreateFrame("Frame", nil, p); s:SetPoint("TOPLEFT"); s:SetSize(236, HEIGHT - TOP); K.Box(s, "bg2", nil)
  p.checks = {}
  local show = J.DB().show
  for i, k in ipairs({ { "Shops, trainers, quests", "v", "gold" }, { "Rares to time", "r", "text" }, { "Enemies to fight", "e", "accent" }, { "Already collected", "done", "good" } }) do
    local b = K.Check(s, k[1], function() if show[k[2]] == nil then return k[2] ~= "done" end return show[k[2]] end, function(v) show[k[2]] = v; W.Paint() end)
    b:SetPoint("TOPLEFT", 14, -14 - (i - 1) * 32)
    local d = b:CreateTexture(nil, "ARTWORK"); d:SetSize(10, 10); d:SetPoint("LEFT", b.label, "RIGHT", 8, 0); d:SetTexture(B.MEDIA .. "dot"); local c = K.c(k[3]); d:SetVertexColor(c[1], c[2], c[3])
    b.k = k[2]; p.checks[i] = b
  end
  local h = K.Text(s, 14, "text", true); h:SetPoint("TOPLEFT", 14, -152); h:SetText("Zones with the most to do")
  p.zones = K.List(s, 216, HEIGHT - TOP - 186, 34, 4, function(parent)
    local r = CreateFrame("Button", nil, parent); K.Box(r, nil, nil)
    r.name = K.Text(r, 13, "text"); r.name:SetPoint("LEFT", 10, 0); r.name:SetPoint("RIGHT", -62, 0); r.name:SetWordWrap(false)
    r.n = K.Text(r, 12, "dim"); r.n:SetPoint("RIGHT", -10, 0)
    r:SetScript("OnClick", function(self) W.map = self.o.m; W.Paint() end)
    return r
  end)
  p.zones:SetPoint("TOPLEFT", 12, -176)
  p.map = mapArt(p, 726, 484); p.map:SetPoint("TOPLEFT", 254, -16)
  p.map.OnPin = function(j) if not J.Done(j.id) then L.Lead(j) end end
  p.under = K.Text(p, 12, "dim"); p.under:SetPoint("TOPLEFT", 254, -512)
end
local function paintMap(p)
  local _, by = J.Counts()
  local list, m = {}, W.map or L.ZoneMap()
  for map, n in pairs(by) do list[#list + 1] = { m = map, n = n, name = L.MapName(map) } end
  table.sort(list, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.m < b.m end)
  m = m or list[1] and list[1].m
  p.zones:Fill(list, function(r, o) r.box:Set(o.m == m and "sel" or nil, o.m == m and "accent" or nil); r.name:SetText(o.name); r.n:SetText(o.n .. " left") end, true)
  p.map:Clear()
  for _, b in ipairs(p.checks) do b:Paint() end
  if not m then return end
  p.map:Zone(m)
  local show, n = J.DB().show, 0
  for _, k in ipairs({ "e", "r", "v" }) do
    for _, j in ipairs(J.Zone(m, k == "v" and { v = true, t = true, g = true } or { [k] = true })) do
      local done = J.Done(j.id)
      if done and show.done or not done and show[k] ~= false then
        local pin = p.map:Pin(j, k == "e" and 11 or 14, done and "good" or PIN[j.kind]); pin.hint = done and "Collected" or "Click: lead me there"
        n = n + 1
      end
    end
  end
  p.under:SetText(L.MapName(m) .. ": " .. plural(n, "mark", "marks") .. ". Click one to be led there.")
end

-- ---- Tests: Guinea Pig keeps them, this only shows which are open
local function tester()
  for name in pairs(SlashCmdList or {}) do
    local s = rawget(_G, "SLASH_" .. name .. "1")
    if s == "/guineapig" or s == "/cctest" then return function() SlashCmdList[name]("") end end
  end
end
function W.OpenTests()
  local t, db, out = rawget(_G, "CCTesterTests"), rawget(_G, "CCTesterDB"), {}
  local mine = type(db) == "table" and type(db.mine) == "table" and db.mine or {}
  for _, x in ipairs(type(t) == "table" and type(t.list) == "table" and t.list or {}) do
    if type(x) == "table" and not x.closed and not mine[tostring(x.id) .. "@" .. tostring(x.rev)] then out[#out + 1] = x end
  end
  return out
end
function pages.Tests(p)
  p.head = K.Text(p, 18, "text", true); p.head:SetPoint("TOPLEFT", 18, -18)
  p.go = K.Button(p, "Open the tester", 160, 30, function() local fn = tester(); if fn then win:Hide(); fn() end end, true); p.go:SetPoint("TOPRIGHT", -18, -12)
  p.text = K.Text(p, 14, "dim"); p.text:SetPoint("TOPLEFT", 18, -60); p.text:SetWidth(700); p.text:SetSpacing(4)
  p.list = K.List(p, 962, HEIGHT - TOP - 68, 50, 6, function(parent)
    local r = CreateFrame("Button", nil, parent); K.Box(r, "bg2", nil)
    local i = K.Icon(r, "test", 20); i:SetPoint("LEFT", 12, 0)
    r.name = K.Text(r, 14, "text"); r.name:SetPoint("TOPLEFT", 44, -8); r.name:SetPoint("RIGHT", -200, 0); r.name:SetWordWrap(false)
    r.what = K.Text(r, 12, "dim"); r.what:SetPoint("BOTTOMLEFT", 44, 8); r.what:SetPoint("RIGHT", -120, 0); r.what:SetWordWrap(false)
    r.n = K.Text(r, 12, "dim"); r.n:SetPoint("RIGHT", -14, 0)
    r:SetScript("OnClick", function() local fn = tester(); if fn then win:Hide(); fn() end end)
    return r
  end)
  p.list:SetPoint("TOPLEFT", 18, -56)
end
local function paintTests(p)
  local list, fn = W.OpenTests(), tester()
  p.head:SetText(fn and plural(#list, "open test", "open tests") or "Tests")
  p.go:SetShown(fn ~= nil); p.list:SetShown(#list > 0 and fn ~= nil); p.text:SetShown(#list == 0 or not fn)
  p.text:SetText(fn and "Nothing to test right now." or "Tests come with the tester addon Guinea Pig. Once it is installed, the open ones are listed here.")
  if fn then p.list:Fill(list, function(r, o) r.name:SetText(tostring(o.t or o.id)); r.what:SetText(type(o.s) == "table" and tostring(o.s[1] or "") or ""); r.n:SetText(tostring(o.n or "") .. (o.m and ", " .. o.m .. " min" or "")) end, true) end
end

-- ---- My finds
local STATE = { db = { "good", "In the database" }, sent = { "accent", "Sent, being checked" }, wait = { "gold", "Next sync" } }
pages["My finds"] = function(p)
  p.tiles = {}
  for i = 1, 3 do
    local t = CreateFrame("Frame", nil, p); t:SetSize(214, 66); t:SetPoint("TOPLEFT", 18 + (i - 1) * 224, -16); K.Box(t, "bg2", nil)
    t.n = K.Text(t, 26, i == 1 and "gold" or i == 2 and "good" or "accent", true); t.n:SetPoint("TOPLEFT", 14, -10)
    t.t = K.Text(t, 12, "dim"); t.t:SetPoint("BOTTOMLEFT", 14, 10); p.tiles[i] = t
  end
  p.head = K.Text(p, 18, "text", true); p.head:SetPoint("TOPLEFT", 18, -98); p.head:SetText("What you found")
  p.list = K.List(p, 672, HEIGHT - TOP - 178, 50, 6, function(parent)
    local r = CreateFrame("Frame", nil, parent); K.Box(r, "bg2", nil)
    r.icon = K.Icon(r, nil, 20); r.icon:SetPoint("LEFT", 12, 0)
    r.name = K.Text(r, 14, "text"); r.name:SetPoint("TOPLEFT", 44, -8); r.name:SetPoint("RIGHT", -290, 0); r.name:SetWordWrap(false)
    r.what = K.Text(r, 12, "dim"); r.what:SetPoint("BOTTOMLEFT", 44, 8)
    r.dot = r:CreateTexture(nil, "ARTWORK"); r.dot:SetSize(10, 10); r.dot:SetPoint("RIGHT", -268, 0); r.dot:SetTexture(B.MEDIA .. "dot")
    r.state = K.Text(r, 12, "text"); r.state:SetPoint("LEFT", r.dot, "RIGHT", 8, 0)
    r.at = K.Text(r, 12, "dim"); r.at:SetPoint("RIGHT", -14, 0)
    return r
  end)
  p.list:SetPoint("TOPLEFT", 18, -128)
  p.empty = K.Text(p, 14, "dim"); p.empty:SetPoint("TOPLEFT", 18, -134); p.empty:SetWidth(640); p.empty:SetText("Nothing yet. Do a job from the list and it shows up here by itself.")
  p.under = K.Text(p, 12, "dim"); p.under:SetPoint("BOTTOMLEFT", 18, 16); p.under:SetText("The same find never counts twice. Points are given out by hand.")
  local s = CreateFrame("Frame", nil, p); s:SetPoint("TOPRIGHT"); s:SetSize(288, HEIGHT - TOP); K.Box(s, "bg2", nil); p.side = s
  s.icon = K.Icon(s, "tick", 22, "good"); s.icon:SetPoint("TOPLEFT", 16, -20)
  s.name = K.Text(s, 17, "text", true); s.name:SetPoint("TOPLEFT", 48, -16); s.sub = K.Text(s, 12, "dim"); s.sub:SetPoint("TOPLEFT", s.name, "BOTTOMLEFT", 0, -3); s.sub:SetWidth(224)
  s.a = K.Text(s, 13, "dim"); s.a:SetPoint("TOPLEFT", 16, -78); s.a:SetWidth(256); s.a:SetSpacing(5)
  s.b = K.Button(s, "", 256, 32, function() W.Side() end); s.b:SetPoint("BOTTOM", 0, 16)
end
function W.Side()
  if J.Account() then J.LogIn(false); B.Print("Logging out: type /reload, and ForeverDB Sync takes the finds off your name from then on.") W.Paint()
  else W.LogIn() end
end
local function paintFinds(p)
  local db, list, n = J.DB(), {}, { db = 0, sent = 0, wait = 0 }
  for id, f in pairs(db.finds) do local s = J.State(id); n[s] = n[s] + 1; list[#list + 1] = { id = id, f = f, s = s, kind = id:sub(1, 1) } end
  table.sort(list, function(a, b) if (a.f.t or 0) ~= (b.f.t or 0) then return (a.f.t or 0) > (b.f.t or 0) end return a.id < b.id end)
  local acc = J.Account()
  p.tiles[1].n:SetText(fmt(#list)); p.tiles[1].t:SetText("finds")
  p.tiles[2].n:SetText(fmt(n.db)); p.tiles[2].t:SetText("of them in the database")
  p.tiles[3].n:SetText(acc and fmt(tonumber(acc.points) or 0) or "-"); p.tiles[3].t:SetText("points")
  p.list:SetShown(#list > 0); p.empty:SetShown(#list == 0)
  p.list:Fill(list, function(r, o)
    r.icon:Set(J.ICON[o.kind] or "pin"); r.name:SetText(tostring(o.f.n or o.id)); r.what:SetText(J.GOT[o.kind] or "")
    local c = K.c(STATE[o.s][1]); r.dot:SetVertexColor(c[1], c[2], c[3]); r.state:SetText(STATE[o.s][2]); r.at:SetText(when(o.f.t))
  end, true)
  local s, want = p.side, J.Asking()
  s.icon:Set(acc and "tick" or "ring", acc and "good" or "dim")
  s.name:SetText(acc and "Logged in" or want and "Almost there" or "Not logged in")
  s.sub:SetText(acc and "as " .. acc.nick .. ", through ForeverDB Sync" or want and "ForeverDB Sync still has to say yes" or "Finds are kept here, no points yet")
  s.a:SetText(acc and ("Last sync: |cffffffff" .. when(acc.at) .. "|r\nWaiting to be sent: |cffffffff" .. plural(n.wait, "find", "finds") .. "|r\n\nFinds are sent when you type /reload or log out, with ForeverDB Sync running. Your points come back the same way.")
    or want and "Type /reload, then press Yes in ForeverDB Sync. After one more /reload you are logged in here."
    or "Log in through ForeverDB Sync, and every find is put down to you so you can get points for it.")
  s.b:Text(acc and "Log out" or "Log in"); s.b:Main(not acc)
end

-- ---- logging in
local dlg
function W.LogIn()
  if not dlg then
    dlg = CreateFrame("Frame", "DBBuilderLogin", UIParent)
    dlg:SetSize(440, 260); dlg:SetPoint("CENTER", 0, 60); dlg:SetFrameStrata("FULLSCREEN_DIALOG"); dlg:EnableMouse(true); K.Box(dlg, "bg", "line")
    dlg.head = K.Text(dlg, 18, "gold", true); dlg.head:SetPoint("TOPLEFT", 20, -18)
    dlg.text = K.Text(dlg, 13, "dim"); dlg.text:SetPoint("TOPLEFT", 20, -48); dlg.text:SetWidth(400); dlg.text:SetSpacing(3)
    dlg.steps = K.Text(dlg, 14, "text"); dlg.steps:SetPoint("TOPLEFT", 20, -100); dlg.steps:SetWidth(400); dlg.steps:SetSpacing(8)
    local e = CreateFrame("EditBox", nil, dlg); e:SetSize(400, 30); e:SetPoint("TOPLEFT", 20, -124); e:SetFont(K.Font(), 13, ""); e:SetAutoFocus(false); e:SetTextInsets(10, 10, 0, 0); K.Box(e, "button", "line")
    e:SetScript("OnTextChanged", function(self, user) if user then self:SetText(LINK); self:HighlightText() end end)
    e:SetScript("OnEditFocusGained", function(self) self:HighlightText() end); e:SetScript("OnEscapePressed", function(self) self:ClearFocus(); dlg:Hide() end)
    dlg.link = e
    dlg.no = K.Button(dlg, "Not now", 120, 32, function() dlg:Hide() end); dlg.no:SetPoint("BOTTOMRIGHT", -20, 20)
    dlg.yes = K.Button(dlg, "", 270, 32, function()
      dlg:Hide()
      if J.HasApp() then J.LogIn(true); B.Print("Type /reload, then press Yes in ForeverDB Sync."); W.Paint() end
    end, true); dlg.yes:SetPoint("RIGHT", dlg.no, "LEFT", -10, 0)
    if UISpecialFrames then tinsert(UISpecialFrames, "DBBuilderLogin") end
  end
  local app = J.HasApp()
  dlg.head:SetText(app and "Get points for what you find" or "Points need ForeverDB Sync")
  dlg.text:SetText(app and "ForeverDB Sync is on this PC. Log in once and every find is put down to you." or "It hasn't run on this PC. The jobs work without it, and your finds are kept here until you have it. Press Ctrl+C to copy the link:")
  dlg.steps:SetText("1.  Press Log in here\n2.  Type /reload\n3.  Press Yes in ForeverDB Sync"); dlg.steps:SetShown(app); dlg.link:SetShown(not app)
  dlg.link:SetText(LINK); dlg.yes:Text(app and "Log in" or "I have it now"); dlg.no:Text(app and "Not now" or "Go on without")
  dlg:Show()
  if not app then dlg.link:SetFocus(); dlg.link:HighlightText() end
end

-- ---- the frame around it
local paint = { Jobs = paintJobs, ["Round trip"] = paintTrip, Map = paintMap, Tests = paintTests, ["My finds"] = paintFinds }
local function build()
  win = CreateFrame("Frame", "DBBuilderWindow", UIParent)
  W.win = win
  win:SetSize(WIDTH, HEIGHT); win:SetPoint("CENTER"); win:SetFrameStrata("HIGH"); win:EnableMouse(true); win:SetMovable(true); win:SetClampedToScreen(true); win:Hide()
  local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
  if type(sw) == "number" and type(sh) == "number" and sw > 0 and sh > 0 then win:SetScale(math.min(1, sw * 0.96 / WIDTH, sh * 0.94 / HEIGHT)) end
  K.Box(win, "bg", "line")
  local bar = CreateFrame("Frame", nil, win); bar:SetPoint("TOPLEFT", 2, -2); bar:SetPoint("TOPRIGHT", -2, -2); bar:SetHeight(28); bar:EnableMouse(true); bar:RegisterForDrag("LeftButton")
  bar:SetScript("OnDragStart", function() win:StartMoving() end)
  bar:SetScript("OnDragStop", function() win:StopMovingOrSizing(); local a, _, b, x, y = win:GetPoint(); J.DB().pos = { a, b, x, y } end)
  local bt = bar:CreateTexture(nil, "BACKGROUND"); bt:SetAllPoints(); bt:SetTexture(WHITE); local c = K.c("head1"); bt:SetVertexColor(c[1], c[2], c[3])
  local t = K.Text(bar, 13, "gold", true); t:SetPoint("LEFT", 12, 0); t:SetText("DB-Builder")
  local x = CreateFrame("Button", nil, bar); x:SetSize(28, 28); x:SetPoint("RIGHT"); local xi = K.Icon(x, "x", 12, "dim"); xi:SetPoint("CENTER"); x:SetScript("OnClick", function() win:Hide() end)
  x:SetScript("OnEnter", function() xi:Set("x", "text") end); x:SetScript("OnLeave", function() xi:Set("x", "dim") end)
  win.tabs = {}
  local at = 8
  for i, name in ipairs(TABS) do
    local b = CreateFrame("Button", nil, win); b.t = K.Text(b, 14, "dim"); b.t:SetText(name); b.t:SetPoint("CENTER", 0, 1)
    local w = math.max(60, (b.t:GetStringWidth() or 60) + 28); b:SetSize(w, 40); b:SetPoint("TOPLEFT", at, -31); at = at + w
    b.u = b:CreateTexture(nil, "ARTWORK"); b.u:SetTexture(WHITE); b.u:SetHeight(2); b.u:SetPoint("BOTTOMLEFT"); b.u:SetPoint("BOTTOMRIGHT"); local k = K.c("accent"); b.u:SetVertexColor(k[1], k[2], k[3])
    b:SetScript("OnClick", function() W.tab = name; W.Paint() end)
    win.tabs[i] = b
  end
  local line = win:CreateTexture(nil, "ARTWORK"); line:SetTexture(WHITE); line:SetHeight(1); line:SetPoint("TOPLEFT", 2, -TOP + 1); line:SetPoint("TOPRIGHT", -2, -TOP + 1); local l = K.c("line"); line:SetVertexColor(l[1], l[2], l[3])
  win.week = K.Text(win, 12, "dim"); win.week:SetPoint("TOPRIGHT", -16, -44)
  win.why = K.Text(win, 15, "text"); win.why:SetPoint("CENTER", 0, 20); win.why:SetWidth(600); win.why:SetJustifyH("CENTER"); win.why:Hide()
  local pos = J.DB().pos
  if type(pos) == "table" and pos[1] then win:ClearAllPoints(); pcall(win.SetPoint, win, pos[1], UIParent, pos[2], pos[3], pos[4]) end
  if UISpecialFrames then tinsert(UISpecialFrames, "DBBuilderWindow") end
  win:SetScript("OnShow", function() W.Paint() end)
end
function W.Paint()
  if not win or not win:IsShown() then return end
  local ok, why = J.Load()
  win.why:SetShown(not ok); win.why:SetText(why or "")
  for i, name in ipairs(TABS) do local b = win.tabs[i]; b.t:Color(name == W.tab and "text" or "dim"); b.u:SetShown(name == W.tab) end
  for _, p in pairs(win.pages or {}) do p:Hide() end
  if not ok then return end
  win.pages = win.pages or {}
  local p = win.pages[W.tab]
  if not p then
    p = CreateFrame("Frame", nil, win); p:SetPoint("TOPLEFT", 2, -TOP); p:SetPoint("BOTTOMRIGHT", -2, 2)
    pages[W.tab](p); win.pages[W.tab] = p
  end
  p:Show()
  local n, since = 0, B.Now() - 7 * 86400
  for _, f in pairs(J.DB().finds) do if (f.t or 0) >= since then n = n + 1 end end
  win.week:SetText(n > 0 and "You closed |cff40ff59" .. plural(n, "gap", "gaps") .. "|r this week" or "")
  paint[W.tab](p)
end
B.Paint = W.Paint
function B.Toggle(tab)
  if not win then build() end
  if tab then W.tab = tab; win:Show(); W.Paint() elseif win:IsShown() then win:Hide() else win:Show() end
end
