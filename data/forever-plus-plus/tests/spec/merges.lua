-- The 2.0.0 module merges (Store.Move, layouts 12 and up), end to end: a saved file as 1.10.0 left
-- it (layout 11), brought up to date by the real moves from the real module files, and read back as
-- the merged module reads it; the same old settings imported as a 1.10.0 export; and a profile based
-- on a preset. Each merge keeps one old module's internal name and turns the others into its parts
-- or options, so nothing the player had on goes off and nothing they had off comes on.
local T = ...
local eq, same = T.eq, T.same

local ns, _, broken = T.Whole()
eq(table.concat(broken, "\n  "), "", "merges: every file loads")

local Store = ns.Store
ns.Call = function(fn, ...) return fn(...) end

-- A 1.10.0 file: layout 11, Default's settings, and optionally a profile `p` with its own settings
-- and preset.
local function file(settings, profile)
    local db = { version = 11, settings = settings or {}, data = {} }
    if profile then
        db.profiles = { p = { name = "P", preset = profile.preset, settings = profile.settings or {}, data = {} } }
    end
    Store.Upgrade(db, { version = 11 })
    return db
end

-- What a module reads afterwards in a profile (nil for Default).
local function read(db, name, id)
    local module = ns.modules[name]
    local saved = Store.profile
    Store.profile = id
    local view = Store.Load(db, {}, name, module.defaults, module.perCharacter, nil, module.perProfile,
        module.follows)
    local values = {}
    for key, default in pairs(module.defaults) do
        if type(default) ~= "table" then
            values[key] = view[key]
        end
    end
    Store.profile = saved
    return values
end

-- A profile's settings without the looks Store.Keep saves for whoever already plays: no merge's.
-- A module with nothing else saved is gone too.
local function unkept(settings)
    local out = {}
    for name, values in pairs(settings or {}) do
        local kept, own = Store.KEPT[name], {}
        for key, value in pairs(values) do
            if not (kept and kept[key] == value) then
                own[key] = value
            end
        end
        out[name] = (not kept or next(own) ~= nil) and own or nil
    end
    return out
end

-- A 1.10.0 export of these settings, imported now.
local function import(settings)
    return unkept(ns.ProfileShare.Validate({ v = 1, name = "Old", s = settings }).settings)
end

-- What the profile keeps saved for a module (what the player chose), not what it reads.
local function saved(db, name, id)
    local root = Store.Root(db, id)
    return unkept(root.settings)[name]
end

-- Every old name is gone from every table kept by module name.
local function gone(db, names, label)
    for _, root in ipairs(Store.Roots(db)) do
        for _, name in ipairs(names) do
            eq(root.settings[name] == nil and (root.data[name] == nil), true, label .. ": nothing is left of " .. name)
        end
    end
end

-- E1 to E3 (layouts 12 to 14) and layout 41: Chat Window -------------------------------------------
-- Layouts 12 to 14 made three modules of parts that were never released: Chat Tabs (ChatTabResize:
-- Resizable Chat Tabs, on, with Hide Chat Tabs and the two Combat Log Tab modules, off), Chat
-- Buttons (ChatButtonsEveryTab: Chat Buttons on Every Tab and Social Button, on, with Hide Chat
-- Buttons, off), and Chat Edit Box (EditBoxOnTop, with Undimmed Edit Box, both off). Layout 41
-- opens them out: their parts become Chat Window's beside Chat Font and Keep Chat Visible (on) and
-- Chat Border (off), whose plainly named settings take their part's name.
do
    local OLD = { "ChatFont", "ChatBorder", "PersistentChat", "ChatTabResize", "HideChatTabs", "HideCombatLogTab",
        "MovableCombatLogTab", "ChatButtonsEveryTab", "HideChatButtons", "SocialButton", "EditBoxOnTop",
        "UndimmedEditBox" }
    -- Combat Log Tab, a checkbox part with its Tab dropdown since layout 48, reads as the one
    -- dropdown it was: "off", "movable", or "hidden".
    local function parts(r)
        local combatLog = r.combatLog and r.combatLogMode or "off"
        return { r.enabled, r.chatFont, r.chatBorder, r.resize, r.hideTabs, combatLog, r.everyTab,
            r.hideButtons, r.socialButton, r.editBoxOnTop, r.undimmedEditBox, r.keepVisible }
    end

    -- Everything changed from its default. Both combat log modules on was a hidden tab.
    local db = file({ ChatTabResize = { save = false }, HideChatTabs = { enabled = true },
        HideCombatLogTab = { enabled = true }, MovableCombatLogTab = { enabled = true },
        HideChatButtons = { enabled = true }, SocialButton = { enabled = false },
        UndimmedEditBox = { enabled = true }, PersistentChat = { enabled = false },
        ChatBorder = { enabled = true, color = "class", fade = false },
        ChatFont = { size = true, fontSize = 14, outline = "OUTLINE", inputBox = false } })
    local r = read(db, "ChatWindow")
    same(parts(r), { true, true, true, true, true, "hidden", true, true, false, false, true, false },
        "chat window: each part as its module was")
    eq(r.resizeSave, false, "chat window: Save to Edit Mode stays as chosen")
    same({ r.borderColor, r.borderFade }, { "class", false }, "chat window: Chat Border's settings, under its name")
    same({ r.fontResize, r.fontSize, r.fontOutline, r.fontInputBox }, { true, 14, "OUTLINE", false },
        "chat window: Chat Font's settings, under its name")
    same(saved(db, "ChatWindow"), { resizeSave = false, hideTabs = true, combatLog = true,
        combatLogMode = "hidden", hideButtons = true,
        socialButton = false, undimmedEditBox = true, keepVisible = false, chatBorder = true,
        borderColor = "class", borderFade = false, fontResize = true, fontSize = 14, fontOutline = "OUTLINE",
        fontInputBox = false }, "chat window: nothing else written")
    gone(db, OLD, "chat window")

    -- The Minimap Button's picks, kept by module name: each goes to its own part through both
    -- rounds, never to the first part of the module in between.
    db = { version = 11, settings = {}, data = { MinimapButton = { quickToggles = { ChatTabResize = true,
        HideChatTabs = true, HideChatButtons = false, SocialButton = true, UndimmedEditBox = true,
        QuestLevels = false, FishingCast = true, FishingKey = false } } } }
    Store.Upgrade(db, { version = 11 })
    same(db.data.MinimapButton.quickToggles, { ["ChatWindow:resize"] = true, ["ChatWindow:hideTabs"] = true,
        ["ChatWindow:hideButtons"] = false, ["ChatWindow:socialButton"] = true,
        ["ChatWindow:undimmedEditBox"] = true, ["QuestDetails:questLevels"] = false,
        ["FishingKey:doubleClick"] = true, ["FishingKey:modeKey"] = false },
        "merges: a quick toggle pick follows its module to its part through two rounds")

    -- The tabs: each alone, with Resizable Chat Tabs off.
    db = file({ ChatTabResize = { enabled = false }, HideChatTabs = { enabled = true } })
    same(parts(read(db, "ChatWindow")), { true, true, false, false, true, "off", true, false, true, false, false, true },
        "chat window: Hide Chat Tabs alone")
    db = file({ ChatTabResize = { enabled = false }, HideCombatLogTab = { enabled = true } })
    same(parts(read(db, "ChatWindow")), { true, true, false, false, false, "hidden", true, false, true, false, false, true },
        "chat window: Hide Combat Log Tab alone")
    db = file({ ChatTabResize = { enabled = false }, MovableCombatLogTab = { enabled = true } })
    same(parts(read(db, "ChatWindow")), { true, true, false, false, false, "movable", true, false, true, false, false, true },
        "chat window: Movable Combat Log Tab alone")
    db = file({ ChatTabResize = { enabled = false } })
    same(parts(read(db, "ChatWindow")), { true, true, false, false, false, "off", true, false, true, false, false, true },
        "chat window: Resizable Chat Tabs off is its part off")

    -- The buttons.
    db = file({ ChatButtonsEveryTab = { enabled = false }, HideChatButtons = { enabled = true },
        SocialButton = { enabled = false } })
    same(parts(read(db, "ChatWindow")), { true, true, false, true, false, "off", false, true, false, false, false, true },
        "chat window: Hide Chat Buttons alone")
    db = file({ ChatButtonsEveryTab = { enabled = false } })
    same(parts(read(db, "ChatWindow")), { true, true, false, true, false, "off", false, false, true, false, false, true },
        "chat window: Social Button alone (its default)")

    -- The edit box.
    db = file({ EditBoxOnTop = { enabled = true } })
    same(parts(read(db, "ChatWindow")), { true, true, false, true, false, "off", true, false, true, true, false, true },
        "chat window: Edit Box on Top alone")
    db = file({ UndimmedEditBox = { enabled = true } })
    same(parts(read(db, "ChatWindow")), { true, true, false, true, false, "off", true, false, true, false, true, true },
        "chat window: Undimmed Edit Box alone")

    -- All off: the module goes off, and its parts stay as new for the day it's turned on.
    db = file({ ChatFont = { enabled = false }, ChatTabResize = { enabled = false },
        ChatButtonsEveryTab = { enabled = false }, SocialButton = { enabled = false },
        PersistentChat = { enabled = false } })
    same(parts(read(db, "ChatWindow")), { false, true, false, true, false, "off", true, false, true, false, false, true },
        "chat window: all off is the module off, its parts as new")
    same(saved(db, "ChatWindow"), { enabled = false }, "chat window: with only that saved")

    -- Nothing saved: the defaults, and nothing made up.
    db = file({})
    eq(saved(db, "ChatWindow"), nil, "chat window: nothing saved, nothing written")
    same(parts(read(db, "ChatWindow")), { true, true, false, true, false, "off", true, false, true, false, false, true },
        "chat window: reads its defaults")
    gone(db, OLD, "chat window, nothing saved")

    -- A 1.10.0 export.
    same(import({ ChatTabResize = { enabled = false }, MovableCombatLogTab = { enabled = true },
        ChatBorder = { enabled = true, style = "gold" } }).ChatWindow,
        { resize = false, combatLog = true, chatBorder = true, borderStyle = "gold" },
        "chat window: an old export imports as it was")
    eq(import({ HideChatTabs = { enabled = true } }).HideChatTabs, nil, "chat window: with no old name left")

    -- A profile on All Modules Off: unset was off for every one.
    db = file({}, { preset = "off", settings = { HideChatTabs = { enabled = true } } })
    same(parts(read(db, "ChatWindow", "p")),
        { true, false, false, false, true, "off", false, false, false, false, false, false },
        "chat window: on All Modules Off, Hide Chat Tabs alone on is Hide Tabs alone")
    db = file({}, { preset = "off" })
    eq(saved(db, "ChatWindow", "p"), nil, "chat window: and nothing on writes nothing")
    eq(read(db, "ChatWindow", "p").enabled, false, "chat window: so it reads the preset's off")

    -- Developer's Defaults had Chat Border's Fade with Chat off, as its part has.
    db = file({}, { preset = "developer", settings = { ChatBorder = { enabled = true } } })
    r = read(db, "ChatWindow", "p")
    same({ r.chatBorder, r.borderFade }, { true, false }, "chat window: Developer's Defaults still has the border's fade off")

    -- A file from between the layouts (the three modules with their parts), as only a tester has.
    db = { version = 40, settings = { ChatTabResize = { hideTabs = true, combatLog = "movable", save = false },
        ChatButtonsEveryTab = { everyTab = false }, EditBoxOnTop = { enabled = true, undimmed = true } } }
    Store.Upgrade(db, { version = 40 })
    r = read(db, "ChatWindow")
    same(parts(r), { true, true, false, true, true, "movable", false, false, true, true, true, true },
        "chat window: the three modules' parts open out")
    eq(r.resizeSave, false, "chat window: with Save to Edit Mode")
    gone(db, OLD, "chat window, between layouts")

    -- A file from before layout 48, with the part a dropdown: Default is the part off.
    for choice, want in pairs({ off = "off", movable = "movable", hidden = "hidden" }) do
        db = { version = 47, settings = { ChatWindow = { combatLog = choice } } }
        Store.Upgrade(db, { version = 47 })
        eq(parts(read(db, "ChatWindow"))[6], want, "chat window: Combat Log Tab's " .. choice .. " as a checkbox")
        eq(type((saved(db, "ChatWindow") or {}).combatLog), choice == "off" and "nil" or "boolean",
            "chat window: Combat Log Tab's " .. choice .. " saved as a checkbox")
    end

    -- The old names lead to the parts, the combat log's two to its one part.
    local to = Store.MovedModule("HideCombatLogTab")
    same({ to.module, to.part }, { "ChatWindow", "combatLog" }, "chat window: Hide Combat Log Tab")
    to = Store.MovedModule("ChatTabResize")
    same({ to.module, to.part, to.options.save }, { "ChatWindow", "resize", "resizeSave" },
        "chat window: Resizable Chat Tabs and its Save to Edit Mode")
end

-- E4 (layout 15): Fishing ----------------------------------------------------------------------------
-- Fishing Key (FishingKey) keeps its name; Fishing Cast becomes its Double-Click Cast part. Both were
-- off by default; Developer's Defaults had Fishing Cast on. Louder Bobber is one option now, and the
-- CVar values each kept go into one `saved`.
do
    local function fish(r)
        return { r.enabled, r.doubleClick, r.modeKey }
    end
    local db = { version = 11, settings = {
        FishingKey = { enabled = true, key = "BUTTON4", louderBobber = false, musicVolume = 20 },
        FishingCast = { enabled = true, speed = 300, louderBobber = true, musicVolume = 30, combatWarning = false },
    }, data = {
        FishingKey = { saved = { softTargetInteract = "1", Sound_MusicVolume = "0.6" } },
        FishingCast = { saved = { Sound_MusicVolume = "0.9", Sound_EnableSFX = "0" } },
    } }
    Store.Upgrade(db, { version = 11 })
    local r = read(db, "FishingKey")
    same(fish(r), { true, true, true }, "fishing: both on")
    eq(r.key, "BUTTON4", "fishing: the mode key's options stay")
    eq(r.speed, 300, "fishing: the cast's options come along")
    eq(r.combatWarning, false, "fishing: all of them")
    eq(r.louderBobber, true, "fishing: both on, Louder Bobber on when either had it")
    eq(r.musicVolume, 30, "fishing: at the volume of the one that had it")
    same(db.data.FishingKey.saved, { softTargetInteract = "1", Sound_MusicVolume = "0.6", Sound_EnableSFX = "0" },
        "fishing: the kept CVar values merge, the first kept for each winning")
    gone(db, { "FishingCast" }, "fishing")

    db = file({ FishingCast = { enabled = true, louderBobber = true, musicVolume = 25 } })
    r = read(db, "FishingKey")
    same(fish(r), { true, true, false }, "fishing: the cast alone")
    eq(r.louderBobber and r.musicVolume, 25, "fishing: with its Louder Bobber")
    db = file({ FishingKey = { enabled = true, louderBobber = true }, FishingCast = { louderBobber = false } })
    r = read(db, "FishingKey")
    same(fish(r), { true, false, true }, "fishing: the mode key alone")
    eq(r.louderBobber, true, "fishing: with its own Louder Bobber")
    db = file({ FishingKey = { enabled = false }, FishingCast = { enabled = false, speed = 250 } })
    same(fish(read(db, "FishingKey")), { false, true, true }, "fishing: both off stays off")
    eq(read(db, "FishingKey").speed, 250, "fishing: keeping the cast's options")
    db = file({})
    eq(saved(db, "FishingKey"), nil, "fishing: nothing saved, nothing written")
    same(fish(read(db, "FishingKey")), { false, true, true }, "fishing: reads its defaults")

    same(import({ FishingCast = { enabled = true, speed = 500 } }).FishingKey,
        { enabled = true, modeKey = false, speed = 500 }, "fishing: an old export imports as it was")

    -- Developer's Defaults: Fishing Cast on and Fishing Key off, unset, read the same now.
    db = file({}, { preset = "developer" })
    eq(saved(db, "FishingKey", "p"), nil, "fishing: on Developer's Defaults nothing is written")
    same(fish(read(db, "FishingKey", "p")), { true, true, false }, "fishing: and it reads as it was")
    eq(read(db, "FishingKey", "p").button, true, "fishing: the button the preset had on stays on")
    db = file({}, { preset = "developer", settings = { FishingKey = { enabled = true } } })
    same(fish(read(db, "FishingKey", "p")), { true, true, true }, "fishing: both on, on Developer's Defaults")
    db = file({}, { preset = "developer", settings = { FishingCast = { enabled = false } } })
    same(fish(read(db, "FishingKey", "p")), { false, true, false }, "fishing: the preset's cast turned off stays off")
