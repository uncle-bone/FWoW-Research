local ForeverBaseQuest = QuestieLoader:CreateModule("ForeverBaseQuest")
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
function ForeverBaseQuest:Load()
    return { [50016] = { [QuestieDB.questKeys.name] = "Base says mage too", [QuestieDB.questKeys.requiredClasses] = QuestieDB.classKeys.MAGE }, [50015] = { [QuestieDB.questKeys.name] = "Base says mage", [QuestieDB.questKeys.requiredClasses] = QuestieDB.classKeys.MAGE } }
end
