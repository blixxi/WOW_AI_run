local _, ns = ...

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

local function IsEventActive(eventID)
    if not eventID then return true end
    local mod = AllTheThings and AllTheThings.Modules and AllTheThings.Modules.Events
    if mod and mod.GetEventActive then
        return mod.GetEventActive(eventID) == true
    end
    return false
end

local function CollectZoneDropItems(group, seen, outItems, inheritedEvent)
    if type(group) ~= "table" then return end
    local ev = group.e or inheritedEvent
    if ev then return end
    if group.itemID and not seen[group.itemID] then
        seen[group.itemID] = true
        table.insert(outItems, group)
    end
    if type(group.g) == "table" then
        for _, sub in ipairs(group.g) do
            CollectZoneDropItems(sub, seen, outItems, ev)
        end
    end
end

local function CollectActiveEventEntries(group, seenItems, seenQuests, outEntries, inheritedEvent)
    if type(group) ~= "table" then return end
    local ev = group.e or inheritedEvent
    if ev and IsEventActive(ev) then
        if group.questID and not seenQuests[group.questID] then
            seenQuests[group.questID] = true
            table.insert(outEntries, group)
        elseif group.itemID and not seenItems[group.itemID] then
            seenItems[group.itemID] = true
            table.insert(outEntries, group)
        end
    end
    if type(group.g) == "table" then
        for _, sub in ipairs(group.g) do
            CollectActiveEventEntries(sub, seenItems, seenQuests, outEntries, ev)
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
            local itemName = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(item.itemID)
            if not itemName and item.itemID and C_Item and C_Item.RequestLoadItemDataByID then
                C_Item.RequestLoadItemDataByID(item.itemID)
            end
            itemName = itemName or item.name or item.text or ("Item #" .. tostring(item.itemID))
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

