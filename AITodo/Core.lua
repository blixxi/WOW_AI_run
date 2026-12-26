local addonName, ns = ...
AITodo = ns

local VALID_TYPES = {
    Q = true,
    A = true,
    M = true,
    P = true,
    T = true,
    TM = true,
    I = true,
}

local DEFAULT_SETTINGS = {
    locked = false,
    collapsed = false,
    hideCompleted = false,
    showZoneDrops = false,
    showZoneVendors = false,
    shown = true,
    locale = "auto",
    width = 345,
    height = 360,
    point = nil,
}

local function Trim(str)
    if not str then return "" end
    return (str:gsub("^%s*(.-)%s*$", "%1"))
end

function ns.GetCurrentRegion()
    if GetCurrentRegionName then
        local r = GetCurrentRegionName()
        if r and r ~= "" then return r end
    end
    local id = GetCurrentRegion and GetCurrentRegion()
    local map = { [1] = "US", [2] = "KR", [3] = "EU", [4] = "TW", [5] = "CN" }
    return map[id] or "US"
end

function ns.GetTasks()
    if not AITodoDB or not AITodoDB.tasksByRegion then return {} end
    local r = ns.GetCurrentRegion()
    if type(AITodoDB.tasksByRegion[r]) ~= "table" then
        AITodoDB.tasksByRegion[r] = {}
    end
    return AITodoDB.tasksByRegion[r]
end

function ns.GetZoneDrops()
    if not AITodoDB or not AITodoDB.zoneDropsByRegion then return nil end
    return AITodoDB.zoneDropsByRegion[ns.GetCurrentRegion()]
end

function ns.GetZoneVendors()
    if not AITodoDB or not AITodoDB.zoneVendorsByRegion then return nil end
    return AITodoDB.zoneVendorsByRegion[ns.GetCurrentRegion()]
end

local function EnsureDB()
    if type(AITodoDB) ~= "table" then
        AITodoDB = {}
    end
    local region = ns.GetCurrentRegion()
    if type(AITodoDB.tasksByRegion) ~= "table" then
        AITodoDB.tasksByRegion = {}
    end
    if type(AITodoDB.tasks) == "table" and #AITodoDB.tasks > 0 and type(AITodoDB.tasksByRegion[region]) ~= "table" then
        AITodoDB.tasksByRegion[region] = AITodoDB.tasks
        AITodoDB.tasks = nil
    end
    if type(AITodoDB.tasksByRegion[region]) ~= "table" then
        AITodoDB.tasksByRegion[region] = {}
    end
    if type(AITodoDB.chars) ~= "table" then
        AITodoDB.chars = {}
    else
        for k, v in pairs(AITodoDB.chars) do
            if type(v) == "table" and not v.region then
                AITodoDB.chars[k] = nil
            end
        end
    end
    if type(AITodoDB.zoneDropsByRegion) ~= "table" then
        AITodoDB.zoneDropsByRegion = {}
    end
    if type(AITodoDB.zoneDropsByRegion[region]) ~= "table" then
        AITodoDB.zoneDropsByRegion[region] = { mapID = 0, zone = "", total = 0, collected = 0, missing = {} }
    end
    if type(AITodoDB.zoneVendorsByRegion) ~= "table" then
        AITodoDB.zoneVendorsByRegion = {}
    end
    if type(AITodoDB.zoneVendorsByRegion[region]) ~= "table" then
        AITodoDB.zoneVendorsByRegion[region] = { mapID = 0, zone = "", total = 0, collected = 0, missing = {} }
    end
    if type(AITodoDB.pendingImportByRegion) ~= "table" then
        AITodoDB.pendingImportByRegion = {}
    end
    if type(AITodoDB.settings) ~= "table" then
        AITodoDB.settings = {}
    end
    for k, v in pairs(DEFAULT_SETTINGS) do
        if AITodoDB.settings[k] == nil then
            AITodoDB.settings[k] = v
        end
    end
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
    end

    return false
