-- minimal WoW mock to exercise DBCollector.lua
local path = arg[1]
local T = 1000
function time() return 1800000000 + math.floor(T) end
function GetTime() return T end
function strsplit(sep, s) local out = {} for p in (s .. sep):gmatch("(.-)%" .. sep) do out[#out + 1] = p end return (table.unpack or unpack)(out) end
local frames = {}
-- widgets: any method exists and does nothing (enough to run the window-building code)
local function widget() return setmetatable({}, { __index = function() return function() end end }) end
UIParent = widget()
local built = {}
function CreateFrame(kind, name) local f = setmetatable({ ev = {} }, { __index = function(_, k)
    if k == "CreateFontString" then return function() return widget() end end
    return function() end end })
  built[#built + 1] = kind .. (name and (":" .. name) or "")
  function f:RegisterEvent(e) self.ev[e] = true end
  function f:UnregisterAllEvents() self.ev = {} end
  function f:SetScript(k, fn) self[k] = fn end
  frames[#frames + 1] = f; return f end
local timers = {}
C_Timer = { After = function(d, fn) timers[#timers + 1] = { T + d, fn } end }
local function advance(dt) T = T + dt
  local i = 1
  while i <= #timers do if timers[i][1] <= T then local fn = timers[i][2]; table.remove(timers, i); fn() else i = i + 1 end end
  for _, f in ipairs(frames) do if f.OnUpdate then for _ = 1, math.floor(dt / 0.5) do f.OnUpdate(f, 0.5) end end end
end
local function fire(ev, ...) for _, f in ipairs(frames) do if f.ev[ev] and f.OnEvent then f.OnEvent(f, ev, ...) end end end
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) print("  [chat] " .. m) end }
StaticPopupDialogs = {}
SLASH_TABLE = {}
SlashCmdList = SLASH_TABLE
local popup
function StaticPopup_Show(n) popup = StaticPopupDialogs[n] end
UNKNOWNOBJECT = "Unknown"
ERR_CHAT_PLAYER_NOT_FOUND_S = "No player named '%s' is currently playing."
function ChatFrame_AddMessageEventFilter() end
function GetBuildInfo() return "1.60.1", "71037" end
function InCombatLockdown() return false end
function IsInGuild() return true end
-- the guild's roster as the game lists it (independent review 2026-12-13: guild members are known from the roster,
-- not from having heard them first)
GUILD = { "Sender-Realm", "Carrier-Realm", "Kay-Realm", "Alice-Realm" }
function GetNumGuildMembers() return #GUILD end
function GetGuildRosterInfo(i) return GUILD[i] end
function IsInGroup() return false end
function IsInRaid() return false end
local units = {}
function UnitExists(u) return units[u] ~= nil end
function UnitIsPlayer() return false end
function UnitGUID(u) return units[u] and units[u].guid end
function UnitName(u) if u == "player" then return ME end return units[u] and units[u].name end
function UnitLevel(u) return units[u] and units[u].lvl end
function UnitClassification(u) return units[u] and units[u].cls or "normal" end
function UnitReaction() return 4 end
function UnitPosition() return 100, 200, 0, 1 end
C_Map = { GetBestMapForUnit = function() return 1411 end,
  GetPlayerMapPosition = function() return { GetXY = function() return POSX or 0.5, 0.25 end } end }
C_Item = { GetItemQualityByID = function() return 1 end }
local sentMsgs = {}
C_ChatInfo = { RegisterAddonMessagePrefix = function() end,
  SendAddonMessage = function(p, t, ch, to) sentMsgs[#sentMsgs + 1] = { p, t, ch, to } end }
local loot = {}
function GetNumLootItems() return #loot end
function GetLootSlotLink(i) return loot[i].link end
function GetLootSlotType(i) return loot[i].money and 2 or 1 end
function GetLootSlotInfo(i) return nil, loot[i].txt end
function GetLootSourceInfo(i) return loot[i].guid, loot[i].qty or 1 end
function GetSpellInfo(id) return id == 8613 and "Skinning" or id == 13262 and "Disenchant" or "Other" end
local bags, targeting = { [0] = { [1] = { itemID = 15253, hyperlink = "|cff1eff00|Hitem:15253::::|h[Beautiful Diamond Gemstone]|h|r" } } }, false
function SpellIsTargeting() return targeting end
local hooks = {}
function hooksecurefunc(t, name, fn) hooks[name] = fn end
C_Container = { GetContainerItemInfo = function(b, sl) return bags[b] and bags[b][sl] end,
  UseContainerItem = function(b, sl) if hooks.UseContainerItem then hooks.UseContainerItem(b, sl) end end }
local merch = {}
function GetMerchantNumItems() return #merch end
function GetMerchantItemLink(i) return merch[i].link end
function GetMerchantItemInfo(i) return nil, nil, merch[i].price, merch[i].stack, -1 end
function CanMerchantRepair() return true end
MerchantFrame = { IsShown = function() return false end }
function GetQuestID() return 50001 end
function GetTitleText() return "Skyborne Welcome" end
function GetNumQuestRewards() return 0 end
function GetNumQuestChoices() return 0 end
local function link(id, name) return "|cffffffff|Hitem:" .. id .. "::::|h[" .. name .. "]|h|r" end
local function cguid(id, n) return "Creature-0-1-2-3-" .. id .. "-" .. n end
local fails = 0
local function check(name, cond) if not cond then fails = fails + 1 end print((cond and "ok   " or "FAIL ") .. name) end

-- ForeverDB knows: npc 6 (Kobold Vermin 1-2), item 25, vendor 54 sells 25 at 100, spot of c6 here
ForeverDB = { npc = { [6] = { "Kobold Vermin", nil, 1, 2, 0 } }, item = { [25] = { "Worn Shortsword", 1 } },
  vp = { [54] = { [25] = { 100, 1 } } }, nsvc = { [54] = "v" }, spm = { c6 = { [1411] = { 500, 250 } } }, qg = {}, qe = {}, quest = {}, rew = {}, obj = {}, spw = {} }

ME = "Sender"
local function load() local chunk = assert(loadfile(path)); chunk("ForeverDB_Collector", {}) end
C_GossipInfo = { SelectOption = function() end }
LOOT_ITEM_PUSHED_SELF = "You receive item: %s."
LOOT_ITEM_PUSHED_SELF_MULTIPLE = "You receive item: %sx%d."
LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
load()
local C = DBCollector
fire("PLAYER_LOGIN"); advance(13)
check("asks on first launch, in its own window", C.dialog and C.dialog.kind == "ask" and DBCollectorData.asked == nil)
check("its window was built without an error", C.windowError == nil and table.concat(built, " "):find("Frame:DBCollectorWindow") and table.concat(built, " "):find("EditBox"))
check("no game pop-up dialog is used (it would taint the game's own)", popup == nil and next(StaticPopupDialogs) == nil)
check("the game's slash-command table is not replaced", SlashCmdList == SLASH_TABLE and type(SlashCmdList.DBCOLLECTOR) == "function")
check("recording on before answering", C:Enabled())
C.dialog.accept(); check("yes keeps it on", C:Enabled() and DBCollectorData.asked)
check("yes: a thank-you with the two ways to help", C.dialog and C.dialog.kind == "thanks"
  and C.dialog.text:find("Thank you") and C.dialog.text:find("In game") and C.dialog.text:find("ForeverDB Sync"))
check("thank-you: GitHub link first, the other button offers CurseForge", C.dialog.link:find("github.com/foreverfraddons/forever%-db") and C.dialog.button2 == "CurseForge link")
C.dialog.cancel()
check("thank-you: second button swaps to the CurseForge link and stays open", C.dialog and C.dialog.link:find("curseforge.com") and C.dialog.button2 == "GitHub link")
C.dialog.accept()
check("thank-you: Done closes it", C.dialog == nil)
C.Command("help"); check("/dbc help shows it again", C.dialog and C.dialog.kind == "thanks"); C.dialog.accept()

-- known npc: nothing recorded; unknown npc recorded
units.target = { guid = cguid(6, "A1"), name = "Kobold Vermin", lvl = 2 }
fire("PLAYER_TARGET_CHANGED")
check("known npc not recorded", DBCollectorData.npc[6] == nil)
units.target = { guid = cguid(777, "A2"), name = "Sea Crawler", lvl = 14, cls = "elite" }
fire("PLAYER_TARGET_CHANGED")
check("new npc recorded", DBCollectorData.npc[777] and DBCollectorData.npc[777][1] == "Sea Crawler" and DBCollectorData.npc[777][4] == 1)

-- loot: counted once per corpse, known item name not stored, new item stored, known spot skipped
loot = { { link = link(25, "Worn Shortsword"), guid = cguid(6, "B1") }, { link = link(9001, "Forever Thing"), guid = cguid(6, "B1") },
  { money = true, txt = "1 Silver 5 Copper", guid = cguid(6, "B1") } }
fire("LOOT_OPENED"); fire("LOOT_CLOSED"); fire("LOOT_OPENED"); fire("LOOT_CLOSED")
local l = DBCollectorData.loot["c:6"]
check("loot counted once", l and l.n == 1 and l.i[25] == 1 and l.i[9001] == 1)
local wk = math.floor(time() / 604800)
check("v8: the same loot in this week's tally (recent drop rates)", DBCollectorData.lootw[wk] and DBCollectorData.lootw[wk]["c:6"].n == 1
  and DBCollectorData.lootw[wk]["c:6"].i[9001] == 1)
check("known item not stored, new one is", DBCollectorData.item[25] == nil and DBCollectorData.item[9001][1] == "Forever Thing")
check("money per kill", DBCollectorData.gold[6].c == 105 and DBCollectorData.gold[6].n == 1)
check("known spot skipped", DBCollectorData.sp["c:6"] == nil)
-- skinning goes to skinl, not loot
fire("UNIT_SPELLCAST_SUCCEEDED", "player", nil, 8613)
loot = { { link = link(2318, "Light Leather"), guid = cguid(6, "B1") } }
fire("LOOT_OPENED"); fire("LOOT_CLOSED")
check("skinning separate", DBCollectorData.skinl[6].n == 1 and DBCollectorData.loot["c:6"].n == 1 and DBCollectorData.loot["c:6"].i[2318] == nil)
-- a picked pocket: apart from kill loot and money, only while its owner is alive (2026-12-29)
do
  local dead, ot, oldDead = false, units.target, UnitIsDead
  UnitIsDead = function() return dead end
  local function pocket(id, n, d2)
    dead = d2 or false
    units.target = { guid = cguid(id, n), name = "Thug", lvl = 9 }
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", nil, 921)
    loot = { { link = link(25, "Worn Shortsword"), guid = cguid(id, n) }, { money = true, txt = "1 Silver 5 Copper", guid = cguid(id, n) } }
    fire("LOOT_OPENED"); fire("LOOT_CLOSED")
  end
  pocket(38, "P1"); pocket(38, "P2"); pocket(38, "P3", true)
  local e, dd = DBCollectorData.pick[38], DBCollectorData
  check("pockets: counted apart, not from the dead", e and e.n == 2 and e.m == 2 and e.c == 210 and e.i[25] == 2 and dd.loot["c:38"] == nil and dd.gold[38] == nil)
  dd.pick[38], units.target, UnitIsDead = nil, ot, oldDead
  advance(10)
end
-- (audit 2026-12-13) a fresh corpse looted right after skinning is kill loot, not skinning
fire("UNIT_SPELLCAST_SUCCEEDED", "player", nil, 8613)
loot = { { link = link(2318, "Light Leather"), guid = cguid(6, "B1") } }
fire("LOOT_OPENED"); fire("LOOT_CLOSED")                       -- (the same corpse again: counted once)
loot = { { link = link(25, "Worn Shortsword"), guid = cguid(8888, "B9") } }
fire("LOOT_OPENED"); fire("LOOT_CLOSED")
check("loot right after a skin is kill loot", DBCollectorData.loot["c:8888"] and DBCollectorData.loot["c:8888"].n == 1 and DBCollectorData.skinl[8888] == nil)
DBCollectorData.loot["c:8888"], DBCollectorData.gold[8888], DBCollectorData.sp["c:8888"] = nil, nil, nil
for k in pairs(DBCollectorData.pend) do if k:find("8888", 1, true) then DBCollectorData.pend[k] = nil end end
advance(10)
-- quest items (2026-12-26): counted over the corpses looted while the item is needed
do
  local log = { { isHeader = true, title = "Elwynn" }, { questID = 60 }, { questID = 61 }, { questID = 62 } }
  local objs = { [60] = { { type = "monster", text = "x", finished = false }, { type = "item", text = "Large Candle: 0/8", finished = false } },
    [61] = { { type = "item", text = "Gold Dust: 0/2", finished = false }, { type = "item", text = "Old Map: 1/1", finished = true } },
    [62] = { { type = "item", text = "Rock: 3/3", finished = true } } }
  C_QuestLog = { GetNumQuestLogEntries = function() return #log end, GetInfo = function(i) return log[i] end, GetQuestObjectives = function(q) return objs[q] end }
  C_Item.GetItemNameByID = function(id) return ({ [772] = "Large Candle", [773] = "Gold Dust", [774] = "Old Map", [775] = "Rock" })[id] end
  ForeverDB.qx = { [60] = { [10] = { 772 } }, [61] = { [10] = { 773, 774 } }, [62] = { [10] = { 775 } } }
  ForeverDB.drop = { [772] = { { 6, 4000 } } }
  local n, empty = 0, {}
  units.player = { guid = "Player-1-ABC" }
  CanLootUnit = function(g) if empty[g] == "?" then return nil end return not empty[g], true end
  local function kill(e, by)
    n = n + 1
    empty[cguid(6, "Q" .. n)] = e
    fire("PARTY_KILL", by or "Player-1-ABC", cguid(6, "Q" .. n))
  end
  local function corpse(...)
    kill()
    loot = {}
    for _, it in ipairs({ ... }) do loot[#loot + 1] = { link = link(it, "x"), guid = cguid(6, "Q" .. n) } end
    fire("LOOT_OPENED"); fire("LOOT_CLOSED")
  end
  local q = function() return DBCollectorData.lootq["c:6"] or {} end
  corpse(25)
  check("a corpse without the item counts for a source ForeverDB knows, not for one it doesn't", q()[772] and q()[772].n == 1 and q()[772].c == 0 and q()[773] == nil)
  corpse(25, 772, 773, 774, 775)
  check("needed items only: a finished objective's item isn't counted", q()[772].n == 2 and q()[772].c == 1 and q()[774] == nil and q()[775] == nil)
  check("a source nobody knew starts counting after the first find", q()[773] and q()[773].n == 0 and q()[773].c == 0)
  corpse(25); corpse(773)
  check("... and counts every corpse from then on", q()[773].n == 2 and q()[773].c == 1 and q()[772].n == 4)
  objs[60][2].finished = true
  corpse(25)
  check("the count stops when the objective is done", q()[772].n == 4 and q()[773].n == 3)
  -- empty corpses open no window: they count too, but only your own kills, and only when the game can tell
  kill(true); kill("?"); kill(true, "Player-1-MATE"); advance(2)
  check("an empty corpse of your own counts for the item you need", q()[773].n == 4 and q()[773].c == 1)
  local cp = DBCollectorData.corpse[6]
  check("... and in the kills looked at: 5 looted ones and 1 empty", cp and cp.n == 6 and cp.e == 1)
  IsInGroup = function() return true end
  kill(true); advance(2)
  IsInGroup = function() return false end
  check("in a group only the quest item counts, somebody else may have emptied the corpse", cp.n == 6 and q()[773].n == 5)
  loot = { { link = link(773, "x"), guid = cguid(6, "OTHER") } }
  fire("LOOT_OPENED"); fire("LOOT_CLOSED")
  check("somebody else's kill isn't counted for the quest item", q()[773].n == 5)
  q()[773].n = 3
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", nil, 8613)
  corpse(773)
  check("skinning isn't counted", q()[773].n == 3)
  -- (independent review 2026-12-26) loot addons that empty the window before LOOT_OPENED; the game saying "empty" too early
  advance(3)
  empty = {}
  local loots = DBCollectorData.loot["c:6"].n
  local function reset() q()[773].n, q()[773].c, cp.n, cp.e = 3, 1, 10, 1 end
  local function is(a, b, c, e) return q()[773].n == a and q()[773].c == b and cp.n == c and cp.e == e end
  local one = function(it) return { { link = link(it, "x"), guid = cguid(6, "Q" .. n) } } end
  reset(); kill(); loot = one(773); fire("LOOT_READY"); loot = {}; fire("LOOT_OPENED"); fire("LOOT_CLOSED"); advance(2)
  check("a loot addon was faster: what the window showed first counts", is(4, 2, 11, 1))
  reset(); kill(); advance(2); loot = one(25); fire("LOOT_READY"); loot = {}; fire("LOOT_CLOSED")
  check("... also later, and when no window ever opens", is(4, 1, 11, 1))
  reset(); kill(); loot = one(773); fire("LOOT_READY"); fire("LOOT_READY"); fire("LOOT_OPENED"); fire("LOOT_CLOSED"); advance(2)
  check("the usual order counts once", is(4, 2, 11, 1))
  reset(); kill(true); advance(2)
  check("a real empty one counts", is(4, 1, 11, 2))
  loot = one(773); fire("LOOT_READY"); fire("LOOT_OPENED"); fire("LOOT_CLOSED")
  check("the game said empty too early: one kill, not two, and not empty", is(4, 2, 11, 1))
  reset(); kill(true); advance(2); loot = one(2318)
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", nil, 8613); fire("LOOT_READY"); fire("LOOT_OPENED"); fire("LOOT_CLOSED"); advance(5)
  check("skinning an empty corpse leaves it empty", is(4, 1, 11, 2))
  reset(); kill(true); advance(2); loot = one(2318)
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", nil, 8613); fire("LOOT_READY"); fire("LOOT_OPENED"); fire("LOOT_READY"); fire("LOOT_CLOSED"); advance(5)
  check("... also with a LOOT_READY in the open window", is(4, 1, 11, 2))
  reset(); kill(); loot = one(773); fire("LOOT_READY"); loot = {}; objs[61][1].finished = true; fire("LOOT_OPENED"); fire("LOOT_CLOSED"); advance(2)
  check("the last one needed counts, although the quest is done by the time the window closes", is(4, 2, 11, 1))
  objs[61][1].finished = false
  reset(); kill(); loot = one(773); loot[2] = { link = link(25, "x"), guid = loot[1].guid }; fire("LOOT_READY"); table.remove(loot, 1); fire("LOOT_OPENED"); fire("LOOT_CLOSED"); advance(2)
  check("a window half emptied already: what it showed first counts", is(4, 2, 11, 1))
  loot = { { link = link(25, "x"), guid = "GameObject-0-1-2-3-4242-77" } }; fire("LOOT_READY"); loot = {}; fire("LOOT_OPENED"); fire("LOOT_CLOSED")
  reset(); kill(); loot = one(773); fire("LOOT_READY"); fire("LOOT_OPENED"); fire("LOOT_CLOSED"); advance(2)
  check("a chest a loot addon emptied doesn't stop the counting", is(4, 2, 11, 1))
  advance(5); reset(); fire("UNIT_SPELLCAST_SUCCEEDED", "player", nil, 8613); loot = one(2318); fire("LOOT_READY"); loot = {}; fire("LOOT_OPENED"); fire("LOOT_CLOSED")
  kill(); loot = one(773); fire("LOOT_READY"); loot = {}; fire("LOOT_OPENED"); fire("LOOT_CLOSED"); advance(2)
  check("a loot addon: the kill right after skinning is a kill", is(4, 2, 11, 1))
  reset(); kill(); loot = one(773); fire("LOOT_READY"); loot = {}; fire("LOOT_CLOSED"); fire("LOOT_OPENED"); fire("LOOT_CLOSED")
  kill(); loot = one(773); fire("LOOT_READY"); fire("LOOT_OPENED"); fire("LOOT_CLOSED"); advance(2)
  check("LOOT_CLOSED before an empty LOOT_OPENED doesn't stop the counting", is(5, 3, 12, 1))
  DBCollectorData.loot["c:6"].n = loots + 1
  DBCollectorData.loot["c:6"].n = DBCollectorData.loot["c:6"].n - 1
  q()[773].n = 3
  -- names inside names, two items of one name, items everybody gets
  objs[62] = { { type = "item", text = "Large Rock: 0/3", finished = true }, { type = "item", text = "Rock: 1/3", finished = false }, { type = "item", text = "Pebble: 0/1", finished = false },
    { type = "item", text = "Murloc Eye: 0/8", finished = false } }
  ForeverDB.qx[62] = { [10] = { 775, 776, 777, 778, 779 } }
  C_Item.GetItemNameByID = function(id) return ({ [773] = "Gold Dust", [775] = "Rock", [776] = "Large Rock", [777] = "Pebble", [778] = "Pebble", [779] = "Murloc Eye" })[id] end
  ForeverDB.item[779] = { "Murloc Eye", 1, 0, 5, 7, 11 }
  corpse(775, 776, 777, 779)
  check("each objective belongs to the item it names; two of one name and things everybody gets aren't counted",
    q()[775] and q()[776] == nil and q()[777] == nil and q()[778] == nil and q()[779] == nil)
  C_Item.GetItemNameByID = function(id) if id ~= 776 then return ({ [773] = "Gold Dust", [775] = "Rock", [777] = "Pebble", [778] = "Pebble", [779] = "Murloc Eye" })[id] end end
  objs[62][1].finished = false
  q()[775] = nil; corpse(775)
  check("a name the game hasn't loaded yet: that quest waits", q()[775] == nil)
  DBCollectorData.loot["c:6"].n = DBCollectorData.loot["c:6"].n - 1
  q()[773].n, q()[775], ForeverDB.item[779] = 3, nil, nil
  -- (last: it lasts for the session) nothing to see even at LOOT_READY
  advance(5)
  reset(); kill(); loot = {}; fire("LOOT_READY"); fire("LOOT_OPENED"); fire("LOOT_CLOSED"); kill(true); advance(2)
  check("looted corpses can't be seen at all: the empty ones aren't counted either", is(3, 1, 10, 1))
  loot = one(773); fire("LOOT_READY"); fire("LOOT_OPENED"); fire("LOOT_CLOSED")
  check("... nor single windows that did show something", is(3, 1, 10, 1))
  DBCollectorData.loot["c:6"].n = DBCollectorData.loot["c:6"].n - 1
  DBCollectorData.loot["c:6"].n = DBCollectorData.loot["c:6"].n - 1
  for _, i in ipairs({ 776, 777, 779 }) do DBCollectorData.item[i], DBCollectorData.pend["i|" .. i] = nil, nil end
  C_QuestLog.GetInfo = function() error("secret") end
  corpse(25)
  check("a quest log that can't be read stops nothing", q()[773].n == 3 and DBCollectorData.loot["c:6"].n == 8)
  -- (leave everything as it was for the tests below)
  units.player, CanLootUnit, DBCollectorData.corpse = nil, nil, {}
  C_QuestLog, C_Item.GetItemNameByID, ForeverDB.qx, ForeverDB.drop = nil, nil, nil, nil
  DBCollectorData.loot["c:6"], DBCollectorData.gold[6] = { n = 1, i = { [25] = 1, [9001] = 1 } }, { n = 1, c = 105, lo = 105, hi = 105 }
  DBCollectorData.lootw[wk]["c:6"] = { n = 1, i = { [25] = 1, [9001] = 1 } }
  for _, i in ipairs({ 772, 773, 774, 775 }) do DBCollectorData.item[i], DBCollectorData.pend["i|" .. i] = nil, nil end
  DBCollectorData.skinl[6] = { n = 1, i = { [2318] = 1 } }
  advance(10)
end
check("the game's build number is recorded", DBCollectorData.build == "1.60.1-71037")
-- disenchanting: Disenchant waits for a target, the item is clicked, the cast succeeds, its loot window opens
targeting = true
C_Container.UseContainerItem(0, 1)
targeting = false
fire("UNIT_SPELLCAST_SUCCEEDED", "player", nil, 13262)
loot = { { link = link(10940, "Strange Dust"), guid = "Item-0-0-0-AB", qty = 2 }, { link = link(10938, "Lesser Magic Essence"), guid = "Item-0-0-0-AB" } }
fire("LOOT_OPENED"); fire("LOOT_CLOSED")
local de = DBCollectorData.de[15253]
check("disenchanting recorded by the item, with amounts", de and de.n == 1 and de.i[10940] == 1 and de.q[10940] == 2 and de.i[10938] == 1
  and DBCollectorData.loot["i:15253"] == nil)
local enc = DBCollector.Relay and DBCollector.Relay.Encode and DBCollector.Relay.Encode("d|15253") or nil
check("disenchanting shared in game (d|item|n|result:times:amount)", enc ~= nil and (enc[1]:match("^d|15253|1|") and enc[1]:find("10940:1:2", 1, true)))
-- flight times (EyeKneed / EverArrow call DBCollector:Flight) and EverArrow's pathing (DBCollector:Nav)
check("a flight time is kept once, impossible ones aren't", DBCollector:Flight(23, 40, 417.4) == true
  and DBCollectorData.ftime["23>40"].s == 417 and DBCollector:Flight(23, 40, 300) == false and DBCollector:Flight(1, 2, 2) == false)
check("EverArrow's pathing kept as one block, personal learning left out",
  DBCollector:Nav({ v = 1, by = "EverArrow", ver = "0.4.8", walls = { [0] = { w1 = { n = { 1, 2, 3, 4 }, t = 5 } } }, trail = { 1 } }) == true
  and DBCollectorData.nav.walls[0].w1 and DBCollectorData.nav.trail == nil)
check("R-4: where the player stood (hz) is kept for the upload",
  DBCollector:Nav({ v = 1, by = "EverArrow", walls = {}, hz = { c6 = { { i = 0, x = 1, y = 2, z = 3, n = 1 } } }, avoid = { 1 } }) == true
  and DBCollectorData.nav.hz.c6[1].z == 3 and DBCollectorData.nav.avoid == nil)
check("farming loops set by hand (froute) are kept for the upload",
  DBCollector:Nav({ v = 1, by = "EverArrow", froute = { ["2770:85:1"] = { i = 0, n = { 1, 2, 0 }, t = 1 } } }) == true
  and DBCollectorData.nav.froute["2770:85:1"].t == 1)
check("R-14: NPCs seen / not found / at a new spot are kept for the upload",
  DBCollector:Nav({ v = 1, by = "EverArrow", npcok = { c5 = { { 0, 1, 2, 1 } } }, npcmiss = { c6 = { ["0:5:5"] = { abcdef0123 = 1798000000 } } },
    nspawn = { c7 = { { i = 0, x = 1, y = 2 } } } }) == true
  and DBCollectorData.nav.npcok.c5[1][4] == 1 and DBCollectorData.nav.npcmiss.c6["0:5:5"].abcdef0123 and DBCollectorData.nav.nspawn.c7[1].y == 2)
check("R-12: timed boat rides (ship) are kept for the upload",
  DBCollector:Nav({ v = 1, by = "EverArrow", ship = { ["302"] = { { s = 1798000000000, w = 1200, m = 3, realm = "R", at = 1798000100 } } } }) == true
  and DBCollectorData.nav.ship["302"][1].m == 3)
check("R-7: dungeon rooms (dg) are kept for the upload",
  DBCollector:Nav({ v = 1, by = "EverArrow", dg = { [36] = { at = { ["Mast Room"] = { c657 = 2 } }, go = { ["A>B"] = 1 } } }, trail = { 1 } }) == true
  and DBCollectorData.nav.dg[36].at["Mast Room"].c657 == 2 and DBCollectorData.nav.trail == nil)
-- an item opened without Disenchant stays a container
advance(10)
loot = { { link = link(10940, "Strange Dust"), guid = "Item-0-0-0-AC" } }
fire("LOOT_OPENED"); fire("LOOT_CLOSED")
check("no disenchant without the cast", DBCollectorData.de[15253].n == 1)
advance(10)
-- new spot elsewhere
POSX = 0.9
loot = { { link = link(25, "Worn Shortsword"), guid = cguid(6, "B2") } }
fire("LOOT_OPENED"); fire("LOOT_CLOSED")
check("new spot recorded", DBCollectorData.sp["c:6"][1411][1] == 900 and DBCollectorData.loot["c:6"].n == 2)

-- vendor: known row skipped, changed price + new row kept, repair service new
units.npc = { guid = cguid(54, "V"), name = "Vendor Guy", lvl = 10 }
merch = { { link = link(25, "Worn Shortsword"), price = 100, stack = 1 }, { link = link(9001, "Forever Thing"), price = 7, stack = 5 } }
fire("MERCHANT_SHOW"); advance(1)
local v = DBCollectorData.vend[54]
check("vendor: only the new row", v and v[25] == nil and v[9001][1] == 7 and v[9001][2] == 5)
check("service: repair new, vendor known", DBCollectorData.svc[54] == "r")
fire("QUEST_DETAIL")
check("quest giver recorded", DBCollectorData.qst[50001].g[1] == "c54" and DBCollectorData.qst[50001].n == "Skyborne Welcome")
do  -- the spells a quest teaches (R-29)
  check("quest spells: a client without them records none", DBCollectorData.qst[50001].s == nil)
  local give = { 697, 12 }
  C_QuestInfoSystem = { GetQuestRewardSpells = function(q) return q == 50001 and give or nil end }
  fire("QUEST_DETAIL"); local s = DBCollectorData.qst[50001].s
  check("quest spells recorded", s and #s == 2 and s[1] == 12 and s[2] == 697)
  give = { 697 }; fire("QUEST_COMPLETE"); check("quest spells: what the window says last", #DBCollectorData.qst[50001].s == 1 and DBCollectorData.qst[50001].s[1] == 697)
  give = {}; fire("QUEST_DETAIL"); check("quest spells: nothing said changes nothing", DBCollectorData.qst[50001].s[1] == 697)
  DBCollectorData.qst[50001].s = nil; ForeverDB.qspell = { [50001] = { 697 } }; give = { 697 }; fire("QUEST_DETAIL")
  check("quest spells: what the database has isn't recorded again", DBCollectorData.qst[50001].s == nil)
  C_QuestInfoSystem.GetQuestRewardSpells = function() error("x") end; fire("QUEST_DETAIL"); C_QuestInfoSystem = nil; ForeverDB.qspell = nil
end

-- sharing: everyone is a hub. Sender -> Carrier (an ordinary player) -> Sink (its PC runs the sync tool)
local function count(tb) local n = 0 for _ in pairs(tb) do n = n + 1 end return n end
local function whispers() local w = {} for _, m in ipairs(sentMsgs) do if m[3] == "WHISPER" and m[2]:sub(1, 2) ~= "A|" and not m[2]:match("^C[01]$") then w[#w + 1] = m end end return w end
local function ackLines() local a = {} for _, m in ipairs(sentMsgs) do if m[2]:sub(1, 2) == "A|" then a[#a + 1] = m[2] end end return a end
local pend = count(DBCollectorData.pend)
check("findings pending", pend >= 8)
check("hub by default", C:IsHub() and not C:IsSink())
-- (audit 2026-12-13) a whisperer who claims to upload ("C1") and acks doesn't make us drop our findings
sentMsgs = {}
fire("CHAT_MSG_ADDON", "DBCollector", "C1", "WHISPER", "Evil-Realm")
advance(11); advance(60)
local evilIds = {}
for _, m in ipairs(sentMsgs) do if m[3] == "WHISPER" and m[4] == "Evil-Realm" and m[2]:match("^[%w%-]+;") then evilIds[#evilIds + 1] = m[2]:match("^([%w%-]+);") end end
if #evilIds > 0 then fire("CHAT_MSG_ADDON", "DBCollector", "A|" .. table.concat(evilIds, ";"), "WHISPER", "Evil-Realm") end
check("a whispered 'I upload' + acks doesn't drop pending findings", count(DBCollectorData.pend) == pend)
sentMsgs = {}
fire("CHAT_MSG_ADDON", "DBCollector", "C0", "GUILD", "Carrier-Realm")
advance(11); advance(60)
local w1 = whispers()
check("own findings whispered to any collector", #w1 >= pend and w1[1][4] == "Carrier-Realm")
local long = 0 for _, m in ipairs(w1) do if #m[2] > 255 then long = long + 1 end end
check("messages fit", long == 0)
local senderData = DBCollectorData
local sid = senderData.id

-- the carrier takes them, acknowledges, and keeps them to pass on
DBCollectorData = { asked = 1 }; ME = "Carrier"
sentMsgs = {}
-- (audit 2026-12-13) a whisper from someone never heard in the guild / group is not taken
for _, m in ipairs(w1) do fire("CHAT_MSG_ADDON", "DBCollector", m[2], "WHISPER", "Stranger-Realm") end
check("a stranger's whispered findings are not taken", next(DBCollectorData.relay or {}) == nil)
-- Sender is never heard on the guild channel here (logged in earlier): the roster says it's a guildmate
sentMsgs = {}
for _, m in ipairs(w1) do fire("CHAT_MSG_ADDON", "DBCollector", m[2], "WHISPER", "Sender-Realm") end
advance(5)
local carrierAcks = ackLines()
local r = DBCollectorData.relay[sid]
check("carrier stored loot under the collector id", r and r.loot["c:6"].n == 2 and r.loot["c:6"].i[9001] == 1)
check("carrier stored the rest", r.npc[777][1] == "Sea Crawler" and r.vend[54][9001][1] == 7 and r.svc[54] == "r" and r.sp["c:6"][1411][1] == 900
  and r.qst[50001].g[1] == "c54" and r.item[9001][1] == "Forever Thing" and r.gold[6].c == 105 and r.skinl[6].i[2318] == 1)
check("no character name kept", DBCollectorData.relay["Sender-Realm"] == nil and count(DBCollectorData.relay) == 1)
check("junk refused", C.Relay.Store("abcdefghijkl", "l|c:6|abc|") == false and C.Relay.Store("abcdefghijkl", "z|1") == false)
check("carrier acknowledges", #carrierAcks >= 1)
-- (audit 2026-12-13) a flood under one made-up id stops at the cap
local before = 0 for _, t in pairs(DBCollectorData.relay) do before = before + 1 end
local stored = 0
for i = 1, 3300 do if C.Relay.Store("floodfloodfl", "x|" .. i .. "|v") then stored = stored + 1 end end
check("one relayed id keeps at most 3000 rows", stored > 2800 and stored <= 3100 and C.Relay.Store("floodfloodfl", "x|99999|v") == false)
DBCollectorData.relay.floodfloodfl = nil
check("carrier queues them for a sink", count(DBCollectorData.rpend) >= pend)
-- the same findings arriving again change nothing (whole tallies)
for _, m in ipairs(w1) do fire("CHAT_MSG_ADDON", "DBCollector", m[2], "WHISPER", "Sender-Realm") end
check("arriving twice counts once", DBCollectorData.relay[sid].loot["c:6"].n == 2 and #DBCollectorData.relay[sid].sp["c:6"][1411] == 2)
-- carrier meets a sink: passes on what it carries
sentMsgs = {}
fire("CHAT_MSG_ADDON", "DBCollector", "C1", "GUILD", "Sinky-Realm")
advance(11); advance(60)
local w2 = whispers()
check("carried findings go to the sink, with the first collector's id", #w2 >= pend and w2[1][4] == "Sinky-Realm" and w2[1][2]:find(";" .. sid .. ";", 1, true) ~= nil)
local carrierData = DBCollectorData

-- the sink
DBCollectorData = { asked = 1 }; DBCollectorSync = time(); ME = "Sinky"
check("sync tool seen: this collector uploads", C:IsSink())
sentMsgs = {}
for _, m in ipairs(w2) do fire("CHAT_MSG_ADDON", "DBCollector", m[2], "WHISPER", "Carrier-Realm") end
advance(5)
local sinkAcks = ackLines()
local rs = DBCollectorData.relay[sid]
check("sink has the first collector's findings", rs and rs.loot["c:6"].n == 2 and rs.npc[777][1] == "Sea Crawler" and count(DBCollectorData.relay) == 1)
check("sink carries nothing onward", count(DBCollectorData.rpend) == 0)
units.target = { guid = cguid(999, "S1"), name = "Sink Mob", lvl = 5 }
fire("PLAYER_TARGET_CHANGED")
check("sink's own findings aren't queued for sharing", DBCollectorData.npc[999] ~= nil and count(DBCollectorData.pend) == 0)
DBCollectorSync = nil

-- back on the carrier: the sink's acknowledgement lets go of what it carried
DBCollectorData = carrierData; ME = "Carrier"
for _, a in ipairs(sinkAcks) do fire("CHAT_MSG_ADDON", "DBCollector", a, "WHISPER", "Sinky-Realm") end
check("carrier lets go after the sink confirmed", count(DBCollectorData.rpend) == 0 and DBCollectorData.relay[sid] == nil)

-- back on the sender: an ordinary collector's acknowledgement keeps the findings queued, a sink's clears them
DBCollectorData = senderData; ME = "Sender"
units.target = { guid = cguid(777, "A2"), name = "Sea Crawler", lvl = 14, cls = "elite" }
for _, a in ipairs(carrierAcks) do fire("CHAT_MSG_ADDON", "DBCollector", a, "WHISPER", "Carrier-Realm") end
check("still queued until a sink has them", count(DBCollectorData.pend) == pend)
sentMsgs = {}
fire("CHAT_MSG_ADDON", "DBCollector", "C1", "GUILD", "Sinky-Realm")
advance(11); advance(60)
local w3 = whispers()
DBCollectorData = { asked = 1 }; DBCollectorSync = time(); ME = "Sinky"
sentMsgs = {}
for _, m in ipairs(w3) do fire("CHAT_MSG_ADDON", "DBCollector", m[2], "WHISPER", "Sender-Realm") end
advance(5)
local acks3 = ackLines()
DBCollectorSync = nil
DBCollectorData = senderData; ME = "Sender"
for _, a in ipairs(acks3) do fire("CHAT_MSG_ADDON", "DBCollector", a, "WHISPER", "Sinky-Realm") end
check("a sink's acknowledgement clears the queue", count(DBCollectorData.pend) == 0)
C.Command("hub off"); check("hub off", not C:IsHub()); C.Command("hub on"); check("hub on again", C:IsHub())

-- off switch
C:SetEnabled(false)
units.target = { guid = cguid(888, "A3"), name = "Other", lvl = 3 }
fire("PLAYER_TARGET_CHANGED")
check("off: nothing recorded", DBCollectorData.npc[888] == nil)
C:SetEnabled(true)

-- another recorder present: stand down, then take over
do
  local was = Questicus
  Questicus = { Record = {} }
  fire("PLAYER_TARGET_CHANGED")
  check("Questicus records: collector stands down", DBCollectorData.npc[888] == nil)
  C:TakeOver("questicus"); fire("PLAYER_TARGET_CHANGED")
  check("after hand-over it records", DBCollectorData.npc[888] ~= nil)
  C.takeover.questicus = nil; Questicus = was
end

-- auction house: ruleset in the house key, every auction detail, scans kept with their time, sold auctions from mail
do
  Enum = { GameRule = { PvPRuleset = 1, RPRuleset = 2 } }
  local rules = { [1] = 1, [2] = 1 }                       -- RP-PvP
  C_GameRules = { GetGameRuleAsFloat = function(k) return rules[k] end, IsHardcoreActive = function() return false end }
  GetRealmName = function() return "Forever" end
  UnitFactionGroup = function() return "Horde" end
  local oldGUID = UnitGUID
  UnitGUID = function(u) if u == "player" then return "Player-6936-0A1B2C3D" end
    if u == "npc" then return "Creature-0-1-1-1-8661-0000000001" end return oldGUID(u) end
  ForeverDB = ForeverDB or {}; ForeverDB.nfac = { [8661] = "AH" }
  -- three auctions of item 2589 (one random-suffix variant), one bid-only auction of 2592
  local list = {
    { count = 5, minBid = 400, buyout = 500, bid = 0, owner = "Ann", item = 2589, tl = 4, link = "|Hitem:2589::::::::60|h" },
    { count = 1, minBid = 90, buyout = 120, bid = 100, owner = "Bob", item = 2589, tl = 2, link = "|Hitem:2589::::::::60|h" },
    { count = 2, minBid = 300, buyout = 400, bid = 0, owner = "Ann", item = 2589, tl = 3, link = "|Hitem:2589::::::::60|h" },
    { count = 1, minBid = 5000, buyout = 9000, bid = 0, owner = "Cy", item = 15210, tl = 1, link = "|Hitem:15210::::::1017::60|h" },
    { count = 1, minBid = 70, buyout = 0, bid = 0, owner = "Dee", item = 2592, tl = 2, link = "|Hitem:2592::::::::60|h" },
  }
  local asked = 0
  C_AuctionHouse = {
    ReplicateItems = function() asked = asked + 1 end,
    GetNumReplicateItems = function() return #list end,
    GetReplicateItemInfo = function(i) local a = list[i + 1]
      return "x", 1, a.count, 1, true, 1, 0, a.minBid, 1, a.buyout, a.bid, false, nil, a.owner, a.owner .. "-Forever", 0, a.item, true end,
    GetReplicateItemLink = function(i) return list[i + 1].link end,
    GetReplicateItemTimeLeft = function(i) return list[i + 1].tl end,
  }
  local C = DBCollector
  check("ah: ruleset read from the game rules", C:AuctionRules().ruleset == "RP-PvP" and C:AuctionRules().realmId == 6936)
  units.npc = { guid = "Creature-0-1-1-1-8661-0000000001" }
  fire("AUCTION_HOUSE_SHOW"); advance(4)
  check("ah: the collector asks for the house itself", asked == 1)
  fire("REPLICATE_ITEM_LIST_UPDATE"); advance(2)
  local key = "RP-PvP|Forever|6936|Neutral"
  local h = DBCollectorData.ah[key]
  local scan = h and h.scans and select(2, next(h.scans))
  check("ah: house key = ruleset | realm | realm id | side (goblin auctioneer = Neutral)", scan ~= nil)
  local rows = {}
  for r in (scan and scan.rows or ""):gmatch("[^,]+") do local f = {} for v in r:gmatch("[^:]+") do f[#f + 1] = v end rows[f[1]] = f end
  local r = rows["2589"]
  check("ah: per item min / median / qty / auctions / mean / max (per one item)", r and r[2] == "100" and r[3] == "120" and r[4] == "8"
    and r[5] == "3" and r[6] == tostring(math.floor(1020 / 8)) and r[7] == "200")
  check("ah: lowest bid, bid-only, bidded, sellers counted (names never kept), time left", r and r[10] == "80" and r[11] == "0"
    and r[12] == "1" and r[13] == "2" and r[14] == "0.1.1.1" and not (scan.rows:find("Ann") or scan.rows:find("Bob")))
  check("ah: random-suffix variants apart", rows["15210.1017"] ~= nil and rows["15210"] == nil)
  check("ah: bid-only auctions kept", rows["2592"] and rows["2592"][2] == "70" and rows["2592"][11] == "1")
  check("ah: scan carries version, row and auction counts", scan.v == 2 and scan.n == 3 and scan.a == 5)
  -- EyeKneed's hand-in right after the collector's own reading is not kept twice
  check("ah: EyeKneed's copy of the same scan skipped", C:Auction({ key = key, t = time(), by = "EyeKneed", rows = { { 2589, 100, 120, 8, 3 } } }) == false)
  -- another addon asks the game (EyeKneed's own scan) 4 h later: the collector reads that list too
  advance(4 * 3600); C:TakeOver("ah", function() return true end); asked = 0
  fire("AUCTION_HOUSE_SHOW"); advance(4)
  check("ah: with EyeKneed scanning the collector doesn't ask", asked == 0)
  fire("REPLICATE_ITEM_LIST_UPDATE"); advance(2)
  local n = 0 for _ in pairs(h.scans) do n = n + 1 end
  check("ah: reads EyeKneed's list too; both scans kept with their times", n == 2)
  -- R-25: while EyeKneed reads the list the collector waits, then reads by time; a closed window ends it, a lost "done" doesn't
  do
    local tell, reads, real, clock = nil, 0, C_AuctionHouse.GetReplicateItemInfo, 0
    EyeKneed = { On = function(_, ev, fn) if ev == "IN_SCAN" then tell = fn end end }
    fire("PLAYER_LOGIN"); fire("PLAYER_LOGIN")
    C_AuctionHouse.GetReplicateItemInfo = function(i) reads = reads + 1 return real(i) end
    local function open() advance(4 * 3600); reads = 0; fire("AUCTION_HOUSE_SHOW"); advance(4) end
    local function kept() local c = 0 for k in pairs(h.scans) do c = c + (time() - k < 200 and 1 or 0) end return c end
    open(); tell(true); fire("REPLICATE_ITEM_LIST_UPDATE"); advance(5)
    check("R-25: nothing read while EyeKneed reads", reads == 0 and C.AuctionScanning())
    tell(false); advance(2)
    check("R-25: read when EyeKneed is done", reads == 5 and kept() == 1 and not C.AuctionScanning())
    open(); tell(true); fire("REPLICATE_ITEM_LIST_UPDATE"); fire("AUCTION_HOUSE_CLOSED"); advance(2)
    check("R-25: the window closed while waiting: read at once, what the game still gives", reads == 5 and kept() == 1 and not C.AuctionScanning())
    tell(false)
    local gone = C_AuctionHouse.GetReplicateItemInfo
    open(); tell(true); fire("REPLICATE_ITEM_LIST_UPDATE"); C_AuctionHouse.GetReplicateItemInfo = function() end
    fire("AUCTION_HOUSE_CLOSED"); advance(2)
    check("R-25: ... nothing given any more: no scan, not stuck", kept() == 0 and not C.AuctionScanning())
    C_AuctionHouse.GetReplicateItemInfo = gone; tell(false)
    open(); tell(true); fire("REPLICATE_ITEM_LIST_UPDATE"); fire("AUCTION_HOUSE_CLOSED"); rules[1] = 0; fire("AUCTION_HOUSE_SHOW"); advance(1)
    check("R-25: another house opened while waiting: the list isn't kept under either", reads == 0 and kept() == 0 and not C.AuctionScanning())
    rules[1] = 1; tell(false); fire("AUCTION_HOUSE_CLOSED")
    open(); tell(true); fire("REPLICATE_ITEM_LIST_UPDATE"); advance(61); advance(2)
    check("R-25: EyeKneed never says it is done: read after a minute", reads == 5 and kept() == 1)
    tell(false)
    -- by time: 3000 auctions, 1 ms each: never much over the budget in a frame, all of them read once
    local many, seen, most = 3000, {}, 0
    local numOld = C_AuctionHouse.GetNumReplicateItems
    C_AuctionHouse.GetNumReplicateItems = function() return many end
    C_AuctionHouse.GetReplicateItemInfo = function(i) clock = clock + 0.1; seen[i] = (seen[i] or 0) + 1; reads = reads + 1 return real(i % 5) end
    local linkOld, tlOld = C_AuctionHouse.GetReplicateItemLink, C_AuctionHouse.GetReplicateItemTimeLeft
    C_AuctionHouse.GetReplicateItemLink = function(i) return linkOld(i % 5) end
    C_AuctionHouse.GetReplicateItemTimeLeft = function(i) return tlOld(i % 5) end
    debugprofilestop = function() return clock end
    open(); fire("REPLICATE_ITEM_LIST_UPDATE")
    local frames_ = 0
    while C.AuctionScanning() and frames_ < 500 do
      local before = reads
      for _, f in ipairs(frames) do if f.OnUpdate then f.OnUpdate(f, 0.01) end end
      most = math.max(most, reads - before); frames_ = frames_ + 1
    end
    local once = true for i = 0, many - 1 do once = once and seen[i] == 1 end
    check("R-25: read by time, every auction once (" .. most .. " a frame, " .. frames_ .. " frames)", once and reads == many and most <= 75 and kept() == 1)
    debugprofilestop = nil
    C_AuctionHouse.GetNumReplicateItems, C_AuctionHouse.GetReplicateItemInfo = numOld, real
    C_AuctionHouse.GetReplicateItemLink, C_AuctionHouse.GetReplicateItemTimeLeft = linkOld, tlOld
    EyeKneed = nil
  end
  -- the game's combat log, for creatures' places (2026-12-27)
  do
    local state, calls, sets, cvar, limited = false, 0, {}, "0", 0
    LoggingCombat = function(...) calls = calls + 1
      if limited > 0 then limited = limited - 1 return nil end
      if select("#", ...) > 0 then state = (...) and true or false; sets[#sets + 1] = state end return state end
    C_CVar = { GetCVar = function() return cvar end, SetCVar = function(k, v) if k == "advancedCombatLogging" then cvar = v end end }
    local oldHook, oldSlash = hooksecurefunc, SlashCmdList.COMBATLOG
    SlashCmdList.COMBATLOG = function() state = not state end
    hooksecurefunc = function(t, k, fn) local o = t[k]; t[k] = function(...) o(...); fn(...) end end
    local sync, role = DBCollectorSync, DBCollectorSyncLogs
    DBCollectorSync, DBCollectorSyncLogs = nil, nil; DBCollectorData.sink = nil
    fire("PLAYER_ENTERING_WORLD"); advance(90)
    check("log: never switched on without ForeverDB Sync", calls == 0)
    DBCollectorSync = time(); fire("PLAYER_ENTERING_WORLD"); advance(90)
    check("log: nor when the app doesn't read logs", calls == 0)
    DBCollectorSyncLogs = 1; limited = 2; fire("PLAYER_ENTERING_WORLD"); advance(5)
    check("log: not right after the loading screen", calls == 0)
    for _ = 1, 6 do advance(13) end
    check("log: on, with positions, also when the game first doesn't answer", state == true and cvar == "1" and #sets == 1 and DBCollectorData.clogSaid)
    fire("PLAYER_ENTERING_WORLD"); advance(13)
    check("log: left alone when it runs already", #sets == 1)
    SlashCmdList.COMBATLOG(); advance(3); fire("PLAYER_ENTERING_WORLD"); advance(13)
    check("log: the player's own /combatlog off wins", state == false and #sets == 1)
    SlashCmdList.COMBATLOG(); advance(3); SlashCmdList.DBCOLLECTOR("log off"); advance(3)
    check("log: one the player started isn't switched off", state == true and DBCollectorData.clog == false)
    state = false; fire("PLAYER_ENTERING_WORLD"); advance(13)
    check("log: /dbc log off stays off", state == false)
    SlashCmdList.DBCOLLECTOR("log on"); advance(1)
    check("log: /dbc log on", state == true and DBCollectorData.clog == nil)
    SlashCmdList.DBCOLLECTOR("log off")
    check("log: our own is switched off again", state == false)
    SlashCmdList.DBCOLLECTOR("log on"); advance(1); fire("PLAYER_ENTERING_WORLD", false, true); advance(13); SlashCmdList.DBCOLLECTOR("log off")
    check("log: ours is still ours after a /reload", state == false)
    -- a log that ran when we looked and is stopped by its addon just after (a slow loading screen on the way out of a raid)
    SlashCmdList.DBCOLLECTOR("log on"); advance(1); state = true; fire("PLAYER_ENTERING_WORLD"); advance(13); state = false; advance(15)
    local early = state; advance(20); check("log: stopped by another addon just after we looked: on again", early == false and state == true)
    local n_ = calls; for _ = 1, 20 do advance(13) end check("log: ... and no more looks after that", calls == n_); SlashCmdList.DBCOLLECTOR("log off")
    -- the Archon app's addon: warns when another addon switches the log, and puts it on again in a raid
    do
      local plain, warned, raid = LoggingCombat, 0, false
      LoggingCombat = function(...)
        local now_ = plain(...)
        if select("#", ...) > 0 then
          if not ArchonLoggerSaved.Muted then warned = warned + 1 end
          if (...) == false and raid then plain(true) end
        end
        return now_
      end
      ArchonLoggerSaved = { Muted = false }
      SlashCmdList.DBCOLLECTOR("log on"); advance(1); local on = state; SlashCmdList.DBCOLLECTOR("log off")
      check("log: Archon's addon doesn't warn about us, its setting stays", on == true and state == false and warned == 0 and ArchonLoggerSaved.Muted == false)
      SlashCmdList.DBCOLLECTOR("log on"); advance(1); raid = true; SlashCmdList.DBCOLLECTOR("log off")
      check("log: in a raid Archon's log goes on when ours stops", state == true and DBCollectorData.clogOn == nil); raid, state = false, false
      ArchonLoggerSaved.Muted = true; SlashCmdList.DBCOLLECTOR("log on"); advance(1); SlashCmdList.DBCOLLECTOR("log off")
      check("log: one the player muted stays muted", ArchonLoggerSaved.Muted == true)
      local ok = LoggingCombat; LoggingCombat = function(...) if select("#", ...) > 0 then error("x") end return state end
      ArchonLoggerSaved.Muted = false; SlashCmdList.DBCOLLECTOR("log on"); advance(1); check("log: also when the game's call fails", ArchonLoggerSaved.Muted == false)
      LoggingCombat = ok; for _ = 1, 7 do advance(13) end SlashCmdList.DBCOLLECTOR("log off")
      LoggingCombat, ArchonLoggerSaved = plain, nil; state = false
    end
    SlashCmdList.DBCOLLECTOR("log on"); advance(1); limited = 1; SlashCmdList.DBCOLLECTOR("log off")
    local still = state; advance(13)
    check("log: off is tried again when the game doesn't answer", still == true and state == false and DBCollectorData.clogOn == nil)
    SlashCmdList.DBCOLLECTOR("log on"); advance(1); SlashCmdList.DBCOLLECTOR("off")
    check("log: /dbc off stops it too", state == false); SlashCmdList.DBCOLLECTOR("on")
    state = true; fire("PLAYER_ENTERING_WORLD", true, false); SlashCmdList.DBCOLLECTOR("log off")
    check("log: a new start of the game: a running one isn't ours", state == true); state = false
    SlashCmdList.DBCOLLECTOR("log on"); advance(1); limited = 1; SlashCmdList.COMBATLOG(); advance(3); advance(13); fire("PLAYER_ENTERING_WORLD"); advance(13)
    check("log: /combatlog off noticed although the game didn't answer at first", state == false)
    limited = 1000; calls = 0; SlashCmdList.DBCOLLECTOR("log on"); for _ = 1, 20 do advance(13) end
    check("log: a game that never answers is asked six times, not for ever", calls == 6)
    LoggingCombat, C_CVar, hooksecurefunc, SlashCmdList.COMBATLOG = nil, nil, oldHook, oldSlash
    DBCollectorSync, DBCollectorSyncLogs = sync, role; DBCollectorData.sink, DBCollectorData.clog, DBCollectorData.clogSaid, DBCollectorData.clogOn = nil, nil, nil, nil
  end
  -- a different rule set never shares a house
  rules[1], rules[2] = 0, 0
  check("ah: Normal realm = another house", select(1, C:AuctionHouseKey(8661)) == "Normal|Forever|6936|Neutral")
  C.takeover.ah = nil
  -- finished auctions from the mailbox
  GetInboxNumItems = function() return 2 end
  GetInboxInvoiceInfo = function(i) if i == 1 then return "seller", "Copper Bar", "Zed", 4500, 5000, 120, 225, 0, 0, 0, 20 end
    return "buyer", "Linen Cloth", "Ann", 300, 300, 0, 0, 0, 0, 0, 10 end
  GetInboxHeaderInfo = function() return nil, nil, "Auction House", "x", 0, 0, 29.5 end
  fire("MAIL_INBOX_UPDATE"); fire("MAIL_INBOX_UPDATE")
  local sold = DBCollectorData.ahsold["Normal|Forever|6936"]
  local m = 0 for _, e in pairs(sold or {}) do m = m + 1 end
  check("ah: sold / won auctions from mail, once each, buyer / seller names not kept", m == 2
    and not (function() for _, e in pairs(sold) do if e.name == "Zed" or e.who then return true end end end)())
  -- the sync tool's receipt wipes what reached the server (scans + sales up to that time) - only together with a clear
  -- (independent review 2026-12-13: without one, or with a copy saved after the upload, the scans stay)
  local h2 = DBCollectorData.ah["RP-PvP|Forever|6936|Neutral"]
  local newest = 0 for t in pairs(h2.scans) do if t > newest then newest = t end end
  local oldest = newest for t in pairs(h2.scans) do if t < oldest then oldest = t end end
  local all = 0 for _ in pairs(h2.scans) do all = all + 1 end
  local saveD = {} for k, v in pairs(DBCollectorData) do saveD[k] = v end
  DBCollectorData.saved = DBCollectorData.saved or 12345
  DBCollectorSent = { [DBCollectorData.id] = { e = DBCollectorData.epoch, ah = oldest } }
  C.ApplyReceipt()
  local left = 0 for _ in pairs(h2.scans) do left = left + 1 end
  check("ah: a receipt without clear keeps the scans", left == all and all >= 2)
  DBCollectorSent = { [DBCollectorData.id] = { e = DBCollectorData.epoch, s = DBCollectorData.saved - 1, clear = true, ah = time() + 10 } }
  C.ApplyReceipt()
  left = 0 for _ in pairs(h2.scans) do left = left + 1 end
  check("ah: a /reload after the upload (another copy) keeps the scans and the batch", left == all and DBCollectorData.epoch == saveD.epoch)
  DBCollectorSent = { [DBCollectorData.id] = { e = DBCollectorData.epoch, s = DBCollectorData.saved, clear = true, ah = time() + 10 } }
  C.ApplyReceipt()
  left = 0 for _ in pairs(h2.scans) do left = left + 1 end
  check("ah: everything uploaded = sales gone, only each house's newest scan stays (marked sent) for addons",
    left == 1 and h2.scans[newest] and h2.scans[newest].sent == true and next(DBCollectorData.ahsold) == nil and DBCollectorData.epoch == saveD.epoch + 1)
  for k, v in pairs(saveD) do if k ~= "ah" and k ~= "ahsold" then DBCollectorData[k] = v end end    -- the rest of the tests go on
  DBCollectorData.cleared = nil
  local latest = C:LatestAuction("RP-PvP|Forever|6936|Neutral")
  check("ah: LatestAuction parses the newest scan", latest and latest.t == newest and latest.items[2589] and latest.items[2589][1] == 100
    and latest.items["15210.1017"] ~= nil)
  DBCollectorSent = nil
  AUCTION_DONE = true
end

-- dungeon runs + XP per kill (v6)
do
  local C = DBCollector
  INST = nil
  function IsInInstance() if INST then return true, "party" end return false, "none" end
  function GetInstanceInfo() return "Wailing Caverns", "party", 1, "Normal", 5, 0, false, 43 end
  function GetNumGroupMembers() return 3 end
  local rested = 400
  function GetXPExhaustion() return rested end
  COMBATLOG_XPGAIN_FIRSTPERSON = "%s dies, you gain %d experience."
  units.target = { guid = "Creature-0-1-43-1-3840-0000AA", name = "Druid of the Fang", lvl = 19 }
  fire("PLAYER_TARGET_CHANGED")
  units.player = { lvl = 20 }
  INST = true
  fire("PLAYER_ENTERING_WORLD")
  local r = C:CurrentRun()
  check("run: starts on entering a dungeon (map, name, level, group)", r and r.m == 43 and r.n == "Wailing Caverns" and r.g == 3 and r.inAt)
  advance(90)
  fire("CHAT_MSG_COMBAT_XP_GAIN", "Druid of the Fang dies, you gain 120 experience. (+40 exp Rested bonus)")
  rested = 0
  fire("CHAT_MSG_COMBAT_XP_GAIN", "Druid of the Fang dies, you gain 80 experience.")
  local kx = DBCollectorData.kxp[3840]
  check("kxp: XP per kill by level:group, rested bonus kept apart", kx and kx["20:3"] and kx["20:3"].n == 2 and kx["20:3"].s == 200 and kx["20:3"].r == 40)
  loot = { { guid = "Creature-0-1-43-1-3840-0000AA", money = true, txt = "1 Silver 5 Copper" },
           { guid = "Creature-0-1-43-1-3840-0000AA", link = link(6446, "Snakeskin Bag"), qty = 1 } }
  fire("LOOT_OPENED"); fire("LOOT_CLOSED"); fire("LOOT_OPENED"); fire("LOOT_CLOSED")
  check("run: coin + items looted inside, each slot once", r.cp == 105 and r.it[6446] == 1)
  fire("ENCOUNTER_END", 585, "Lady Anacondra", 1, 3, 1)
  fire("ENCOUNTER_END", 586, "Lord Cobrahn", 1, 3, 0)
  fire("BOSS_KILL", 585, "Lady Anacondra")
  fire("QUEST_TURNED_IN", 914, 2500, 1500)
  fire("PLAYER_DEAD")
  check("run: boss kills with time (wipes ignored), quests, deaths", r.b[585] and r.b[586] == nil and r.last == 585 and r.qxp == 2500 and r.qc == 1500 and r.dd == 1)
  check("run: kills + XP", r.k == 2 and r.xp == 200 and r.rb == 40)
  INST = nil
  fire("ZONE_CHANGED_NEW_AREA")
  check("run: still open right after leaving", C:CurrentRun() == r and r.out ~= nil)
  advance(16 * 60)
  local key
  for k in pairs(DBCollectorData.drun) do key = k end
  check("run: closed 15 min after leaving, saved in drun", C:CurrentRun() == nil and key and DBCollectorData.drun[key].act >= 90 and DBCollectorData.drun[key].lv0 == 20 and DBCollectorData.drun[key].inAt == nil)
  units.target, units.player = nil, nil
end

-- v7: gossip gifts + soft-interact objects
do
  local oldG = UnitGUID
  UnitGUID = function(u) if u == "npc" then return "Creature-0-1-1-1-3616-0" end return oldG(u) end
  units.npc = { guid = "Creature-0-1-1-1-3616-0", name = "Onu", lvl = 55 }
  fire("GOSSIP_SHOW")
  hooks.SelectOption(1)
  fire("CHAT_MSG_LOOT", "You receive item: |cffffffff|Hitem:282337::::::::55:::::|h[Befouled Water Globe]|h|r.")
  check("gift: item after a gossip pick", DBCollectorData.gift.c3616 and DBCollectorData.gift.c3616[282337] == 1)
  hooks.SelectOption(1); fire("MERCHANT_SHOW")
  fire("CHAT_MSG_LOOT", "You receive item: |cffffffff|Hitem:159::::::::55:::::|h[Refreshing Spring Water]|h|r.")
  check("gift: a purchase after opening the shop is not a gift", DBCollectorData.gift.c3616[159] == nil)
  hooks.SelectOption(1); advance(10)
  fire("CHAT_MSG_LOOT", "You receive item: |cffffffff|Hitem:160::::::::55:::::|h[Something]|h|r.")
  check("gift: too late is not a gift", DBCollectorData.gift.c3616[160] == nil)
  units.softinteract = { guid = "GameObject-0-1-1-1-700001-0", name = "Shen'dralar Vault Switch" }
  fire("PLAYER_SOFT_INTERACT_CHANGED", nil, "GameObject-0-1-1-1-700001-0")
  check("soft interact: object spot + name", DBCollectorData.sp["o:700001"] and DBCollectorData.obj[700001] and DBCollectorData.obj[700001][1] == "Shen'dralar Vault Switch")
  -- (audit 2026-12-13) a gossip object is named by its own name, not by whatever the soft target is
  units.softinteract = { guid = "GameObject-0-1-1-1-700009-0", name = "Mailbox" }
  UnitGUID = function(u) if u == "npc" then return "GameObject-0-1-1-1-700002-0" end return oldG(u) end
  units.npc = { guid = "GameObject-0-1-1-1-700002-0", name = "Ancient Shrine" }
  fire("GOSSIP_SHOW")
  check("gossip object keeps its own name", DBCollectorData.obj[700002] and DBCollectorData.obj[700002][1] == "Ancient Shrine")
  -- an innkeeper's gossip, then corpse loot / a roll: not a gift; a "x5" hand-over counts 5
  UnitGUID = function(u) if u == "npc" then return "Creature-0-1-1-1-6929-0" end return oldG(u) end
  units.npc = { guid = "Creature-0-1-1-1-6929-0", name = "Innkeeper Gryshka", lvl = 30 }
  fire("GOSSIP_SHOW"); hooks.SelectOption(1); fire("CONFIRM_BINDER")
  fire("CHAT_MSG_LOOT", "You receive item: |cffffffff|Hitem:4306::::::::55:::::|h[Silk Cloth]|h|r.")
  check("gift: setting your hearthstone isn't a hand-over", not (DBCollectorData.gift.c6929 or {})[4306])
  hooks.SelectOption(1); fire("LOOT_OPENED"); fire("LOOT_CLOSED")
  fire("CHAT_MSG_LOOT", "You receive item: |cffffffff|Hitem:4306::::::::55:::::|h[Silk Cloth]|h|r.")
  check("gift: an item after a loot window isn't a hand-over", not (DBCollectorData.gift.c6929 or {})[4306])
  hooks.SelectOption(1)
  fire("CHAT_MSG_LOOT", "You receive loot: |cffffffff|Hitem:4306::::::::55:::::|h[Silk Cloth]|h|r.")
  check("gift: a 'You receive loot' line (corpse, roll) isn't a hand-over", not (DBCollectorData.gift.c6929 or {})[4306])
  hooks.SelectOption(1)
  fire("CHAT_MSG_LOOT", "You receive item: |cffffffff|Hitem:4306::::::::55:::::|h[Silk Cloth]|h|rx5.")
  check("gift: a stack counts its size", (DBCollectorData.gift.c6929 or {})[4306] == 5)
  units.npc = nil; UnitGUID = oldG
  units.softinteract = nil
end

-- (Ivy #10) install check
do
  local addons = { ForeverDB = { v = "2026.12.13.300", on = 1 }, ForeverDB_Collector = { v = "2026.12.13.300", on = 1 },
    Questicus = { v = "1", on = 1, deps = { "ForeverDB" }, opt = { "ForeverDB_Nav" } } }
  local order = { "ForeverDB", "ForeverDB_Collector", "Questicus" }
  local oldBuild = GetBuildInfo
  GetNumAddOns = function() return #order end
  GetAddOnInfo = function(x)
    local name = type(x) == "number" and order[x] or x
    if not addons[name] then return name, name, "", false, "MISSING" end
    return name, name, "", true, nil
  end
  GetAddOnEnableState = function(_, name) return addons[name] and addons[name].on * 2 or 0 end
  GetAddOnMetadata = function(name, f) return f == "Version" and addons[name] and addons[name].v or nil end
  GetAddOnDependencies = function(i) local a = addons[order[i]]; return unpack(a.deps or {}) end
  GetAddOnOptionalDependencies = function(i) local a = addons[order[i]]; return unpack(a.opt or {}) end
  local iss = C:CheckInstall(true)
  check("install check: an optional folder that isn't installed is fine", #iss == 0)
  addons.Questicus.deps = { "ForeverDB", "ForeverDB_Nav" }
  iss = C:CheckInstall(true)
  check("install check: a missing ForeverDB_Nav another addon requires is named", #iss == 1 and iss[1]:find("Questicus uses ForeverDB_Nav"))
  local said = 0
  local real = DEFAULT_CHAT_FRAME.AddMessage
  DEFAULT_CHAT_FRAME.AddMessage = function(self, m) said = said + 1; return real(self, m) end
  C:CheckInstall(true)
  DEFAULT_CHAT_FRAME.AddMessage = real
  check("install check: the same problems aren't said again at the next /reload", said == 0)
  check("install check: its memory isn't in the uploaded data", DBCollectorData.installSaid == nil and DBCollectorData.installAt == nil
    and type(DBCollectorLocal) == "table" and DBCollectorLocal.installSaid)
  addons.ForeverDB_Nav = { v = "x", on = 1 }
  check("install check: all in place = nothing said", #C:CheckInstall(true) == 0)
  addons.ForeverDB.v = "2026.12.12.200"
  iss = C:CheckInstall(true)
  check("install check: folders from different builds", #iss == 1 and iss[1]:find("different builds"))
  addons.ForeverDB.v = "2026.12.13.300"; addons.ForeverDB.on = 0
  iss = C:CheckInstall(true)
  check("install check: ForeverDB switched off", #iss == 1 and iss[1]:find("switched off"))
  addons.ForeverDB = nil
  GetBuildInfo = function() return "1.15.7", "1" end
  iss = C:CheckInstall(true)
  check("install check: the wrong game and a missing ForeverDB", #iss == 2 and iss[1]:find("1.15.7") and iss[2]:find("isn't installed"))
  GetBuildInfo = oldBuild
  GetNumAddOns, GetAddOnInfo, GetAddOnEnableState, GetAddOnMetadata, GetAddOnDependencies, GetAddOnOptionalDependencies = nil, nil, nil, nil, nil, nil
end

-- the audit of 2026-12-26: one fix, one check
do
  local d, realInfo, realSrc, realUnits = DBCollectorData, GetLootSlotInfo, GetLootSourceInfo, units
  units = {}
  local function open(slots) loot = slots; fire("LOOT_OPENED"); fire("LOOT_CLOSED") end
  local function obj(id, n) return "GameObject-0-1-2-3-" .. id .. "-" .. n end
  -- names of looted objects
  local tip
  GameTooltip = { IsShown = function() return tip ~= nil end, GetTooltipData = function() return tip end }
  GameTooltipTextLeft1 = { GetText = function() return "Someplayer the Patient" end }
  tip = { guid = "Player-1-1", lines = { { leftText = "Someplayer the Patient" } } }
  open({ { link = link(9001, "Forever Thing"), guid = obj(88001, "A") } })
  check("audit D1: a tooltip on somebody else never names the chest", d.obj[88001] == nil and d.loot["o:88001"].n == 1)
  tip = { guid = obj(88002, "A"), lines = { { leftText = "Old Chest" } } }
  open({ { link = link(9001, "Forever Thing"), guid = obj(88002, "A") } })
  check("audit D1: the tooltip of that very chest does", d.obj[88002] and d.obj[88002][1] == "Old Chest")
  tip = nil
  -- coin in another language, coin nobody can read, coin of several corpses
  GOLD_AMOUNT, SILVER_AMOUNT, COPPER_AMOUNT = "%d Gold", "%d Silber", "%d Kupfer"
  open({ { money = true, txt = "5 Silber\n20 Kupfer", guid = cguid(88010, "A") } })
  check("audit D2: coin is read in the client's own words", d.gold[88010].c == 520 and d.gold[88010].n == 1)
  open({ { money = true, txt = "5 ??", guid = cguid(88011, "A") } })
  check("audit D2: coin that can't be read is not a kill without coin", d.gold[88011] == nil and d.loot["c:88011"].n == 1)
  GOLD_AMOUNT, SILVER_AMOUNT, COPPER_AMOUNT = nil, nil, nil
  GetLootSourceInfo = function() return cguid(88012, "A"), 10, cguid(88012, "B"), 20 end
  open({ { money = true, txt = "30 Copper", guid = cguid(88012, "A") } })
  check("audit D12: one slot with the coin of two corpses is shared out", d.gold[88012].c == 30 and d.gold[88012].n == 2 and d.gold[88012].lo == 10)
  GetLootSourceInfo = realSrc
  -- picking pockets, gathering in another language
  local realSpell = GetSpellInfo
  GetSpellInfo = function(id) return id == 921 and "Taschendiebstahl" or (id == 8613 or id == 8617) and "K\195\188rschnerei" or "Etwas" end
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", nil, 921)
  open({ { link = link(16884, "Sturdy Junkbox"), guid = cguid(88020, "A") } })
  check("audit D3: a picked pocket is no kill loot", d.loot["c:88020"] == nil and d.gold[88020] == nil)
  open({ { link = link(9001, "Forever Thing"), guid = cguid(88020, "A") } })
  check("audit D3: and the same creature's real loot still counts", d.loot["c:88020"].n == 1 and d.loot["c:88020"].i[9001] == 1)
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", nil, 8617)
  open({ { link = link(2318, "Light Leather"), guid = cguid(88021, "A") } })
  check("audit D6: skinning is skinning in every language and rank", d.loot["c:88021"] == nil and d.skinl[88021].n == 1)
  GetSpellInfo = realSpell
  -- rested XP
  check("audit D4: the rested part of the XP line, with and without a group", C.RestedPart("X dies, you gain 212 experience. (+100 exp Rested bonus, +12 group bonus)") == 100
    and C.RestedPart("X dies, you gain 112 experience. (+12 group bonus)") == 0 and C.RestedPart("X dies, you gain 283 experience. (+141 exp Rested bonus)") == 141
    and C.RestedPart("X dies, you gain 80 experience.") == 0)
  local realEx = GetXPExhaustion
  units.player = { lvl = 20 }; units.target = { guid = cguid(88030, "A"), name = "Rested Beast", lvl = 20 }
  fire("PLAYER_TARGET_CHANGED")
  GetXPExhaustion = function() return 900 end
  fire("CHAT_MSG_COMBAT_XP_GAIN", "Rested Beast dies, you gain 290 experience.")
  check("audit D4: rested, but the line doesn't say how much: not taken for what the kill gives", d.kxp[88030] == nil)
  GetXPExhaustion = realEx; units = {}
  -- strangers
  local n0 = #sentMsgs
  fire("CHAT_MSG_ADDON", "DBCollector", "C1", "YELL", "Stranger-Realm"); fire("CHAT_MSG_ADDON", "DBCollector", "?", "INSTANCE_CHAT", "Stranger-Realm"); advance(20)
  local to = 0 for i = n0 + 1, #sentMsgs do if sentMsgs[i][4] == "Stranger-Realm" then to = to + 1 end end
  check("audit D5: a stranger's yell or battleground chat doesn't make him one of ours", to == 0)
  -- mail: five equal sales are five, the same inbox read again later isn't more
  d.ahsold, d.ahseen = {}, {}
  GetInboxNumItems = function() return 5 end
  GetInboxInvoiceInfo = function() return "seller", "Copper Bar", "Zed", 4500, 5000, 120, 225, 0, 0, 0, 20 end
  GetInboxHeaderInfo = function() return nil, nil, "Auction House", "x", 0, 0, 29.5 end
  local function sales() local n = 0 for _, l in pairs(d.ahsold) do for _ in pairs(l) do n = n + 1 end end return n end
  fire("MAIL_INBOX_UPDATE"); local first = sales()
  advance(700); fire("MAIL_INBOX_UPDATE")
  check("audit D7: equal sales each count, once", first == 5 and sales() == 5)
  -- many inboxes of equal sales sent at different times, each opened again and again
  local wrong = 0
  for box = 1, 60 do
    d.ahsold, d.ahseen = {}, {}
    local n, left = 3 + box % 9, {}
    for i = 1, n do left[i] = 29.9 - (i - 1) * (((box * 7) % 11) * 100 + 60) / 86400 end       -- (the inbox: newest first)
    GetInboxNumItems = function() return n end
    GetInboxHeaderInfo = function(i) return nil, nil, "Auction House", "x", 0, 0, left[box % 2 == 0 and i or n + 1 - i] end
    for _ = 1, 8 do
      fire("MAIL_INBOX_UPDATE")
      T = T + 137; for i = 1, n do left[i] = left[i] - 137 / 86400 end
    end
    if sales() ~= n then wrong = wrong + 1 end
  end
  check("review: equal sales are counted right however often the mail is opened (" .. wrong .. " of 60 wrong)", wrong == 0)
  d.ahsold, d.ahseen = {}, {}
  -- a run with a logout in it
  d.drun, d.runCur = {}, nil
  INST = true; fire("PLAYER_ENTERING_WORLD"); for _ = 1, 5 do advance(60) end
  local r = C:CurrentRun(); r.k = 3
  T = T + 36000; INST = nil; fire("PLAYER_ENTERING_WORLD")
  local k, e = next(d.drun)
  check("audit D8: hours offline aren't hours in the dungeon", C:CurrentRun() == nil and e and e.act <= 400)
  -- where the player stands: north first, like ForeverDB's spawns
  UnitPosition = function() return -9465, 94, 0, 0 end
  ForeverDB.spw.c88040 = { { 0, -9470, 90 } }
  open({ { link = link(9001, "Forever Thing"), guid = cguid(88040, "A") } })
  check("audit D10: a known spawn near the player is recognised", d.sp["c:88040"] == nil)
  -- the auction house closed halfway
  local house = { "Normal|x|1|Horde", "x", "Horde", {} }
  C_AuctionHouse = { GetNumReplicateItems = function() return 100 end, GetReplicateItemInfo = function(i) if i < 40 then return "x", 1, 1, 1, true, 1, 1, 10, 1, 50, 0, "", "", "o", "o", 0, 2589 end end }
  d.ah = {}
  fire("AUCTION_HOUSE_SHOW"); fire("REPLICATE_ITEM_LIST_UPDATE")
  for _, f in ipairs(frames) do if f.OnUpdate then f.OnUpdate(f, 0.01) end end
  local houses = 0 for _, h in pairs(d.ah) do if h.scans and next(h.scans) then houses = houses + 1 end end
  check("audit D11: less than nine tenths of a house read is no scan", houses == 0)
  -- sold out, the wrong game, the next patch
  merch = { { link = link(9100, "Rare Pattern"), price = 700, stack = 1 } }
  local realM = GetMerchantItemInfo
  GetMerchantItemInfo = function() return nil, nil, 700, 1, 0 end
  local realG = UnitGUID
  UnitGUID = function() return cguid(88050, "A") end
  units.npc = { guid = cguid(88050, "A"), name = "Vendor", lvl = 20 }
  fire("MERCHANT_SHOW"); advance(1)
  check("audit D18: sold out is still a limited item", d.vend[88050] and d.vend[88050][9100][3] == 0)
  UnitGUID = function() return cguid(5111, "TR") end
  fire("TRAINER_SHOW"); check("a trainer without gossip: his place is written down", d.sp["c:5111"] ~= nil)
  GetMerchantItemInfo, UnitGUID = realM, realG; units = realUnits
  local realB = GetBuildInfo
  GetBuildInfo = function() return "12.0.7", "1" end
  local wrong = C:Enabled()
  GetBuildInfo = function() return "1.61.0", "1" end
  local iss = C:CheckInstall(true)
  check("audit D9/D17: nothing is recorded on another game; Forever's next patch is still Forever", not wrong and C:Enabled()
    and not (iss[1] or ""):find("this game client"))
  GetBuildInfo = realB
  GameTooltip, GameTooltipTextLeft1, C_AuctionHouse = nil, nil, nil
  for _, t in ipairs({ "drun", "ah", "ahsold", "ahseen" }) do d[t] = {} end
end

-- receipt: clear after sending
fire("PLAYER_LOGOUT")
local d = DBCollectorData
DBCollectorSent = { [d.id] = { e = d.epoch, s = d.saved - 5, clear = true } }
check("stale receipt ignored", C.ApplyReceipt() == false and next(d.loot) ~= nil)
DBCollectorSent = { [d.id] = { e = d.epoch, s = d.saved, clear = true } }
fire("PLAYER_LOGIN")
check("receipt clears the batch", next(d.loot) == nil and next(d.npc) == nil and d.epoch == 2)
check("no error inside handlers", C.lastError == nil)
if C.lastError then print(C.lastError) end
C.Command("")
-- a second, same-version copy must not replace the first
load(); check("second copy steps aside", DBCollector == C)
print(fails == 0 and "ALL OK" or (fails .. " FAILED")); os.exit(fails == 0 and 0 or 1)
