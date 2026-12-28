-- XP and Reputation Bars' Watch Faction You Gain With: the game's reputation bar moves to the faction
-- whose reputation last went up. It sets the faction the game watches, as the Reputation window's
-- own checkbox does, so Blizzard's bars follow by themselves, with or without our text on them.
local _, ns = ...

local wipe = wipe
local C_Reputation = C_Reputation

local L = ns.L
local isNumber = ns.IsNumber

local internal = ns.modules.XPRepBars.internal
local module = ns.modules.XPRepBars:NewPart({
    key = "autoWatch", name = L.WATCHFACTION_TITLE, description = L.WATCHFACTION_DESC, added = "1.8.0",
}, {
    autoWatch = false,
})

-- An option of Reputation Bar Text's, which did nothing while that was off (layout 55).
ns.Store.MovePart(55, { from = "XPRepBars", to = "XPRepBars", part = "autoWatch", default = false,
    under = { part = "repText" } })

local known = {} -- faction ID -> its reputation at the last look

-- Walks the reputation list and gives the faction that went up the most since the last look, or
-- nil. A faction under a collapsed header isn't in the list, so it isn't seen.
local function gainedWith()
    if not (C_Reputation and C_Reputation.GetNumFactions and C_Reputation.GetFactionDataByIndex) then
        return nil
    end
    local best, bestGain
    for index = 1, (C_Reputation.GetNumFactions()) do
        local data = C_Reputation.GetFactionDataByIndex(index)
        local id, total = data and data.factionID, data and data.currentStanding
        if isNumber(id) and id ~= 0 and isNumber(total) and (not data.isHeader or data.isHeaderWithRep) then
            local old = known[id]
            known[id] = total
            if old and total > old then
                -- The session counts from before this gain, not after it.
                internal.NoteReputation(id, old)
                if not bestGain or total - old > bestGain then
                    best, bestGain = id, total - old
                end
            end
        end
    end
    return best
end

-- UPDATE_FACTION often comes several times for one gain: look once, a frame later.
local onFaction = ns.Frames.Coalesce(function()
    local id = gainedWith()
    if id and C_Reputation.SetWatchedFactionByID then
        local watched = C_Reputation.GetWatchedFactionData and C_Reputation.GetWatchedFactionData()
        if not (watched and watched.factionID == id) then
            C_Reputation.SetWatchedFactionByID(id)
        end
    end
end, nil, module)

function module:OnEnable()
    -- Start from where each faction stands now: the first look only remembers it.
    wipe(known)
    gainedWith()
    self:On("UPDATE_FACTION", onFaction)
    self:On("PLAYER_ENTERING_WORLD", onFaction)
end
