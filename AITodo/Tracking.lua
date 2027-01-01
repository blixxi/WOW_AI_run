local _, ns = ...

local STANDING_NAME_TO_ID = {
    ["1"] = 1, ["HATED"] = 1, ["HASSERFUELLT"] = 1, ["HASSERFÜLLT"] = 1,
    ["2"] = 2, ["HOSTILE"] = 2, ["FEINDSELIG"] = 2,
    ["3"] = 3, ["UNFRIENDLY"] = 3, ["UNFREUNDLICH"] = 3,
    ["4"] = 4, ["NEUTRAL"] = 4,
    ["5"] = 5, ["FRIENDLY"] = 5, ["FREUNDLICH"] = 5,
    ["6"] = 6, ["HONORED"] = 6, ["WOHLWOLLEND"] = 6,
    ["7"] = 7, ["REVERED"] = 7, ["RESPEKTVOLL"] = 7,
    ["8"] = 8, ["EXALTED"] = 8, ["EHRFUERCHTIG"] = 8, ["EHRFÜRCHTIG"] = 8,
}

function ns.ParseStandingId(raw)
    if not raw then return nil end
    return STANDING_NAME_TO_ID[ns.Trim(raw):upper()] or tonumber(raw)
end

function ns.GetReputationProgress(factionID)
    local id = tonumber(factionID)
    if not id then return nil end
    if C_Reputation and C_Reputation.GetFactionDataByID then
        local data = C_Reputation.GetFactionDataByID(id)
        if data then
            local standing = (ns.L.REP_STANDINGS and ns.L.REP_STANDINGS[data.reaction]) or tostring(data.reaction or "")
            local cur = (data.currentStanding or 0) - (data.currentReactionThreshold or 0)
            local maxVal = (data.nextReactionThreshold or 0) - (data.currentReactionThreshold or 0)
            return {
                name = data.name,
                reaction = data.reaction or 0,
                standing = standing,
                cur = cur,
                max = maxVal,
                exalted = (data.reaction == 8),
            }
        end
    end
    return nil
end

function ns.IsTaskRepUnlocked(task)
    if not task then return true end
    if task.reqRep and task.reqRep.factionID and task.reqRep.minReaction then
        local rep = ns.GetReputationProgress(task.reqRep.factionID)
        if rep and (rep.reaction or 0) < task.reqRep.minReaction then
            return false
        end
    end
    return true
end

function ns.GetMissingQuestPrereqs(task)
    if not task or task.type == "HEADER" then return nil end
    if ns.IsTaskDone(task) then return nil end
    if task.type == "Q" and task.refId and C_QuestLog and C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(task.refId) then
        return nil
    end
    if not C_QuestLog or not C_QuestLog.IsQuestFlaggedCompleted then
        return nil
    end

    local seen = {}
    local missing = {}
    local function CheckList(list)
        if type(list) ~= "table" then return end
        for _, qid in ipairs(list) do
            local id = tonumber(qid)
            if id and not seen[id] then
                seen[id] = true
                if not C_QuestLog.IsQuestFlaggedCompleted(id) then
                    table.insert(missing, id)
                end
            end
        end
    end

    CheckList(task.preq)
    if task.type == "Q" and task.refId and ns.GetATTQuestPrereqs then
        CheckList(ns.GetATTQuestPrereqs(task.refId))
    end

    return (#missing > 0) and missing or nil
end

function ns.IsTaskUnlocked(task)
    if not ns.IsTaskRepUnlocked(task) then
        return false
    end
    if ns.GetMissingQuestPrereqs(task) then
        return false
    end
    return true
end

function ns.CheckAutoCompletion(task)
    if not task or not task.refId or task.type == "MANUAL" or task.type == "HEADER" then
        return false
    end

    local id = tonumber(task.refId)
    if not id then return false end

    local t = task.type
    if t == "Q" then
        if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
            return C_QuestLog.IsQuestFlaggedCompleted(id) == true
        end
    elseif t == "A" then
        if GetAchievementInfo then
            local _, _, _, completed = GetAchievementInfo(id)
            return completed == true
        end
    elseif t == "M" then
        if C_MountJournal and C_MountJournal.GetMountInfoByID then
            local name, _, _, _, _, _, _, _, _, _, isCollected = C_MountJournal.GetMountInfoByID(id)
            if name ~= nil then
                return isCollected == true
            end
            if C_MountJournal.GetMountFromSpell then
                local mountID = C_MountJournal.GetMountFromSpell(id)
                if mountID then
                    local _, _, _, _, _, _, _, _, _, _, collectedFromSpell = C_MountJournal.GetMountInfoByID(mountID)
                    return collectedFromSpell == true
                end
            end
        end
    elseif t == "P" then
        if C_PetJournal and C_PetJournal.GetNumCollectedInfo then
            local numCollected = C_PetJournal.GetNumCollectedInfo(id)
            return numCollected ~= nil and numCollected > 0
        end
    elseif t == "T" then
        if PlayerHasToy then
            return PlayerHasToy(id) == true
        end
    elseif t == "TM" then
        if C_TransmogCollection then
            if C_TransmogCollection.PlayerHasTransmogByItemInfo and C_TransmogCollection.PlayerHasTransmogByItemInfo(id) then
                return true
            end
            if C_TransmogCollection.PlayerHasTransmog and C_TransmogCollection.PlayerHasTransmog(id) then
                return true
            end
        end
    elseif t == "I" then
        if C_Item and C_Item.GetItemCount then
            return (C_Item.GetItemCount(id, true) or 0) > 0
        elseif GetItemCount then
            return (GetItemCount(id, true) or 0) > 0
        end
    elseif t == "REP" then
        local rep = ns.GetReputationProgress(id)
        return rep ~= nil and rep.exalted == true
    end

    return false
end

function ns.IsTaskDone(task)
    if not task or task.type == "HEADER" then
        return false
    end
    return (task.autoDone == true) or (task.manualDone == true)
end

function ns.RefreshAutoStates(tab)
    local tasks = ns.GetTasks(tab)
    local changed = false
    local newlyCompleted = false
    for _, task in ipairs(tasks) do
        if task.type ~= "HEADER" and task.type ~= "MANUAL" then
            local newState = ns.CheckAutoCompletion(task)
            if task.autoDone ~= newState then
                task.autoDone = newState
                changed = true
                if newState == true then
                    newlyCompleted = true
                end
            end
        end
    end
    return changed, newlyCompleted
end

function ns.ToggleTask(index)
    local tasks = ns.GetTasks()
    local task = tasks[index]
    if not task or task.type == "HEADER" then return end

    if task.autoDone then
        task.autoDone = ns.CheckAutoCompletion(task)
    else
        task.manualDone = not task.manualDone
    end

    if ns.RefreshUI then
        ns.RefreshUI()
    end
end

function ns.RemoveTask(index)
    local tasks = ns.GetTasks()
    if not tasks[index] then return end
    table.remove(tasks, index)
    if ns.RefreshUI then
        ns.RefreshUI()
    end
end

-- Waypoints / TomTom
local activeTomTomUid = nil

local function ClearPreviousTomTom()
    if activeTomTomUid and TomTom and TomTom.RemoveWaypoint then
        pcall(TomTom.RemoveWaypoint, TomTom, activeTomTomUid)
        activeTomTomUid = nil
    end
end

local function SetTomTomOrPin(mapID, normX, normY, title)
    if TomTom and TomTom.AddWaypoint then
        ClearPreviousTomTom()
        activeTomTomUid = TomTom:AddWaypoint(mapID, normX, normY, {
            title = title,
            persistent = false,
            minimap = true,
            world = true,
            crazy = true,
        })
        print(string.format(ns.L.MSG_WP_TOMTOM, title))
        return true
    elseif C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
        C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(mapID, normX, normY))
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
            C_SuperTrack.SetSuperTrackedUserWaypoint(true)
        end
        print(string.format(ns.L.MSG_WP_PIN, title))
        return true
    end
    return false
