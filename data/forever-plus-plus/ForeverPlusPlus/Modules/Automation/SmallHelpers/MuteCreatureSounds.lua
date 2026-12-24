-- Mute Creature Sounds: silence just the picked files, wherever the game plays them.
-- File mutes can outlive the UI, so release ours on logout (including a reload) too.
local _, ns = ...

local L = ns.L
local MuteSoundFile, UnmuteSoundFile = MuteSoundFile, UnmuteSoundFile
local files = ns.GameData.New("creatureSounds", ns.Data.creatureSounds, { label = L.MUTECREATURES_TITLE })

local part = ns.modules.SmallHelpers:NewPart({
    key = "muteCreatureSounds", name = L.MUTECREATURES_TITLE, description = L.MUTECREATURES_DESC,
    section = L.MUTECREATURES_TITLE,
}, {
    muteCreatureSounds = false,
    mutedCreatures = "both", -- "mechanostrider", "succubus", or "both"
})
part:AddOptions({
    { key = "mutedCreatures", name = L.MUTECREATURES_WHICH, description = L.MUTECREATURES_WHICH_DESC,
        choices = {
            { "mechanostrider", L.MUTECREATURES_MECHANOSTRIDER },
            { "succubus", L.MUTECREATURES_SUCCUBUS },
            { "both", L.MUTECREATURES_BOTH },
        }, prepare = true },
})
part.added = "2.0.0"
part.notice = { text = L.MUTECREATURES_NOTICE }

-- Layout 53: the part was a dropdown with an Off in 2.0.0's test builds. Never in a release, but
-- its testers keep what they picked.
ns.Store.Move(53, function(root)
    ns.Store.ChoiceToCheckbox(root, "SmallHelpers", "muteCreatureSounds", "mutedCreatures")
end)

function part:IsAvailable()
    return type(MuteSoundFile) == "function" and type(UnmuteSoundFile) == "function"
end

-- Only undo a mute we applied, and leave a file alone when both choices include it.
-- No client lookup can verify a learned replacement. Accept only the IDs in the seed.
local held = {}
local function apply(choice)
    for key, file in pairs(ns.Data.creatureSounds) do
        local want = choice == key or choice == "both"
        if want and not held[key] and files:Get(key) == file then
            MuteSoundFile(file)
            held[key] = file
        elseif not want and held[key] then
            UnmuteSoundFile(held[key])
            held[key] = nil
        end
    end
end

local function release()
    apply("off")
end

function part:OnEnable()
    self:On("PLAYER_LOGOUT", release)
    apply(self.db.mutedCreatures)
end

function part:OnOptionChanged()
    apply(self.db.mutedCreatures)
end

function part:OnDisable()
    release()
end
