local ForeverQuestTraces = QuestieLoader:CreateModule("ForeverQuestTraces")
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
function ForeverQuestTraces:Load()
    local k, c = QuestieDB.questKeys, QuestieDB.classKeys
    return {
        [50001] = { [k.requiredClasses] = c.DRUID },                                 -- a fix says otherwise
        [50011] = { [k.name] = "Under Mage", [k.zoneOrSort] = -161, [k.requiredClasses] = c.MAGE },
        [50012] = { [k.name] = "Only mages seen", [k.zoneOrSort] = 12, [k.requiredClasses] = c.MAGE },
        [50013] = { [k.name] = "Under Mage, warriors seen", [k.zoneOrSort] = -161, [k.requiredClasses] = c.WARRIOR },
        [50015] = { [k.requiredClasses] = c.DRUID },                                 -- the base says mage
        [50016] = { [k.requiredClasses] = c.NONE },                                  -- everybody was seen
        [50014] = { [k.name] = "Everybody, says the fix", [k.zoneOrSort] = -161, [k.requiredClasses] = c.MAGE },
    }
end
