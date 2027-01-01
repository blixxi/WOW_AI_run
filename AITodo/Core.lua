local _, ns = ...
AITodo = ns

local DEFAULT_SETTINGS = {
    locked = false,
    collapsed = false,
    hideCompleted = false,
    showZoneDrops = false,
    showZoneVendors = false,
    showZoneRares = false,
    showZoneEvents = false,
    attScope = "SUBZONE",
    attShowDrops = true,
    attShowVendors = true,
    attShowRares = true,
    attShowEvents = true,
    autoNav = false,
    activeTab = "RUN",
    shown = true,
    locale = "auto",
    width = 365,
    height = 380,
    point = nil,
}

function ns.Trim(str)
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

function ns.GetCurrentCharKey()
    local name = UnitName("player") or "Unknown"
    local realm = (GetNormalizedRealmName and GetNormalizedRealmName()) or (GetRealmName and GetRealmName()) or "Unknown"
    local region = ns.GetCurrentRegion()
    return region .. ":" .. name .. "-" .. realm, name, realm, region
end

function ns.GetActiveTab()
    local tab = AITodoDB and AITodoDB.settings and AITodoDB.settings.activeTab
    if tab == "DAILY" or tab == "WEEKLY" then
        return tab
    end
    return "RUN"
end

function ns.SetActiveTab(tab)
    if not AITodoDB or not AITodoDB.settings then return end
    if tab ~= "RUN" and tab ~= "DAILY" and tab ~= "WEEKLY" then
        tab = "RUN"
    end
    AITodoDB.settings.activeTab = tab
    if ns.ResetScroll then
        ns.ResetScroll()
    end
    if ns.RefreshUI then
        ns.RefreshUI()
    end
end

local function EnsureCharResetBucket(tbl, charKey, secondsUntilReset)
    if type(tbl[charKey]) ~= "table" then
        tbl[charKey] = {
            nextReset = (time and time() or 0) + (secondsUntilReset or 0),
            tasks = {},
        }
    end
    if type(tbl[charKey].tasks) ~= "table" then
        tbl[charKey].tasks = {}
    end
    return tbl[charKey]
end

function ns.GetTasks(tab)
    if not AITodoDB then return {} end
    local target = tab or ns.GetActiveTab()
    if target == "DAILY" then
        local charKey = ns.GetCurrentCharKey()
        local secs = GetQuestResetTime and GetQuestResetTime() or 86400
        return EnsureCharResetBucket(AITodoDB.dailyByChar, charKey, secs).tasks
    elseif target == "WEEKLY" then
        local charKey = ns.GetCurrentCharKey()
        local secs = (C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset and C_DateAndTime.GetSecondsUntilWeeklyReset()) or 604800
        return EnsureCharResetBucket(AITodoDB.weeklyByChar, charKey, secs).tasks
    end
    if not AITodoDB.tasksByRegion then return {} end
    local r = ns.GetCurrentRegion()
    if type(AITodoDB.tasksByRegion[r]) ~= "table" then
        AITodoDB.tasksByRegion[r] = {}
    end
    return AITodoDB.tasksByRegion[r]
end

function ns.ClearTasks(targetTab)
    local tab = targetTab or ns.GetActiveTab()
    if tab == "DAILY" then
        local charKey = ns.GetCurrentCharKey()
        local secs = GetQuestResetTime and GetQuestResetTime() or 86400
        EnsureCharResetBucket(AITodoDB.dailyByChar, charKey, secs).tasks = {}
    elseif tab == "WEEKLY" then
        local charKey = ns.GetCurrentCharKey()
        local secs = (C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset and C_DateAndTime.GetSecondsUntilWeeklyReset()) or 604800
        EnsureCharResetBucket(AITodoDB.weeklyByChar, charKey, secs).tasks = {}
    else
        AITodoDB.tasksByRegion[ns.GetCurrentRegion()] = {}
    end
    if ns.RefreshUI then
        ns.RefreshUI()
    end
end

function ns.GetProgress(tab)
    local total, done = 0, 0
    for _, task in ipairs(ns.GetTasks(tab)) do
        if task.type ~= "HEADER" and ns.IsTaskUnlocked(task) then
            total = total + 1
            if ns.IsTaskDone(task) then
                done = done + 1
            end
        end
    end
    return done, total
end

function ns.GetZoneDrops()
    if not AITodoDB or not AITodoDB.zoneDropsByRegion then return nil end
    return AITodoDB.zoneDropsByRegion[ns.GetCurrentRegion()]
end

function ns.GetZoneVendors()
    if not AITodoDB or not AITodoDB.zoneVendorsByRegion then return nil end
    return AITodoDB.zoneVendorsByRegion[ns.GetCurrentRegion()]
end

