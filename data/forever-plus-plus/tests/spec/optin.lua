-- Real declarations and startup with game side effects replaced by counters.
local T = ...
local eq = T.eq

local function login(db, level, intact, char)
    local writes, handlers, deferred = 0, 0, {}
    local ns, env, broken = T.Whole(function(e)
        e.ForeverPlusPlusDB, e.ForeverPlusPlusCharDB = db, char or {}
        e.SlashCmdList = {}
        local function write() writes = writes + 1 end
        e.CreateMacro, e.EditMacro, e.DeleteMacro = write, write, write
        e.SetBinding, e.SaveBindings, e.SetOverrideBindingClick = write, write, write
        e.UnitGUID = function() return "Player-1" end
        e.UnitFactionGroup = function() return "Alliance" end
        e.GetRealmName = function() return "Realm" end
        e.UnitName = function() return "Player" end
        e.C_AddOns.GetAddOnMetadata = function() return "1.10.0" end
        e.C_Timer = {
            NewTimer = function() return { Cancel = function() end } end,
            After = function(_, fn) deferred[#deferred + 1] = fn end,
        }
        e.seterrorhandler = function() handlers = handlers + 1 end
        e.C_CVar = {
            GetCVar = function(k) if k == "taintLog" then return level end end,
            GetCVarDefault = function() return "0" end,
            SetCVar = function() writes = writes + 1 end,
        }
    end)
    assert(#broken == 0, table.concat(broken))
    -- For active-profile fixtures, isolate the selected logic from the game.
    -- Also exercise full unmodified module callbacks on a fresh install and reload.
    if not intact then
        for _, m in pairs(ns.modules) do
            for _, p in ipairs(m.parts or {}) do
                p.OnLoad, p.IsAvailable, p.OnEnable = nil, nil, nil
                p.OnDisable = nil
            end
            m.OnEnable, m.IsAvailable = nil, nil
            if m.name ~= "SmartBuff" then m.OnDisable = nil end
            if m.name ~= "Debug" and m.name ~= "ErrorCatcher" then m.OnLoad = nil end
        end
    end
    ns.RefreshSetting = function() end
    ns.Start()
    for _, fn in ipairs(deferred) do fn() end
    eq(writes, 0, "startup: no macro, binding or CVar writes with taintLog at " .. level)
    eq(handlers, 0, "startup: no handler installed before consent")
    return ns, env
end

for _, level in ipairs({ "0", "1", "2" }) do
    local ns = login({ version = 50, preset = "off", settings = {
        Macros = { enabled = true, smartBuff = false, restore = true, restoreMana = false },
    } }, level)
    eq(ns.modules.Macros.db.enabled, true, "a health macro stays on")
    eq(ns.modules.SmartBuff.db.enabled, false, "without Smart Buff")
    eq(ns.modules.ErrorCatcher.db.saved.session, 0, "off: no diagnostic session")
    local starts = 0
    ns.modules.SmartBuff.OnEnable = function() starts = starts + 1 end
    ns.SettingsModel.ResetModule("Macros")
    eq(starts, 0, "module reset never starts the dormant writer")
    eq(ns.modules.Macros.enabled, false, "reset uses the preset")
end

local function quiet(ns, why)
    local on = 0
    for _, module in pairs(ns.modules) do
        if not (module.alwaysOn or module.unavailable) and (module.db.enabled or module.enabled) then
            on = on + 1
        end
    end
    eq(on, 0, why)
end

local account, character = {}, {}
quiet(login(account, "2", true, character), "full startup")
quiet(login(account, "2", true, character), "full reload")
quiet(login({ version = 50, profiles = { p = { name = "Alt", preset = "off" } },
    characters = { ["Player-1"] = { moved = true, profile = "p" } },
    settings = { ErrorCatcher = { enabled = true } } }, "2", true, { version = 50 }),
    "alt assignment takes priority over saved default before login")

local db = {}
local fresh = login(db, "2")
quiet(fresh, "first login before welcome")
local choices, cancel
fresh.ConfirmButtons = function(_, _, buttons, dismiss) choices, cancel = buttons, dismiss end
local welcomes = 0
fresh.SettingsUI.ShowWelcome = function() welcomes = welcomes + 1 end
fresh.OfferPresets()
eq(welcomes, 1, "a fresh install's first login shows the welcome window")
quiet(fresh, "the welcome window open, nothing picked")
fresh.OfferPresets()
eq(welcomes, 1, "and never again")
local cards = fresh.SettingsModel.WelcomeCards()
eq(cards[1].preset, "off", "welcome: All Modules Off first")
eq(cards[1].on, 0, "welcome: which turns nothing on")
eq(#cards[1].names, 0, "welcome: and names nothing")
eq(cards[2].recommended and cards[2].preset, nil, "welcome: then Recommended Defaults, no preset")
eq(cards[3].preset, "developer", "welcome: then every other preset")
eq(#cards, #fresh.Presets.List() + 1, "welcome: a card for each")
eq(cards[3].total, cards[2].total, "welcome: counted out of the same modules")
eq(cards[3].on > cards[2].on, true, "welcome: the developer's turn on more")
for _, name in ipairs(cards[3].names) do
    for _, other in ipairs(cards[2].names) do
        eq(name ~= other, true, "welcome: and name only what they add")
    end
end
-- With the controller interface on it's a popup, which the controller's buttons reach.
fresh.db.pickPreset = true
fresh.Gamepad.On = function() return true end
fresh.OfferPresets()
eq(welcomes, 1, "controller: no window")
eq(cancel, fresh.L.PRESETS_OFF, "Escape keeps the off base")
quiet(login(db, "2"), "second character on the same account")
choices[1].fn()
eq(db.preset, nil, "Recommended is an affirmative action")
do -- the count on its card is what it turned on
    local on = 0
    for _, name in ipairs(fresh.SettingsModel.All()) do
        on = on + (fresh.modules[name].db.enabled and 1 or 0)
    end
    eq(on, cards[2].on, "welcome: as many modules on as the card said")
end
eq(fresh.modules.CompatibleAddons.db.enabled, true, "Recommended permits integrations")
local blank = fresh.Profiles.Create("Blank")
eq(fresh.Profiles.Preset(blank), "off", "a blank profile uses the off base")
local copy = fresh.Profiles.Create("Copy", "default")
eq(fresh.Profiles.Preset(copy), nil, "copy keeps Recommended")
fresh.Profiles.Switch(blank)
quiet(fresh, "switch to blank")
fresh.Profiles.Switch(copy)
fresh.UsePreset("off")
quiet(fresh, "explicit off reset")

for _, version in ipairs({ 9, 50 }) do
    local old = login({ version = version, settings = { HideFilterReset = { enabled = false }, WorldMap = { enabled = false } } }, "0")
    eq(old.modules.CompatibleAddons.db.enabled, true, "sparse existing profiles retain defaults")
    eq(old.modules.WorldMap.db.enabled, false, "upgrade keeps explicit off")
end
local old = login({ version = 50, preset = "off", settings = { ItemMarks = { enabled = true } },
    profiles = {
        p1 = { name = "Disabled", preset = "off", settings = { WorldMap = { enabled = true },
            CompatibleAddons = { enabled = false } } },
        p2 = { name = "Allowed", preset = "off", settings = { Bags = { enabled = true } } },
    } }, "1")
eq(old.modules.CompatibleAddons.db.enabled, true, "existing consumer keeps its permission")
eq(old.db.profiles.p1.settings.CompatibleAddons.enabled, false, "explicit denial wins")
eq(old.db.profiles.p2.settings.CompatibleAddons.enabled, true, "named profile keeps its permission")
old.UsePreset("off")
quiet(login(old.db, "1"), "upgrade never replays after an off reset")
local dev = login({ version = 50, preset = "developer", settings = { Macros = { enabled = false } } }, "1")
eq(dev.modules.SmartBuff.db.enabled, false, "explicit off wins over Developer")

local single, env = login({}, "1")
single.Print = function() end
local function start(name, key, tool)
    local started = {}
    for _, part in ipairs(single.modules[name].parts) do
        part.OnEnable = function() started[#started + 1] = part.key end
    end
    if tool == "alias" then
        env.SlashCmdList.FOREVERPLUSPLUS("toggle UpgradeArrows")
    elseif tool then
        single.SettingsModel.TurnOnTool(single.SettingsModel.Tool(name .. "/" .. key))
    else
        single.Switch(name .. ":" .. key).Set(true)
    end
    eq(table.concat(started, ","), key, "only requested part ever starts: " .. key)
    single.UsePreset("off")
end
start("ItemMarks", "upgradeArrows", true)
start("ItemMarks", "upgradeArrows", "alias")
start("ItemMarks", "upgradeArrows")
start("Vendors", "bulkBuy")
start("Bags", "bagSlotCounter")
start("Loot", "lootLog")

-- Focus and Mark takes part in sibling consent as any part does.
local setup = login({}, "0")
local markers = setup.modules.TargetMarkers
local focus = setup.PartControl(markers, "focusMark")
focus.Set(true)
eq(markers.db.enabled and markers.db.focusMark, true, "its checkbox starts the part")
eq(markers.db.ring, false, "a marker never starts the inherited ring")
setup.SetEnabled("TargetMarkers", false)
local only
setup.ConfirmChoice = function(_, _, _, first) only = first end
setup.Switch("TargetMarkers:ring").Set(true)
eq(markers.db.enabled, false, "pending marker waits for consent")
eq(markers.db.focusMark, true, "cancel preserves the part")
only()
eq(markers.db.focusMark, false, "only the ring leaves Focus and Mark off")
eq(markers.db.ring, true, "only the ring starts")
