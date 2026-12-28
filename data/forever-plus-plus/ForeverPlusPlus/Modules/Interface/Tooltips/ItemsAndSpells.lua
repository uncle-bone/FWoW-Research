-- Tooltips' Icons and Quality Border: an item's, spell's, buff's, or mount's icon before its name, and an
-- item tooltip's border in its quality's color.
local _, ns = ...

local _G, type, setmetatable, select = _G, type, setmetatable, select
local Enum, C_Item, GameTooltip, C_Spell = Enum, C_Item, GameTooltip, C_Spell
local GetActionInfo, C_MountJournal, C_PetJournal = GetActionInfo, C_MountJournal, C_PetJournal

local L = ns.L
local readable = ns.IsReadable
local leftLine = ns.Text.LeftLine

local internal = ns.modules.Tooltips.internal
local module = ns.modules.Tooltips:NewPart({
    key = "iconsBorder", name = L.TOOLTIPS_ICONS, description = L.TOOLTIPS_ICONS_DESC,
    section = L.TOOLTIPS_ICONS,
}, {
    nameIcon = true, -- an item's or spell's icon before its name
    itemBorder = true,
})

module:AddOptions({
    { key = "nameIcon", name = L.TOOLTIPS_NAME_ICON, description = L.TOOLTIPS_NAME_ICON_DESC,
        added = "1.10.0" },
    { key = "itemBorder", name = L.TOOLTIPS_ITEM_BORDER, description = L.TOOLTIPS_ITEM_BORDER_DESC },
})

-- Icon by Name: an item's or spell's icon before its name, at the height of the text. The name
-- is Blizzard's line (or a module's, with an upgrade arrow at its right), written again with the
-- icon in front. Its text comes from the tooltip's data, never the tooltip, and only when it can
-- be read.
local function nameIcon(tooltip, data, icon, known)
    local lines = readable(data.lines) and type(data.lines) == "table" and data.lines
    local first = lines and lines[1]
    -- The name from the tooltip's data, or the one the caller already has for a tooltip whose
    -- data doesn't hold it (a macro's).
    local name = first and first.leftText
    if not ns.IsText(name, true) then
        name = known
    end
    if not (icon and readable(icon) and ns.IsText(name, true)) then
        return
    end
    -- Blizzard numbers each line it adds. A name a module drew in its place has no number: it's
    -- the first line, except on a tooltip that opens with a line of its own ("Currently
    -- Equipped" on the ones that compare gear), which is left alone.
    local index = first and first.lineIndex
    if not ns.IsNumber(index) then
        if tooltip ~= GameTooltip and tooltip ~= _G.ItemRefTooltip then
            return
        end
        index = 1
    end
    local line = leftLine(tooltip, index)
    if line then
        line:SetText("|T" .. icon .. ":0|t " .. name)
    end
end

-- The icon of the spell, or else the item, called `name`: a spell the character knows and an
-- item the client has seen are found by name. Nil for a name that's neither, or can't be read.
local function iconByName(name)
    if not ns.IsText(name, true) then
        return nil
    end
    name = ns.Text.Plain(name)
    local icon = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(name)
    if not icon and C_Item.GetItemInfoInstant then
        icon = select(5, C_Item.GetItemInfoInstant(name))
    end
    return icon
end

local function onSpell(tooltip, data)
    if not (module.db.nameIcon and data and C_Spell and C_Spell.GetSpellTexture) then
        return
    end
    local id = data.id
    if readable(id) and id then
        nameIcon(tooltip, data, C_Spell.GetSpellTexture(id))
    else
        -- A spell tooltip with no ID of its own (a macro's, on some clients): by its name.
        local lines = readable(data.lines) and type(data.lines) == "table" and data.lines
        nameIcon(tooltip, data, iconByName(lines and lines[1] and lines[1].leftText))
    end
end

-- A toy: an item with a tooltip kind of its own (seen in game 2026-11-26: a toy got no icon from
-- the item call). Its ID is the item's; failing that, the item is found by the tooltip's name.
local function onToy(tooltip, data)
    if not (module.db.nameIcon and data) then
        return
    end
    local id = data.id
    local icon = readable(id) and id and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
    if not icon then
        local lines = readable(data.lines) and type(data.lines) == "table" and data.lines
        icon = iconByName(lines and lines[1] and lines[1].leftText)
    end
    nameIcon(tooltip, data, icon)
end

-- After the game fills a tooltip with a toy, by its item: the same again from the item itself,
-- as onSetAction does for a macro, in case the toy tooltip's own post call changes nothing either.
local function onSetToy(tooltip, itemID)
    if not (module.db.nameIcon and readable(itemID) and itemID and C_Item.GetItemIconByID) then
        return
    end
    local icon = C_Item.GetItemIconByID(itemID)
    local name = C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID)
    local line = leftLine(tooltip, 1)
    if line and icon and readable(icon) and ns.IsText(name, true) then
        line:SetText("|T" .. icon .. ":0|t " .. name)
        tooltip:Show()
    end
end

-- Writes the first line of a tooltip the game has just filled: `name` with `icon` in front. The
-- name is wider by its icon, so the tooltip sizes itself again.
local function writeName(tooltip, icon, name)
    local line = leftLine(tooltip, 1)
    if line and icon and readable(icon) and ns.IsText(name, true) then
        line:SetText("|T" .. icon .. ":0|t " .. name)
        tooltip:Show()
    end
end

-- A mount's icon and name from the spell that summons it: the journal's, or else the spell's own.
local function mountBySpell(spellID)
    local journal = C_MountJournal
    if journal and journal.GetMountFromSpell and journal.GetMountInfoByID then
        local mountID = journal.GetMountFromSpell(spellID)
        if mountID then
            local name, _, icon = journal.GetMountInfoByID(mountID)
            if icon then
                return icon, name
            end
        end
    end
    if C_Spell and C_Spell.GetSpellTexture then
        return C_Spell.GetSpellTexture(spellID), C_Spell.GetSpellName and C_Spell.GetSpellName(spellID)
    end
end

-- A mount: one more tooltip kind of its own (seen in game 2026-11-26: no icon). After the game
-- fills the tooltip from the mount's spell, and from the mount tooltip's own post call, whose ID
-- may be the mount's or its spell's.
local function onSetMount(tooltip, spellID)
    if module.db.nameIcon and readable(spellID) and spellID then
        writeName(tooltip, mountBySpell(spellID))
    end
end

local function onMount(tooltip, data)
    if not (module.db.nameIcon and data) then
        return
    end
    local id = data.id
    local icon
    if readable(id) and id then
        if C_MountJournal and C_MountJournal.GetMountInfoByID then
            icon = select(3, C_MountJournal.GetMountInfoByID(id))
        end
        icon = icon or (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id)) or nil
    end
    if not icon then
        local lines = readable(data.lines) and type(data.lines) == "table" and data.lines
        icon = iconByName(lines and lines[1] and lines[1].leftText)
    end
    nameIcon(tooltip, data, icon)
