-- Windows' Friends and Who List Colors (up to 1.10.0 an option of Class Colors): online friends' names
-- in the friends list and names in the who list in their class color, as the guild roster does
-- itself. With Offline Friends on, offline friends' names are in the class Forever++ last saw them
-- as (ns.Players).
--
-- Both lists' rows are scroll box buttons, so we listen for the scroll box's OnInitializedFrame,
-- which it sends for addons after Blizzard's own initializer has filled a row, and recolor the row
-- then.
local _, ns = ...

local _G, setmetatable = _G, setmetatable
local ipairs, pairs, format, wipe = ipairs, pairs, string.format, wipe
local C_FriendList, GetPlayerInfoByGUID = C_FriendList, GetPlayerInfoByGUID

local L = ns.L
local readable = ns.IsReadable
local classColorOf = ns.Colors.ClassToken

local module = ns.modules.Windows:NewPart({
    key = "socialNames", name = L.SOCIALNAMES_TITLE, description = L.SOCIALNAMES_DESC,
    section = L.SOCIALNAMES_TITLE,
}, {
    socialNames = true,
    offlineFriends = true,
})
module.added = "0.8.0"
module:AddOptions({
    { key = "offlineFriends", name = L.SOCIALNAMES_OFFLINE, description = L.SOCIALNAMES_OFFLINE_DESC,
        added = "1.0.0-beta.1" },
})

-- Layout 55: it was a checkbox of Unit Frames' Class Colors, and did nothing while that was off.
ns.Store.MovePart(55, { from = "UnitFrames", to = "Windows", part = "socialNames",
    keys = { "offlineFriends" }, under = { part = "classColors" } })
for _, key in ipairs({ "socialNames", "offlineFriends" }) do
    ns.Store.OptionMoved("UnitFrames", key, "Windows", key)
    ns.Store.OptionMoved("ClassColors", key, "Windows", key) -- the module's name up to 1.10.0
end

local weak = { __mode = "k" }
local FRIENDS_ADDON, WHO_ADDON = "Blizzard_FriendsFrame", "Blizzard_GroupFinder_VanillaStyle"
local lists = {} -- scroll box -> its paint function, while the part is on
local friendPainted = setmetatable({}, weak) -- friend button -> true while its name is colored
local whoColor = setmetatable({}, weak) -- who row's name -> { r, g, b, a } before we colored it

local function offlineOn()
    return module.enabled and module.db.offlineFriends
end

-- The player cache learns only while some module uses it, so it's ours only while offline
-- friends are colored.
local function syncPlayers()
    if offlineOn() then
        ns.Players.Use(module)
    else
        ns.Players.Release(module)
    end
end

-- A friend's class token: from their GUID when the client knows it, else from the localized
-- class name the friend info carries.
local function friendClass(info)
    if info.guid and GetPlayerInfoByGUID then
        local _, class = GetPlayerInfoByGUID(info.guid)
        if readable(class) and class then
            return class
        end
    end
    return ns.Players.ClassToken(info.className)
end

-- Blizzard draws an online WoW friend as "Name, Level 60 Warrior" in one flat color, and an
-- offline one as just the name in gray, so we write the same line with only the name in its class
-- color. Without `color` it's Blizzard's line.
local function friendText(info, color)
    local name = color and ns.Colors.Text(color, info.name) or info.name
    if not info.connected then
        return name
    end
    return name .. ", " .. format(_G.FRIENDS_LEVEL_TEMPLATE, info.level, info.className)
end

-- An offline friend's class isn't sent, so it's the one they had when last seen.
local function offlineClass(info)
    local seen = ns.Players.Get(info.guid, info.name)
    return seen and seen.class
end

local function paintFriend(_, button, elementData)
    local info
    if elementData and elementData.buttonType == _G.FRIENDS_BUTTON_TYPE_WOW and button.name then
        info = C_FriendList.GetFriendInfoByIndex(elementData.id)
    end
    if not (info and info.name) then
        friendPainted[button] = nil -- a different kind of row now, which Blizzard has redrawn
        return
    end
    local color
    if info.connected then
        color = module.enabled and classColorOf(friendClass(info))
    else
        color = offlineOn() and classColorOf(offlineClass(info))
    end
    if color then
        button.name:SetText(friendText(info, color))
        friendPainted[button] = true
    elseif friendPainted[button] then
        button.name:SetText(friendText(info))
        friendPainted[button] = nil
    end
end

-- The who list colors only the Class column; this colors the name too.
local function paintWho(_, button, elementData)
    local info = elementData and elementData.info
    local text = button.Name
    if not text then
        return
    end
    local color = module.enabled and info and classColorOf(info.filename)
    if color then
        whoColor[text] = whoColor[text] or { text:GetTextColor() }
        text:SetTextColor(color:GetRGB())
    elseif whoColor[text] then
        local old = whoColor[text]
        whoColor[text] = nil
        text:SetTextColor(old[1], old[2], old[3], old[4])
    end
end

local function repaint(scrollBox, paint)
    scrollBox:ForEachFrame(function(frame, elementData)
        paint(module, frame, elementData)
    end)
end

local function watchList(scrollBox, paint)
    if not scrollBox or lists[scrollBox] then
        return
    end
    lists[scrollBox] = paint
    scrollBox:RegisterCallback(_G.ScrollBoxListMixin.Event.OnInitializedFrame, paint, module)
    repaint(scrollBox, paint)
end

local function watchFriends()
    local frame = _G.FriendsListFrame
    watchList(frame and frame.ScrollBox, paintFriend)
end

local function watchWho()
    local frame = _G.LFGWhoListFrame
    watchList(frame and frame.ScrollBox, paintWho)
end

local function repaintLists()
    for scrollBox, paint in pairs(lists) do
        repaint(scrollBox, paint)
    end
end

function module:OnEnable()
    if _G.ScrollBoxListMixin then
        ns.AddOns.WhenLoaded(FRIENDS_ADDON, watchFriends)
        ns.AddOns.WhenLoaded(WHO_ADDON, watchWho)
    end
    syncPlayers()
end

-- module.enabled is already false here, so every name goes back to Blizzard's.
function module:OnDisable()
    ns.AddOns.Cancel(FRIENDS_ADDON, watchFriends)
    ns.AddOns.Cancel(WHO_ADDON, watchWho)
    repaintLists()
    for scrollBox in pairs(lists) do
        scrollBox:UnregisterCallback(_G.ScrollBoxListMixin.Event.OnInitializedFrame, module)
    end
    wipe(lists)
    ns.Players.Release(module)
end

function module:OnOptionChanged()
    syncPlayers()
    repaintLists()
end
