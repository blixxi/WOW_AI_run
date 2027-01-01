local _, ns = ...

local TYPE_COLORS = {
    Q = { 0.98, 0.80, 0.08 },
    A = { 0.38, 0.65, 0.98 },
    M = { 0.75, 0.52, 0.99 },
    P = { 0.20, 0.83, 0.60 },
    T = { 0.96, 0.45, 0.71 },
    TM = { 0.98, 0.57, 0.24 },
    I = { 0.64, 0.90, 0.21 },
    REP = { 0.22, 0.74, 0.97 },
    MANUAL = { 0.61, 0.64, 0.69 },
}

local ROW_HEIGHT = 24
local HEADER_HEIGHT = 28
local TAB_HEIGHT = 22
local PAD = 8

local mainFrame
local headerFrame
local tabBarFrame
local resetBarFrame
local resetBarText
local tabButtons = {}
local titleText
local progressText
local scrollFrame
local contentFrame
local emptyText
local filterBtn
local lockBtn
local collapseBtn
local closeBtn
local exportBtn
local importBtn
local navBtn
local settingsBtn

local rowPool = {}

local function ResolveTaskNPCState(task)
    if not task then return nil, false end
    local npcStr = task.npc
    local isObjective = false

    if task.type == "Q" and task.refId and C_QuestLog and C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(task.refId) then
        local isReady = (C_QuestLog.IsComplete and C_QuestLog.IsComplete(task.refId))
            or (C_QuestLog.ReadyForTurnIn and C_QuestLog.ReadyForTurnIn(task.refId))
        if isReady then
            npcStr = task.npcTurnIn or task.npc
            isObjective = false
        elseif task.npcObj and task.npcObj ~= "" then
            npcStr = task.npcObj
            isObjective = true
        end
    end

    if npcStr and npcStr ~= "" then
        return npcStr, isObjective
    end
    return nil, false
end

local function BuildTargetMacro(npcStr)
    local names = {}
    for part in tostring(npcStr):gmatch("[^,]+") do
        local trimmed = ns.Trim(part)
        if trimmed ~= "" then
            table.insert(names, trimmed)
        end
    end
    if #names == 0 then return nil end

    local lines = { "/cleartarget [dead]" }
    for idx, n in ipairs(names) do
        if idx == 1 then
            table.insert(lines, "/targetexact " .. n)
        else
            table.insert(lines, "/targetexact [noexists] " .. n)
        end
    end
    for _, n in ipairs(names) do
        table.insert(lines, "/target [noexists] " .. n)
    end
    table.insert(lines, "/tm [exists,harm] !7; [exists] !1")
    return table.concat(lines, "\n")
end

local function ApplyQuestPhaseIcons(row, task, isDone)
    row.qIcon1:Hide()
    row.qIcon2:Hide()
    row.qIcon1:SetTexCoord(0, 1, 0, 1)
    row.qIcon2:SetTexCoord(0, 1, 0, 1)

    if isDone or task.type ~= "Q" or not task.refId then
        return nil
    end

    local qid = task.refId
    local isOnQuest = C_QuestLog and C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(qid)
    if not isOnQuest then
        row.qIcon1:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon")
        row.qIcon1:Show()
        return row.qIcon1
    end

    local isReady = (C_QuestLog.IsComplete and C_QuestLog.IsComplete(qid))
        or (C_QuestLog.ReadyForTurnIn and C_QuestLog.ReadyForTurnIn(qid))
    if isReady then
        row.qIcon1:SetTexture("Interface\\GossipFrame\\ActiveQuestIcon")
        row.qIcon1:Show()
        return row.qIcon1
    end

    local hasMonster, hasLoot = false, false
    if C_QuestLog.GetQuestObjectives then
        local objs = C_QuestLog.GetQuestObjectives(qid)
        if type(objs) == "table" then
            for _, obj in ipairs(objs) do
                if not obj.finished then
                    if obj.type == "monster" then
                        hasMonster = true
                    elseif obj.type == "item" or obj.type == "object" then
                        hasLoot = true
                    end
                end
            end
        end
    end

    if hasLoot and (hasMonster or (task.npcObj and task.npcObj ~= "")) then
        row.qIcon1:SetTexture("Interface\\CharacterFrame\\UI-StateIcon")
        row.qIcon1:SetTexCoord(0.5, 1.0, 0.0, 0.5)
        row.qIcon1:Show()
        row.qIcon2:SetTexture("Interface\\Icons\\INV_Misc_Bag_08")
        row.qIcon2:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        row.qIcon2:Show()
        return row.qIcon2
    elseif hasMonster then
        row.qIcon1:SetTexture("Interface\\CharacterFrame\\UI-StateIcon")
        row.qIcon1:SetTexCoord(0.5, 1.0, 0.0, 0.5)
        row.qIcon1:Show()
        return row.qIcon1
    elseif hasLoot then
        row.qIcon1:SetTexture("Interface\\Icons\\INV_Misc_Bag_08")
        row.qIcon1:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        row.qIcon1:Show()
        return row.qIcon1
    end

    return nil
