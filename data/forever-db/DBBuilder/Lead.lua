-- Leading: one job, or a round trip of several. EverArrow shows the way; without it the game's own map pin.
local _, B = ...
local J = B.J
local L = {}
B.L = L
local SOURCE = "DB-Builder"
-- minutes a stop takes besides the walk (for the trip's length only: a rough guide, shown as "about")
local STAY = { v = 0.5, t = 0.5, r = 2, e = 4, g = 0.5 }
local WHAT = { v = "buy", t = "talk", r = "kill", e = "kill", g = "talk" }
L.trip, L.at = nil, 0                         -- trip = { job, ... }, at = the stop you are on

local function here()
  local ok, m = pcall(C_Map and C_Map.GetBestMapForUnit or function() end, "player")
  m = ok and B.Clean(m) or nil
  if not m then return nil end
  local okP, p = pcall(C_Map.GetPlayerMapPosition, m, "player")
  if not okP or not p or not p.GetXY then return m end
  local x, y = p:GetXY()
  x, y = B.Clean(x), B.Clean(y)
  if not x or not y then return m end
  return m, x * 1000, y * 1000
end
L.Here = here
-- your map, or the nearest one around it that has jobs
function L.ZoneMap()
  local m = here()
  local D = J.D
  for _ = 1, 6 do
    if not m then return nil end
    if D and D.todo[m] then return m end
    local ok, i = pcall(C_Map.GetMapInfo, m)
    m = ok and type(i) == "table" and i.parentMapID or nil
    if m == 0 then m = nil end
  end
end
function L.MapName(m) local ok, i = pcall(C_Map and C_Map.GetMapInfo or function() end, m) return ok and type(i) == "table" and B.Clean(i.name) or J.D and J.D.umap and J.D.umap[m] and J.D.umap[m][1] or tostring(m) end
-- the known spot of this job nearest to you
local function spot(job)
  local s = J.D and type(J.D.spm) == "table" and J.D.spm[job.key] and J.D.spm[job.key][job.map]
  local m, x, y = here()
  if job.key:sub(1, 1) ~= "c" or type(s) ~= "table" or m ~= job.map or not x then return job.x, job.y end
  local bx, by, best
  for i = 1, #s - 1, 2 do
    local d = (s[i] - x) ^ 2 + ((s[i + 1] - y) / 1.5) ^ 2
    if not best or d < best then best, bx, by = d, s[i], s[i + 1] end
  end
  return bx or job.x, by or job.y
end
local pinned                                  -- (the game's own map pin is ours)
local function clear()
  local E = rawget(_G, "EverArrow")
  if type(E) == "table" and E.ClearTarget then pcall(E.ClearTarget, E, SOURCE) end
  if pinned then
    local p = pinned
    pinned = nil
    pcall(function()                           -- (only while it is still ours: you may have set your own since)
      local w = C_Map.GetUserWaypoint()
      if w and w.uiMapID == p[1] and math.abs(w.position.x - p[2]) < 0.0005 and math.abs(w.position.y - p[3]) < 0.0005 then C_Map.ClearUserWaypoint() end
    end)
  end
  L.job = nil
end
-- (news come in bunches, every kill is one: the window is painted once for them all)
local waiting
local function changed() if B.Paint then B.Paint() end if B.Card then B.Card.Paint() end end
local function soon()
  if B.Card then B.Card.Paint() end
  if waiting then return end
  waiting = true
  B.After(0.5, function() waiting = nil if B.Paint then B.Paint() end end)
end
L.Changed = changed
local function go(job)
  if not job.map or not job.x then B.Print("Nobody knows where that is: that is what's missing.") return false end
  local x, y = spot(job)
  local E, ok, why = rawget(_G, "EverArrow"), false, nil
  if type(E) == "table" and E.SetTarget then
    local good, a, b = pcall(E.SetTarget, E, { source = SOURCE, map = job.map, x = x / 1000, y = y / 1000, title = job.title, key = job.npc and "c" .. job.npc or nil,
      npcName = job.npc and job.title or nil, what = WHAT[job.kind], stay = true, quiet = true, spot = job.id })
    ok, why = good and a, good and b or a
  end
  if not ok then
    if C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates and (not C_Map.CanSetUserWaypointOnMap or C_Map.CanSetUserWaypointOnMap(job.map)) then
      ok = pcall(function() C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(job.map, x / 1000, y / 1000)) if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end end)
      pinned = ok and { job.map, x / 1000, y / 1000 } or nil
    end
    if not ok then B.Print("No way there: " .. tostring(why or "EverArrow isn't installed") .. ".") return false end
  end
  L.job = job
  return true
end
function L.Lead(job) L.trip, L.at = nil, 0; if go(job) then if B.Card then B.Card.Show() end end changed() end
function L.Stop() L.trip, L.at = nil, 0; clear(); changed() end
function L.Now() return L.job end
function L.Next()
  if not L.trip then clear(); changed() return end
  while L.at < #L.trip do
    L.at = L.at + 1
    local j = L.trip[L.at]
    if not J.Done(j.id) and go(j) then changed() return end
  end
  B.Print("Round trip done.")
  L.trip, L.at = nil, 0
  clear(); changed()
end

-- a round trip through these jobs: always the nearest next, as many as fit into the minutes
function L.Plan(map, jobs, minutes)
  local left, out, total = {}, {}, 0
  for _, j in ipairs(jobs) do if j.map == map and j.x and not J.Done(j.id) then left[#left + 1] = j end end
  local m, x, y = here()
  if m ~= map or not x then x, y = left[1] and left[1].x or 500, left[1] and left[1].y or 500 end
  -- how many yards a map is wide (the game says it); 7 yards a second on foot
  local wide, high
  pcall(function()
    local _, a = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(0, 0))
    local _, b = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(1, 1))
    wide, high = math.abs(a.y - b.y), math.abs(a.x - b.x)
  end)
  if not wide or wide <= 0 or not high or high <= 0 then return nil end
  while #left > 0 do
    local bi, bd
    for i, j in ipairs(left) do
      local d = math.sqrt(((j.x - x) / 1000 * wide) ^ 2 + ((j.y - y) / 1000 * high) ^ 2)
      if not bd or d < bd then bi, bd = i, d end
    end
    local j = table.remove(left, bi)
    local cost = bd / 7 / 60 + (STAY[j.kind] or 1)
    if total + cost > minutes then break end
    total = total + cost
    out[#out + 1] = j
    x, y = j.x, j.y
  end
  return out, total
end
function L.Start(trip)
  if not trip or #trip == 0 then return end
  -- (a list of its own: stops can be dropped or come again)
  L.trip, L.at = {}, 0
  for i, j in ipairs(trip) do L.trip[i] = j end
  if B.Card then B.Card.Show() end
  L.Next()
end

local told
J.On(function(what, id)
  local j = L.job
  if what == "nolog" and not told and J.LogsRead() then
    told = true
    B.Print("The combat log is off, so this fight doesn't count. Type /combatlog to switch it on.")
  end
  if what == "found" then
    if B.Card then B.Card.Found(id) end
    if j and j.id == id then B.After(3, function() if L.job == j then L.Next() end end) end
  elseif what == "killed" and j and j.id == id and L.trip then
    -- the rare is dead: on with the trip, and past here once more at its end
    L.trip[#L.trip + 1] = j
    for i = #L.trip - 1, 1, -1 do if i > L.at and L.trip[i] == j then table.remove(L.trip, i) end end
    if L.at < #L.trip - 1 then L.Next() else changed() end
    return
  end
  soon()
end)
-- you stopped the arrow yourself: the trip stops too
function B.Login()
  local E = rawget(_G, "EverArrow")
  if type(E) == "table" and E.RegisterCallback then
    pcall(E.RegisterCallback, E, "STOPPED", function(t, why) if why == "you" and type(t) == "table" and t.source == SOURCE then
      L.trip, L.at = nil, 0
      clear(); changed()                      -- (cleared there too, or the same place wouldn't be led to again)
    end end)
  end
  if B.Ready then B.Ready() end
end