end

-- A companion pet: the same, from the pet journal. A pet the player named shows that name.
local function onSetPet(tooltip, petID)
    if not (module.db.nameIcon and readable(petID) and petID and C_PetJournal and C_PetJournal.GetPetInfoByPetID) then
        return
    end
    local _, customName, _, _, _, _, _, name, icon = C_PetJournal.GetPetInfoByPetID(petID)
    writeName(tooltip, icon, ns.IsText(customName, true) and customName or name)
end

local function onPet(tooltip, data)
    if not (module.db.nameIcon and data and C_PetJournal and C_PetJournal.GetPetInfoBySpeciesID) then
        return
    end
    local id = data.id
    if readable(id) and id then
        local _, icon = C_PetJournal.GetPetInfoBySpeciesID(id)
        nameIcon(tooltip, data, icon)
    end
end

-- When the tooltip shows: the icon again, for the kinds whose own post call leaves the name as it
-- was. A macro's did (only writing it after the game had finished with the tooltip worked), and a
-- mount's and a pet's did too (dumped in game 2026-11-26: types 10 and 9, and still no icon). The
-- game shows the tooltip as the last thing it does to it, so this is after everything. Each
-- tooltip's data gets it once; writing the name shows the tooltip again, which ends here.
local iconDone = setmetatable({}, { __mode = "k" }) -- tooltip -> the data it was last done for