end

local function SavePosition()
    if not mainFrame or not AITodoDB or not AITodoDB.settings then return end
    local point, _, relativePoint, xOfs, yOfs = mainFrame:GetPoint()
    AITodoDB.settings.point = { point, relativePoint, xOfs, yOfs }
end

local function RestorePosition()
    if not mainFrame then return end
    mainFrame:ClearAllPoints()
    local p = AITodoDB and AITodoDB.settings and AITodoDB.settings.point
    if p and #p == 4 then
        mainFrame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    else
        mainFrame:SetPoint("RIGHT", UIParent, "RIGHT", -40, 60)
    end
end

local function AcquireRow(index)
    local row = rowPool[index]
    if row then return row end

    row = CreateFrame("Button", nil, contentFrame)
    row:SetHeight(ROW_HEIGHT)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints()
    row.bg:SetColorTexture(1, 1, 1, 0)

    -- Checkbox
    row.check = CreateFrame("Frame", nil, row, "BackdropTemplate")
    row.check:SetSize(13, 13)
    row.check:SetPoint("LEFT", row, "LEFT", 4, 0)
    row.check:SetBackdrop(ns.BACKDROP_MAIN)

    row.checkFill = row.check:CreateTexture(nil, "ARTWORK")
    row.checkFill:SetPoint("TOPLEFT", 2, -2)
    row.checkFill:SetPoint("BOTTOMRIGHT", -2, 2)
    row.checkFill:SetColorTexture(0.29, 0.87, 0.50, 0.95)

    -- Type badge
    row.badge = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.badge:SetPoint("LEFT", row.check, "RIGHT", 6, 0)
    row.badge:SetJustifyH("LEFT")

    -- Optional Quest phase icons (!, combat swords, loot bag, ?)
    row.qIcon1 = row:CreateTexture(nil, "OVERLAY")
    row.qIcon1:SetSize(14, 14)
    row.qIcon1:SetPoint("LEFT", row.badge, "RIGHT", 2, 0)
    row.qIcon1:Hide()

    row.qIcon2 = row:CreateTexture(nil, "OVERLAY")
    row.qIcon2:SetSize(14, 14)
    row.qIcon2:SetPoint("LEFT", row.qIcon1, "RIGHT", 1, 0)
    row.qIcon2:Hide()

    -- Title
    row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.text:SetPoint("LEFT", row.badge, "RIGHT", 4, 0)
    row.text:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row.text:SetJustifyH("LEFT")
    row.text:SetWordWrap(false)

    -- Header divider line
    row.divider = row:CreateTexture(nil, "ARTWORK")
    row.divider:SetHeight(1)
    row.divider:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 4, 1)
    row.divider:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -4, 1)
    row.divider:SetColorTexture(0.33, 0.80, 1.0, 0.25)

    -- Secure NPC target & raid-mark button (only shown when task.npc is set)
    row.targetBtn = CreateFrame("Button", nil, row, "SecureActionButtonTemplate")
    row.targetBtn:SetSize(16, 16)
    row.targetBtn:SetFrameLevel(row:GetFrameLevel() + 2)
    row.targetBtn:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    row.targetBtn:RegisterForClicks("AnyUp", "AnyDown")
    row.targetBtn:SetAttribute("type", "macro")
    row.targetBtn.icon = row.targetBtn:CreateTexture(nil, "OVERLAY")
    row.targetBtn.icon:SetAllPoints()
    row.targetBtn.icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1")
    row.targetBtn:SetScript("OnEnter", function(self)
        if not self.npcName then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:ClearLines()
        GameTooltip:AddLine(string.format(ns.L.TARGET_BTN_TIP, self.npcName), 1, 0.85, 0.3)
        GameTooltip:AddLine(ns.L.TARGET_BTN_SUBTIP, 0.75, 0.82, 0.90)
        GameTooltip:Show()
    end)
    row.targetBtn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    row.targetBtn:Hide()

    row:SetScript("OnEnter", function(self)
        if not self.task then return end
        if self.task.type == "ZONE_HEADER" then
            self.bg:SetColorTexture(1, 1, 1, 0.06)
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:ClearLines()
            GameTooltip:AddLine(self.task.title, 0.33, 0.80, 1.0)
            GameTooltip:AddLine(ns.L.ZONE_DROPS_TIP, 0.65, 0.70, 0.78)
            GameTooltip:Show()
            return
        end
        if self.task.type == "HEADER" then
            self.bg:SetColorTexture(1, 1, 1, 0.06)
            return
        end
        self.bg:SetColorTexture(1, 1, 1, 0.06)

        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:ClearLines()
        GameTooltip:AddLine(self.task.title, 1, 1, 1, true)
        if self.task.note then
            GameTooltip:AddLine(self.task.note, 0.75, 0.82, 0.90, true)
        end
        GameTooltip:AddLine(" ")

        local typeLabel = ns.TYPE_LABELS[self.task.type] or self.task.type
        if self.task.refId then
            GameTooltip:AddDoubleLine(ns.L.TYPE_LABEL, string.format("%s (ID: %d)", typeLabel, self.task.refId), 0.6, 0.6, 0.65, 0.9, 0.9, 0.95)
        else
            GameTooltip:AddDoubleLine(ns.L.TYPE_LABEL, typeLabel, 0.6, 0.6, 0.65, 0.9, 0.9, 0.95)
        end

        if self.task.type == "ZONE_ITEM" then
            GameTooltip:Show()
            return
        end

        local statusStr = ns.L.STATUS_OPEN
        if self.task.autoDone then
            statusStr = ns.L.STATUS_DONE_AUTO
        elseif self.task.manualDone then
            statusStr = ns.L.STATUS_DONE_MANUAL
        end
        GameTooltip:AddDoubleLine(ns.L.STATUS_LABEL, statusStr, 0.6, 0.6, 0.65, 1, 1, 1)

        if self.task.wp then
            GameTooltip:AddDoubleLine(ns.L.TOOLTIP_WP_LABEL, string.format(ns.L.TOOLTIP_WP_VALUE, self.task.wp.mapID, self.task.wp.x, self.task.wp.y), 0.6, 0.6, 0.65, 0.33, 0.80, 1.0)
        end

        if self.task.type == "REP" and self.task.refId and ns.GetReputationProgress then
            local rep = ns.GetReputationProgress(self.task.refId)
            if rep then
                local repStr
                if rep.exalted then
                    repStr = rep.standing
                else
                    local rem = math.max(0, (rep.max or 0) - (rep.cur or 0))
                    local nextStand = (ns.L.REP_STANDINGS and ns.L.REP_STANDINGS[(rep.reaction or 0) + 1]) or ""
                    repStr = string.format(ns.L.REP_TIP_PROGRESS, rep.standing, rep.cur, rep.max, rem, nextStand)
                end
                GameTooltip:AddDoubleLine(ns.L.REP_LABEL, repStr, 0.6, 0.6, 0.65, 0.22, 0.74, 0.97)
            end
        end

        local missingPreqs = ns.GetMissingQuestPrereqs and ns.GetMissingQuestPrereqs(self.task) or nil
        if missingPreqs then
            for _, pqid in ipairs(missingPreqs) do
                local pqTitle = C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(pqid)
                local pqLabel = pqTitle and string.format("%s (#%d)", pqTitle, pqid) or ("Quest #" .. tostring(pqid))
                GameTooltip:AddLine(string.format(ns.L.PREQ_MISSING_FMT, pqLabel), 0.97, 0.44, 0.44, true)
            end
        end

        local controlsTip = (self.task.wp or self.task.type == "Q") and ns.L.TOOLTIP_CONTROLS_WP or ns.L.TOOLTIP_CONTROLS
        GameTooltip:AddLine(controlsTip, 0.45, 0.48, 0.54)
        GameTooltip:Show()
    end)

    row:SetScript("OnLeave", function(self)
        self.bg:SetColorTexture(1, 1, 1, 0)
        GameTooltip:Hide()
    end)

    row:SetScript("OnClick", function(self, button)
        if not self.task then return end
        if self.task.type == "ZONE_HEADER" then
            if button == "LeftButton" then
                if IsShiftKeyDown() and AllTheThings and AllTheThings.ToggleMiniListForCurrentZone then
                    AllTheThings.ToggleMiniListForCurrentZone(self.task.mapID)
                elseif self.task.settingKey then
                    AITodoDB.settings[self.task.settingKey] = not AITodoDB.settings[self.task.settingKey]
                    ns.RefreshUI()
                end
            end
            return
        end
        if self.task.type == "HEADER" and button == "LeftButton" and self.task.collapseKey then
            AITodoDB.settings.collapsedHeaders = AITodoDB.settings.collapsedHeaders or {}
            AITodoDB.settings.collapsedHeaders[self.task.collapseKey] = not AITodoDB.settings.collapsedHeaders[self.task.collapseKey]
            ns.RefreshUI()
            return
        end
        if not self.taskIndex or self.task.type == "HEADER" or self.task.type == "ZONE_ITEM" then return end
        if button == "LeftButton" then
            if IsShiftKeyDown() then
                ns.ToggleTask(self.taskIndex)
            elseif self.task.wp or (self.task.type == "Q" and self.task.refId) then
                ns.SetTaskWaypoint(self.taskIndex)
            else
                ns.ToggleTask(self.taskIndex)
            end
        elseif button == "RightButton" and IsShiftKeyDown() then
            ns.RemoveTask(self.taskIndex)
        end
    end)

    rowPool[index] = row
    return row
