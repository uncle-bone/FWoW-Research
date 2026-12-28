-- Smart Buff: one macro that casts the buff your friendly target (or you, with no friendly
-- target) should get from you, at the best rank you know that they can take. Each class has its
-- own buffs in the order it prefers them, and some go only to those who use mana (Arcane
-- Intellect, Blessing of Wisdom) or only to those who don't (Blessing of Might); for yourself,
-- a Paladin's or Druid's talent tree decides. With every buff that suits them on, they get one they
-- may not use, but never one that would replace one of yours. A buff they already have, from
-- anyone, is skipped unless it's about to run out or is someone else's lower rank, and so is one
-- whose stronger version they have (a Greater Blessing, Prayer of Fortitude, Arcane Brilliance,
-- Gift of the Wild). A Blessing is skipped when they have one of yours already, since each
-- Paladin's Blessings replace each other. When they can't get anything from you, it buffs you
-- instead; with nothing left for either, its buttons show a red X over your class's buff. When it
-- buffs you or your group, a buff only worth casting on a tank (Thorns) goes only on whom Tank
-- Buffs says, by default those marked a tank (their role, or a raid's main tank), or you when
-- nobody is. A friendly target you chose gets it whatever that says. A friendly target that isn't
-- a player (an NPC, or anyone's pet) counts as no target, unless Buff NPCs and Pets is on.
--
-- Buff on Mouseover adds a first clause for the unit under the mouse, out of combat only. The
-- Reminder Button keeps the ordinary choice: moving the mouse onto it leaves the unit behind.
-- The macro is rewritten out of combat whenever the target, an aura, a rank, or the talents
-- change. In combat it can't be, and auras can't be read either: a new target there gets what the
-- macro last held, and when that's the wrong buff for them, the buttons show a warning and the
-- game's red error text says so. The same for an NPC targeted there while the macro holds a buff
-- for your last target: no macro condition tells a player from an NPC, so it gets that buff.
--
-- With Buff Your Group on, the macro's fallback isn't only you: it's whoever in your party or raid
-- Group.lua picks, you first, among those alive, in sight, and in range of the buff, whose
-- auras can be read. Group Buffs there casts a buff's group version when enough of them would get
-- it. Range changes with no event, so the group is looked at again every few seconds out of combat.
-- The Reminder Button shows what a press would cast now and on whom, and casts it when clicked: a
-- secure button whose attributes change only out of combat, under a frame the game itself hides in
-- combat, so it never shows a stale buff there (but for a rage buff, below). With Background on, it sits in a box whose border
-- is the player frame's thin bronze rim or a tooltip's, as Border, Border Style, and Border Size
-- say, at Background Opacity (Frames.StyledBox). A right click on it hides the buff it shows, for everyone, for Dismiss For's
-- minutes. The macro and key also skip hidden items, but keep casting hidden spells.
-- Only the left button casts (its `*type2` is the no-op "").
--
-- With Summon Your Pet on, a Hunter or Warlock whose pet isn't out gets the spell that brings it
-- back as the macro's fallback, before their own buffs and the group's (Pet.lua's rules):
-- the game lets only the player's press cast it. What's learned of the pet is kept for each
-- character: the demon summoned last, whether a Hunter has a pet (seen out, or the stables say so,
-- until it's abandoned or the game says there's none to call), and a dismiss on purpose (Dismiss
-- Pet, or the pet frame's Dismiss), which holds until the pet is out again. A Hunter's pet is known
-- dead from the game's own error when Call Pet fails, or when it reads dead while still out.
--
-- With Recast In Combat on, a macro with nothing to cast still holds, behind [combat], your buff
-- that runs out or is used up mid-fight (Battle Shout, Lightning Shield, Inner Fire), so a press in
-- combat casts it again (Combat.lua's rule). Out of combat that clause does nothing.
--
-- A buff paid for with rage (Battle Shout: Data/Buffs.lua's `power`) is never offered out of
-- combat, where you have no rage to pay with. In combat the macro always holds it, behind
-- [combat,@player] (Combat.lua's rule), Recast In Combat or not: each class has about one
-- such buff, and the macro can't change once the fight has begun. The Reminder Button holds it
-- there too: its frame's visibility is a state driver set out of combat ("[combat] show"), and in
-- combat, where a secure button can't be shown or hidden, only its face's alpha changes. It's
-- unseen (alpha 0) while the buff is up, lit once it's gone (not at Recast At: a recast with time
-- left would spend rage for nothing), and while lit, dimmed while you're short of its rage
-- (UnitPowerPercent through a step curve, since your power can be secret). The game withholds your
-- auras from addons in combat, so whether it's up is kept as a record, as a buff reminder has to:
-- its end as read before the fight (and again as it begins), started again by your cast of it for
-- its length (the aura's as last read, else Data/Buffs.lua's `length`), and ended by the clock or
-- by UNIT_AURA's removed aura instance IDs naming the instance seen (read, or the one aura added
-- as you cast it). A read of the aura in combat is believed only where the client says it isn't
-- withheld (ns.AuraMaybeSecret): elsewhere, finding nothing says nothing. A buff that's right-
-- clicked off, or runs out mid-fight, shows it again. No macro condition reads power or auras, so
-- a press short of rage gets the game's own error, and a press while it's unseen casts it again.
--
-- With Sleeping Bag on, once nobody needs a buff from you, the macro unrolls your sleeping bag while
-- you're leveling without its Well-Rested bonus. With Elixirs and Stones on, after that it drinks the best elixir
-- in your bags that raises something none of yours does now, then puts the best sharpening stone
-- or weightstone on a weapon without a temporary buff (a second line, `/use [nocombat] 16`, puts
-- it on). With Food Buff on, after those it eats the best food in your bags that makes you Well
-- Fed while you aren't (Items.lua says when). Each is one `[nocombat] item:ID` clause after
-- the buffs, and none is offered while you eat or rest in the bag, which it would end. The Reminder
-- Button shows it too, never in combat. Face.lua has what the button's own options add.
-- With Campfire Buffs on, the button, not the macro, shows a camp's buff last of all while you don't
-- have it: a reminder to sit at a campfire, which a click does nothing for (Items.lua).
--
-- The game withholds auras for longer than the lockdown: out of combat through a boss fight around
-- you or a battleground, and, going by a player's report, from just before any fight to just after
-- it (docs/forever-api.md). A buff that can't be read isn't a missing one. As a fight begins or ends, the macro and the button wait until auras read
-- (fightState.near). Otherwise the macro still holds a buff for a press, as you may lack it, but
-- the button, which says that you do, shows only a missing pet.
local _, ns = ...

local ipairs, pairs, format, huge = ipairs, pairs, string.format, math.huge
local sort, concat, unpack = table.sort, table.concat, unpack
local tonumber, tostring, min, max, floor = tonumber, tostring, math.min, math.max, math.floor
local UnitClass, UnitLevel, UnitExists, UnitCanAssist = UnitClass, UnitLevel, UnitExists, UnitCanAssist
local UnitIsDeadOrGhost, UnitIsUnit, InCombatLockdown = UnitIsDeadOrGhost, UnitIsUnit, InCombatLockdown
local UnitName, CreateFrame, UnitIsPlayer = UnitName, CreateFrame, UnitIsPlayer
local GetTime, C_Spell = GetTime, C_Spell
local GetBindingText = GetBindingText
local UnitPowerType, Enum = UnitPowerType, Enum
local IsInGroup, IsInRaid, GetNumGroupMembers = IsInGroup, IsInRaid, GetNumGroupMembers
local UnitIsConnected, UnitIsVisible = UnitIsConnected, UnitIsVisible
local RegisterStateDriver, UIParent, GameTooltip = RegisterStateDriver, UIParent, GameTooltip
local UnitGroupRolesAssigned, GetPartyAssignment = UnitGroupRolesAssigned, GetPartyAssignment
local GREEN_FONT_COLOR = GREEN_FONT_COLOR
local IsMounted, UnitOnTaxi, UnitInVehicle, UnitIsDead = IsMounted, UnitOnTaxi, UnitInVehicle, UnitIsDead
local C_StableInfo, pcall, type = C_StableInfo, pcall, type
local C_Item, UnitPower, UnitPowerMax, UnitPowerPercent = C_Item, UnitPower, UnitPowerMax, UnitPowerPercent

local L = ns.L
local Frames, Spellbook, Talents = ns.Frames, ns.Spellbook, ns.Talents
local readable, isTrue = ns.IsReadable, ns.IsTrue

local module = ns.NewModule("SmartBuff", L.SMARTBUFF_DESC, {
    enabled = false,
    smartBuffKeyOnly = false,
    smartBuffRecast = 50, -- percent of a buff's full length left below which it counts as missing
    smartBuffMouseover = false, -- follow the game's mouseover setting on a macro key press
    smartBuffNPCs = false, -- a targeted NPC or pet is buffed, not skipped
    smartBuffTanks = "tanksOrYou", -- who gets a buff only worth casting on a tank (Thorns)
    smartBuffPet = false, --a Hunter's or Warlock's missing pet is brought back first
    -- What's learned of the pet, for each character: { demon = the summon cast last, hasPet =
    -- a Hunter has one (true, false, or nil unknown), dismissed = dismissed on purpose }.
    smartBuffPetState = {},
    smartBuffCombat = false, -- with nothing missing, a press in combat recasts a buff that drops mid-fight
    smartBuffElixirs = false, -- after the buffs, drink elixirs and put stones on your weapons
    smartBuffFood = false, -- after the buffs, eat food that makes you Well Fed
    smartBuffFoodLeveling = true, -- only below the level cap
    smartBuffBag = false, -- after that, unroll your sleeping bag while leveling
    smartBuffBagStacks = false, -- until Well-Rested has all 3 stacks, not only while it's missing
    smartBuffGroup = false, -- the fallback buffs your party or raid too, not only you
    smartBuffWide = true, -- a buff's group version when enough in the group would get it
    smartBuffWideMin = 3, -- how many
    smartBuffReminder = false, -- a button showing what the macro casts next
    smartBuffReminderWhen = "always", -- or "group" / "solo": when the button may show
    smartBuffCampfire = false, -- last, a campfire's buff you don't have, out in the world
    smartBuffCampfireLeveling = false, -- only below the level cap
    smartBuffHideMoving = false, -- hidden while you move with an item or a campfire's buff on it
    smartBuffHideResting = false, -- in cities and inns
    smartBuffHideMounted = false, -- mounted, on a flight, or in a vehicle
    smartBuffFeedback = false, -- its cooldown, and a pressed look
    smartBuffTextWidth = 210, -- px its text is cut off at; 210 (Face.FULL) never
    smartBuffBackground = true, -- the button in a tooltip's box
    smartBuffBorder = true, -- that box's thin border
    smartBuffBorderStyle = "hud", -- the player frame's bronze rim, or "tooltip"
    smartBuffBorderSize = 100, -- percent: that border's thickness, the art's own at 100
    smartBuffOpacity = 80, -- percent: that box's background, TooltipBorderedFrameTemplate's own 80%
    smartBuffKey = true, -- the macro's key on the button's icon
    smartBuffIconStyle = "action", -- how that icon is drawn (Lib/IconStyle.lua)
    smartBuffGlow = "none", -- a glow on it while the button shows
    smartBuffOutline = "global", -- its text: ns.Fonts.GLOBAL, Text Style's, else the game font's own
    smartBuffSmooth = "global", -- Slug text on top of the outline: ns.Fonts.GLOBAL, "on", or "off"
    smartBuffDismiss = 5, -- minutes a right click hides the button's buff for
    smartBuffX = 0, -- the Reminder Button's offset from the center of the screen
    smartBuffY = -180,
    smartBuffScale = 100, -- percent
})

module.title = L.SMARTBUFF_TITLE
module.group = "character"
module.presets = { developer = { enabled = true } }
module.added = "1.0.0-beta.1"
module.perCharacter = { smartBuffPetState = true } -- another character's pet isn't yours
module.internal = { TEXT_FULL = 210 } -- Text Width's last step (Face.lua)
local internal = module.internal
local macros = ns.Macros.New(module)

-- Layout 55: a part of Macros up to 1.10.0 and in 2.0.0's test builds, with its settings under the
-- names they had there.
do
    local KEYS = {}
    for key in pairs(module.defaults) do
        if key ~= "enabled" then
            KEYS[#KEYS + 1] = key
            ns.Store.OptionMoved("Macros", key, "SmartBuff", key)
        end
    end
    ns.Store.MovePart(55, { from = "Macros", to = "SmartBuff", was = "smartBuff", keys = KEYS, lead = true,
        fromDefault = false, fromPresets = { developer = true } })
    ns.Store.OptionMoved("Macros", "smartBuff", "SmartBuff", "enabled")
    ns.MigrateCharacter(55, function(char)
        ns.Store.MoveCharacterData(char, "Macros", "SmartBuff", { "smartBuffPetState" })
    end)
end

local DISMISS_RELOAD = 31 -- Dismiss For's last step: hidden until the reload, not for 31 minutes

local function playersText(value)
    return format(ns.Text.Plural(L.SMARTBUFF_WIDE_MIN_FORMAT, value), value)
end

local givesOthers -- also used by the macro, below

-- Whether your class has a buff only worth casting on a tank, so Tank Buffs means something.
local function hasTankBuffs()
    local _, class = UnitClass("player")
    for _, entry in ipairs(readable(class) and ns.Data.smartBuffs[class] or {}) do
        if entry.tanks then
            return true
        end
    end
    return false
end

-- Whether your class has a pet Summon Your Pet brings back.
local function hasPetClass()
    local _, class = UnitClass("player")
    return readable(class) and ns.Data.smartBuffPets[class] ~= nil or false
end

-- Whether your class has a buff that runs out mid-fight, so Recast In Combat means something.
local function hasCombatBuffs()
    local _, class = UnitClass("player")
    for _, entry in ipairs(readable(class) and ns.Data.smartBuffs[class] or {}) do
        if entry.combat then
            return true
        end
    end
    return false
end

-- Whether your class has a buff paid for with a power that only builds in combat (Battle Shout).
local function hasPowerBuffs()
    local _, class = UnitClass("player")
    for _, entry in ipairs(readable(class) and ns.Data.smartBuffs[class] or {}) do
        if entry.power then
            return true
        end
    end
    return false
end

module.notice = {
    -- Such a buff waits for combat, and the button can only dim there: said where a Warrior sees it.
    {
        text = L.SMARTBUFF_RAGE_NOTICE,
        description = L.SMARTBUFF_RAGE_NOTICE_DESC,
        shown = hasPowerBuffs,
    },
    ns.Macros.Notice(),
}

-- Buff on Mouseover follows the game's own Mouseover Cast: while that's off, a press goes on to
-- you, or to the sleeping bag, whoever is under the mouse. Said under the option, with a button.
do
    local notice = ns.CVars.OffNotice(module, "enableMouseoverCast", L.SMARTBUFF_MOUSEOVER_OFF,
        L.SMARTBUFF_MOUSEOVER_OFF_DESC)
    local isOff = notice.shown
    notice.option = "smartBuffMouseover"
    notice.shown = function()
        return module.db.smartBuffMouseover and givesOthers() and isOff()
    end
    module.notice[3] = notice
end

module.options = ns.Options({
    {
        key = "smartBuffKeyOnly", name = L.SMARTBUFF_KEY_ONLY,
        description = L.SMARTBUFF_KEY_ONLY_DESC, prepare = true, added = "2.0.0",
    },
    {
        key = "smartBuffRecast", name = L.SMARTBUFF_RECAST,
        description = L.SMARTBUFF_RECAST_DESC,
        min = 0, max = 90, step = 5,
        format = function(value) return L.SMARTBUFF_RECAST_FORMAT:format(value) end,
    },
    {
        key = "smartBuffMouseover", name = L.SMARTBUFF_MOUSEOVER,
        description = L.SMARTBUFF_MOUSEOVER_DESC, added = "2.0.0",
        available = function() return givesOthers() end, needs = L.SETTINGS_NEEDS_CLASS,
    },
    {
        key = "smartBuffNPCs", name = L.SMARTBUFF_NPCS,
        description = L.SMARTBUFF_NPCS_DESC, added = "1.10.0",
    },
    {
        key = "smartBuffTanks", name = L.SMARTBUFF_TANKS,
        description = L.SMARTBUFF_TANKS_DESC, available = hasTankBuffs, needs = L.SETTINGS_NEEDS_CLASS,
        added = "1.10.0",
        choices = {
            { "tanksOrYou", L.SMARTBUFF_TANKS_OR_YOU },
            { "tanksAndYou", L.SMARTBUFF_TANKS_AND_YOU },
            { "you", L.SMARTBUFF_TANKS_YOU },
            { "everyone", L.SMARTBUFF_TANKS_EVERYONE },
        },
    },
    {
        key = "smartBuffPet", name = L.SMARTBUFF_PET,
        description = L.SMARTBUFF_PET_DESC, available = hasPetClass, needs = L.SETTINGS_NEEDS_CLASS,
        added = "2.0.0",
    },
    {
        key = "smartBuffCombat", name = L.SMARTBUFF_COMBAT,
        description = L.SMARTBUFF_COMBAT_DESC, available = hasCombatBuffs, needs = L.SETTINGS_NEEDS_CLASS,
        added = "2.0.0",
    },
    -- After the buffs: the macro uses the sleeping bag first, then elixirs and stones, then food.
    {
        key = "smartBuffElixirs", name = L.SMARTBUFF_ELIXIRS,
        description = L.SMARTBUFF_ELIXIRS_DESC, added = "2.0.0",
    },
    {
        key = "smartBuffFood", name = L.SMARTBUFF_FOOD, description = L.SMARTBUFF_FOOD_DESC,
        added = "2.0.0",
    },
    {
        key = "smartBuffFoodLeveling", name = L.SMARTBUFF_FOOD_LEVELING,
        description = L.SMARTBUFF_FOOD_LEVELING_DESC, requires = "smartBuffFood", added = "2.0.0",
    },
    {
        key = "smartBuffBag", name = L.SMARTBUFF_BAG, description = L.SMARTBUFF_BAG_DESC,
        added = "2.0.0",
    },
    {
        key = "smartBuffBagStacks", name = L.SMARTBUFF_BAG_STACKS,
        description = L.SMARTBUFF_BAG_STACKS_DESC, requires = "smartBuffBag", added = "2.0.0",
    },
    -- Who the macro buffs besides a target, under a Group subsection (a part's section is a
    -- subsection).
    {
        key = "smartBuffGroup", name = L.SMARTBUFF_GROUP,
        description = L.SMARTBUFF_GROUP_DESC, section = L.SMARTBUFF_SECTION_GROUP,
        added = "1.10.0",
    },
    {
        key = "smartBuffWide", name = L.SMARTBUFF_WIDE,
        description = L.SMARTBUFF_WIDE_DESC, requires = "smartBuffGroup",
        slider = "smartBuffWideMin", section = L.SMARTBUFF_SECTION_GROUP, added = "1.10.0",
    },
    {
        key = "smartBuffWideMin", name = L.SMARTBUFF_WIDE_MIN,
        description = L.SMARTBUFF_WIDE_MIN_DESC, requires = "smartBuffWide",
        min = 2, max = 10, step = 1, format = playersText, section = L.SMARTBUFF_SECTION_GROUP,
        added = "1.10.0",
    },
    -- The Reminder Button: its checkbox heads its own subsection, named as the checkbox is.
    {
        key = "smartBuffReminder", name = L.SMARTBUFF_REMINDER,
        description = L.SMARTBUFF_REMINDER_DESC, section = L.SMARTBUFF_REMINDER,
        added = "1.10.0",
    },
    {
        key = "smartBuffReminderWhen", name = L.SMARTBUFF_REMINDER_WHEN,
        description = L.SMARTBUFF_REMINDER_WHEN_DESC, requires = "smartBuffReminder",
        section = L.SMARTBUFF_REMINDER, added = "2.0.0",
        choices = {
            { "always", L.SMARTBUFF_REMINDER_ALWAYS },
            { "group", L.SMARTBUFF_REMINDER_GROUP },
            { "solo", L.SMARTBUFF_REMINDER_SOLO },
        },
    },
    {
        key = "smartBuffCampfire", name = L.SMARTBUFF_CAMPFIRE,
        description = L.SMARTBUFF_CAMPFIRE_DESC, requires = "smartBuffReminder",
        section = L.SMARTBUFF_REMINDER, added = "2.0.0",
    },
    {
        key = "smartBuffCampfireLeveling", name = L.SMARTBUFF_CAMPFIRE_LEVELING,
        description = L.SMARTBUFF_CAMPFIRE_LEVELING_DESC, requires = "smartBuffCampfire",
        section = L.SMARTBUFF_REMINDER, added = "2.0.0",
    },
    {
        key = "smartBuffHideMoving", name = L.SMARTBUFF_HIDE_MOVING,
        description = L.SMARTBUFF_HIDE_MOVING_DESC, requires = "smartBuffReminder",
        section = L.SMARTBUFF_REMINDER, added = "2.0.0",
    },
    {
        key = "smartBuffHideResting", name = L.SMARTBUFF_HIDE_RESTING,
        description = L.SMARTBUFF_HIDE_RESTING_DESC, requires = "smartBuffReminder",
        section = L.SMARTBUFF_REMINDER, added = "2.0.0",
    },
    {
        key = "smartBuffHideMounted", name = L.SMARTBUFF_HIDE_MOUNTED,
        description = L.SMARTBUFF_HIDE_MOUNTED_DESC, requires = "smartBuffReminder",
        section = L.SMARTBUFF_REMINDER, added = "2.0.0",
    },
    {
        key = "smartBuffFeedback", name = L.SMARTBUFF_FEEDBACK,
        description = L.SMARTBUFF_FEEDBACK_DESC, requires = "smartBuffReminder",
        section = L.SMARTBUFF_REMINDER, added = "2.0.0",
    },
    {
        key = "smartBuffKey", name = L.SMARTBUFF_KEY,
        description = L.SMARTBUFF_KEY_DESC, requires = "smartBuffReminder",
        section = L.SMARTBUFF_REMINDER, added = "1.10.0",
    },
    {
        key = "smartBuffDismiss", name = L.SMARTBUFF_DISMISS,
        description = L.SMARTBUFF_DISMISS_DESC, requires = "smartBuffReminder",
        -- One step past 30 minutes: until the reload, as long as the session lasts.
        min = 1, max = DISMISS_RELOAD, step = 1, section = L.SMARTBUFF_REMINDER,
        format = function(minutes)
            return minutes >= DISMISS_RELOAD and L.SMARTBUFF_DISMISS_RELOAD or ns.Text.Minutes(minutes)
        end,
        added = "1.10.0", changed = "2.0.0",
    },
    -- The Reminder Button's frame, last under its own Frame header: its scale (Edit Mode's
    -- slider too), its icon's look, and its box.
    ns.EditMode.ScaleOption("smartBuffScale", { requires = "smartBuffReminder", section = L.EDITMODE_SECTION }),
    {
        key = "smartBuffTextWidth", name = L.SMARTBUFF_TEXT_WIDTH,
        description = L.SMARTBUFF_TEXT_WIDTH_DESC, requires = "smartBuffReminder",
        min = 60, max = internal.TEXT_FULL, step = 10, section = L.EDITMODE_SECTION, added = "2.0.0",
        format = function(width)
            return width >= internal.TEXT_FULL and L.SMARTBUFF_TEXT_WIDTH_FULL
                or format(L.ICONMARK_PIXELS, width)
        end,
    },
    ns.Fonts.TextOptions("smartBuff", {
        requires = "smartBuffReminder", section = L.EDITMODE_SECTION, added = "2.0.0",
    }),
    ns.IconStyle.StyleOption("smartBuffIconStyle", {
        requires = "smartBuffReminder", section = L.EDITMODE_SECTION, added = "2.0.0",
    }),
    ns.IconStyle.GlowOption("smartBuffGlow", {
        requires = "smartBuffReminder", section = L.EDITMODE_SECTION, added = "2.0.0",
    }),
    {
        key = "smartBuffBackground", name = L.SMARTBUFF_BACKGROUND,
        description = L.SMARTBUFF_BACKGROUND_DESC, requires = "smartBuffReminder",
        section = L.EDITMODE_SECTION, added = "1.10.0",
    },
    Frames.BoxOptions("smartBuff", {
        requires = "smartBuffBackground", section = L.EDITMODE_SECTION, added = "1.10.0",
        style = { added = "2.0.0" },
        background = { key = "smartBuffOpacity" }, -- 1.10.0's key
    }),
})

local NAME = L.SMARTBUFF_MACRO -- the macro's name, at most 16 letters
local BUTTON_NAME = "ForeverPlusPlusSmartBuffButton" -- a global name, since /click needs one

-- What 1.0.0 to 1.10.0 wrote: a click on our button, then at most one /cast on the target, you, or
-- a group member (their body function).
do
    local CLICK = "\n/click " .. BUTTON_NAME
    local CAST = "[^%[%];\n]+"
    ns.Macros.Shipped(NAME, function(text)
        if text:match("^#showtooltip" .. CLICK .. "$") or text:match("^#showtooltip " .. CAST .. CLICK .. "$") then
            return true
        end
        local cast = text:match("^#showtooltip" .. CLICK .. "\n/cast ([^\n]+)$")
        if not cast then
            return false
        end
        local rest = cast:match("^%[@target,help,nodead%] " .. CAST .. "$") and ""
            or cast:match("^%[@target,help,nodead%] " .. CAST .. "; (.+)$") or cast
        local unit = rest:match("^%[@(%a+%d*)%] " .. CAST .. "$")
        return rest == "" or unit == "player" or unit ~= nil and unit:match("^party%d$") ~= nil
            or unit ~= nil and unit:match("^raid%d%d?$") ~= nil
    end)
end
local DELAY = 0.1 -- seconds to wait for a burst of changes to settle
local GROUP_DELAY = 0.5 -- the same for the group's auras, which a raid changes often
local RANGE_RECHECK = 2 -- seconds between looks at who in the group is in range, out of combat
local ICON_SIZE = 28
local PAD = 7 -- between the Reminder Button's edge and its icon, inside the box's border
local GAP = 8 -- between the icon and the text
local SAMPLE_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

-- Each class's buffs, the one it prefers first, with `who` can get each, its `group`, and the
-- `stronger` buffs that count as having it. Kept by hand in Data/Buffs.lua, which explains them.
local BUFFS = ns.Data.smartBuffs

-- Every buff's spell ID, made a set only so Self Test checks the client still has them.
do
    local spells = {}
    for _, list in pairs(BUFFS) do
        for _, entry in ipairs(list) do
            spells[entry.id] = entry.name
        end
    end
    for id, name in pairs(ns.Data.smartBuffStronger) do
        spells[id] = name
    end
    for id, name in pairs(ns.Data.smartBuffPetNames) do
        spells[id] = name
    end
    ns.GameData.New("smartBuffSpells", spells, { kind = "spell", label = L.SMARTBUFF_TITLE })
end

-- The level of buffs the game doesn't give a learned level for (Data/Buffs.lua). A buff can go on
-- someone up to 10 levels below it.
local LEVELS = ns.GameData.New("smartBuffLevels", ns.Data.smartBuffLevels,
    { kind = "spell", label = L.SMARTBUFF_TITLE })

-- Classes that don't use mana; anyone else gets the mana buffs.
local PHYSICAL = { WARRIOR = true, ROGUE = true }
-- For yourself, the talent trees that make a hybrid physical, and what an untalented one is.
local OWN_TREES = {
    PALADIN = { physical = { [2] = true, [3] = true }, untalented = "physical" },
    DRUID = { physical = { [2] = true }, untalented = "mana" },
}

local playerClass
local ranks -- spell name -> its known ranks (Lib/Spellbook.lua), or nil until read
local incomplete = false
-- What the macro holds: { target = the target's single cast or false, self = the fallback's cast
-- or false, selfUnit = whom the fallback buffs }.
local written
local lastBody -- the text refresh last wrote, so our own edit's UPDATE_MACROS is let pass

do
    local KEY_BUTTON = "ForeverPlusPlusSmartBuffKeyButton"
    local BINDING = "CLICK " .. KEY_BUTTON .. ":LeftButton"
    _G["BINDING_NAME_" .. BINDING] = L.SMARTBUFF_TITLE
    module.keys = { {
        binding = BINDING, name = L.SMARTBUFF_TITLE,
        available = function() return module.db.smartBuffKeyOnly and true or false end, -- its button is made then
        needs = format(L.SETTINGS_KEY_NEEDS, L.SMARTBUFF_KEY_ONLY),
    } }
    internal.buffBinding = BINDING
    local keyButton

    -- Key Only keeps the same /click feedback, conditional /cast and weapon /use in memory.
    -- Forever's SecureActionButton_OnClick picks one edge according to ActionButtonUseKeyDown.
    -- Only refresh calls this, out of combat. Never touch a saved macro in this mode.
    ---@param text string
    ---@return boolean
    function internal.WriteBuff(text)
        if not module.db.smartBuffKeyOnly then
            return macros.Write(NAME, text)
        end
        if not keyButton then
            keyButton = CreateFrame("Button", KEY_BUTTON, UIParent, "SecureActionButtonTemplate")
            keyButton:Hide() -- like Quick Disenchant, only the binding clicks it
            keyButton:RegisterForClicks("AnyUp", "AnyDown")
            keyButton:SetAttribute("type", "macro")
        end
        if lastBody ~= text then
            keyButton:SetAttribute("macrotext", text)
        end
        return true
    end

    -- Run even when the part has stopped listening for events. A later profile may already
    -- have armed the key again by the time combat ends.
    function internal.ClearBuffKey()
        if keyButton and not (module.enabled and module.db.smartBuffKeyOnly) then
            keyButton:SetAttribute("macrotext", nil)
        end
    end
end

local checkTimer = Frames.Timer(module)
-- With Buff Your Group: `kept`, what each member should get as last worked out from their auras
-- (groupReads.look), `readAt`, when that began (nil with nothing kept), and `timer`, the next full read.
-- One table, as this file is at Lua's 200 locals.
local groupReads = { kept = {}, timer = Frames.Timer(module) }
local button -- ours, clicked by the macro (explain)
-- What the Reminder Button shows and casts: what a press casts now, { cast, unit, id, buff }, or
-- the next one that isn't hidden, or food or the sleeping bag, { item, unit, id, buff }, or a
-- campfire's buff, { unit, id, buff }, which it only shows; nil with nothing to show.
local shown
-- What it shows in combat: combatChoice's rage buff, { cast, name, id, unit, power, ends, length,
-- instance, spells, cost, share, castAt, hidden }, or nil. Set out of combat, like everything else
-- about the secure button; in combat only what's known of the buff (`ends`, `length`, `instance`,
-- `castAt`) and whether the face is unseen (`hidden`) change.
local fightShown
-- For the fight: `on` from PLAYER_REGEN_DISABLED to PLAYER_REGEN_ENABLED (InCombatLockdown is still
-- false while the first fires, so it alone would miss the fight's start); `lengths`, a buff's full
-- length in seconds by its name, as last read on you out of combat, for what a cast of it in combat
-- lasts when its aura can't be read there; and `curves`, a step curve for each rage cost, by its
-- share of the most in hundredths.
local fightState = { on = false, lengths = {}, curves = {} }

local function inFight()
    return fightState.on or InCombatLockdown() and true or false
end

-- Whether a fight is about to begin or has just ended: the game's rules for addons in combat hold,
-- auras withheld with them, though the lockdown doesn't yet or any more.
function fightState.near()
    local kind = Enum and Enum.AddOnRestrictionType and Enum.AddOnRestrictionType.Combat
    local active = C_RestrictedActions and C_RestrictedActions.IsAddOnRestrictionActive
    return kind ~= nil and active ~= nil and isTrue(active(kind)) and not ns.AurasReadable()
end

local function classOf(unit)
    local _, class = UnitClass(unit)
    return readable(class) and class or nil
end

-- Whether the unit is a player: false for an NPC or a pet, nil when it's secret.
local function isPlayer(unit)
    local player = UnitIsPlayer(unit)
    if not readable(player) then
        return nil
    end
    return player and true or false
end

local function nameOf(id)
    local name = C_Spell.GetSpellName(id)
    return ns.IsText(name, true) and name or nil
end

local function spellName(entry)
    return nameOf(entry.id)
end

-- Whether the class has buffs for others. Settings can ask before the module has been enabled.
function givesOthers()
    local class = playerClass or classOf("player")
    for _, entry in ipairs(BUFFS[class] or {}) do
        if entry.who ~= "self" then
            return true
        end
    end
    return false
end

-- Whether the unit uses mana, by its class.
local function usesMana(unit, isSelf)
    local class = isSelf and playerClass or classOf(unit)
    if class then
        return not PHYSICAL[class]
    end
    -- A class we can't read (secret, mostly in combat): its power type, and no mana buffs without it.
    local mana = Enum and Enum.PowerType and Enum.PowerType.Mana or 0
    local power = UnitPowerType(unit)
    return readable(power) and power == mana or false
end

-- "physical" or "mana": what kind of buffs the unit wants. For yourself as a hybrid, your talents.
local function kindOf(unit, isSelf)
    local trees = isSelf and OWN_TREES[playerClass]
    if trees then
        local tab, total = Talents.Dominant()
        if not tab or total == 0 then
            return trees.untalented
        end
        return trees.physical[tab.index] and "physical" or "mana"
    end
    return usesMana(unit, isSelf) and "mana" or "physical"
end

local function fits(entry, kind, isSelf)
    if entry.who == "self" then
        return isSelf
    end
    return entry.who == "any" or entry.who == kind
end

-- The group's unit tokens but yours, in the order the game lists them.
local function groupUnits()
    local list = {}
    if IsInRaid() then
        local count = GetNumGroupMembers()
        count = readable(count) and tonumber(count) or 0
        for i = 1, count do
            list[#list + 1] = "raid" .. i
        end
    elseif IsInGroup() then
        for i = 1, 4 do
            list[#list + 1] = "party" .. i
        end
    end
    local units = {}
    for _, unit in ipairs(list) do
        -- Identity can be secret; unknown counts as you, and is skipped. Only players: an NPC
        -- the game puts in the group (an escort) is never buffed by itself.
        if isTrue(UnitExists(unit)) and not ns.IsTrueOrSecret(UnitIsUnit(unit, "player"))
            and isPlayer(unit) ~= false then
            units[#units + 1] = unit
        end
    end
    return units
end

-- Whether the unit is marked a tank: the Tank role (Set Role in a group member's menu, or the
-- group finder's), or a raid's Main Tank. Both are secret where unit identity is (an instance, in
-- combat): unknown isn't a tank. Most groups mark nobody (docs/forever-api.md).
local function isTank(unit)
    local role = UnitGroupRolesAssigned and UnitGroupRolesAssigned(unit)
    if readable(role) and role == "TANK" then
        return true
    end
    return GetPartyAssignment and IsInRaid() and isTrue(GetPartyAssignment("MAINTANK", unit)) or false
end

-- Whether anyone in your group, you too, is marked a tank. Read once a frame (GetTime holds still
-- within one), since a raid's refresh asks for every member.
local tankStamp, tankAny
local function anyTank()
    local now = GetTime()
    if tankStamp ~= now then
        tankStamp, tankAny = now, false
        if IsInGroup() then
            tankAny = isTank("player")
            if not tankAny then
                for _, unit in ipairs(groupUnits()) do
                    if isTank(unit) then
                        tankAny = true
                        break
                    end
                end
            end
        end
    end
    return tankAny
end

-- Whether the entry goes on the unit at all: a buff only worth casting on a tank goes on whom Tank
-- Buffs says (Group.lua's rule); any other, on anyone. Tank Buffs is for you and for the
-- group the macro buffs by itself: a friendly target is the player's own choice, and gets it as it
-- always has.
local function forUnit(entry, unit, isSelf)
    if not entry.tanks or unit == "target" or unit == "mouseover" then
        return true
    end
    return internal.TankBuffFor(module.db.smartBuffTanks, isSelf, isTank(isSelf and "player" or unit),
        anyTank())
end

-- The unit's buffs by name: { mine = cast by you, left = seconds left or huge, length = its full
-- length or 0, rank = its rank or nil, instance = its aura instance ID or nil }. Nil while auras
-- can't be read (in combat, mostly), so nothing counts as there.
local function aurasOf(unit)
    if not ns.AurasReadable() then
        return nil
    end
    local found, now = {}, GetTime()
    local listed = ns.EachAura(unit, "HELPFUL", function(aura)
        local name, expires, source = aura.name, aura.expirationTime, aura.sourceUnit
        if ns.IsText(name, true) then
            local left = readable(expires) and tonumber(expires) or 0
            local length = readable(aura.duration) and tonumber(aura.duration) or 0
            local id = aura.spellId
            found[name] = {
                rank = readable(id) and id and Spellbook.Rank(id) or nil,
                -- Only your own cast: isFromPlayerOrPlayerPet is true for any player's, not just yours.
                mine = ns.IsText(source, true) and isTrue(UnitIsUnit(source, "player")),
                left = left > 0 and left - now or huge,
                length = length,
                instance = ns.IsNumber(aura.auraInstanceID) and aura.auraInstanceID or nil,
            }
        end
    end)
    return listed and found or nil
end

-- The level a rank is learned at, or nil when neither the game nor LEVELS says.
local function spellLevel(id)
    local learned = Spellbook.LevelLearned(id)
    if learned and learned > 0 then
        return learned
    end
    return LEVELS:Get(id)
end

-- The best rank of `name` you know the unit can take ({ id, rank, subtext }): a buff's rank can go
-- on someone up to 10 levels below the level it's learned at. Nil, "low" when every rank is too
-- high for them, so another buff goes first instead of one the game refuses.
local function bestRank(name, unit)
    local list = ranks and ranks[name]
    if not (list and #list > 0) then
        return nil
    end
    local level = UnitLevel(unit)
    level = readable(level) and tonumber(level) or 0
    if level <= 0 then
        return list[#list] -- a level we can't read: the best, and the game says if it's too high
    end
    for i = #list, 1, -1 do
        local learned = spellLevel(list[i].id)
        if not learned or learned - 10 <= level then
            return list[i]
        end
    end
    return nil, "low"
end

-- The macro text that casts that rank. A spell without ranks (Blessing of Kings) is cast by its
-- name alone: its subtext, if any, isn't a rank /cast understands.
local function castText(name, unit)
    local best = bestRank(name, unit)
    if not best then
        return nil
    end
    if best.rank > 0 and best.subtext ~= "" then
        return format("%s(%s)", name, best.subtext)
    end
    return name
end

-- What the unit should get from you: the macro text that casts it, or nil when there's nothing
-- left to give. With `auras`, buffs they have are skipped; the second result is when the soonest
-- of those runs low (seconds from now), to look again then, the third the name of the first buff
-- that suits them they already have, and the fourth the buff's entry in Data/Buffs.lua. `trace`
-- (for /fpp buffs) is filled with how each was judged. A buff in `skip` (its entry's id -> true,
-- the Reminder Button's hidden ones) is passed over as one not wanted.
local function pick(unit, isSelf, auras, trace, skip)
    local list = BUFFS[playerClass]
    if not list then
        return nil
    end
    local kind = kindOf(unit, isSelf)
    local percent = (module.db.smartBuffRecast or 0) / 100
    local soonest = huge
    local function live(aura)
        -- A share of the buff's own length, so one setting fits 5 and 30 minute buffs alike; one
        -- without a length never runs low.
        local margin = aura and aura.length > 0 and aura.length * percent or 0
        if aura and aura.left > margin then
            soonest = min(soonest, aura.left - margin)
            return aura
        end
        return nil
    end
    -- The unit's aura that counts as the entry's buff, and its name: the buff itself by its exact
    -- name, unless someone else's lower rank (yours goes over it), or a stronger version from
    -- anyone (a Greater Blessing, a Prayer).
    local function has(entry)
        local name = spellName(entry)
        if not (name and auras) then
            return nil
        end
        local aura = auras[name]
        if aura and not aura.mine and aura.rank then
            local best = bestRank(name, unit)
            if best and best.rank > aura.rank then
                aura = nil
            end
        end
        if live(aura) then
            return aura, name
        end
        for _, id in ipairs(entry.stronger or {}) do
            local stronger = nameOf(id)
            if stronger and live(auras[stronger]) then
                return auras[stronger], stronger
            end
        end
        return nil
    end
    -- A group the unit has one of yours from (a Greater Blessing too) is full: another would
    -- replace it. Unless yours doesn't suit them (Might on a caster): then one that does goes over it.
    local full = {}
    for _, entry in ipairs(list) do
        if entry.group then
            local aura, matched = has(entry)
            if aura and aura.mine then
                full[entry.group] = { name = matched, suits = fits(entry, kind, isSelf) }
            end
        end
    end
    soonest = min(soonest, internal.HoldGroups(full, playerClass, auras, nameOf) or huge)
    -- The buffs that suit them first. Nothing that suits them: a buff they may not use, but never
    -- one that would replace one of yours (a full group), and never a mana buff for someone
    -- without mana. A caster with Wisdom from another Paladin gets your Might; a Rogue never gets
    -- Wisdom. A buff only worth casting on a tank is never cast on anyone Tank Buffs leaves out,
    -- and one paid for with rage only in combat (combatChoice), never here.
    local mana = usesMana(unit, isSelf)
    local cast, blocked -- what to cast, or the first buff that suits them they already have
    local chosen -- the entry `cast` casts
    for pass = 1, 2 do
        for _, entry in ipairs(list) do
            local suits = fits(entry, kind, isSelf)
            local wanted = (pass == 1 and suits or pass == 2 and not suits and entry.who ~= "self"
                and (entry.who ~= "mana" or mana)) and forUnit(entry, unit, isSelf)
                and not entry.power and not (skip and skip[entry.id])
            local name = wanted and spellName(entry)
            if name then
                local _, matched = has(entry)
                local held = entry.group and full[entry.group]
                if held and (pass == 2 or held.suits) then
                    matched = matched or held.name
                end
                if not matched then
                    cast = castText(name, unit)
                    chosen = cast and entry
                elseif pass == 1 then
                    blocked = blocked or matched
                end
            end
            if cast then
                break
            end
        end
        if cast then
            break
        end
    end
    if trace then
        trace.kind, trace.mana, trace.full, trace.cast = kind, mana, full, cast
        for _, entry in ipairs(list) do
            local name = spellName(entry)
            local aura, matched = has(entry)
            local best, low
            if name then
                best, low = bestRank(name, unit)
            end
            trace[#trace + 1] = { name = name or tostring(entry.id), rank = best and best.rank,
                low = low, matched = matched, mine = aura and aura.mine, suits = fits(entry, kind, isSelf),
                notFor = not forUnit(entry, unit, isSelf), inCombat = entry.power ~= nil }
        end
    end
    return cast, soonest, blocked, chosen
end

-- The group --------------------------------------------------------------------------------------

-- The name of an entry's group version, when it has one that reaches others (Data/Buffs.lua).
local function wideName(entry)
    local id = entry.reach and entry.stronger and entry.stronger[1]
    return id and nameOf(id) or nil, id
end

-- Whether the game lets you cast a spell you know now, or refuses it only for mana: false when a
-- reagent is missing, mostly.
local function affordable(name)
    if not C_Spell.IsSpellUsable then
        return true
    end
    local usable, noMana = C_Spell.IsSpellUsable(name)
    if readable(usable) and usable then
        return true
    end
    return readable(noMana) and noMana == true
end

-- Whether you can cast an entry's group version now: you know it, and the game doesn't refuse it
-- for anything but mana, which the single buff needs too.
local function canWide(entry)
    local name = wideName(entry)
    if not (name and ranks and ranks[name]) then
        return false
    end
    return affordable(name)
end

-- Whether the unit is in range of the spell. Unknown counts as in range: the game says if not.
local function inRange(name, unit)
    if not (name and C_Spell.IsSpellInRange) then
        return true
    end
    local result = C_Spell.IsSpellInRange(name, unit)
    return not (readable(result) and result == false)
end

-- Whether the macro buffs the group: Buff Your Group on, in a group, as a class with buffs for others.
local function buffsGroup()
    return module.db.smartBuffGroup and IsInGroup() and givesOthers()
end

-- Everyone's auras are read again at the next look.
function groupReads.forget()
    groupReads.kept, groupReads.readAt = {}, nil
end

-- What a group member should get from you by their auras, as { cast, entry, ends }, `ends` the
-- GetTime() the soonest of their buffs runs low; nil when their auras can't be read. A raid's auras
-- are most of a refresh, so this is kept between looks, until something about them changes: an aura
-- (UNIT_AURA drops it), who the unit is (the roster changes before its event), their class, their
-- level, whether they're visible (auras of someone who isn't can't be trusted), or a buff running
-- low. What has no part in it (alive, connected, in range, reagents) is read at every look, and
-- refresh drops the lot after RANGE_RECHECK. `skip` as pick's: a look with one neither uses nor
-- changes what's kept.
function groupReads.look(unit, class, visible, skip)
    local now, guid, level = GetTime(), UnitGUID(unit), UnitLevel(unit)
    local known = not skip and class and readable(guid) and guid and readable(level) and ns.AurasReadable()
    local look = known and groupReads.kept[unit]
    if look and look.guid == guid and look.class == class and look.level == level
        and look.visible == visible and now < look.ends then
        return look
    end
    local auras = aurasOf(unit)
    if not skip then
        groupReads.kept[unit] = nil
    end
    if not auras then
        return nil
    end
    local cast, soon, _, entry = pick(unit, false, auras, nil, skip)
    look = { cast = cast, entry = entry, ends = now + (soon or huge),
        guid = guid, class = class, level = level, visible = visible }
    if known then
        groupReads.kept[unit] = look
    end
    return look
end

-- With Buff Your Group: you and the group, each as Group.lua wants them, with `cast` the
-- single buff the macro would give them. A member whose auras can't be read gets nothing: better
-- to skip them than to buff them again. Also when the soonest of their buffs runs low. `skip` as
-- pick's.
local function readGroup(ownCast, ownEntry, skip)
    local members = {
        { unit = "player", cast = ownCast, entry = ownEntry, class = playerClass, ready = ownEntry ~= nil },
    }
    local soonest, now = huge, GetTime()
    for _, unit in ipairs(groupUnits()) do
        local member = { unit = unit, class = classOf(unit), ready = false }
        if isTrue(UnitIsConnected(unit)) and not ns.IsTrueOrSecret(UnitIsDeadOrGhost(unit)) then
            local visible = isTrue(UnitIsVisible(unit))
            local look = groupReads.look(unit, member.class, visible, skip)
            if look then
                soonest = min(soonest, look.ends - now)
                member.cast, member.entry = look.cast, look.entry
                member.ready = look.entry ~= nil and visible and inRange(spellName(look.entry), unit)
            end
        else
            groupReads.kept[unit] = nil
        end
        members[#members + 1] = member
    end
    return members, soonest
end

-- The group version of `entry` cast on `unit`, as { cast, unit, id, buff }, when it's in range and
-- they can take a rank you know. `id` is the spell cast, `buff` the entry's own id, the same for
-- every rank and the group version, so the Reminder Button hides them as one.
local function wideCast(entry, unit)
    local name, id = wideName(entry)
    local cast = name and inRange(name, unit) and castText(name, unit)
    return cast and { cast = cast, unit = unit, id = id, buff = entry.id } or nil
end

-- With Buff Your Group: what the macro casts with no target to buff, as { cast, unit, id, buff } or
-- nil, when the soonest buff in the group runs low, and the group with which of them are better
-- buffed with a group version, for the target. `skip` as pick's.
local function planGroup(ownCast, ownEntry, skip)
    local members, soonest = readGroup(ownCast, ownEntry, skip)
    local db = module.db
    local minimum = db.smartBuffWide and db.smartBuffWideMin or nil
    local index, wide, wideFor = internal.PlanGroup(members, minimum, canWide)
    local member = index and members[index]
    if not member then
        return nil, soonest, members, wideFor
    end
    local choice = wide and wideCast(member.entry, member.unit)
    return choice or { cast = member.cast, unit = member.unit, id = member.entry.id,
        buff = member.entry.id }, soonest,
        members, wideFor
end

-- The target's buff as its group version, when the target is in the group and enough of those it
-- would reach are missing it.
local function wideForTarget(unit, entry, members, wideFor)
    for index, member in ipairs(members) do
        if wideFor[index] and member.entry == entry and member.unit ~= "player"
            and isTrue(UnitIsUnit(unit, member.unit)) then
            return wideCast(entry, unit)
        end
    end
    return nil
end

-- The pet ----------------------------------------------------------------------------------------

local PETS = ns.Data.smartBuffPets
-- A Hunter's pet is known dead: the game said so when Call Pet failed, or it read dead while out.
-- Not saved: after a reload, the next Call Pet's error says it again.
local petDead = false
-- Until when (GetTime) a pet that just went away isn't asked for: a mount, a flight, or a vehicle
-- ended, and a Hunter's pet may come back by itself.
local petSettle = 0
local PET_SETTLE = 2 -- seconds

local function petState()
    return module.db.smartBuffPetState
end

local function knows(id)
    local name = nameOf(id)
    return name and ranks and ranks[name] and true or false
end

local function canPay(id)
    local name = nameOf(id)
    return name and affordable(name) or false
end

-- Whether no pet can be out now: you're dead, mounted, on a flight, or in a vehicle. Unknown
-- counts as yes, so it never asks for a pet it can't be sure of.
local function petBusy()
    return ns.IsTrueOrSecret(UnitIsDeadOrGhost("player")) or ns.IsTrueOrSecret(IsMounted())
        or ns.IsTrueOrSecret(UnitOnTaxi("player"))
        or (UnitInVehicle and ns.IsTrueOrSecret(UnitInVehicle("player"))) or false
end

-- Whether a Hunter has a pet: as learned, else whether the stables' current pet slot holds one
-- (CURRENT_PET_SLOT, 1, in Blizzard_StableUI/Camelot). Whether that answers away from a stable
-- master on Forever is unverified; when it doesn't, a pet seen out teaches it.
local function hunterHasPet(state)
    if state.hasPet ~= nil then
        return state.hasPet
    end
    if C_StableInfo and C_StableInfo.GetStablePetInfo then
        local ok, info = pcall(C_StableInfo.GetStablePetInfo, 1)
        if ok and readable(info) and type(info) == "table" then
            state.hasPet = true
            return true
        end
    end
    return false
end

-- What brings your pet back, as { cast, unit, id, buff }, or nil and why not (Pet.lua's
-- reasons, or "off"). Out of combat only, where the pet and you can be read. `skip` as pick's.
local function petChoice(skip)
    if not (module.db.smartBuffPet and PETS[playerClass]) then
        return nil, "off"
    end
    local state = petState()
    local out = ns.IsTrueOrSecret(UnitExists("pet"))
    if out and playerClass == "HUNTER" then
        petDead = isTrue(UnitIsDead("pet"))
    end
    local id, why = internal.PetSpell(PETS, {
        class = playerClass, busy = petBusy() or GetTime() < petSettle, out = out, dead = petDead,
        dismissed = state.dismissed, hasPet = playerClass == "HUNTER" and hunterHasPet(state),
        demon = state.demon, known = knows, usable = canPay,
    })
    if not id or (skip and skip[id]) then
        return nil, why
    end
    local cast = castText(nameOf(id), "player")
    return cast and { cast = cast, unit = "player", id = id, buff = id } or nil, why
end

-- Whether the target is a friendly unit other than you, alive: one the macro's
-- [@target,help,nodead] casts on.
local function assistTarget()
    -- Unit identity can be secret; unknown counts as you, so the macro buffs you (its fallback).
    return UnitExists("target") and not ns.IsTrueOrSecret(UnitIsUnit("target", "player"))
        and isTrue(UnitCanAssist("player", "target")) and not isTrue(UnitIsDeadOrGhost("target"))
end

-- Whether the target is someone the macro buffs: that, and a player unless Buff NPCs and Pets is
-- on. An NPC or a pet otherwise counts as no target, so the macro buffs you or your group.
local function friendlyTarget()
    return assistTarget() and internal.BuffsTarget(isPlayer("target"), module.db.smartBuffNPCs)
end

-- Your class's first buff you know, for the macro's icon when it has nothing to cast: the button
-- keeps that buff's icon under its red X instead of a question mark.
local function iconSpell()
    for _, entry in ipairs(BUFFS[playerClass] or {}) do
        local name = spellName(entry)
        if name and ranks and ranks[name] then
            return name
        end
    end
    return nil
end

-- What a press in combat casts when nothing else is in the macro for it, as { cast, name, id,
-- power, ends, length, instance, spells }, or nil (Combat.lua): your buff paid for with
-- rage, always, or with Recast In Combat your buff that runs out mid-fight, the one with the least
-- time left. `power` is the entry's (a Reminder Button shows such a buff in combat), `ends` the
-- GetTime() it's gone at, 0 when it's missing, `length` how long a cast lasts (as read, else
-- Data/Buffs.lua's), `instance` its aura instance ID, and `spells` each rank's spell ID as a set.
-- Your auras are read now, out of combat; unread, a buff counts as up, so the button isn't lit for
-- nothing.
local function combatChoice()
    local recast = module.db.smartBuffCombat
    local auras = aurasOf("player")
    local percent = (module.db.smartBuffRecast or 0) / 100
    local now = GetTime()
    local candidates = {}
    for _, entry in ipairs(BUFFS[playerClass] or {}) do
        local name = (entry.power or recast and entry.combat) and spellName(entry)
        if name and ranks and ranks[name] then
            local aura = auras and auras[name]
            local margin = aura and aura.length > 0 and aura.length * percent or 0
            local missing = auras ~= nil and not (aura and aura.left > margin)
            -- When it's gone, not when it runs low: in combat the button shows only once it's gone.
            local ends = huge -- unread, or up for good
            if auras ~= nil and not (aura and aura.left > 0) then
                ends = 0
            elseif aura and aura.left < huge then
                ends = now + aura.left
            end
            if aura and aura.length > 0 then
                fightState.lengths[name] = aura.length
            end
            candidates[#candidates + 1] = { entry = entry, name = name, left = aura and aura.left or nil,
                missing = missing, ends = ends, instance = ends > 0 and aura and aura.instance or nil }
        end
    end
    local chosen = internal.CombatBuff(candidates, recast)
    local cast = chosen and castText(chosen.name, "player")
    if not cast then
        return nil
    end
    local spells = {}
    for _, rank in ipairs(ranks[chosen.name]) do
        spells[rank.id] = true
    end
    return { cast = cast, name = chosen.name, id = chosen.entry.id, power = chosen.entry.power,
        ends = chosen.ends, length = fightState.lengths[chosen.name] or chosen.entry.length,
        instance = chosen.instance,
        spells = spells }
end

-- The macro: the target's buff on a friendly target that can get one, else the fallback's (yours
-- on you, or with Buff Your Group one of the group's), else out of combat `item` (an elixir, a
-- weapon stone, food, or the sleeping bag) and in combat `combat`'s (a rage buff, or Recast In
-- Combat's). One /cast of clauses: /cast uses an item as /use does. A stone puts up a cursor for
-- the weapon, which a second line, `/use [nocombat] <slot>`, answers; with a target clause it
-- waits, since that line would use the weapon itself after a buff on the target. Each press clicks
-- our button first, which says on screen why it can't buff them.
local function body(target, fallback, item, combat, mouseover)
    local clauses = { mouseover }
    if target then
        clauses[#clauses + 1] = format("[@target,help,nodead] %s", target)
    end
    local slot
    if fallback then
        clauses[#clauses + 1] = format("[@%s] %s", fallback.unit, fallback.cast)
    else
        if item and not (item.slot and (target or mouseover)) then
            clauses[#clauses + 1] = format("[nocombat] item:%d", item.item)
            slot = item.slot
        end
        if combat then
            clauses[#clauses + 1] = format("[combat,@player] %s", combat.cast)
        end
    end
    local click = "\n/click " .. BUTTON_NAME
    if #clauses == 0 then
        local icon = iconSpell()
        return (icon and format("#showtooltip %s", icon) or "#showtooltip") .. click
    end
    -- With only the combat clause, its icon out of combat too, where it casts nothing.
    local tooltip = (#clauses == 1 and combat and not fallback and not item)
        and format("#showtooltip %s", combat.name) or "#showtooltip"
    local use = slot and format("\n/use [nocombat] %d", slot) or ""
    local text = format("%s%s\n/cast %s%s", tooltip, click, concat(clauses, "; "), use)
    -- MacroFrameText allows 255 letters. Keep the casts ahead of the optional error message.
    if mouseover and strlenutf8(text) > 255 then
        text = format("%s\n/cast %s%s", tooltip, concat(clauses, "; "), use)
        if strlenutf8(text) > 255 then
            return body(target, fallback, item, combat)
        end
    end
    return text, mouseover
end

-- Forever 71346: SecureButton_GetModifiedUnit checks this CVar and modified click on an action
-- button. Our /cast names units explicitly, so give the mouseover its own spell and rank. Leave
-- the modifier test to the macro at the instant of the press, even on a quick key chord.
local mouse = { leave = Frames.Timer(module) }

-- The game's Mouseover Cast key ("NONE", "ALT", "CTRL", or "SHIFT") while the unit under the mouse
-- is someone Buff on Mouseover buffs, else nil.
function mouse.key()
    local unit = "mouseover"
    if not (module.db.smartBuffMouseover and givesOthers() and GetCVarBool("enableMouseoverCast")
        and isTrue(UnitExists(unit)) and isTrue(UnitIsFriend("player", unit))
        and isTrue(UnitCanAssist("player", unit)) and not ns.IsTrueOrSecret(UnitIsDeadOrGhost(unit))
        -- Unread, it may be someone else: a buff on you by mistake beats none on them.
        and not isTrue(UnitIsUnit(unit, "player"))
        and internal.BuffsTarget(isPlayer(unit), module.db.smartBuffNPCs)) then
        return nil
    end
    local key = GetModifiedClick("MOUSEOVERCAST")
    return (key == "NONE" or key == "ALT" or key == "CTRL" or key == "SHIFT") and key or nil
end

-- Whether a press now is meant for the unit under the mouse: out of combat, its key held, and its
-- name and auras there to say why it gets nothing.
function mouse.meant()
    local key = not inFight() and mouse.key()
    return key and (key == "NONE" or isTrue(IsModifiedClick("MOUSEOVERCAST")))
        and ns.AurasReadable() and ns.IsText(UnitName("mouseover"), true) or false
end

-- Says on screen why the macro can't buff the unit under the mouse, your target, or you, when it's
-- pressed.
local function explain()
    if not module.enabled then
        return
    end
    internal.Face.Flash()
    if written and written.mouseover and not inFight()
        and ns.IsText(SecureCmdOptionParse(written.mouseover), true) then
        return -- the first clause wins, whatever the selected target already has
    end
    local own = written and written.self
    -- The fallback buffs someone in your group, not you: the messages say so.
    local group = own and written.selfUnit ~= "player"
    -- Only a friendly, living target is someone to buff. An enemy, a dead one, or none: the macro
    -- buffs you, so it says something only when you have everything.
    local targeted = givesOthers() and friendlyTarget()
    -- Someone under the mouse with nothing left to get: the press goes on to your target, or to you.
    local unit = mouse.meant() and "mouseover" or targeted and "target"
    if unit then
        local auras = aurasOf(unit) -- nil in combat: then only "can't use them" is known
        local cast, _, blocked = pick(unit, false, auras)
        if cast or unit == "mouseover" and targeted and written and written.target then
            return -- it buffs them, or your target
        end
        local name = UnitName(unit)
        name = ns.IsText(name, true) and name or L.SMARTBUFF_TARGET
        if blocked then -- the buff that suits them most, already on them
            local text = group and L.SMARTBUFF_HAS_GROUP
                or own and L.SMARTBUFF_HAS_SELF or L.SMARTBUFF_HAS
            Frames.ErrorMessage(format(text, name, blocked))
            return
        end
        local text
        if pick(unit, false, nil) then -- what they'd get if they had none of your buffs
            text = group and L.SMARTBUFF_HAS_ALL_GROUP
                or own and L.SMARTBUFF_HAS_ALL_SELF or L.SMARTBUFF_HAS_ALL
        else
            text = group and L.SMARTBUFF_CANT_GROUP
                or own and L.SMARTBUFF_CANT_SELF or L.SMARTBUFF_CANT
        end
        Frames.ErrorMessage(format(text, name))
    elseif not own and not (written and (InCombatLockdown() and written.combat
        or not InCombatLockdown() and written.item)) then
        -- The combat clause casts in combat, and food or the bag out of it; otherwise nothing is.
        Frames.ErrorMessage(buffsGroup() and L.SMARTBUFF_NOTHING_GROUP
            or L.SMARTBUFF_NOTHING)
    end
end

-- The Reminder Button ----------------------------------------------------------------------------

-- The game shows and hides it as a state driver says: hidden in combat, unless the button holds a
-- rage buff for combat (syncReminder), so the button never needs showing or hiding there.
local holder
local driven -- the condition last given to its state driver
local reminder -- the secure button, made once
local editing = false -- Edit Mode is open: the button shows, to be placed
-- The buffs a right click hid: entry id -> the GetTime() it may show again. Never saved, and
-- forgotten when Reminder Button or Smart Buff turns off.
local dismissed = {}
local dismissTimer = Frames.Timer(module)

local function reminderOn()
    return module.enabled and module.db.smartBuffReminder
end

-- Whether Show When lets the button show now: in a party or raid, or alone.
local function reminderWanted()
    local when = module.db.smartBuffReminderWhen
    if when == "always" then
        return true
    end
    return (when == "group") == (IsInGroup() and true or false)
end

-- The buffs hidden now, as a set for pick's `skip` (nil with none), and the seconds until the first
-- of them may show again. Those whose time is up are forgotten.
local function hiddenBuffs()
    local now, set, soonest = GetTime(), nil, huge
    for id, back in pairs(dismissed) do
        if back <= now then
            dismissed[id] = nil
        else
            set = set or {}
            set[id] = true
            soonest = min(soonest, back - now)
        end
    end
    return set, soonest
end

-- Who `unit` is, for the button: "You", or their name in their class's color.
local function unitText(unit)
    if unit == "player" then
        return L.SMARTBUFF_YOU
    end
    local name = UnitName(unit)
    if not ns.IsText(name, true) then
        return L.SMARTBUFF_TARGET
    end
    local color = ns.Colors.Class(unit)
    return color and ns.Colors.Text(color, name) or name
end

-- Show only the key for the active mode. The macro's /click button only gives feedback.
local function keyText()
    if not module.db.smartBuffKey then
        return ""
    end
    local key
    if module.db.smartBuffKeyOnly then
        key = GetBindingKey(internal.buffBinding)
    else
        key = ns.Macros.Managed(NAME) and ns.ActionButtons.MacroKey(NAME)
    end
    if not key then
        return ""
    end
    local short = ns.Providers.Get("shortKeybinds") and ns.Keys.Short(key)
    return short or GetBindingText(key, nil, true)
end

-- An item's name, or nil while the game hasn't loaded it (GET_ITEM_INFO_RECEIVED draws it again).
local function itemName(item)
    local name = C_Item.GetItemNameByID and C_Item.GetItemNameByID(item)
    if ns.IsText(name, true) then
        return name
    end
    if C_Item.RequestLoadItemDataByID then
        C_Item.RequestLoadItemDataByID(item)
    end
    return nil
end

-- What the button shows for a choice: the spell's icon, whom it's for over the spell's name; for
-- an item (an elixir, a stone, food, the sleeping bag), the item's icon, you over the item's name.
-- Only text and textures, so it runs in combat too. Returns the width of the text.
local function drawContent(frame, choice)
    local face = frame.face
    local icon
    if choice and choice.item then
        icon = C_Item.GetItemIconByID and C_Item.GetItemIconByID(choice.item)
    elseif choice then
        icon = C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(choice.id)
    end
    face.icon:SetTexture(readable(icon) and icon or SAMPLE_ICON)
    local what
    if choice and choice.item then
        -- While the game hasn't loaded the item: the option that chose it.
        what = itemName(choice.item) or (choice.buff == "food" and L.SMARTBUFF_FOOD
            or choice.buff == "bag" and L.SMARTBUFF_BAG or L.SMARTBUFF_ELIXIRS)
    else
        what = choice and nameOf(choice.id) or L.SMARTBUFF_TITLE
    end
    -- No key on a campfire's buff: a press does nothing for it.
    face.key:SetText(choice and choice.buff == "campfire" and "" or keyText())
    internal.Face.DrawCooldown(frame, module.db.smartBuffFeedback, choice)
    local most = module.db.smartBuffTextWidth
    return max(internal.Face.SetText(face.who, choice and unitText(choice.unit) or L.SMARTBUFF_YOU, most),
        internal.Face.SetText(face.spell, what, most))
end

-- The button's look, as its options say: the text's, the icon's, and with Background on, the
-- tooltip's box around them. Out of combat only, from syncReminder (and the preview's).
local function drawLook(frame)
    local face = frame.face
    for _, text in ipairs({ face.who, face.spell }) do
        ns.Fonts.Apply(text, nil, nil, module.db.smartBuffOutline, module.db.smartBuffSmooth)
    end
    -- It shows only with a buff to cast (or in Edit Mode), so its glow is on whenever it is.
    face.style:Set(module.db.smartBuffIconStyle, module.db.smartBuffGlow)
    face.style:Glow(true)
    frame.box:SetShown(module.db.smartBuffBackground and true or false)
    Frames.StyleBox(frame.box, module.db.smartBuffBorder, module.db.smartBuffOpacity,
        module.db.smartBuffBorderStyle, module.db.smartBuffBorderSize)
end

-- Sizes a button to `width` of text. Out of combat only: the secure button can't change size in it.
local function fitWidth(frame, width)
    frame:SetWidth(PAD + ICON_SIZE + GAP + width + PAD + 2)
end

-- The button's face and box at `alpha`: dimmed in combat while its rage buff can't be paid for.
local function setFaceAlpha(frame, alpha)
    frame.face:SetAlpha(alpha)
    frame.box:SetAlpha(alpha)
end

local function placeReminder()
    if not reminder or InCombatLockdown() then
        return
    end
    reminder:SetScale(module.db.smartBuffScale / 100)
    ns.EditMode.Place(reminder, module.db.smartBuffX, module.db.smartBuffY)
end

-- What the preview shows: what a press casts now, or a sample food, sleeping bag, or campfire's buff
-- while the option for it is on, or nil for the button's name over a question mark.
local function previewChoice()
    return shown or internal.ItemSample(module.db)
end

local function onReminderEnter(self)
    local inCombat = self == reminder and inFight()
    -- Unseen in combat, while its rage buff is up (or with none): no highlight, no tooltip.
    if inCombat and not (fightShown and not fightShown.hidden) then
        return
    end
    self.face.style:SetHover(true)
    local choice = inCombat and fightShown or self == reminder and shown or self ~= reminder and previewChoice()
    -- The real button, with no buff to cast (in Edit Mode), has the button's name for the spell.
    if not choice and self == reminder then
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    if choice and choice.item then
        GameTooltip:SetItemByID(choice.item)
    elseif choice then
        GameTooltip:SetSpellByID(choice.id)
    else
        GameTooltip:SetText(L.SMARTBUFF_TITLE)
    end
    if inCombat then
        GameTooltip:Show() -- a right click hides nothing in combat
        return
    end
    if choice and choice.buff == "campfire" then
        GameTooltip:AddLine(L.SMARTBUFF_CAMPFIRE_HOW, nil, nil, nil, true)
    end
    local minutes = module.db.smartBuffDismiss
    GameTooltip:AddLine(minutes >= DISMISS_RELOAD and L.SMARTBUFF_DISMISS_HINT_RELOAD
        or format(ns.Text.Plural(L.SMARTBUFF_DISMISS_HINT, minutes), minutes),
        GREEN_FONT_COLOR:GetRGB())
    GameTooltip:Show()
end

local function onReminderLeave(self)
    self.face.style:SetHover(false)
    GameTooltip:Hide()
end

local onReminderClick -- after refresh, which it calls
local dressReminder -- under buildReminder, which it draws for

-- The secure button, with two plain frames on it that take no clicks: the styled box
-- (Frames.StyledBox, drawn as Border Style says), and above it the face with the icon and text, since a child frame draws over its parent's regions.
local function buildReminder()
    holder = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
    driven = "[combat] hide; show" -- syncReminder's drive changes it, out of combat
    RegisterStateDriver(holder, "visibility", driven)
    reminder = CreateFrame("Button", nil, holder, "SecureActionButtonTemplate")
    reminder:SetFrameStrata("MEDIUM")
    -- Down and up, so it acts on whichever the player's "Cast action keybinds on key down" says.
    reminder:RegisterForClicks("AnyUp", "AnyDown")
    -- Only the left button casts: a right click, with any modifier, finds "*type2" before "type",
    -- and "" (ATTRIBUTE_NOOP) there is no action (SecureTemplates.lua). PostClick, ours, sees it.
    reminder:SetAttribute("*type2", "")
    reminder:SetScript("PostClick", function(self, button, down)
        onReminderClick(self, button, down)
    end)
    dressReminder(reminder)
    reminder:SetScript("OnEnter", onReminderEnter)
    reminder:SetScript("OnLeave", onReminderLeave)
    internal.Face.Watch(reminder, module)
    reminder:Hide()
end

-- What a button is drawn with: the styled box, and above it the face with the icon and text. The
-- real button's, and the sample's on the module's page.
function dressReminder(reminder)
    reminder:SetSize(160, ICON_SIZE + 2 * PAD)
    local box = Frames.StyledBox(reminder)
    box:SetAllPoints(reminder)
    reminder.box = box
    local face = CreateFrame("Frame", nil, reminder)
    face:SetAllPoints(reminder)
    face:SetFrameLevel(box:GetFrameLevel() + 1)
    reminder.face = face
    face.icon = face:CreateTexture(nil, "ARTWORK")
    face.icon:SetSize(ICON_SIZE, ICON_SIZE)
    face.icon:SetPoint("LEFT", PAD, 0)
    -- The icon's frame art, highlight (shown from OnEnter, as the face isn't the button), and glow.
    face.style = ns.IconStyle.New(face, face.icon, ICON_SIZE)
    -- The key, as an action button shows its own: small and gray in the icon's top right corner,
    -- cut off at the icon's width, on the style's text frame over the art and glow.
    face.key = face.style.text:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmallGray")
    face.key:SetPoint("TOPRIGHT", face.icon, "TOPRIGHT", -1, -2)
    face.key:SetSize(ICON_SIZE - 2, 10)
    face.key:SetJustifyH("RIGHT")
    face.key:SetWordWrap(false)
    ns.Keys.Label(face.key, 10) -- Keybind Text's size and look, or Text Style's
    -- Whom it's for in the game's gold (or their class color), and the spell under it in gray.
    face.who = face:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    face.who:SetPoint("TOPLEFT", face.icon, "TOPRIGHT", GAP, -1)
    face.spell = face:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    face.spell:SetPoint("BOTTOMLEFT", face.icon, "BOTTOMRIGHT", GAP, 2)
    face.spell:SetTextColor(unpack(ns.Colors.GRAY))
    for _, text in ipairs({ face.who, face.spell }) do -- cut off at Text Width
        text:SetJustifyH("LEFT")
        text:SetWordWrap(false)
    end
end

-- Smart Buff's preview, in its band: its Reminder Button, with what it would cast or use now, or
-- with Food Buff or Sleeping Bag on a sample of them, in the look its options give it. A click on
-- it does nothing.
module.preview = {
    stage = "frame",
    build = function(parent)
        local sample = CreateFrame("Frame", nil, parent)
        dressReminder(sample)
        -- Hovered as the real one is: its highlight and its tooltip.
        sample:EnableMouse(true)
        sample:SetScript("OnEnter", onReminderEnter)
        sample:SetScript("OnLeave", onReminderLeave)
        return sample
    end,
    paint = function(stage)
        stage.sample:SetScale(module.db.smartBuffScale / 100)
        drawLook(stage.sample)
        fitWidth(stage.sample, drawContent(stage.sample, previewChoice()))
    end,
}

-- When the button may show, for the state driver on the frame it sits on: out of combat while
-- there's something to cast or use (or in Edit Mode), in combat while it holds a rage buff. Given
-- again only when it changes.
local function drive(out, fight)
    local condition = out and fight and "show" or out and "[combat] hide; show"
        or fight and "[combat] show; hide" or "hide"
    if condition ~= driven then
        driven = condition
        RegisterStateDriver(holder, "visibility", condition)
    end
end

-- Puts what a press casts now on the button, out of combat: a macro of one /cast, as the Smart
-- Buff macro's, so its ranks read the same. With a rage buff for combat, that goes first behind
-- [combat], and the button is sized for the wider of the two faces. An item is [nocombat]: the
-- button shows nothing but the rage buff in combat. A stone's second line puts it on its weapon.
local function syncReminder()
    ns.AfterCombat(function()
        if not reminder then
            return
        end
        local on = reminderOn()
        local choice = on and shown or nil
        if choice and not editing and internal.Face.Held(module.db, choice) then
            choice = nil
        end
        local fight = on and fightShown or nil
        local clauses = {}
        if fight then
            clauses[#clauses + 1] = format("[combat,@player] %s", fight.cast)
        end
        if choice and choice.item then
            clauses[#clauses + 1] = format("[nocombat] item:%d", choice.item)
        elseif choice and choice.cast then -- a campfire's buff has none
            clauses[#clauses + 1] = format("[@%s] %s", choice.unit, choice.cast)
        end
        local text = #clauses > 0 and "/cast " .. concat(clauses, "; ") or nil
        if text and choice and choice.slot then
            text = format("%s\n/use [nocombat] %d", text, choice.slot)
        end
        reminder:SetAttribute("type", text and "macro" or nil)
        reminder:SetAttribute("macrotext", text)
        drawLook(reminder)
        setFaceAlpha(reminder, 1)
        internal.Face.DrawCooldown(reminder, module.db.smartBuffFeedback, nil, true) -- made here, out of combat
        local width = fight and drawContent(reminder, fight) or 0
        width = max(width, drawContent(reminder, choice))
        fitWidth(reminder, width)
        local wanted = on and reminderWanted()
        drive(on and (editing or choice ~= nil and wanted), not editing and fight ~= nil and wanted)
        reminder:SetShown(on and (editing or wanted and (choice ~= nil or fight ~= nil)))
    end)
end

-- What the button's own options follow: moving, rest areas, mounts, and cooldowns. Out of combat only
-- but the cooldown: once combat ends, onCombatEnd looks again.
do
    local settle = Frames.Timer(module)
    local function look()
        if reminder and not inFight() then
            syncReminder()
        end
    end
    module:OnWhile("smartBuffHideMoving", {
        PLAYER_STARTED_MOVING = function()
            settle:Cancel()
            internal.Face.SeeMoving(true)
            look()
        end,
        -- A moment later, so a short stop doesn't flash the button.
        PLAYER_STOPPED_MOVING = function()
            settle:Start(0.5, function()
                internal.Face.SeeMoving(false)
                look()
            end)
        end,
    })
    module:OnWhile("smartBuffHideResting", { PLAYER_UPDATE_RESTING = look })
    module:OnWhile("smartBuffHideMounted", {
        PLAYER_MOUNT_DISPLAY_CHANGED = look,
        PLAYER_CONTROL_LOST = look, -- a flight takes off, and lands
        PLAYER_CONTROL_GAINED = look,
        UNIT_ENTERED_VEHICLE = look,
        UNIT_EXITED_VEHICLE = look,
    })
    local function cooldown()
        if reminder then
            internal.Face.DrawCooldown(reminder, true, inFight() and fightShown or not inFight() and shown or nil)
        end
    end
    module:OnWhile("smartBuffFeedback", { SPELL_UPDATE_COOLDOWN = cooldown, BAG_UPDATE_COOLDOWN = cooldown })
end

-- Text Style's change restyles the button's text, and its width follows (out of combat).
ns.Fonts.Follow(module, function()
    if reminder then
        syncReminder()
    end
end)

-- Edit Mode shows the button, with a question mark while nobody needs a buff, so it can be placed.
local function onEditMode(active)
    editing = active and true or false
    syncReminder()
end

-- The button made, placed, and given to Edit Mode, or taken from it, as Reminder Button says.
local function wantReminder()
    ns.AfterCombat(function()
        if reminderOn() then
            if not reminder then
                buildReminder()
            end
            placeReminder()
            ns.EditMode.Register(reminder, L.SMARTBUFF_REMINDER, function(x, y)
                module.db.smartBuffX, module.db.smartBuffY = x, y
            end, {
                onChange = onEditMode,
                reset = function()
                    -- Forgotten: the default spot, today's or a later one.
                    module.db.smartBuffX, module.db.smartBuffY = nil, nil
                    placeReminder()
                end,
                scale = ns.EditMode.Scale(function() return module.db.smartBuffScale end,
                    function(value)
                        module.db.smartBuffScale = value
                        placeReminder()
                    end),
            })
        elseif reminder then
            ns.EditMode.Unregister(reminder)
            editing = false
        end
        syncReminder()
    end)
end

-- Refreshing the macro -----------------------------------------------------------------------------

local refresh

local function lookAgain(seconds)
    if seconds < huge then
        checkTimer:Start(seconds + 0.5, function() refresh() end)
    else
        checkTimer:Cancel()
    end
end

-- In combat: the macro can't change, so say when it now casts the wrong thing.
-- Only on a target change: auras can't be read, so a check for the same target would wrongly
-- count the buffs it already has as missing.
local function checkInCombat()
    if not written then
        return
    end
    local state
    if givesOthers() and friendlyTarget() then
        -- The macro casts its target buff on whoever is targeted now, or yours on you without one,
        -- so only a wrong buff for them is stale.
        local should = pick("target", false, nil)
        if should and should ~= (written.target or nil) then
            state = "stale"
            Frames.ErrorMessage(L.SMARTBUFF_STALE)
        end
    elseif written.target and assistTarget() then
        -- An NPC or a pet left out: the macro's [@target,help,nodead] still casts the last
        -- target's buff on it, since no macro condition tells a player apart.
        state = "stale"
        Frames.ErrorMessage(L.SMARTBUFF_STALE)
    end
    if not state and not written.target and not written.self and not written.combat then
        state = "none"
    end
    if not module.db.smartBuffKeyOnly then
        macros.Mark(NAME, state)
    end
end

-- In combat: the rage buff on the Reminder Button --------------------------------------------------

local FIGHT_DIM = 0.35 -- the face's alpha while the rage buff can't be paid for
local fightTimer = Frames.Timer(module)

-- What a buff costs in its power, and that as a share of the most you can have, or nil when the
-- game doesn't say. Out of combat, where it's read for the fight.
local function powerCost(name, power)
    local kind = Enum and Enum.PowerType and Enum.PowerType[power]
    local costs = kind and C_Spell.GetSpellPowerCost and C_Spell.GetSpellPowerCost(name)
    if not (readable(costs) and type(costs) == "table") then
        return nil
    end
    for _, cost in ipairs(costs) do
        if type(cost) == "table" and readable(cost.type) and cost.type == kind and ns.IsNumber(cost.cost) then
            local most = UnitPowerMax("player", kind)
            most = ns.IsNumber(most) and most > 0 and most or 100 -- rage's most, when it can't be read
            return cost.cost, min(cost.cost / most, 1)
        end
    end
    return nil
end

-- The face's alpha for the rage buff now, in combat: unseen (0) while it's up (until `ends`: as
-- read before the fight, since you cast it, or as read in it), and once it's gone, lit when you
-- have its cost, else dimmed. Your rage is compared when it can be read; while it's
-- secret, the game turns it into the alpha through a step curve (UnitPowerPercent), so nothing
-- here branches on it. With neither, or no cost known, it's lit, and a press short of rage gets the
-- game's own error. The secure button can't hide in combat, so only its face and box fade.
local function updateFight()
    local fight = reminder and fightShown
    if not (fight and inFight()) then
        return
    end
    local now = GetTime()
    if now < fight.ends then
        fight.hidden = true
        setFaceAlpha(reminder, 0)
        if fight.ends < huge then
            fightTimer:Start(fight.ends - now + 0.1, updateFight)
        else
            fightTimer:Cancel()
        end
        return
    end
    fightTimer:Cancel()
    fight.hidden = false
    local kind = Enum and Enum.PowerType and Enum.PowerType[fight.power]
    if not (kind and fight.cost) then
        setFaceAlpha(reminder, 1)
        return
    end
    local power = UnitPower("player", kind)
    if ns.IsNumber(power) then
        setFaceAlpha(reminder, power >= fight.cost and 1 or FIGHT_DIM)
        return
    end
    local step = floor(fight.share * 100 + 0.5)
    local curves = fightState.curves
    if curves[step] == nil then
        curves[step] = ns.EmptyStepCurve(FIGHT_DIM, 1, step / 100) or false
    end
    ---@type CurveObjectBase?
    local curve = curves[step] or nil
    local ok = false
    if curve and UnitPowerPercent then
        ok = pcall(function()
            setFaceAlpha(reminder, UnitPowerPercent("player", kind, false, curve))
        end)
    end
    if not ok then
        setFaceAlpha(reminder, 1)
    end
end

-- Your rage changing.
local function onFightPower()
    if fightShown and inFight() and not fightShown.hidden then
        updateFight()
    end
end

-- Its aura read now, by spell ID (Combat.lua's rules): finding nothing counts as gone only
-- where the client says it isn't withheld. On fightState, as this file is at Lua's 200 locals.
function fightState.read(fight, now)
    internal.FightRead(fight, internal.ReadFightAura(fight, C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID,
        ns.AuraMaybeSecret), now)
end

-- Your auras changed in combat: what UNIT_AURA tells (its instance removed, or added as you cast
-- it), then whatever the aura reads as now. Through pcall: a table the game hands over can hold
-- secret values, and the rules check each before comparing it.
local function onFightAura(info)
    local fight = fightShown
    if not fight then
        return
    end
    local now = GetTime()
    pcall(internal.FightAuras, fight, info, now)
    fightState.read(fight, now)
    updateFight()
end

-- You cast the rage buff: unseen until it's gone again, by its length (the aura's as last read,
-- else Data/Buffs.lua's), or for the rest of the fight with neither. Then the aura, if it can be
-- read, says better. Heard out of combat too, for a cast just before a pull that the refresh
-- hasn't caught up with yet. A cast whose spell ID is secret isn't known.
local function onFightCast(_, _, _, spellID)
    local fight = fightShown
    if not (fight and ns.IsNumber(spellID) and (fight.spells[spellID] or nameOf(spellID) == fight.name)) then
        return
    end
    local now = GetTime()
    internal.FightCast(fight, now)
    fightState.read(fight, now)
    updateFight()
end

-- As combat begins: the red X of "nothing to cast" comes off a macro whose [combat] clause now
-- casts (PLAYER_REGEN_ENABLED's refresh puts it back), and the Reminder Button, holding a rage buff,
-- shows it, unseen while it's up. Its aura is read once more first, as auras may still read in
-- this event. Without one the game hides the button; its face is cleared too, so what it showed
-- out of combat (a buff for others, an elixir, food, the bag) never shows here.
local function onCombatStart()
    fightState.on = true
    if not module.db.smartBuffKeyOnly and written and not written.target and not written.self
        and (written.combat or written.mouseover) then
        macros.Mark(NAME, not written.combat and "none" or nil)
    end
    if fightShown then
        fightState.read(fightShown, GetTime())
    end
    if not reminder then
        return
    end
    if fightShown and reminderOn() then
        drawContent(reminder, fightShown)
        updateFight()
    else
        setFaceAlpha(reminder, 0)
    end
end

function mouse.buff(members, wideFor)
    local unit, key = "mouseover", mouse.key()
    if not key then
        return
    end
    local auras = aurasOf(unit)
    if not auras then
        return
    end
    local cast, soon, _, entry = pick(unit, false, auras)
    if not cast then
        return nil, soon
    end
    local wide = members and wideForTarget(unit, entry, members, wideFor)
    local mod = key == "NONE" and "" or ",mod:" .. key:lower()
    return format("[nocombat,@mouseover,help,nodead%s] %s", mod, wide and wide.cast or cast), soon
end

-- Leaving a unit need not fire UPDATE_MOUSEOVER_UNIT. The condition stops matching at once.
-- Check only while the clause is present, to clear it and restore a waiting weapon stone.
function mouse.checkLeave()
    if inFight() or not (written and written.mouseover) then
        return
    end
    if isTrue(UnitExists("mouseover")) then
        mouse.leave:Start(DELAY, mouse.checkLeave)
    else
        refresh(nil, true)
    end
end

-- What a press casts, as { cast, unit, id, buff }: the target's buff (or nil) and the fallback's
-- (your missing pet, else yours, or with Buff Your Group the group's), the target's single cast,
-- when the soonest buff runs low, and with no fallback, an item to use out of combat.
-- Both actions skip dismissed items. Only the reminder skips dismissed spells.
local function choose(hidden, forReminder)
    local skip = forReminder and hidden or nil
    local target, soonTarget, targetEntry = nil, huge, nil
    if givesOthers() and friendlyTarget() then
        local _
        target, soonTarget, _, targetEntry = pick("target", false, aurasOf("target"), nil, skip)
    end
    local own, soonOwn, _, ownEntry = pick("player", true, aurasOf("player"), nil, skip)
    local fallback = own and { cast = own, unit = "player", id = ownEntry.id, buff = ownEntry.id }
        or nil
    local targetChoice = target
        and { cast = target, unit = "target", id = targetEntry.id, buff = targetEntry.id } or nil
    local soonGroup = huge
    local members, wideFor
    if buffsGroup() then
        fallback, soonGroup, members, wideFor = planGroup(own, ownEntry, skip)
        targetChoice = target and wideForTarget("target", targetEntry, members, wideFor) or targetChoice
    end
    -- A missing pet comes before your buffs and the group's: a friendly target still goes first.
    fallback = petChoice(skip) or fallback
    -- Items come after every buff: the macro reaches them only with no fallback.
    local item, soonItem
    if not fallback then
        item, soonItem = internal.ItemChoice(module.db, hidden) -- Items.lua's
    end
    local mouseover, soonMouse
    if not forReminder then
        mouseover, soonMouse = mouse.buff(members, wideFor)
    end
    return targetChoice, fallback, target,
        min(soonTarget or huge, soonOwn or huge, soonGroup, soonItem or huge, soonMouse or huge),
        item, mouseover
end

-- `sameGroup`: what's kept of the group (groupReads.look) still holds, as only the unit under the mouse
-- or one member changed. Never for longer than RANGE_RECHECK after it was read.
function refresh(targetChanged, sameGroup)
    if not (sameGroup and groupReads.readAt and GetTime() - groupReads.readAt < RANGE_RECHECK) then
        groupReads.forget()
    end
    if not module.enabled or not playerClass then
        return
    end
    if inFight() then
        if targetChanged then
            checkInCombat()
        end
        return
    end
    if fightState.near() then
        return -- what was read before stands; ADDON_RESTRICTION_STATE_CHANGED looks again
    end
    if not ns.Macros.Ready() then
        return
    end
    if not ranks then
        local complete
        ranks, complete = Spellbook.Ranks()
        incomplete = not complete
    end
    local hidden = reminder and hiddenBuffs()
    local fullRead = not groupReads.readAt
    groupReads.readAt = groupReads.readAt or GetTime()
    local targetChoice, fallback, target, soonest, item, mouseover = choose(hidden)
    if not buffsGroup() then
        groupReads.timer:Cancel()
        groupReads.forget()
    elseif fullRead then
        groupReads.timer:Start(RANGE_RECHECK, function() refresh() end)
    end
    local combat = not fallback and combatChoice() or nil
    local text, first = body(targetChoice and targetChoice.cast, fallback, item, combat, mouseover)
    if internal.WriteBuff(text) then
        lastBody = text
        written = { target = target or false, self = fallback and fallback.cast or false,
            selfUnit = fallback and fallback.unit, combat = combat and combat.cast or false,
            item = item and item.item or false, mouseover = first }
        if first then
            mouse.leave:Start(DELAY, mouse.checkLeave)
        end
        if not module.db.smartBuffKeyOnly then
            macros.Mark(NAME, not (target or fallback or item or first) and "none" or nil)
        end
    end
    -- The Reminder Button ignores mouseover and can advance past a spell the macro still casts.
    shown = targetChoice or fallback or item
    if not ns.AurasReadable() then
        shown = petChoice(hidden) or nil -- the rest may be there: only the pet can still be told
    elseif hidden and shown and hidden[shown.buff] then
        local hiddenTarget, hiddenFallback, _, soonHidden, hiddenItem = choose(hidden, true)
        shown = hiddenTarget or hiddenFallback or hiddenItem
        soonest = min(soonest, soonHidden)
    end
    shown = shown or reminder and internal.CampChoice(module.db, hidden) or nil
    -- In combat, a rage buff the macro casts there, with its cost read now.
    fightShown = nil
    if combat and combat.power then
        local cost, share = powerCost(combat.name, combat.power)
        fightShown = { cast = combat.cast, name = combat.name, id = combat.id, unit = "player",
            power = combat.power, ends = combat.ends, length = combat.length, instance = combat.instance,
            spells = combat.spells, cost = cost, share = share }
    end
    if reminder then
        syncReminder()
    end
    lookAgain(soonest)
end

-- The buffs hidden for their time, the first of them shown again when it's up (once combat ends,
-- in combat, by PLAYER_REGEN_ENABLED's refresh).
local function watchHidden()
    local set, soonest = hiddenBuffs()
    -- Only those hidden until the reload: nothing to wait for.
    if set and soonest < huge then
        dismissTimer:Start(soonest + 0.1, function()
            watchHidden()
            refresh()
        end)
    else
        dismissTimer:Cancel()
    end
end

-- A right click on the Reminder Button hides its buff, on the press's up only: it hears both.
-- Never in combat, where the game hides it.
function onReminderClick(self, button, down)
    if button ~= "RightButton" or down or not shown or not reminderOn() or InCombatLockdown() then
        return
    end
    local minutes = module.db.smartBuffDismiss
    dismissed[shown.buff] = minutes >= DISMISS_RELOAD and huge or GetTime() + minutes * 60
    watchHidden()
    refresh()
    -- The tooltip follows: the next buff's, or none with nothing left to show.
    if GameTooltip:IsOwned(self) then
        if shown then
            onReminderEnter(self)
        else
            GameTooltip:Hide()
        end
    end
end

local function forgetHidden()
    dismissed = {}
    dismissTimer:Cancel()
end

-- Whatever changed may change what the group gets too, and the mouse may move before this settles.
local queue
do
    local settle = Frames.Coalesce(refresh, DELAY, module)
    function queue()
        groupReads.forget()
        settle()
    end
end

-- As combat ends: the macro and the button are written again for out of combat, the button's face
-- back at full alpha whatever the fight left it at. What it showed before the fight may be over, so
-- it shows nothing until the refresh has looked.
local function onCombatEnd()
    fightState.on = false
    fightTimer:Cancel()
    shown = nil
    if reminder then
        syncReminder()
    end
    queue()
end

-- Slots change in bursts (a stance, a drag), and only the button's key text cares.
local keyChanged = Frames.Coalesce(function()
    if reminder and module.db.smartBuffKey then
        syncReminder()
    end
end, 0.2, module)

-- Recheck ownership after external edits. Our own EditMacro needs no refresh.
local function onMacros()
    if not module.db.smartBuffKeyOnly and not (lastBody and ns.Macros.Holds(NAME, lastBody)) then
        queue()
    end
end

local function onTarget()
    if InCombatLockdown() then
        refresh(true) -- the warning has to come with the target, not after a wait
    else
        queue()
    end
end

-- A new unit needs its own rank before the next key press.
do
    local function changed()
        if not inFight() and givesOthers() and (GetCVarBool("enableMouseoverCast")
            or written and written.mouseover) then
            refresh(nil, true)
        end
    end
    module:OnWhile("smartBuffMouseover", {
        UPDATE_MOUSEOVER_UNIT = changed,
        UPDATE_BINDINGS = changed,
        CVAR_UPDATE = function(_, name)
            if name == "enableMouseoverCast" then
                changed()
            end
        end,
        UNIT_AURA = function(_, unit)
            if ns.IsText(unit) and unit == "mouseover" and not inFight()
                and GetCVarBool("enableMouseoverCast") then
                queue()
            end
        end,
        UNIT_SPELLCAST_SUCCEEDED = function(_, unit)
            if written and written.mouseover and ns.IsText(unit) and unit == "player" and not inFight() then
                queue()
            end
        end,
    })
end

-- In combat your own auras also tell whether the rage buff on the Reminder Button is still up.
local function onAura(_, unit, info)
    if unit == "player" and fightShown and inFight() then
        onFightAura(info)
    end
    queue()
end

local function onSpells()
    ranks = nil
    queue()
end

local function onLevel(_, newLevel)
    if ns.IsNumber(newLevel) then
        internal.SeeLevel(newLevel) -- Food Buff's best food, before UnitLevel says so
    end
    onSpells()
end

-- Elixirs and Stones, Food Buff, and Sleeping Bag: what's in your bags, the bag's cooldown, and an
-- item's name loading.
local function onItems()
    queue()
end

module:OnWhile(function(db) return db.smartBuffElixirs or db.smartBuffFood or db.smartBuffBag end, {
    BAG_UPDATE_DELAYED = onItems,
    BAG_UPDATE_COOLDOWN = onItems,
    GET_ITEM_INFO_RECEIVED = onItems,
})

-- Elixirs and Stones: a weapon put on or taken off, or its temporary buff put on or run out (which
-- the game tells as your inventory changing).
module:OnWhile("smartBuffElixirs", {
    PLAYER_EQUIPMENT_CHANGED = function()
        queue()
    end,
    UNIT_INVENTORY_CHANGED = function(_, unit)
        if ns.IsText(unit) and unit == "player" then
            queue()
        end
    end,
})

-- Campfire Buffs: into and out of an instance, and dead or back. Its aura is heard with your others.
module:OnWhile(function(db) return db.smartBuffReminder and db.smartBuffCampfire end, {
    PLAYER_ENTERING_WORLD = onItems,
    PLAYER_DEAD = onItems,
    PLAYER_ALIVE = onItems,
    PLAYER_UNGHOST = onItems,
})

local function onLoaded()
    if incomplete then
        ranks = nil
        queue()
    end
end

-- Summon Your Pet: what the game tells of your pet.

-- A pet came out or went away. Out: whatever was learned of it being gone is over.
local function onPet()
    if isTrue(UnitExists("pet")) then
        local state = petState()
        state.dismissed = nil
        if playerClass == "HUNTER" then
            state.hasPet = true
            petDead = isTrue(UnitIsDead("pet"))
        end
    end
    queue()
end

-- The summon you cast is the one remembered; Dismiss Pet is a dismiss on purpose.
local function onPetCast(_, _, _, spellID)
    if not ns.IsNumber(spellID) then
        return
    end
    local class, state = PETS[playerClass], petState()
    if spellID == class.dismiss then
        state.dismissed = true
    elseif spellID == class.revive then
        petDead = false
    else
        for _, id in ipairs(class.demons or {}) do
            if id == spellID then
                state.demon = id
            end
        end
    end
    queue()
end

-- The pet frame's Dismiss for a Warlock's demon (UnitPopupPetDismissButtonMixin: PetDismiss, or
-- Dismiss Pet's cast for a Hunter, heard above).
local function onPetDismiss()
    petState().dismissed = true
    queue()
end

-- Abandoned: a Hunter has no pet until one is seen out again.
local function onPetAbandon()
    local state = petState()
    state.dismissed = nil
    if playerClass == "HUNTER" then
        state.hasPet = false
    end
    queue()
end

-- The game's own red errors when Call Pet or Revive Pet fails, in the player's language
-- (GlobalStrings, wowf build 1.60.1.71139): the pet is dead, there's none to call, or it isn't dead.
local function onPetError(_, _, message)
    if playerClass ~= "HUNTER" or not (ns.IsText(message, true)) then
        return
    end
    if message == PETTAME_DEAD or message == ERR_PET_SPELL_DEAD
        or message == SPELL_FAILED_CUSTOM_ERROR_63 then
        petDead = true
    elseif message == PETTAME_NOTDEAD then
        petDead = false
    elseif message == PETTAME_NOPETAVAILABLE then
        petState().hasPet = false
    else
        return
    end
    queue()
end

-- When you can't have a pet out: dead, mounted, on a flight, in a vehicle. And a Warlock's Soul
-- Shards, which pay for a demon.
local PET_EVENTS = { "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_MOUNT_DISPLAY_CHANGED",
    "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED", "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE",
    "PLAYER_ENTERING_WORLD" }
local settleTimer = Frames.Timer(module)

-- Each of those gives the pet a moment to come back by itself before it's asked for, and looks
-- again once that's over.
local function onPetBusy()
    petSettle = GetTime() + PET_SETTLE
    settleTimer:Start(PET_SETTLE + 0.1, function() refresh() end)
    queue()
end

local function watchPet(self)
    if not PETS[playerClass] then
        return
    end
    onPetBusy() -- at login, the pet comes out a moment after you
    self:OnUnit("UNIT_PET", { "player" }, onPet)
    self:OnUnit("UNIT_SPELLCAST_SUCCEEDED", { "player" }, onPetCast)
    self:On("UI_ERROR_MESSAGE", onPetError)
    self:Hook("PetDismiss", onPetDismiss)
    self:Hook("PetAbandon", onPetAbandon)
    for _, event in ipairs(PET_EVENTS) do
        if ns.HasEvent(event) then
            self:On(event, onPetBusy)
        end
    end
    if playerClass == "WARLOCK" then
        self:On("BAG_UPDATE_DELAYED", queue)
    end
end

-- With Buff Your Group: the group's auras and members coming back online. Slower to settle than
-- your own, since a raid's auras change all the time. Members joining and leaving, and who is
-- marked a tank, are heard either way: Tank Buffs' "you with no tank" hangs on them.
local queueGroup = Frames.Coalesce(function() refresh(nil, true) end, GROUP_DELAY, module)

local function onRoster()
    groupReads.forget()
    queueGroup()
end

local function onGroupAura(_, unit)
    -- Unfiltered, so the unit token itself is checked: a party or raid member's, not yours.
    if ns.IsText(unit, true) and (unit:sub(1, 5) == "party" or unit:sub(1, 4) == "raid") then
        if IsInRaid() and unit:find("^party%d") then
            groupReads.forget() -- kept by raid unit: which one this is isn't known
        else
            groupReads.kept[unit] = nil
        end
        queueGroup()
    end
end

module:OnWhile("smartBuffGroup", {
    UNIT_AURA = onGroupAura,
    UNIT_CONNECTION = onRoster,
})

function module:OnReady()
    queue()
end

function module:OnEnable()
    if not (Spellbook.Available() and C_Spell.GetSpellName) then
        return
    end
    if not module.db.smartBuffKeyOnly then
        macros.Want(NAME)
    end
    playerClass = classOf("player")
    ranks, written, lastBody = nil, nil, nil
    internal.SeeLevel(nil)
    -- A plain button, not a secure one: it only shows text, so a click in combat is fine, and the
    -- /cast after it in the macro still works. Made once; it does nothing while the part is off.
    if not button then
        button = CreateFrame("Button", BUTTON_NAME)
        button:SetScript("OnClick", explain)
    end
    internal.Face.SeeMoving()
    self:On("PLAYER_TARGET_CHANGED", onTarget)
    local units = { "player", "target" }
    self:OnUnit("UNIT_AURA", units, onAura)
    self:OnUnit("UNIT_LEVEL", units, onAura)
    self:On("SPELLS_CHANGED", onSpells)
    self:On("LEARNED_SPELL_IN_SKILL_LINE", onSpells)
    self:On("PLAYER_LEVEL_UP", onLevel)
    self:On("SPELL_DATA_LOAD_RESULT", onLoaded)
    fightState.on = InCombatLockdown() and true or false
    self:On("PLAYER_REGEN_ENABLED", onCombatEnd)
    self:On("PLAYER_REGEN_DISABLED", onCombatStart)
    -- Auras withheld, or read again: no aura of yours need change for it.
    if ns.HasEvent("ADDON_RESTRICTION_STATE_CHANGED") then
        self:On("ADDON_RESTRICTION_STATE_CHANGED", queue)
    end
    -- A rage buff on the Reminder Button in combat: your rage, and your casts of it.
    if hasPowerBuffs() then
        self:OnUnit("UNIT_POWER_FREQUENT", { "player" }, onFightPower)
        self:OnUnit("UNIT_SPELLCAST_SUCCEEDED", { "player" }, onFightCast)
    end
    self:On("UPDATE_MACROS", onMacros)
    -- The key on the Reminder Button: rebound, or the macro moved to another action button.
    self:On("UPDATE_BINDINGS", keyChanged)
    self:On("ACTIONBAR_SLOT_CHANGED", keyChanged)
    if ns.HasEvent("TRAIT_CONFIG_UPDATED") then
        self:On("TRAIT_CONFIG_UPDATED", queue)
    end
    -- A raid's Main Tank is set with a roster update; a role has its own event.
    self:On("GROUP_ROSTER_UPDATE", onRoster)
    if ns.HasEvent("PLAYER_ROLES_ASSIGNED") then
        self:On("PLAYER_ROLES_ASSIGNED", onRoster)
    end
    watchPet(self)
    wantReminder()
    queue()
end

function module:OnDisable()
    written, ranks, lastBody, shown, fightShown = nil, nil, nil, nil, nil
    fightState.on = false
    groupReads.forget()
    forgetHidden()
    macros.Release(NAME)
    ns.AfterCombat(internal.ClearBuffKey)
    wantReminder()
end

function module:OnOptionChanged(key)
    if key == "smartBuffKeyOnly" then
        lastBody, written = nil, nil
        if module.db.smartBuffKeyOnly then
            -- Cancel pending pickup and adoption as well as action bar feedback.
            macros.Release(NAME)
        else
            macros.Want(NAME)
        end
        ns.AfterCombat(internal.ClearBuffKey)
        queue()
    elseif key == "smartBuffReminder" then
        forgetHidden()
        wantReminder()
        queue()
    elseif key == "smartBuffBackground" or key == "smartBuffBorder" or key == "smartBuffOpacity"
        or key == "smartBuffBorderStyle" or key == "smartBuffBorderSize"
        or key == "smartBuffKey" or key == "smartBuffReminderWhen"
        or key == "smartBuffHideMoving" or key == "smartBuffHideResting" or key == "smartBuffHideMounted"
        or key == "smartBuffFeedback" or key == "smartBuffTextWidth"
        or key == "smartBuffIconStyle" or key == "smartBuffGlow"
        or key == "smartBuffOutline" or key == "smartBuffSmooth" then
        if key == "smartBuffHideMoving" then
            internal.Face.SeeMoving() -- its events weren't heard while it was off
        end
        if reminder then
            syncReminder()
        end
    elseif key == "smartBuffScale" then
        -- Set on the Settings page; Edit Mode's slider places it by itself.
        if reminder then
            placeReminder()
        end
    elseif key == "smartBuffMouseover" or key == "smartBuffRecast"
        or key == "smartBuffGroup" or key == "smartBuffWide"
        or key == "smartBuffWideMin" or key == "smartBuffTanks" or key == "smartBuffNPCs"
        or key == "smartBuffPet" or key == "smartBuffCombat" or key == "smartBuffElixirs" or key == "smartBuffFood"
        or key == "smartBuffFoodLeveling" or key == "smartBuffBag" or key == "smartBuffBagStacks"
        or key == "smartBuffCampfire" or key == "smartBuffCampfireLeveling" then
        queue()
    end
end

-- /fpp buffs: how Smart Buff judges your friendly target (or you), to find why it picks what it does.
ns.AddCommand("buffs", "", L.SMARTBUFF_COMMAND, function()
    -- Why Summon Your Pet casts nothing.
    local PET_WHY = {
        off = L.SMARTBUFF_DIAG_PET_OFF,
        out = L.SMARTBUFF_DIAG_PET_OUT,
        busy = L.SMARTBUFF_DIAG_PET_BUSY,
        dismissed = L.SMARTBUFF_DIAG_PET_DISMISSED,
        none = L.SMARTBUFF_DIAG_PET_NONE,
        unknown = L.SMARTBUFF_DIAG_PET_UNKNOWN,
    }
    if not (module.enabled and playerClass) then
        ns.Print(L.SMARTBUFF_DIAG_OFF)
        return
    end
    if not ranks then
        ranks = Spellbook.Ranks()
    end
    local unit = givesOthers() and friendlyTarget() and "target" or "player"
    local isSelf = unit == "player"
    local auras = aurasOf(unit)
    local trace = {}
    pick(unit, isSelf, auras, trace)
    local name = UnitName(unit)
    name = ns.IsText(name, true) and name or unit
    ns.Print(format(L.SMARTBUFF_DIAG_UNIT, name, classOf(unit) or "?", trace.kind or "?",
        trace.mana and L.SMARTBUFF_DIAG_MANA or L.SMARTBUFF_DIAG_NO_MANA))
    for _, line in ipairs(trace) do
        local state = line.matched
            and format(line.mine and L.SMARTBUFF_DIAG_HAS_MINE or L.SMARTBUFF_DIAG_HAS,
                line.matched)
            or line.notFor and L.SMARTBUFF_DIAG_NOT_FOR
            or line.inCombat and L.SMARTBUFF_DIAG_IN_COMBAT
            or L.SMARTBUFF_DIAG_MISSING
        ns.Print(format(L.SMARTBUFF_DIAG_BUFF, line.name,
            line.low and L.SMARTBUFF_DIAG_TOO_LOW
                or line.rank == 0 and L.SMARTBUFF_DIAG_NO_RANKS
                or line.rank and format(L.SMARTBUFF_DIAG_RANK, line.rank)
                or L.SMARTBUFF_DIAG_UNKNOWN,
            line.suits and L.SMARTBUFF_DIAG_SUITS or L.SMARTBUFF_DIAG_FALLBACK, state))
    end
    for group, held in pairs(trace.full or {}) do
        -- Yours that doesn't suit them is replaced only when the macro casts something now.
        local text = held.suits and L.SMARTBUFF_DIAG_FULL
            or trace.cast and L.SMARTBUFF_DIAG_REPLACE or L.SMARTBUFF_DIAG_KEEP
        ns.Print(format(text, group, held.name))
    end
    ns.Print(format(L.SMARTBUFF_DIAG_CASTS, trace.cast or L.SMARTBUFF_DIAG_NOTHING))
    if PETS[playerClass] then
        local pet, why = petChoice(nil)
        ns.Print(format(L.SMARTBUFF_DIAG_PET, pet and pet.cast or PET_WHY[why] or tostring(why)))
    end
    if not auras then
        ns.Print(L.SMARTBUFF_DIAG_NO_AURAS)
        return
    end
    local names = {}
    for aura in pairs(auras) do
        names[#names + 1] = aura
    end
    sort(names)
    ns.Print(format(L.SMARTBUFF_DIAG_AURAS, #names > 0 and concat(names, ", ")
        or L.SMARTBUFF_DIAG_NOTHING))
end, "SmartBuff")

module.actions = { {
    name = L.SMARTBUFF_PICKUP, button = L.MACROS_PICKUP_BUTTON,
    description = L.SMARTBUFF_PICKUP_DESC,
    shown = function(db) return not db.smartBuffKeyOnly end,
    fn = function()
        if module.db.smartBuffKeyOnly then
            return
        end
        macros.Pickup(NAME, function()
            ranks = nil
            refresh()
        end)
    end,
} }