end

function ns.IsTaskDone(task)
    if not task or task.type == "HEADER" then
        return false
    end
    return (task.autoDone == true) or (task.manualDone == true)
end

function ns.RefreshAutoStates()
    local tasks = ns.GetTasks()
    local changed = false
    for _, task in ipairs(tasks) do
        if task.type ~= "HEADER" and task.type ~= "MANUAL" then
            local newState = ns.CheckAutoCompletion(task)
            if task.autoDone ~= newState then
                task.autoDone = newState
                changed = true
            end
        end
    end
    return changed
end

function ns.GetProgress()
    local total, done = 0, 0
    for _, task in ipairs(ns.GetTasks()) do
        if task.type ~= "HEADER" then
            total = total + 1
            if ns.IsTaskDone(task) then
                done = done + 1
            end
        end
    end
    return done, total
end

function ns.ParseTasks(rawText)
    local parsed = {}
    if not rawText or rawText == "" then
        return parsed
    end

    -- WoW EditBox escapes literal pipes as "||"
    rawText = rawText:gsub("||", "|")

    for line in rawText:gmatch("[^\r\n]+") do
        local clean = Trim(line)
        if clean ~= "" then
            if clean:sub(1, 1) == "#" then
                local headerTitle = Trim(clean:gsub("^#+%s*", ""))
                if headerTitle ~= "" then
                    table.insert(parsed, {
                        type = "HEADER",
                        title = headerTitle,
                    })
                end
            else
                -- Strip common list prefixes like "1. ", "1) ", "- ", "* ", "• "
                clean = Trim(clean:gsub("^%d+[%.%)]%s+", ""))
                clean = Trim(clean:gsub("^[%-%*]%s+", ""))
                clean = Trim(clean:gsub("^\226\128\162%s*", ""))

                local preChecked = false
                local checkChar, restAfterCheck = clean:match("^%[([xX ])%]%s*(.*)")
                if checkChar then
                    preChecked = (checkChar == "x" or checkChar == "X")
                    clean = Trim(restAfterCheck)
                end

                local taskType = "MANUAL"
                local refId = nil

                local tagType, tagId, restAfterTag = clean:match("^%[([a-zA-Z]+):(%d+)%]%s*(.*)")
                if tagType and tagId then
                    local upperType = tagType:upper()
                    if VALID_TYPES[upperType] then
                        taskType = upperType
                        refId = tonumber(tagId)
                        clean = Trim(restAfterTag)
                    end
                end

                local title = clean
                local note = nil
                local left, right = clean:match("^(.-)%s*|%s*(.+)$")
                if left and Trim(left) ~= "" then
                    title = Trim(left)
                    note = Trim(right)
                    if note == "" then note = nil end
                end

                local wp = nil
                local wpMap, wpX, wpY = title:match("%[[wW][pP]:(%d+)[:,]([%d%.]+)[:,]([%d%.]+)%]")
                if wpMap then
                    wp = { mapID = tonumber(wpMap), x = tonumber(wpX), y = tonumber(wpY) }
                    title = Trim(title:gsub("%[[wW][pP]:%d+[:,][%d%.]+[:,][%d%.]+%]", "", 1))
                else
                    local atMap, atX, atY = title:match("@(%d+)[:,]([%d%.]+)[:,]([%d%.]+)")
                    if atMap then
                        wp = { mapID = tonumber(atMap), x = tonumber(atX), y = tonumber(atY) }
                        title = Trim(title:gsub("@%d+[:,][%d%.]+[:,][%d%.]+", "", 1))
                    end
                end

                if title ~= "" then
                    local task = {
                        type = taskType,
                        refId = refId,
                        title = title,
                        note = note,
                        wp = wp,
                        manualDone = preChecked,
                        autoDone = false,
                    }
                    task.autoDone = ns.CheckAutoCompletion(task)
                    table.insert(parsed, task)
                end
            end
        end
    end

    return parsed
