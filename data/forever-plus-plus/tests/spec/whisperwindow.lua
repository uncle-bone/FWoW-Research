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
time = time or os.time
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
