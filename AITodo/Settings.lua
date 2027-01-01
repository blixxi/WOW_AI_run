local _, ns = ...

local settingsFrame
local titleFS
local generalHeaderFS
local attHeaderFS
local langHeaderFS

local chkLocked
local chkHideDone
local chkAutoNav
local chkDrops
local chkVendors
local chkRares
local chkEvents

local btnScopeSub
local btnScopeZone
local langBtns = {}
local btnResetPos
local btnClearList

local function CreateCheckRow(parent, yOffset, getter, setter)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(22)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, yOffset)
    row:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -12, yOffset)

    row.box = CreateFrame("Frame", nil, row, "BackdropTemplate")
    row.box:SetSize(14, 14)
    row.box:SetPoint("LEFT", row, "LEFT", 0, 0)
    row.box:SetBackdrop(ns.BACKDROP_MAIN)

    row.fill = row.box:CreateTexture(nil, "ARTWORK")
    row.fill:SetPoint("TOPLEFT", 2, -2)
    row.fill:SetPoint("BOTTOMRIGHT", -2, 2)
    row.fill:SetColorTexture(0.29, 0.87, 0.50, 0.95)

    row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.label:SetPoint("LEFT", row.box, "RIGHT", 8, 0)
    row.label:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    row.label:SetJustifyH("LEFT")

    row.UpdateState = function()
        local checked = getter() == true
        if checked then
            row.box:SetBackdropColor(0.10, 0.25, 0.16, 0.95)
            row.box:SetBackdropBorderColor(0.29, 0.87, 0.50, 0.95)
            row.fill:Show()
        else
            row.box:SetBackdropColor(0.08, 0.09, 0.12, 0.95)
            row.box:SetBackdropBorderColor(0.32, 0.36, 0.44, 0.95)
            row.fill:Hide()
        end
    end

    row:SetScript("OnClick", function()
        setter(not getter())
        row.UpdateState()
    end)

    return row
end

local function RefreshSettingsUI()
    if not settingsFrame then return end
    local s = AITodoDB and AITodoDB.settings or {}
    chkLocked.UpdateState()
    chkHideDone.UpdateState()
    chkAutoNav.UpdateState()
    chkDrops.UpdateState()
    chkVendors.UpdateState()
    chkRares.UpdateState()
    chkEvents.UpdateState()

    local scope = s.attScope or "SUBZONE"
    ns.SetButtonActive(btnScopeSub, scope == "SUBZONE")
    ns.SetButtonActive(btnScopeZone, scope == "ZONE")

    local loc = s.locale or "auto"
    for k, btn in pairs(langBtns) do
        ns.SetButtonActive(btn, loc == k)
    end
end

function ns.ApplySettingsLocale()
    if not settingsFrame then return end
    titleFS:SetText("|cff55ccff" .. ns.L.SETTINGS_TITLE .. "|r")
    generalHeaderFS:SetText(ns.L.SETTINGS_SECTION_GENERAL)
    attHeaderFS:SetText(ns.L.SETTINGS_SECTION_ATT)
    langHeaderFS:SetText(ns.L.SETTINGS_SECTION_LANG)

    chkLocked.label:SetText(ns.L.SETTINGS_LOCK)
    chkHideDone.label:SetText(ns.L.SETTINGS_HIDE_DONE)
    chkAutoNav.label:SetText(ns.L.SETTINGS_AUTONAV)
    chkDrops.label:SetText(ns.L.SETTINGS_ATT_DROPS)
    chkVendors.label:SetText(ns.L.SETTINGS_ATT_VENDORS)
    chkRares.label:SetText(ns.L.SETTINGS_ATT_RARES)
    chkEvents.label:SetText(ns.L.SETTINGS_ATT_EVENTS)

    btnScopeSub.label:SetText(ns.L.SETTINGS_SCOPE_SUBZONE)
    btnScopeZone.label:SetText(ns.L.SETTINGS_SCOPE_ZONE)
    btnResetPos.label:SetText(ns.L.SETTINGS_RESET_POS)
    btnClearList.label:SetText(ns.L.SETTINGS_CLEAR_LIST)
end

