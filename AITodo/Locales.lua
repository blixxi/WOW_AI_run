local _, ns = ...

local LOCALES = {
    enUS = {
        TYPE_Q = "Quest",
        TYPE_A = "Achievement",
        TYPE_M = "Mount",
        TYPE_P = "Pet",
        TYPE_T = "Toy",
        TYPE_TM = "Transmog",
        TYPE_I = "Item",
        TYPE_MANUAL = "Manual",

        STATUS_LABEL = "Status:",
        TYPE_LABEL = "Type:",
        STATUS_OPEN = "|cfff87171Open|r",
        STATUS_DONE_AUTO = "|cff4ade80Completed (Auto)|r",
        STATUS_DONE_MANUAL = "|cff4ade80Completed (Manual)|r",
        TOOLTIP_CONTROLS = "Left-click: Toggle  |  Right-click: Remove",

        BTN_HIDE_TIP = "Hide (/todo)",
        BTN_COLLAPSE_TIP = "Collapse / Expand",
        BTN_LOCK_TIP = "Lock / Unlock position",
        BTN_FILTER = "Open",
        BTN_FILTER_TIP = "Hide completed tasks",
        BTN_EXPORT = "Exp",
        BTN_EXPORT_TIP = "Export status for AI",
        BTN_IMPORT_TIP = "Import AI task list",

        EMPTY_NO_TASKS = "No tasks.\nClick [+] to paste an AI list.",
        EMPTY_ALL_DONE = "All tasks completed!",

        MODAL_CLOSE = "Close",
        MODAL_REPLACE = "Replace",
        MODAL_REPLACE_TIP = "Replace current list",
        MODAL_APPEND = "Append",
        MODAL_APPEND_TIP = "Append to current list",
        MODAL_EXPORT_TITLE = "Export status for AI",
        MODAL_EXPORT_HINT = "Press Ctrl+C to copy and paste back into your AI.",
        MODAL_IMPORT_TITLE = "Import AI task list",
        MODAL_IMPORT_HINT = "Format: [Q:ID], [A:ID], [M:ID], [P:ID], [T:ID], [TM:ID], [I:ID] Title | Note",

        EXPORT_EMPTY = "# No tasks available",
        EXPORT_HEADER = "# AITodo Status (%d/%d completed)",

        MSG_CLEARED = "|cff55ccffAITodo:|r Task list cleared.",
        MSG_LANG_SET = "|cff55ccffAITodo:|r Language set to %s.",
        MSG_LANG_USAGE = "|cff55ccffAITodo:|r Usage: /todo lang auto|de|en",
    },

    deDE = {
        TYPE_Q = "Quest",
        TYPE_A = "Erfolg",
        TYPE_M = "Mount",
        TYPE_P = "Pet",
        TYPE_T = "Toy",
        TYPE_TM = "Transmog",
        TYPE_I = "Item",
        TYPE_MANUAL = "Manuell",

        STATUS_LABEL = "Status:",
        TYPE_LABEL = "Typ:",
        STATUS_OPEN = "|cfff87171Offen|r",
        STATUS_DONE_AUTO = "|cff4ade80Erledigt (Auto)|r",
        STATUS_DONE_MANUAL = "|cff4ade80Erledigt (Manuell)|r",
        TOOLTIP_CONTROLS = "Linksklick: Abhaken  |  Rechtsklick: Entfernen",

        BTN_HIDE_TIP = "Ausblenden (/todo)",
        BTN_COLLAPSE_TIP = "Einklappen / Ausklappen",
        BTN_LOCK_TIP = "Position sperren / entsperren",
        BTN_FILTER = "Offen",
        BTN_FILTER_TIP = "Erledigte Aufgaben ausblenden",
        BTN_EXPORT = "Exp",
        BTN_EXPORT_TIP = "Status für AI exportieren",
        BTN_IMPORT_TIP = "AI-Aufgabenliste importieren",

        EMPTY_NO_TASKS = "Keine Aufgaben.\nKlicke auf [+] um eine AI-Liste einzufügen.",
        EMPTY_ALL_DONE = "Alle Aufgaben erledigt!",

        MODAL_CLOSE = "Schließen",
        MODAL_REPLACE = "Ersetzen",
        MODAL_REPLACE_TIP = "Aktuelle Liste ersetzen",
        MODAL_APPEND = "Anhängen",
        MODAL_APPEND_TIP = "An aktuelle Liste anhängen",
        MODAL_EXPORT_TITLE = "Status für AI exportieren",
        MODAL_EXPORT_HINT = "Text mit Strg+C kopieren und zurück in deine AI einfügen.",
        MODAL_IMPORT_TITLE = "AI-Aufgabenliste importieren",
        MODAL_IMPORT_HINT = "Format: [Q:ID], [A:ID], [M:ID], [P:ID], [T:ID], [TM:ID], [I:ID] Titel | Notiz",

        EXPORT_EMPTY = "# Keine Aufgaben vorhanden",
        EXPORT_HEADER = "# AITodo Status (%d/%d erledigt)",

        MSG_CLEARED = "|cff55ccffAITodo:|r Aufgabenliste geleert.",
        MSG_LANG_SET = "|cff55ccffAITodo:|r Sprache auf %s gestellt.",
        MSG_LANG_USAGE = "|cff55ccffAITodo:|r Nutzung: /todo lang auto|de|en",
    },
}

ns.L = {}

function ns.ApplyLocale(preference)
    local resolved = "enUS"
    if preference == "de" then
        resolved = "deDE"
    elseif preference == "en" then
        resolved = "enUS"
    else
        local clientLocale = GetLocale and GetLocale() or "enUS"
        if clientLocale == "deDE" then
            resolved = "deDE"
        end
    end

    local source = LOCALES[resolved] or LOCALES.enUS
    for k, v in pairs(source) do
        ns.L[k] = v
    end

    ns.TYPE_LABELS = {
        Q = ns.L.TYPE_Q,
        A = ns.L.TYPE_A,
        M = ns.L.TYPE_M,
        P = ns.L.TYPE_P,
        T = ns.L.TYPE_T,
        TM = ns.L.TYPE_TM,
        I = ns.L.TYPE_I,
        MANUAL = ns.L.TYPE_MANUAL,
    }
end

-- Initialize immediately at load time with client locale
ns.ApplyLocale("auto")
