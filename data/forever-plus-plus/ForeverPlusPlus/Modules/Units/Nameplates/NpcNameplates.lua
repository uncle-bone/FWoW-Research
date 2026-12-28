-- Nameplates' NPC Nameplates (a module of its own, NpcNameplates, up to 1.10.0): friendly NPCs always show their name, with their title (<Innkeeper>) and level
-- beside it, and the health bar only shows while they're hurt or in combat. Players' pets,
-- totems, and companions can keep Blizzard's plate instead, each kind with its own option.
-- The plates themselves are ns.FriendlyPlates; this module picks the colors and the title line.
-- It also declares two quick toggles for the game's own settings, each with a key: Friendly NPC
-- Nameplates and NPC Names (at the end of the file).
local _, ns = ...

local ipairs, format, C_CVar, InCombatLockdown = ipairs, string.format, C_CVar, InCombatLockdown

local L = ns.L
local Units = ns.Units

-- Its settings' prefix in Nameplates' (`npcHealthBar`, `npcTitles`, and `npcSaved` for the CVars),
-- read here and in ns.FriendlyPlates by their plain names (ns.Prefixed).
local PREFIX = "npc"

local module = ns.modules.Nameplates:NewPart({
    key = "npcs", name = L.NPCNAMEPLATES_TITLE, description = L.NPCNAMEPLATES_DESC,
    section = L.NPCNAMEPLATES_TITLE,
}, ns.FriendlyPlates.Defaults({
    nameColor = "reaction", -- "reaction" (as its tooltip), "green" (as in the world), or "white"
    titles = "always", -- "always", "hidden" (only without the bar), or "off"
    titleColor = "name", -- "name" (the name's color), "gray", or "green"
    -- Players' summons left to Blizzard's plate, by kind (see Units.SummonKind)
    skipPets = false, -- pets, minions, and guardians
    skipTotems = false,
    skipCompanions = false,
}, PREFIX))
local settings = ns.Prefixed.View(module, PREFIX)
module.quickToggle = "nameplates"

-- Health Bar When Hurt (a checkbox) became Health Bar, with Never: off meant only in combat. By
-- the module's old name: this runs at layout 5, before Nameplates takes its settings (44).
ns.Migrate(5, function(db)
    ns.FriendlyPlates.MigrateHealthBar(db.settings and db.settings.NpcNameplates)
end)

-- Name Color's choices (ns.Colors.Option): the green of friendly NPC names in the world, white,
-- and the reaction's, a rule.
local NAME_COLORS = {
    { "green", L.PLATES_COLOR_GREEN, 0.1, 1, 0.1 },
    { "white", L.PLATES_COLOR_WHITE, 1, 1, 1 },
    { "reaction", L.PLATES_COLOR_REACTION, rule = ns.Colors.RULE_REACTION },
}

-- Laid out like Player Nameplates: general, the name, then the title line, then summons.
module:AddOptions(ns.Prefixed.Options(PREFIX, ns.Options({
    ns.FriendlyPlates.Options(L.NPCNAMEPLATES_HEALTH_BAR_DESC),
    ns.Colors.Option("nameColor", NAME_COLORS, {
        name = L.PLATES_NAME_COLOR, description = L.NPCNAMEPLATES_NAME_COLOR_DESC,
        section = L.PLATES_SECTION_NAME, changed = "1.10.0",
    }),
    ns.PlateLabel.NameSizeOption({ section = L.PLATES_SECTION_NAME }),
    ns.PlateLabel.OutlineOption({ section = L.PLATES_SECTION_NAME }),
    ns.PlateLabel.SubtitleOptions("titles", {
        section = L.NPCNAMEPLATES_SECTION_TITLE,
        show = { name = L.NPCNAMEPLATES_TITLES, description = L.NPCNAMEPLATES_TITLES_DESC },
        color = { key = "titleColor", name = L.NPCNAMEPLATES_TITLE_COLOR, description = L.NPCNAMEPLATES_TITLE_COLOR_DESC,
            first = { "name", L.NPCNAMEPLATES_TITLE_COLOR_NAME, rule = ns.Colors.RULE_REACTION } },
    }),
    {
        key = "skipPets", name = L.NPCNAMEPLATES_SKIP_PETS, description = L.NPCNAMEPLATES_SKIP_PETS_DESC,
        section = L.NPCNAMEPLATES_SECTION_SUMMONS, added = "0.9.0",
    },
    {
        key = "skipTotems", name = L.NPCNAMEPLATES_SKIP_TOTEMS,
        description = L.NPCNAMEPLATES_SKIP_TOTEMS_DESC, section = L.NPCNAMEPLATES_SECTION_SUMMONS,
        added = "0.9.0",
    },
    {
        key = "skipCompanions", name = L.NPCNAMEPLATES_SKIP_COMPANIONS,
        description = L.NPCNAMEPLATES_SKIP_COMPANIONS_DESC, section = L.NPCNAMEPLATES_SECTION_SUMMONS,
        added = "0.9.0",
    },
    {
        key = "centerLine", name = L.PLATES_CENTER_LINE_NPC, description = L.PLATES_CENTER_LINE_DESC,
        debug = true, debugSection = L.DEBUG_SECTION_LAYOUT,
    },
})))

local UnitSelectionColor = UnitSelectionColor

-- r, g, b for the name. Reaction is the color the game's tooltip gives the NPC's name (orange for
-- an unfriendly Timbermaw furbolg, not the green every friendly plate gets). While that reaction
-- is secret, the game's own selection color, which the default nameplates' names use, goes to the
-- font string as it is: the same hues, and a widget setter takes a secret.
local function nameColor(unit)
    local choice = settings.nameColor
    if choice == "reaction" and unit then
        local color = ns.Colors.Reaction(unit)
        if color then
            return color.r, color.g, color.b
        elseif UnitSelectionColor then
            local r, g, b = UnitSelectionColor(unit)
            return r, g, b
        end
    end
    local r, g, b = ns.Colors.Read(NAME_COLORS, choice)
    if r then
        return r, g, b
    end
    return 0.1, 1, 0.1 -- the green, for reaction without a unit
end

local style = { icons = false }

style.NameColor = nameColor

function style.Subtitle(unit)
    local mode = settings.titles
    if mode == "off" then
        return nil, mode
    end
    return Units.Title(unit), mode
end

function style.SubtitleColor(unit)
    local r, g, b = ns.Colors.Read(ns.PlateLabel.SUBTITLE_COLORS, settings.titleColor)
    if r then
        return { r, g, b }
    end
    return { nameColor(unit) } -- "name"
end

-- Blizzard's friendly NPC nameplates, the player's to show or hide: while they're off there are no
-- plates to draw on, which the notice says.
local SHOW_NPCS = { "nameplateShowFriendlyNpcs", "nameplateShowFriendlyNPCs" }
-- Players' pets, minions, and guardians have a plate only with Blizzard's Minions setting under
-- Friendly Player Nameplates on, which is off by default (Blizzard_SettingsDefinitions_Frame's
-- Nameplates.lua). Without it they keep the game's blue name in the world, whatever Skip Pets
-- says. The player's choice, so a notice with a button and not a CVar we set.
local SHOW_MINIONS = "nameplateShowFriendlyPlayerMinions"
module.notice = {
    ns.CVars.OffNotice(module, SHOW_NPCS, L.PLATES_BLIZZARD_OFF, L.NPCNAMEPLATES_BLIZZARD_OFF_DESC),
    ns.CVars.OffNotice(module, SHOW_MINIONS, L.NPCNAMEPLATES_MINIONS_OFF, L.NPCNAMEPLATES_MINIONS_OFF_DESC),
}

local plates = ns.FriendlyPlates.New(module, {
    players = false,
    prefix = PREFIX,
    -- Whether friendly NPCs' plates show at all is the player's (the game's checkbox, and the key
    -- below): never set here, and the notice above offers to turn it on.
    shows = SHOW_NPCS,
    cvars = {},
    style = style,
    -- A player's pet or summon has the player's name in its title ("Thrall's Minion"), which
    -- reads as clutter on a name-only plate.
    Skip = function(unit)
        local db = settings
        if not (db.skipPets or db.skipTotems or db.skipCompanions) then
            return false
        end
        local kind = Units.SummonKind(unit)
        return kind == "pet" and db.skipPets or kind == "totem" and db.skipTotems
            or kind == "companion" and db.skipCompanions or false
    end,
})

-- The sample friendly NPC's plate, labelled as a real one is (ns.FriendlyPlates).
module.preview = plates:PreviewSpec()

-- A reputation that crosses into another standing changes the reaction of every NPC of that
-- faction on screen. A single unit's reaction changing (UNIT_FACTION) lays its plate out again in
-- ns.FriendlyPlates.
module:OnWhile(function() return settings.nameColor == "reaction" end, {
    UPDATE_FACTION = function() plates:Refresh() end,
})

-- Friendly NPC Nameplates -------------------------------------------------------------------------
-- A quick toggle (ns.GameToggles) for the game's own Friendly NPC Nameplates checkbox (Options >
-- Gameplay > Nameplates, `nameplateShowFriendlyNpcs`, Blizzard_SettingsDefinitions_Frame's
-- Nameplates.lua), with a key in Key Bindings: the game's own keys switch enemy plates
-- (NAMEPLATES) and friendly players' (FRIENDNAMEPLATES), but none switches friendly NPCs'
-- (Bindings_Camelot.xml). It works whether or not this module is on, as the setting is the game's.
-- It reads the CVar as it is now: the key shows and hides the plates the player sees. A press is
-- the player's own choice (ns.CVars.Choose), so a value an older release kept is never put back
-- over it.

