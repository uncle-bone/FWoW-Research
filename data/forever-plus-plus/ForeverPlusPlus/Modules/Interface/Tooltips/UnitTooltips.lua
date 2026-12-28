-- Tooltips' Unit Tooltips: a player's or NPC's tooltip says more at a glance. The border and name
-- follow the unit's class or how it feels about you, the guild, level, and class on its lines get
-- colors, a player's title shows in their name, and a line says who the unit is targeting. A
-- player's item level (off by default) and specialization are another player's by inspect, through
-- ns.Inspect.
local _, ns = ...

local _G, type, setmetatable, ipairs, pairs, tostring = _G, type, setmetatable, ipairs, pairs, tostring
local find, sub, byte, format, floor = string.find, string.sub, string.byte, string.format, math.floor
local Enum, TooltipDataProcessor, UnitExists = Enum, TooltipDataProcessor, UnitExists
local UnitClass, UnitLevel, UnitName, UnitPVPName = UnitClass, UnitLevel, UnitName, UnitPVPName
local UnitIsUnit, UnitReaction, UnitSelectionColor = UnitIsUnit, UnitReaction, UnitSelectionColor
local GetGuildInfo, GetCreatureDifficultyColor = GetGuildInfo, GetCreatureDifficultyColor
local GetQuestDifficultyColor, FACTION_BAR_COLORS = GetQuestDifficultyColor, FACTION_BAR_COLORS
local NORMAL_FONT_COLOR, FACTION_HORDE = NORMAL_FONT_COLOR, FACTION_HORDE
local FACTION_ALLIANCE, GameTooltip, UnitGUID = FACTION_ALLIANCE, GameTooltip, UnitGUID
local UnitIsPlayer, GetAverageItemLevel = UnitIsPlayer, GetAverageItemLevel

local L = ns.L
local readable = ns.IsReadable
local Units = ns.Units
local colorCode = ns.Colors.Code

local internal = ns.modules.Tooltips.internal
local module = ns.modules.Tooltips:NewPart({
    key = "unitTooltips", name = L.TOOLTIPS_UNIT, description = L.TOOLTIPS_UNIT_DESC,
    section = L.TOOLTIPS_UNIT,
}, {
    border = "class", -- unit borders: "class" (players by class, others by reaction), "reaction", "off"
    nameColor = "class", -- unit names, same choices as border
    guildColor = "all", -- "mine" (your guild green), "all" (yours green, others gray), "off"
    guildRank = false, -- a player's guild rank on the guild's line
    guildRankStyle = "brackets", -- "brackets", "dash", or "before" the guild's name
    guildRankColor = "same", -- "same" as the guild's name, "gray", or "white"
    guildRankMine = false, -- only for players in the player's own guild
    levelColor = true,
    classColor = true,
    factionColor = true,
    friends = true,
    title = true,
    away = false, -- the game's <Away> or <Busy> after a player's name
    target = true,
    targetedBy = false,
    itemLevel = false, -- a player's average item level; another player's needs an inspect
    itemLevelColor = true, -- that number in the color of the quality most of their gear is
    spec = true, -- a player's talent tree with the most points
    specText = "both", -- the spec's value: "both" (name and points), "name", "icon" (and points), "points"
    inspectLast = false, -- a player's last read item level and spec, with its age, when none is fresh
    inspectFar = false, -- inspect even when the game says the player is beyond inspect range
    levelLine = "game", -- a player's level line: "game", "race" (no "(Player)"), "class" (and the class)
    sideIcon = false, -- a player's side as an emblem after the name, in place of its line
    classSide = true, -- a player's class and side on one row
    hideClass = false, -- leave a player's class line out
    shortLabels = false, -- "Spec:" and "iLvl:" for "Specialization:" and "Item Level:"
    lineAlign = "right", -- our labeled lines' values: "right" (at the tooltip's edge) or "inline"
})
-- The tidy options of a player's lines (Level Line, Side Icon by Name, Hide Class Line, Class and
-- Side on One Row) can't read lines the game makes secret in combat: one notice says so, so none
-- of their descriptions has to.
module.notice = { text = L.TOOLTIPS_COMBAT_NOTICE, description = L.TOOLTIPS_COMBAT_NOTICE_DESC }
module.presets = { developer = { options = { sideIcon = true, hideClass = true, shortLabels = true } } }

local UNIT_COLORS = {
    { "class", L.TOOLTIPS_COLOR_CLASS },
    { "reaction", L.TOOLTIPS_COLOR_REACTION },
    { "off", L.TOOLTIPS_COLOR_OFF },
}

-- Rank Color's choices (ns.Colors.Option). "same" is a rule: the rank takes the line's color, the
-- guild's gray or a guildmate's green.
local GRAY = ns.Colors.GRAY
local RANK_COLORS = {
    { "same", L.TOOLTIPS_GUILD_RANK_COLOR_SAME, rule = { GRAY, ns.Colors.GUILD_GREEN } },
    { "gray", L.TOOLTIPS_GUILD_RANK_COLOR_GRAY, GRAY[1], GRAY[2], GRAY[3] },
    { "white", L.TOOLTIPS_GUILD_RANK_COLOR_WHITE, 1, 1, 1 },
}

