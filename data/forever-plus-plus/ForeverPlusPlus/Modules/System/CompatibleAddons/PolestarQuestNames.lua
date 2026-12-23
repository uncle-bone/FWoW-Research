-- Use Installed Addons' Polestar Quest Names: a workaround for a bug in the Polestar addon (0.5.1,
-- GitHub issue 91). It adds "kept for <guide>" after a quest's name in the quest log and the
-- tracker (its KeptFor.lua), then a guide mark after that (QuestGuides.lua). As it hides, each
-- puts back the name only if it still reads as that file left it, and the label goes first, while
-- the mark is still after it. So the label stays, and showing Polestar adds another.
-- This takes the leftover label off once Polestar has hidden. It reads Polestar's internals, so
-- anything missing or changed there means it does nothing.
local _, ns = ...

local ipairs, pairs, pcall, rawget, type = ipairs, pairs, pcall, rawget, type

local L = ns.L

local part = ns.modules.CompatibleAddons:NewPart({
    key = "questNames", name = L.COMPATIBLEADDONS_QUESTNAMES, section = L.COMPATIBLEADDONS_QUESTNAMES,
    description = L.COMPATIBLEADDONS_QUESTNAMES_DESC, added = "2.0.0",
}, {
    questNames = true, -- on: it only finishes what Polestar meant to do
})
part.notice = { {
    text = L.SETTINGS_NEEDS_ADDON:format("Polestar"),
    shown = function()
        return not ns.ItemButtons.PolestarInstalled()
    end,
} }

local MESSAGES = { "POLESTAR_HIDDEN", "MODE_CHANGED" } -- what takes its labels off: hiding, and lite mode
local addon -- Polestar, while we listen to it
local handles = {}

-- The label is the last thing left on the name: a space, a dot, and words, in Polestar's dim color.
local function clean(text, label)
    local name = text and text:GetText()
    if not ns.IsText(name, true) then
        return
    end
    local short, count = name, 0
    repeat
        short, count = short:gsub(label, "")
    until count == 0
    if short ~= name and short ~= "" then
        text:SetText(short)
    end
end

local function cleanAll()
    if not (addon.Hidden() or addon.LiteMode and addon.LiteMode()) then
        return -- shown: the labels are meant to be there
    end
    local color = addon.Theme.Hex("textDim")
    if type(color) ~= "string" or not color:find("^%x%x%x%x%x%x%x%x$") then
        return
    end
    local label = "|c" .. color .. " [^|]+|r$"
    for _, tracker in ipairs({ QuestObjectiveTracker or false, CampaignQuestObjectiveTracker or false }) do
        if tracker and tracker.EnumerateActiveBlocks then
            tracker:EnumerateActiveBlocks(function(block)
                clean(block.HeaderText, label)
            end)
        end
    end
    local pool = QuestScrollFrame and QuestScrollFrame.titleFramePool
    if pool then
        for button in pool:EnumerateActive() do
            clean(button.Text, label)
        end
    end
end

-- Quietly: an error here would be Polestar changing under us, nothing the player can act on.
local function onHidden()
    if addon then
        pcall(cleanAll)
    end
end

-- By login Polestar's own files are listening already, and it calls listeners in order: ours last.
function part:OnEnable()
    local other = ns.ItemButtons.PolestarInstalled() and rawget(_G, "Polestar")
    if type(other) ~= "table" or type(other.On) ~= "function" or type(other.Off) ~= "function"
        or type(other.Hidden) ~= "function" or type(other.Theme) ~= "table"
        or type(other.Theme.Hex) ~= "function" then
        return
    end
    addon = other
    for _, message in ipairs(MESSAGES) do
        local ok, handle = pcall(other.On, message, onHidden)
        handles[message] = ok and handle or nil
    end
end

function part:OnDisable()
    for message, handle in pairs(handles) do
        pcall(addon.Off, handle)
        handles[message] = nil
    end
    addon = nil
end