end

-- E5 (layout 29): Invites --------------------------------------------------------------------------
-- A new module: Auto Accept Invites (AutoAcceptInvites), Whisper Invite, and Auto Decline, all off
-- by default, become its parts Party Invites, Whisper Invite, and Auto Decline. Auto Decline's
-- Party Invites checkbox is Party Invites' Decline Other Invites, and its Except Friends and
-- Guildmates, for party invites, that option's own; Auto Decline keeps its own, for duels. Nobody
-- who only declined may start accepting.
do
    local function invites(r)
        return { r.partyInvites, r.friends, r.guild, r.declineOthers, r.spareFriends }
    end
    local db = file({ AutoAcceptInvites = { enabled = true, guild = true, chat = false },
        AutoDecline = { enabled = true, partyInvites = true, allowFriends = true, duels = false } })
    local r = read(db, "Invites")
    same(invites(r), { true, true, true, true, true }, "invites: both on")
    same({ r.enabled, r.autoDecline, r.allowFriends, r.duels, r.whisperInvite }, { true, true, true, false, false },
        "invites: Auto Decline keeps its own, Except Friends too, for duels")
    -- Unset, each reads its default, Global.
    same({ r.partyInvitesChat, r.autoDeclineChat, r.whisperInviteChat }, { "off", "global", "global" },
        "invites: each part's own Chat Messages")
    gone(db, { "AutoAcceptInvites", "AutoDecline", "WhisperInvite" }, "invites")

    -- Declining alone: on, declining, accepting nothing.
    db = file({ AutoDecline = { enabled = true, partyInvites = true } })
    same(invites(read(db, "Invites")), { true, false, false, true, false },
        "invites: declining alone never starts accepting")
    db = file({ AutoAcceptInvites = { enabled = false, guild = true },
        AutoDecline = { enabled = true, partyInvites = true, allowFriends = true } })
    same(invites(read(db, "Invites")), { true, false, false, true, true },
        "invites: declining but letting friends through leaves friends to the player")
    -- Party Invites checked in Auto Decline turned off declined nothing.
    db = file({ AutoDecline = { enabled = false, partyInvites = true } })
    same(invites(read(db, "Invites")), { false, true, false, false, false },
        "invites: Party Invites checked in an Auto Decline that was off declines nothing")
    same(saved(db, "Invites") or {}, {}, "invites: and writes nothing")
    -- Accepting alone.
    db = file({ AutoAcceptInvites = { enabled = true }, AutoDecline = { enabled = true } })
    r = read(db, "Invites")
    same(invites(r), { true, true, false, false, false }, "invites: accepting alone")
    eq(r.autoDecline, true, "invites: beside Auto Decline for duels")
    -- Both off.
    db = file({ AutoAcceptInvites = { enabled = false, friends = false } })
    same(invites(read(db, "Invites")), { false, false, false, false, false }, "invites: both off")
    db = file({})
    eq(saved(db, "Invites"), nil, "invites: nothing saved, nothing written")
    r = read(db, "Invites")
    same(invites(r), { false, true, false, false, false }, "invites: reads its defaults")
    eq(r.enabled, true, "invites: the module on, with every part off")

    -- Whisper Invite, with the keyword the player set.
    db = file({ WhisperInvite = { enabled = true, from = "anyone", keyword = "summon", chat = false } })
    r = read(db, "Invites")
    same({ r.whisperInvite, r.from, r.keyword, r.whisperInviteChat, r.partyInvites, r.autoDecline },
        { true, "anyone", "summon", "off", false, false }, "invites: Whisper Invite alone, with its settings")

    same(import({ AutoDecline = { enabled = true, partyInvites = true } }).Invites,
        { partyInvites = true, friends = false, declineOthers = true, autoDecline = true },
        "invites: an old export imports as it was, accepting nothing (Guildmates is off by default)")
    db = file({}, { preset = "off", settings = { AutoDecline = { enabled = true, partyInvites = true } } })
    r = read(db, "Invites", "p")
    same(invites(r), { true, false, false, true, false }, "invites: on All Modules Off too")
    eq(r.enabled, true, "invites: with the module on there")
end

-- E6: Keybind Text -----------------------------------------------------------------------------------
-- Short Keybinds (ShortKeybinds) is Keybind Text now, a part of Action Bars since layout 31; the
-- size and look (never released on their own) folded in. A player with Short Keybinds on reads
-- short keys at Blizzard's size and look, which leaves the labels' font alone, and one with it
-- off stays off.
do
    local db = file({ ShortKeybinds = { enabled = true } })
    local r = read(db, "ActionBars")
    same({ r.enabled, r.keybindText, r.short, r.keybindSize, r.keybindOutline, r.keybindSmooth },
        { true, true, true, 100, "global", "global" },
        "keybinds: Short Keybinds on reads short keys at Blizzard's size and look")
    eq(ns.Fonts.Changes(nil, r.keybindOutline, r.keybindSmooth), false,
        "keybinds: which change nothing with Text Style off")
    same(saved(db, "ActionBars"), { keybindText = true }, "keybinds: and only the part's checkbox was written")
    eq(read(file({ ShortKeybinds = { enabled = false } }), "ActionBars").keybindText, false,
        "keybinds: off stays off")
    eq(read(file({}, { preset = "developer" }), "ActionBars", "p").keybindText, true,
        "keybinds: Developer's Defaults still turns it on")
end