local function onShowIcon(tooltip)
    if not (module.db.nameIcon and tooltip.GetPrimaryTooltipData) then
        return
    end
    local data = tooltip:GetPrimaryTooltipData()
    if type(data) ~= "table" or iconDone[tooltip] == data then
        return
    end
    local kind, id = data.type, data.id
    if not readable(kind) then
        return
    end
    local types = Enum.TooltipDataType
    local icon, name
    if kind == (types.Macro or 25) then
        local owner = tooltip.GetOwner and tooltip:GetOwner()
        local slot, shown, subType
        if type(owner) == "table" then
            slot, shown, subType = ns.ActionButtons.Content(owner)
        end
        if slot == "macro" and shown then
            if readable(subType) and subType == "item" then
                icon = C_Item.GetItemIconByID and C_Item.GetItemIconByID(shown)
                name = C_Item.GetItemNameByID and C_Item.GetItemNameByID(shown)
            elseif C_Spell and C_Spell.GetSpellTexture then
                icon = C_Spell.GetSpellTexture(shown)
                name = C_Spell.GetSpellName and C_Spell.GetSpellName(shown)
            end
        end
    elseif kind == types.Toy then
        if readable(id) and id and C_Item.GetItemIconByID then
            icon = C_Item.GetItemIconByID(id)
            name = C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
        end
    elseif kind == types.Mount then
        -- The ID may be the mount's or its spell's: the journal is asked both ways.
        if readable(id) and id then
            if C_MountJournal and C_MountJournal.GetMountInfoByID then
                local mountName, _, mountIcon = C_MountJournal.GetMountInfoByID(id)
                icon, name = mountIcon, mountName
            end
            if not icon then
                icon, name = mountBySpell(id)
            end
        end
    elseif kind == types.CompanionPet then
        if readable(id) and id and C_PetJournal and C_PetJournal.GetPetInfoBySpeciesID then
            name, icon = C_PetJournal.GetPetInfoBySpeciesID(id)
        end
    else
        return
    end
    iconDone[tooltip] = data
    -- The name the tooltip shows, when its data has it: the game's own wording, a named pet's
    -- name. Then whatever shows it also finds its icon, when nothing above did.
    local lines = readable(data.lines) and type(data.lines) == "table" and data.lines
    local shownName = lines and lines[1] and lines[1].leftText
    if ns.IsText(shownName, true) then
        name = shownName
        -- A pet's tooltip has no ID on this client (dumped in game 2026-11-26: nil, with the
        -- pet's name on its first line): the journal finds the pet by that name.
        if not icon and kind == types.CompanionPet and C_PetJournal and C_PetJournal.FindPetIDByName
            and C_PetJournal.GetPetInfoBySpeciesID then
            local speciesID = C_PetJournal.FindPetIDByName(ns.Text.Plain(shownName))
            if speciesID then
                icon = select(2, C_PetJournal.GetPetInfoBySpeciesID(speciesID))
            end
        end
        icon = icon or iconByName(shownName)
    end
    writeName(tooltip, icon, name)
end

-- A buff or debuff: a spell with a tooltip kind of its own. Its ID can be secret in combat, and
-- then it gets no icon.
local function onAura(tooltip, data)
    if not (module.db.nameIcon and data and C_Spell and C_Spell.GetSpellTexture) then
        return
    end
    local id = data.id
    if readable(id) and id then
        nameIcon(tooltip, data, C_Spell.GetSpellTexture(id))
    end
end

-- A macro on an action bar that shows a spell's or item's tooltip (#showtooltip): its tooltip is a
-- macro's, not a spell's or item's, and what it shows is named on its first line. Probe: the
-- first line's tooltipType and tooltipID are how Mainline's own TooltipUtil tells which spell or
-- item a macro's tooltip displays; unseen on this client, so each is checked before it's used.
local function onMacro(tooltip, data)
    if not (module.db.nameIcon and data) then
        return
    end
    -- The action button the tooltip belongs to says what its macro shows: the slot's ID is that
    -- spell or item, not the macro (ActionButtons.Content). This client's macro tooltip data
    -- doesn't say (seen in game 2026-11-26: type 25, and Smart Buff's macro got no icon from it).
    local owner = tooltip.GetOwner and tooltip:GetOwner()
    if type(owner) == "table" then
        local kind, id, subType = ns.ActionButtons.Content(owner)
        if kind == "macro" and id then
            if readable(subType) and subType == "item" then
                if C_Item.GetItemIconByID then
                    nameIcon(tooltip, data, C_Item.GetItemIconByID(id),
                        C_Item.GetItemNameByID and C_Item.GetItemNameByID(id))
                end
                return
            elseif C_Spell and C_Spell.GetSpellTexture then
                local icon = C_Spell.GetSpellTexture(id)
                if icon then
                    nameIcon(tooltip, data, icon, C_Spell.GetSpellName and C_Spell.GetSpellName(id))
                    return
                end
            end
        end
    end
    local lines = readable(data.lines) and type(data.lines) == "table" and data.lines
    local first = lines and lines[1]
    local kind, id = first and first.tooltipType, first and first.tooltipID
    if readable(kind) and readable(id) and kind and id then
        if kind == Enum.TooltipDataType.Spell and C_Spell and C_Spell.GetSpellTexture then
            nameIcon(tooltip, data, C_Spell.GetSpellTexture(id))
            return
        elseif kind == Enum.TooltipDataType.Item and C_Item.GetItemIconByID then
            nameIcon(tooltip, data, C_Item.GetItemIconByID(id))
            return
        end
    end
    -- Not on an action bar: the tooltip's first line is the spell's or item's name.
    nameIcon(tooltip, data, iconByName(first and first.leftText))