end

local function FindQuestPOIOnMap(questID, mapID)
    if not mapID or mapID == 0 or not C_QuestLog or not C_QuestLog.GetQuestsOnMap then
        return nil, nil, nil
    end
    local quests = C_QuestLog.GetQuestsOnMap(mapID)
    if type(quests) == "table" then
        for _, info in ipairs(quests) do
            if info.questID == questID and info.x and info.y then
                return mapID, info.x, info.y
            end
        end
    end
    return nil, nil, nil
end

local function TryQuestWaypoint(questID, title, wpMapID)
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then
        C_SuperTrack.SetSuperTrackedQuestID(questID)
    end
    if C_QuestLog and C_QuestLog.GetNextWaypoint then
        local mapID, x, y = C_QuestLog.GetNextWaypoint(questID)
        if mapID and x and y then
            return SetTomTomOrPin(mapID, x, y, title)
        end
    end
    local playerMap = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player") or nil
    local m, x, y = FindQuestPOIOnMap(questID, playerMap)
    if not m and wpMapID and wpMapID ~= playerMap then
        m, x, y = FindQuestPOIOnMap(questID, wpMapID)
    end
    if m and x and y then
        return SetTomTomOrPin(m, x, y, title)
    end
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then
        print(string.format(ns.L.MSG_WP_QUEST, title))
        return true
    end
    return false
end

function ns.SetTaskWaypoint(index, preferQuestObjective)
    local task = ns.GetTasks()[index]
    if not task or task.type == "HEADER" then return false end

    local isOnQuest = (task.type == "Q" and task.refId and C_QuestLog and C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(task.refId)) == true
    local wpMapID = task.wp and task.wp.mapID or nil

    -- Quest already in log (or QUEST_ACCEPTED): prefer WoW live objective / turn-in coords
    if (preferQuestObjective or isOnQuest) and task.type == "Q" and task.refId then
        if TryQuestWaypoint(task.refId, task.title, wpMapID) then
            return true
        end
    end

    -- Not yet accepted (or fallback): use imported [WP:MapID:X:Y] (quest giver)
    if task.wp and task.wp.mapID and task.wp.x and task.wp.y then
        return SetTomTomOrPin(task.wp.mapID, task.wp.x / 100, task.wp.y / 100, task.title)
    elseif task.type == "Q" and task.refId then
        if TryQuestWaypoint(task.refId, task.title, wpMapID) then
            return true
        end
    end

    print(ns.L.MSG_WP_NONE)
    return false
end

function ns.SetNextWaypoint()
    for i, task in ipairs(ns.GetTasks()) do
        if task.type ~= "HEADER" and ns.IsTaskUnlocked(task) and not ns.IsTaskDone(task) then
            if task.wp or (task.type == "Q" and task.refId) then
                return ns.SetTaskWaypoint(i)
            end
        end
    end
    print(ns.L.MSG_WP_NO_NEXT)
    return false
end
