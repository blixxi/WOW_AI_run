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

function ns.CheckATTVersion()
    if C_AddOns and C_AddOns.GetAddOnMetadata then
        local testedVer = C_AddOns.GetAddOnMetadata("AITodo", "X-Tested-ATT-Version")
        local attVer = C_AddOns.GetAddOnMetadata("AllTheThings", "Version")
        if testedVer and attVer and testedVer ~= attVer then
            print(string.format(ns.L.MSG_ATT_VERSION_WARN, attVer, testedVer))
        end
    end
end
