-- DBBuilder and ForeverDB_Collector/Rounds.lua in a mock of the game: every page paints, jobs fit the player and tick off only on what the game showed
local T, NOW, timers, frames, fails, printed = 1000, 1798400000, {}, {}, 0, {}
local function check(n, ok, x) print((ok and "ok   " or "FAIL ") .. n .. ((not ok and x ~= nil) and ("  " .. tostring(x)) or "")) if not ok then fails = fails + 1 end end
function GetTime() return T end
function GetServerTime() return NOW end
time, date = function() return NOW end, os.date
C_Timer = { After = function(d, fn) timers[#timers + 1] = { T + d, fn } end }
local function advance(dt)
  local to = T + dt
  while true do
    local bi
    for i, t in ipairs(timers) do if t[1] <= to and (not bi or t[1] < timers[bi][1]) then bi = i end end
    if not bi then break end
    local t = table.remove(timers, bi); NOW = NOW + math.floor(math.max(0, t[1] - T)); T = math.max(T, t[1]); t[2]()
  end
  NOW = NOW + math.floor(to - T); T = to
end
-- frames: only methods the game has; another one is an error
local METHODS = {}
for m in ([[SetSize SetWidth SetHeight SetPoint ClearAllPoints SetAllPoints SetFrameStrata SetFrameLevel EnableMouse SetMovable SetClampedToScreen RegisterForDrag RegisterForClicks StartMoving
  StopMovingOrSizing SetScale SetScrollChild EnableMouseWheel SetHitRectInsets SetChecked SetEnabled SetAutoFocus SetTextInsets ClearFocus SetFocus HighlightText SetClipsChildren SetDrawLayer
  SetTexture SetVertexColor SetTexCoord SetTextureSliceMargins SetTextureSliceMode SetJustifyH SetShadowOffset SetShadowColor SetTextColor SetWordWrap SetSpacing SetAlpha SetHighlightTexture]]):gmatch("%S+") do METHODS[m] = function() end end
local function obj(kind)
  local o = { shown = true, ev = {}, sc = {}, kids = {} }
  local m = setmetatable({
    CreateTexture = function(s) local t = obj("tex") s.kids[#s.kids + 1] = t return t end, CreateFontString = function(s) local t = obj("fs") s.kids[#s.kids + 1] = t return t end,
    Show = function(s) local was = s.shown s.shown = true if not was and s.sc.OnShow then s.sc.OnShow(s) end end, Hide = function(s) s.shown = false end, SetShown = function(s, v) assert(type(v) == "boolean", "SetShown wants true or false") if v then s:Show() else s:Hide() end end,
    IsShown = function(s) return s.shown end, SetScript = function(s, e, fn) s.sc[e] = fn end, RegisterEvent = function(s, e) s.ev[e] = true end, RegisterUnitEvent = function(s, e) s.ev[e] = true end,
    SetText = function(s, t) assert(t == nil or type(t) == "string" or type(t) == "number", "SetText " .. type(t)) s.text = t ~= nil and tostring(t) or nil end, GetText = function(s) return s.text end,
    SetFont = function(s, f, n) assert(type(f) == "string" and type(n) == "number") s.font = true end, GetStringWidth = function(s) assert(s.font) return #(s.text or "") * 7 end, IsEnabled = function() return true end,
    GetWidth = function() return 400 end, GetHeight = function() return 300 end, GetFrameLevel = function() return 5 end, GetEffectiveScale = function() return 1 end, GetCenter = function() return 0, 0 end,
    GetPoint = function() return "CENTER", nil, "CENTER", 0, 0 end, GetVerticalScroll = function(s) return s.vs or 0 end, SetVerticalScroll = function(s, v) s.vs = v end,
  }, { __index = METHODS })
  return setmetatable(o, { __index = function(_, k) return m[k] end })
end
UIParent, Minimap = obj("frame"), obj("frame")
GameTooltip = setmetatable({}, { __index = function() return function() end end })
function CreateFrame(kind, name, parent) local f = obj("frame") f.kind = kind frames[#frames + 1] = f if name then _G[name] = f end if parent then parent.kids[#parent.kids + 1] = f end return f end
local function fire(ev, ...) for i = 1, #frames do local f = frames[i] if f.ev[ev] and f.sc.OnEvent then f.sc.OnEvent(f, ev, ...) end end end
DEFAULT_CHAT_FRAME = { AddMessage = function(_, s) printed[#printed + 1] = s end }
SlashCmdList, UISpecialFrames, tinsert, STANDARD_TEXT_FONT = {}, {}, table.insert, "f"
function strsplit(sep, s) local o = {} for p in (s .. sep):gmatch("(.-)" .. sep) do o[#o + 1] = p end return unpack(o) end
local secretv = setmetatable({}, { __eq = function() error("secret compared") end })
function issecretvalue(v) return rawequal(v, secretv) end
local units, target = { player = "Player-1-1", pet = nil }, nil
function UnitGUID(u) return units[u] end
local dead = false
function UnitIsDead() return dead end
function UnitFactionGroup() return "Horde" end
function UnitLevel() return 55 end
function UnitClass() return "Rogue", "ROGUE" end
local locale = "enUS"
function GetLocale() return locale end
local map, px, py = 1422, 0.27, 0.55
C_Map = { GetBestMapForUnit = function() return map end, GetPlayerMapPosition = function() return { GetXY = function() return px, py end } end, GetMapInfo = function(m) return { name = "Zone " .. m, parentMapID = m == 9999 and 1422 or 0 } end,
  GetWorldPosFromMapPos = function(_, v) return 0, { x = -v.y * 2866, y = -v.x * 4300 } end, GetMapArtLayers = function() return { { layerWidth = 1002, layerHeight = 668, tileWidth = 256, tileHeight = 256 } } end, GetMapArtLayerTextures = function() return { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 } end }
function CreateVector2D(x, y) return { x = x, y = y } end
local logging = true
local asked = {}
function LoggingCombat() table.insert(asked, 1, T) if asked[6] and T - asked[6] < 10 then return nil end return logging end   -- (nil when asked too often, as the game does)
local known = { [2149] = true }
function IsPlayerSpell(s) return known[s] or false end
C_Spell = { GetSpellName = function(s) return "Spell " .. s end }
local collected, on = {}, true
DBCollectorData = {}
DBCollector = { Enabled = function() return on end, Data = function() local d = DBCollectorData for _, k in ipairs({ "trn", "rback", "rkill", "skup", "vend" }) do d[k] = d[k] or {} end return d end, Skills = { Skill = function(l) if l == 165 then return 50, 75 end end } }
local npc = { [1] = { "Shop H", nil, 50, 50, 0 }, [2] = { "Shop A", nil, 50, 50, 0 }, [3] = { "Rogue Teacher", "Rogue Trainer", 60, 60, 0 }, [4] = { "Mage Teacher", "Mage Trainer", 60, 60, 0 }, [5] = { "Wolf", nil, 53, 54, 0 }, [6] = { "Big Rare", nil, 57, 57, 2 },
  [7] = { "Too High", nil, 62, 62, 0 }, [8] = { "Guard", nil, 50, 50, 0 }, [9] = { "World Boss", nil, 58, 58, 3 }, [77] = { "Lost One", nil, 5, 5, 0 } }
ForeverDB = { npc = npc, nfac = { [1] = "H", [2] = "A", [3] = "AH", [4] = "H", [8] = "H" }, quest = { [60] = { "Lost", 50, 48 }, [61] = { "Alliance only", 50, 48 }, [62] = { "Later", 60, 58 } }, qflag = { [61] = "A" }, gaps = { q60 = "e", c77 = "s" }, obj = {}, item = { [2302] = { "Boots" } },
  rarenpc = { [6] = {} }, recipe = { [2149] = { s = 165, m = 2302, r = 70 }, [2150] = { s = 165, m = 2302, r = 40 }, [2151] = { s = 165, r = 70 } }, skillup = { r2149 = { [50] = { 10, 3 }, [30] = { 99, 9 } } }, nhp = { [5] = {} }, umap = {},
  spm = { c5 = { [1422] = { 470, 410, 300, 560 } } },
  todo = { [0] = { { "c77", "g", "s" } }, [1422] = { { "c1", "v", 266, 552, 1 }, { "c2", "v", 430, 842, 1 }, { "c3", "t", 100, 100, 1 }, { "c4", "t", 100, 110, 1 }, { "c5", "e", 470, 410, 41 }, { "c6", "re", 460, 520, 2 }, { "c7", "e", 1, 1, 1 }, { "c8", "e", 1, 1, 1 }, { "c9", "re", 1, 1, 1 }, { "q60", "g", 500, 500, 1 }, { "q61", "g", 500, 500, 1 }, { "q62", "g", 5, 5, 1 } },
    [1428] = { { "c5", "e", 470, 410, 41 } } } }
dofile("ForeverDB_Collector/Rounds.lua")
local led, stopped = nil, nil
EverArrow = { SetTarget = function(_, t) led = t return true end, ClearTarget = function() led = nil end, RegisterCallback = function(_, e, fn) if e == "STOPPED" then stopped = fn end end }
local B = {}
for _, f in ipairs({ "Kit", "Sync", "Jobs", "Lead", "Window", "Card" }) do assert(loadfile("DBBuilder/" .. f .. ".lua"))("DBBuilder", B) end
local J, L, W = B.J, B.L, B.W
DBCollectorSync, DBCollectorSyncLogs = NOW, 1
fire("PLAYER_LOGIN")
local function ids(l) local o = {} for _, j in ipairs(l) do o[#o + 1] = j.id end table.sort(o) return table.concat(o, " ") end
check("loads", J.Load())
check("jobs: your side, your class, your level, no guards, no world boss, no quest of the others", ids(J.Zone(1422)) == "e:5 e:6 g:q60 r:6 t:3 v:1", ids(J.Zone(1422)))
DBCollectorSyncLogs = nil; check("enemy jobs only where the combat log is read", ids(J.Zone(1422)) == "g:q60 r:6 t:3 v:1", ids(J.Zone(1422))); DBCollectorSyncLogs = 1
local c, by = J.Counts(); check("counts: a creature on two maps is one job", c.e == 2 and c.v == 1 and c.t == 1 and c.r == 1 and c.g == 2 and by[1422] == 6 and by[1428] == 1, c.e .. " " .. tostring(by[1422]))
SlashCmdList.DBBUILDER("")
local function tour(name)
  local ok, err = true, nil
  for _, t in ipairs({ "Jobs", "Round trip", "Map", "Tests", "My finds" }) do ok, err = pcall(B.Toggle, t) if not ok then break end end
  check("every page paints " .. name, ok, err)
end
tour("(fresh)")
W.tab = "Jobs"
for _, k in ipairs({ "here", "v", "t", "r", "e", "g", "s" }) do W.kind = k local ok, err = pcall(W.Paint) check("list " .. k, ok, err) for _, j in ipairs((W.JobsList())) do W.job = j ok, err = pcall(W.Paint) if not ok then check("details " .. j.id, false, err) end end end
check("crafts: known, not grey, tries near your skill", ids(J.Crafts()) == "s:2149" and J.Crafts()[1].have == 10, ids(J.Crafts()))
-- a shop, a trainer
local function guid(id, n, zone) return "Creature-0-1-0-" .. (zone or 7) .. "-" .. id .. "-" .. n end
units.npc = guid(1, "A")
function GetMerchantNumItems() return 3 end
local loaded = false
function GetMerchantItemLink(i) return loaded and "item:" .. i or nil end
DBCollector.CoreOn = function() return true end
fire("MERCHANT_SHOW"); check("a shop isn't done before its window was read", not J.Done("v:1")); advance(1)
check("a shop whose items haven't loaded isn't done", not J.Done("v:1")); loaded = true; advance(1); check("nor one the collector wrote nothing about", not J.Done("v:1")); local reads = 0; DBCollector.ReadShop = function() reads = reads + 1; DBCollector.Data().vend[1] = { t = 1 } end; advance(1)
check("a shop: read once more when all is there, then done", reads == 1); check("a shop: done once read", J.Done("v:1") and DBBuilderCard:IsShown() and DBBuilderCard.head.text == "Collected"); advance(5)
units.npc = guid(2, "A"); fire("MERCHANT_SHOW"); advance(1); units.npc = guid(8, "A"); fire("MERCHANT_SHOW"); advance(1)
check("a shop the database has is no find", not J.Done("v:8"))
local filters = { available = 1, unavailable = nil, used = nil }
function GetTrainerServiceTypeFilter(k) return filters[k] end
function SetTrainerServiceTypeFilter(k, v) filters[k] = v ~= 0 and v or nil end
local serv = { { "Backstab", "available", 100, 4 }, { "Ambush", "unavailable", 200, 18, "Lockpicking", 20 } }
function GetNumTrainerServices() return filters.unavailable and #serv or 1 end
function GetTrainerServiceInfo(i) return serv[i][1], serv[i][2] end
function GetTrainerServiceCost(i) return serv[i][3] end
function GetTrainerServiceLevelReq(i) return serv[i][4] end
function GetTrainerServiceSkillReq(i) return serv[i][5], serv[i][6], true end
units.npc = guid(3, "A"); fire("TRAINER_SHOW"); advance(3)
local t = DBCollectorData.trn[3]
check("a trainer: the whole list, filters put back", t and t.s.Backstab[1] == 100 and t.s.Ambush[2] == 18 and t.s.Ambush[3] == "Lockpicking" and t.s.Ambush[4] == 20 and J.Done("t:3") and filters.unavailable == nil)
-- every rank of a spell, and which spell it is (R-28)
do
  check("a trainer: every line read, marked whole; no standing told, none noted", t.w == 1 and t.r == nil and t.s.Backstab[5] == nil)
  local keep, ids_, names_, ranks_ = serv, { 11, 12, 13, 14, 15, 16 }, { [11] = "Heal", [12] = "Heal", [13] = "Heal", [14] = "Other", [15] = "Smith", [16] = "Bolt" }, { [11] = "Rank 1", [12] = "Rank 2", [15] = "Apprentice", [16] = "Rank 1" }
  serv = { { "Heal", "used", 90, 0 }, { "Heal", "available", 900, 12 }, { "Heal", "unavailable", 9000, 20 }, { "Wrong", "available", 5, 5 }, { "Smith", "available", 10, 1 }, { "Bolt", "available", 50, 4 } }
  C_TooltipInfo = { GetTrainerService = function(i) return { type = i == 6 and 0 or 1, id = ids_[i] } end }
  C_Spell.GetSpellName = function(id) return names_[id] end
  C_Spell.GetSpellSubtext = function(id) return ranks_[id] or "" end
  UnitReaction = function(a, b) return a == "npc" and b == "player" and 6 or 4 end
  DBCollectorData.trn[3] = { t = 1, s = { ["Heal (Rank 1)"] = { 100, 6, false, false, 11 }, Heal = { 9000, 54, false, false } } }
  fire("TRAINER_SHOW"); advance(3); local e = DBCollectorData.trn[3]; local s = e.s
  check("ranks: each its own line, with its spell; a level told before stays when the game says 0", s["Heal (Rank 1)"][5] == 11 and s["Heal (Rank 1)"][2] == 6 and s["Heal (Rank 1)"][1] == 90 and s["Heal (Rank 2)"][5] == 12 and s.Heal[5] == 13 and s.Heal[2] == 20 and e.w == 1 and e.r == 6)
  check("ranks: no spell when the tooltip names another one or isn't a spell's; a profession's rank isn't added", s.Wrong and s.Wrong[5] == nil and s.Smith and s.Smith[5] == 15 and s.Bolt and s.Bolt[5] == nil)
  C_TooltipInfo = nil; serv = { { "Heal", "available", 90, 6 }, { "Heal", "available", 900, 12 } }; DBCollectorData.trn = {}; fire("TRAINER_SHOW"); advance(3); s = DBCollectorData.trn[3].s
  check("ranks: without tooltips two of a name are kept apart by level", s.Heal[2] == 6 and s["Heal (Level 12)"][1] == 900 and DBCollectorData.trn[3].w == 1)
  serv[3] = { "Heal", "available", 950, 12 }; fire("TRAINER_SHOW"); advance(3); check("ranks: what can't be told apart isn't a whole list", DBCollectorData.trn[3].w == nil and DBCollectorData.trn[3].s["Heal (Level 12)"][1] == 900)
  serv = keep; UnitReaction = nil
end
locale = "deDE"; DBCollectorData.trn = {}; fire("TRAINER_SHOW"); advance(3); check("a trainer in another language isn't written down, and is no job there", next(DBCollectorData.trn) == nil and not J.Fits("c3", "t")); locale = "enUS"
-- leading, fights
local wolf; for _, j in ipairs(J.Zone(1422)) do if j.id == "e:5" then wolf = j end end
L.Lead(wolf); check("EverArrow leads to the nearest known spot", led and math.abs(led.x - 0.3) < 1e-9 and led.key == "c5" and led.what == "kill" and DBBuilderCard:IsShown(), led and led.x)
local function kill(id, n, zone, who) fire("PARTY_KILL", who or "Player-1-1", guid(id, n, zone)) end
logging = false; advance(13); kill(5, "a"); check("a fight without the combat log doesn't count, and says so once", J.Fought(5) == 0 and printed[#printed]:find("combatlog")); logging = true; advance(5)
kill(5, "b", 7, "Player-1-2"); kill(5, "x", 7, secretv); check("somebody else's kill doesn't count", J.Fought(5) == 0)
for i = 1, 4 do kill(5, "k" .. i); advance(1) end
check("four fights: not done yet", J.Fought(5) == 4 and not J.Done("e:5")); kill(5, "k5"); check("five: collected", J.Done("e:5")); advance(4); check("and the arrow lets go", led == nil and L.Now() == nil)
-- a rare
kill(6, "r1"); check("a rare: killed isn't timed", not J.Done("r:6") and DBBuilderDB.killed[6])
units.target = guid(6, "r1"); dead = true; fire("PLAYER_TARGET_CHANGED"); dead = false; fire("PLAYER_TARGET_CHANGED"); check("its own corpse is no other one", not J.Done("r:6"))
advance(600); units.target = guid(6, "r2", 8); fire("PLAYER_TARGET_CHANGED"); check("another layer's doesn't count", not J.Done("r:6"))
units.target = secretv; fire("PLAYER_TARGET_CHANGED"); units.target = guid(6, "r2"); fire("PLAYER_TARGET_CHANGED")
check("seen alive again: back within that time", J.Done("r:6") and DBCollectorData.rback[6].hi >= 595 and DBCollectorData.rback[6].hi < 640 and DBCollectorData.rback[6].n == 1, DBCollectorData.rback[6] and DBCollectorData.rback[6].hi)
-- a quest
function GetQuestID() return 60 end
units.npc = guid(77, "Q"); fire("TRAINER_SHOW"); check("a giver without a place was met at his trade", J.Done("g:c77")); fire("QUEST_DETAIL"); check("a quest gap: the first window doesn't say who takes it back", not J.Done("g:q60")); 
units.npc = "Player-1-9"; fire("QUEST_COMPLETE"); check("nor does another player", not J.Done("g:q60")); units.npc = guid(77, "Q"); on = false; fire("QUEST_COMPLETE"); check("nor anything while the collector is off", not J.Done("g:q60")); on = true
fire("QUEST_COMPLETE"); check("closed with its last window, at a creature", J.Done("g:q60"))
ForeverDB.gaps.q62 = "ge"; J.ResetWanted(); table.insert(ForeverDB.todo[0], { "q62", "g", "ge" }); GetQuestID = function() return 62 end; fire("QUEST_COMPLETE"); check("two things missing: both must have shown", not J.Done("g:q62")); fire("QUEST_DETAIL"); check("both shown, also without a known place", J.Done("g:q62"))
check("a missing name is no job", not J.CanClose("i5", "n") and not J.CanClose("o5", "ns") and J.CanClose("c5", "s"))
J.DB().killed[6] = NOW - 90000; check("a kill older than a day is forgotten", J.Killed(6) == nil); DBCollectorData.vend = {}
-- a round trip
DBBuilderDB.finds, DBBuilderDB.killed = {}, {}; J.Recount(); led = nil
W.tab, W.plan = "Round trip", nil; W.Paint(); local plan, mins = W.plan, W.planTime
check("a trip: the nearest first, within the time", plan and #plan >= 3 and plan[1].id == "v:1" and mins <= 30, plan and #plan)
local _, short = L.Plan(1422, J.Zone(1422), 0.4); check("too little time: no stops", short == 0)
L.Start(plan); check("it leads to the first stop", led and led.spot == "v:1" and L.at == 1)
DBCollector.Data().vend[1] = { t = 1 }; units.npc = guid(1, "A"); fire("MERCHANT_SHOW"); advance(5); check("done: on to the next", L.at == 2 and led.spot == plan[2].id, L.at)
while L.trip and L.trip[L.at].id ~= "r:6" do L.Next() end
local n = L.trip and #L.trip; kill(6, "q1"); check("a killed rare comes again at the end", L.trip and (#L.trip == n + 1 and L.trip[#L.trip].id == "r:6" or L.at == n))
tour("(on a trip)")
if stopped then stopped(led or { source = "DB-Builder" }, "you") end; check("you stop the arrow: the trip stops, and EverArrow forgets the place", L.trip == nil and L.Now() == nil and led == nil)
-- finds and logging in
check("a find waits for the sync", J.State("v:1") == "wait"); W.tab = "My finds"; W.Side(); check("the login window", DBBuilderLogin:IsShown() and DBBuilderLogin.steps:IsShown())
DBBuilderLogin.yes.sc.OnClick(DBBuilderLogin.yes); check("asked to log in", DBBuilderDB.login == "yes" and not J.Account() and J.Asking()); DBBuilderSync = { on = false, no = NOW }; check("the app said no: not waiting any more", not J.Asking()); DBBuilderSync = nil
DBBuilderSync = { on = true, nick = "Fatedfr", at = NOW, points = 12, sent = { ["v:1"] = 1 } }; W.Paint(); check("logged in: sent, points", J.Account().nick == "Fatedfr" and J.State("v:1") == "sent" and W.win.pages["My finds"].tiles[3].n.text == "12")
ForeverDB.todo[1422][1][2] = ""; J.ResetWanted(); check("the database has it now", J.State("v:1") == "db"); W.Paint()
W.Side(); check("log out", DBBuilderDB.login == "no")
DBCollectorSync = nil; W.LogIn(); check("without the app: the link", DBBuilderLogin.link:IsShown() and not DBBuilderLogin.steps:IsShown())
-- tests, a database too old, another zone inside this one, nothing around
CCTesterTests = { list = { { id = "a", rev = 1, t = "Test A", s = { "Do it" }, n = "X", m = 5 }, { id = "b", rev = 2, t = "B", closed = true }, { id = "c", rev = 1, t = "C" } } }; CCTesterDB = { mine = { ["c@1"] = {} } }; SlashCmdList.CCTEST = function() end; SLASH_CCTEST1 = "/cctest"
check("open tests only", #W.OpenTests() == 1); tour("(with tests)")
map = 9999; check("inside a house of the zone: the zone's jobs", L.ZoneMap() == 1422); map = nil; check("nowhere", L.ZoneMap() == nil); tour("(no map)"); map = 5; tour("(a map without jobs)"); map = 1422
EverArrow = nil; C_Map.SetUserWaypoint = function() led = "pin" end; UiMapPoint = { CreateFromCoordinates = function() return {} end }; L.Lead(wolf); check("without EverArrow: the game's own pin", led == "pin")
check("no errors swallowed", J.lastError == nil and DBCollector.Rounds.lastError == nil, J.lastError or DBCollector.Rounds.lastError)
print(fails == 0 and "ALL OK" or (fails .. " FAILED")); os.exit(fails == 0 and 0 or 1)
