-- Unit Frames: what's added to Blizzard's own unit frames, in parts, the ones for every frame first:
-- Class Colors (health bars and names in class and reaction colors, and the strips behind the names),
-- Taller Health Bar (the name above a taller bar), Bar Text (the look and places of the numbers on
-- the bars), Smart Aggro Glow (Blizzard's red glow only when it's news), Low Health Glow, Mouseover
-- Highlight (the party or raid frame under the mouse lit, and the only part for raid-style frames),
-- Buff and Debuff Size, Level Size (the level circles), Portrait Dragons, Druid Mana Bar, and Click
-- Cast Exceptions (frames left out of Blizzard's click casting). Each part is a file in this folder, and
-- what isn't about a part's own subject goes in the part it is about, so it works with every other
-- part off.
--
-- Every part says which of `module.frames` it can change (its toggle's `frames`), and is on or off for
-- each. Its options hold for all of them until the player gives a frame its own (Core's Frames).
--
-- Up to 1.10.0 four were modules, ClassColors, DruidManaBar, PlayerPortrait, and PartyFrames. The
-- moves below give each one's on/off to its part and its settings to this module (layout 39),
-- PlayerPortrait's level sizes to Level Size (layout 56, in its file), and what was one frame's
-- checkbox or size to that frame (layout 57). The other parts are new in 2.0.0.
local _, ns = ...

local _G, ipairs, next, pairs, pcall, setmetatable, type = _G, ipairs, next, pairs, pcall, setmetatable, type
local C_CVar = C_CVar

local L = ns.L
local Store = ns.Store

local module = ns.NewModule("UnitFrames", L.UNITFRAMES_DESC, {
    enabled = true,
})
module.title = L.UNITFRAMES_TITLE
module.group = "units"
module.hasBaseFeature = true -- the game's two settings below, with every part off
-- No `added`: its parts are older than it.

module.frames = {
    { "player", L.UNITFRAMES_PLAYER }, { "target", L.UNITFRAMES_TARGET }, { "focus", L.UNITFRAMES_FOCUS },
    { "tot", L.UNITFRAMES_TOT }, { "party", L.UNITFRAMES_PARTY }, { "raid", L.UNITFRAMES_RAID },
    { "pet", L.UNITFRAMES_PET },
}
module.notice = { { text = L.UNITFRAMES_RAID_STYLE, description = L.UNITFRAMES_RAID_STYLE_DESC } }

-- Two settings of the game's own that it has no checkbox for. The threat percentage is Blizzard's, over
-- the target's and focus's name (Mainline/UnitFrame.lua's UnitFrame_UpdateThreatIndicator), and the
-- debuffs are other players' on an enemy, which its frame leaves out otherwise
-- (Shared/TargetFrameAuraContainer.lua's ShouldShowAuraAsDebuff; Gethe's `forever` branch, build
-- 1.60.1.71619).
local function gameSetting(key, cvar, name, description)
    return { key = key, name = name, description = description, cvar = cvar, added = "2.0.0",
        needs = L.SETTINGS_NEEDS_CLIENT, available = function()
            return C_CVar.GetCVar(cvar) ~= nil
        end }
end
module.options = {
    gameSetting("threatPercent", "threatShowNumeric", L.UNITFRAMES_THREAT, L.UNITFRAMES_THREAT_DESC),
    gameSetting("everyDebuff", "noBuffDebuffFilterOnTarget", L.UNITFRAMES_DEBUFFS, L.UNITFRAMES_DEBUFFS_DESC),
}

-- The threat percentage is written again all through a fight. The debuffs are only gone through as one
-- comes or goes, so the game is asked to: their container is the client's, and this is one of the
-- calls it takes from addons.
function module:OnOptionChanged(key)
    if key ~= "everyDebuff" then
        return
    end
    for _, name in ipairs({ "TargetFrame", "FocusFrame" }) do
        local content = _G[name] and _G[name].TargetFrameContent
        local contextual = content and content.TargetFrameContentContextual
        local auras = contextual and contextual.Auras
        if auras and auras.UpdateAllAuras then
            pcall(auras.UpdateAllAuras, auras)
        end
    end
end

-- Two parts draw their own art in place of Blizzard's on a player frame's container, Druid Mana Bar
-- (art with a third bar) and Taller Health Bar (art without the divider), and both can be on. By
-- container: which of them does, and Druid Mana Bar's art, which is hidden while Taller Health Bar draws.
-- Taller Health Bar does the same on the target and focus frames' containers.
-- `druidBar` is Druid Mana Bar's bar by the same container, whose text Bar Text styles with the other
-- bars'.
local internal = { art = setmetatable({}, { __mode = "k" }), druidBar = setmetatable({}, { __mode = "k" }) }
module.internal = internal

-- Says whether `part` ("druid" or "tall") draws the art of `container` now, and hides what's under
-- it by alpha, which Blizzard never sets on these. Safe in combat: textures aren't protected.
-- `texture` is Druid Mana Bar's own art, for Taller Health Bar to hide.
function internal.SetArt(container, part, drawn, texture)
    local art = internal.art[container]
    if not art then
        art = {}
        internal.art[container] = art
    end
    art[part] = drawn
    art.druidTexture = texture or art.druidTexture
    container.FrameTexture:SetAlpha((art.druid or art.tall) and 0 or 1)
    if container.AlternatePowerFrameTexture then
        container.AlternatePowerFrameTexture:SetAlpha(art.tall and 0 or 1)
    end
    if art.druidTexture then
        art.druidTexture:SetAlpha(art.tall and 0 or 1)
    end
    if part == "druid" and art.tall then
        internal.DrawTallArt(container) -- from the art with the third bar, or without
    end
    if internal.OnArt then
        internal.OnArt(container) -- Low Health Glow's shape follows it
    end
end

-- Layout 39: the four modules become this one's parts. Class Colors and Druid Mana Bar were on by
-- default; Portrait Dragons and Party Frame Text off, as their parts are. Class Colors' five frame
-- checkboxes take a `color` prefix, since Click Cast Exceptions names the same frames.
Store.Move(39, function(root, db)
    Store.MergeParts(root, "UnitFrames", {
        { old = "ClassColors", part = "classColors", keys = { "healthBars", "npcBars", "brightFill",
            "liftColors", "nameColor", "nameBackgrounds", "socialNames", "offlineFriends",
            colorPlayer = "player", colorTarget = "target", colorFocus = "focus", colorParty = "party",
            colorTargetOfTarget = "targetOfTarget" } },
        { old = "DruidManaBar", part = "druidManaBar", keys = { "everyForm", "formColor", "text" } },
        { old = "PlayerPortrait", part = "portraitDragons", default = false,
            keys = { "chain", "levelSize", "targetChain", "targetLevelSize", "targetLevelPlayers" } },
        { old = "PartyFrames", part = "partyFrameText", default = false, keys = { "textSize" } },
    }, db)
end)

-- Layout 57: a part has a checkbox for each frame, and any option can be a frame's own, in place of
-- options named for one frame. Every frame goes on looking as it did: one a part left alone is
-- unchecked, also where a part starts on it now or couldn't change it before.
local NAME = "UnitFrames"
Store.Move(57, function(root)
    local settings = root.settings[NAME]
    if type(settings) ~= "table" then
        settings = {} -- nothing saved, but a preset may have a part on
    end

    -- What an old option read, and forgets it: what the player set, else `default` while its part was on.
    local function was(on, key, default)
        local value = settings[key]
        settings[key] = nil
        if value == nil and on then
            return default
        end
        return value
    end
    local function put(key, value)
        if value ~= nil then
            Store.Put(root, NAME, key, value)
        end
    end
    -- Checks a part's frames that `each` has true, and unchecks the rest; while the part is off, only
    -- those the player chose something for. A part that's on with none left goes off.
    local function frames(part, on, each)
        local left = false
        for frame in pairs(module.partsByKey[part].frames) do
            local value = each[frame]
            if value == nil and on then
                value = false
            end
            put(ns.FrameKey(part, frame), value)
            left = left or value
        end
        if on and not left then
            put(part, false)
        end
    end

    local on = Store.Was(root, NAME, "classColors", true)
    frames("classColors", on, {
        player = was(on, "colorPlayer", true), target = was(on, "colorTarget", true),
        focus = was(on, "colorFocus", true), tot = was(on, "colorTargetOfTarget", true),
        party = was(on, "colorParty", true),
    })

    on = Store.Was(root, NAME, "tallHealthBar", false)
    frames("tallHealthBar", on, {
        player = was(on, "tallPlayer", true), target = was(on, "tallTarget", false),
        focus = was(on, "tallFocus", false),
    })

    on = Store.Was(root, NAME, "clickCastExceptions", false)
    frames("clickCastExceptions", on, {
        player = was(on, "clickPlayer", true), target = was(on, "clickTarget", true),
        focus = was(on, "clickFocus", false), tot = was(on, "clickTot", false),
        party = was(on, "clickParty", false), pet = was(on, "clickPet", false),
    })

    -- The dragons: None was a choice, for each frame.
    on = Store.Was(root, NAME, "portraitDragons", false)
    local own, theirs = settings.chain or on and "elite" or nil, was(on, "targetChain", "off")
    if own == "off" then
        settings.chain = nil
        put("chain", theirs ~= "off" and theirs or nil)
    elseif theirs ~= "off" then
        put(ns.FrameKey("chain", "target"), theirs)
    end
    frames("portraitDragons", on, {
        player = own and own ~= "off", target = theirs and theirs ~= "off",
    })

    -- The level circles: 100 was a frame left at Blizzard's size.
    on = Store.Was(root, NAME, "levelCircle", false)
    own, theirs = settings.levelSize or on and 80 or nil, was(on, "targetLevelSize", 100)
    if own == 100 then
        settings.levelSize = nil
        put("levelSize", theirs ~= 100 and theirs or nil)
    elseif theirs ~= 100 then
        put(ns.FrameKey("levelSize", "target"), theirs)
    end
    put(ns.FrameKey("levelPlayers", "target"), was(on, "targetLevelPlayers", false))
    frames("levelCircle", on, {
        player = own and own ~= 100, target = theirs and theirs ~= 100,
    })

    -- Party Frame Text was the size alone, and is Bar Text on the party frames, with nothing else of it.
    local party, bars = was(false, "partyFrameText") or false, Store.Was(root, NAME, "barText", false)
    local size = was(false, "textSize")
    party = party and size ~= nil and size ~= 100
    put(ns.FrameKey("textSize", "party"), size)
    if party then
        for key, value in pairs({ healthTextColor = "default", powerTextColor = "default", textPadding = 0,
            barTextOutline = ns.Fonts.KEEP, barTextSmooth = "off" }) do
            put(ns.FrameKey(key, "party"), value)
        end
    end
    if party or bars then
        put("barText", true)
        frames("barText", true, { player = bars, target = bars, focus = bars, party = party })
    end
    Store.Rekey(root, NAME .. ":partyFrameText", NAME .. ":barText")
    if root.settings[NAME] and next(root.settings[NAME]) == nil then
        root.settings[NAME] = nil
    end
end)

Store.ModuleMoved("ClassColors", { module = "UnitFrames", part = "classColors",
    title = "CLASSCOLORS_TITLE", description = "CLASSCOLORS_DESC",
    options = { healthBars = "healthBars", npcBars = "npcBars", brightFill = "brightFill",
        liftColors = "liftColors", nameColor = "nameColor", nameBackgrounds = "nameBackgrounds",
        player = "classColors_player", target = "classColors_target", focus = "classColors_focus",
        party = "classColors_party", targetOfTarget = "classColors_tot" } })
Store.ModuleMoved("DruidManaBar", { module = "UnitFrames", part = "druidManaBar",
    title = "DRUIDMANABAR_TITLE", description = "DRUIDMANABAR_DESC",
    options = { everyForm = "everyForm", formColor = "formColor", text = "text" } })
Store.ModuleMoved("PlayerPortrait", { module = "UnitFrames", part = "portraitDragons",
    title = "PORTRAITDRAGONS_TITLE", description = "PLAYERPORTRAIT_DESC",
    options = { chain = "chain", levelSize = "levelSize", targetChain = "chain_target",
        targetLevelSize = "levelSize_target", targetLevelPlayers = "levelPlayers_target" } })
Store.ModuleMoved("PartyFrames", { module = "UnitFrames", part = "barText", frame = "party",
    title = "BARTEXT_TITLE", description = "BARTEXT_DESC", options = { textSize = "textSize_party" } })
