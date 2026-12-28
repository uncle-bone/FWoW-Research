-- XP and Reputation Bars' Solid Bars: the divider lines off Blizzard's experience bar, reputation bar,
-- or both (Lib/StatusBars.lua), with or without our text on them.
local _, ns = ...

local next, pairs, type = next, pairs, type

local L = ns.L
local Store, StatusBars = ns.Store, ns.StatusBars

local module = ns.modules.XPRepBars:NewPart({
    key = "solidBars", name = L.SOLIDBARS_TITLE, description = L.SOLIDBARS_DESC,
    section = L.SOLIDBARS_TITLE, added = "1.8.0",
}, {
    solidBars = false,
    xpSolid = true,
    repSolid = true,
})
module.presets = { developer = { options = { solidBars = true } } }

module:AddOptions({
    { key = "xpSolid", name = L.SOLIDBARS_XP, description = L.SOLIDBARS_XP_DESC },
    { key = "repSolid", name = L.SOLIDBARS_REP, description = L.SOLIDBARS_REP_DESC },
})
StatusBars.Solid(module, "Experience", "xpSolid")
StatusBars.Solid(module, "Reputation", "repSolid")

-- Layout 55: each bar's Solid Bar was an option of its text's part, off by default (on in
-- Developer's Defaults), and did nothing while that part was off. The part is on where a bar was
-- solid, for that bar alone; where none was, both bars are ticked for when the player turns it on.
Store.Move(55, function(root)
    local name, solid, any = "XPRepBars", {}, false
    for part, key in pairs({ xpText = "xpSolid", repText = "repSolid" }) do
        solid[key] = Store.Was(root, name, part, true) and Store.Was(root, name, key, false, { developer = true })
            and true or false
        any = any or solid[key]
    end
    Store.Put(root, name, "solidBars", any)
    local settings = type(root.settings) == "table" and root.settings
    for key, on in pairs(solid) do
        if any then
            Store.Put(root, name, key, on)
        elseif settings and type(settings[name]) == "table" then
            settings[name][key] = nil
            if next(settings[name]) == nil then
                settings[name] = nil
            end
        end
    end
end)

-- The sample bars on the module's page.
module.preview = {
    stage = "statusbar",
    paint = function(stage, on)
        StatusBars.SampleSolid(stage.experience, on and module.db.xpSolid)
        StatusBars.SampleSolid(stage.reputation, on and module.db.repSolid)
    end,
}

local ADDON = "Blizzard_StatusTrackingBar"

function module:OnEnable()
    ns.AddOns.WhenLoaded(ADDON, StatusBars.Refresh)
end

function module:OnDisable()
    ns.AddOns.Cancel(ADDON, StatusBars.Refresh)
    StatusBars.Refresh()
end

function module:OnOptionChanged()
    StatusBars.Refresh()
end
