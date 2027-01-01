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
        TYPE_REP = "Reputation",
        TYPE_MANUAL = "Manual",

        TAB_RUN = "Run",
        TAB_DAILY = "Daily",
        TAB_WEEKLY = "Weekly",

        REP_LABEL = "Standing:",
        REP_ROW_PROGRESS = "%s (%s · %d left)",
        REP_ROW_EXALTED = "%s (%s)",
        REP_TIP_PROGRESS = "%s (%d/%d) - %d to %s",
        REP_STANDINGS = {
            [1] = "Hated",
            [2] = "Hostile",
            [3] = "Unfriendly",
            [4] = "Neutral",
            [5] = "Friendly",
            [6] = "Honored",
            [7] = "Revered",
            [8] = "Exalted",
        },

        STATUS_LABEL = "Status:",
        TYPE_LABEL = "Type:",
        STATUS_OPEN = "|cfff87171Open|r",
        STATUS_DONE_AUTO = "|cff4ade80Completed (Auto)|r",
        STATUS_DONE_MANUAL = "|cff4ade80Completed (Manual)|r",
        TOOLTIP_CONTROLS = "Left-click: Toggle  |  Shift+Right-click: Remove",
        TOOLTIP_CONTROLS_WP = "Left-click: Waypoint  |  Shift-click: Toggle  |  Shift+Right-click: Remove",
        TOOLTIP_WP_LABEL = "Waypoint:",
        TOOLTIP_WP_VALUE = "Map %d (%.1f, %.1f)",
        TARGET_BTN_TIP = "Target & Mark: %s",
        TARGET_BTN_SUBTIP = "Star (Friendly) / Cross (Hostile)",

        BTN_NAV = "Nav",
        BTN_NAV_TIP = "Set waypoint to next open task",
        BTN_AUTONAV = "Auto",
        BTN_AUTONAV_TIP = "Auto-Nav: automatically set waypoint on quest accept & completion",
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
        MODAL_IMPORT_HINT = "Format: [Q:ID], [A:ID], [M:ID], [P:ID], [T:ID], [TM:ID], [I:ID], [REP:ID] Title | Note",

        EXPORT_EMPTY = "# No tasks available",
        EXPORT_HEADER = "# AITodo Status (%d/%d completed)",

        MSG_CLEARED = "|cff55ccffAITodo:|r Task list cleared.",
        MSG_LANG_SET = "|cff55ccffAITodo:|r Language set to %s.",
        MSG_LANG_USAGE = "|cff55ccffAITodo:|r Usage: /todo lang auto|de|en",
        MSG_WP_TOMTOM = "|cff55ccffAITodo:|r TomTom waypoint set -> %s",
        MSG_WP_PIN = "|cff55ccffAITodo:|r Map pin set -> %s",
        MSG_WP_QUEST = "|cff55ccffAITodo:|r Quest tracked -> %s",
        MSG_WP_NONE = "|cff55ccffAITodo:|r No waypoint/coordinates for this task.",
        MSG_WP_NO_NEXT = "|cff55ccffAITodo:|r No open task with waypoint found.",
        MSG_RUN_INCLUDED = "|cff55ccffAITodo:|r %s is now included in the Run.",
        MSG_RUN_EXCLUDED = "|cff55ccffAITodo:|r %s is excluded from the Run.",
        MSG_RUN_LIST_HEADER = "|cff55ccffAITodo:|r Tracked characters:",
        ZONE_DROPS_HEADER = "Zone Drops (%s)",
        ZONE_DROPS_TIP = "Click: Expand/Collapse  |  Shift-click: Open ATT Mini-List",
        ZONE_DROPS_EXPORT = "# ATT Zone Drops (%s: %d/%d collected)",
        ZONE_VENDORS_HEADER = "Vendors (%s)",
        ZONE_VENDORS_EXPORT = "# ATT Vendors (%s: %d/%d collected)",
        MSG_ATT_VERSION_WARN = "|cfffacc15AITodo:|r AllTheThings updated (v%s, tested with v%s). Please verify ATT integration.",
        MSG_DAILY_RESET = "|cff55ccffAITodo:|r Daily checklist reset for %s.",
        MSG_WEEKLY_RESET = "|cff55ccffAITodo:|r Weekly checklist reset for %s.",
        RESET_DAILY_IN = "Daily reset in: %s",
        RESET_WEEKLY_IN = "Weekly reset in: %s",
        TIME_DAY_HOUR = "%dd %dh",
        TIME_HOUR_MIN = "%dh %dm",
        TIME_MIN = "%dm",
        TIME_LESS_MIN = "< 1m",
        HELP_HEADER = "|cff55ccffAITodo Commands:|r",
        HELP_LINES = {
            "  |cff38bdf8/todo|r - Show / hide tracker window",
            "  |cff38bdf8/todo import|r - Open import modal",
            "  |cff38bdf8/todo export|r - Open export modal",
            "  |cff38bdf8/todo nav|r - Set TomTom / pin waypoint to next open task",
            "  |cff38bdf8/todo run|r - Include / exclude current character in Run",
            "  |cff38bdf8/todo run list|r - List all tracked characters",
            "  |cff38bdf8/todo lang auto|de|en|r - Switch addon language",
            "  |cff38bdf8/todo clear|r - Clear current task list",
            "  |cff38bdf8/todo reset|r - Reset window position",
            "  |cff9ca3afMouse:|r Left-click: Waypoint | Shift-click: Toggle | Shift+Right-click: Remove",
        },
    },

    deDE = {
        TYPE_Q = "Quest",
        TYPE_A = "Erfolg",
        TYPE_M = "Mount",
        TYPE_P = "Pet",
        TYPE_T = "Toy",
        TYPE_TM = "Transmog",
        TYPE_I = "Item",
        TYPE_REP = "Ruf",
        TYPE_MANUAL = "Manuell",

        TAB_RUN = "Run",
        TAB_DAILY = "Daily",
        TAB_WEEKLY = "Weekly",

        REP_LABEL = "Ruf:",
        REP_ROW_PROGRESS = "%s (%s · noch %d)",
        REP_ROW_EXALTED = "%s (%s)",
        REP_TIP_PROGRESS = "%s (%d/%d) - noch %d bis %s",
        REP_STANDINGS = {
            [1] = "Hasserfüllt",
            [2] = "Feindselig",
            [3] = "Unfreundlich",
            [4] = "Neutral",
            [5] = "Freundlich",
            [6] = "Wohlwollend",
            [7] = "Respektvoll",
            [8] = "Ehrfürchtig",
        },

        STATUS_LABEL = "Status:",
        TYPE_LABEL = "Typ:",
        STATUS_OPEN = "|cfff87171Offen|r",
        STATUS_DONE_AUTO = "|cff4ade80Erledigt (Auto)|r",
        STATUS_DONE_MANUAL = "|cff4ade80Erledigt (Manuell)|r",
        TOOLTIP_CONTROLS = "Linksklick: Abhaken  |  Shift+Rechtsklick: Entfernen",
        TOOLTIP_CONTROLS_WP = "Linksklick: Wegpunkt  |  Shift-Klick: Abhaken  |  Shift+Rechtsklick: Entfernen",
        TOOLTIP_WP_LABEL = "Wegpunkt:",
        TOOLTIP_WP_VALUE = "Karte %d (%.1f, %.1f)",
        TARGET_BTN_TIP = "Anvisieren & Markieren: %s",
        TARGET_BTN_SUBTIP = "Stern (Freundlich) / Kreuz (Feindlich)",

        BTN_NAV = "Nav",
        BTN_NAV_TIP = "Wegpunkt zur nächsten offenen Aufgabe setzen",
        BTN_AUTONAV = "Auto",
        BTN_AUTONAV_TIP = "Auto-Nav: Wegpunkt bei Quest-Annahme & Erledigung automatisch setzen",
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
        MODAL_IMPORT_HINT = "Format: [Q:ID], [A:ID], [M:ID], [P:ID], [T:ID], [TM:ID], [I:ID], [REP:ID] Titel | Notiz",

        EXPORT_EMPTY = "# Keine Aufgaben vorhanden",
        EXPORT_HEADER = "# AITodo Status (%d/%d erledigt)",

        MSG_CLEARED = "|cff55ccffAITodo:|r Aufgabenliste geleert.",
        MSG_LANG_SET = "|cff55ccffAITodo:|r Sprache auf %s gestellt.",
        MSG_LANG_USAGE = "|cff55ccffAITodo:|r Nutzung: /todo lang auto|de|en",
        MSG_WP_TOMTOM = "|cff55ccffAITodo:|r TomTom-Wegpunkt gesetzt -> %s",
        MSG_WP_PIN = "|cff55ccffAITodo:|r Karten-Pin gesetzt -> %s",
        MSG_WP_QUEST = "|cff55ccffAITodo:|r Quest verfolgt -> %s",
        MSG_WP_NONE = "|cff55ccffAITodo:|r Keine Koordinaten für diese Aufgabe vorhanden.",
        MSG_WP_NO_NEXT = "|cff55ccffAITodo:|r Keine offene Aufgabe mit Wegpunkt gefunden.",
        MSG_RUN_INCLUDED = "|cff55ccffAITodo:|r %s gehört jetzt zum Run.",
        MSG_RUN_EXCLUDED = "|cff55ccffAITodo:|r %s wurde aus dem Run ausgeschlossen.",
        MSG_RUN_LIST_HEADER = "|cff55ccffAITodo:|r Erfasste Charaktere:",
        ZONE_DROPS_HEADER = "Zonen-Drops (%s)",
        ZONE_DROPS_TIP = "Klick: Auf-/Zuklappen  |  Shift-Klick: ATT Mini-List öffnen",
        ZONE_DROPS_EXPORT = "# ATT Zonen-Drops (%s: %d/%d gesammelt)",
        ZONE_VENDORS_HEADER = "Händler (%s)",
        ZONE_VENDORS_EXPORT = "# ATT Händler (%s: %d/%d gesammelt)",
        MSG_ATT_VERSION_WARN = "|cfffacc15AITodo:|r AllTheThings wurde aktualisiert (v%s, getestet mit v%s). Bitte Integration prüfen.",
        MSG_DAILY_RESET = "|cff55ccffAITodo:|r Daily-Liste für %s zurückgesetzt.",
        MSG_WEEKLY_RESET = "|cff55ccffAITodo:|r Weekly-Liste für %s zurückgesetzt.",
        RESET_DAILY_IN = "Täglicher Reset in: %s",
        RESET_WEEKLY_IN = "Wöchentlicher Reset in: %s",
        TIME_DAY_HOUR = "%dT %dh",
        TIME_HOUR_MIN = "%dh %dm",
        TIME_MIN = "%dm",
        TIME_LESS_MIN = "< 1m",
        HELP_HEADER = "|cff55ccffAITodo Befehle:|r",
        HELP_LINES = {
            "  |cff38bdf8/todo|r - Tracker-Fenster ein-/ausblenden",
            "  |cff38bdf8/todo import|r - Import-Fenster öffnen",
            "  |cff38bdf8/todo export|r - Export-Fenster öffnen",
            "  |cff38bdf8/todo nav|r - TomTom-/Karten-Wegpunkt zum nächsten Ziel",
            "  |cff38bdf8/todo run|r - Aktuellen Charakter im Run ein-/ausschließen",
            "  |cff38bdf8/todo run list|r - Alle erfassten Charaktere anzeigen",
            "  |cff38bdf8/todo lang auto|de|en|r - Sprache umschalten",
            "  |cff38bdf8/todo clear|r - Aktuelle Aufgabenliste leeren",
            "  |cff38bdf8/todo reset|r - Fensterposition zurücksetzen",
            "  |cff9ca3afMaus:|r Linksklick: Wegpunkt | Shift-Klick: Abhaken | Shift+Rechtsklick: Entfernen",
        },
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
        REP = ns.L.TYPE_REP,
        MANUAL = ns.L.TYPE_MANUAL,
    }
end

-- Initialize immediately at load time with client locale
ns.ApplyLocale("auto")
