"""Builds structured AITodo prompts from parsed SavedVariables and UI options."""
from __future__ import annotations

from typing import Any


def build_full_prompt(
    parsed_data: dict[str, Any],
    selected_chars: list[dict[str, Any]],
    user_request: str,
    target_tab: str = "RUN",
    faction_focus: str = "",
    rep_standing: str = "",
    prompt_lang: str = "deDE",
) -> str:
    if prompt_lang == "enUS":
        lang_rule = "Use the official English WoW names (enUS) for all quests, NPCs, zones, factions, professions, and items, and write all notes in English."
    else:
        lang_rule = "Verwende durchgehend die offiziellen deutschen WoW-Namen (deDE) für alle Quests, NPCs, Zonen, Fraktionen, Berufe und Items sowie deutsche Hinweise."

    lines: list[str] = [
        "Du bist ein WoW Retail AllTheThings (ATT) Fresh-Account Completionist Coach.",
        "Antworte AUSSCHLIESSLICH mit der Aufgabenliste in einem ```text Codeblock im exakten AITodo-Format (keine Einleitung, keine Erklärungen außerhalb des Codeblocks).",
        lang_rule,
        "",
        "Erlaubtes Format pro Zeile:",
        "- [Q:QuestID] [WP:MapID:X:Y] Kurzer Titel | Schritt-für-Schritt Hinweis (Annahme -> Erfüllung -> Abgabe)",
        "- [A:AchievementID] Kurzer Titel | Hinweis",
        "- [M:MountID] Mount-Name | Quelle",
        "- [P:SpeciesID] Pet-Name | Quelle",
        "- [T:ItemID] Toy-Name | Quelle",
        "- [TM:ItemID] Transmog-Name | Quelle",
        "- [I:ItemID] Item-Name | Quelle",
        "- [REP:FactionID] Fraktion / Ruf-Ziel | Hinweis",
        "- Manuelle Aufgabe | Hinweis",
        "Strukturiere die Liste mit '# Hauptgruppe / Fraktionsname' als Obermenü und '## Untergruppe' (z. B. '## Vorquests', '## Dailies: ...') darunter. Gib bei Quests möglichst IMMER [WP:MapID:X:Y] für den Questgeber (Questannahme) an – Ziel und Abgabe übernimmt WoW nach der Annahme automatisch.",
        "Falls ein bestimmter, namentlich bekannter NPC (Questgeber, Händler, Rare) gesucht werden muss, füge optional [NPC:Exakter Name] vor dem Titel ein. Bei benannten Quest-Bossen oder speziellen Ziel-NPCs füge optional [NPCO:Boss/NPC-Name] (NICHT für generische Trash-/Kill-Mobs raten!) und bei abweichendem Abgabe-NPC optional [NPCT:Abgabe-NPC] ein. WICHTIG: Nutze nur exakte In-Game-Eigennamen (keine wörtlichen Übersetzungen).",
        "Falls eine Quest/Daily erst ab einer bestimmten Rufstufe verfügbar ist, füge [REQREP:FactionID:Stufe] vor dem Titel ein (1=Hasserfüllt, 2=Feindselig, 3=Unfreundlich, 4=Neutral, 5=Freundlich, 6=Wohlwollend, 7=Respektvoll, 8=Ehrfürchtig) - das Addon blendet sie automatisch aus, bis der Ruf erreicht ist.",
        "Falls eine Fraktion oder Daily eine einmalige Vorquest-Reihe benötigt: füge zuerst eine Untergruppe '## Vorquests (einmalig)' mit allen nötigen [Q:QuestID] Schritten ein und tagge abhängige Dailies mit [PREQ:LetzteVorquestID] (das Addon blendet die Dailies aus, bis die Vorquest erledigt ist).",
        "WICHTIG: Nimm KEINE normalen Zonen-Drops, Händler-Items oder Rare-Drops als eigene Aufgabenzeilen auf (diese zeigt AITodo unten bereits automatisch live aus AllTheThings an). Nutze alle Aufgaben-Slots für Quests, Questreihen, Erfolge und Berufe.",
        f"Ziel-Tab in AITodo: {target_tab}",
    ]

    if faction_focus and faction_focus != "Frei / Keine":
        standing_note = (
            f" (Aktuelle Rufstufe: {rep_standing})"
            if rep_standing and rep_standing != "Auto (aus WoW)"
            else ""
        )
        lines.append(f"Fraktions-Fokus für Dailies/Ruf: {faction_focus}{standing_note}")

    lines.extend(["", "=== AKTIVE RUN-CHARAKTERE ==="])
    if not selected_chars:
        lines.append("(Noch keine Run-Charaktere ausgewählt)")
    else:
        for c in selected_chars:
            prof_str = f" | Berufe: {c['professions']}" if c.get("professions") else ""
            rep_str = f" | Ruf: {c['reps']}" if c.get("reps") else ""
            lines.append(
                f"- {c['key']}: Level {c['level']} {c['race']} {c['class']} in {c['zone']} (MapID: {c['mapID']}){prof_str}{rep_str}"
            )

    if target_tab in ("DAILY", "WEEKLY") and selected_chars:
        bucket_key = "dailyByChar" if target_tab == "DAILY" else "weeklyByChar"
        buckets = parsed_data.get(bucket_key, {})
        lines.extend(["", f"=== AKTUELLER TODO-STATUS ({target_tab}) ==="])
        any_tasks = False
        for c in selected_chars:
            c_tasks = buckets.get(c["key"], [])
            if c_tasks:
                any_tasks = True
                lines.append(f"[{c['key']}]")
                for t in c_tasks:
                    if t["type"] == "HEADER":
                        lines.append(f"# {t['title']}")
                    else:
                        mark = "[x]" if t.get("done") else "[ ]"
                        tag = f"[{t['type']}:{t['refId']}] " if t["type"] != "MANUAL" and t.get("refId") else ""
                        note = f" | {t['note']}" if t.get("note") else ""
                        lines.append(f"- {mark} {tag}{t['title']}{note}")
        if not any_tasks:
            lines.append(f"(Noch keine {target_tab}-Aufgaben für die ausgewählten Charaktere vorhanden)")
    else:
        lines.extend(["", "=== AKTUELLER TODO-STATUS ==="])
        tasks = parsed_data.get("tasks", [])
        if not tasks:
            lines.append("(Noch keine Aufgaben vorhanden)")
        else:
            for t in tasks:
                if t["type"] == "HEADER":
                    lines.append(f"# {t['title']}")
                else:
                    mark = "[x]" if t.get("done") else "[ ]"
                    tag = f"[{t['type']}:{t['refId']}] " if t["type"] != "MANUAL" and t.get("refId") else ""
                    note = f" | {t['note']}" if t.get("note") else ""
                    lines.append(f"- {mark} {tag}{t['title']}{note}")

    lines.append("")
    zd = parsed_data.get("zoneDrops")
    if zd and zd.get("total", 0) > 0:
        lines.append(f"=== ATT KONTEXT (bereits live im Addon sichtbar, NICHT als Aufgaben ausgeben) ===")
        lines.append(f"- Zonen-Drops ({zd['zone']}): {zd['collected']}/{zd['total']} gesammelt")
    zv = parsed_data.get("zoneVendors")
    if zv and zv.get("total", 0) > 0:
        if not (zd and zd.get("total", 0) > 0):
            lines.append("=== ATT KONTEXT (bereits live im Addon sichtbar, NICHT als Aufgaben ausgeben) ===")
        lines.append(f"- Händler ({zv['zone']}): {zv['collected']}/{zv['total']} gesammelt")
    lines.append("")

    lines.extend(["=== ANFRAGE ===", user_request])
    return "\n".join(lines)