end

function ns.ImportTasks(rawText, append)
    local newTasks = ns.ParseTasks(rawText)
    if #newTasks == 0 then
        return 0
    end

    local r = ns.GetCurrentRegion()
    if not append then
        AITodoDB.tasksByRegion[r] = {}
    end

    local tasks = ns.GetTasks()
    for _, task in ipairs(newTasks) do
        table.insert(tasks, task)
    end

    if ns.RefreshUI then
        ns.RefreshUI()
    end
    return #newTasks
end

function ns.ExportTasks()
    local tasks = ns.GetTasks()
    if #tasks == 0 then
        return ns.L.EXPORT_EMPTY
    end

    local doneCount, totalCount = ns.GetProgress()
    local lines = {
        string.format(ns.L.EXPORT_HEADER, doneCount, totalCount),
    }

    for _, task in ipairs(tasks) do
        if task.type == "HEADER" then
            table.insert(lines, "")
            table.insert(lines, "# " .. task.title)
        else
            local mark = ns.IsTaskDone(task) and "[x]" or "[ ]"
            local tag = ""
            if task.type ~= "MANUAL" and task.refId then
                tag = string.format("[%s:%d] ", task.type, task.refId)
            end
            local wpTag = ""
            if task.wp and task.wp.mapID and task.wp.x and task.wp.y then
                wpTag = string.format("[WP:%d:%.1f:%.1f] ", task.wp.mapID, task.wp.x, task.wp.y)
            end
            local notePart = task.note and (" | " .. task.note) or ""
            table.insert(lines, string.format("- %s %s%s%s%s", mark, tag, wpTag, task.title, notePart))
        end
    end

    local function AppendATTExport(attData, headerFmt)
        if attData and (attData.total or 0) > 0 then
            table.insert(lines, "")
            table.insert(lines, string.format(headerFmt, attData.zone or "", attData.collected or 0, attData.total or 0))
            local limit = math.min(#(attData.missing or {}), 15)
            for i = 1, limit do
                local m = attData.missing[i]
                table.insert(lines, string.format("- [ ] [TM:%d] %s", m.itemID, m.name))
            end
        end
    end

    AppendATTExport(ns.GetZoneDrops(), ns.L.ZONE_DROPS_EXPORT)
    AppendATTExport(ns.GetZoneVendors(), ns.L.ZONE_VENDORS_EXPORT)

    return table.concat(lines, "\n")
end

function ns.ToggleTask(index)
    local tasks = ns.GetTasks()
    local task = tasks[index]
    if not task or task.type == "HEADER" then return end

    if task.autoDone then
        -- Auto-completed items cannot be unchecked manually, but we can refresh just in case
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

function ns.ClearTasks()
    AITodoDB.tasksByRegion[ns.GetCurrentRegion()] = {}
    if ns.RefreshUI then
        ns.RefreshUI()
    end
end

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

function ns.SetTaskWaypoint(index)
    local task = ns.GetTasks()[index]
    if not task or task.type == "HEADER" then return false end

    if task.wp and task.wp.mapID and task.wp.x and task.wp.y then
        return SetTomTomOrPin(task.wp.mapID, task.wp.x / 100, task.wp.y / 100, task.title)
    elseif task.type == "Q" and task.refId then
        if C_QuestLog and C_QuestLog.GetNextWaypoint then
            local mapID, x, y = C_QuestLog.GetNextWaypoint(task.refId)
            if mapID and x and y then
                if C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then
                    C_SuperTrack.SetSuperTrackedQuestID(task.refId)
                end
                return SetTomTomOrPin(mapID, x, y, task.title)
            end
        end
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then
            C_SuperTrack.SetSuperTrackedQuestID(task.refId)
            print(string.format(ns.L.MSG_WP_QUEST, task.title))
            return true
        end
    end

    print(ns.L.MSG_WP_NONE)
    return false
end

function ns.SetNextWaypoint()
    for i, task in ipairs(ns.GetTasks()) do
        if task.type ~= "HEADER" and not ns.IsTaskDone(task) then
            if task.wp or (task.type == "Q" and task.refId) then
                return ns.SetTaskWaypoint(i)
            end
        end
    end
    print(ns.L.MSG_WP_NO_NEXT)
    return false
end

function ns.GetCurrentCharKey()
    local name = UnitName("player") or "Unknown"
    local realm = (GetNormalizedRealmName and GetNormalizedRealmName()) or (GetRealmName and GetRealmName()) or "Unknown"
    local region = ns.GetCurrentRegion()
    return region .. ":" .. name .. "-" .. realm, name, realm, region
end

local function CollectProfessions()
    local profs = {}
    if not GetProfessions or not GetProfessionInfo then return profs end
    local indices = { GetProfessions() }
    for _, idx in ipairs(indices) do
        if idx then
            local profName, _, skillLevel, maxSkillLevel = GetProfessionInfo(idx)
            if profName then
                table.insert(profs, string.format("%s (%d/%d)", profName, skillLevel or 0, maxSkillLevel or 0))
            end
        end
    end
    return profs
end

function ns.UpdateCurrentCharacter()
    if not AITodoDB or not AITodoDB.chars then return end
    local charKey, name, realm, region = ns.GetCurrentCharKey()
    local existing = AITodoDB.chars[charKey]
    local inRun = false
    if existing and existing.inRun ~= nil then
        inRun = existing.inRun
    end

    local className, classFile = UnitClass("player")
    local raceName = UnitRace("player")
    local faction = UnitFactionGroup("player")
    local level = UnitLevel("player") or 1
    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player") or nil
    local zoneName = GetRealZoneText and GetRealZoneText() or ""
    if zoneName == "" and mapID and C_Map and C_Map.GetMapInfo then
        local info = C_Map.GetMapInfo(mapID)
        if info and info.name then
            zoneName = info.name
        end
    end

    AITodoDB.chars[charKey] = {
        key = charKey,
        region = region,
        name = name,
        realm = realm,
        class = className or "",
        classFile = classFile or "",
        race = raceName or "",
        faction = faction or "",
        level = level,
        zone = zoneName,
        mapID = mapID or 0,
        professions = CollectProfessions(),
        inRun = inRun,
        lastSeen = time and time() or 0,
    }
end

local function CollectZoneDropGroups(group, targetHeaderID, outGroups)
    if type(group) ~= "table" then return end
    if group.headerID == targetHeaderID then
        table.insert(outGroups, group)
        return
    end
    if type(group.g) == "table" then
        for _, sub in ipairs(group.g) do
            CollectZoneDropGroups(sub, targetHeaderID, outGroups)
        end
    end
end

local function CollectZoneDropItems(group, seen, outItems)
    if type(group) ~= "table" then return end
    if group.itemID and not seen[group.itemID] then
        seen[group.itemID] = true
        table.insert(outItems, group)
    end
    if type(group.g) == "table" then
        for _, sub in ipairs(group.g) do
            CollectZoneDropItems(sub, seen, outItems)
        end
    end
end

local function ScanATTHeaderCategory(mapGroups, mapID, zoneName, headerID)
    if not headerID then
        return { mapID = mapID, zone = zoneName, total = 0, collected = 0, missing = {} }
    end

    local catGroups = {}
    for _, mg in ipairs(mapGroups) do
        CollectZoneDropGroups(mg, headerID, catGroups)
    end

    local seen = {}
    local items = {}
    for _, cg in ipairs(catGroups) do
        CollectZoneDropItems(cg, seen, items)
    end

    local total = #items
    local collected = 0
    local missing = {}
    for _, item in ipairs(items) do
        local isDone = false
        if AllTheThings.IsComplete then
            local okDone, res = pcall(AllTheThings.IsComplete, item)
            if okDone then isDone = (res == true) end
        elseif item.collected then
            isDone = true
        end

        if isDone then
            collected = collected + 1
        else
            local itemName = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(item.itemID))
                or item.name
                or item.text
                or ("Item #" .. tostring(item.itemID))
            table.insert(missing, {
                itemID = item.itemID,
                name = tostring(itemName),
            })
        end
    end

    return {
        mapID = mapID,
        zone = zoneName,
        total = total,
        collected = collected,
        missing = missing,
    }
