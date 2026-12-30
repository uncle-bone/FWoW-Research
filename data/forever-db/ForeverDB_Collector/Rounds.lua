-- What trainers teach, and how fast rares are back (2026-12-29, for DB-Builder's jobs, but noted for everybody):
--   trn[npc]   = { t = time, s = { ["Name"] / ["Name (Rank 2)"] = { copper, level, skill, skill needed } } } the whole list of a trainer
--                you opened (English clients: the database keeps these by their English names)
--   rback[npc] = { hi, n } a rare you killed was seen alive again after hi seconds at the latest (the shortest of n times). Only the
--                same layer counts (its zone id is part of a creature's id), at most a day. When exactly it came back nobody can say.
-- And the news for DB-Builder: C.Listen(fn) -> fn("kill" / "vend" / "trn" / "back", npc id, more)
local C = rawget(_G, "DBCollector")
if not C or not CreateFrame then return end
local R = {}
C.Rounds = R
local DAY, SOON = 86400, 60
local function secret(v) return issecretvalue and issecretvalue(v) or false end
local function clean(v) if v == nil or secret(v) then return nil end return v end
local function now() return GetServerTime and GetServerTime() or time and time() or 0 end

local ears = {}
function C.Listen(fn) if type(fn) == "function" then ears[#ears + 1] = fn end end
function C.Tell(what, id, more) for _, fn in ipairs(ears) do pcall(fn, what, id, more) end end

-- "Creature-0-server-instance-zone-id-spawn" -> npc, the layer it stands in, the very creature
local function parts(guid)
  guid = clean(guid)
  if type(guid) ~= "string" then return nil end
  local typ, a, server, inst, zone, id = strsplit("-", guid)
  if typ ~= "Creature" and typ ~= "Vehicle" then return nil end
  return tonumber(id), table.concat({ a or "", server or "", inst or "", zone or "" }, "-"), guid
end
local function isRare(npc)
  local f = rawget(_G, "ForeverDB")
  return type(f) == "table" and type(f.rarenpc) == "table" and f.rarenpc[npc] ~= nil
end

local H = {}
-- your own kills and your group's: the game tells who did it only for you and your pet, that is enough here
function H.PARTY_KILL(attacker, target)
  attacker = clean(attacker)
  local me, pet = UnitGUID and clean(UnitGUID("player")), UnitGUID and clean(UnitGUID("pet"))
  if type(attacker) ~= "string" or attacker ~= me and attacker ~= pet or not C:Enabled() then return end
  local npc, layer, guid = parts(target)
  if not npc then return end
  C.Tell("kill", npc)
  if isRare(npc) then C.Data().rkill[npc] = { t = now(), l = layer, g = guid } end
end
local function look(unit)
  if not C:Enabled() or not UnitGUID then return end
  local npc, layer, guid = parts(UnitGUID(unit))
  if not npc then return end
  local d = C.Data()
  local k = type(d.rkill) == "table" and d.rkill[npc]
  if not k or clean(UnitIsDead and UnitIsDead(unit)) ~= false then return end
  if k.g == guid or k.l ~= layer then return end
  local gone = now() - (tonumber(k.t) or 0)
  d.rkill[npc] = nil
  if gone < SOON or gone > DAY then return end
  local e = d.rback[npc] or { n = 0 }
  e.hi, e.n = e.hi and math.min(e.hi, gone) or gone, e.n + 1
  d.rback[npc] = e
  C.Tell("back", npc, gone)
end
H.PLAYER_TARGET_CHANGED = function() look("target") end
H.UPDATE_MOUSEOVER_UNIT = function() look("mouseover") end
H.NAME_PLATE_UNIT_ADDED = function(unit) look(unit) end

-- ---- trainers
local function english() local l = GetLocale and clean(GetLocale()) return l == "enUS" or l == "enGB" end
R.English = english
local STATES, quiet = { available = true, unavailable = true, used = true }, 0
local function read()
  if not C:Enabled() or not GetNumTrainerServices or not UnitGUID then return end
  local npc = parts(UnitGUID("npc"))
  if not npc then return end
  local back = {}
  if GetTrainerServiceTypeFilter and SetTrainerServiceTypeFilter then
    for k in pairs(STATES) do
      local ok, v = pcall(GetTrainerServiceTypeFilter, k)
      if ok and not v then back[#back + 1] = k; pcall(SetTrainerServiceTypeFilter, k, true) end
    end
  end
  local list, n, whole = {}, 0, true
  local okN, count = pcall(GetNumTrainerServices)
  for i = 1, okN and tonumber(clean(count)) or 0 do
    local ok, name, sub, cat = pcall(GetTrainerServiceInfo, i)
    name, sub, cat = ok and clean(name) or nil, clean(sub), clean(cat)
    if STATES[sub] then cat, sub = sub, nil end                  -- (this client: name, state; others: name, rank, state)
    if type(name) == "string" and name ~= "" and cat ~= "header" and sub ~= "header" then
      local function get(fn, k) if not fn then return nil end local r = { pcall(fn, i) } return r[1] and clean(r[k or 2]) or nil end
      local cost, lvl = get(GetTrainerServiceCost), get(GetTrainerServiceLevelReq)
      local skill, need = get(GetTrainerServiceSkillReq), get(GetTrainerServiceSkillReq, 3)
      if type(cost) == "number" then
        list[name .. (type(sub) == "string" and sub ~= "" and " (" .. sub .. ")" or "")] = { cost, type(lvl) == "number" and lvl or false, type(skill) == "string" and skill or false, type(need) == "number" and need or false }
        n = n + 1
      else whole = false end
    end
  end
  for _, k in ipairs(back) do pcall(SetTrainerServiceTypeFilter, k, false) end
  if #back > 0 then quiet = GetTime() + 0.5 end                  -- (our own filters update the list)
  if n == 0 or not english() then return end
  C.Data().trn[npc] = { t = now(), s = list }
  if whole then C.Tell("trn", npc, n) end
end
local pending
local function soon(s) if C_Timer and C_Timer.After then C_Timer.After(s, function() pcall(read) end) else pcall(read) end end
H.TRAINER_SHOW = function() soon(0.4); soon(1.6) end
H.TRAINER_UPDATE = function()
  if GetTime() < quiet or pending then return end
  pending = true
  if C_Timer and C_Timer.After then C_Timer.After(0.6, function() pending = nil pcall(read) end) else pending = nil end
end
-- a shop is read once every item of it had arrived from the server, and what was new about it is written down (DBCollector.lua; with
-- Questicus or Command Center recording, theirs is written from the same items)
local function shop(npc, try)
  if not UnitGUID or parts(UnitGUID("npc")) ~= npc or not C:Enabled() then return end
  local n = GetMerchantNumItems and tonumber(clean(GetMerchantNumItems())) or 0
  local all = n > 0
  for i = 1, n do if not (GetMerchantItemLink and clean(GetMerchantItemLink(i))) then all = false break end end
  local core = C.CoreOn and C.CoreOn()
  if all and core and C.ReadShop then pcall(C.ReadShop) end        -- (the first look skipped what hadn't arrived)
  if all and (not core or C.Data().vend[npc]) then C.Tell("vend", npc) return end
  if try < 5 then C_Timer.After(1, function() shop(npc, try + 1) end) end
end
H.MERCHANT_SHOW = function()
  local npc = UnitGUID and parts(UnitGUID("npc"))
  if npc and C_Timer and C_Timer.After then C_Timer.After(0.8, function() shop(npc, 1) end) end
end
local f = CreateFrame("Frame")
for ev in pairs(H) do pcall(f.RegisterEvent, f, ev) end
f:SetScript("OnEvent", function(_, ev, ...) local ok, err = pcall(H[ev], ...) if not ok then R.lastError = tostring(err) end end)
