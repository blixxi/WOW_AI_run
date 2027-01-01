"""Builds compact or full AITodo prompts from parsed SavedVariables and AITODO_RULES.md."""
from __future__ import annotations

from pathlib import Path
from typing import Any

DEFAULT_RULES_PATH = Path(__file__).resolve().parent / "AITODO_RULES.md"


def load_rules_text(rules_path: Path | None = None, prompt_lang: str = "deDE") -> str:
    path = rules_path if (rules_path and rules_path.exists()) else DEFAULT_RULES_PATH
    base_rules = path.read_text(encoding="utf-8").strip() if path.exists() else ""
    if prompt_lang == "enUS":
        lang_rule = "Sprache / Language: Use the official English WoW names (enUS) for all quests, NPCs, zones, factions, professions, and items, and write all notes in English."
    else:
        lang_rule = "Sprache / Language: Verwende durchgehend die offiziellen deutschen WoW-Namen (deDE) für alle Quests, NPCs, Zonen, Fraktionen, Berufe und Items sowie deutsche Hinweise."
    return f"{base_rules}\n- {lang_rule}".strip()


def build_full_prompt(
    parsed_data: dict[str, Any],
    selected_chars: list[dict[str, Any]],
    user_request: str,
    target_tab: str = "RUN",
    faction_focus: str = "",
    rep_standing: str = "",
    prompt_lang: str = "deDE",
    include_rules: bool = True,
    rules_path: Path | None = None,
) -> str:
    lines: list[str] = []

    if include_rules:
        lines.append(load_rules_text(rules_path, prompt_lang))
        lines.append("")
    else:
        lang_hint = "enUS (English WoW names)" if prompt_lang == "enUS" else "deDE (deutsche WoW-Namen)"
        lines.append(f"Antworte im AITodo ```text Codeblock ({lang_hint}).")

    lines.append(f"Ziel-Tab in AITodo: {target_tab}")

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
        lines.append("=== ATT KONTEXT (bereits live im Addon sichtbar, NICHT als Aufgaben ausgeben) ===")
        lines.append(f"- Zonen-Drops ({zd['zone']}): {zd['collected']}/{zd['total']} gesammelt")
    zv = parsed_data.get("zoneVendors")
    if zv and zv.get("total", 0) > 0:
        if not (zd and zd.get("total", 0) > 0):
            lines.append("=== ATT KONTEXT (bereits live im Addon sichtbar, NICHT als Aufgaben ausgeben) ===")
        lines.append(f"- Händler ({zv['zone']}): {zv['collected']}/{zv['total']} gesammelt")
    lines.append("")

    lines.extend(["=== ANFRAGE ===", user_request])
    return "\n".join(lines)