function ns.GetZoneRares()
    if not AITodoDB or not AITodoDB.zoneRaresByRegion then return nil end
    return AITodoDB.zoneRaresByRegion[ns.GetCurrentRegion()]
end

function ns.GetZoneEvents()
    if not AITodoDB or not AITodoDB.zoneEventsByRegion then return nil end
    return AITodoDB.zoneEventsByRegion[ns.GetCurrentRegion()]
end

function ns.GetResetRemainingText(tab)
    local target = tab or ns.GetActiveTab()
    local secs, fmt = nil, nil
    if target == "DAILY" then
        secs = GetQuestResetTime and GetQuestResetTime() or nil
        fmt = ns.L.RESET_DAILY_IN
    elseif target == "WEEKLY" then
        secs = C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset and C_DateAndTime.GetSecondsUntilWeeklyReset() or nil
        fmt = ns.L.RESET_WEEKLY_IN
    end
    if not secs or not fmt then return nil end

    secs = math.max(0, math.floor(secs))
    local days = math.floor(secs / 86400)
    local hours = math.floor((secs % 86400) / 3600)
    local mins = math.floor((secs % 3600) / 60)

    local timeStr
    if days > 0 then
        timeStr = string.format(ns.L.TIME_DAY_HOUR, days, hours)
    elseif hours > 0 then
        timeStr = string.format(ns.L.TIME_HOUR_MIN, hours, mins)
    elseif mins > 0 then
        timeStr = string.format(ns.L.TIME_MIN, mins)
    else
        timeStr = ns.L.TIME_LESS_MIN
    end
    return string.format(fmt, timeStr)
end

function ns.CheckDailyWeeklyResets()
    if not AITodoDB or not time then return false end
    local now = time()
    local charKey = ns.GetCurrentCharKey()
    local anyReset = false

    local function ProcessBucket(tbl, secs, msgFmt)
        local bucket = EnsureCharResetBucket(tbl, charKey, secs)
        if (bucket.nextReset or 0) > 0 and now >= bucket.nextReset then
            local hadTasks = #bucket.tasks > 0
            for _, task in ipairs(bucket.tasks) do
                task.manualDone = false
                if task.type ~= "HEADER" and task.type ~= "MANUAL" then
                    task.autoDone = ns.CheckAutoCompletion(task)
                end
            end
            bucket.nextReset = now + secs
            if hadTasks then
                print(string.format(msgFmt, charKey))
                anyReset = true
            end
        end
    end

    local dailySecs = GetQuestResetTime and GetQuestResetTime() or 86400
    local weeklySecs = (C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset and C_DateAndTime.GetSecondsUntilWeeklyReset()) or 604800
    ProcessBucket(AITodoDB.dailyByChar, dailySecs, ns.L.MSG_DAILY_RESET)
    ProcessBucket(AITodoDB.weeklyByChar, weeklySecs, ns.L.MSG_WEEKLY_RESET)
    return anyReset
end

local function EnsureDB()
    if type(AITodoDB) ~= "table" then AITodoDB = {} end
    local region = ns.GetCurrentRegion()
    if type(AITodoDB.tasksByRegion) ~= "table" then AITodoDB.tasksByRegion = {} end
    if type(AITodoDB.tasks) == "table" and #AITodoDB.tasks > 0 and type(AITodoDB.tasksByRegion[region]) ~= "table" then
        AITodoDB.tasksByRegion[region] = AITodoDB.tasks
        AITodoDB.tasks = nil
    end
    if type(AITodoDB.tasksByRegion[region]) ~= "table" then AITodoDB.tasksByRegion[region] = {} end

    if type(AITodoDB.chars) ~= "table" then
        AITodoDB.chars = {}
    else
        for k, v in pairs(AITodoDB.chars) do
            if type(v) == "table" and not v.region then AITodoDB.chars[k] = nil end
        end
    end

    if type(AITodoDB.zoneDropsByRegion) ~= "table" then AITodoDB.zoneDropsByRegion = {} end
    if type(AITodoDB.zoneDropsByRegion[region]) ~= "table" then
        AITodoDB.zoneDropsByRegion[region] = { mapID = 0, zone = "", total = 0, collected = 0, missing = {} }
    end
    if type(AITodoDB.zoneVendorsByRegion) ~= "table" then AITodoDB.zoneVendorsByRegion = {} end
    if type(AITodoDB.zoneVendorsByRegion[region]) ~= "table" then
        AITodoDB.zoneVendorsByRegion[region] = { mapID = 0, zone = "", total = 0, collected = 0, missing = {} }
    end
    if type(AITodoDB.zoneRaresByRegion) ~= "table" then AITodoDB.zoneRaresByRegion = {} end
    if type(AITodoDB.zoneRaresByRegion[region]) ~= "table" then
        AITodoDB.zoneRaresByRegion[region] = { mapID = 0, zone = "", total = 0, collected = 0, missing = {} }
    end
    if type(AITodoDB.zoneEventsByRegion) ~= "table" then AITodoDB.zoneEventsByRegion = {} end
    if type(AITodoDB.zoneEventsByRegion[region]) ~= "table" then
        AITodoDB.zoneEventsByRegion[region] = { mapID = 0, zone = "", total = 0, collected = 0, missing = {} }
    end

    if type(AITodoDB.pendingImportByRegion) ~= "table" then AITodoDB.pendingImportByRegion = {} end
    if type(AITodoDB.dailyByChar) ~= "table" then AITodoDB.dailyByChar = {} end
    if type(AITodoDB.weeklyByChar) ~= "table" then AITodoDB.weeklyByChar = {} end
    if type(AITodoDB.pendingImportByChar) ~= "table" then AITodoDB.pendingImportByChar = {} end

    if type(AITodoDB.settings) ~= "table" then AITodoDB.settings = {} end
    if type(AITodoDB.settings.collapsedHeaders) ~= "table" then AITodoDB.settings.collapsedHeaders = {} end
    for k, v in pairs(DEFAULT_SETTINGS) do
        if AITodoDB.settings[k] == nil then AITodoDB.settings[k] = v end
    end

    local prevVersion = tonumber(AITodoDB.dbVersion) or 1
    if prevVersion < 2 then
        AITodoDB.settings.width = math.max(365, AITodoDB.settings.width or 365)
    end
    AITodoDB.dbVersion = 2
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

