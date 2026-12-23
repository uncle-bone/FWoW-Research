-- Polestar's leftover quest name label. The stand-in below does what Polestar 0.5.1's KeptFor.lua
-- and QuestGuides.lua do to one name, in their order; it isn't their code.
local T = ...
local eq = T.eq
local DIM = "ff8a8a8a"
local installed, listeners, hidden, lite = true, {}, false, false

local function font(name)
    return { text = name, GetText = function(self) return self.text end,
        SetText = function(self, new) self.text = new end }
end
local tracked, logged = font("[40] Bugs"), font("|cffffd100Bugs|r")

local env
local ns, broken
ns, env, broken = T.Whole(function(e)
    e.C_AddOns.IsAddOnLoaded = function(name) return name == "Polestar" and installed end
    e.QuestObjectiveTracker = { EnumerateActiveBlocks = function(_, fn) fn({ HeaderText = tracked }) end }
    e.CampaignQuestObjectiveTracker = nil
    e.QuestScrollFrame = { titleFramePool = { EnumerateActive = function()
        return pairs({ [{ Text = logged }] = true })
    end } }
end)
assert(#broken == 0, table.concat(broken))

local polestar = {
    On = function(message, fn)
        local handle = { message = message, fn = fn, live = true }
        listeners[#listeners + 1] = handle
        return handle
    end,
    Off = function(handle) handle.live = false end,
    Hidden = function() return hidden end,
    LiteMode = function() return lite end,
    Theme = { Hex = function() return DIM end },
}
local function fire(message)
    for _, handle in ipairs(listeners) do
        if handle.live and handle.message == message then handle.fn(hidden) end
    end
end
-- One of its writers: adds `suffix`, and takes it off only while the text is as it left it.
local function writer(suffix)
    local before, after = {}, {}
    local function sync()
        for _, text in ipairs({ tracked, logged }) do
            if hidden or lite then
                if after[text] == text.text then text.text = before[text] end
                before[text], after[text] = nil, nil
            elseif text.text ~= after[text] then
                before[text], after[text] = text.text, text.text .. suffix
                text.text = after[text]
            end
        end
    end
    polestar.On("POLESTAR_HIDDEN", sync)
    polestar.On("MODE_CHANGED", sync)
    sync()
end
local LABEL, MARK = "|c" .. DIM .. " \194\183 kept for Stranglethorn & Swamp|r", " |TInterface\\mark:12|t"
writer(LABEL)
writer(MARK)
local function toggle()
    hidden = not hidden
    fire("POLESTAR_HIDDEN")
end

local part = ns.modules.CompatibleAddons.partsByKey.questNames
eq(ns.modules.CompatibleAddons.defaults.questNames, true, "on by default")
toggle()
toggle()
eq(tracked.text, "[40] Bugs" .. LABEL .. LABEL .. MARK, "the bug: a second label")

env.Polestar = polestar
part:OnEnable()
toggle()
eq(tracked.text, "[40] Bugs", "hidden: every leftover label goes from the tracker")
eq(logged.text, "|cffffd100Bugs|r", "and the quest log, and a color of the name's own stays")
for _ = 1, 3 do
    toggle()
    eq(tracked.text, "[40] Bugs" .. LABEL .. MARK, "shown: one label")
    toggle()
    eq(tracked.text, "[40] Bugs", "hidden: none")
end
toggle()
lite = true
fire("MODE_CHANGED")
eq(tracked.text, "[40] Bugs", "lite mode: none")
lite = false
fire("MODE_CHANGED")
eq(tracked.text, "[40] Bugs" .. LABEL .. MARK, "back in full: one label")

-- Polestar changed, or a name can't be read: left alone, and no error.
local hex, enumerate = polestar.Theme.Hex, env.QuestObjectiveTracker.EnumerateActiveBlocks
for _, broke in ipairs({
    function() polestar.Theme.Hex = function() end end,
    function() polestar.Theme.Hex = function() error("changed") end end,
    function() env.QuestObjectiveTracker.EnumerateActiveBlocks = nil end,
    function() env.QuestObjectiveTracker.EnumerateActiveBlocks = function(_, fn) fn({}) end end,
}) do
    broke()
    eq(pcall(toggle), true, "no error when Polestar or the tracker changed")
    eq(tracked.text, "[40] Bugs" .. LABEL, "and nothing touched")
    polestar.Theme.Hex, env.QuestObjectiveTracker.EnumerateActiveBlocks = hex, enumerate
    fire("POLESTAR_HIDDEN")
    toggle()
end

part:OnDisable()
toggle()
eq(tracked.text, "[40] Bugs" .. LABEL, "off: Polestar is left alone")
local count = #listeners
for _, field in ipairs({ "On", "Off", "Hidden", "Theme" }) do
    local kept = polestar[field]
    polestar[field] = nil
    part:OnEnable()
    part:OnDisable()
    polestar[field] = kept
end
installed = false
part:OnEnable()
part:OnDisable()
installed, env.Polestar = true, nil
part:OnEnable()
part:OnDisable()
eq(#listeners, count, "nothing listens without Polestar, or one it doesn't know")