end

function ns.RefreshUI()
    if not mainFrame then return end

    local settings = AITodoDB.settings
    local activeTab = ns.GetActiveTab()
    local tasks = ns.GetTasks(activeTab)
    local doneCount, totalCount = ns.GetProgress(activeTab)

    -- Progress text
    if totalCount > 0 and doneCount == totalCount then
        progressText:SetText(string.format("|cff4ade80%d/%d|r", doneCount, totalCount))
    else
        progressText:SetText(string.format("|cff9ca3af%d/%d|r", doneCount, totalCount))
    end

    -- Update tab labels & active highlight
    local tabMeta = {
        { key = "RUN", label = ns.L.TAB_RUN },
        { key = "DAILY", label = ns.L.TAB_DAILY },
        { key = "WEEKLY", label = ns.L.TAB_WEEKLY },
    }
    for _, tm in ipairs(tabMeta) do
        local btn = tabButtons[tm.key]
        if btn then
            local d, t = ns.GetProgress(tm.key)
            if t > 0 then
                btn.label:SetText(string.format("%s %d/%d", tm.label, d, t))
            else
                btn.label:SetText(tm.label)
            end
            ns.SetButtonActive(btn, activeTab == tm.key)
        end
    end

    collapseBtn.label:SetText(settings.collapsed and "+" or "-")

    if settings.collapsed then
        tabBarFrame:Hide()
        resetBarFrame:Hide()
        scrollFrame:Hide()
        emptyText:Hide()
        mainFrame:SetHeight(HEADER_HEIGHT)
        return
    else
        tabBarFrame:Show()
        scrollFrame:Show()
        mainFrame:SetHeight(settings.height or 380)
    end

    local resetLabel = ns.GetResetRemainingText and ns.GetResetRemainingText(activeTab) or nil
    scrollFrame:ClearAllPoints()
    if resetLabel then
        resetBarText:SetText(resetLabel)
        resetBarFrame:Show()
        scrollFrame:SetPoint("TOPLEFT", resetBarFrame, "BOTTOMLEFT", PAD, -4)
        scrollFrame:SetPoint("BOTTOMRIGHT", mainFrame, "BOTTOMRIGHT", -PAD, 6)
    else
        resetBarFrame:Hide()
        scrollFrame:SetPoint("TOPLEFT", tabBarFrame, "BOTTOMLEFT", PAD, -6)
        scrollFrame:SetPoint("BOTTOMRIGHT", mainFrame, "BOTTOMRIGHT", -PAD, 6)
    end

    -- Hide all pooled rows first
    local inCombat = InCombatLockdown and InCombatLockdown()
    for _, row in ipairs(rowPool) do
        row:Hide()
        if not inCombat and row.targetBtn then
            row.targetBtn:Hide()
        end
    end

    local visibleIndex = 0
    local yOffset = 0
    local contentWidth = scrollFrame:GetWidth()
    if contentWidth < 50 then contentWidth = (settings.width or 330) - (PAD * 2) end
    contentFrame:SetWidth(contentWidth)

    -- Precompute per-header progress counts (supports Level 1 '#' and Level 2 '##')
    local headerStats = {}
    local activeL1Idx = nil
    local activeL2Idx = nil
    for i, task in ipairs(tasks) do
        if task.type == "HEADER" then
            headerStats[i] = { done = 0, total = 0 }
            if task.level == 2 then
                activeL2Idx = i
            else
                activeL1Idx = i
                activeL2Idx = nil
            end
        elseif not ns.IsTaskUnlocked or ns.IsTaskUnlocked(task) then
            local isDoneTask = ns.IsTaskDone(task)
            if activeL1Idx then
                headerStats[activeL1Idx].total = headerStats[activeL1Idx].total + 1
                if isDoneTask then headerStats[activeL1Idx].done = headerStats[activeL1Idx].done + 1 end
            end
            if activeL2Idx then
                headerStats[activeL2Idx].total = headerStats[activeL2Idx].total + 1
                if isDoneTask then headerStats[activeL2Idx].done = headerStats[activeL2Idx].done + 1 end
            end
        end
    end

    local l1Collapsed = false
    local l2Collapsed = false
    for i, task in ipairs(tasks) do
        local isDone = ns.IsTaskDone(task)
        local shouldShow = true
        if task.type == "HEADER" then
            local lvl = (task.level == 2) and 2 or 1
            local cKey = string.format("%s:%d:%s", activeTab, lvl, task.title or "")
            local isCol = (settings.collapsedHeaders and settings.collapsedHeaders[cKey]) == true
            if lvl == 1 then
                l1Collapsed = isCol
                l2Collapsed = false
            else
                if l1Collapsed then
                    shouldShow = false
                else
                    l2Collapsed = isCol
                end
            end
        else
            if l1Collapsed or l2Collapsed then
                shouldShow = false
            elseif ns.IsTaskRepUnlocked and not ns.IsTaskRepUnlocked(task) then
                shouldShow = false
            elseif settings.hideCompleted and isDone then
                shouldShow = false
            end
        end

        if shouldShow then
            local isLockedPreq = (task.type ~= "HEADER") and (ns.GetMissingQuestPrereqs and ns.GetMissingQuestPrereqs(task) ~= nil)
            visibleIndex = visibleIndex + 1
            local row = AcquireRow(visibleIndex)
            row.taskIndex = i
            row.task = task

            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", contentFrame, "TOPLEFT", 0, -yOffset)
            row:SetPoint("TOPRIGHT", contentFrame, "TOPRIGHT", 0, -yOffset)

            if task.type == "HEADER" then
                local lvl = (task.level == 2) and 2 or 1
                local cKey = string.format("%s:%d:%s", activeTab, lvl, task.title or "")
                local isCollapsed = (settings.collapsedHeaders and settings.collapsedHeaders[cKey]) == true
                local arrow = isCollapsed and "[+]" or "[-]"
                local st = headerStats[i]
                local label = string.format("%s %s", arrow, task.title)
                if st and st.total > 0 then
                    local cntColor = (st.done == st.total) and "|cff4ade80" or "|cff9ca3af"
                    label = string.format("%s %s %s(%d/%d)|r", arrow, task.title, cntColor, st.done, st.total)
                end
                row.task = { type = "HEADER", title = task.title, collapseKey = cKey }
                row.check:Hide()
                row.badge:SetText("")
                row.badge:SetWidth(1)
                row.qIcon1:Hide()
                row.qIcon2:Hide()
                row.targetBtn.npcName = nil
                if not inCombat then row.targetBtn:Hide() end
                row.text:ClearAllPoints()
                row.text:SetPoint("LEFT", row, "LEFT", (lvl == 2) and 14 or 4, 0)
                row.text:SetPoint("RIGHT", row, "RIGHT", -4, 0)
                row.text:SetText(label)
                if lvl == 2 then
                    row.text:SetTextColor(0.60, 0.82, 0.96)
                else
                    row.text:SetTextColor(0.33, 0.80, 1.0)
                end
                row.divider:Show()
            else
                row.check:Show()
                row.divider:Hide()

                if isDone then
                    row.check:SetBackdropColor(0.10, 0.25, 0.16, 0.95)
                    row.check:SetBackdropBorderColor(0.29, 0.87, 0.50, 0.95)
                    row.checkFill:Show()
                else
                    row.check:SetBackdropColor(0.08, 0.09, 0.12, 0.95)
                    row.check:SetBackdropBorderColor(0.32, 0.36, 0.44, 0.95)
                    row.checkFill:Hide()
                end

                local rightPad = -6
                local activeNpc, isObjective = ResolveTaskNPCState(task)
                local macroText = (not isLockedPreq and activeNpc) and BuildTargetMacro(activeNpc) or nil
                if not isLockedPreq and activeNpc and macroText then
                    row.targetBtn.npcName = activeNpc
                    row.targetBtn.icon:SetTexture(
                        isObjective
                            and "Interface\\TargetingFrame\\UI-RaidTargetingIcon_7"
                            or "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1"
                    )
                    if not inCombat then
                        row.targetBtn:SetAttribute("macrotext", macroText)
                        row.targetBtn:Show()
                    end
                    rightPad = -24
                else
                    row.targetBtn.npcName = nil
                    if not inCombat then
                        row.targetBtn:Hide()
                    end
                end

                if task.type ~= "MANUAL" then
                    local c = TYPE_COLORS[task.type] or TYPE_COLORS.MANUAL
                    row.badge:SetText(task.type)
                    if isLockedPreq then
                        row.badge:SetTextColor(0.40, 0.42, 0.46, 0.70)
                    else
                        row.badge:SetTextColor(c[1], c[2], c[3], isDone and 0.45 or 0.95)
                    end
                    row.badge:SetWidth((task.type == "Q") and 14 or 22)
                    local lastIcon = ApplyQuestPhaseIcons(row, task, isDone or isLockedPreq)
                    row.text:ClearAllPoints()
                    row.text:SetPoint("LEFT", lastIcon or row.badge, "RIGHT", 4, 0)
                    row.text:SetPoint("RIGHT", row, "RIGHT", rightPad, 0)
                else
                    row.badge:SetText("")
                    row.badge:SetWidth(1)
                    row.qIcon1:Hide()
                    row.qIcon2:Hide()
                    row.text:ClearAllPoints()
                    row.text:SetPoint("LEFT", row.check, "RIGHT", 6, 0)
                    row.text:SetPoint("RIGHT", row, "RIGHT", rightPad, 0)
                end

                local displayTitle = task.title
                if task.type == "REP" and task.refId and ns.GetReputationProgress then
                    local rep = ns.GetReputationProgress(task.refId)
                    if rep then
                        if rep.exalted then
                            displayTitle = string.format(ns.L.REP_ROW_EXALTED, task.title, rep.standing)
                        else
                            local rem = math.max(0, (rep.max or 0) - (rep.cur or 0))
                            displayTitle = string.format(ns.L.REP_ROW_PROGRESS, task.title, rep.standing, rem)
                        end
                    end
                end

                row.text:SetText(displayTitle)
                if isDone or isLockedPreq then
                    row.text:SetTextColor(0.45, 0.48, 0.54)
                else
                    row.text:SetTextColor(0.92, 0.94, 0.96)
                end
            end

            row:Show()
            yOffset = yOffset + ROW_HEIGHT
        end
    end

    -- Standing ATT Zone Drops & Vendors sections
    local function RenderATTSection(attData, headerFmt, settingKey)
        if not attData or (attData.total or 0) <= 0 then return end
        visibleIndex = visibleIndex + 1
        local zRow = AcquireRow(visibleIndex)
        local isExpanded = settings[settingKey] == true
        local arrow = isExpanded and "[-]" or "[+]"
        local countColor = (attData.collected == attData.total) and "|cff4ade80" or "|cff55ccff"
        local headerLabel = string.format("%s %s: %s%d/%d|r", arrow, string.format(headerFmt, attData.zone or ""), countColor, attData.collected or 0, attData.total or 0)

        zRow.taskIndex = nil
        zRow.task = { type = "ZONE_HEADER", title = headerLabel, mapID = attData.mapID, settingKey = settingKey }
        zRow:ClearAllPoints()
        zRow:SetPoint("TOPLEFT", contentFrame, "TOPLEFT", 0, -yOffset)
        zRow:SetPoint("TOPRIGHT", contentFrame, "TOPRIGHT", 0, -yOffset)
        zRow.check:Hide()
        zRow.badge:SetText("")
        zRow.badge:SetWidth(1)
        zRow.qIcon1:Hide()
        zRow.qIcon2:Hide()
        zRow.targetBtn.npcName = nil
        if not inCombat then zRow.targetBtn:Hide() end
        zRow.text:ClearAllPoints()
        zRow.text:SetPoint("LEFT", zRow, "LEFT", 4, 0)
        zRow.text:SetPoint("RIGHT", zRow, "RIGHT", -4, 0)
        zRow.text:SetText(headerLabel)
        zRow.text:SetTextColor(0.33, 0.80, 1.0)
        zRow.divider:Show()
        zRow:Show()
        yOffset = yOffset + ROW_HEIGHT

        if isExpanded and attData.missing then
            for _, item in ipairs(attData.missing) do
                visibleIndex = visibleIndex + 1
                local iRow = AcquireRow(visibleIndex)
                local isQuestEntry = item.questID ~= nil
                iRow.taskIndex = nil
                iRow.task = { type = "ZONE_ITEM", title = item.name, refId = item.questID or item.itemID }
                iRow:ClearAllPoints()
                iRow:SetPoint("TOPLEFT", contentFrame, "TOPLEFT", 0, -yOffset)
                iRow:SetPoint("TOPRIGHT", contentFrame, "TOPRIGHT", 0, -yOffset)
                iRow.check:Hide()
                iRow.divider:Hide()
                iRow.qIcon1:Hide()
                iRow.qIcon2:Hide()
                iRow.targetBtn.npcName = nil
                if not inCombat then iRow.targetBtn:Hide() end

                local c = isQuestEntry and TYPE_COLORS.Q or TYPE_COLORS.TM
                iRow.badge:SetText(isQuestEntry and "Q" or "ATT")
                iRow.badge:SetTextColor(c[1], c[2], c[3], 0.95)
                iRow.badge:SetWidth(isQuestEntry and 14 or 24)
                iRow.text:ClearAllPoints()
                iRow.text:SetPoint("LEFT", iRow.badge, "RIGHT", 4, 0)
                iRow.text:SetPoint("RIGHT", iRow, "RIGHT", -6, 0)
                iRow.text:SetText(item.name)
                iRow.text:SetTextColor(0.88, 0.90, 0.94)
                iRow:Show()
                yOffset = yOffset + ROW_HEIGHT
            end
        end
    end

    if activeTab == "RUN" then
        if settings.attShowDrops ~= false then
            RenderATTSection(ns.GetZoneDrops(), ns.L.ZONE_DROPS_HEADER, "showZoneDrops")
        end
        if settings.attShowVendors ~= false then
            RenderATTSection(ns.GetZoneVendors(), ns.L.ZONE_VENDORS_HEADER, "showZoneVendors")
        end
        if settings.attShowRares ~= false then
            RenderATTSection(ns.GetZoneRares(), ns.L.ZONE_RARES_HEADER, "showZoneRares")
        end
        if settings.attShowEvents ~= false then
            RenderATTSection(ns.GetZoneEvents(), ns.L.ZONE_EVENTS_HEADER, "showZoneEvents")
        end
    end

    contentFrame:SetHeight(math.max(1, yOffset))
    if scrollFrame then
        local maxScroll = math.max(0, yOffset - scrollFrame:GetHeight())
        if scrollFrame:GetVerticalScroll() > maxScroll then
            scrollFrame:SetVerticalScroll(maxScroll)
        end
    end

    if visibleIndex == 0 then
        if totalCount == 0 then
            emptyText:SetText(ns.L.EMPTY_NO_TASKS)
        else
            emptyText:SetText(ns.L.EMPTY_ALL_DONE)
        end
        emptyText:Show()
    else
        emptyText:Hide()
    end
