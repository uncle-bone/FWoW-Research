-- Small Helpers' Talent Gear Sets: puts on one of the character's equipment sets (Blizzard's
-- Equipment Manager) when they switch between their primary and secondary talents. A set is
-- picked for each by ID so a rename keeps working. Each character has its own sets.
--
-- Asked for by xh43k (2026-12-04). **Unverified** in game: which event tells of the switch on
-- Forever, and that C_EquipmentSet.UseEquipmentSet works from an addon here. So it listens to
-- every talent event the client has and only acts when the set in use (ns.Talents.Group) is
-- another than last time, looking once more a second later in case the game still answers with
-- the old one while the event fires. Gear can't be changed in combat, so the set waits for the
-- fight to end.
local _, ns = ...

local ipairs, format, tonumber = ipairs, string.format, tonumber

local L = ns.L
local Equipment, Talents = ns.Equipment, ns.Talents

local NONE = "none"
local PREFIX = "set:"

local module = ns.modules.SmallHelpers:NewPart({
    key = "talentGear", name = L.TALENTGEAR_TITLE, description = L.TALENTGEAR_DESC,
    section = L.TALENTGEAR_TITLE,
}, {
    talentGear = false,
    talentGearPrimary = NONE, -- shown from talentGearSets[1]
    talentGearSecondary = NONE, -- shown from talentGearSets[2]
    talentGearChat = "global",
    talentGearSets = {}, -- [1] and [2]: equipment set IDs for the primary and secondary talents
})
module.added = "2.0.0"
module.perCharacter = { talentGearSets = true }
module.chatKey = "talentGearChat"

function module:IsAvailable()
    return Equipment.HasSets()
end

module.notice = { text = L.TALENTGEAR_NOTICE }

-- The picks, or nil before the saved settings are read.
local function picks()
    local db = module.db
    return db and db.talentGearSets
end

-- Settings keeps the choices table. Update it in place, showing None for a deleted set.
local choices = { { NONE, L.TALENTGEAR_NONE } }
local function fill()
    for i = #choices, 2, -1 do
        choices[i] = nil
    end
    local names = {}
    for _, set in ipairs(Equipment.Sets()) do
        names[set.id] = set.name
        choices[#choices + 1] = { PREFIX .. set.id, set.name }
    end
    return names
end

local function setOption(key, group, name)
    return {
        key = key,
        name = name,
        description = L.TALENTGEAR_SET_DESC,
        choices = choices,
        linked = {
            get = function()
                local names = fill()
                local picked = picks()
                local set = picked and picked[group]
                return names[set] and PREFIX .. set or NONE
            end,
            set = function(value)
                local picked = picks()
                if picked then
                    picked[group] = ns.IsText(value) and tonumber(value:match("^set:(%d+)$")) or nil
                end
            end,
        },
    }
end

module:AddOptions({
    setOption("talentGearPrimary", 1, L.TALENTGEAR_PRIMARY),
    setOption("talentGearSecondary", 2, L.TALENTGEAR_SECONDARY),
    ns.ChatOption({ key = "talentGearChat", description = L.TALENTGEAR_CHAT_DESC }),
})

-- The Settings page's example: the set picked for the talents in use, or for the others.
function module:example()
    local picked = picks()
    local names = fill()
    local name = picked and (names[picked[Talents.Group()]] or names[picked[1]] or names[picked[2]])
    return name and format(L.TALENTGEAR_EQUIPPED, name) or nil
end

local last -- the talent set in use as last seen
local pending -- only the latest switch can still change gear after combat

local function look()
    local group = Talents.Group(true)
    if not group or group == last then
        return
    end
    local previous = last
    last = group
    if not previous then
        return -- first readable answer after login
    end
    -- A later switch cancels the old request even if the new group has no set.
    pending = nil
    local picked = picks()
    local id = picked and picked[group]
    if not id then
        return
    end
    local request = {}
    pending = request
    ns.AfterCombat(function()
        if pending ~= request then
            return
        end
        pending = nil
        local current = picks()
        if not module.enabled or not current or current[group] ~= id or Talents.Group(true) ~= group then
            return
        end
        local name = Equipment.UseSet(id)
        if name then
            module:Print(format(L.TALENTGEAR_EQUIPPED, name))
        end
    end)
end

local lookLater = ns.Frames.Coalesce(look, 1, module)
local function onTalentsChanged()
    look()
    lookLater()
end

-- A set made, renamed, or deleted: the dropdowns list them again.
local function onSetsChanged()
    fill()
    ns.RefreshSetting("SmallHelpers")
end

-- Whatever is worn at login, after a loading screen, or when the part turns on stays: only a
-- switch changes gear. The game may not say which talents are in use until the world is entered.
local function remember()
    last, pending = Talents.Group(true), nil
end

function module:OnEnable()
    remember()
    self:On("PLAYER_ENTERING_WORLD", remember)
    for _, event in ipairs({ "TRAIT_CONFIG_UPDATED", "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_TALENT_UPDATE",
        "ACTIVE_PLAYER_SPECIALIZATION_CHANGED", "ACTIVE_COMBAT_CONFIG_CHANGED" }) do
        if ns.HasEvent(event) then
            self:On(event, onTalentsChanged)
        end
    end
    if ns.HasEvent("EQUIPMENT_SETS_CHANGED") then
        self:On("EQUIPMENT_SETS_CHANGED", onSetsChanged)
    end
end