end

-- After the game fills a tooltip from an action bar slot: a macro's again, from the slot itself.
-- The slot says "macro", the spell or item it shows, and which of the two (dumped in game
-- 2026-11-26: "macro", 11550, "spell" for Smart Buff's macro showing Battle Shout), and yet the
-- macro tooltip's own post call put no icon on it, so this doesn't lean on that call at all. The
-- name is written whole, so an icon already there isn't doubled.
local function onSetAction(tooltip, slot)
    if not (module.db.nameIcon and readable(slot) and slot and GetActionInfo) then
        return
    end
    local kind, id, subType = GetActionInfo(slot)
    if not (readable(kind) and readable(id) and kind == "macro" and id) then
        return
    end
    local icon, name
    if readable(subType) and subType == "item" then
        icon = C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
        name = C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    elseif C_Spell and C_Spell.GetSpellTexture then
        icon = C_Spell.GetSpellTexture(id)
        name = C_Spell.GetSpellName and C_Spell.GetSpellName(id)
    end
    local line = leftLine(tooltip, 1)
    if line and icon and readable(icon) and ns.IsText(name, true) then
        line:SetText("|T" .. icon .. ":0|t " .. name)
        tooltip:Show() -- the name is wider by its icon: the tooltip sizes itself again
    end
end

local function onItem(tooltip, data)
    if data and module.db.nameIcon and C_Item.GetItemIconByID then
        local id = ns.ItemTooltip.ItemID(data)
        if id then
            nameIcon(tooltip, data, C_Item.GetItemIconByID(id))
        end
    end
    if not (module.db.itemBorder and data and C_Item.GetItemQualityByID) then
        return
    end
    local item = ns.ItemTooltip.ItemID(data)
    if not item and readable(data.hyperlink) then
        item = data.hyperlink
    end
    -- A module that draws this item's border in a color of its own has the tooltip's too.
    if item then
        local r, g, b = ns.ItemTooltip.BorderColor(item)
        if r then
            internal.SetBorder(tooltip, r, g, b)
            return
        end
    end
    local quality = item and C_Item.GetItemQualityByID(item)
    if readable(quality) and quality and C_Item.GetItemQualityColor then
        local r, g, b = C_Item.GetItemQualityColor(quality)
        if r then
            internal.SetBorder(tooltip, r, g, b)
        end
    end
end

function module:OnEnable()
    self:TooltipPostCall(Enum.TooltipDataType.Item, onItem)
    self:TooltipPostCall(Enum.TooltipDataType.Spell, onSpell)
    -- A macro's tooltip is type 25 on this client (dumped in game 2026-11-26), whether or not
    -- its Enum names it.
    self:TooltipPostCall(Enum.TooltipDataType.Macro or 25, onMacro)
    self:Hook(GameTooltip, "SetAction", onSetAction)
    self:TooltipPostCall(Enum.TooltipDataType.Toy, onToy)
    self:Hook(GameTooltip, "SetToyByItemID", onSetToy)
    self:TooltipPostCall(Enum.TooltipDataType.Mount, onMount)
    self:Hook(GameTooltip, "SetMountBySpellID", onSetMount)
    self:TooltipPostCall(Enum.TooltipDataType.CompanionPet, onPet)
    self:Hook(GameTooltip, "SetCompanionPet", onSetPet)
    self:Hook(GameTooltip, "Show", onShowIcon)
    self:TooltipPostCall(Enum.TooltipDataType.UnitAura, onAura)
end
