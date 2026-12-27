local _, ns = ...

ns.BACKDROP_MAIN = {
    bgFile = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Buttons\\WHITE8x8",
    edgeSize = 1,
}

function ns.CreateCleanButton(parent, label, width, height, tooltipText, onClick)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(width, height)
    btn:SetBackdrop(ns.BACKDROP_MAIN)
    btn:SetBackdropColor(0.14, 0.16, 0.20, 0.9)
    btn:SetBackdropBorderColor(0.24, 0.27, 0.33, 0.9)

    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("CENTER")
    fs:SetText(label)
    fs:SetTextColor(0.85, 0.88, 0.92)
    btn.label = fs

    btn:SetScript("OnEnter", function(self)
        self:SetBackdropColor(0.22, 0.25, 0.31, 1)
        self:SetBackdropBorderColor(0.35, 0.75, 0.95, 0.9)
        local resolvedTip = type(tooltipText) == "function" and tooltipText() or tooltipText
        if resolvedTip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(resolvedTip, 1, 1, 1)
            GameTooltip:Show()
        end
    end)
    btn:SetScript("OnLeave", function(self)
        if not self.isActive then
            self:SetBackdropColor(0.14, 0.16, 0.20, 0.9)
            self:SetBackdropBorderColor(0.24, 0.27, 0.33, 0.9)
        else
            self:SetBackdropColor(0.15, 0.35, 0.45, 0.95)
            self:SetBackdropBorderColor(0.33, 0.80, 1.0, 0.95)
        end
        GameTooltip:Hide()
    end)
    btn:SetScript("OnClick", onClick)
    return btn
end

function ns.SetButtonActive(btn, active)
    btn.isActive = active
    if active then
        btn:SetBackdropColor(0.15, 0.35, 0.45, 0.95)
        btn:SetBackdropBorderColor(0.33, 0.80, 1.0, 0.95)
        btn.label:SetTextColor(1, 1, 1)
    else
        btn:SetBackdropColor(0.14, 0.16, 0.20, 0.9)
        btn:SetBackdropBorderColor(0.24, 0.27, 0.33, 0.9)
        btn.label:SetTextColor(0.85, 0.88, 0.92)
    end
end

local modalFrame

