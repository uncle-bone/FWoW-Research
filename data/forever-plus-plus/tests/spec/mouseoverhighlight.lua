-- Mouseover Highlight: one party or raid frame lit at a time, the one under the mouse; still lit while
-- the mouse is on what's over it; out when it leaves, when the frame hides, and when the part is off;
-- and never a nameplate's or an arena enemy's frame.
local T = ...
local eq = T.eq
local c = T.Core()
local ns = c.ns

-- Frames that keep their scripts, their hooks, and the textures made on them.
local over, foci = nil, {}
local function newRegion(kind)
    local region = { kind = kind, shown = true, alpha = 1 }
    function region:SetShown(shown) self.shown = shown end
    function region:Show() self.shown = true end
    function region:Hide() self.shown = false end
    function region:SetAlpha(alpha) self.alpha = alpha end
    function region:SetVertexColor(r, g, b) self.color = { r, g, b } end
    function region:SetAllPoints(on) self.on = on or true end
    function region:SetAtlas(atlas) self.atlas = atlas end
    function region:GetAtlas() return self.atlas end
    function region:AddMaskTexture(mask) self.mask = mask end
    function region.SetColorTexture() end
    function region.SetBlendMode() end
    return region
end
local function newFrame(parent)
    local frame = newRegion("Frame")
    frame.textures, frame.hooks = {}, {}
    function frame.CreateTexture(self, _, layer, _, level)
        local texture = newRegion("Texture")
        texture.layer, texture.level = layer, level or 0
        self.textures[#self.textures + 1] = texture
        return texture
    end
    function frame.HookScript(self, script, fn)
        local before = self.hooks[script]
        self.hooks[script] = before and function(...) before(...) fn(...) end or fn
        self.clicks = self.clicks or script == "OnEnter" -- as SetScript is known to
    end
    function frame.IsMouseClickEnabled(self) return self.clicks or false end
    function frame.SetMouseClickEnabled(self, clicks) self.clicks = clicks end
    function frame.IsProtected() return false end
    function frame.IsMouseOver(self) return over == self end
    function frame.GetParent() return parent end
    function frame.IsForbidden() return false end
    return frame
end
local function run(frame, script)
    if frame.hooks[script] then
        frame.hooks[script](frame)
    end
end

CompactRaidGroupTypeEnum = { Party = 1, Raid = 2, Arena = 3 }
local function newRaidFrame(kind)
    local frame = newFrame()
    frame.groupType, frame.healthBar = kind, newRegion("StatusBar")
    return frame
end
local function newPartyFrame()
    local frame = newFrame()
    local bar = newFrame(frame)
    frame.HealthBarContainer = { HealthBar = bar, HealthBarMask = newRegion("Mask") }
    frame.ManaBar, frame.Portrait, frame.PortraitMask = newFrame(frame), newRegion(), newRegion("Mask")
    frame.Flash = newRegion("Texture")
    frame.Flash.atlas = "flash"
    frame.PetFrame = newFrame(frame)
    frame.clicks, bar.clicks, frame.ManaBar.clicks, frame.PetFrame.clicks = true, true, true, true
    frame.PetFrame.HealthBar, frame.PetFrame.Portrait = newFrame(frame.PetFrame), newRegion()
    frame.PetFrame.Flash = newRegion("Texture")
    return frame
end
CompactPartyFrameMember1 = newRaidFrame(1)
CompactRaidGroup2Member3 = newRaidFrame(2)
CompactRaidFrame1 = newRaidFrame(2)
PartyFrame = newFrame()
local setUp
CompactUnitFrame_SetUpFrame = function() end
GetMouseFoci = function() return foci end

local editing, watcher = false, nil
ns.EditMode = { IsActive = function() return editing end }
T.load("Locales/enUS/Units", ns)
ns.Frames = {
    FirstAtlas = function(atlas) return atlas end,
    OpacityOption = function(key, extra)
        extra.key, extra.min, extra.step, extra.format = key, 10, 5, "%d%%"
        return extra
    end,
    Watcher = function(_, _, fn)
        watcher = newRegion("Frame")
        watcher.shown, watcher.look = false, fn
        return watcher
    end,
}
T.load("Lib/Colors", ns)
T.load("Modules/Units/UnitFrames/UnitFrames", ns)
T.load("Modules/Units/UnitFrames/MouseoverHighlight", ns)
local part = ns.modules.UnitFrames.partsByKey.mouseoverHighlight
function part:Hook(target, fn)
    eq(target, "CompactUnitFrame_SetUpFrame", "new raid-style frames are caught as Blizzard sets them up")
    setUp = function(frame)
        if self.enabled then
            fn(frame)
        end
    end
end
c.Login()

-- Whether a frame is lit: "bright", "border", "both", or nil.
local function look(frame)
    local bright, border = 0, false
    local function count(from)
        for _, texture in ipairs(from.textures or {}) do
            if texture.shown and texture.layer == "OVERLAY" and texture.level == 1
                or texture.shown and texture.layer == "ARTWORK" then
                border = true
            elseif texture.shown then
                bright = bright + 1
            end
        end
    end
    count(frame)
    count(frame.HealthBarContainer and frame.HealthBarContainer.HealthBar or frame.HealthBar or {})
    return bright > 0 and (border and "both" or "bright") or border and "border" or nil
end
local function enter(frame, host)
    over, foci = frame, { host or frame }
    run(host or frame, "OnEnter")
end
local function leave(frame, host)
    over, foci = nil, {}
    run(host or frame, "OnLeave")
end

local party, raid, block = CompactPartyFrameMember1, CompactRaidGroup2Member3, CompactRaidFrame1
enter(party)
eq(look(party), nil, "off to start: nothing lights up")
leave(party)
ns.SetOption("UnitFrames", "mouseoverHighlight", true)

enter(party)
eq(look(party), "both", "the raid-style party frame under the mouse")
eq(party.textures[1].alpha, 0.25, "as strong as the setting")
eq(party.textures[1].on, party.healthBar, "over the whole health bar")
leave(party)
enter(raid)
eq(look(party), nil, "out as the mouse leaves")
eq(look(raid), "both", "a raid group's frame")
run(block, "OnEnter")
eq(look(raid), nil, "never two at once")
eq(look(block), "both", "one in Blizzard's numbered frames")
leave(block)
eq(look(block), nil, "and out")

-- What isn't a party or raid frame, and one made later.
local plate, arena, late = newRaidFrame(nil), newRaidFrame(3), newRaidFrame(2)
local closed = setmetatable({ IsForbidden = function() return true end }, { __index = function()
    error("a forbidden frame is never read")
end })
for _, frame in ipairs({ plate, arena, late, closed }) do
    setUp(frame)
end
eq(next(plate.hooks), nil, "a nameplate is left alone")
eq(next(arena.hooks), nil, "an arena enemy too")
setUp(late)
enter(late)
eq(look(late), "both", "a frame made later")
eq(#late.textures, 2, "set up twice, drawn once")

-- Off the frame's own scripts, and still on the frame: the client's aura icons, closed to addons.
foci = { closed }
run(late, "OnLeave")
eq(look(late), "both", "the mouse on an aura icon")
eq(watcher.shown, true, "watched from there")
watcher.look()
eq(look(late), "both", "for as long as it stays")
foci = { newFrame() }
watcher.look()
eq(look(late), nil, "a window of someone else's over the frame")
eq(watcher.shown, false, "and the watch ends")
enter(late)
foci = {}
run(late, "OnLeave")
watcher.look()
eq(look(late), "both", "nothing named under the mouse")
over = nil
watcher.look()
eq(look(late), nil, "the mouse gone")
enter(late)
run(late, "OnHide")
eq(look(late), nil, "the member gone from under the mouse")

-- The frames with portraits, made as PartyFrame first shows.
local member = newPartyFrame()
PartyFrame.MemberFrame1 = member
run(PartyFrame, "OnShow")
enter(member)
eq(look(member), "both", "a party frame with a portrait")
eq(member.textures[2].atlas, "flash", "its border in the shape of Blizzard's glow")
eq(member.HealthBarContainer.HealthBar.textures[1].mask, member.HealthBarContainer.HealthBarMask,
    "its bar's light inside the bar's own mask")
foci = { member.ManaBar }
run(member, "OnLeave")
run(member.ManaBar, "OnEnter")
eq(look(member), "both", "over its mana bar")
eq(watcher.shown, false, "with nothing left to watch")
leave(member, member.ManaBar)
eq(look(member), nil, "off it")
enter(member.PetFrame, member.PetFrame.HealthBar)
eq(look(member.PetFrame), "both", "its pet's frame, from the bar on it")
eq(member.PetFrame.HealthBar.clicks, false, "which still lets clicks through")
eq(member.ManaBar.clicks and member.PetFrame.clicks, true, "what took them still does")
eq(look(member), nil, "alone")
leave(member.PetFrame)

-- The options, live, and each kind of frame its own.
enter(raid)
ns.SetOption("UnitFrames", "highlightStyle", "border")
eq(look(raid), "border", "Style changes the one that's lit")
ns.SetOption("UnitFrames", "highlightColor", "blue")
eq(raid.textures[2].color[3], 1, "in the color picked")
eq(raid.textures[2].color[1], 0.3, "and no other")
ns.SetOption("UnitFrames", "highlightStyle_party", "bright")
enter(party)
eq(look(party), "bright", "the party's own style")
ns.SetOption("UnitFrames", "mouseoverHighlight_party", false)
eq(look(party), nil, "off for the party, at once")
enter(party)
eq(look(party), nil, "and it stays off")
enter(raid)
eq(look(raid), "border", "not for the raid")
editing = true
enter(late)
eq(look(late), nil, "not in Edit Mode, whose frames have nobody on them")
editing = false
enter(raid)
ns.SetOption("UnitFrames", "mouseoverHighlight", false)
eq(look(raid), nil, "turned off: out at once")
enter(raid)
eq(look(raid), nil, "and nothing lights up after")
