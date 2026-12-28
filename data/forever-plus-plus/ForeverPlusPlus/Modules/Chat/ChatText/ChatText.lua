-- Chat Text: what the lines in the chat windows say, in parts: Chat Levels (a player's level before
-- their name), Short Channel Names, Quest Links (Questie's plain-text quests made links), Web Links
-- (web addresses made links), Mentions (the player's name in color), and Chat Filters (the game's
-- own chat noise kept out). Each part is a file in this folder, written as a module; they share
-- nothing but this page.
--
-- Up to 1.10.0 four of these were modules, ChatLevels, ShortChannelNames, QuestLinks, and
-- ChatFilters. The move below (layout 38) gives each old module's on/off to its part and its
-- settings to this module. A fifth, ChatLinkTooltips, goes on from here to Chat Tools (layout 55).
local _, ns = ...

local L = ns.L
local Store = ns.Store

local module = ns.NewModule("ChatText", L.CHATTEXT_DESC, {
    enabled = true,
})
module.title = L.CHATTEXT_TITLE
module.group = "chat"
-- No `added`: its parts are older than it.

-- Layout 38: the five modules become this one's parts. Chat Link Tooltips and Quest Links were on
-- by default; Chat Levels, Short Channel Names, and Chat Filters off, and Short Channel Names on in
-- Developer's Defaults, as their parts are. No two had a setting of the same name.
Store.Move(38, function(root, db)
    Store.MergeParts(root, "ChatText", {
        { old = "ChatLevels", part = "chatLevels", default = false, keys = { "lookup" } },
        { old = "ShortChannelNames", part = "shortChannelNames", default = false,
            presets = { developer = true }, keys = { "style", "chatTypes" } },
        { old = "ChatLinkTooltips", part = "chatLinkTooltips", keys = { "position" } },
        { old = "QuestLinks", part = "questLinks", keys = { "levels" } },
        { old = "ChatFilters", part = "chatFilters", default = false,
            keys = { "learned", "duels", "channels", "drunk", "online", "away", "addon" } },
    }, db)
end)
Store.ModuleMoved("ChatLevels", { module = "ChatText", part = "chatLevels",
    title = "CHATLEVELS_TITLE", description = "CHATLEVELS_DESC", options = { lookup = "lookup" } })
Store.ModuleMoved("ShortChannelNames", { module = "ChatText", part = "shortChannelNames",
    title = "SHORTCHANNELNAMES_TITLE", description = "SHORTCHANNELNAMES_DESC",
    options = { style = "style", chatTypes = "chatTypes" } })
Store.ModuleMoved("QuestLinks", { module = "ChatText", part = "questLinks",
    title = "QUESTLINKS_TITLE", description = "QUESTLINKS_DESC", options = { levels = "levels" } })
Store.ModuleMoved("ChatFilters", { module = "ChatText", part = "chatFilters",
    title = "CHATFILTERS_TITLE", description = "CHATFILTERS_DESC",
    options = { learned = "learned", duels = "duels", channels = "channels", drunk = "drunk",
        online = "online", away = "away", addon = "addon" } })

-- Layout 55: Web Links, new in 2.0.0, comes from Chat Tools, where its test builds had it.
Store.MovePart(55, { from = "ChatTools", to = "ChatText", part = "webLinks", default = false })