local function CreateModal()
    if modalFrame then return modalFrame end

    modalFrame = CreateFrame("Frame", "AITodoModal", UIParent, "BackdropTemplate")
    modalFrame:SetSize(480, 340)
    modalFrame:SetPoint("CENTER")
    modalFrame:SetFrameStrata("DIALOG")
    modalFrame:SetBackdrop(ns.BACKDROP_MAIN)
    modalFrame:SetBackdropColor(0.07, 0.08, 0.10, 0.96)
    modalFrame:SetBackdropBorderColor(0.28, 0.32, 0.38, 1)
    modalFrame:SetMovable(true)
    modalFrame:EnableMouse(true)
    modalFrame:RegisterForDrag("LeftButton")
    modalFrame:SetScript("OnDragStart", modalFrame.StartMoving)
    modalFrame:SetScript("OnDragStop", modalFrame.StopMovingOrSizing)
    modalFrame:Hide()

    modalFrame.title = modalFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    modalFrame.title:SetPoint("TOPLEFT", modalFrame, "TOPLEFT", 12, -10)
    modalFrame.title:SetTextColor(0.33, 0.80, 1.0)

    local closeX = ns.CreateCleanButton(modalFrame, "×", 20, 20, function() return ns.L.MODAL_CLOSE end, function()
        modalFrame:Hide()
    end)
    closeX:SetPoint("TOPRIGHT", modalFrame, "TOPRIGHT", -8, -8)

    local boxContainer = CreateFrame("Frame", nil, modalFrame, "BackdropTemplate")
    boxContainer:SetPoint("TOPLEFT", modalFrame, "TOPLEFT", 12, -36)
    boxContainer:SetPoint("BOTTOMRIGHT", modalFrame, "BOTTOMRIGHT", -12, 62)
    boxContainer:SetBackdrop(ns.BACKDROP_MAIN)
    boxContainer:SetBackdropColor(0.04, 0.05, 0.06, 0.95)
    boxContainer:SetBackdropBorderColor(0.20, 0.22, 0.26, 1)

    local sf = CreateFrame("ScrollFrame", nil, boxContainer, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", boxContainer, "TOPLEFT", 6, -6)
    sf:SetPoint("BOTTOMRIGHT", boxContainer, "BOTTOMRIGHT", -24, 6)

    local eb = CreateFrame("EditBox", nil, sf)
    eb:SetMultiLine(true)
    eb:SetFontObject(ChatFontNormal)
    eb:SetWidth(420)
    eb:SetAutoFocus(false)
    eb:SetScript("OnEscapePressed", function()
        modalFrame:Hide()
    end)
    sf:SetScrollChild(eb)
    modalFrame.editBox = eb

    boxContainer:SetScript("OnMouseDown", function()
        eb:SetFocus()
    end)

    modalFrame.hint = modalFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    modalFrame.hint:SetPoint("BOTTOMLEFT", modalFrame, "BOTTOMLEFT", 12, 42)
    modalFrame.hint:SetPoint("BOTTOMRIGHT", modalFrame, "BOTTOMRIGHT", -12, 42)
    modalFrame.hint:SetJustifyH("LEFT")
    modalFrame.hint:SetTextColor(0.55, 0.58, 0.64)

    modalFrame.replaceBtn = ns.CreateCleanButton(modalFrame, ns.L.MODAL_REPLACE, 90, 24, function() return ns.L.MODAL_REPLACE_TIP end, function()
        local count = ns.ImportTasks(eb:GetText(), false)
        if count > 0 then
            modalFrame:Hide()
        end
    end)
    modalFrame.replaceBtn:SetPoint("BOTTOMLEFT", modalFrame, "BOTTOMLEFT", 12, 10)

    modalFrame.appendBtn = ns.CreateCleanButton(modalFrame, ns.L.MODAL_APPEND, 90, 24, function() return ns.L.MODAL_APPEND_TIP end, function()
        local count = ns.ImportTasks(eb:GetText(), true)
        if count > 0 then
            modalFrame:Hide()
        end
    end)
    modalFrame.appendBtn:SetPoint("LEFT", modalFrame.replaceBtn, "RIGHT", 8, 0)

    modalFrame.cancelBtn = ns.CreateCleanButton(modalFrame, ns.L.MODAL_CLOSE, 90, 24, nil, function()
        modalFrame:Hide()
    end)
    modalFrame.cancelBtn:SetPoint("BOTTOMRIGHT", modalFrame, "BOTTOMRIGHT", -12, 10)

    return modalFrame
end

function ns.ShowModal(mode)
    local modal = CreateModal()
    modal.replaceBtn.label:SetText(ns.L.MODAL_REPLACE)
    modal.appendBtn.label:SetText(ns.L.MODAL_APPEND)
    modal.cancelBtn.label:SetText(ns.L.MODAL_CLOSE)
    if mode == "EXPORT" then
        modal.title:SetText(ns.L.MODAL_EXPORT_TITLE)
        modal.hint:SetText(ns.L.MODAL_EXPORT_HINT)
        modal.replaceBtn:Hide()
        modal.appendBtn:Hide()
        modal.editBox:SetText(ns.ExportTasks())
        modal:Show()
        modal.editBox:SetFocus()
        modal.editBox:HighlightText()
    else
        modal.title:SetText(ns.L.MODAL_IMPORT_TITLE)
        modal.hint:SetText(ns.L.MODAL_IMPORT_HINT)
        modal.replaceBtn:Show()
        modal.appendBtn:Show()
        modal.editBox:SetText("")
        modal:Show()
        modal.editBox:SetFocus()
    end
end