end

function ns.RefreshATTZoneDrops()
    if not AITodoDB then return end
    local r = ns.GetCurrentRegion()
    if not AllTheThings or not AllTheThings.SearchForField or not AllTheThings.HeaderConstants then
        AITodoDB.zoneDropsByRegion[r] = { mapID = 0, zone = "", total = 0, collected = 0, missing = {} }
        AITodoDB.zoneVendorsByRegion[r] = { mapID = 0, zone = "", total = 0, collected = 0, missing = {} }
        return
    end

    local mapID = AllTheThings.CurrentMapID
        or (C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player"))
    if not mapID or mapID == 0 then return end

    local zoneName = ""
    if C_Map and C_Map.GetMapInfo then
        local info = C_Map.GetMapInfo(mapID)
        if info and info.name then zoneName = info.name end
    end
    if zoneName == "" and GetRealZoneText then
        zoneName = GetRealZoneText() or ""
    end

    local ok, mapGroups = pcall(AllTheThings.SearchForField, "mapID", mapID)
    if not ok or type(mapGroups) ~= "table" then
        AITodoDB.zoneDropsByRegion[r] = { mapID = mapID, zone = zoneName, total = 0, collected = 0, missing = {} }
        AITodoDB.zoneVendorsByRegion[r] = { mapID = mapID, zone = zoneName, total = 0, collected = 0, missing = {} }
        return
    end

    AITodoDB.zoneDropsByRegion[r] = ScanATTHeaderCategory(mapGroups, mapID, zoneName, AllTheThings.HeaderConstants.ZONE_DROPS)
    AITodoDB.zoneVendorsByRegion[r] = ScanATTHeaderCategory(mapGroups, mapID, zoneName, AllTheThings.HeaderConstants.VENDORS)
end

-- Event handling with debounce for rapid updates
local eventFrame = CreateFrame("Frame")
local pendingRefresh = false

local function ScheduleRefresh()
    if pendingRefresh then return end
    pendingRefresh = true
    C_Timer.After(0.25, function()
        pendingRefresh = false
        local changed = ns.RefreshAutoStates()
        ns.RefreshATTZoneDrops()
        if ns.RefreshUI then
            ns.RefreshUI()
        end
    end)
end

local TRACKED_EVENTS = {
    "PLAYER_LOGIN",
    "QUEST_TURNED_IN",
    "QUEST_LOG_UPDATE",
    "ACHIEVEMENT_EARNED",
    "NEW_MOUNT_ADDED",
    "NEW_PET_ADDED",
    "TOYS_UPDATED",
    "TRANSMOG_COLLECTION_UPDATED",
    "BAG_UPDATE_DELAYED",
}

local CHAR_EVENTS = {
    PLAYER_LEVEL_UP = true,
    ZONE_CHANGED_NEW_AREA = true,
    SKILL_LINES_CHANGED = true,
}

for _, ev in ipairs(TRACKED_EVENTS) do
    eventFrame:RegisterEvent(ev)
end
for ev in pairs(CHAR_EVENTS) do
    eventFrame:RegisterEvent(ev)
end

eventFrame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        EnsureDB()
        ns.ApplyLocale(AITodoDB.settings.locale)
        ns.UpdateCurrentCharacter()
        local region = ns.GetCurrentRegion()
        if AITodoDB.pendingImportByRegion and type(AITodoDB.pendingImportByRegion[region]) == "string" and AITodoDB.pendingImportByRegion[region] ~= "" then
            ns.ImportTasks(AITodoDB.pendingImportByRegion[region], false)
            AITodoDB.pendingImportByRegion[region] = nil
        elseif type(AITodoDB.pendingImport) == "string" and AITodoDB.pendingImport ~= "" then
            ns.ImportTasks(AITodoDB.pendingImport, false)
            AITodoDB.pendingImport = nil
        end
        ns.RefreshAutoStates()
        ns.RefreshATTZoneDrops()
        if C_AddOns and C_AddOns.GetAddOnMetadata then
            local testedVer = C_AddOns.GetAddOnMetadata("AITodo", "X-Tested-ATT-Version")
            local attVer = C_AddOns.GetAddOnMetadata("AllTheThings", "Version")
            if testedVer and attVer and testedVer ~= attVer then
                print(string.format(ns.L.MSG_ATT_VERSION_WARN, attVer, testedVer))
            end
        end
        if ns.InitUI then
            ns.InitUI()
        end
    elseif CHAR_EVENTS[event] then
        ns.UpdateCurrentCharacter()
        ns.RefreshATTZoneDrops()
        if ns.RefreshUI then ns.RefreshUI() end
    else
        ScheduleRefresh()
    end
end)