---The name of the friendly NPC plates CVar this client has, or nil.
---@return string|nil
local function showNpcsName()
    for _, name in ipairs(SHOW_NPCS) do
        if C_CVar.GetCVar(name) ~= nil then
            return name
        end
    end
end

local showNpcs = ns.GameToggles.New({
    key = "friendlyNpcPlates",
    text = L.NPCNAMEPLATES_SHOW,
    IsOn = function()
        return ns.CVars.IsOn(SHOW_NPCS)
    end,
    Switch = function()
        local name = showNpcsName()
        if name then
            local on = not ns.CVars.IsOn(SHOW_NPCS)
            ns.CVars.Choose(name, on and "1" or "0")
            -- Said on screen, as the game says it after its own nameplate keys.
            ns.Frames.InfoMessage(on and L.NPCNAMEPLATES_SHOW_MESSAGE_ON or L.NPCNAMEPLATES_SHOW_MESSAGE_OFF)
        end
    end,
    Available = function()
        return showNpcsName() ~= nil
    end,
    button = "ForeverPlusPlusNPCPlatesButton", -- its key, in Bindings.xml
    binding = L.NPCNAMEPLATES_SHOW_BINDING,
})
-- Works with the part off (ns.GameToggles).
module.keys = { { binding = showNpcs.action, name = showNpcs.binding, named = true, always = true } }

