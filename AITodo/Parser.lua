local _, ns = ...

local VALID_TYPES = {
    Q = true,
    A = true,
    M = true,
    P = true,
    T = true,
    TM = true,
    I = true,
    REP = true,
}

function ns.ParseTasks(rawText)
    local parsed = {}
    if not rawText or rawText == "" then
        return parsed
    end

    -- WoW EditBox escapes literal pipes as "||"
    rawText = rawText:gsub("||", "|")

    for line in rawText:gmatch("[^\r\n]+") do
        local clean = ns.Trim(line)
        if clean ~= "" then
            if clean:sub(1, 1) == "#" then
                local hashes = clean:match("^(#+)")
                local headerLevel = (hashes and #hashes >= 2) and 2 or 1
                local headerTitle = ns.Trim(clean:gsub("^#+%s*", ""))
                if headerTitle ~= "" then
                    table.insert(parsed, {
                        type = "HEADER",
                        level = headerLevel,
                        title = headerTitle,
                    })
                end
            else
                -- Strip common list prefixes like "1. ", "1) ", "- ", "* ", "• "
                clean = ns.Trim(clean:gsub("^%d+[%.%)]%s+", ""))
                clean = ns.Trim(clean:gsub("^[%-%*]%s+", ""))
                clean = ns.Trim(clean:gsub("^\226\128\162%s*", ""))

                local preChecked = false
                local checkChar, restAfterCheck = clean:match("^%[([xX ])%]%s*(.*)")
                if checkChar then
                    preChecked = (checkChar == "x" or checkChar == "X")
                    clean = ns.Trim(restAfterCheck)
                end

                local taskType = "MANUAL"
                local refId = nil

                local tagType, tagId, restAfterTag = clean:match("^%[([a-zA-Z]+):(%d+)%]%s*(.*)")
                if tagType and tagId then
                    local upperType = tagType:upper()
                    if VALID_TYPES[upperType] then
                        taskType = upperType
                        refId = tonumber(tagId)
                        clean = ns.Trim(restAfterTag)
                    end
                end

                local title = clean
                local note = nil
                local left, right = clean:match("^(.-)%s*|%s*(.+)$")
                if left and ns.Trim(left) ~= "" then
                    title = ns.Trim(left)
                    note = ns.Trim(right)
                    if note == "" then note = nil end
                end

                local wp = nil
                local wpMap, wpX, wpY = title:match("%[[wW][pP]:(%d+)[:,]([%d%.]+)[:,]([%d%.]+)%]")
                if wpMap then
                    wp = { mapID = tonumber(wpMap), x = tonumber(wpX), y = tonumber(wpY) }
                    title = ns.Trim(title:gsub("%[[wW][pP]:%d+[:,][%d%.]+[:,][%d%.]+%]", "", 1))
                else
                    local atMap, atX, atY = title:match("@(%d+)[:,]([%d%.]+)[:,]([%d%.]+)")
                    if atMap then
                        wp = { mapID = tonumber(atMap), x = tonumber(atX), y = tonumber(atY) }
                        title = ns.Trim(title:gsub("@%d+[:,][%d%.]+[:,][%d%.]+", "", 1))
                    end
                end

                local reqRep = nil
                local reqFac, reqStand = title:match("%[[rR][eE][qQ][rR][eE][pP]:(%d+)[:,]([^%]]+)%]")
                if reqFac and reqStand then
                    local minReaction = ns.ParseStandingId(reqStand)
                    if minReaction then
                        reqRep = { factionID = tonumber(reqFac), minReaction = minReaction }
                    end
                    title = ns.Trim(title:gsub("%[[rR][eE][qQ][rR][eE][pP]:%d+[:,][^%]]+%]", "", 1))
                end

                local preq = nil
                local preqList = title:match("%[[pP][rR][eE][qQ]:([%d,]+)%]")
                if preqList then
                    preq = {}
                    for qStr in preqList:gmatch("%d+") do
                        table.insert(preq, tonumber(qStr))
                    end
                    if #preq == 0 then preq = nil end
                    title = ns.Trim(title:gsub("%[[pP][rR][eE][qQ]:[%d,]+%]", "", 1))
                end

                local npc = nil
                local npcTag = title:match("%[[nN][pP][cC]:([^%]]+)%]")
                if npcTag then
                    npc = ns.Trim(npcTag)
                    if npc == "" then npc = nil end
                    title = ns.Trim(title:gsub("%[[nN][pP][cC]:[^%]]+%]", "", 1))
                end

                local npcObj = nil
                local npcObjTag = title:match("%[[nN][pP][cC][oO]:([^%]]+)%]")
                if npcObjTag then
                    npcObj = ns.Trim(npcObjTag)
                    if npcObj == "" then npcObj = nil end
                    title = ns.Trim(title:gsub("%[[nN][pP][cC][oO]:[^%]]+%]", "", 1))
                end

                local npcTurnIn = nil
                local npcTurnInTag = title:match("%[[nN][pP][cC][tT]:([^%]]+)%]")
                if npcTurnInTag then
                    npcTurnIn = ns.Trim(npcTurnInTag)
                    if npcTurnIn == "" then npcTurnIn = nil end
                    title = ns.Trim(title:gsub("%[[nN][pP][cC][tT]:[^%]]+%]", "", 1))
                end

                if title ~= "" then
                    local task = {
                        type = taskType,
                        refId = refId,
                        title = title,
                        note = note,
                        wp = wp,
                        reqRep = reqRep,
                        preq = preq,
                        npc = npc,
                        npcObj = npcObj,
                        npcTurnIn = npcTurnIn,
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

function ns.ImportTasks(rawText, append, targetTab)
    local newTasks = ns.ParseTasks(rawText)
    if #newTasks == 0 then
        return 0
    end

    local tab = targetTab or ns.GetActiveTab()
    if not append then
        ns.ClearTasks(tab)
    end

    local tasks = ns.GetTasks(tab)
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
            local prefix = (task.level == 2) and "## " or "# "
            if task.level ~= 2 then
                table.insert(lines, "")
            end
            table.insert(lines, prefix .. task.title)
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
            local reqRepTag = ""
            if task.reqRep and task.reqRep.factionID and task.reqRep.minReaction then
                reqRepTag = string.format("[REQREP:%d:%d] ", task.reqRep.factionID, task.reqRep.minReaction)
            end
            local preqTag = ""
            if type(task.preq) == "table" and #task.preq > 0 then
                local strIds = {}
                for _, qid in ipairs(task.preq) do
                    table.insert(strIds, tostring(qid))
                end
                preqTag = string.format("[PREQ:%s] ", table.concat(strIds, ","))
            end
            local npcTag = task.npc and string.format("[NPC:%s] ", task.npc) or ""
            local npcObjTag = task.npcObj and string.format("[NPCO:%s] ", task.npcObj) or ""
            local npcTurnInTag = task.npcTurnIn and string.format("[NPCT:%s] ", task.npcTurnIn) or ""
            local notePart = task.note and (" | " .. task.note) or ""
            table.insert(lines, string.format("- %s %s%s%s%s%s%s%s%s%s", mark, tag, wpTag, reqRepTag, preqTag, npcTag, npcObjTag, npcTurnInTag, task.title, notePart))
        end
    end

    local function AppendATTExport(attData, headerFmt)
        if attData and (attData.total or 0) > 0 then
            table.insert(lines, "")
            table.insert(lines, string.format(headerFmt, attData.zone or "", attData.collected or 0, attData.total or 0))
            local limit = math.min(#(attData.missing or {}), 15)
            for i = 1, limit do
                local m = attData.missing[i]
                if m.questID then
                    table.insert(lines, string.format("- [ ] [Q:%d] %s", m.questID, m.name))
                else
                    table.insert(lines, string.format("- [ ] [TM:%d] %s", m.itemID, m.name))
                end
            end
        end
    end

    AppendATTExport(ns.GetZoneDrops(), ns.L.ZONE_DROPS_EXPORT)
    AppendATTExport(ns.GetZoneVendors(), ns.L.ZONE_VENDORS_EXPORT)
    AppendATTExport(ns.GetZoneRares(), ns.L.ZONE_RARES_EXPORT)
    AppendATTExport(ns.GetZoneEvents(), ns.L.ZONE_EVENTS_EXPORT)

    return table.concat(lines, "\n")
end