local function CollectTrackedReputations()
    local reps = {}
    local seen = {}
    local function AddRep(factionID)
        local id = tonumber(factionID)
        if not id or seen[id] then return end
        local rep = ns.GetReputationProgress(id)
        if rep then
            seen[id] = true
            table.insert(reps, string.format("%s [ID:%d]: %s (%d/%d)", rep.name or "?", id, rep.standing or "", rep.cur or 0, rep.max or 0))
        end
    end

    if C_Reputation and C_Reputation.GetWatchedFactionData then
        local watched = C_Reputation.GetWatchedFactionData()
        if watched and watched.factionID and watched.factionID > 0 then
            AddRep(watched.factionID)
        end
    end

    for _, tab in ipairs({ "RUN", "DAILY", "WEEKLY" }) do
        for _, task in ipairs(ns.GetTasks(tab)) do
            if task.type == "REP" and task.refId then AddRep(task.refId) end
        end
    end
    return reps
end

function ns.UpdateCurrentCharacter()
    if not AITodoDB or not AITodoDB.chars then return end
    local charKey, name, realm, region = ns.GetCurrentCharKey()
    local existing = AITodoDB.chars[charKey]
    local inRun = (existing and existing.inRun ~= nil) and existing.inRun or false

    local className, classFile = UnitClass("player")
    local raceName = UnitRace("player")
    local faction = UnitFactionGroup("player")
    local level = UnitLevel("player") or 1
    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player") or nil
    local zoneName = GetRealZoneText and GetRealZoneText() or ""
    if zoneName == "" and mapID and C_Map and C_Map.GetMapInfo then
        local info = C_Map.GetMapInfo(mapID)
        if info and info.name then zoneName = info.name end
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
        reps = CollectTrackedReputations(),
        inRun = inRun,
        lastSeen = time and time() or 0,
    }
end

-- Event handling
local eventFrame = CreateFrame("Frame")
local pendingRefresh = false

local function ScheduleRefresh()
    if pendingRefresh then return end
    pendingRefresh = true
    C_Timer.After(0.25, function()
        pendingRefresh = false
        ns.CheckDailyWeeklyResets()
        local _, newlyCompleted = ns.RefreshAutoStates()
        ns.RefreshATTZoneDrops()
        if newlyCompleted and AITodoDB and AITodoDB.settings and AITodoDB.settings.autoNav then
            ns.SetNextWaypoint()
        end
        if ns.RefreshUI then ns.RefreshUI() end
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
    "UPDATE_FACTION",
    "ITEM_DATA_LOAD_RESULT",
    "PLAYER_REGEN_ENABLED",
}

local CHAR_EVENTS = {
    PLAYER_LEVEL_UP = true,
    SKILL_LINES_CHANGED = true,
}

local ZONE_EVENTS = {
    ZONE_CHANGED_NEW_AREA = true,
    ZONE_CHANGED = true,
    ZONE_CHANGED_INDOORS = true,
}

for _, ev in ipairs(TRACKED_EVENTS) do eventFrame:RegisterEvent(ev) end
for ev in pairs(CHAR_EVENTS) do eventFrame:RegisterEvent(ev) end
for ev in pairs(ZONE_EVENTS) do eventFrame:RegisterEvent(ev) end
eventFrame:RegisterEvent("QUEST_ACCEPTED")