module:AddOptions(ns.Options({
    { key = "border", name = L.TOOLTIPS_BORDER, description = L.TOOLTIPS_BORDER_DESC,
        choices = UNIT_COLORS, section = L.TOOLTIPS_SECTION_COLORS },
    { key = "nameColor", name = L.TOOLTIPS_NAME_COLOR, description = L.TOOLTIPS_NAME_COLOR_DESC,
        choices = UNIT_COLORS, section = L.TOOLTIPS_SECTION_COLORS },
    {
        key = "guildColor", name = L.TOOLTIPS_GUILD_COLOR, description = L.TOOLTIPS_GUILD_COLOR_DESC,
        section = L.TOOLTIPS_SECTION_COLORS,
        choices = {
            { "mine", L.TOOLTIPS_GUILD_COLOR_MINE },
            { "all", L.TOOLTIPS_GUILD_COLOR_ALL },
            { "off", L.TOOLTIPS_COLOR_OFF },
        },
    },
    { key = "guildRank", name = L.TOOLTIPS_GUILD_RANK, description = L.TOOLTIPS_GUILD_RANK_DESC,
        section = L.TOOLTIPS_SECTION_COLORS, added = "2.0.0" },
    {
        key = "guildRankStyle", name = L.TOOLTIPS_GUILD_RANK_STYLE, description = L.TOOLTIPS_GUILD_RANK_STYLE_DESC,
        section = L.TOOLTIPS_SECTION_COLORS, requires = "guildRank", added = "2.0.0",
        choices = {
            { "brackets", L.TOOLTIPS_GUILD_RANK_BRACKETS },
            { "dash", L.TOOLTIPS_GUILD_RANK_DASH },
            { "before", L.TOOLTIPS_GUILD_RANK_BEFORE },
        },
    },
    ns.Colors.Option("guildRankColor", RANK_COLORS, {
        name = L.TOOLTIPS_GUILD_RANK_COLOR, description = L.TOOLTIPS_GUILD_RANK_COLOR_DESC,
        section = L.TOOLTIPS_SECTION_COLORS, requires = "guildRank", added = "2.0.0",
    }),
    { key = "guildRankMine", name = L.TOOLTIPS_GUILD_RANK_MINE, description = L.TOOLTIPS_GUILD_RANK_MINE_DESC,
        section = L.TOOLTIPS_SECTION_COLORS, requires = "guildRank", added = "2.0.0" },
    { key = "levelColor", name = L.TOOLTIPS_LEVEL_COLOR, description = L.TOOLTIPS_LEVEL_COLOR_DESC,
        section = L.TOOLTIPS_SECTION_COLORS },
    { key = "classColor", name = L.TOOLTIPS_CLASS_COLOR, description = L.TOOLTIPS_CLASS_COLOR_DESC,
        section = L.TOOLTIPS_SECTION_COLORS },
    { key = "factionColor", name = L.TOOLTIPS_FACTION_COLOR,
        description = L.TOOLTIPS_FACTION_COLOR_DESC, section = L.TOOLTIPS_SECTION_COLORS },
    { key = "friends", name = L.TOOLTIPS_FRIENDS, description = L.TOOLTIPS_FRIENDS_DESC,
        section = L.TOOLTIPS_SECTION_COLORS, added = "1.0.2" },
    { key = "title", name = L.TOOLTIPS_PLAYER_TITLE, description = L.TOOLTIPS_PLAYER_TITLE_DESC,
        section = L.TOOLTIPS_SECTION_LINES },
    { key = "away", name = L.TOOLTIPS_AWAY, description = L.TOOLTIPS_AWAY_DESC,
        section = L.TOOLTIPS_SECTION_LINES, added = "2.0.0" },
    { key = "target", name = L.TOOLTIPS_TARGET, description = L.TOOLTIPS_TARGET_DESC,
        section = L.TOOLTIPS_SECTION_LINES },
    { key = "targetedBy", name = L.TOOLTIPS_TARGETED_BY, description = L.TOOLTIPS_TARGETED_BY_DESC,
        section = L.TOOLTIPS_SECTION_LINES, added = "2.0.0" },
    { key = "itemLevel", name = L.TOOLTIPS_ITEM_LEVEL, description = L.TOOLTIPS_ITEM_LEVEL_DESC,
        section = L.TOOLTIPS_SECTION_LINES, added = "1.10.0" },
    { key = "itemLevelColor", name = L.TOOLTIPS_ITEM_LEVEL_COLOR, description = L.TOOLTIPS_ITEM_LEVEL_COLOR_DESC,
        section = L.TOOLTIPS_SECTION_LINES, added = "1.10.0", requires = "itemLevel" },
    { key = "spec", name = L.TOOLTIPS_SPEC, description = L.TOOLTIPS_SPEC_DESC,
        section = L.TOOLTIPS_SECTION_LINES, added = "1.10.0" },
    {
        key = "specText", name = L.TOOLTIPS_SPEC_TEXT, description = L.TOOLTIPS_SPEC_TEXT_DESC,
        section = L.TOOLTIPS_SECTION_LINES, requires = "spec", added = "1.10.0",
        choices = {
            { "both", L.TOOLTIPS_SPEC_TEXT_BOTH },
            { "name", L.TOOLTIPS_SPEC_TEXT_NAME },
            { "icon", L.TOOLTIPS_SPEC_TEXT_ICON },
            { "points", L.TOOLTIPS_SPEC_TEXT_POINTS },
        },
    },
    { key = "inspectLast", name = L.TOOLTIPS_INSPECT_LAST, description = L.TOOLTIPS_INSPECT_LAST_DESC,
        section = L.TOOLTIPS_SECTION_LINES, added = "2.0.0" },
    { key = "inspectFar", name = L.TOOLTIPS_INSPECT_FAR, description = L.TOOLTIPS_INSPECT_FAR_DESC,
        section = L.TOOLTIPS_SECTION_LINES, added = "2.0.0" },
    {
        key = "levelLine", name = L.TOOLTIPS_LEVEL_LINE, description = L.TOOLTIPS_LEVEL_LINE_DESC,
        section = L.TOOLTIPS_SECTION_TIDY, added = "1.10.0",
        choices = {
            { "game", L.TOOLTIPS_LEVEL_LINE_GAME },
            { "race", L.TOOLTIPS_LEVEL_LINE_RACE },
            { "class", L.TOOLTIPS_LEVEL_LINE_CLASS },
        },
        conflicts = {
            { key = "classSide", text = L.TOOLTIPS_CLASS_SIDE_CONFLICT,
                when = function(db) return db.levelLine == "class" and db.classSide end },
        },
    },
    { key = "sideIcon", name = L.TOOLTIPS_SIDE_ICON, description = L.TOOLTIPS_SIDE_ICON_DESC,
        section = L.TOOLTIPS_SECTION_TIDY, added = "1.10.0",
        conflicts = {
            { key = "classSide", text = L.TOOLTIPS_CLASS_SIDE_CONFLICT,
                when = function(db) return db.sideIcon and db.classSide end },
        },
    },
    -- Level Line and Side Icon by Name stay within two rows of Class and Side on One Row, so their
    -- conflict rows need no button to it.
    { key = "classSide", name = L.TOOLTIPS_CLASS_SIDE, description = L.TOOLTIPS_CLASS_SIDE_DESC,
        section = L.TOOLTIPS_SECTION_TIDY, added = "1.10.0" },
    { key = "hideClass", name = L.TOOLTIPS_HIDE_CLASS, description = L.TOOLTIPS_HIDE_CLASS_DESC,
        section = L.TOOLTIPS_SECTION_TIDY, added = "1.10.0",
        conflicts = {
            { key = "classSide", text = L.TOOLTIPS_CLASS_SIDE_CONFLICT,
                when = function(db) return db.hideClass and db.classSide end },
            { key = "levelLine", text = L.TOOLTIPS_HIDE_CLASS_CONFLICT,
                when = function(db) return db.hideClass and db.levelLine == "class" end },
        },
    },
    { key = "shortLabels", name = L.TOOLTIPS_SHORT_LABELS, description = L.TOOLTIPS_SHORT_LABELS_DESC,
        section = L.TOOLTIPS_SECTION_TIDY, added = "1.10.0" },
    ns.ItemTooltip.AlignOption("lineAlign", {
        description = L.TOOLTIPS_LINE_ALIGN_DESC, section = L.TOOLTIPS_SECTION_TIDY, added = "1.10.0",
    }),
}))

