local _, addonTable = ...
local Priest = addonTable.Priest
local MaxDps = _G.MaxDps
if not MaxDps then return end

local Discipline = {}

function Priest:Discipline()
    if MaxDps:SmartAoe() <= 1 then
        if (not MaxDps.IsTrackedAuraActive(14914)) and not MaxDps.IsSpellOnCooldown(14914, true) then return 14914 end --  Holy Fire
        if not MaxDps.IsSpellOnCooldown(14751, true) then return 14751 end --  Inner Focus
        if not MaxDps.IsSpellOnCooldown(585, true) then return 585 end --  Smite
        if not MaxDps.IsSpellOnCooldown(402174, true) then return 402174 end --  Penance
        if (not MaxDps.IsTrackedAuraActive(589) and (MaxDps.Power("mana") >= 30)) and not MaxDps.IsSpellOnCooldown(589, true) then return 589 end --  Shadow Word: Pain
        if ((MaxDps.Power("mana") >= 20)) and not MaxDps.IsSpellOnCooldown(585, true) then return 585 end --  Smite
    end

    if MaxDps:SmartAoe() >= 2 then
        if not MaxDps.IsSpellOnCooldown(15237, true) then return 15237 end --  Holy Nova
        if (not MaxDps.IsTrackedAuraActive(14914)) and not MaxDps.IsSpellOnCooldown(14914, true) then return 14914 end --  Holy Fire
        if not MaxDps.IsSpellOnCooldown(14751, true) then return 14751 end --  Inner Focus
        if not MaxDps.IsSpellOnCooldown(585, true) then return 585 end --  Smite
        if not MaxDps.IsSpellOnCooldown(402174, true) then return 402174 end --  Penance
        if (not MaxDps.IsTrackedAuraActive(589) and (MaxDps.Power("mana") >= 30)) and not MaxDps.IsSpellOnCooldown(589, true) then return 589 end --  Shadow Word: Pain
        if ((MaxDps.Power("mana") >= 20)) and not MaxDps.IsSpellOnCooldown(585, true) then return 585 end --  Smite
    end
end