end

function ns.ApplyUILocale()
    if exportBtn then exportBtn.label:SetText(ns.L.BTN_EXPORT) end
    if navBtn then navBtn.label:SetText(ns.L.BTN_NAV) end
end

function ns.ResetScroll()
    if scrollFrame then
        scrollFrame:SetVerticalScroll(0)
    end
end

function ns.ToggleMainFrame()
    if not mainFrame then return end
    local shown = not mainFrame:IsShown()
    AITodoDB.settings.shown = shown
    if shown then
        mainFrame:Show()
        ns.RefreshUI()
    else
        mainFrame:Hide()
    end
end

function ns.ResetPosition()
    if not mainFrame or not AITodoDB or not AITodoDB.settings then return end
    AITodoDB.settings.point = nil
    RestorePosition()
    if not mainFrame:IsShown() then
        AITodoDB.settings.shown = true
        mainFrame:Show()
    end
    ns.RefreshUI()
end

function ns.InitUI()
    if mainFrame then return end
    local settings = AITodoDB.settings
    local frameWidth = math.max(365, settings.width or 365)
    settings.width = frameWidth

    mainFrame = CreateFrame("Frame", "AITodoFrame", UIParent, "BackdropTemplate")
    mainFrame:SetSize(frameWidth, settings.height or 380)
    mainFrame:SetBackdrop(ns.BACKDROP_MAIN)
    mainFrame:SetBackdropColor(0.07, 0.08, 0.10, 0.90)
    mainFrame:SetBackdropBorderColor(0.22, 0.24, 0.28, 0.95)
    mainFrame:SetClampedToScreen(true)
    mainFrame:SetMovable(true)
    mainFrame:EnableMouse(true)
    RestorePosition()

    -- Header
    headerFrame = CreateFrame("Frame", nil, mainFrame, "BackdropTemplate")
    headerFrame:SetHeight(HEADER_HEIGHT)
    headerFrame:SetPoint("TOPLEFT", mainFrame, "TOPLEFT", 0, 0)
    headerFrame:SetPoint("TOPRIGHT", mainFrame, "TOPRIGHT", 0, 0)
    headerFrame:SetBackdrop(ns.BACKDROP_MAIN)
    headerFrame:SetBackdropColor(0.05, 0.05, 0.07, 0.95)
    headerFrame:SetBackdropBorderColor(0.22, 0.24, 0.28, 0.95)
    headerFrame:EnableMouse(true)
    headerFrame:RegisterForDrag("LeftButton")
    headerFrame:SetScript("OnDragStart", function()
        if not AITodoDB.settings.locked then
            mainFrame:StartMoving()
        end
    end)
    headerFrame:SetScript("OnDragStop", function()
        mainFrame:StopMovingOrSizing()
        SavePosition()
    end)

    titleText = headerFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleText:SetPoint("LEFT", headerFrame, "LEFT", 10, 0)
    titleText:SetText("|cff55ccffAITodo|r")

    progressText = headerFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    progressText:SetPoint("LEFT", titleText, "RIGHT", 6, 0)

    -- Header Buttons (right to left)
    closeBtn = ns.CreateCleanButton(headerFrame, "×", 20, 18, function() return ns.L.BTN_HIDE_TIP end, function()
        ns.ToggleMainFrame()
    end)
    closeBtn:SetPoint("RIGHT", headerFrame, "RIGHT", -5, 0)

    collapseBtn = ns.CreateCleanButton(headerFrame, "-", 20, 18, function() return ns.L.BTN_COLLAPSE_TIP end, function()
        AITodoDB.settings.collapsed = not AITodoDB.settings.collapsed
        ns.RefreshUI()
    end)
    collapseBtn:SetPoint("RIGHT", closeBtn, "LEFT", -3, 0)

    settingsBtn = ns.CreateCleanButton(headerFrame, "", 20, 18, function() return ns.L.BTN_SETTINGS_TIP end, function()
        if ns.ToggleSettings then ns.ToggleSettings() end
    end)
    settingsBtn:SetPoint("RIGHT", collapseBtn, "LEFT", -3, 0)
    settingsBtn.gear = settingsBtn:CreateTexture(nil, "OVERLAY")
    settingsBtn.gear:SetSize(13, 13)
    settingsBtn.gear:SetPoint("CENTER", 0, 0)
    settingsBtn.gear:SetTexture("Interface\\WorldMap\\Gear_64")
    settingsBtn.gear:SetTexCoord(0, 0.5, 0, 0.5)
    settingsBtn.gear:SetDesaturated(true)
    settingsBtn.gear:SetVertexColor(0.85, 0.88, 0.93)

    exportBtn = ns.CreateCleanButton(headerFrame, ns.L.BTN_EXPORT, 30, 18, function() return ns.L.BTN_EXPORT_TIP end, function()
        ns.ShowModal("EXPORT")
    end)
    exportBtn:SetPoint("RIGHT", settingsBtn, "LEFT", -3, 0)

    importBtn = ns.CreateCleanButton(headerFrame, "+", 20, 18, function() return ns.L.BTN_IMPORT_TIP end, function()
        ns.ShowModal("IMPORT")
    end)
    importBtn:SetPoint("RIGHT", exportBtn, "LEFT", -3, 0)

    navBtn = ns.CreateCleanButton(headerFrame, ns.L.BTN_NAV, 30, 18, function() return ns.L.BTN_NAV_TIP end, function()
        ns.SetNextWaypoint()
    end)
    navBtn:SetPoint("RIGHT", importBtn, "LEFT", -3, 0)

    -- Tab Bar (Run | Daily | Weekly)
    tabBarFrame = CreateFrame("Frame", nil, mainFrame, "BackdropTemplate")
    tabBarFrame:SetHeight(TAB_HEIGHT)
    tabBarFrame:SetPoint("TOPLEFT", headerFrame, "BOTTOMLEFT", 0, 1)
    tabBarFrame:SetPoint("TOPRIGHT", headerFrame, "BOTTOMRIGHT", 0, 1)
    tabBarFrame:SetBackdrop(ns.BACKDROP_MAIN)
    tabBarFrame:SetBackdropColor(0.06, 0.07, 0.09, 0.95)
    tabBarFrame:SetBackdropBorderColor(0.20, 0.22, 0.26, 0.95)

    local tabDefs = {
        { key = "RUN", label = ns.L.TAB_RUN },
        { key = "DAILY", label = ns.L.TAB_DAILY },
        { key = "WEEKLY", label = ns.L.TAB_WEEKLY },
    }
    local tabWidth = math.floor((frameWidth - 16) / 3)
    for idx, td in ipairs(tabDefs) do
        local tBtn = ns.CreateCleanButton(tabBarFrame, td.label, tabWidth, 16, nil, function()
            ns.SetActiveTab(td.key)
        end)
        if idx == 1 then
            tBtn:SetPoint("LEFT", tabBarFrame, "LEFT", 6, 0)
        else
            tBtn:SetPoint("LEFT", tabButtons[tabDefs[idx - 1].key], "RIGHT", 4, 0)
        end
        tabButtons[td.key] = tBtn
    end

    -- Reset countdown bar (visible on Daily / Weekly)
    resetBarFrame = CreateFrame("Frame", nil, mainFrame)
    resetBarFrame:SetHeight(16)
    resetBarFrame:SetPoint("TOPLEFT", tabBarFrame, "BOTTOMLEFT", 0, -2)
    resetBarFrame:SetPoint("TOPRIGHT", tabBarFrame, "BOTTOMRIGHT", 0, -2)
    resetBarFrame:Hide()

    resetBarText = resetBarFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    resetBarText:SetPoint("LEFT", resetBarFrame, "LEFT", 10, 0)
    resetBarText:SetTextColor(0.58, 0.64, 0.72)

    -- Scrollable task list (clean mousewheel scroll without heavy scrollbar)
    scrollFrame = CreateFrame("ScrollFrame", nil, mainFrame)
    scrollFrame:SetPoint("TOPLEFT", tabBarFrame, "BOTTOMLEFT", PAD, -6)
    scrollFrame:SetPoint("BOTTOMRIGHT", mainFrame, "BOTTOMRIGHT", -PAD, 6)
    scrollFrame:EnableMouseWheel(true)
    scrollFrame:SetScript("OnMouseWheel", function(self, delta)
        local current = self:GetVerticalScroll()
        local maxScroll = math.max(0, contentFrame:GetHeight() - self:GetHeight())
        local nextScroll = math.max(0, math.min(maxScroll, current - (delta * ROW_HEIGHT * 2)))
        self:SetVerticalScroll(nextScroll)
    end)

    contentFrame = CreateFrame("Frame", nil, scrollFrame)
    contentFrame:SetSize(300, 1)
    scrollFrame:SetScrollChild(contentFrame)

    emptyText = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyText:SetPoint("CENTER", scrollFrame, "CENTER", 0, 0)
    emptyText:SetTextColor(0.55, 0.58, 0.64)
    emptyText:SetJustifyH("CENTER")

    if settings.shown == false then
        mainFrame:Hide()
    else
        mainFrame:Show()
    end

    ns.RefreshUI()
end