local GUILDMATE_COLOR = ns.Colors.GUILD_GREEN -- as on Player Nameplates
local GUILD_COLOR = ns.Colors.GRAY
local YOU_COLOR = ns.Colors.RED

-- Text and colors -----------------------------------------------------------------------------

local leftLine = ns.Text.LeftLine

-- The text Blizzard put on line `i`, from the tooltip's data rather than the font string, or
-- nil when it's missing or secret.
local function lineText(data, i)
    local lineData = data.lines[i]
    local text = lineData and lineData.leftText
    if ns.IsText(text) then
        return text
    end
end

-- The tooltip's left font string for data line `i`. Blizzard numbers each line it adds
-- (lineData.lineIndex); after a line left out (Quest Lines, or another addon's line pre call),
-- the tooltip's lines no longer match their place in the data. When the first line has a number
-- and this one hasn't, it was left out: nil.
local function dataLine(tooltip, data, i)
    local lineData, first = data.lines[i], data.lines[1]
    local index = lineData and lineData.lineIndex
    if ns.IsNumber(index) then
        return leftLine(tooltip, index)
    end
    if lineData and not (first and ns.IsNumber(first.lineIndex)) then
        return leftLine(tooltip, i)
    end
end

-- Whether the byte at `i` is an ASCII letter or digit, so a match there runs into a longer word.
local function wordByte(text, i)
    local c = byte(text, i)
    return c and ((c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122))
end

-- Where `word` first stands alone in `text`. A plain search with the edges checked by hand, since
-- %w and %f only know ASCII and would never match a Russian or Korean class name.
local function findWord(text, word)
    local start = 1
    while true do
        local first, last = find(text, word, start, true)
        if not first then
            return
        end
        if not wordByte(text, first - 1) and not wordByte(text, last + 1) then
            return first, last
        end
        start = first + 1
    end
end

-- `text` with the first match of `pattern` (or of `word`, standing alone) wrapped in a color, and
-- whether it matched. The |r goes back to the line's own color.
local function colorMatch(text, pattern, r, g, b, word)
    local first, last
    if word then
        first, last = findWord(text, word)
    else
        first, last = find(text, pattern)
    end
    if not first then
        return text, false
    end
    return sub(text, 1, first - 1) .. colorCode(r, g, b) .. sub(text, first, last) .. "|r" .. sub(text, last + 1), true
end

-- The unit's class color, or nil when it isn't a player or its class can't be read.
local classColor = ns.Colors.PlayerClass

-- true and r, g, b for the unit in `mode` ("class" or "reaction"), or nothing. The first value
-- is only there to test: the colors may be secret, so they can't be.
local function unitColor(unit, mode)
    if mode == "class" then
        local color = classColor(unit)
        if color then
            return true, color:GetRGB()
        end
    end
    -- Probe: UnitSelectionColor is the color Blizzard gives the unit's name and selection circle,
    -- and may come back secret. Without it, the reputation bar colors by reaction.
    if UnitSelectionColor then
        return true, UnitSelectionColor(unit, true)
    end
    local reaction = UnitReaction(unit, "player")
    local color = readable(reaction) and reaction and FACTION_BAR_COLORS and FACTION_BAR_COLORS[reaction]
    if color then
        return true, color.r, color.g, color.b
    end
end

-- A friend's card has a level but no unit to ask the game about.
local function levelColor(level)
    if level <= 0 then
        local own = UnitLevel("player")
        if not (ns.IsNumber(own)) then
            return nil
        end
        level = own + 10 -- "??": far above the player
    end
    local getColor = GetCreatureDifficultyColor or GetQuestDifficultyColor
    return getColor and getColor(level)
end

-- As Forever's TargetFrameMixin:CheckLevel (docs/forever-api.md). A skull has no number
-- to color. Keep Blizzard's text and color when we can't tell which rule applies.
local LEVEL_GOLD = { r = 1, g = 0.82, b = 0 }

local function targetLevel(unit)
    if not (UnitIsCorpse and UnitIsWildBattlePet and UnitIsBattlePetCompanion) then
        return
    end
    local corpse = UnitIsCorpse(unit)
    if not readable(corpse) or corpse ~= false then
        return
    end
    local wild, companion = UnitIsWildBattlePet(unit), UnitIsBattlePetCompanion(unit)
    if not (readable(wild) and readable(companion)) or wild == nil or companion == nil then
        return
    end
    if wild or companion then
        local pet = UnitBattlePetLevel and UnitBattlePetLevel(unit)
        if ns.IsNumber(pet) and pet > 0 then
            return pet, LEVEL_GOLD, true
        end
        return
    end
    local level = UnitEffectiveLevel and UnitEffectiveLevel(unit)
    if not ns.IsNumber(level) or level <= 0 then
        return
    end
    local attack = UnitCanAttack and UnitCanAttack("player", unit)
    if not readable(attack) or attack == nil then
        return
    end
    if not attack then
        return level, LEVEL_GOLD
    end
    local get = C_PlayerInfo and C_PlayerInfo.GetContentDifficultyCreatureForPlayer
    local difficulty = get and get(unit)
    if ns.IsNumber(difficulty) and GetDifficultyColor then
        local color = GetDifficultyColor(difficulty)
        if readable(color) and type(color) == "table" and ns.IsNumber(color.r)
            and ns.IsNumber(color.g) and ns.IsNumber(color.b) then
            return level, color
        end
    end
end

-- Unit tooltips ------------------------------------------------------------------------------

-- Puts the title in the name when Blizzard's line is only the name. Returns the name line's text
-- as it now is, or nil when it can't be read.
local function addTitle(tooltip, data, unit)
    local shown, name = lineText(data, 1), UnitName(unit)
    local full = UnitPVPName and UnitPVPName(unit)
    if shown and readable(name) and readable(full) and full and shown == name and full ~= name then
        local line = leftLine(tooltip, 1)
        if line then
            line:SetText(full)
            return full
        end
    end
    return shown
end

-- The game's own "<Away>" or "<Busy>" (what chat puts before the name) for a player who is, in
-- gray, or nil. Nothing while the client won't say.
local function awayText(unit)
    local flag = ns.IsTrue(UnitIsAFK(unit)) and CHAT_FLAG_AFK or ns.IsTrue(UnitIsDND(unit)) and CHAT_FLAG_DND
    if ns.IsText(flag, true) then
        return ns.Colors.Code(GRAY[1], GRAY[2], GRAY[3]) .. flag .. "|r"
    end
end

-- The <Guild> line's text with the rank on it, as Rank Style and Rank Color say. "same" has no
-- color code: the rank takes the line's color.
local function withRank(text, rank)
    local db = module.db
    local r, g, b = ns.Colors.Read(RANK_COLORS, db.guildRankColor)
    local code = r and ns.Colors.Code(r, g, b)
    local style = db.guildRankStyle
    if not code then
        if style == "before" then
            return format(L.TOOLTIPS_GUILD_RANK_FORMAT_BEFORE, rank, text)
        end
        return format(style == "dash" and L.TOOLTIPS_GUILD_RANK_FORMAT_DASH or L.TOOLTIPS_GUILD_RANK_FORMAT,
            text, rank)
    end
    -- Rank Color covers the brackets or the dash too: the format with no guild in it is the
    -- rank's whole part, which every language's format keeps at one end of the line.
    if style == "before" then
        return code .. format(L.TOOLTIPS_GUILD_RANK_FORMAT_BEFORE, rank, "") .. "|r" .. text
    end
    return text .. code
        .. format(style == "dash" and L.TOOLTIPS_GUILD_RANK_FORMAT_DASH or L.TOOLTIPS_GUILD_RANK_FORMAT, "", rank)
        .. "|r"
end

-- Colors the <Guild> line and returns its number, so the level search skips it.
local function colorGuild(tooltip, data, unit)
    local guild, rank = GetGuildInfo(unit)
    if not (readable(guild) and guild) then
        return nil
    end
    for i = 2, 4 do
        local text = lineText(data, i)
        if text and find(text, guild, 1, true) then
            local db = module.db
            local mode, color = db.guildColor, nil
            local mate = Units.IsGuildmate(unit)
            if mode ~= "off" and mate then
                color = GUILDMATE_COLOR
            elseif mode == "all" then
                color = GUILD_COLOR
            end
            -- Guild Rank: the player's rank beside the guild's name, on Blizzard's own line.
            local ranked = db.guildRank and (mate or not db.guildRankMine) and ns.IsText(rank, true)
            local line = (color or ranked) and dataLine(tooltip, data, i)
            if line and color then
                line:SetTextColor(color[1], color[2], color[3])
            end
            if line and ranked then
                line:SetText(withRank(text, rank))
            end
            return i
        end
    end
end

-- Colors the level by difficulty and the class name by class, on the level line (and the line
-- after it, where Mainline puts a player's specialization and class). `rewrite` is Level Line's
-- { index, text } for the level line, written whatever else can be read.
local function colorLevelLine(tooltip, data, unit, guildLine, rewrite)
    if rewrite then
        local line = dataLine(tooltip, data, rewrite.index)
        if line then
            line:SetText(rewrite.text)
        end
    end
    local db = module.db
    local level, color, battlePet
    if db.levelColor then
        level, color, battlePet = targetLevel(unit)
    end
    -- A scaled unit's tooltip can still show its original level. Match either number
    -- without replacing it. Class Color also needs to find the line with Level Color off.
    local effective = level and "%f[%d]" .. level .. "%f[%D]"
    local original
    if not battlePet then
        local raw = UnitLevel(unit)
        if ns.IsNumber(raw) and raw ~= level then
            if raw > 0 then
                original = "%f[%d]" .. raw .. "%f[%D]"
            elseif not level then
                original = "%?%?"
            end
        end
    end
    if not effective and not (db.classColor and original) then
        return
    end
    local className = db.classColor and UnitClass(unit)
    local class = classColor(unit)
    local classWord = readable(className) and className ~= "" and class and className
    for i = 2, #data.lines do
        local ours = rewrite and i == rewrite.index
        local text = i ~= guildLine and (ours and rewrite.text or lineText(data, i))
        local levelPattern
        if text and effective and find(text, effective) then
            levelPattern = effective
        elseif text and original and find(text, original) then
            levelPattern = original
        end
        if levelPattern then
            local changed, found = false, nil
            if color then
                text, changed = colorMatch(text, levelPattern, color.r, color.g, color.b)
            end
            if classWord then
                local r, g, b = class:GetRGB()
                text, found = colorMatch(text, nil, r, g, b, classWord)
                changed = changed or found
                local nextText = not found and lineText(data, i + 1)
                if nextText then
                    local nextLine = dataLine(tooltip, data, i + 1)
                    nextText, found = colorMatch(nextText, nil, r, g, b, classWord)
                    if found and nextLine then
                        nextLine:SetText(nextText)
                    end
                end
            end
            local line = changed and dataLine(tooltip, data, i)
            if line then
                line:SetText(text)
            end
            return
        end
    end
end

-- Colors the "Horde" or "Alliance" line Blizzard adds to a unit, in the side's color, as on maps.
local function colorFaction(tooltip, data)
    for i = 2, #data.lines do
        local text = lineText(data, i)
        local side = text and (text == FACTION_HORDE and "H" or text == FACTION_ALLIANCE and "A")
        local line = side and dataLine(tooltip, data, i)
        if line then
            local color = ns.Colors.Faction(side)
            line:SetTextColor(color.r, color.g, color.b)
            return
        end
    end
end

-- A player's lines by the client's own text ---------------------------------------------------
-- On this client a player's tooltip has "Level 52 Gnome (Player)" (TOOLTIP_UNIT_LEVEL_RACE_TYPE,
-- filled with PLAYER), then the class alone ("Mage"), then the side ("Alliance"), each a line of
-- the tooltip's data. Level Line and Side Icon by Name find them there by those format strings and
-- names in the player's language, never by a line's number, both as the game adds each line (to
-- leave the class or side line out) and after (to write the level line or the name), from the same
-- data, so a line is only left out when what takes its place can be written. When the lines are
-- secret, in combat or an instance, nothing matches and the tooltip stays as the game made it.
local CLASS_TOKENS -- a class's name as the client writes it -> its token, made when first asked

local function classToken(text)
    if not CLASS_TOKENS then
        CLASS_TOKENS = {}
        for _, names in ipairs({ _G.LOCALIZED_CLASS_NAMES_MALE or {}, _G.LOCALIZED_CLASS_NAMES_FEMALE or {} }) do
            for token, name in pairs(names) do
                CLASS_TOKENS[name] = token
            end
        end
    end
    return CLASS_TOKENS[text]
end

-- The player's side emblem, the art the player frame's PvP icon uses on this client
-- (Blizzard_UnitFrame/Camelot/UnitFramePvPIndicatorStyle.lua, Gethe `forever` branch, 2026-11-29).
local SIDE_ATLAS = {
    A = "UI-HUD-UnitFrame-SmallCircle-Alliance",
    H = "UI-HUD-UnitFrame-SmallCircle-Horde",
}
local LEVEL_ARG = { pattern = "[%d%?]+" } -- a level, or "??" far above the player

local layouts = setmetatable({}, { __mode = "k" }) -- unit tooltip data -> its player layout, or NO_LAYOUT
local NO_LAYOUT = {}

-- Where a player's level, class, and side lines are in the tooltip's data, with the level and race
-- as the level line says them, or nil when it isn't a player's or can't be read.
local function playerLayout(data)
    local found = layouts[data]
    if found then
        return found ~= NO_LAYOUT and found or nil
    end
    found = NO_LAYOUT
    local levelFormat, player = _G.TOOLTIP_UNIT_LEVEL_RACE_TYPE, _G.PLAYER
    local lines = readable(data.lines) and type(data.lines) == "table" and data.lines or {}
    if type(levelFormat) == "string" and type(player) == "string" then
        for i = 2, #lines do
            local text = lineText(data, i)
            local args = text and ns.Text.FormatArgs(levelFormat, text, { [1] = LEVEL_ARG, [3] = player })
            if args and args[2] and args[2] ~= "" then
                found = { level = i, levelText = args[1], race = args[2] }
                local classText = lineText(data, i + 1)
                if classText and classToken(classText) then
                    found.class, found.classText = i + 1, classText
                end
                for j = i + 1, math.min(i + 2, #lines) do
                    local side = lineText(data, j)
                    side = side and (side == FACTION_ALLIANCE and "A" or side == FACTION_HORDE and "H")
                    if side then
                        found.side, found.sideToken = j, side
                        break
                    end
                end
                break
            end
        end
    end
    layouts[data] = found
    return found ~= NO_LAYOUT and found or nil
end

-- Whether Level Line puts the class in the level line, so the class line is left out. Hide Class
-- Line leaves the class out of both, and the level line reads as Without (Player).
local function foldsClass(layout)
    return module.db.levelLine == "class" and not module.db.hideClass and layout.class
        and type(_G.PLAYER_LEVEL) == "string"
end

-- The level line as Level Line writes it, or nil to leave the game's.
local function levelLineText(layout)
    if foldsClass(layout) then
        -- The game's own "Level 52 Gnome Mage", from the character window (PLAYER_LEVEL), in the
        -- word order of the player's language. There the race and class take the class color;
        -- here Class Color colors the class as on the game's own line.
        return ns.Text.Plain(ns.Text.Fill(_G.PLAYER_LEVEL,
            { layout.levelText, "ffffffff", layout.race, layout.classText }))
    elseif module.db.levelLine ~= "game" and type(_G.TOOLTIP_UNIT_LEVEL_RACE) == "string" then
        return ns.Text.Fill(_G.TOOLTIP_UNIT_LEVEL_RACE, { layout.levelText, layout.race })
    end
end

-- Side Icon by Name's atlas for the player, or nil to leave the side line.
local function sideIcon(layout)
    local atlas = module.db.sideIcon and layout.sideToken and SIDE_ATLAS[layout.sideToken]
    if atlas and ns.Frames.HasAtlas(atlas) then
        return atlas
    end
end

-- Adds one of our labeled lines (Target, Item Level, Specialization): the value at the right edge,
-- as Blizzard's Sell Price line, or with Alignment set to After the Label, one line with the value
-- after the label, which leaves out the gap a double line keeps between its two sides. The value
-- and its color must be readable here; a caller with a secret one adds its double line itself.
local function addLabeled(tooltip, label, value, lr, lg, lb, r, g, b)
    if module.db.lineAlign == "inline" then
        tooltip:AddLine(format(L.TOOLTIPS_LINE_INLINE, colorCode(lr, lg, lb) .. label .. "|r",
            colorCode(r, g, b) .. value .. "|r"))
    else
        tooltip:AddDoubleLine(label, value, lr, lg, lb, r, g, b)
    end
end

-- UnitFrame_UpdateTooltip rebuilds the tooltip while hovered. Read just that snapshot on
-- our own tooltip, so a target change or an unreadable answer leaves no old names behind.
-- Each name is in its class color, or the value's white when the class can't be read.
local function addTargetedBy(tooltip, unit)
    if not ns.IsTrue(UnitIsUnit(unit, "player")) then
        return
    end
    local raid = IsInRaid()
    if not readable(raid) or raid == nil then
        return
    end
    local count = (raid and GetNumGroupMembers or GetNumSubgroupMembers)()
    if not ns.IsNumber(count) or count < 1 then
        return
    end
    local prefix, limit = raid and "raid" or "party", raid and 40 or 4
    local names, total = {}, 0
    -- After a name, white again by its own code: |r alone goes back to the line's own color, which
    -- with Alignment set to After the Label is the label's gold.
    local white = colorCode(1, 1, 1)
    for i = 1, math.min(count, limit) do
        local member = prefix .. i
        local self = raid and UnitIsUnit(member, "player")
        if readable(self) and self == false and ns.IsTrue(UnitIsConnected(member))
            and ns.IsTrue(UnitIsUnit(member .. "target", "player")) then
            local name = UnitName(member)
            if ns.IsText(name, true) then
                total = total + 1
                if total <= 3 then
                    local color = classColor(member)
                    names[total] = color and ns.Colors.Text(color, name) .. white or name
                end
            end
        end
    end
    if total > 0 then
        local value = table.concat(names, ", ")
        if total > #names then
            value = format(L.TOOLTIPS_TARGETED_BY_MORE, value, total - #names)
        end
        local r, g, b = NORMAL_FONT_COLOR:GetRGB()
        addLabeled(tooltip, L.TOOLTIPS_TARGETED_BY_LINE, value, r, g, b, 1, 1, 1)
    end
end

-- Adds "Target: <name>", or "Target: You", colored like names.
local function addTarget(tooltip, unit)
    local target = unit .. "target"
    local exists = UnitExists(target)
    if not (readable(exists) and exists) then
        return
    end
    local lr, lg, lb = NORMAL_FONT_COLOR:GetRGB()
    local isPlayer = UnitIsUnit(target, "player")
    if readable(isPlayer) and isPlayer then
        addLabeled(tooltip, L.TOOLTIPS_TARGET_LINE, L.TOOLTIPS_TARGET_YOU, lr, lg, lb,
            YOU_COLOR[1], YOU_COLOR[2], YOU_COLOR[3])
        return
    end
    local ok, r, g, b = unitColor(target, "class")
    if not ok then
        r, g, b = 1, 1, 1
    end
    local name = UnitName(target)
    if readable(name) and readable(r) and readable(g) and readable(b) then
        addLabeled(tooltip, L.TOOLTIPS_TARGET_LINE, name, lr, lg, lb, r, g, b)
        return
    end
    -- A secret name or color can't be joined into one line; it goes straight to the tooltip.
    tooltip:AddDoubleLine(L.TOOLTIPS_TARGET_LINE, name, lr, lg, lb, r, g, b)
end

-- Specialization's value as Specialization Text is set: the tab's name and the points in each tab
-- ("Enhancement (17/26/8)"), the name, the tab's icon and the points, or the points. The icon
-- falls back to the name and points for a tab the game gives no icon. The name is the game's, in
-- the player's language, so it's never cut short: a shorter choice leaves a part out instead.
local function specValue(best, tabs)
    local choice = module.db.specText
    if choice == "name" then
        return best.name
    end
    local points = ns.Talents.Points(tabs)
    if choice == "points" then
        return points
    end
    local icon = choice == "icon" and ns.Talents.Icon(best)
    if icon then
        return icon .. " " .. points
    end
    local gray = ns.Colors.GRAY
    return best.name .. " " .. colorCode(gray[1], gray[2], gray[3]) .. "(" .. points .. ")|r"
end

-- Item Level and Specialization: lines from what a player wears and where their talent points
-- are. The player's own come from the game straight away; another player's need the server's
-- answer to an inspect (ns.Inspect), so they're added when it comes, if the tooltip still shows
-- that player, and from the kept answer on every tooltip after. Each tab's name is the game's.
-- With Remember Inspected Players, an answer past its time is shown with how old it is in gray
-- until a new one comes, which is then written over those lines in place.
local function inspectLineList(entry)
    local db, list = module.db, {}
    if db.itemLevel and ns.IsNumber(entry.itemLevel) then
        -- In the color of the quality most of their gear is, as an item's name is colored.
        local color = ns.Colors.Quality(db.itemLevelColor and entry.quality or nil)
        list[#list + 1] = { label = db.shortLabels and L.TOOLTIPS_ITEM_LEVEL_SHORT or L.TOOLTIPS_ITEM_LEVEL_LINE,
            value = tostring(entry.itemLevel), r = color.r, g = color.g, b = color.b }
    end
    local best, total = nil, 0
    if db.spec and entry.tabs then
        best, total = ns.Talents.Dominant(nil, entry.tabs)
    end
    if best and total > 0 and best.name ~= "" then
        list[#list + 1] = { label = db.shortLabels and L.TOOLTIPS_SPEC_SHORT or L.TOOLTIPS_SPEC_LINE,
            value = specValue(best, entry.tabs), r = 1, g = 1, b = 1 }
    end
    return list
end

-- Adds the lines, the first with `age` (seconds) after it in gray when given, and returns the
-- tooltip's line number of each.
local function addInspectLines(tooltip, entry, age)
    local rows = {}
    for i, line in ipairs(inspectLineList(entry)) do
        local value = line.value
        if age and i == 1 then
            local gray = ns.Colors.GRAY
            -- Its own color code after the value's, which ends first: never one inside another.
            value = value .. "|r " .. colorCode(gray[1], gray[2], gray[3])
                .. format(L.TOOLTIPS_INSPECT_AGE, ns.Text.Ago(age))
        end
        addLabeled(tooltip, line.label, value, 1, 1, 1, line.r, line.g, line.b)
        rows[i] = tooltip:NumLines()
    end
    return rows
end

-- The lines of an old answer GameTooltip shows, while it shows them: { guid, rows }.
local oldLines

local function forgetOldLines()
    oldLines = nil
end

-- A new answer written over the old one's lines on GameTooltip, in the same order. A line the new
-- answer has no more of is emptied, and one it has more of is added.
local function rewriteInspectLines(entry, rows)
    local list = inspectLineList(entry)
    local inline = module.db.lineAlign == "inline"
    for i = 1, #rows > #list and #rows or #list do
        local line, row = list[i], rows[i]
        local left = row and _G["GameTooltipTextLeft" .. row]
        local right = row and _G["GameTooltipTextRight" .. row]
        if not line then
            if left and right then
                left:SetText("")
                right:SetText("")
            end
        elseif not (left and right) then
            addLabeled(GameTooltip, line.label, line.value, 1, 1, 1, line.r, line.g, line.b)
        elseif inline then
            left:SetText(format(L.TOOLTIPS_LINE_INLINE, colorCode(1, 1, 1) .. line.label .. "|r",
                colorCode(line.r, line.g, line.b) .. line.value .. "|r"))
        else
            right:SetText(line.value)
            right:SetTextColor(line.r, line.g, line.b)
        end
    end
end

-- The player's own item level and talents, read now.
local function ownEntry()
    local level
    if GetAverageItemLevel then
        local overall, equipped = GetAverageItemLevel()
        level = ns.IsNumber(equipped) and equipped or overall
    end
    return {
        itemLevel = ns.IsNumber(level) and level > 0 and floor(level) or nil,
        quality = ns.Inspect.UnitQuality("player"),
        tabs = ns.Talents.Tabs(),
    }
end

-- The server's answer for a player pointed at: drawn on GameTooltip while it still shows them.
local function onInspected(entry, guid)
    if not (module.enabled and entry and GameTooltip:IsShown()) then
        return
    end
    local unit = internal.Unit(GameTooltip)
    local shown = unit and UnitGUID(unit)
    if readable(shown) and shown == guid then
        if oldLines and oldLines.guid == guid then
            rewriteInspectLines(entry, oldLines.rows)
            oldLines = nil
        else
            addInspectLines(GameTooltip, entry)
        end
        GameTooltip:Show() -- sizes itself again for the new lines
    end
end

local function inspectLines(tooltip, unit)
    local isPlayer = UnitIsPlayer(unit)
    if not (readable(isPlayer) and isPlayer) then
        return
    end
    local isSelf = UnitIsUnit(unit, "player")
    if not readable(isSelf) then
        return
    end
    if isSelf then
        addInspectLines(tooltip, ownEntry())
        return
    end
    local guid = UnitGUID(unit)
    local entry = readable(guid) and guid and ns.Inspect.Get(guid)
    if not entry and tooltip == GameTooltip then
        entry = ns.Inspect.Request(unit, onInspected, module.db.inspectFar)
    end
    if entry then
        addInspectLines(tooltip, entry)
    elseif module.db.inspectLast and readable(guid) and guid then
        local last, age = ns.Inspect.Last(guid)
        if last then
            local rows = addInspectLines(tooltip, last, age)
            if tooltip == GameTooltip then
                oldLines = { guid = guid, rows = rows }
            end
        end
    end
end

-- Class and Side on One Row: a player's class line and the side line right after it go on one
-- row, class at the left and side at the right. Told from the tooltip's data as the game adds each
-- line, by the client's own class and side names, so it needs no unit; in combat, when the lines
-- can't be read, they stay as two.
local classPairs = setmetatable({}, { __mode = "k" }) -- unit tooltip data -> { class line, side line, token, side }
local NO_PAIR = {}
local sideDrawn = setmetatable({}, { __mode = "k" }) -- tooltip -> the side line just drawn at the right

local function classPair(data)
    local found = classPairs[data]
    if found then
        return found ~= NO_PAIR and found or nil
    end
    found = NO_PAIR
    local lines = readable(data.lines) and type(data.lines) == "table" and data.lines or {}
    for i = 2, #lines - 1 do
        local text, nextText = lineText(data, i), lineText(data, i + 1)
        local token = text and classToken(text)
        local side = nextText and (nextText == FACTION_ALLIANCE and "A" or nextText == FACTION_HORDE and "H")
        if token and side then
            found = { lines[i], lines[i + 1], token, side }
            break
        end
    end
    classPairs[data] = found
    return found ~= NO_PAIR and found or nil
end

local function onAnyLine(tooltip, line)
    if sideDrawn[tooltip] == line then
        sideDrawn[tooltip] = nil
        return true -- it's at the right of the class line
    end
    local db = module.db
    if not ((db.classSide or db.levelLine == "class" or db.sideIcon or db.hideClass)
        and tooltip.GetProcessingTooltipInfo) then
        return
    end
    local info = tooltip:GetProcessingTooltipInfo()
    local data = info and info.tooltipData
    local kind = data and data.type
    if not (readable(kind) and kind == Enum.TooltipDataType.Unit) then
        return
    end
    -- Level Line's class, now in the level line, Hide Class Line's class, and Side Icon by Name's
    -- side, now an icon.
    local layout = (db.levelLine == "class" or db.sideIcon or db.hideClass) and playerLayout(data)
    if layout then
        local lines = data.lines
        if (layout.class and lines[layout.class] == line and (db.hideClass or foldsClass(layout)))
            or (layout.side and lines[layout.side] == line and sideIcon(layout)) then
            return true
        end
    end
    -- With the side an icon by the name, the class keeps its row alone; with the class left out,
    -- the side keeps the game's own row.
    if not db.classSide or db.hideClass or (layout and layout.side and sideIcon(layout)) then
        return
    end
    local pair = classPair(data)
    if not (pair and pair[1] == line) then
        return
    end
    local r, g, b = 1, 1, 1
    local class = db.classColor and ns.Colors.ClassToken(pair[3])
    if class then
        r, g, b = class:GetRGB()
    end
    local r2, g2, b2 = 1, 1, 1
    if db.factionColor then
        local side = ns.Colors.Faction(pair[4])
        r2, g2, b2 = side.r, side.g, side.b
    end
    tooltip:AddDoubleLine(pair[1].leftText, pair[2].leftText, r, g, b, r2, g2, b2)
    sideDrawn[tooltip] = pair[2]
    return true
end

local function onUnit(tooltip, data)
    local unit = data and not internal.HiddenInCombat(tooltip) and internal.Unit(tooltip)
    if not unit then
        return
    end
    local db = module.db
    local lines = readable(data.lines) and type(data.lines) == "table"
    local nameText = lines and lineText(data, 1)
    if lines and db.title then
        nameText = addTitle(tooltip, data, unit)
    end
    local away = db.away and nameText and awayText(unit)
    local awayLine = away and leftLine(tooltip, 1)
    if awayLine then
        nameText = nameText .. " " .. away
        awayLine:SetText(nameText)
    end
    local layout = lines and playerLayout(data)
    -- Side Icon by Name: the side's emblem after the name, its line left out as it was added.
    local atlas = layout and sideIcon(layout)
    local nameLine = atlas and nameText and leftLine(tooltip, 1)
    if nameLine then
        nameLine:SetText(nameText .. " |A:" .. atlas .. ":0:0|a")
    end
    if db.nameColor ~= "off" then
        local ok, r, g, b = unitColor(unit, db.nameColor)
        local line = ok and leftLine(tooltip, 1)
        if line then
            line:SetTextColor(r, g, b)
        end
    end
    if db.border ~= "off" then
        local ok, r, g, b = unitColor(unit, db.border)
        if ok then
            internal.SetBorder(tooltip, r, g, b)
        end
    end
    if lines then
        local text = layout and levelLineText(layout)
        colorLevelLine(tooltip, data, unit, colorGuild(tooltip, data, unit),
            text and { index = layout.level, text = text } or nil)
        if db.factionColor then
            colorFaction(tooltip, data)
        end
    end
    if db.itemLevel or db.spec then
        inspectLines(tooltip, unit)
    end
    if db.target then
        addTarget(tooltip, unit)
    end
    if db.targetedBy then
        addTargetedBy(tooltip, unit)
    end
end

-- Friends list tooltips ----------------------------------------------------------------------

-- Forever's friends list is the Social window's (docs/forever-api.md), whose cards build a plain
-- GameTooltip with no tooltip data: the account name, then for a WoW character its name, "Level 17
-- Shaman", race, zone, and side (FriendsListSocialCardMixin:BuildTooltip, Gethe `forever` branch,
-- checked 2026-11-05). So it's recolored after it shows, finding Blizzard's lines by the text it
-- built from the card's own friend info. Battle.net friend info isn't secret.

-- The friend info of the Social window card that owns the tooltip, or nil for any other owner.
local function friendCardInfo(tooltip)
    local mixin = _G.FriendsListSocialCardMixin
    local owner = mixin and tooltip:GetOwner()
    if not (owner and owner.BuildTooltip == mixin.BuildTooltip) then
        return nil
    end
    local data = owner.elementData
    local info = data and data.accountInfo
    local game = info and info.gameAccountInfo
    if game and game.isOnline and ns.IsText(game.characterName, true) and ns.IsText(game.className, true)
        and ns.IsNumber(game.characterLevel) then
        return game
    end
end

-- The tooltip's line `i` and its text, when it's readable.
local function shownLine(tooltip, i)
    local line = leftLine(tooltip, i)
    local text = line and line:GetText()
    if ns.IsText(text) then
        return line, text
    end
end

local function onFriendTooltip(tooltip)
    local db = module.db
    local game = db.friends and friendCardInfo(tooltip)
    if not (game and FRIENDS_LEVEL_TEMPLATE) then
        return
    end
    local levelText = format(FRIENDS_LEVEL_TEMPLATE, game.characterLevel, game.className)
    for i = 2, tooltip:NumLines() do
        local line, text = shownLine(tooltip, i)
        if text == levelText then
            local class = ns.Colors.ClassToken(game.classFilename)
                or ns.Colors.ClassToken(ns.Players.ClassToken(game.className))
            local nameLine, nameText = shownLine(tooltip, i - 1)
            if class and db.nameColor ~= "off" and nameText and find(nameText, game.characterName, 1, true) then
                nameLine:SetTextColor(class:GetRGB())
            end
            -- A level against the player's means something only in this game.
            local color = db.levelColor and game.wowProjectID == WOW_PROJECT_ID and levelColor(game.characterLevel)
            local levelPattern = "%f[%d]" .. game.characterLevel .. "%f[%D]"
            if color then
                text = colorMatch(text, levelPattern, color.r, color.g, color.b)
            end
            if class and db.classColor then
                local r, g, b = class:GetRGB()
                text = colorMatch(text, nil, r, g, b, game.className)
            end
            line:SetText(text)
            -- Race and zone, then the side.
            local sideLine, side = shownLine(tooltip, i + 3)
            side = side and (side == FACTION_HORDE and "H" or side == FACTION_ALLIANCE and "A")
            if side and db.factionColor then
                local faction = ns.Colors.Faction(side)
                sideLine:SetTextColor(faction.r, faction.g, faction.b)
            end
            return
        end
    end
end

function module:OnEnable()
    self:TooltipPostCall(Enum.TooltipDataType.Unit, onUnit)
    -- Probe: every line of every tooltip, for a player's class line.
    if TooltipDataProcessor and TooltipDataProcessor.AllTypes then
        self:TooltipLinePreCall(TooltipDataProcessor.AllTypes, onAnyLine)
    end
    -- The friends list's tooltip has no tooltip data for a post call, so after it shows.
    self:Hook(GameTooltip, "Show", onFriendTooltip)
    self:HookScript(GameTooltip, "OnTooltipCleared", forgetOldLines)
end

function module:OnDisable()
    forgetOldLines()
    ns.Inspect.Prune()
end
