local ForeverQuestFixes = QuestieLoader:CreateModule("ForeverQuestFixes")
local QuestieDB = QuestieLoader:ImportModule("QuestieDB")
function ForeverQuestFixes:Load()
    local questKeys, raceIDs, classIDs = QuestieDB.questKeys, QuestieDB.raceKeys, QuestieDB.classKeys
    return { [50001] = { [questKeys.requiredRaces] = raceIDs.TAUREN + raceIDs.SKYBORNE_HORDE, [questKeys.requiredClasses] = classIDs.WARRIOR + classIDs.MAGE }, [50014] = { [questKeys.requiredClasses] = classIDs.NONE } }
end
