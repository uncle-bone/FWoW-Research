-- Chat Tools: what Forever++ adds for working with chat, in parts: Chat Copy (the chat as text to
-- copy), Chat History (the latest lines kept across a login), Chat Arrow Keys (the arrow keys in the
-- chat box without Alt), and Chat Link Tooltips (a link's tooltip under the mouse). Each part is a
-- file in this folder, written as the module it was. What changes the chat window's frame, or what
-- its lines say, is in other modules.
--
-- Up to 1.10.0 these were modules, ChatCopy, ChatHistory, ChatArrowKeys, and ChatLinkTooltips. The
-- move below (layout 28) gives each of the first three's on/off to its part and its settings and
-- data to this module. Chat Link Tooltips went to Chat Text first (layout 38, ChatText.lua) and
-- comes here from there.
local _, ns = ...

local L = ns.L
local Store = ns.Store

local module = ns.NewModule("ChatTools", L.CHATTOOLS_DESC, {
    enabled = true,
})
module.title = L.CHATTOOLS_TITLE
module.group = "chat"
-- No `added`: its parts are older than it.

-- Layout 28: the three modules become this one's parts. Where Chat Copy's window was left and
-- Chat History's lines take names that say whose they are.
Store.Move(28, function(root, db)
    Store.MergeParts(root, "ChatTools", {
        { old = "ChatCopy", part = "copy", keys = { "stamps", copyLayout = "layout" } },
        { old = "ChatHistory", part = "history", keys = { "lines", "divider" } },
        { old = "ChatArrowKeys", part = "arrowKeys" },
    }, db)
end)
-- Chat History's lines are each character's own.
ns.MigrateCharacter(28, function(char)
    Store.MoveCharacterData(char, "ChatHistory", "ChatTools", { historyLines = "saved" })
end)
Store.ModuleMoved("ChatCopy", { module = "ChatTools", part = "copy",
    title = "CHATCOPY_TITLE", description = "CHATCOPY_DESC", options = { stamps = "stamps" } })
Store.ModuleMoved("ChatHistory", { module = "ChatTools", part = "history",
    title = "CHATHISTORY_TITLE", description = "CHATHISTORY_DESC",
    options = { lines = "lines", divider = "divider" } })
Store.ModuleMoved("ChatArrowKeys", { module = "ChatTools", part = "arrowKeys",
    title = "CHATARROWKEYS_TITLE", description = "CHATARROWKEYS_DESC", options = {} })

-- Layout 55: Chat Link Tooltips comes from Chat Text.
Store.MovePart(55, { from = "ChatText", to = "ChatTools", part = "chatLinkTooltips", keys = { "position" } })
Store.ModuleMoved("ChatLinkTooltips", { module = "ChatTools", part = "chatLinkTooltips",
    title = "CHATLINKTOOLTIPS_TITLE", description = "CHATLINKTOOLTIPS_DESC",
    options = { position = "position" } })