local function EnsureSettingsFrame()
    if settingsFrame then return end

    settingsFrame = CreateFrame("Frame", "AITodoSettingsFrame", UIParent, "BackdropTemplate")
    settingsFrame:SetSize(330, 410)
    settingsFrame:SetPoint("CENTER")
    settingsFrame:SetFrameStrata("DIALOG")
    settingsFrame:SetBackdrop(ns.BACKDROP_MAIN)
    settingsFrame:SetBackdropColor(0.06, 0.07, 0.09, 0.96)
    settingsFrame:SetBackdropBorderColor(0.28, 0.31, 0.36, 1)
    settingsFrame:SetMovable(true)
    settingsFrame:EnableMouse(true)
    settingsFrame:SetClampedToScreen(true)
    settingsFrame:RegisterForDrag("LeftButton")
    settingsFrame:SetScript("OnDragStart", settingsFrame.StartMoving)
    settingsFrame:SetScript("OnDragStop", settingsFrame.StopMovingOrSizing)
    settingsFrame:Hide()
    table.insert(UISpecialFrames, "AITodoSettingsFrame")

    titleFS = settingsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleFS:SetPoint("TOPLEFT", settingsFrame, "TOPLEFT", 12, -10)

    local closeBtn = ns.CreateCleanButton(settingsFrame, "×", 20, 18, nil, function()
        settingsFrame:Hide()
    end)
    closeBtn:SetPoint("TOPRIGHT", settingsFrame, "TOPRIGHT", -8, -8)

    local y = -36
    generalHeaderFS = settingsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    generalHeaderFS:SetPoint("TOPLEFT", settingsFrame, "TOPLEFT", 12, y)
    generalHeaderFS:SetTextColor(0.33, 0.80, 1.0)
    y = y - 18

    chkLocked = CreateCheckRow(settingsFrame, y,
        function() return AITodoDB.settings.locked end,
        function(v) AITodoDB.settings.locked = v; if ns.RefreshUI then ns.RefreshUI() end end
    )
    y = y - 22

    chkHideDone = CreateCheckRow(settingsFrame, y,
        function() return AITodoDB.settings.hideCompleted end,
        function(v) AITodoDB.settings.hideCompleted = v; if ns.RefreshUI then ns.RefreshUI() end end
    )
    y = y - 22

    chkAutoNav = CreateCheckRow(settingsFrame, y,
        function() return AITodoDB.settings.autoNav == true end,
        function(v) AITodoDB.settings.autoNav = v; if ns.RefreshUI then ns.RefreshUI() end end
    )
    y = y - 30

    attHeaderFS = settingsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    attHeaderFS:SetPoint("TOPLEFT", settingsFrame, "TOPLEFT", 12, y)
    attHeaderFS:SetTextColor(0.33, 0.80, 1.0)
    y = y - 22

    btnScopeSub = ns.CreateCleanButton(settingsFrame, "", 148, 20, nil, function()
        AITodoDB.settings.attScope = "SUBZONE"
        ns.RefreshATTZoneDrops()
        if ns.RefreshUI then ns.RefreshUI() end
        RefreshSettingsUI()
    end)
    btnScopeSub:SetPoint("TOPLEFT", settingsFrame, "TOPLEFT", 12, y)

    btnScopeZone = ns.CreateCleanButton(settingsFrame, "", 148, 20, nil, function()
        AITodoDB.settings.attScope = "ZONE"
        ns.RefreshATTZoneDrops()
        if ns.RefreshUI then ns.RefreshUI() end
        RefreshSettingsUI()
    end)
    btnScopeZone:SetPoint("LEFT", btnScopeSub, "RIGHT", 8, 0)
    y = y - 28

    chkDrops = CreateCheckRow(settingsFrame, y,
        function() return AITodoDB.settings.attShowDrops ~= false end,
        function(v) AITodoDB.settings.attShowDrops = v; if ns.RefreshUI then ns.RefreshUI() end end
    )
    y = y - 22

    chkVendors = CreateCheckRow(settingsFrame, y,
        function() return AITodoDB.settings.attShowVendors ~= false end,
        function(v) AITodoDB.settings.attShowVendors = v; if ns.RefreshUI then ns.RefreshUI() end end
    )
    y = y - 22

    chkRares = CreateCheckRow(settingsFrame, y,
        function() return AITodoDB.settings.attShowRares ~= false end,
        function(v) AITodoDB.settings.attShowRares = v; if ns.RefreshUI then ns.RefreshUI() end end
    )
    y = y - 22

    chkEvents = CreateCheckRow(settingsFrame, y,
        function() return AITodoDB.settings.attShowEvents ~= false end,
        function(v) AITodoDB.settings.attShowEvents = v; if ns.RefreshUI then ns.RefreshUI() end end
    )
    y = y - 30

    langHeaderFS = settingsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    langHeaderFS:SetPoint("TOPLEFT", settingsFrame, "TOPLEFT", 12, y)
    langHeaderFS:SetTextColor(0.33, 0.80, 1.0)
    y = y - 20

    local langs = {
        { key = "auto", label = "Auto" },
        { key = "de", label = "Deutsch" },
        { key = "en", label = "English" },
    }
    for idx, ld in ipairs(langs) do
        local b = ns.CreateCleanButton(settingsFrame, ld.label, 96, 20, nil, function()
            AITodoDB.settings.locale = ld.key
            ns.ApplyLocale(ld.key)
            if ns.ApplyUILocale then ns.ApplyUILocale() end
            ns.ApplySettingsLocale()
            if ns.RefreshUI then ns.RefreshUI() end
            RefreshSettingsUI()
        end)
        if idx == 1 then
            b:SetPoint("TOPLEFT", settingsFrame, "TOPLEFT", 12, y)
        else
            b:SetPoint("LEFT", langBtns[langs[idx - 1].key], "RIGHT", 9, 0)
        end
        langBtns[ld.key] = b
    end
    y = y - 32

    btnResetPos = ns.CreateCleanButton(settingsFrame, "", 148, 22, nil, function()
        if ns.ResetPosition then ns.ResetPosition() end
    end)
    btnResetPos:SetPoint("TOPLEFT", settingsFrame, "TOPLEFT", 12, y)

    btnClearList = ns.CreateCleanButton(settingsFrame, "", 148, 22, nil, function()
        ns.ClearTasks()
        print(ns.L.MSG_CLEARED)
    end)
    btnClearList:SetPoint("LEFT", btnResetPos, "RIGHT", 8, 0)

    ns.ApplySettingsLocale()
end

function ns.ToggleSettings()
    EnsureSettingsFrame()
    if settingsFrame:IsShown() then
        settingsFrame:Hide()
    else
        ns.ApplySettingsLocale()
        RefreshSettingsUI()
        settingsFrame:Show()
    end
end