-- A toggle's tooltip title, with the key the player bound to it after it, as Blizzard's micro
-- buttons show theirs.
local function setTitle(tooltip, toggle, title)
    local key = toggle:Key()
    if key then
        title = format(L.NPCNAMEPLATES_SHOW_TITLE_KEY, title,
            NORMAL_FONT_COLOR_CODE .. key .. FONT_COLOR_CODE_CLOSE)
    end
    GameTooltip_SetTitle(tooltip, title)
end

-- A click in combat waits for it to end (ns.GameToggles); this line says so.
local function addCombatLine(tooltip, toggle)
    if InCombatLockdown() or toggle:Waiting() then
        tooltip:AddLine(L.NPCNAMEPLATES_SHOW_COMBAT, GRAY_FONT_COLOR:GetRGB())
    end
end

function showNpcs.Tooltip(tooltip)
    setTitle(tooltip, showNpcs, L.NPCNAMEPLATES_SHOW)
    local on = showNpcs.IsOn()
    tooltip:AddLine(on and L.NPCNAMEPLATES_SHOW_ON or L.NPCNAMEPLATES_SHOW_OFF, HIGHLIGHT_FONT_COLOR:GetRGB())
    tooltip:AddLine(on and L.NPCNAMEPLATES_SHOW_TO_OFF or L.NPCNAMEPLATES_SHOW_TO_ON, GREEN_FONT_COLOR:GetRGB())
    addCombatLine(tooltip, showNpcs)
end