-- E7 (layout 18) and layout 37: Quest Details ------------------------------------------------------
-- Layout 18 made Quest Levels a part of Forever Quest Icons (ForeverQuestIcons, then titled Quest
-- Names), its `color` checkbox `levelColor` (the icons' `color` is a dropdown). Layout 37 opens
-- that out: Forever Quest Icons and Quest Levels (on by default) become Quest Details' parts beside
-- Best Quest Reward (on), Quest Reputation, and Quest Item Sparkles (off, on in Developer's
-- Defaults). The two `icon`s take their part's name. Quest Names' third part, Gray Quest Icons
-- (never released, off), goes on to Talking to NPCs (layout 55).
do
    local function names(r)
        return { r.enabled, r.foreverIcons, r.questLevels, r.bestQuestReward, r.questReputation,
            r.questItemSparkles }
    end
    local db = file({ ForeverQuestIcons = { color = "gold", log = false, icon = "star" },
        QuestLevels = { color = true }, BestQuestReward = { corner = "TOPRIGHT" },
        QuestReputation = { enabled = true, icon = "banner", show = "description" } })
    local r = read(db, "QuestDetails")
    same(names(r), { true, true, true, true, true, false }, "quest details: each part as its module was")
    same({ r.color, r.log, r.foreverIcon }, { "gold", false, "star" },
        "quest details: the icons' settings, their icon under its own name")
    eq(r.levelColor, true, "quest details: Quest Levels' color is levelColor")
    same({ r.corner, r.reputationIcon, r.show }, { "TOPRIGHT", "banner", "description" },
        "quest details: Best Quest Reward's and Quest Reputation's")
    same(saved(db, "QuestDetails"), { color = "gold", log = false, foreverIcon = "star", levelColor = true,
        corner = "TOPRIGHT", questReputation = true, reputationIcon = "banner", show = "description" },
        "quest details: nothing else written")
    gone(db, { "ForeverQuestIcons", "QuestLevels", "BestQuestReward", "QuestReputation", "QuestItemSparkles" },
        "quest details")

    db = file({ ForeverQuestIcons = { enabled = false } })
    same(names(read(db, "QuestDetails")), { true, false, true, true, false, false },
        "quest details: the icons off alone")
    db = file({ QuestLevels = { enabled = false }, BestQuestReward = { enabled = false } })
    same(names(read(db, "QuestDetails")), { true, true, false, false, false, false },
        "quest details: the icons on alone")
    db = file({ ForeverQuestIcons = { enabled = false }, QuestLevels = { enabled = false, color = true },
        BestQuestReward = { enabled = false } })
    same(names(read(db, "QuestDetails")), { false, true, true, true, false, false },
        "quest details: all off is the module off, its parts as new")
    eq(read(db, "QuestDetails").levelColor, true, "quest details: keeping Quest Levels' color")
    db = file({})
    eq(saved(db, "QuestDetails"), nil, "quest details: nothing saved, nothing written")

    same(import({ ForeverQuestIcons = { enabled = false }, QuestLevels = { color = true } }).QuestDetails,
        { foreverIcons = false, levelColor = true }, "quest details: an old export imports as it was")
    db = file({}, { preset = "off", settings = { QuestLevels = { enabled = true } } })
    same(names(read(db, "QuestDetails", "p")), { true, false, true, false, false, false },
        "quest details: on All Modules Off, Quest Levels alone on is Quest Levels alone")
    db = file({}, { preset = "developer", settings = { QuestItemSparkles = { enabled = false } } })
    r = read(db, "QuestDetails", "p")
    same({ r.questReputation, r.questItemSparkles }, { true, false },
        "quest details: Developer's Defaults still turns the two on, but for what the player set")

    -- The player's own CVar value Quest Item Sparkles kept goes along, to be put back.
    db = { version = 11, settings = { QuestItemSparkles = { enabled = true } },
        data = { QuestItemSparkles = { saved = { outlineModeShowLootEffectWhenDisabled = "0" } } } }
    Store.Upgrade(db, { version = 11 })
    same(db.data.QuestDetails, { saved = { outlineModeShowLootEffectWhenDisabled = "0" } },
        "quest details: what Quest Item Sparkles kept goes along")

    -- A file from between the two layouts (Quest Names with its parts), as only a tester has.
    db = { version = 18, settings = { ForeverQuestIcons = { questLevels = false, grayIcons = true, icon = "coin" } } }
    Store.Upgrade(db, { version = 18 })
    r = read(db, "QuestDetails")
    same(names(r), { true, true, false, true, false, false }, "quest details: Quest Names' parts open out")
    eq(r.foreverIcon, "coin", "quest details: with its settings")
    eq(read(db, "QuestGivers").grayIcons, true, "quest details: Gray Quest Icons on in Talking to NPCs")
    db = { version = 18, settings = { ForeverQuestIcons = { enabled = false, grayIcons = true },
        QuestReputation = { enabled = true } } }
    Store.Upgrade(db, { version = 18 })
    same(names(read(db, "QuestDetails")), { true, false, false, true, true, false },
        "quest details: Quest Names off is its parts off")
    eq(read(db, "QuestGivers").grayIcons, false, "quest details: Gray Quest Icons with them")

    local to = Store.MovedModule("ForeverQuestIcons")
    eq(to.module .. "." .. to.part .. "." .. to.options.icon, "QuestDetails.foreverIcons.foreverIcon",
        "quest details: Forever Quest Icons answers its old name")
end

-- Layout 19: Vendors -------------------------------------------------------------------------------
-- A new module: Auto Repair and Bulk Buy (on by default) and Auto Sell Junk and Wide Vendor Window
-- (off by default) become its parts (Store.MergeParts). Auto Repair's and Auto Sell Junk's Skip Key
-- and Chat Messages had the same keys, so each has its part's name in front.
do
    local OLD = { "AutoRepair", "AutoSellJunk", "BulkBuy", "WideVendor" }
    local function vendors(r)
        return { r.enabled, r.repair, r.sellJunk, r.bulkBuy, r.wideWindow }
    end

    local db = file({ AutoRepair = { funds = "own", skipKey = "alt", chat = false },
        AutoSellJunk = { enabled = true, buybackOnly = false, skipKey = "ctrl" }, WideVendor = { enabled = true } })
    local r = read(db, "Vendors")
    same(vendors(r), { true, true, true, true, true }, "vendors: all on")
    same({ r.funds, r.minCost, r.repairSkipKey, r.repairChat }, { "own", "0", "alt", "off" },
        "vendors: Auto Repair's settings, its Skip Key and Chat Messages under its own keys")
    same({ r.buybackOnly, r.sellJunkSkipKey, r.sellJunkChat }, { false, "ctrl", "global" },
        "vendors: and Auto Sell Junk's under its own")
    gone(db, OLD, "vendors")

    db = file({ AutoRepair = { enabled = false }, BulkBuy = { enabled = false }, WideVendor = { enabled = true } })
    same(vendors(read(db, "Vendors")), { true, false, false, false, true }, "vendors: Wide Vendor Window alone")
    db = file({ BulkBuy = { enabled = false } })
    same(vendors(read(db, "Vendors")), { true, true, false, false, false }, "vendors: Auto Repair alone")

    db = file({ AutoRepair = { enabled = false, minCost = "100" }, BulkBuy = { enabled = false } })
    same(vendors(read(db, "Vendors")), { false, true, false, true, false },
        "vendors: all off stays off, its parts as they'd be new")
    same(saved(db, "Vendors"), { enabled = false, minCost = "100" }, "vendors: with only the choices made saved")

    db = file({})
    eq(saved(db, "Vendors"), nil, "vendors: nothing saved, nothing written")
    same(vendors(read(db, "Vendors")), { true, true, false, true, false }, "vendors: reads its defaults")

    same(import({ AutoRepair = { enabled = false, skipKey = "none" }, AutoSellJunk = { enabled = true } }).Vendors,
        { repair = false, sellJunk = true, repairSkipKey = "none" }, "vendors: an old export imports as it was")
    eq(import({ BulkBuy = { enabled = false } }).BulkBuy, nil, "vendors: with no old name left")

    db = file({}, { preset = "off", settings = { AutoSellJunk = { enabled = true } } })
    same(vendors(read(db, "Vendors", "p")), { true, false, true, false, false },
        "vendors: on All Modules Off, Auto Sell Junk alone on is that part alone")
    db = file({}, { preset = "off" })
    eq(saved(db, "Vendors", "p"), nil, "vendors: and nothing on writes nothing")
    eq(read(db, "Vendors", "p").enabled, false, "vendors: so it reads the preset's off")
    db = file({}, { preset = "developer" })
    eq(saved(db, "Vendors", "p"), nil, "vendors: on Developer's Defaults nothing is written either")
    same(vendors(read(db, "Vendors", "p")), { true, true, true, true, false },
        "vendors: and Auto Sell Junk is on as the preset had the module")

    -- The Minimap Button's quick toggle picks go to the parts' switches.
    db = { version = 11, settings = {}, data = { MinimapButton = { quickToggles = { AutoRepair = false,
        WideVendor = true } } }, seenModules = { BulkBuy = "1.10.0" } }
    Store.Upgrade(db, { version = 11 })
    same(db.data.MinimapButton.quickToggles, { ["Vendors:repair"] = false, ["Vendors:wideWindow"] = true },
        "vendors: a quick toggle pick follows its module to the part's switch")
    eq(db.seenModules.BulkBuy, nil, "vendors: and the old names leave the modules seen")
    for _, id in ipairs({ "Vendors:repair", "Vendors:sellJunk", "Vendors:bulkBuy", "Vendors:wideWindow" }) do
        eq(ns.Switch(id) ~= nil, true, "vendors: " .. id .. " is a switch")
    end
    eq(ns.Switch("Vendors:repair").Group(), "loot", "vendors: Auto Repair is a Loot quick toggle still")
end

-- Layout 20: Mounts --------------------------------------------------------------------------------
-- A new module: Auto Dismount (on by default) and Mount Speed Gear (off by default) become its
-- parts. Auto Dismount's `saved` holds the player's own CVar values, and Mount Speed Gear's `worn`
-- is each character's.
do
    local function mounts(r)
        return { r.enabled, r.autoDismount, r.mountGear }
    end

    local db = file({ AutoDismount = { unshift = true }, MountGear = { enabled = true, trinketSlot = "13", chat = false } })
    local r = read(db, "Mounts")
    same(mounts(r), { true, true, true }, "mounts: both on")
    same({ r.dismount, r.unshift, r.trinketSlot, r.chat, r.gloves }, { true, true, "13", "off", true },
        "mounts: with each one's settings")
    gone(db, { "AutoDismount", "MountGear" }, "mounts")

    db = file({ AutoDismount = { enabled = false }, MountGear = { enabled = true } })
    same(mounts(read(db, "Mounts")), { true, false, true }, "mounts: Mount Speed Gear alone")
    db = file({ AutoDismount = { enabled = false } })
    same(mounts(read(db, "Mounts")), { false, true, false }, "mounts: both off stays off")
    db = file({})
    eq(saved(db, "Mounts"), nil, "mounts: nothing saved, nothing written")
    same(mounts(read(db, "Mounts")), { true, true, false }, "mounts: reads its defaults")

    same(import({ AutoDismount = { enabled = false }, MountGear = { enabled = true, boots = false } }).Mounts,
        { autoDismount = false, mountGear = true, boots = false }, "mounts: an old export imports as it was")
    db = file({}, { preset = "off", settings = { MountGear = { enabled = true } } })
    same(mounts(read(db, "Mounts", "p")), { true, false, true },
        "mounts: on All Modules Off, Mount Speed Gear alone on is that part alone")

    -- The player's own CVar values go along, and what a character has on.
    db = { version = 11, settings = {}, data = { AutoDismount = { saved = { autoStand = "0" } } } }
    local char = { version = 11, data = { MountGear = { worn = { [13] = { put = "a", back = false } } } } }
    Store.Upgrade(db, char)
    same(db.data.Mounts, { saved = { autoStand = "0" } }, "mounts: the CVar values Auto Dismount kept go along")
    eq(db.data.AutoDismount, nil, "mounts: and leave the old name")
    same(char.data.Mounts, { worn = { [13] = { put = "a", back = false } } },
        "mounts: what the character has on goes along")
    eq(char.data.MountGear, nil, "mounts: and leaves the old name")
    eq(ns.modules.Mounts.perCharacter.worn, true, "mounts: kept for each character still")
end

-- Layout 21: Minimap -------------------------------------------------------------------------------
-- A new module: Square Minimap and Hide Minimap Buttons, both off by default, become its parts.
-- With no part on by default, both off leaves the module on with its parts off, as a fresh install.
do
    local function minimap(r)
        return { r.enabled, r.square, r.hideButtons }
    end

    local db = file({ SquareMinimap = { enabled = true, gap = 10 }, HideMinimapButtons = { enabled = true, own = true } })
    local r = read(db, "Minimap")
    same(minimap(r), { true, true, true }, "minimap: both on")
    same({ r.gap, r.own, r.blizzard }, { 10, true, false }, "minimap: with each one's settings")
    gone(db, { "SquareMinimap", "HideMinimapButtons" }, "minimap")

    db = file({ HideMinimapButtons = { enabled = true } })
    same(minimap(read(db, "Minimap")), { true, false, true }, "minimap: Hide Minimap Buttons alone")
    db = file({ SquareMinimap = { enabled = false, mail = "blizzard" } })
    same(minimap(read(db, "Minimap")), { true, false, false }, "minimap: both off is the module on with nothing ticked")
    same(saved(db, "Minimap"), { mail = "blizzard" }, "minimap: with only the choice made saved")
    db = file({})
    eq(saved(db, "Minimap"), nil, "minimap: nothing saved, nothing written")

    same(import({ SquareMinimap = { enabled = true, border = "none" } }).Minimap,
        { square = true, border = "none" }, "minimap: an old export imports as it was")
    db = file({}, { preset = "developer", settings = { SquareMinimap = { enabled = false } } })
    same(minimap(read(db, "Minimap", "p")), { true, false, true },
        "minimap: on Developer's Defaults, Square Minimap turned off stays off")
    db = file({}, { preset = "developer", settings = { SquareMinimap = { enabled = false },
        HideMinimapButtons = { enabled = false } } })
    same(minimap(read(db, "Minimap", "p")), { true, false, false }, "minimap: and both turned off stay off")

    db = { version = 11, settings = {}, data = { SquareMinimap = { sun = { x = 4, y = 5 } } } }
    Store.Upgrade(db, { version = 11 })
    same(db.data.Minimap, { sun = { x = 4, y = 5 } }, "minimap: where the sun was dragged goes along")
end

-- Layout 22: Quest Givers --------------------------------------------------------------------------
-- A new module: Auto Quest and Auto Gossip, both off by default, become its parts.
do
    local function givers(r)
        return { r.enabled, r.autoQuest, r.autoGossip }
    end

    local db = file({ AutoQuest = { enabled = true, trivial = true, pauseKey = "alt" },
        AutoGossip = { enabled = true, other = true, skipKey = "none" } })
    local r = read(db, "QuestGivers")
    same(givers(r), { true, true, true }, "quest givers: both on")
    same({ r.trivial, r.pauseKey, r.other, r.skipKey, r.banker }, { true, "alt", true, "none", true },
        "quest givers: with each one's settings")
    gone(db, { "AutoQuest", "AutoGossip" }, "quest givers")

    db = file({ AutoGossip = { enabled = true } })
    same(givers(read(db, "QuestGivers")), { true, false, true }, "quest givers: Auto Gossip alone")
    db = file({})
    eq(saved(db, "QuestGivers"), nil, "quest givers: nothing saved, nothing written")
    same(givers(read(db, "QuestGivers")), { true, false, false }, "quest givers: reads its defaults")

    same(import({ AutoQuest = { enabled = true, leavePaid = false } }).QuestGivers,
        { autoQuest = true, leavePaid = false }, "quest givers: an old export imports as it was")
    db = file({}, { preset = "developer", settings = { AutoGossip = { enabled = false } } })
    r = read(db, "QuestGivers", "p")
    same(givers(r), { true, true, false }, "quest givers: on Developer's Defaults, Auto Gossip turned off stays off")
    eq(r.other, true, "quest givers: and the preset's Other NPCs is the part's option still")
    eq(ns.Switch("QuestGivers:autoQuest").Group(), "npcs", "quest givers: Auto Quest is an NPCs quick toggle still")
end

-- Layout 23: Trainers ------------------------------------------------------------------------------
-- A new module: Train All (off by default) becomes its part, beside Trainer Spells, which was
-- never released as a module, so nothing of it moves.
do
    local function trainers(r)
        return { r.enabled, r.trainerSpells, r.trainAll }
    end

    local db = file({ TrainAll = { enabled = true } })
    same(trainers(read(db, "Trainers")), { true, false, true }, "trainers: Train All on is its part on")
    gone(db, { "TrainAll" }, "trainers")
    db = file({})
    eq(saved(db, "Trainers"), nil, "trainers: nothing saved, nothing written")
    same(trainers(read(db, "Trainers")), { true, false, false }, "trainers: reads its defaults")
    same(import({ TrainAll = { enabled = true } }).Trainers, { trainAll = true },
        "trainers: an old export imports as it was")
    eq(ns.modules.Trainers.perCharacter.closed, true, "trainers: Trainer Spells' closed panel is each character's")
end

-- Layout 24: Auto Confirm -------------------------------------------------------------------------
-- Auto Confirm (off by default) becomes a part of Enchanting, a module that's gone again: layout 55
-- takes it to Item Popups, its Equipping option a part of its own.
do
    local function popups(r)
        return { r.enabled, r.autoConfirm, r.equipBind, r.easyDelete }
    end

    local db = file({ AutoConfirm = { enabled = true, bind = true } })
    local r = read(db, "ItemPopups")
    same(popups(r), { true, true, false, false }, "auto confirm: on is its part on")
    same({ r.replace, r.bind }, { true, true }, "auto confirm: with its settings")
    gone(db, { "AutoConfirm", "Enchanting" }, "auto confirm")
    same(popups(read(file({ AutoConfirm = { enabled = true, equipBind = true } }), "ItemPopups")),
        { true, true, true, false }, "auto confirm: Equipping on is its part on")
    same(popups(read(file({ AutoConfirm = { enabled = false, equipBind = true } }), "ItemPopups")),
        { true, false, false, false }, "auto confirm: Equipping did nothing with Auto Confirm off")
    db = file({})
    eq(saved(db, "ItemPopups"), nil, "auto confirm: nothing saved, nothing written")
    eq(saved(db, "Enchanting"), nil, "auto confirm: nothing left in the module that's gone")
    same(import({ AutoConfirm = { enabled = true, replace = false } }).ItemPopups,
        { autoConfirm = true, replace = false }, "auto confirm: an old export imports as it was")
end

-- Layout 25: Gathering -----------------------------------------------------------------------------
-- A new module: Keep Tracking On (GatheringTracking) and Gathering Skill Tooltips
-- (ProfessionTooltips), both on by default, become its parts.
do
    local function gathering(r)
        return { r.enabled, r.keepTracking, r.skillTooltips }
    end

    local db = file({ GatheringTracking = { track = "herbs", swap = true }, ProfessionTooltips = { show = "always" } })
    local r = read(db, "Gathering")
    same(gathering(r), { true, true, true }, "gathering: both on")
    same({ r.track, r.swap, r.show, r.mining }, { "herbs", true, "always", true }, "gathering: with each one's settings")
    gone(db, { "GatheringTracking", "ProfessionTooltips" }, "gathering")

    db = file({ GatheringTracking = { enabled = false } })
    same(gathering(read(db, "Gathering")), { true, false, true }, "gathering: Gathering Skill Tooltips alone")
    db = file({ GatheringTracking = { enabled = false }, ProfessionTooltips = { enabled = false } })
    same(gathering(read(db, "Gathering")), { false, true, true }, "gathering: both off stays off")
    db = file({})
    eq(saved(db, "Gathering"), nil, "gathering: nothing saved, nothing written")

    same(import({ ProfessionTooltips = { enabled = false, items = false } }).Gathering,
        { skillTooltips = false, items = false }, "gathering: an old export imports as it was")
    db = file({}, { preset = "developer" })
    eq(read(db, "Gathering", "p").announce, true, "gathering: Developer's Defaults still announces")

    db = { version = 11, settings = {}, data = { GatheringTracking = { saved = { Sound_EnableSFX = "1" } },
        MinimapButton = { quickToggles = { GatheringTracking = false } } } }
    Store.Upgrade(db, { version = 11 })
    same(db.data.Gathering, { saved = { Sound_EnableSFX = "1" } }, "gathering: the kept sound setting goes along")
    same(db.data.MinimapButton.quickToggles, { ["Gathering:keepTracking"] = false },
        "gathering: and the quick toggle pick follows to the part")
    eq(ns.Previews.Has(ns.modules.Gathering), true, "gathering: the tooltip preview is the module's page's still")
end

-- Layout 26: Gear Warnings -------------------------------------------------------------------------
-- A new module: Durability Warning (on by default) becomes its part, beside Low Ammo Warning, which
-- was never released as a module. The settings both have take the part's name.
do
    local function warnings(r)
        return { r.enabled, r.durability, r.lowAmmo }
    end

    local db = file({ DurabilityWarning = { threshold = 40, broken = false, sound = "bell", chat = true } })
    local r = read(db, "GearWarnings")
    same(warnings(r), { true, true, false }, "gearwarnings: Durability Warning on is its part on")
    same({ r.durabilityThreshold, r.broken, r.durabilityAlert, r.durabilitySound, r.durabilityChat },
        { 40, false, true, "bell", "addon" }, "gearwarnings: with its settings under the part's names")
    same({ r.lowAmmoThreshold, r.lowAmmoChat }, { 200, "off" }, "gearwarnings: and Low Ammo Warning's its own")
    gone(db, { "DurabilityWarning" }, "gearwarnings")

    db = file({ DurabilityWarning = { enabled = false } })
    same(warnings(read(db, "GearWarnings")), { false, true, false }, "gearwarnings: off stays off")
    db = file({})
    eq(saved(db, "GearWarnings"), nil, "gearwarnings: nothing saved, nothing written")
    same(import({ DurabilityWarning = { alert = false } }).GearWarnings,
        { durabilityAlert = false }, "gearwarnings: an old export imports as it was")
end

-- Layout 27: World Map ------------------------------------------------------------------------------
-- Hide Filter Reset (on by default) becomes a sixth part of World Map, which stays as it was.
do
    local function map(r)
        return { r.enabled, r.hideFilterReset, r.pointsOfInterest, r.zoneInfo, r.coordinates }
    end

    local db = file({ WorldMap = { zoneInfo = false } })
    same(map(read(db, "WorldMap")), { true, true, true, false, true }, "worldmap: both on, the part is on")
    same(saved(db, "WorldMap"), { zoneInfo = false }, "worldmap: and nothing more is saved")
    db = file({ HideFilterReset = { enabled = false } })
    same(map(read(db, "WorldMap")), { true, false, true, true, true }, "worldmap: Hide Filter Reset off is its part off")
    gone(db, { "HideFilterReset" }, "worldmap")

    db = file({ WorldMap = { enabled = false } })
    local r = read(db, "WorldMap")
    same(map(r), { true, true, false, false, false },
        "worldmap: with World Map off it comes on with only Hide Filter Reset")
    same({ r.unexploredAreas, r.gameIcons }, { false, false }, "worldmap: every other part off")
    db = file({ WorldMap = { enabled = false }, HideFilterReset = { enabled = false } })
    same(map(read(db, "WorldMap")), { false, false, true, true, true }, "worldmap: both off stays off")

    db = file({}, { preset = "off" })
    eq(read(db, "WorldMap", "p").enabled, false, "worldmap: All Modules Off stays off")
    same(import({ HideFilterReset = { enabled = false } }).WorldMap, { hideFilterReset = false },
        "worldmap: an old export imports as it was")
end

-- Layout 28: Chat Tools -----------------------------------------------------------------------------
-- A new module: Chat Copy, Chat History, and Chat Arrow Keys, all on by default, become its parts.
do
    local function tools(r)
        return { r.enabled, r.copy, r.history, r.arrowKeys }
    end

    local db = file({ ChatCopy = { stamps = true }, ChatHistory = { lines = 50, divider = false } })
    local r = read(db, "ChatTools")
    same(tools(r), { true, true, true, true }, "chattools: all on")
    same({ r.stamps, r.lines, r.divider }, { true, 50, false }, "chattools: with each one's settings")
    gone(db, { "ChatCopy", "ChatHistory", "ChatArrowKeys" }, "chattools")

    db = file({ ChatHistory = { enabled = false }, ChatArrowKeys = { enabled = false } })
    same(tools(read(db, "ChatTools")), { true, true, false, false }, "chattools: Chat Copy alone")
    db = file({ ChatCopy = { enabled = false }, ChatHistory = { enabled = false }, ChatArrowKeys = { enabled = false } })
    r = read(db, "ChatTools")
    same(tools(r), { true, false, false, false }, "chattools: all off stays off")
    eq(r.chatLinkTooltips, true, "chattools: beside Chat Link Tooltips, on by default and from Chat Text (layout 55)")
    db = file({})
    eq(saved(db, "ChatTools"), nil, "chattools: nothing saved, nothing written")
    same(import({ ChatArrowKeys = { enabled = false } }).ChatTools, { arrowKeys = false },
        "chattools: an old export imports as it was")

    -- Where Chat Copy's window was left, and a character's kept lines, go along under new names.
    db = { version = 11, settings = {}, data = { ChatCopy = { layout = { x = 5 } } } }
    local char = { version = 11, data = { ChatHistory = { saved = { [1] = { { "hello", 1, 1, 1 } } } } } }
    Store.Upgrade(db, char)
    same(db.data.ChatTools, { copyLayout = { x = 5 } }, "chattools: the copy window's place goes along")
    eq(char.data.ChatTools.historyLines[1][1][1], "hello", "chattools: and the character's kept chat")
    eq(char.data.ChatHistory, nil, "chattools: nothing of it left under the old name")
end

-- Layout 30: XP and Reputation Bars ----------------------------------------------------------------
-- A new module: XP Bar Text and Reputation Bar Text, both on by default, become its parts. The
-- settings both had take their part's name.
do
    local function bars(r)
        return { r.enabled, r.xpText, r.repText }
    end

    local db = file({ XPBarText = { always = false, rate = true, quests = "all" },
        RepBarText = { always = true, percent = false, solid = true, autoWatch = true } })
    local r = read(db, "XPRepBars")
    same(bars(r), { true, true, true }, "xprepbars: both on")
    same({ r.xpAlways, r.xpRate, r.quests, r.xpPercent, r.xpSolid }, { false, true, "all", true, false },
        "xprepbars: XP Bar Text's settings under its names")
    same({ r.repAlways, r.repPercent, r.repSolid, r.autoWatch, r.repRate }, { true, false, true, true, false },
        "xprepbars: and Reputation Bar Text's under its own")
    gone(db, { "XPBarText", "RepBarText" }, "xprepbars")

    db = file({ XPBarText = { enabled = false } })
    same(bars(read(db, "XPRepBars")), { true, false, true }, "xprepbars: Reputation Bar Text alone")
    db = file({ XPBarText = { enabled = false }, RepBarText = { enabled = false } })
    same(bars(read(db, "XPRepBars")), { false, true, true }, "xprepbars: both off stays off")
    db = file({})
    eq(saved(db, "XPRepBars"), nil, "xprepbars: nothing saved, nothing written")
    same(import({ RepBarText = { enabled = false, tooltip = false } }).XPRepBars,
        { repText = false, repTooltip = false }, "xprepbars: an old export imports as it was")

    db = file({}, { preset = "developer", settings = { XPBarText = { solid = false } } })
    r = read(db, "XPRepBars", "p")
    same({ r.xpRate, r.xpSolid, r.repSolid }, { true, false, true },
        "xprepbars: Developer's Defaults still reads its own, but for what the player set")
end

-- Layout 31: Action Bars ---------------------------------------------------------------------------
-- Spell Ranks (on by default), Action Bar Colors, and Short Keybinds (both off, on in Developer's
-- Defaults) become Action Bars' parts. Spell Ranks' Badge Size and Chat Messages take new names.
-- Cooldown Numbers, never released, is a new part, off.
do
    local function bars(r)
        return { r.enabled, r.spellRanks, r.colors, r.keybindText, r.cooldownNumbers }
    end
    local db = file({ SpellRanks = { size = 24, style = "tint", chat = false },
        ActionBarColors = { enabled = true, resource = false } })
    local r = read(db, "ActionBars")
    same(bars(r), { true, true, true, false, false }, "actionbars: each part as its module was")
    same({ r.rankSize, r.style, r.spellRanksChat, r.corner }, { 24, "tint", "off", "TOPRIGHT" },
        "actionbars: Spell Ranks' settings, the badge's size and chat under their new names")
    same({ r.range, r.resource }, { true, false }, "actionbars: Action Bar Colors' settings")
    gone(db, { "SpellRanks", "ActionBarColors", "ShortKeybinds" }, "actionbars")

    db = file({ SpellRanks = { enabled = false } })
    eq(read(db, "ActionBars").enabled, false, "actionbars: Spell Ranks off, the others never on, is the module off")
    db = file({ SpellRanks = { enabled = false }, ShortKeybinds = { enabled = true } })
    same(bars(read(db, "ActionBars")), { true, false, false, true, false }, "actionbars: Keybind Text alone")
    db = file({})
    eq(saved(db, "ActionBars"), nil, "actionbars: nothing saved, nothing written")
    same(import({ SpellRanks = { size = 12 }, ActionBarColors = { enabled = true } }).ActionBars,
        { colors = true, rankSize = 12 }, "actionbars: an old export imports as it was")

    db = file({}, { preset = "developer", settings = { ActionBarColors = { enabled = false } } })
    r = read(db, "ActionBars", "p")
    same({ r.colors, r.keybindText, r.spellRanks }, { false, true, true },
        "actionbars: Developer's Defaults still turns the two on, but for what the player set")
    local to = Store.MovedModule("SpellRanks")
    eq(to.module .. "." .. to.options.size, "ActionBars.rankSize", "actionbars: Spell Ranks' Badge Size by its old name")
end

-- Layout 32: Edit Mode -----------------------------------------------------------------------------
-- Edit Mode Glow (Dim Edit Mode Boxes) and Movable Framerate, both off by default, become Edit
-- Mode's parts under the keys they had. Shared Edit Mode Layout, never released, is a new part, off.
do
    local function parts(r)
        return { r.enabled, r.dimBoxes, r.framerate, r.sharedLayout }
    end
    local db = file({ EditModeGlow = { enabled = true, opacity = 15, panel = false },
        MovableFramerate = { enabled = true, moved = true, x = 12, y = -30, scale = 140 } })
    local r = read(db, "EditMode")
    same(parts(r), { true, true, true, false }, "editmode: both parts on, the new one off")
    same({ r.opacity, r.panel }, { 15, false }, "editmode: the boxes' settings")
    same({ r.moved, r.x, r.y, r.scale }, { true, 12, -30, 140 }, "editmode: where the framerate was put")
    gone(db, { "EditModeGlow", "MovableFramerate" }, "editmode")

    db = file({ MovableFramerate = { enabled = true } })
    same(parts(read(db, "EditMode")), { true, false, true, false }, "editmode: Movable Framerate alone")
    db = file({})
    eq(saved(db, "EditMode"), nil, "editmode: nothing saved, nothing written")
    same(import({ EditModeGlow = { enabled = true, opacity = 0 } }).EditMode,
        { dimBoxes = true, opacity = 0 }, "editmode: an old export imports as it was")

    db = file({}, { preset = "developer" })
    r = read(db, "EditMode", "p")
    same({ r.dimBoxes, r.opacity }, { false, 100 }, "editmode: Developer's Defaults still only sets the opacity")
end

-- Layout 33: Windows -------------------------------------------------------------------------------
-- Movable Windows (off by default, on in Developer's Defaults), AddOns List, Local Time in
-- Calendar, and Macro Icon Search (all three on) become Windows' parts. Each profile's window
-- places and sizes go along, and AddOns List's sets and its Chat Messages under a new name.
do
    local function parts(r)
        return { r.enabled, r.movableWindows, r.addonsList, r.localCalendar, r.macroIconSearch }
    end
    local place = { "TOPLEFT", "TOPLEFT", 40, -90 }
    local db = file({ MovableWindows = { enabled = true, moveKey = "alt", remember = "session" },
        AddOnsList = { ungroup = true, chat = false }, MacroIconSearch = { enabled = false } })
    local r = read(db, "Windows")
    same(parts(r), { true, true, true, true, false }, "windows: each part as its module was")
    same({ r.moveKey, r.remember, r.area }, { "alt", "session", "anywhere" }, "windows: Movable Windows' settings")
    same({ r.ungroup, r.addonsListChat, r.enabledFirst }, { true, "off", true },
        "windows: AddOns List's, its Chat Messages under its new name")
    gone(db, { "MovableWindows", "AddOnsList", "LocalTime", "MacroIconSearch" }, "windows")

    db = { version = 11, settings = {},
        data = { MovableWindows = { positions = { BankFrame = place }, scales = { BankFrame = 120 } },
            AddOnsList = { sets = { Raid = { Details = true } } } },
        profiles = { p = { name = "P", settings = {},
            data = { MovableWindows = { positions = { MailFrame = place } } } } } }
    Store.Upgrade(db, { version = 11 })
    same(db.data.Windows, { positions = { BankFrame = place }, scales = { BankFrame = 120 },
        sets = { Raid = { Details = true } } }, "windows: where windows were put, their sizes, and the sets go along")
    same(db.profiles.p.data.Windows, { positions = { MailFrame = place } }, "windows: a profile's own places too")
    gone(db, { "MovableWindows", "AddOnsList" }, "windows: data")

    db = file({ AddOnsList = { enabled = false }, LocalTime = { enabled = false },
        MacroIconSearch = { enabled = false }, ClassColors = { enabled = false } })
    eq(read(db, "Windows").enabled, false, "windows: all off is the module off")
    db = file({})
    eq(saved(db, "Windows"), nil, "windows: nothing saved, nothing written")
    same(import({ LocalTime = { enabled = false }, MovableWindows = { resetClick = "off" } }).Windows,
        { localCalendar = false, resetClick = "off" }, "windows: an old export imports as it was")

    db = file({}, { preset = "developer" })
    eq(read(db, "Windows", "p").movableWindows, true, "windows: Developer's Defaults still turns Movable Windows on")
end

-- Layout 34: Small Helpers -------------------------------------------------------------------------
-- Auto Stow and Keep Audio Synced (on by default), Auto Release and Skip Cinematics (off, on in
-- Developer's Defaults) become Small Helpers' parts. The two `delay`s and the two `chat`s take
-- their part's name. Auto Summon Companion, never released, is a new part, off.
do
    local function parts(r)
        return { r.enabled, r.autoStow, r.autoRelease, r.skipCinematics, r.followSoundDevice, r.autoCompanion }
    end
    local db = file({ AutoStow = { delay = 12, outsideOnly = true },
        AutoRelease = { enabled = true, delay = 3, chat = false, skipKey = "alt" },
        SkipCinematics = { enabled = true, skip = "all", chat = true },
        KeepAudioSynced = { enabled = false } })
    local r = read(db, "SmallHelpers")
    same(parts(r), { true, true, true, true, false, false }, "helpers: each part as its module was")
    same({ r.stowDelay, r.outsideOnly }, { 12, true }, "helpers: Auto Stow's settings, its delay under its own name")
    same({ r.releaseDelay, r.autoReleaseChat, r.skipKey }, { 3, "off", "alt" }, "helpers: Auto Release's")
    same({ r.skip, r.skipCinematicsChat, r.watchKey }, { "all", "addon", "shift" }, "helpers: Skip Cinematics'")
    gone(db, { "AutoStow", "AutoRelease", "SkipCinematics", "KeepAudioSynced" }, "helpers")

    db = { version = 11, settings = {}, data = { SkipCinematics = { seen = { movies = { [5] = true }, cinematics = {} } } } }
    Store.Upgrade(db, { version = 11 })
    same(db.data.SmallHelpers, { seen = { movies = { [5] = true }, cinematics = {} } },
        "helpers: what Skip Cinematics has seen goes along")

    db = file({ AutoStow = { enabled = false }, KeepAudioSynced = { enabled = false } })
    eq(read(db, "SmallHelpers").enabled, false, "helpers: all off is the module off")
    db = file({})
    eq(saved(db, "SmallHelpers"), nil, "helpers: nothing saved, nothing written")
    same(import({ AutoStow = { delay = 20 }, AutoRelease = { enabled = true } }).SmallHelpers,
        { stowDelay = 20, autoRelease = true }, "helpers: an old export imports as it was")

    db = file({}, { preset = "developer", settings = { SkipCinematics = { enabled = false } } })
    r = read(db, "SmallHelpers", "p")
    same({ r.autoRelease, r.skipCinematics, r.autoStow }, { true, false, true },
        "helpers: Developer's Defaults still turns the two on, but for what the player set")
end

-- Layout 35: Loot ------------------------------------------------------------------------------------
-- Fast Loot (on by default), Loot Log (off), and Loot Rolls (off, on in Developer's Defaults)
-- become Loot's parts. Loot Log's and Loot Rolls' place and scale, and Loot Rolls' Grow, take their
-- part's name, since both have a frame in Edit Mode.
do
    local function parts(r)
        return { r.enabled, r.fastLoot, r.lootLog, r.lootRolls }
    end
    local db = file({ FastLoot = { enabled = false },
        LootLog = { enabled = true, quality = 2, lines = 12, scale = 120, x = 10, y = 20, border = true },
        LootRolls = { enabled = true, scale = 80, x = -5, y = 30, grow = "down", spacing = 8, names = false } })
    local r = read(db, "Loot")
    same(parts(r), { true, false, true, true }, "loot: each part as its module was")
    same({ r.quality, r.lines, r.border, r.logScale, r.logX, r.logY }, { 2, 12, true, 120, 10, 20 },
        "loot: Loot Log's settings, its place and scale under its own names")
    same({ r.spacing, r.names, r.rollsScale, r.rollsX, r.rollsY, r.rollsGrow }, { 8, false, 80, -5, 30, "down" },
        "loot: Loot Rolls' the same")
    same({ saved(db, "Loot").scale, saved(db, "Loot").x, saved(db, "Loot").grow }, {}, "loot: no key left shared")
    gone(db, { "FastLoot", "LootLog", "LootRolls" }, "loot")

    db = file({ FastLoot = { enabled = false } })
    same(parts(read(db, "Loot")), { false, true, false, false }, "loot: all off is the module off")
    db = file({})
    eq(saved(db, "Loot"), nil, "loot: nothing saved, nothing written")
    same(parts(read(db, "Loot")), { true, true, false, false }, "loot: the defaults are the modules'")
    same(import({ LootLog = { enabled = true, scale = 150 }, LootRolls = { grow = "left" } }).Loot,
        { lootLog = true, logScale = 150, rollsGrow = "left" }, "loot: an old export imports as it was")

    db = file({}, { preset = "developer", settings = { LootLog = { enabled = true } } })
    r = read(db, "Loot", "p")
    same({ r.fastLoot, r.lootLog, r.lootRolls }, { true, true, true },
        "loot: Developer's Defaults still turns Loot Rolls on")
    db = file({}, { preset = "developer", settings = { LootRolls = { enabled = false } } })
    eq(read(db, "Loot", "p").lootRolls, false, "loot: but for what the player set")

    local to = Store.MovedModule("LootRolls")
    eq(to.module .. "." .. to.options.grow, "Loot.rollsGrow", "loot: Loot Rolls' Grow answers its old name")
end

-- Layout 36: Bags ------------------------------------------------------------------------------------
-- Bag Slot Counter and Comprehend Scrolls (on by default), Auto Open Containers (off), and Auto
-- Weapon Buff (off, on in Developer's Defaults) become Bags' parts. The two `special`s take their
-- part's name. Easy Delete and Delete Junk for Loot (off, on in Developer's Defaults) go on to Item
-- Popups and Loot (layout 55), Delete Junk's `chat` junkDeleteChat.
do
    local function parts(r)
        return { r.enabled, r.bagSlotCounter, r.autoOpen, r.autoWeaponBuff, r.comprehendScrolls }
    end
    local db = file({ BagSlotCounter = { special = false, show = "each", x = 12, scale = 130 },
        AutoOpen = { enabled = true, special = true, chat = false, freeSlots = 2 },
        EasyDelete = { enabled = true },
        JunkDelete = { enabled = true, chat = false, place = "below" },
        AutoWeaponBuff = { warnNoFit = false },
        ComprehendScrolls = { enabled = false } })
    local r = read(db, "Bags")
    same(parts(r), { true, true, true, false, false }, "bags: each part as its module was")
    same({ r.countSpecial, r.show, r.x, r.scale }, { false, "each", 12, 130 },
        "bags: Bag Slot Counter's settings, its special under its own name")
    same({ r.openSpecial, r.autoOpenChat, r.freeSlots }, { true, "off", 2 }, "bags: Auto Open Containers'")
    eq(r.warnNoFit, false, "bags: Auto Weapon Buff's")
    local loot = read(db, "Loot")
    same({ loot.enabled, loot.fastLoot, loot.junkDelete, loot.junkDeleteChat, loot.place },
        { true, true, true, "off", "below" }, "bags: Delete Junk for Loot in Loot, with its settings")
    eq(read(db, "ItemPopups").easyDelete, true, "bags: and Easy Delete in Item Popups")
    same({ saved(db, "Bags").special, saved(db, "Bags").chat }, {}, "bags: no key left shared")
    gone(db, { "BagSlotCounter", "AutoOpen", "EasyDelete", "JunkDelete", "AutoWeaponBuff", "ComprehendScrolls" },
        "bags")

    db = file({ BagSlotCounter = { enabled = false }, ComprehendScrolls = { enabled = false } })
    eq(read(db, "Bags").enabled, false, "bags: all off is the module off")
    db = file({})
    eq(saved(db, "Bags"), nil, "bags: nothing saved, nothing written")
    same(parts(read(db, "Bags")), { true, true, false, false, true }, "bags: the defaults are the modules'")
    same(import({ AutoOpen = { enabled = true, special = true }, BagSlotCounter = { special = false } }).Bags,
        { autoOpen = true, openSpecial = true, countSpecial = false }, "bags: an old export imports as it was")

    db = file({}, { preset = "developer", settings = { JunkDelete = { enabled = false } } })
    r = read(db, "Bags", "p")
    same({ read(db, "ItemPopups", "p").easyDelete, r.autoWeaponBuff, r.autoOpen }, { true, true, false },
        "bags: Developer's Defaults still turns the two on")
    eq(read(db, "Loot", "p").junkDelete, false, "bags: and not Delete Junk for Loot, which the player turned off")
    db = file({ JunkDelete = { enabled = true }, FastLoot = { enabled = false }, BagSlotCounter = { enabled = false },
        ComprehendScrolls = { enabled = false } })
    r = read(db, "Loot")
    same({ r.enabled, r.fastLoot, r.lootLog, r.junkDelete }, { true, false, false, true },
        "bags: Delete Junk for Loot on alone is Loot on with it alone")

    local to = Store.MovedModule("AutoOpen")
    eq(to.module .. "." .. to.options.chat, "Bags.autoOpenChat", "bags: Auto Open's Chat Messages answers its old name")
end

-- Layout 38: Chat Text -------------------------------------------------------------------------------
-- Quest Links (on by default), Chat Levels and Chat Filters (off), and Short Channel Names (off, on
-- in Developer's Defaults) become Chat Text's parts, every setting under the name it had. Chat Link
-- Tooltips (on by default) goes on to Chat Tools (layout 55).
do
    local function parts(r)
        return { r.enabled, r.chatLevels, r.shortChannelNames, r.questLinks, r.chatFilters }
    end
    local db = file({ ChatLevels = { enabled = true, lookup = false },
        ShortChannelNames = { enabled = true, style = "number" },
        ChatLinkTooltips = { enabled = false, position = "default" },
        QuestLinks = { levels = true },
        ChatFilters = { enabled = true, online = true, duels = false } })
    local r = read(db, "ChatText")
    same(parts(r), { true, true, true, true, true }, "chat text: each part as its module was")
    same({ r.lookup, r.style, r.levels, r.online, r.duels },
        { false, "number", true, true, false }, "chat text: every setting under its name")
    local tools = read(db, "ChatTools")
    same({ tools.enabled, tools.copy, tools.chatLinkTooltips, tools.position }, { true, true, false, "default" },
        "chat text: Chat Link Tooltips in Chat Tools, with its setting")
    gone(db, { "ChatLevels", "ShortChannelNames", "ChatLinkTooltips", "QuestLinks", "ChatFilters" }, "chat text")

    db = file({ ChatLinkTooltips = { enabled = false }, QuestLinks = { enabled = false } })
    same(parts(read(db, "ChatText")), { false, false, false, true, false },
        "chat text: all off is the module off, its parts as new")
    eq(read(db, "ChatTools").chatLinkTooltips, false, "chat text: and Chat Link Tooltips off in Chat Tools")
    db = file({})
    eq(saved(db, "ChatText"), nil, "chat text: nothing saved, nothing written")
    eq(read(db, "ChatTools").chatLinkTooltips, true, "chat text: Chat Link Tooltips on as it was")
    same(import({ ChatFilters = { enabled = true, away = true } }).ChatText,
        { chatFilters = true, away = true }, "chat text: an old export imports as it was")

    db = file({}, { preset = "developer", settings = { ChatLevels = { enabled = true } } })
    r = read(db, "ChatText", "p")
    same({ r.shortChannelNames, r.chatLevels, r.chatFilters }, { true, true, false },
        "chat text: Developer's Defaults still turns Short Channel Names on")
end

-- Layout 39: Unit Frames -----------------------------------------------------------------------------
-- Class Colors and Druid Mana Bar (on by default), and Portrait Dragons and Party Frame Text (off)
-- become Unit Frames' parts. Layout 57 then makes one frame's checkbox or size that frame's own, and
-- Party Frame Text Bar Text on the party frames.
do
    local function parts(r)
        return { r.enabled, r.classColors, r.druidManaBar, r.portraitDragons, r.barText, r.clickCastExceptions }
    end
    -- Which frames a part is on for, in the order of the module's own.
    local function frames(r, part)
        local on = {}
        for _, frame in ipairs(ns.modules.UnitFrames.frames) do
            if r[part] and r[ns.FrameKey(part, frame[1])] then
                on[#on + 1] = frame[1]
            end
        end
        return table.concat(on, " ")
    end
    local db = file({ ClassColors = { enabled = true, player = false, party = false, nameColor = "class" },
        DruidManaBar = { enabled = false, everyForm = true },
        PlayerPortrait = { enabled = true, chain = "rare", levelSize = 60 },
        PartyFrames = { enabled = true, textSize = 120 } })
    local r = read(db, "UnitFrames")
    same(parts(r), { true, true, false, true, true, false }, "unit frames: each part as its module was")
    same({ r.nameColor, r.everyForm, r.chain, r.levelSize, r.textSize, r.textSize_party },
        { "class", true, "rare", 60, 100, 120 }, "unit frames: every setting")
    eq(frames(r, "classColors"), "target focus tot", "unit frames: Class Colors on the frames it was on")
    eq(frames(r, "portraitDragons"), "player", "unit frames: the dragon on the player's frame alone, as it was")
    eq(frames(r, "barText"), "party", "unit frames: Party Frame Text is Bar Text on the party frames alone")
    same({ r.healthTextColor_party, r.powerTextColor_party, r.textPadding_party, r.barTextOutline_party,
        r.barTextSmooth_party }, { "default", "default", 0, ns.Fonts.KEEP, "off" },
        "unit frames: with nothing of Bar Text's but the size")
    eq(r.clickCastExceptions_party, false, "unit frames: Class Colors' frames don't reach Click Cast Exceptions'")
    gone(db, { "ClassColors", "DruidManaBar", "PlayerPortrait", "PartyFrames" }, "unit frames")

    db = file({ ClassColors = { enabled = false }, DruidManaBar = { enabled = false } })
    same(parts(read(db, "UnitFrames")), { false, true, true, false, false, false },
        "unit frames: all off is the module off, its parts as new")
    db = file({})
    eq(saved(db, "UnitFrames"), nil, "unit frames: nothing saved, nothing written")
    same(import({ PartyFrames = { enabled = true, textSize = 80 }, ClassColors = { focus = false } }).UnitFrames,
        { barText = true, barText_player = false, barText_target = false, barText_focus = false, barText_pet = false,
            textSize_party = 80, healthTextColor_party = "default", textPadding_party = 0,
            barTextOutline_party = ns.Fonts.KEEP, barTextSmooth_party = "off", classColors_focus = false },
        "unit frames: an old export imports as it was")
    r = read(file({ PartyFrames = { enabled = true } }), "UnitFrames")
    eq(r.barText, false, "unit frames: Party Frame Text on at the game's own size did nothing, so nothing is on")
    r = read(file({ PartyFrames = { textSize = 130 } }), "UnitFrames")
    same({ r.barText, r.textSize, r.textSize_party }, { false, 100, 130 },
        "unit frames: a size chosen while it was off is still the party's")
    r = read(file({ ClassColors = { player = false, target = false, focus = false, party = false,
        targetOfTarget = false } }), "UnitFrames")
    eq(r.classColors, false, "unit frames: a part on for no frame is off")

    -- The parts the test builds had before layout 57, each as it was on the frames it changed.
    local function since(settings)
        local db56 = { version = 56, settings = { UnitFrames = settings }, data = {} }
        Store.Upgrade(db56, { version = 56 })
        return read(db56, "UnitFrames"), db56.settings.UnitFrames
    end
    eq(frames(since({ tallHealthBar = true }), "tallHealthBar"), "player", "taller health bar: only the player's, as it was")
    eq(frames(since({ tallHealthBar = true, tallPlayer = false, tallFocus = true }), "tallHealthBar"), "focus",
        "taller health bar: the frames picked")
    eq(since({ tallHealthBar = true, tallPlayer = false }).tallHealthBar, false, "taller health bar: none picked is off")
    r = since({ tallPlayer = false })
    same({ r.tallHealthBar, r.tallHealthBar_player, r.tallHealthBar_target }, { false, false, true },
        "taller health bar: while it was off, only what was picked is kept")
    r = since({ barText = true, healthTextColor = "gold", textSize = 120, partyFrameText = true })
    eq(frames(r, "barText"), "player target focus party", "bar text: beside Party Frame Text, both as they were")
    same({ r.healthTextColor, r.healthTextColor_party, r.textSize, r.textSize_party }, { "gold", "default", 100, 120 },
        "bar text: each with its own look")
    eq(frames(since({ barText = true }), "barText"), "player target focus", "bar text: the party and pet frames left alone")
    eq(frames(since({ clickCastExceptions = true, clickParty = true, clickTarget = false }), "clickCastExceptions"),
        "player party", "click cast exceptions: the frames picked")
    local _, left = since({ colorPlayer = true, tallTarget = false, clickTot = true, targetChain = "rare",
        targetLevelSize = 90, targetLevelPlayers = true, partyFrameText = false })
    for _, key in ipairs({ "colorPlayer", "tallTarget", "clickTot", "targetChain", "targetLevelSize",
        "targetLevelPlayers", "partyFrameText" }) do
        eq(left[key], nil, "unit frames: nothing is left of " .. key)
    end

    -- Layout 56: Portrait Dragons' level sizes are a part of their own, on where they did something.
    local function level(settings)
        local u = read(file({ PlayerPortrait = settings }), "UnitFrames")
        return { frames(u, "portraitDragons"), frames(u, "levelCircle"), u.levelSize_player, u.levelSize_target }
    end
    same(level({ enabled = true }), { "player", "player", 80, 80 }, "level size: on with the dragons, at the size it was")
    same(level({ enabled = true, levelSize = 100 }), { "player", "", 80, 80 },
        "level size: off where both were the game's own")
    same(level({ enabled = true, levelSize = 100, targetLevelSize = 120 }), { "player", "target", 120, 120 },
        "level size: on for the target's alone")
    same(level({ enabled = true, levelSize = 60, targetLevelSize = 120 }), { "player", "player target", 60, 120 },
        "level size: a size of the target's own")
    same(level({ enabled = false, levelSize = 60 }), { "", "", 60, 60 }, "level size: off with the dragons")
    same(level({ enabled = true, chain = "off", targetChain = "rare" }), { "target", "player", 80, 80 },
        "portrait dragons: around a player you target alone")
    r = read(file({ PlayerPortrait = { enabled = true, chain = "off", targetChain = "rare" } }), "UnitFrames")
    eq(r.chain_target, "rare", "portrait dragons: with the dragon picked for them")
    r = read(file({ PlayerPortrait = { enabled = true, targetChain = "rareelite", targetLevelPlayers = true } }),
        "UnitFrames")
    same({ frames(r, "portraitDragons"), r.chain, r.chain_target, r.levelPlayers, r.levelPlayers_target },
        { "player target", "elite", "rareelite", false, true }, "portrait dragons: a dragon each")

    local to = Store.MovedModule("ClassColors")
    eq(to.module .. "." .. to.options.targetOfTarget, "UnitFrames.classColors_tot",
        "unit frames: Class Colors' Target of Target answers its old name")
    to = Store.MovedModule("PartyFrames")
    eq(Store.MovedOn(to, true, { barText = true, barText_party = true }), true, "unit frames: Party Frames answers on")
    eq(Store.MovedOn(to, true, { barText = true, barText_party = false }), false,
        "unit frames: and off while Bar Text isn't on for the party frames")
end

-- Layout 40: Auction House ---------------------------------------------------------------------------
-- The one split: Item Tooltips stays, and its Auction Prices part leaves for Auction House with its
-- settings and prices. Auction Totals (on by default), Quick Post and Recipe Shopping (off, on in
-- Developer's Defaults) become parts beside it, and Waylaid Crates (on) opens out into its two
-- dropdowns.
do
    -- Bundle Costs and Crate List, checkbox parts with a Position dropdown since layout 49, read
    -- as the dropdowns they were: "off", or the position.
    local function choice(r, key)
        return r[key] and r[key .. "Position"] or "off"
    end
    local function parts(r)
        return { r.enabled, r.auctionPrices, r.auctionTotals, r.quickPost, r.recipeShopping,
            choice(r, "bundleCosts"), choice(r, "crateList") }
    end
    local db = file({ ItemTooltips = { auction = true, auctionColor = "white", scanInterval = 30, chat = false,
            mode = "one", sellPrice = false },
        AuctionTotals = { enabled = false },
        QuickPost = { enabled = true, price = "check" },
        RecipeShopping = { enabled = true, vendor = false },
        WaylaidCrates = { costs = "below", list = "off" } })
    local r = read(db, "AuctionHouse")
    same(parts(r), { true, true, false, true, true, "below", "off" }, "auction house: each part as it was")
    same({ r.auctionColor, r.scanInterval, r.scanChat, r.postPrice, r.shopVendor },
        { "white", 30, "off", "check", false }, "auction house: every setting, renamed where it was")
    same(saved(db, "ItemTooltips"), { mode = "one", sellPrice = false },
        "auction house: Item Tooltips keeps the rest of its settings")
    gone(db, { "AuctionTotals", "QuickPost", "RecipeShopping", "WaylaidCrates" }, "auction house")

    -- Auction Prices was on only while Item Tooltips was.
    db = file({ ItemTooltips = { enabled = false, hideJunk = true } })
    r = read(db, "AuctionHouse")
    same({ r.enabled, r.auctionPrices, r.hideJunk, r.auctionTotals }, { true, false, true, true },
        "auction house: Item Tooltips off was Auction Prices off")
    eq(saved(db, "ItemTooltips").enabled, false, "auction house: and Item Tooltips stays off")
    db = file({ ItemTooltips = { auction = false } })
    eq(read(db, "AuctionHouse").auctionPrices, false, "auction house: the part off stays off")
    eq(saved(db, "ItemTooltips"), nil, "auction house: with nothing of it left in Item Tooltips")

    -- Waylaid Crates off was both of its dropdowns off, whatever they said.
    db = file({ WaylaidCrates = { enabled = false, costs = "below" } })
    r = read(db, "AuctionHouse")
    same({ r.enabled, choice(r, "bundleCosts"), choice(r, "crateList") }, { true, "off", "off" },
        "auction house: Waylaid Crates off is both of its parts Off")

    db = file({ ItemTooltips = { enabled = false }, AuctionTotals = { enabled = false },
        WaylaidCrates = { enabled = false } })
    same(parts(read(db, "AuctionHouse")), { false, true, true, false, false, "beside", "bottom" },
        "auction house: all off is the module off, its parts as new")
    db = file({})
    eq(saved(db, "AuctionHouse"), nil, "auction house: nothing saved, nothing written")

    -- The saved prices go with the part.
    db = { version = 39, settings = {},
        data = { ItemTooltips = { houses = { ["Realm-Horde"] = { scannedAt = 5, items = {} } } } } }
    Store.Upgrade(db, { version = 39 })
    eq(db.data.AuctionHouse.houses["Realm-Horde"].scannedAt, 5, "auction house: the prices are Auction House's")
    eq(db.data.ItemTooltips, nil, "auction house: and no longer Item Tooltips'")

    -- What a character kept off the two lists.
    local char = { version = 39, data = { QuickPost = { hidden = { [2589] = true } },
        RecipeShopping = { hidden = { [2592] = true } } } }
    Store.Upgrade({ version = 39, settings = {}, data = {} }, char)
    same(char.data.AuctionHouse, { postHidden = { [2589] = true }, shopHidden = { [2592] = true } },
        "auction house: each character's hidden items come along")

    same(import({ ItemTooltips = { auction = false, mode = "one" }, QuickPost = { enabled = true } }),
        { ItemTooltips = { mode = "one" }, AuctionHouse = { auctionPrices = false, quickPost = true } },
        "auction house: an old export imports as it was")

    db = file({}, { preset = "developer", settings = { AuctionTotals = { enabled = false } } })
    r = read(db, "AuctionHouse", "p")
    same({ r.quickPost, r.recipeShopping, r.auctionTotals, r.hideJunk }, { true, true, false, true },
        "auction house: Developer's Defaults still turns Quick Post and Recipe Shopping on")

    local to = Store.MovedModule("WaylaidCrates")
    eq(to.module .. "." .. to.options.list, "AuctionHouse.crateList", "auction house: Waylaid Crates answers its old name")
    same({ Store.MovedOption("ItemTooltips", "auction") }, { "AuctionHouse", "auctionPrices" },
        "auction house: and Item Tooltips' Auction Prices its own")
end

-- Layout 50: Compare Crafted Gear's dropdown is a checkbox part with its Recipes dropdown ----------
do
    for choice, want in pairs({ usable = { true, "usable" }, professions = { true, "professions" },
        off = { false, "usable" } }) do
        local db = { version = 49, settings = { ItemTooltips = { craftedCompare = choice } } }
        Store.Upgrade(db, { version = 49 })
        local r = read(db, "ItemTooltips")
        same({ r.craftedCompare, r.craftedCompareFor }, want, "crafted compare: " .. choice)
    end
end

-- Layout 53: Focus and Mark and Mute Creature Sounds are checkbox parts with a dropdown under them --
do
    for _, case in ipairs({
        { "Macros", "focusMark", "focusMarker", { ["8"] = { true, "8" }, ["3"] = { true, "3" }, off = { false, "8" } } },
        { "SmallHelpers", "muteCreatureSounds", "mutedCreatures", { both = { true, "both" },
            succubus = { true, "succubus" }, off = { false, "both" } } },
    }) do
        local name, key, choiceKey = case[1], case[2], case[3]
        for choice, want in pairs(case[4]) do
            local db = { version = 52, settings = { [name] = { enabled = true, [key] = choice } } }
            Store.Upgrade(db, { version = 52 })
            local r = read(db, name == "Macros" and "TargetMarkers" or name) -- layout 55
            same({ r[key], r[choiceKey] }, want, "part dropdowns: " .. key .. " " .. choice)
        end
    end
end

-- Layout 42: Hide and Fade -------------------------------------------------------------------------
-- Seven modules, each off by default, become parts of Hide and Fade beside Hide Swing Timer and
-- Layout Visibility, which were never released. Each option takes its part's prefix. Developer's
-- Defaults had Hide Damage Meter and Hide Beta Feedback on, and Hide Stance Bar's Show on Mouseover.
do
    local OLD = { "HideMenuBars", "HideStanceBar", "HideUnitFrames", "HideDamageMeter", "HideZoneText",
        "HideErrors", "HideBetaFeedback" }
    local function parts(r)
        return { r.enabled, r.menuBars, r.stanceBar, r.unitFrames, r.damageMeter, r.swingTimer, r.zoneText,
            r.errorMessages, r.betaFeedback, r.layoutVisibility }
    end

    -- Everything on, and changed from its default.
    local db = file({ HideMenuBars = { enabled = true, bags = false, mouseover = false },
        HideStanceBar = { enabled = true, mouseover = true },
        HideUnitFrames = { enabled = true, target = false, hurt = false, alpha = 30 },
        HideDamageMeter = { enabled = true, combat = false },
        HideZoneText = { enabled = true, pvp = false },
        HideErrors = { enabled = true, hide = "all" },
        HideBetaFeedback = { enabled = true, quest = false } })
    local r = read(db, "HideAndFade")
    same(parts(r), { true, true, true, true, true, false, true, true, true, false },
        "hide and fade: each part as its module was")
    same({ r.menuBags, r.menuMicro, r.menuMouseover, r.stanceMouseover }, { false, true, false, true },
        "hide and fade: the bars' settings, under their parts' names")
    same({ r.unitPlayer, r.unitTarget, r.unitCombat, r.unitHurt, r.unitAlpha }, { true, false, true, false, 30 },
        "hide and fade: Hide Unit Frames' settings")
    same({ r.meterCombat, r.textZone, r.textPvp, r.errorsHide, r.betaTooltip, r.betaQuest },
        { false, true, false, "all", true, false }, "hide and fade: and the rest")
    same(saved(db, "HideAndFade"), { menuBars = true, menuBags = false, menuMouseover = false, stanceBar = true,
        stanceMouseover = true, unitFrames = true, unitTarget = false, unitHurt = false, unitAlpha = 30,
        damageMeter = true, meterCombat = false, zoneText = true, textPvp = false, errorMessages = true,
        errorsHide = "all", betaFeedback = true, betaQuest = false }, "hide and fade: nothing else written")
    gone(db, OLD, "hide and fade")

    -- One alone, and an option of one that's off kept for the day it's turned on.
    db = file({ HideErrors = { enabled = true }, HideZoneText = { subzone = false } })
    r = read(db, "HideAndFade")
    same(parts(r), { true, false, false, false, false, false, false, true, false, false },
        "hide and fade: Hide Error Messages alone")
    eq(r.textSubzone, false, "hide and fade: an off module's setting comes along")

    -- Nothing saved: the defaults, and nothing made up.
    db = file({})
    eq(saved(db, "HideAndFade"), nil, "hide and fade: nothing saved, nothing written")
    same(parts(read(db, "HideAndFade")), { true, false, false, false, false, false, false, false, false, false },
        "hide and fade: reads its defaults, every part off")
    gone(db, OLD, "hide and fade, nothing saved")

    -- A 1.10.0 export.
    same(import({ HideMenuBars = { enabled = true, micro = false }, HideErrors = { hide = "all" } }).HideAndFade,
        { menuBars = true, menuMicro = false, errorsHide = "all" }, "hide and fade: an old export imports as it was")
    eq(import({ HideZoneText = { enabled = true } }).HideZoneText, nil, "hide and fade: with no old name left")

    -- A profile on All Modules Off.
    db = file({}, { preset = "off", settings = { HideStanceBar = { enabled = true } } })
    same(parts(read(db, "HideAndFade", "p")), { true, false, true, false, false, false, false, false, false, false },
        "hide and fade: on All Modules Off, Hide Stance Bar alone on is that part alone")
    db = file({}, { preset = "off" })
    eq(saved(db, "HideAndFade", "p"), nil, "hide and fade: and nothing on writes nothing")

    -- Developer's Defaults: the two it turned on, and the stance bar's mouseover.
    db = file({}, { preset = "developer" })
    r = read(db, "HideAndFade", "p")
    same(parts(r), { true, false, false, false, true, false, false, false, true, false },
        "hide and fade: Developer's Defaults still turns Hide Damage Meter and Hide Beta Feedback on")
    eq(r.stanceMouseover, true, "hide and fade: and has the stance bar's Show on Mouseover")
    db = file({}, { preset = "developer", settings = { HideDamageMeter = { enabled = false } } })
    eq(read(db, "HideAndFade", "p").damageMeter, false, "hide and fade: a module turned off there stays off")

    -- The Minimap Button's quick toggle pick goes to the part's switch.
    db = { version = 41, settings = {}, data = { MinimapButton = { quickToggles = { HideErrors = true } } },
        seenModules = { HideZoneText = "1.10.0" } }
    Store.Upgrade(db, { version = 41 })
    same(db.data.MinimapButton.quickToggles, { ["HideAndFade:errorMessages"] = true },
        "hide and fade: a quick toggle pick follows its module to the part's switch")
    eq(db.seenModules.HideZoneText, nil, "hide and fade: and the old names leave the modules seen")

    -- The old names lead to the parts.
    local to = Store.MovedModule("HideUnitFrames")
    same({ to.module, to.part, to.options.alpha }, { "HideAndFade", "unitFrames", "unitAlpha" },
        "hide and fade: Hide Unit Frames and its Hidden Opacity")
    to = Store.MovedModule("HideErrors")
    same({ to.module, to.part, to.options.hide }, { "HideAndFade", "errorMessages", "errorsHide" },
        "hide and fade: Hide Error Messages and its Hide")
end

-- Layout 43: Item Marks ----------------------------------------------------------------------------
-- Six modules become parts of Item Marks: Already Known, Unusable Items Tint, and Appearance Icons
-- were on by default, Upgrade Arrows, Disenchant Icons, and Item Levels off. Each option takes its
-- part's prefix, since all six had a Corner, a Size, or a Bags. Upgrade Arrows' weights and each
-- character's trees come along under their own names.
do
    local OLD = { "AlreadyKnown", "UnusableItemsTint", "AppearanceIcons", "UpgradeArrows", "DisenchantIcons",
        "ItemLevels" }
    local function parts(r)
        return { r.enabled, r.alreadyKnown, r.unusableTint, r.appearanceIcons, r.upgradeArrows, r.disenchantIcons,
            r.itemLevels }
    end

    -- The three that were off turned on, and one setting of each changed.
    local db = file({ AlreadyKnown = { corner = "TOPLEFT", mail = false },
        UnusableItemsTint = { bank = false },
        AppearanceIcons = { size = 20, hideLine = true },
        UpgradeArrows = { enabled = true, threshold = 10, corner = "BOTTOMRIGHT", downgrades = true },
        DisenchantIcons = { enabled = true, border = "purple", opacity = 50 },
        ItemLevels = { enabled = true, corner = "BOTTOMLEFT", smooth = "on" } })
    local r = read(db, "ItemMarks")
    same(parts(r), { true, true, true, true, true, true, true }, "item marks: each part as its module was")
    same({ r.knownCorner, r.knownMail, r.unusableBank, r.appearanceSize, r.appearanceHideLine },
        { "TOPLEFT", false, false, 20, true }, "item marks: the settings, under their parts' names")
    same({ r.upgradeThreshold, r.upgradeCorner, r.upgradeDowngrades, r.disenchantBorder, r.disenchantOpacity },
        { 10, "BOTTOMRIGHT", true, "purple", 50 }, "item marks: Upgrade Arrows' and Disenchant Icons'")
    same({ r.levelCorner, r.levelSmooth }, { "BOTTOMLEFT", "on" }, "item marks: and Item Levels'")
    same({ r.knownSize, r.unusableBags, r.appearanceCorner, r.upgradeSize, r.levelSize },
        { ns.modules.ItemMarks.defaults.knownSize, true, "TOPRIGHT", ns.modules.ItemMarks.defaults.upgradeSize, 14 },
        "item marks: what wasn't set reads its default")
    same(saved(db, "ItemMarks"), { knownCorner = "TOPLEFT", knownMail = false, unusableBank = false,
        appearanceSize = 20, appearanceHideLine = true, upgradeArrows = true, upgradeThreshold = 10,
        upgradeCorner = "BOTTOMRIGHT", upgradeDowngrades = true, disenchantIcons = true,
        disenchantBorder = "purple", disenchantOpacity = 50, itemLevels = true, levelCorner = "BOTTOMLEFT",
        levelSmooth = "on" }, "item marks: nothing else written")
    gone(db, OLD, "item marks")

    -- One of the three that were on turned off, and an off module's setting kept.
    db = file({ AlreadyKnown = { enabled = false }, ItemLevels = { size = 18 } })
    r = read(db, "ItemMarks")
    same(parts(r), { true, false, true, true, false, false, false }, "item marks: Already Known off stays off")
    eq(r.levelSize, 18, "item marks: an off module's setting comes along")

    -- All six off: the module goes off with them, as nothing of it was on.
    db = file({ AlreadyKnown = { enabled = false }, UnusableItemsTint = { enabled = false },
        AppearanceIcons = { enabled = false } })
    r = read(db, "ItemMarks")
    eq(r.enabled and (r.alreadyKnown or r.unusableTint or r.appearanceIcons or r.upgradeArrows
        or r.disenchantIcons or r.itemLevels), false, "item marks: all six off, nothing of it is on")

    -- Nothing saved: the defaults, and nothing made up.
    db = file({})
    eq(saved(db, "ItemMarks"), nil, "item marks: nothing saved, nothing written")
    same(parts(read(db, "ItemMarks")), { true, true, true, true, false, false, false },
        "item marks: reads its defaults, the three that were on")
    gone(db, OLD, "item marks, nothing saved")

    -- The weights the player changed, and a character's trees.
    db = { version = 11, settings = { UpgradeArrows = { enabled = true } },
        data = { UpgradeArrows = { weights = { MAGE = { ["1"] = { INT = 2 } } } } } }
    local char = { version = 11, data = { UpgradeArrows = { trees = { MAGE = "2" } } } }
    Store.Upgrade(db, char)
    same(db.data.ItemMarks.weights, { MAGE = { ["1"] = { INT = 2 } } }, "item marks: the changed weights come along")
    same(char.data, { ItemMarks = { trees = { MAGE = "2" } } }, "item marks: and each character's trees")
    eq(db.data.UpgradeArrows, nil, "item marks: with nothing left under the old name")

    -- A 1.10.0 export.
    same(import({ UpgradeArrows = { enabled = true, percent = false }, AlreadyKnown = { style = "tint" },
        ItemLevels = { enabled = true } }).ItemMarks,
        { upgradeArrows = true, upgradePercent = false, knownStyle = "tint", itemLevels = true },
        "item marks: an old export imports as it was")
    eq(import({ DisenchantIcons = { enabled = true } }).DisenchantIcons, nil, "item marks: with no old name left")

    -- A profile on All Modules Off.
    db = file({}, { preset = "off", settings = { ItemLevels = { enabled = true } } })
    same(parts(read(db, "ItemMarks", "p")), { true, false, false, false, false, false, true },
        "item marks: on All Modules Off, Item Levels alone on is that part alone")
    db = file({}, { preset = "off" })
    eq(read(db, "ItemMarks", "p").enabled, false, "item marks: and nothing on leaves it off")

    -- Developer's Defaults: Upgrade Arrows on, and the three options it set.
    db = file({}, { preset = "developer" })
    r = read(db, "ItemMarks", "p")
    same(parts(r), { true, true, true, true, true, false, false },
        "item marks: Developer's Defaults still turns Upgrade Arrows on")
    same({ r.appearanceHideLine, r.levelCorner, r.disenchantBorder }, { true, "BOTTOMLEFT", "purple" },
        "item marks: and has Hide Tooltip Line, Item Levels' corner, and the purple border")
    db = file({}, { preset = "developer", settings = { UpgradeArrows = { enabled = false } } })
    eq(read(db, "ItemMarks", "p").upgradeArrows, false, "item marks: a module turned off there stays off")

    -- The Minimap Button's quick toggle pick goes to the part's switch.
    db = { version = 42, settings = {}, data = { MinimapButton = { quickToggles = { ItemLevels = true } } },
        seenModules = { UpgradeArrows = "1.10.0" } }
    Store.Upgrade(db, { version = 42 })
    same(db.data.MinimapButton.quickToggles, { ["ItemMarks:itemLevels"] = true },
        "item marks: a quick toggle pick follows its module to the part's switch")
    eq(db.seenModules.UpgradeArrows, nil, "item marks: and the old names leave the modules seen")

    -- The old names lead to the parts. An option 1.10.0 never had isn't answered for.
    local to = Store.MovedModule("UpgradeArrows")
    same({ to.module, to.part, to.options.threshold, to.options.armorType },
        { "ItemMarks", "upgradeArrows", "upgradeThreshold", nil }, "item marks: Upgrade Arrows and its Threshold")
    to = Store.MovedModule("AlreadyKnown")
    same({ to.module, to.part, to.options.corner, to.options.tint }, { "ItemMarks", "alreadyKnown", "knownCorner", nil },
        "item marks: Already Known and its Corner")
    to = Store.MovedModule("ItemLevels")
    same({ to.module, to.part, to.options.overAddon }, { "ItemMarks", "itemLevels", "levelOverAddon" },
        "item marks: Item Levels and its In a Bag Addon's Bags Too")
end

-- Layout 44: Nameplates ----------------------------------------------------------------------------
-- Seven modules become parts of Nameplates: Player, NPC, and Quest Nameplates and Nameplate Combo
-- Points were on by default, Nameplate Colors, Nameplate Highlight (never released), and Dungeon
-- Nameplates off. Every setting takes its part's prefix, and so does each part's table of the
-- player's own CVar values, which must never be dropped: a CVar a part had set would stay set.
do
    local OLD = { "PlayerNameplates", "NpcNameplates", "QuestNameplates", "NameplateColors",
        "NameplateComboPoints", "NameplateHighlight", "DungeonNameplates" }
    local function parts(r)
        return { r.enabled, r.players, r.npcs, r.quests, r.colors, r.comboPoints, r.highlight, r.dungeons }
    end

    -- The three that were off turned on, and settings of each changed, the shared names apart.
    local db = file({ PlayerNameplates = { healthBar = "always", nameSize = 120, guildNames = "off", level = "off" },
        NpcNameplates = { healthBar = "never", nameSize = 60, titles = "hidden" },
        QuestNameplates = { size = 150, icon = "exclamation", outline = "OUTLINE" },
        NameplateColors = { enabled = true, boss = "pink", preview = "rare" },
        NameplateComboPoints = { size = 70, icon = "red", preview = true },
        NameplateHighlight = { enabled = true, strength = 50 },
        DungeonNameplates = { enabled = true, minions = true, battlegrounds = true } })
    local r = read(db, "Nameplates")
    same(parts(r), { true, true, true, true, true, true, true, true }, "nameplates: each part as its module was")
    same({ r.playerHealthBar, r.playerNameSize, r.playerGuildNames, r.playerLevel },
        { "always", 120, "off", "off" }, "nameplates: Player Nameplates' settings, under its prefix")
    same({ r.npcHealthBar, r.npcNameSize, r.npcTitles, r.npcLevel }, { "never", 60, "hidden", "before" },
        "nameplates: NPC Nameplates' own Health Bar and Name Size, apart from the players'")
    same({ r.questSize, r.questIcon, r.questOutline, r.comboSize, r.comboIcon, r.comboPreview },
        { 150, "exclamation", "OUTLINE", 70, "red", true }, "nameplates: a Size and an Icon each for two parts")
    same({ r.colorBoss, r.colorRare, r.colorPreview, r.highlightStrength, r.dungeonMinions, r.dungeonBattlegrounds },
        { "pink", "lightblue", "rare", 50, true, true }, "nameplates: and the rest")
    same(saved(db, "Nameplates"), { playerHealthBar = "always", playerNameSize = 120, playerGuildNames = "off",
        playerLevel = "off", npcHealthBar = "never", npcNameSize = 60, npcTitles = "hidden", questSize = 150,
        questIcon = "exclamation", questOutline = "OUTLINE", colors = true, colorBoss = "pink",
        colorPreview = "rare", comboSize = 70, comboIcon = "red", comboPreview = true, highlight = true,
        highlightStrength = 50, dungeons = true, dungeonMinions = true, dungeonBattlegrounds = true },
        "nameplates: nothing else written")
    gone(db, OLD, "nameplates")

    -- One that was on turned off, and an off module's setting kept.
    db = file({ NpcNameplates = { enabled = false, skipPets = true }, NameplateColors = { caster = "off" } })
    r = read(db, "Nameplates")
    same(parts(r), { true, true, false, true, false, true, false, false }, "nameplates: NPC Nameplates off stays off")
    same({ r.npcSkipPets, r.colorCaster }, { true, "off" }, "nameplates: an off module's setting comes along")

    -- All of them off: nothing of the module is on.
    db = file({ PlayerNameplates = { enabled = false }, NpcNameplates = { enabled = false },
        QuestNameplates = { enabled = false }, NameplateComboPoints = { enabled = false } })
    r = read(db, "Nameplates")
    eq(r.enabled and (r.players or r.npcs or r.quests or r.colors or r.comboPoints or r.highlight or r.dungeons),
        false, "nameplates: all off, nothing of it is on")

    -- Nothing saved: the defaults, and nothing made up.
    db = file({})
    eq(saved(db, "Nameplates"), nil, "nameplates: nothing saved, nothing written")
    same(parts(read(db, "Nameplates")), { true, true, true, true, false, true, false, false },
        "nameplates: reads its defaults, the four that were on")
    gone(db, OLD, "nameplates, nothing saved")

    -- The player's own CVar values each module was holding, each still its part's alone.
    db = { version = 11, settings = { DungeonNameplates = { enabled = true } }, data = {
        PlayerNameplates = { saved = { nameplateShowFriendlyPlayers = "0" } },
        NpcNameplates = { saved = { nameplateShowFriendlyNpcs = "0" } },
        DungeonNameplates = { saved = { nameplateSimplifiedTypes = "A" } },
    } }
    Store.Upgrade(db, { version = 11 })
    same(db.data.Nameplates, { playerSaved = { nameplateShowFriendlyPlayers = "0" },
        npcSaved = { nameplateShowFriendlyNpcs = "0" }, dungeonSaved = { nameplateSimplifiedTypes = "A" } },
        "nameplates: the CVar values each was holding come along, a table for each part")
    eq(db.data.PlayerNameplates == nil and db.data.NpcNameplates == nil and db.data.DungeonNameplates == nil, true,
        "nameplates: with nothing left under the old names")

    -- A 1.10.0 export.
    same(import({ PlayerNameplates = { enabled = false, nameColor = "white" }, NpcNameplates = { nameColor = "green" },
        NameplateColors = { enabled = true } }).Nameplates,
        { players = false, playerNameColor = "white", npcNameColor = "green", colors = true },
        "nameplates: an old export imports as it was")
    eq(import({ QuestNameplates = { side = "right" } }).QuestNameplates, nil, "nameplates: with no old name left")

    -- A profile on All Modules Off.
    db = file({}, { preset = "off", settings = { QuestNameplates = { enabled = true } } })
    same(parts(read(db, "Nameplates", "p")), { true, false, false, true, false, false, false, false },
        "nameplates: on All Modules Off, Quest Nameplates alone on is that part alone")
    db = file({}, { preset = "off" })
    eq(read(db, "Nameplates", "p").enabled, false, "nameplates: and nothing on leaves it off")

    -- Developer's Defaults: Player Nameplates' Earned Titles.
    db = file({}, { preset = "developer" })
    r = read(db, "Nameplates", "p")
    same(parts(r), { true, true, true, true, false, true, false, false },
        "nameplates: Developer's Defaults has the same four on")
    eq(r.playerTitles, true, "nameplates: and Player Nameplates' Earned Titles")
    eq(r.npcTitles, "always", "nameplates: which isn't NPC Nameplates' Titles")

    -- The Minimap Button's quick toggle picks go to the parts' switches.
    db = { version = 43, settings = {},
        data = { MinimapButton = { quickToggles = { PlayerNameplates = true, NameplateColors = true } } },
        seenModules = { QuestNameplates = "1.10.0" } }
    Store.Upgrade(db, { version = 43 })
    same(db.data.MinimapButton.quickToggles, { ["Nameplates:players"] = true, ["Nameplates:colors"] = true },
        "nameplates: quick toggle picks follow their modules to the parts' switches")
    eq(db.seenModules.QuestNameplates, nil, "nameplates: and the old names leave the modules seen")

    -- The old names lead to the parts. An option 1.10.0 never had isn't answered for, and neither
    -- is a module it never had.
    local to = Store.MovedModule("PlayerNameplates")
    same({ to.module, to.part, to.options.healthBar, to.options.guildNames, to.options.outline },
        { "Nameplates", "players", "playerHealthBar", "playerGuildNames", nil },
        "nameplates: Player Nameplates, its Health Bar and Guild Names")
    to = Store.MovedModule("NpcNameplates")
    same({ to.module, to.part, to.options.healthBar, to.options.titles },
        { "Nameplates", "npcs", "npcHealthBar", "npcTitles" }, "nameplates: NPC Nameplates and its own")
    to = Store.MovedModule("QuestNameplates")
    same({ to.part, to.options.outline, to.options.smooth }, { "quests", "questOutline", nil },
        "nameplates: Quest Nameplates' Outline, which 1.10.0 had, and not its Smooth Text")
    to = Store.MovedModule("DungeonNameplates")
    same({ to.part, to.options.minions }, { "dungeons", "dungeonMinions" }, "nameplates: Dungeon Nameplates")
    eq(Store.MovedModule("NameplateHighlight"), nil, "nameplates: nothing answers for Nameplate Highlight")
end

-- Layout 55: parts that moved ----------------------------------------------------------------------
-- 2.0.0's test builds had these parts in another module (Store.MovePart). A 1.10.0 file goes through
-- both moves, which the sections above check where the part shipped; here is a test build's file.
-- `tested` is one: layout 54, and optionally a profile `p`, as `file` has it.
local function tested(settings, profile, data)
    local db = { version = 54, settings = settings or {}, data = data or {} }
    if profile then
        db.profiles = { p = { name = "P", preset = profile.preset, settings = profile.settings or {}, data = {} } }
    end
    Store.Upgrade(db, { version = 54 })
    return db
end

-- Gray Quest Icons, from Quest Details to Talking to NPCs: a part off by default.
do
    local function talking(db, id)
        local r = read(db, "QuestGivers", id)
        return { r.enabled, r.autoQuest, r.autoGossip, r.grayIcons }
    end
    local db = tested({ QuestDetails = { grayIcons = true, levelColor = true } })
    same(talking(db), { true, false, false, true }, "gray quest icons: on stays on")
    same(saved(db, "QuestDetails"), { levelColor = true }, "gray quest icons: Quest Details keeps its own")
    db = tested({ QuestDetails = { grayIcons = true }, QuestGivers = { enabled = false, autoQuest = true } })
    same(talking(db), { true, false, false, true },
        "gray quest icons: it turns its module on, and not the parts that did nothing in it")
    db = tested({ QuestDetails = { enabled = false, grayIcons = true }, QuestGivers = { autoQuest = true } })
    same(talking(db), { true, true, false, false }, "gray quest icons: off with Quest Details stays off")
    db = tested({ QuestDetails = { enabled = false, grayIcons = true }, QuestGivers = { enabled = false } })
    same(talking(db), { false, false, false, true }, "gray quest icons: with both off it keeps its choice")
    db = tested({})
    same({ saved(db, "QuestDetails"), saved(db, "QuestGivers") }, {}, "gray quest icons: nothing saved, nothing written")
    db = tested({}, { preset = "off", settings = { QuestDetails = { enabled = true, grayIcons = true } } })
    same(talking(db, "p"), { true, false, false, true }, "gray quest icons: on All Modules Off, it alone")
end

-- Delete Junk for Loot, from Bags to Loot.
do
    local db = tested({ Bags = { junkDelete = true, junkDeleteChat = "game", freeSlots = 2 } })
    local r = read(db, "Loot")
    same({ r.enabled, r.fastLoot, r.junkDelete, r.junkDeleteChat }, { true, true, true, "game" },
        "delete junk: on stays on, with its settings")
    same(saved(db, "Bags"), { freeSlots = 2 }, "delete junk: Bags keeps its own")
    db = tested({}, { preset = "developer" })
    eq(read(db, "Loot", "p").junkDelete, true, "delete junk: on where a preset has it on")
    same(db.profiles.p.settings.Loot or {}, {}, "delete junk: with nothing written")
    db = tested({ Bags = { junkDelete = true } }, nil,
        { MinimapButton = { quickToggles = { ["Bags:junkDelete"] = "loot" } } })
    same(db.data.MinimapButton.quickToggles, { ["Loot:junkDelete"] = "loot" }, "delete junk: its quick toggle goes along")
end

-- Easy Delete from Bags, and Auto Confirm from the Enchanting module that's gone, to Item Popups;
-- Quick Disenchant from there to Bags.
do
    local function popups(db, id)
        local r = read(db, "ItemPopups", id)
        return { r.enabled, r.easyDelete, r.autoConfirm, r.equipBind }
    end
    local db = tested({ Bags = { easyDelete = true, freeSlots = 2 },
        Enchanting = { autoConfirm = true, equipBind = true, bind = true, quickDisenchant = true, quality = "purple" } })
    same(popups(db), { true, true, true, true }, "item popups: on stays on")
    eq(read(db, "ItemPopups").bind, true, "item popups: with Auto Confirm's settings")
    same(saved(db, "Bags"), { freeSlots = 2, quickDisenchant = true, disenchantQuality = "purple" },
        "item popups: Quick Disenchant and its quality in Bags, which keeps its own")
    gone(db, { "Enchanting" }, "item popups")
    db = tested({ Enchanting = { enabled = false, autoConfirm = true, quickDisenchant = true } })
    same(popups(db), { true, false, false, false }, "item popups: off with Enchanting off")
    eq(read(db, "Bags").quickDisenchant, false, "item popups: Quick Disenchant too")
    db = tested({ Bags = { enabled = false, easyDelete = true }, Enchanting = { quickDisenchant = true } })
    same(popups(db), { true, false, false, false }, "item popups: Easy Delete off with Bags off")
    local bags = read(db, "Bags")
    same({ bags.enabled, bags.quickDisenchant, bags.bagSlotCounter, bags.comprehendScrolls },
        { true, true, false, false }, "item popups: Quick Disenchant turns Bags on for itself alone")
    db = tested({ Enchanting = { enabled = true, autoConfirm = true } }, { preset = "off" })
    same(popups(db, "p"), { false, false, false, false }, "item popups: the other profile's stay off")
end

-- Pick Locks on Right Click, an option of Auto Open Containers' in 1.10.0, is a part of Bags beside it.
do
    local function picks(db)
        local r = read(db, "Bags")
        return { r.autoOpen, r.pickLocks }
    end
    same(picks(tested({ Bags = { autoOpen = true, pickLocks = true } })), { true, true }, "pick locks: on stays on")
    same(picks(tested({ Bags = { autoOpen = false, pickLocks = true } })), { false, false },
        "pick locks: it did nothing with Auto Open Containers off")
    same(picks(file({ AutoOpen = { enabled = true, pickLocks = true } })), { true, true }, "pick locks: 1.10.0's on")
    same(picks(file({ AutoOpen = { pickLocks = true } })), { false, false }, "pick locks: 1.10.0's, with it off")
end

-- Chat Link Tooltips, on by default, from Chat Text to Chat Tools, and Web Links the other way.
do
    local function chat(db, id)
        local text, tools = read(db, "ChatText", id), read(db, "ChatTools", id)
        return { text.enabled, text.questLinks, text.webLinks, tools.enabled, tools.copy, tools.chatLinkTooltips }
    end
    same(chat(tested({})), { true, true, false, true, true, true }, "chat links: as new")
    local db = tested({ ChatText = { position = "default" }, ChatTools = { webLinks = true } })
    same(chat(db), { true, true, true, true, true, true }, "chat links: on stays on")
    eq(read(db, "ChatTools").position, "default", "chat links: with its setting")
    same(chat(tested({ ChatText = { enabled = false }, ChatTools = { webLinks = true } })),
        { true, false, true, true, true, false }, "chat links: Web Links turns Chat Text on for itself alone")
    same(chat(tested({ ChatTools = { enabled = false, webLinks = true } })),
        { true, true, false, true, false, true }, "chat links: Chat Link Tooltips turns Chat Tools on for itself alone")
    same(chat(tested({ ChatText = { enabled = false }, ChatTools = { enabled = false } })),
        { false, true, false, false, true, true }, "chat links: with both off they keep their choices")
    same(chat(tested({}, { preset = "off" }), "p"), { false, true, false, false, true, true },
        "chat links: All Modules Off stays off")
end

-- Macros, one module with parts, comes apart: Smart Buff (on by default in it) is a module, Health
-- and Mana (off) is what's left of it, and Focus and Mark (off) is Target Markers'. Developer's
-- Defaults had Macros on, for Smart Buff.
do
    local function apart(db, id)
        local buff, macros, markers = read(db, "SmartBuff", id), read(db, "Macros", id), read(db, "TargetMarkers", id)
        return { buff.enabled, macros.enabled, markers.enabled, markers.ring, markers.focusMark }
    end
    for label, make in pairs({ ["1.10.0"] = file, tested = tested }) do
        local function named(what)
            return "macros, " .. label .. ": " .. what
        end
        local db = make({ Macros = { enabled = true, restore = true, restoreMana = false, smartBuffGroup = true } })
        same(apart(db), { true, true, false, true, false }, named("both on stay on"))
        same(saved(db, "Macros"), { enabled = true, restoreMana = false }, named("Health and Mana keeps its settings"))
        same(saved(db, "SmartBuff"), { enabled = true, smartBuffGroup = true }, named("Smart Buff takes its own"))
        db = make({ Macros = { enabled = true } })
        same(apart(db), { true, false, false, true, false }, named("Smart Buff alone stays alone"))
        db = make({ Macros = { enabled = true, smartBuff = false, restore = true } })
        same(apart(db), { false, true, false, true, false }, named("and Health and Mana alone"))
        db = make({ Macros = { restore = true, smartBuffKey = false } })
        same(apart(db), { false, false, false, true, false }, named("off stays off"))
        eq(read(db, "SmartBuff").smartBuffKey, false, named("with its settings"))
        same({ saved(db, "Macros") }, { {} }, named("and nothing left behind"))
        db = make({}, { preset = "developer" })
        same(apart(db, "p"), { true, false, true, true, false }, named("Developer's Defaults has Smart Buff on"))
        same({ saved(db, "Macros", "p"), saved(db, "SmartBuff", "p"), saved(db, "TargetMarkers", "p") }, { {}, {}, {} },
            named("with nothing written"))
        db = make({}, { preset = "developer", settings = { Macros = { enabled = false } } })
        eq(apart(db, "p")[1], false, named("but not where the player turned it off"))
        db = make({}, { preset = "off", settings = { Macros = { enabled = true } } })
        same(apart(db, "p"), { true, false, false, true, false }, named("on All Modules Off, Smart Buff alone"))
    end
    local db = tested({ Macros = { enabled = true, smartBuff = false, focusMark = true, focusMarker = "3" } })
    same(apart(db), { false, false, true, false, true }, "macros: Focus and Mark turns Target Markers on for itself alone")
    eq(read(db, "TargetMarkers").focusMarker, "3", "macros: with its marker")
    db = tested({ Macros = { enabled = true, focusMark = true }, TargetMarkers = { enabled = true, scale = 120 } })
    same(apart(db), { true, false, true, true, true }, "macros: beside a ring that was on")
    db = tested({ Macros = { focusMark = true }, TargetMarkers = { enabled = true } })
    same(apart(db), { false, false, true, true, false }, "macros: off with Macros off")

    -- What's kept: the account's record of the macros we wrote, the Reminder Button's place, a
    -- character's pet, and quick toggles.
    db = tested({ Macros = { enabled = true } }, nil, {
        Macros = { managed = { ["Buff - F++"] = "text" }, left = {}, smartBuffX = 5, smartBuffScale = 120 },
        MinimapButton = { quickToggles = { Macros = "other", ["Macros:restore"] = "loot" } },
    })
    same(db.macros, { managed = { ["Buff - F++"] = "text" } }, "macros: the record of what we wrote")
    same(db.data.SmartBuff, { smartBuffX = 5, smartBuffScale = 120 }, "macros: the button's place and size")
    eq(db.data.Macros, nil, "macros: nothing left under the old name")
    same(db.data.MinimapButton.quickToggles, { SmartBuff = "other", Macros = "loot" }, "macros: the quick toggles")
    local char = { version = 54, data = { Macros = { smartBuffPetState = { spell = 688 } } } }
    Store.Upgrade({ version = 55 }, char)
    same(char.data, { SmartBuff = { smartBuffPetState = { spell = 688 } } }, "macros: the character's pet")
end

-- Talent Planner is a part of its own module, titled Talents now, and Talent Gear Sets comes to it
-- from Small Helpers.
do
    local function talents(db, id)
        local r = read(db, "TalentPlanner", id)
        return { r.enabled, r.planner, r.talentGear }
    end
    for label, make in pairs({ ["1.10.0"] = file, tested = tested }) do
        same(talents(make({})), { true, true, false }, "talents, " .. label .. ": as new")
        local db = make({ TalentPlanner = { enabled = true, glow = false, reminder = true } })
        same(talents(db), { true, true, false }, "talents, " .. label .. ": on stays on")
        same(saved(db, "TalentPlanner"), { enabled = true, glow = false, reminder = true },
            "talents, " .. label .. ": with its settings")
        same(talents(make({ TalentPlanner = { enabled = false } })), { false, true, false },
            "talents, " .. label .. ": off stays off")
        same(talents(make({}, { preset = "off" }), "p"), { false, true, false },
            "talents, " .. label .. ": All Modules Off stays off")
    end
    local db = tested({ SmallHelpers = { talentGear = true, talentGearChat = "off" } })
    same(talents(db), { true, true, true }, "talents: Talent Gear Sets stays on")
    eq(read(db, "TalentPlanner").talentGearChat, "off", "talents: with its setting")
    eq(saved(db, "SmallHelpers"), nil, "talents: and nothing left in Small Helpers")
    db = tested({ SmallHelpers = { talentGear = true }, TalentPlanner = { enabled = false } })
    same(talents(db), { true, false, true }, "talents: it turns the module on without the planner")
    same(talents(tested({ SmallHelpers = { enabled = false, talentGear = true } })), { true, true, false },
        "talents: off with Small Helpers off")
    local char = { version = 54, data = { SmallHelpers = { talentGearSets = { 0, 3 }, last = 7 },
        TalentPlanner = { builds = { {} } } } }
    Store.Upgrade({ version = 55 }, char)
    same(char.data, { SmallHelpers = { last = 7 }, TalentPlanner = { builds = { {} }, talentGearSets = { 0, 3 } } },
        "talents: a character's sets go along, and the companion stays")
end

-- Buff Timers is a part of its own module, titled Buffs and Debuffs now, and its Sort Buffs dropdown a
-- checkbox part with the side under it.
do
    local function buffs(db, id)
        local r = read(db, "BuffTimers", id)
        return { r.enabled, r.timers, r.sort, r.sortSide, r.hideTracking }
    end
    for label, make in pairs({ ["1.10.0"] = file, tested = tested }) do
        same(buffs(make({})), { true, true, false, "left", false }, "buffs, " .. label .. ": as new")
        local db = make({ BuffTimers = { enabled = true, limit = "all", sort = "right", hideTracking = true } })
        same(buffs(db), { true, true, true, "right", true }, "buffs, " .. label .. ": each option its part")
        eq(read(db, "BuffTimers").limit, "all", "buffs, " .. label .. ": the clocks' own setting stays")
        same(buffs(make({ BuffTimers = { sort = "left" } })), { true, true, true, "left", false },
            "buffs, " .. label .. ": sorted to the left")
        same(buffs(make({ BuffTimers = { sort = "off" } })), { true, true, false, "left", false },
            "buffs, " .. label .. ": Off is off")
        same(buffs(make({ BuffTimers = { enabled = false, sort = "right" } })), { false, true, true, "right", false },
            "buffs, " .. label .. ": off stays off, with its choice kept")
        same(buffs(make({}, { preset = "developer" }), "p"), { true, true, false, "left", true },
            "buffs, " .. label .. ": Developer's Defaults hides tracking")
    end
    same(import({ BuffTimers = { sort = "right" } }).BuffTimers, { sort = true, sortSide = "right" },
        "buffs: an import's too")
end

-- Friends and Who List Colors, an option of Class Colors before it was a part of Windows.
do
    local function names(db, id)
        local w, u = read(db, "Windows", id), read(db, "UnitFrames", id)
        return { w.enabled, w.socialNames, w.offlineFriends, u.enabled, u.classColors }
    end
    for label, make in pairs({
        ["1.10.0"] = function(colors, ...)
            return file({ ClassColors = colors }, ...)
        end,
        tested = function(colors, ...)
            local settings = colors and { UnitFrames = { classColors = colors.enabled,
                socialNames = colors.socialNames, offlineFriends = colors.offlineFriends } } or {}
            return tested(settings, ...)
        end,
    }) do
        same(names(make(nil)), { true, true, true, true, true }, "social names, " .. label .. ": as new")
        same(names(make({ socialNames = false })), { true, false, true, true, true },
            "social names, " .. label .. ": off stays off")
        same(names(make({ offlineFriends = false })), { true, true, false, true, true },
            "social names, " .. label .. ": with its option")
        same({ read(make({ enabled = false }), "Windows").socialNames }, { false },
            "social names, " .. label .. ": off with Class Colors off")
    end
    local db = tested({ Windows = { enabled = false } })
    same(names(db), { true, true, true, true, true }, "social names: Windows turns on for it")
    local r = read(db, "Windows")
    same({ r.movableWindows, r.addonsList, r.localCalendar, r.macroIconSearch }, { false, false, false, false },
        "social names: and for it alone")
    same(names(tested({ UnitFrames = { enabled = false } })), { true, false, true, false, true },
        "social names: off with Unit Frames off")
end

-- Recipe List, Crafting Costs' options before it was a part.
for label, make in pairs({ ["1.10.0"] = file, tested = tested }) do
    local function parts(settings, ...)
        local p = read(make({ Professions = settings }, ...), "Professions")
        return { p.enabled, p.crafting, p.recipeList, p.craftingSort, p.craftingFlat }
    end
    same(parts(nil), { true, true, true, "off", false }, "recipe list, " .. label .. ": as new")
    same(parts({ craftingSort = "profit", craftingFlat = true }), { true, true, true, "profit", true },
        "recipe list, " .. label .. ": its sort stays")
    same(parts({ crafting = false, craftingSort = "cost" }), { true, false, false, "cost", false },
        "recipe list, " .. label .. ": off with Crafting Costs off")
end

-- Solid Bars, an option of each bar's text before it was a part, and Watch Faction You Gain With.
for label, make in pairs({
    ["1.10.0"] = function(xp, rep, ...)
        return file({ XPBarText = xp, RepBarText = rep }, ...)
    end,
    tested = function(xp, rep, ...)
        xp, rep = xp or {}, rep or {}
        return tested({ XPRepBars = { xpText = xp.enabled, xpSolid = xp.solid, repText = rep.enabled,
            repSolid = rep.solid, autoWatch = rep.autoWatch } }, ...)
    end,
}) do
    local function solid(...)
        local r = read(make(...), "XPRepBars")
        return { r.solidBars, r.xpSolid, r.repSolid }
    end
    same(solid(), { false, true, true }, "solid bars, " .. label .. ": off, with both ticked for later")
    same(solid({ solid = true }, { solid = true }), { true, true, true }, "solid bars, " .. label .. ": both")
    same(solid({ solid = true }), { true, true, false }, "solid bars, " .. label .. ": the experience bar's alone")
    same(solid(nil, { solid = true }), { true, false, true }, "solid bars, " .. label .. ": the reputation bar's alone")
    same(solid({ solid = true, enabled = false }), { false, true, true },
        "solid bars, " .. label .. ": off where its text was off, as it was")
    local function watch(rep)
        local r = read(make(nil, rep), "XPRepBars")
        return { r.repText, r.autoWatch }
    end
    same(watch({ autoWatch = true }), { true, true }, "watch faction, " .. label .. ": on stays on")
    same(watch({ autoWatch = true, enabled = false }), { false, false },
        "watch faction, " .. label .. ": off where the text was off")
end
do
    local db = file({}, { preset = "developer", settings = {} })
    local r = read(db, "XPRepBars", "p")
    same({ r.solidBars, r.xpSolid, r.repSolid }, { true, true, true }, "solid bars: both for Developer's Defaults")
    eq(saved(db, "XPRepBars"), nil, "solid bars: nothing saved, nothing written")
    db = tested({}, { preset = "developer", settings = { XPRepBars = { repSolid = false } } })
    r = read(db, "XPRepBars", "p")
    same({ r.solidBars, r.xpSolid, r.repSolid }, { true, true, false }, "solid bars: but for one it turned off")
end

-- Damage Estimates, a module of its own in the test builds, in Tooltips.
do
    local KEYS = { "damageEstimates", "damagePlace", "damageTicks", "damageColors", "damageLearn" }
    local PARTS = { "enabled", "unitTooltips", "healthBar", "questObjectives", "iconsBorder", "position", "hide" }
    local function pick(r, keys)
        local list = {}
        for i, key in ipairs(keys) do
            list[i] = r[key]
        end
        return list
    end
    local ON = { true, true, true, true, true, true, true }
    for label, make in pairs({ ["1.10.0"] = file, tested = tested }) do
        local db = make({ Tooltips = { hideInCombat = true, border = "off", scale = 120 } })
        local r = read(db, "Tooltips")
        same(pick(r, PARTS), ON, "tooltips, " .. label .. ": every part that was there is on")
        same({ r.hideInCombat, r.border, r.scale }, { true, "off", 120 }, "tooltips, " .. label .. ": its settings stay")
        same(pick(r, KEYS), { false, "line", false, false, false }, "tooltips, " .. label .. ": Damage Estimates off")
        eq(read(make({ Tooltips = { enabled = false } }), "Tooltips").enabled, false,
            "tooltips, " .. label .. ": off stays off")
    end
    eq(saved(tested({}), "Tooltips"), nil, "damage estimates: nothing saved, nothing written")
    local function set() -- a new table each time: a move empties the one it's given
        return { enabled = true, place = "after", ticks = true, schoolColors = true, learn = true }
    end
    local db = tested({ DamageEstimates = set() })
    local r = read(db, "Tooltips")
    same(pick(r, KEYS), { true, "after", true, true, true }, "damage estimates: on with every setting")
    same(pick(r, PARTS), ON, "damage estimates: beside the rest of Tooltips")
    gone(db, { "DamageEstimates" }, "damage estimates")
    r = read(tested({ DamageEstimates = set(), Tooltips = { enabled = false } }), "Tooltips")
    same(pick(r, KEYS), { true, "after", true, true, true }, "damage estimates: turns Tooltips on")
    same(pick(r, PARTS), { true, false, false, false, false, false, false }, "damage estimates: for itself alone")
    r = read(tested({ DamageEstimates = { place = "replace", learn = true } }), "Tooltips")
    same(pick(r, KEYS), { false, "replace", false, false, true }, "damage estimates: off keeps its settings")
    r = read(tested({}, { preset = "developer", settings = { DamageEstimates = set() } }), "Tooltips", "p")
    same(pick(r, KEYS), { true, "after", true, true, true }, "damage estimates: in a profile on a preset")
    same({ r.sideIcon, r.hideClickHint }, { true, true }, "damage estimates: with the preset's own tooltips")
end

-- Hide Macro Names, an option of Keybind Text's before it was a part (Store.MovePart's `under`).
do
    local db = tested({ ActionBars = { keybindText = true, hideMacroNames = true } })
    eq(read(db, "ActionBars").hideMacroNames, true, "hide macro names: on with Keybind Text stays on")
    db = tested({ ActionBars = { hideMacroNames = true } })
    eq(read(db, "ActionBars").hideMacroNames, false, "hide macro names: off with Keybind Text off, as it was")
    db = tested({}, { preset = "developer", settings = { ActionBars = { hideMacroNames = true } } })
    eq(read(db, "ActionBars", "p").hideMacroNames, true, "hide macro names: on where a preset had Keybind Text on")
end

-- Old names ---------------------------------------------------------------------------------------
-- Auto Decline's Party Invites went with its module, to Party Invites' Decline Other Invites.
do
    local to = Store.MovedModule("AutoDecline")
    eq(to.module .. "." .. to.options.partyInvites, "Invites.declineOthers", "old names: Auto Decline's Party Invites")
    eq(ns.modules.Invites.defaults.declineOthers, false, "old names: which is there")
end

-- Every module that's gone says where it went (Store.ModuleMoved) to a module, part, or option that
-- is there, so the API and /fpp keep answering it; and every moved option goes to one that is.
do
    local function hasOption(module, key)
        for _, option in ipairs(module.options or {}) do
            if option.key == key then
                return option
            end
        end
    end
    for old, to in pairs(Store.MovedModules()) do
        local module = ns.modules[to.module]
        eq(module ~= nil, true, "old names: " .. old .. " went to a module that's there")
        eq(ns.modules[old], nil, "old names: " .. old .. " is gone")
        local key = to.part or to.option
        if module and key then
            local option = hasOption(module, key)
            eq(option ~= nil, true, "old names: " .. old .. " went to an option that's there")
            local values = type(to.value) == "table" and to.value or { to.value }
            for _, value in ipairs(to.value ~= nil and values or {}) do
                local found = false
                for _, choice in ipairs(option and option.choices or {}) do
                    found = found or choice[1] == value
                end
                eq(found, true, "old names: " .. old .. "'s value " .. tostring(value) .. " is a choice")
            end
        end
        for oldKey, newKey in pairs(module and to.options or {}) do
            eq(hasOption(module, newKey) ~= nil, true, "old names: " .. old .. "." .. oldKey .. " went to an option")
        end
        for _, field in ipairs({ "title", "description" }) do
            if to[field] then
                eq(type(ns.L[to[field]]), "string", "old names: " .. old .. "'s " .. field .. " is a string")
            end
        end
    end
end