-- Slash commands
SLASH_AITODO1 = "/todo"
SLASH_AITODO2 = "/aitodo"
SlashCmdList["AITODO"] = function(msg)
    local cmd = Trim(msg):lower()
    if cmd == "import" then
        if ns.ShowModal then ns.ShowModal("IMPORT") end
    elseif cmd == "export" then
        if ns.ShowModal then ns.ShowModal("EXPORT") end
    elseif cmd == "clear" then
        ns.ClearTasks()
        print(ns.L.MSG_CLEARED)
    elseif cmd == "reset" then
        if ns.ResetPosition then ns.ResetPosition() end
    elseif cmd == "nav" then
        ns.SetNextWaypoint()
    elseif cmd == "run" or cmd:sub(1, 4) == "run " then
        local arg = Trim(cmd:sub(5))
        if arg == "list" then
            print(ns.L.MSG_RUN_LIST_HEADER)
            for key, info in pairs(AITodoDB.chars or {}) do
                local mark = info.inRun and "|cff4ade80[Run]|r" or "|cff9ca3af[Skip]|r"
                print(string.format("  %s %s (Lvl %d %s - %s)", mark, key, info.level or 1, info.class or "", info.zone or ""))
            end
        else
            ns.UpdateCurrentCharacter()
            local charKey = ns.GetCurrentCharKey()
            local info = AITodoDB.chars[charKey]
            info.inRun = not info.inRun
            if info.inRun then
                print(string.format(ns.L.MSG_RUN_INCLUDED, charKey))
            else
                print(string.format(ns.L.MSG_RUN_EXCLUDED, charKey))
            end
        end
    elseif cmd:sub(1, 4) == "lang" then
        local arg = Trim(cmd:sub(5))
        if arg == "auto" or arg == "de" or arg == "en" then
            AITodoDB.settings.locale = arg
            ns.ApplyLocale(arg)
            if ns.ApplyUILocale then ns.ApplyUILocale() end
            if ns.RefreshUI then ns.RefreshUI() end
            print(string.format(ns.L.MSG_LANG_SET, arg))
        else
            print(ns.L.MSG_LANG_USAGE)
        end
    elseif cmd == "help" or cmd == "?" then
        print(ns.L.HELP_HEADER)
        if type(ns.L.HELP_LINES) == "table" then
            for _, line in ipairs(ns.L.HELP_LINES) do
                print(line)
            end
        end
    else
        if ns.ToggleMainFrame then ns.ToggleMainFrame() end
    end
end

function AITodo_OnAddonCompartmentClick()
    if ns.ToggleMainFrame then
        ns.ToggleMainFrame()
    end
end
