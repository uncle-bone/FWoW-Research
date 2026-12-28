-- Whisper Window's conversations: whose a name typed by hand is, and a held-back whisper shown
-- after its [Show Message] link. The window itself is a stand-in.
local T = ...
local c = T.Core()
local ns, eq = c.ns, T.eq

ns.Chat = { AddFilter = function() return true end, RemoveFilter = function() end,
    HiddenNotice = function() return {} end }
ns.Gamepad = { On = function() return false end }
local lines = {}
C_ChatInfo = { GetChatLineText = function(id) return lines[id] end }
time, date = time or os.time, date or os.date
ERR_CHAT_PLAYER_NOT_FOUND_S = "No player named '%s' is currently playing."
T.load("Locales/enUS/Chat", ns)
T.load("Modules/Chat/WhisperWindow/WhisperWindow", ns)
local module = ns.modules.WhisperWindow
local internal = module.internal
ns.Players.Use = function() end
function internal.EnableWindow() end
function internal.Changed() end
function internal.IsReading() return true end
function internal.IsShown() return true end
c.Login()
ns.SetEnabled("WhisperWindow", true)

local function whisper(sender, text, lineID)
    c.fire("CHAT_MSG_WHISPER", text, sender, "", "", "", "", 0, 0, "", 0, lineID)
end

-- A held-back whisper keeps its line for as long as it's kept, whatever Lua cleans up meanwhile.
whisper("Bob-Jones", "[held back]", 41)
whisper("Bob-Jones", "hello", 42)
collectgarbage()
collectgarbage()
lines[41] = "the real text"
internal.Uncensor(41)
local jones = internal.Conversations()["bob-jones"]
eq(jones and jones.messages[1].text, "the real text", "whispers: [Show Message] shows the text")
eq(jones and jones.messages[2].text, "hello", "whispers: and touches no other")
internal.Uncensor(99) -- a line that isn't one of ours

-- New Whisper: a first name finds the one there is, a full name only that player.
eq(internal.Start("bob"), jones, "whispers: a first name opens the conversation there is")
eq(internal.Start("BOB jones"), jones, "whispers: a full name typed with a space")
local smith = internal.Start("Bob Smith")
eq(smith ~= jones, true, "whispers: another surname is another player")
eq(smith.name, "Bob Smith", "whispers: and the whisper goes to the name typed")
eq(internal.Start("bob-smith"), smith, "whispers: typed again, it's the same conversation")
whisper("Bob-Smith", "hi", 43)
eq(internal.Conversations()["bob-smith"], smith, "whispers: the player's own whisper lands in it")
eq(smith.name, "Bob-Smith", "whispers: which takes the game's spelling of the name")
eq(#jones.messages, 2, "whispers: and not in the other Bob's")
local amy = internal.Start("Amy")
whisper("Amy-Reed", "hi", 44)
eq(internal.Conversations()["amy-reed"], amy, "whispers: a first name typed is claimed by who answers")

-- Offline when first whispered: the name typed still waits for the player it belongs to.
local tom = internal.Start("tom")
c.fire("CHAT_MSG_SYSTEM", ERR_CHAT_PLAYER_NOT_FOUND_S:format("tom"))
eq(#tom.messages, 1, "whispers: a failed whisper says so in its conversation")
whisper("Tom-Hale", "back", 45)
eq(internal.Conversations()["tom-hale"], tom, "whispers: which their whisper later lands in")
local tess = internal.Start("Tess Vale")
c.fire("CHAT_MSG_SYSTEM", ERR_CHAT_PLAYER_NOT_FOUND_S:format("Tess Vale"))
eq(#tess.messages, 1, "whispers: a full name typed with a space too")

-- What a conversation shows, in order: a day over its first whisper, and a name over whispers that
-- follow each other from one side.
do
    local noon = os.time({ year = 2026, month = 12, day = 24, hour = 12 })
    local function message(kind, minutes)
        return { kind = kind, text = "", time = noon + minutes * 60 }
    end
    local messages = { message("in", 0), message("in", 2), message("out", 3), message("out", 20),
        message("info", 21), message("out", 22), message("out", 24 * 60) }
    local function shape(days, names)
        local out = {}
        for i, part in ipairs(internal.Parts(messages, days, names)) do
            out[i] = part.day and "day" or part.name and "name" or part.message.kind
        end
        return table.concat(out, " ")
    end
    eq(shape(false, false), "in in out out info out out", "whispers: the messages alone")
    eq(shape(true, false), "day in in out out info out day out", "whispers: a line over each day's first")
    eq(shape(false, true), "name in in name out name out info name out name out",
        "whispers: a name where the side changes, after a while, and after an away reply")
    eq(shape(true, true), "day name in in name out name out info name out day name out", "whispers: both")
    eq(#internal.Parts({}, true, true), 0, "whispers: nothing for an empty conversation")
end