-- NPC Names ---------------------------------------------------------------------------------------
-- Switches the game's own NPC Names setting (Options > Gameplay > Nameplates > Names) between Quest
-- NPCs and All NPCs, so a quest NPC's name stands out from afar: a key here, and a button on Quest
-- Tracker's header. It sets exactly what Blizzard's dropdown sets for those two choices
-- (Blizzard_SettingsDefinitions_Frame/Nameplates.lua, "NPC Names", SetValue 1 and 4), so the
-- Options page always shows one of its own choices. It reads the CVars for the current choice the
-- way that dropdown's GetValue does. From a choice other than those two (Hostile and Quest NPCs,
-- the one with Interactive NPCs, None), a click goes to Quest NPCs, the one this is for. On while
-- only quest NPCs' names show.

-- Whether a CVar is on, as GetCVarBool reads it: anything but "0" or nothing. The player's own
-- value, not one a module holds it at for now (ns.CVars.Own).
local function cvarOn(name)
    local value = ns.CVars.Own(name)
    return value ~= nil and value ~= "0"
end

-- The CVars the game's dropdown sets, and what it sets each to for the two choices this switches
-- between (build 1.60.1.71139). "UnitNameHostleNPC" is the game's own spelling.
local NAME_CVARS = {
    "UnitNameFriendlySpecialNPCName", "UnitNameNPC", "UnitNameHostleNPC", "UnitNameInteractiveNPC",
    "ShowQuestUnitCircles",
}
local QUEST_NPCS = { "1", "0", "0", "0", "0" }
local ALL_NPCS = { "0", "1", "0", "0", "1" }

-- The game's name of each choice of its dropdown.
local CHOICE_TEXT = {
    quest = L.NPCNAMEPLATES_NAMES_QUEST,
    hostile = L.NPCNAMEPLATES_NAMES_HOSTILE,
    interactive = L.NPCNAMEPLATES_NAMES_INTERACTIVE,
    all = L.NPCNAMEPLATES_NAMES_ALL,
    none = L.NPCNAMEPLATES_NAMES_NONE,
}

---The game's NPC Names choice, read as its dropdown reads it.
---@return string choice "quest", "hostile", "interactive", "all", or "none"
local function namesChoice()
    if cvarOn("UnitNameNPC") then
        return "all"
    end
    local special, hostile = cvarOn("UnitNameFriendlySpecialNPCName"), cvarOn("UnitNameHostleNPC")
    if special and hostile and cvarOn("UnitNameInteractiveNPC") then
        return "interactive"
    elseif special and hostile then
        return "hostile"
    elseif special then
        return "quest"
    end
    return "none"
end

local names = ns.GameToggles.New({
    key = "npcNames",
    text = format(L.NPCNAMEPLATES_NAMES_LABEL, L.NPCNAMEPLATES_NAMES_TITLE, L.NPCNAMEPLATES_NAMES_QUEST),
    IsOn = function()
        return namesChoice() == "quest"
    end,
    -- All NPCs from Quest NPCs, else Quest NPCs, each CVar set as the player's own choice.
    Switch = function()
        local values = namesChoice() == "quest" and ALL_NPCS or QUEST_NPCS
        for i, name in ipairs(NAME_CVARS) do
            ns.CVars.Choose(name, values[i])
        end
    end,
    Available = function()
        return C_CVar.GetCVar("UnitNameFriendlySpecialNPCName") ~= nil
    end,
    button = "ForeverPlusPlusNPCNamesButton", -- its key, in Bindings.xml
    binding = L.NPCNAMEPLATES_NAMES_BINDING,
})
module.keys[#module.keys + 1] = { binding = names.action, name = names.binding, named = true, always = true }

function names.Tooltip(tooltip)
    setTitle(tooltip, names, L.NPCNAMEPLATES_NAMES_TITLE)
    local choice = namesChoice()
    tooltip:AddLine(CHOICE_TEXT[choice], HIGHLIGHT_FONT_COLOR:GetRGB())
    local hint
    if names:IsClick("LeftButton") then
        hint = choice == "quest" and L.NPCNAMEPLATES_NAMES_TO_ALL or L.NPCNAMEPLATES_NAMES_TO_QUEST
    else
        hint = choice == "quest" and L.NPCNAMEPLATES_NAMES_TO_ALL_RIGHT
            or L.NPCNAMEPLATES_NAMES_TO_QUEST_RIGHT
    end
    tooltip:AddLine(hint, GREEN_FONT_COLOR:GetRGB())
    addCombatLine(tooltip, names)
end
