local _, addonTable = ...
local Priest = addonTable.Priest
local MaxDps = _G.MaxDps
if not MaxDps then return end

local Shadow = {}

function Priest:Shadow()
    if MaxDps:SmartAoe() <= 1 then
        if (not MaxDps.IsTrackedAuraActive(589)) and not MaxDps.IsSpellOnCooldown(589, true) then return 589 end --  Shadow Word: Pain
        if not MaxDps.IsSpellOnCooldown(14751, true) then return 14751 end --  Inner Focus
        if not MaxDps.IsSpellOnCooldown(2944, true) then return 2944 end --  Devouring Plague
        if not MaxDps.IsSpellOnCooldown(8092, true) then return 8092 end --  Mind Blast
        if not MaxDps.IsSpellOnCooldown(1309595, true) then return 1309595 end --  Shadow Word: Death
        if not MaxDps.IsSpellOnCooldown(15407, true) then return 15407 end --  Mind Flay
    end

    if MaxDps:SmartAoe() >= 2 then
        if not MaxDps.IsSpellOnCooldown(15237, true) then return 15237 end --  Holy Nova
        if (not MaxDps.IsTrackedAuraActive(589)) and not MaxDps.IsSpellOnCooldown(589, true) then return 589 end --  Shadow Word: Pain
        if not MaxDps.IsSpellOnCooldown(14751, true) then return 14751 end --  Inner Focus
        if not MaxDps.IsSpellOnCooldown(2944, true) then return 2944 end --  Devouring Plague
        if not MaxDps.IsSpellOnCooldown(8092, true) then return 8092 end --  Mind Blast
        if not MaxDps.IsSpellOnCooldown(1309595, true) then return 1309595 end --  Shadow Word: Death
        if not MaxDps.IsSpellOnCooldown(15407, true) then return 15407 end --  Mind Flay
    end
end
