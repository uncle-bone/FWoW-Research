-- Unit Frames: what's added to Blizzard's own unit frames, in parts: Class Colors (health bars and
-- names in class and reaction colors), Druid Mana Bar, Portrait Dragons (a dragon around your
-- portrait and a smaller level circle), Party Frame Text (the size of the text on the party
-- frames' bars), Click Cast Exceptions (frames left out of Blizzard's click casting), and Taller
-- Health Bar (your name above a taller bar). Each part is a file in this folder.
--
-- Up to 1.10.0 the first four were modules, ClassColors, DruidManaBar, PlayerPortrait, and
-- PartyFrames. The move below (layout 39) gives each old module's on/off to its part and its
-- settings to this module. Click Cast Exceptions is new in 2.0.0 and was never a module in a
-- release, so nothing of it moves.
local _, ns = ...

local L = ns.L
local Store = ns.Store

local module = ns.NewModule("UnitFrames", L.UNITFRAMES_DESC, {
    enabled = true,
})
module.title = L.UNITFRAMES_TITLE
module.group = "units"
-- No `added`: its parts are older than it.

-- Two parts draw their own art in place of Blizzard's on a player frame's container, Druid Mana Bar
-- (art with a third bar) and Taller Health Bar (art without the divider), and both can be on. By
-- container: which of them does, and Druid Mana Bar's art, which is hidden while Taller Health Bar draws.
-- Taller Health Bar does the same on the target and focus frames' containers.
local internal = { art = setmetatable({}, { __mode = "k" }) }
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
Store.ModuleMoved("ClassColors", { module = "UnitFrames", part = "classColors",
    title = "CLASSCOLORS_TITLE", description = "CLASSCOLORS_DESC",
    options = { healthBars = "healthBars", npcBars = "npcBars", brightFill = "brightFill",
        liftColors = "liftColors", nameColor = "nameColor", nameBackgrounds = "nameBackgrounds",
        player = "colorPlayer",
        target = "colorTarget", focus = "colorFocus", party = "colorParty",
        targetOfTarget = "colorTargetOfTarget" } })
Store.ModuleMoved("DruidManaBar", { module = "UnitFrames", part = "druidManaBar",
    title = "DRUIDMANABAR_TITLE", description = "DRUIDMANABAR_DESC",
    options = { everyForm = "everyForm", formColor = "formColor", text = "text" } })
Store.ModuleMoved("PlayerPortrait", { module = "UnitFrames", part = "portraitDragons",
    title = "PORTRAITDRAGONS_TITLE", description = "PLAYERPORTRAIT_DESC",
    options = { chain = "chain", levelSize = "levelSize", targetChain = "targetChain",
        targetLevelSize = "targetLevelSize", targetLevelPlayers = "targetLevelPlayers" } })
Store.ModuleMoved("PartyFrames", { module = "UnitFrames", part = "partyFrameText",
    title = "PARTYFRAMETEXT_TITLE", description = "PARTYFRAMES_DESC", options = { textSize = "textSize" } })