local function ScanATTActiveEvents(mapGroups, mapID, zoneName)
    local seenItems, seenQuests, entries = {}, {}, {}
    for _, mg in ipairs(mapGroups) do
        CollectActiveEventEntries(mg, seenItems, seenQuests, entries, nil)
    end

    local total = #entries
    local collected = 0
    local missing = {}
    for _, entry in ipairs(entries) do
        local isDone = false
        if entry.questID and C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(entry.questID) then
            isDone = true
        elseif AllTheThings.IsComplete then
            local okDone, res = pcall(AllTheThings.IsComplete, entry)
            if okDone then isDone = (res == true) end
        elseif entry.collected then
            isDone = true
        end

        if isDone then
            collected = collected + 1
        elseif entry.questID then
            local qTitle = (C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(entry.questID))
                or entry.name
                or entry.text
                or ("Quest #" .. tostring(entry.questID))
            table.insert(missing, {
                questID = entry.questID,
                name = tostring(qTitle),
            })
        elseif entry.itemID then
            local itemName = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(entry.itemID)
            if not itemName and C_Item and C_Item.RequestLoadItemDataByID then
                C_Item.RequestLoadItemDataByID(entry.itemID)
            end
            itemName = itemName or entry.name or entry.text or ("Item #" .. tostring(entry.itemID))
            table.insert(missing, {
                itemID = entry.itemID,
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

local function ResolveTargetMap(baseMapID)
    local scope = AITodoDB and AITodoDB.settings and AITodoDB.settings.attScope or "SUBZONE"
    local targetMapID = baseMapID

    if scope == "ZONE" and C_Map and C_Map.GetMapInfo then
        local info = C_Map.GetMapInfo(baseMapID)
        local zoneType = Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3
        if info and info.mapType ~= zoneType and info.parentMapID and info.parentMapID > 0 then
            local pInfo = C_Map.GetMapInfo(info.parentMapID)
            if pInfo and pInfo.mapType == zoneType then
                targetMapID = info.parentMapID
            end
        end
    end

    local zoneName = ""
    if C_Map and C_Map.GetMapInfo then
        local info = C_Map.GetMapInfo(targetMapID)
        if info and info.name then zoneName = info.name end
    end
    if zoneName == "" and GetRealZoneText then
        zoneName = GetRealZoneText() or ""
    end
    return targetMapID, zoneName
end

function ns.RefreshATTZoneDrops()
    if not AITodoDB then return end
    local r = ns.GetCurrentRegion()
    local empty = { mapID = 0, zone = "", total = 0, collected = 0, missing = {} }
    if not AllTheThings or not AllTheThings.SearchForField or not AllTheThings.HeaderConstants then
        AITodoDB.zoneDropsByRegion[r] = empty
        AITodoDB.zoneVendorsByRegion[r] = { mapID = 0, zone = "", total = 0, collected = 0, missing = {} }
        AITodoDB.zoneRaresByRegion[r] = { mapID = 0, zone = "", total = 0, collected = 0, missing = {} }
        AITodoDB.zoneEventsByRegion[r] = { mapID = 0, zone = "", total = 0, collected = 0, missing = {} }
        return
    end

    local baseMapID = AllTheThings.CurrentMapID
        or (C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player"))
    if not baseMapID or baseMapID == 0 then return end

    local mapID, zoneName = ResolveTargetMap(baseMapID)

    local ok, mapGroups = pcall(AllTheThings.SearchForField, "mapID", mapID)
    if not ok or type(mapGroups) ~= "table" then
        AITodoDB.zoneDropsByRegion[r] = { mapID = mapID, zone = zoneName, total = 0, collected = 0, missing = {} }
        AITodoDB.zoneVendorsByRegion[r] = { mapID = mapID, zone = zoneName, total = 0, collected = 0, missing = {} }
        AITodoDB.zoneRaresByRegion[r] = { mapID = mapID, zone = zoneName, total = 0, collected = 0, missing = {} }
        AITodoDB.zoneEventsByRegion[r] = { mapID = mapID, zone = zoneName, total = 0, collected = 0, missing = {} }
        return
    end

    AITodoDB.zoneDropsByRegion[r] = ScanATTHeaderCategory(mapGroups, mapID, zoneName, AllTheThings.HeaderConstants.ZONE_DROPS)
    AITodoDB.zoneVendorsByRegion[r] = ScanATTHeaderCategory(mapGroups, mapID, zoneName, AllTheThings.HeaderConstants.VENDORS)
    AITodoDB.zoneRaresByRegion[r] = ScanATTHeaderCategory(mapGroups, mapID, zoneName, AllTheThings.HeaderConstants.RARES)
    AITodoDB.zoneEventsByRegion[r] = ScanATTActiveEvents(mapGroups, mapID, zoneName)
end

local questPrereqCache = {}

function ns.GetATTQuestPrereqs(questID)
    local qid = tonumber(questID)
    if not qid then return nil end
    if questPrereqCache[qid] ~= nil then
        return questPrereqCache[qid] or nil
    end
    if not AllTheThings or not AllTheThings.SearchForField then
        return nil
    end

    local ok, results = pcall(AllTheThings.SearchForField, "questID", qid)
    if not ok or type(results) ~= "table" or #results == 0 then
        return nil
    end

    local seen = {}
    local prereqs = {}
    local function AddPrereq(id)
        local pid = tonumber(id)
        if pid and pid > 0 and pid ~= qid and not seen[pid] then
            seen[pid] = true
            table.insert(prereqs, pid)
        end
    end

    for _, entry in ipairs(results) do
        if type(entry) == "table" then
            if entry.sourceQuest then
                AddPrereq(entry.sourceQuest)
            end
            if type(entry.sourceQuests) == "table" then
                for _, sq in ipairs(entry.sourceQuests) do
                    AddPrereq(sq)
                end
            end
        end
    end

    if #prereqs > 0 then
        questPrereqCache[qid] = prereqs
        return prereqs
    end
    questPrereqCache[qid] = false
    return nil
end

function ns.CheckATTVersion()
    if C_AddOns and C_AddOns.GetAddOnMetadata then
        local testedVer = C_AddOns.GetAddOnMetadata("AITodo", "X-Tested-ATT-Version")
        local attVer = C_AddOns.GetAddOnMetadata("AllTheThings", "Version")
        if testedVer and attVer and testedVer ~= attVer then
            print(string.format(ns.L.MSG_ATT_VERSION_WARN, attVer, testedVer))
        end
    end
end
