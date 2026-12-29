-- Loot: taking loot and seeing what was taken, in parts: Fast Loot (everything at once, with the
-- loot window hidden meanwhile), Loot Log (what you loot as a few lines on screen), Loot Rolls
-- (the Need, Greed, and Pass rolls placed in Edit Mode), Delete Junk for Loot (a button on the loot
-- window that makes room in full bags), and Auto Roll (Greed or Pass by itself on the rolls the
-- player set a rule for). Each part is a file in this folder, all but Auto Roll written as the
-- module each was; they share nothing but this page. Auto Roll's rules file shares
-- `module.internal.autoRoll` with it, Loot Log's history `module.internal.logHistory`, and Loot Rolls'
-- Roll List `module.internal.rollList`.
--
-- Up to 1.10.0 these were modules, FastLoot, LootLog, LootRolls, and JunkDelete. The move below
-- (layout 35) gives each of the first three's on/off to its part and its settings to this module.
-- Delete Junk for Loot went to Bags first (layout 36, Bags.lua) and comes here from there.
local _, ns = ...

local L = ns.L
local Store = ns.Store

local module = ns.NewModule("Loot", L.LOOT_DESC, {
    enabled = true,
})
module.title = L.LOOT_TITLE
module.group = "items"
-- No `added`: its parts are older than it.
module.internal = { autoRoll = {}, rollList = {} }

-- Layout 35: the three modules become this one's parts. Fast Loot was on by default; Loot Log and
-- Loot Rolls off, and Loot Rolls on in Developer's Defaults, as their parts are. Loot Log and Loot
-- Rolls each have a frame in Edit Mode, so each one's place and scale (and Loot Rolls' Grow) take
-- their part's name.
Store.Move(35, function(root, db)
    Store.MergeParts(root, "Loot", {
        { old = "FastLoot", part = "fastLoot" },
        { old = "LootLog", part = "lootLog", default = false,
            keys = { "items", "quality", "currency", "money", "group", "fade", "duration", "lines",
                "mouse", "hideInChat", "border", "background",
                logScale = "scale", logX = "x", logY = "y" } },
        { old = "LootRolls", part = "lootRolls", default = false, presets = { developer = true },
            keys = { "spacing", "preview", "timer", "counts", "names",
                rollsScale = "scale", rollsX = "x", rollsY = "y", rollsGrow = "grow" } },
    }, db)
end)
-- 1.10.0's Fast Loot had no options.
Store.ModuleMoved("FastLoot", { module = "Loot", part = "fastLoot",
    title = "FASTLOOT_TITLE", description = "FASTLOOT_DESC" })
Store.ModuleMoved("LootLog", { module = "Loot", part = "lootLog",
    title = "LOOTLOG_TITLE", description = "LOOTLOG_DESC",
    options = { items = "items", quality = "quality", currency = "currency", money = "money",
        group = "group", fade = "fade", duration = "duration", lines = "lines", mouse = "mouse",
        hideInChat = "hideInChat", border = "border", background = "background",
        scale = "logScale" } })
Store.ModuleMoved("LootRolls", { module = "Loot", part = "lootRolls",
    title = "LOOTROLLS_TITLE", description = "LOOTROLLS_DESC",
    options = { timer = "timer", counts = "counts", names = "names", scale = "rollsScale",
        grow = "rollsGrow", spacing = "spacing", preview = "preview" } })

-- Layout 55: Delete Junk for Loot comes from Bags.
Store.MovePart(55, { from = "Bags", to = "Loot", part = "junkDelete", default = false,
    presets = { developer = true }, keys = { "common", "confirm", "place", "onButton", "junkDeleteChat" } })
Store.ModuleMoved("JunkDelete", { module = "Loot", part = "junkDelete",
    title = "DELETEJUNK_TITLE", description = "JUNKDELETE_DESC",
    options = { common = "common", confirm = "confirm", place = "place", onButton = "onButton",
        chat = "junkDeleteChat" } })
