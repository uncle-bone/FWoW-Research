-- Target Markers: puts the raid icons on targets, in parts: Marker Ring (hold a key for a ring of
-- them at the mouse, the whole module up to 1.10.0) and Focus and Mark (a macro or a key that marks
-- your target and makes it your focus). Each part is a file in this folder, with keys of its own in
-- Blizzard's Key Bindings (Bindings.xml).
local _, ns = ...

local L = ns.L

local module = ns.NewModule("TargetMarkers", L.TARGETMARKERS_DESC, {
    enabled = false,
})
module.title = L.TARGETMARKERS_TITLE
module.presets = { developer = { enabled = true } }
module.group = "units"
module.added = "1.3.0"
module.internal = {} -- `focusMarker`: Focus and Mark's marker, for the Minimap Button's menu

-- Blizzard's Key Bindings read this name when it lists Bindings.xml's keys.
BINDING_HEADER_FOREVERPLUSPLUS = ns.title

function module:OnEnable()
    ns.Providers.Set("focusMarker", self.internal.focusMarker)
end

function module:OnDisable()
    ns.Providers.Set("focusMarker", nil)
end