local pendingZoneRefresh = false
local function ScheduleZoneRefresh()
    if pendingZoneRefresh then return end
    pendingZoneRefresh = true
    C_Timer.After(0.3, function()
        pendingZoneRefresh = false
        ns.UpdateCurrentCharacter()
        ns.RefreshATTZoneDrops()
        if ns.RefreshUI then ns.RefreshUI() end
    end)
end

local function ProcessPendingImports()
    local region = ns.GetCurrentRegion()
    local charKey = ns.GetCurrentCharKey()
    if AITodoDB.pendingImportByRegion and type(AITodoDB.pendingImportByRegion[region]) == "string" and AITodoDB.pendingImportByRegion[region] ~= "" then
        ns.ImportTasks(AITodoDB.pendingImportByRegion[region], false, "RUN")
        AITodoDB.pendingImportByRegion[region] = nil
    elseif type(AITodoDB.pendingImport) == "string" and AITodoDB.pendingImport ~= "" then
        ns.ImportTasks(AITodoDB.pendingImport, false, "RUN")
        AITodoDB.pendingImport = nil
    end
    if AITodoDB.pendingImportByChar and type(AITodoDB.pendingImportByChar[charKey]) == "table" then
        local cp = AITodoDB.pendingImportByChar[charKey]
        if type(cp.DAILY) == "string" and cp.DAILY ~= "" then
            ns.ImportTasks(cp.DAILY, false, "DAILY")
            cp.DAILY = nil
        end
        if type(cp.WEEKLY) == "string" and cp.WEEKLY ~= "" then
            ns.ImportTasks(cp.WEEKLY, false, "WEEKLY")
            cp.WEEKLY = nil
        end
    end
end

eventFrame:SetScript("OnEvent", function(_, event, arg1)
    if event == "PLAYER_LOGIN" then
        EnsureDB()
        ns.ApplyLocale(AITodoDB.settings.locale)
        ns.UpdateCurrentCharacter()
        ns.CheckDailyWeeklyResets()
        ProcessPendingImports()
        ns.RefreshAutoStates("RUN")
        ns.RefreshAutoStates("DAILY")
        ns.RefreshAutoStates("WEEKLY")
        ns.RefreshATTZoneDrops()
        ns.CheckATTVersion()
        if ns.InitUI then ns.InitUI() end
        if C_Timer and C_Timer.NewTicker then
            C_Timer.NewTicker(60, function()
                local active = ns.GetActiveTab()
                if active == "DAILY" or active == "WEEKLY" then
                    ns.CheckDailyWeeklyResets()
                    if ns.RefreshUI then ns.RefreshUI() end
                end
            end)
        end
    elseif event == "QUEST_ACCEPTED" then
        if AITodoDB and AITodoDB.settings and AITodoDB.settings.autoNav and arg1 then
            for i, task in ipairs(ns.GetTasks()) do
                if task.type == "Q" and task.refId == arg1 then
                    ns.SetTaskWaypoint(i, true)
                    break
                end
            end
        end
    elseif CHAR_EVENTS[event] then
        ns.UpdateCurrentCharacter()
        ns.RefreshATTZoneDrops()
        if ns.RefreshUI then ns.RefreshUI() end
    elseif ZONE_EVENTS[event] then
        ScheduleZoneRefresh()
    else
        ScheduleRefresh()
    end
end)

-- Slash commands
SLASH_AITODO1 = "/todo"
SLASH_AITODO2 = "/aitodo"
SlashCmdList["AITODO"] = function(msg)
    local cmd = ns.Trim(msg):lower()
    if cmd == "import" then
        if ns.ShowModal then ns.ShowModal("IMPORT") end
    elseif cmd == "export" then
        if ns.ShowModal then ns.ShowModal("EXPORT") end
    elseif cmd == "config" or cmd == "options" or cmd == "settings" then
        if ns.ToggleSettings then ns.ToggleSettings() end
    elseif cmd == "clear" then
        ns.ClearTasks()
        print(ns.L.MSG_CLEARED)
    elseif cmd == "reset" then
        if ns.ResetPosition then ns.ResetPosition() end
    elseif cmd == "nav" then
        ns.SetNextWaypoint()
    elseif cmd == "run" or cmd:sub(1, 4) == "run " then
        local arg = ns.Trim(cmd:sub(5))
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
            print(string.format(info.inRun and ns.L.MSG_RUN_INCLUDED or ns.L.MSG_RUN_EXCLUDED, charKey))
        end
    elseif cmd:sub(1, 4) == "lang" then
        local arg = ns.Trim(cmd:sub(5))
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
            for _, line in ipairs(ns.L.HELP_LINES) do print(line) end
        end
    else
        if ns.ToggleMainFrame then ns.ToggleMainFrame() end
    end
end

function AITodo_OnAddonCompartmentClick()
    if ns.ToggleMainFrame then ns.ToggleMainFrame() end
end
