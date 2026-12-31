-- Unit Frames' Buff and Debuff Size: the icons under the target and focus frames, bigger or smaller
-- than Blizzard's, the ones you cast apart from everyone else's.
--
-- The icons are in an AuraContainer of the client's (Blizzard_UnitFrame/Shared's
-- TargetFrameAuraContainer.lua and .xml, Gethe's `forever` branch, build 1.60.1.71619), which is closed
-- to addons but for a list of calls it takes from them and runs itself (its Inbound mixin). Two of
-- those are the sizes: SetLargeAuraSize, for what you, your pet, or your vehicle cast, and
-- SetSmallAuraSize, for the rest. Blizzard sets both once, as the frame is made, and lays the rows out
-- by them. So nothing is read here about any buff, and no icon is touched.
local _, ns = ...

local _G, pairs, pcall, setmetatable = _G, pairs, pcall, setmetatable

local L = ns.L

local module = ns.modules.UnitFrames:NewPart({
    key = "auraSize", name = L.AURASIZE_TITLE, description = L.AURASIZE_DESC, section = L.AURASIZE_TITLE,
    frames = { target = true, focus = true },
}, {
    auraSize = false,
    ownAuras = 130, -- percent of Blizzard's
    otherAuras = 100,
})
module.added = "2.0.0"

-- Two rows of these still end over the cast bar, which Blizzard hangs under the target of target without
-- a look at the icons unless there are more rows than that.
local MOST = 150
module:AddOptions({
    ns.Frames.ScaleOption("ownAuras", { name = L.AURASIZE_OWN, description = L.AURASIZE_OWN_DESC, max = MOST }),
    ns.Frames.ScaleOption("otherAuras", { name = L.AURASIZE_OTHERS, description = L.AURASIZE_OTHERS_DESC, max = MOST }),
})

local FRAMES = { target = "TargetFrame", focus = "FocusFrame" }

local blizzards = setmetatable({}, { __mode = "k" }) -- a container -> its two sizes before ours

local function containerOf(key)
    local frame = _G[FRAMES[key]]
    local content = frame and frame.TargetFrameContent
    local contextual = content and content.TargetFrameContentContextual
    local container = contextual and contextual.Auras
    return container and container.SetLargeAuraSize and container.SetSmallAuraSize and container or nil
end

function module:IsAvailable()
    return containerOf("target") ~= nil
end

-- One container's sizes. Called through pcall: it's the client's to refuse.
local function resize(container, settings)
    local was = blizzards[container]
    if not was then
        if not settings then
            return
        end
        was = { container:GetLargeAuraSize(), container:GetSmallAuraSize() }
        if not (ns.IsNumber(was[1]) and ns.IsNumber(was[2])) then
            return
        end
        blizzards[container] = was
    end
    container:SetLargeAuraSize(was[1] * (settings and settings.ownAuras or 100) / 100)
    container:SetSmallAuraSize(was[2] * (settings and settings.otherAuras or 100) / 100)
    if not settings then
        blizzards[container] = nil
    end
end

local function apply()
    for key in pairs(FRAMES) do
        local container = containerOf(key)
        if container then
            pcall(resize, container, module:Covers(key) and module:For(key) or nil)
        end
    end
end

-- Not in a fight, when the client is strictest about what an addon asks of these frames.
local function update()
    ns.AfterCombat(apply)
end

module.OnEnable, module.OnDisable, module.OnOptionChanged = update, update, update
