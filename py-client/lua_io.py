"""Lua SavedVariables parser/writer, ATT version check, and addon sync."""
from __future__ import annotations

import re
import shutil
from pathlib import Path
from typing import Any


def get_lua_braced_block(text: str, open_brace_idx: int) -> tuple[str, int]:
    depth = 0
    in_string = False
    escape = False
    for i in range(open_brace_idx, len(text)):
        ch = text[i]
        if in_string:
            if escape:
                escape = False
            elif ch == "\\":
                escape = True
            elif ch == '"':
                in_string = False
            continue
        if ch == '"':
            in_string = True
        elif ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                return text[open_brace_idx + 1 : i], i
    return "", open_brace_idx


def get_lua_key_table_body(text: str, key_name: str) -> str:
    pattern = r'\["' + re.escape(key_name) + r'"\]\s*=\s*\{'
    m = re.search(pattern, text)
    if not m:
        return ""
    body, _ = get_lua_braced_block(text, m.end() - 1)
    return body


def _match_str(body: str, key: str, default: str = "") -> str:
    m = re.search(r'\["' + re.escape(key) + r'"\]\s*=\s*"([^"]*)"', body)
    return m.group(1) if m else default


def _match_int(body: str, key: str, default: int = 0) -> int:
    m = re.search(r'\["' + re.escape(key) + r'"\]\s*=\s*(\d+)', body)
    return int(m.group(1)) if m else default


def _match_bool(body: str, key: str) -> bool:
    return bool(re.search(r'\["' + re.escape(key) + r'"\]\s*=\s*true', body))


def parse_att_zone_category(raw: str, key_name: str) -> dict[str, Any] | None:
    block = get_lua_key_table_body(raw, key_name)
    if not block:
        return None
    zone = _match_str(block, "zone")
    map_id = _match_int(block, "mapID")
    total = _match_int(block, "total")
    collected = _match_int(block, "collected")
    missing: list[dict[str, Any]] = []
    missing_body = get_lua_key_table_body(block, "missing")
    if missing_body:
        pos = 0
        while pos < len(missing_body):
            m = re.search(r"\{", missing_body[pos:])
            if not m:
                break
            open_idx = pos + m.start()
            m_body, end_idx = get_lua_braced_block(missing_body, open_idx)
            pos = end_idx + 1
            item_id = _match_int(m_body, "itemID")
            item_name = _match_str(m_body, "name")
            if item_id and item_name:
                missing.append({"itemID": item_id, "name": item_name})
    if total > 0:
        return {
            "zone": zone,
            "mapID": map_id,
            "total": total,
            "collected": collected,
            "missing": missing,
        }
    return None


def parse_aitodo_lua(file_path: str | Path, region_filter: str = "Alle") -> dict[str, Any]:
    path = Path(file_path)
    result: dict[str, Any] = {
        "chars": [],
        "tasks": [],
        "zoneDrops": None,
        "zoneVendors": None,
    }
    if not path.exists():
        return result

    raw = path.read_text(encoding="utf-8", errors="replace")

    chars_block = get_lua_key_table_body(raw, "chars")
    if chars_block:
        pos = 0
        while pos < len(chars_block):
            m = re.search(r'\["([^"]+)"\]\s*=\s*\{', chars_block[pos:])
            if not m:
                break
            key = m.group(1)
            open_idx = pos + m.end() - 1
            body, end_idx = get_lua_braced_block(chars_block, open_idx)
            pos = end_idx + 1

            region = _match_str(body, "region")
            if not region:
                rm = re.match(r"^([A-Z]{2}):", key)
                region = rm.group(1) if rm else ""

            profs_body = get_lua_key_table_body(body, "professions")
            profs = re.findall(r'"([^"]+)"', profs_body) if profs_body else []
            reps_body = get_lua_key_table_body(body, "reps")
            reps = re.findall(r'"([^"]+)"', reps_body) if reps_body else []

            result["chars"].append(
                {
                    "key": key,
                    "region": region,
                    "name": _match_str(body, "name", key),
                    "realm": _match_str(body, "realm"),
                    "class": _match_str(body, "class"),
                    "race": _match_str(body, "race"),
                    "level": _match_int(body, "level", 1),
                    "zone": _match_str(body, "zone"),
                    "mapID": _match_int(body, "mapID"),
                    "professions": ", ".join(profs),
                    "reps": "; ".join(reps),
                    "inRun": _match_bool(body, "inRun"),
                }
            )

    tasks_block = ""
    if region_filter and region_filter != "Alle":
        by_reg = get_lua_key_table_body(raw, "tasksByRegion")
        if by_reg:
            tasks_block = get_lua_key_table_body(by_reg, region_filter)
    if not tasks_block:
        tasks_block = get_lua_key_table_body(raw, "tasks")

    if tasks_block:
        pos = 0
        while pos < len(tasks_block):
            m = re.search(r"\{", tasks_block[pos:])
            if not m:
                break
            open_idx = pos + m.start()
            body, end_idx = get_lua_braced_block(tasks_block, open_idx)
            pos = end_idx + 1
            title = _match_str(body, "title")
            if title:
                ref_id = _match_int(body, "refId")
                result["tasks"].append(
                    {
                        "type": _match_str(body, "type", "MANUAL"),
                        "refId": str(ref_id) if ref_id else "",
                        "title": title,
                        "note": _match_str(body, "note"),
                        "done": _match_bool(body, "autoDone") or _match_bool(body, "manualDone"),
                    }
                )

    if region_filter and region_filter != "Alle":
        zd_reg = get_lua_key_table_body(raw, "zoneDropsByRegion")
        if zd_reg:
            result["zoneDrops"] = parse_att_zone_category(zd_reg, region_filter)
        zv_reg = get_lua_key_table_body(raw, "zoneVendorsByRegion")
        if zv_reg:
            result["zoneVendors"] = parse_att_zone_category(zv_reg, region_filter)

    if not result["zoneDrops"]:
        result["zoneDrops"] = parse_att_zone_category(raw, "zoneDrops")
    if not result["zoneVendors"]:
        result["zoneVendors"] = parse_att_zone_category(raw, "zoneVendors")

    return result


def write_pending_import_to_lua(
    file_path: str | Path,
    todo_text: str,
    chars_state: list[dict[str, Any]],
    region_filter: str = "Alle",
    target_tab: str = "RUN",
) -> None:
    path = Path(file_path)
    if not path.exists():
        raise FileNotFoundError(f"AITodo.lua nicht gefunden: {path}")

    raw = path.read_text(encoding="utf-8", errors="replace")

    for c in chars_state:
        esc_key = re.escape(c["key"])
        val = "true" if c.get("inRun") else "false"
        pat = r'(\["' + esc_key + r'"\]\s*=\s*\{(?s:.*?)\["inRun"\]\s*=\s*)(true|false)'
        if re.search(pat, raw):
            raw = re.sub(pat, r"\g<1>" + val, raw, count=1)

    if todo_text and todo_text.strip():
        safe_text = todo_text.replace("]=]", "] =]")
        if target_tab in ("DAILY", "WEEKLY"):
            selected = [c for c in chars_state if c.get("inRun")]
            if not selected:
                raise ValueError(f"Bitte mindestens einen Run-Charakter für {target_tab} anhaken.")
            for sc in selected:
                ck = sc["key"]
                esc_ck = re.escape(ck)
                tab_entry = f'\t\t\t["{target_tab}"] = [=[\n{safe_text}\n]=],'
                if re.search(r'\["pendingImportByChar"\]\s*=\s*\{', raw):
                    if re.search(r'\["pendingImportByChar"\]\s*=\s*\{(?s:.*?)\["' + esc_ck + r'"\]\s*=\s*\{', raw):
                        pat_tab = (
                            r'(\["pendingImportByChar"\]\s*=\s*\{(?s:.*?)\["'
                            + esc_ck
                            + r'"\]\s*=\s*\{(?s:.*?))\["'
                            + target_tab
                            + r'"\]\s*=\s*(\[=\[(?s:.*?)\]=\]|"[^"]*"),?'
                        )
                        if re.search(pat_tab, raw):
                            raw = re.sub(pat_tab, lambda m: m.group(1) + tab_entry.lstrip("\t"), raw, count=1)
                        else:
                            raw = re.sub(
                                r'(\["pendingImportByChar"\]\s*=\s*\{(?s:.*?)\["' + esc_ck + r'"\]\s*=\s*\{)',
                                lambda m: m.group(1) + "\n" + tab_entry,
                                raw,
                                count=1,
                            )
                    else:
                        char_block = f'\t\t["{ck}"] = {{\n{tab_entry}\n\t\t}},'
                        raw = re.sub(r'(\["pendingImportByChar"\]\s*=\s*\{)', lambda m: m.group(1) + "\n" + char_block, raw, count=1)
                else:
                    full_block = f'\t["pendingImportByChar"] = {{\n\t\t["{ck}"] = {{\n{tab_entry}\n\t\t}},\n\t}},'
                    raw = re.sub(r"(AITodoDB\s*=\s*\{)", lambda m: m.group(1) + "\n" + full_block, raw, count=1)
        elif region_filter and region_filter != "Alle":
            pending_entry = f'\t\t["{region_filter}"] = [=[\n{safe_text}\n]=],'
            if re.search(r'\["pendingImportByRegion"\]\s*=\s*\{', raw):
                pat_reg = (
                    r'(\["pendingImportByRegion"\]\s*=\s*\{(?s:.*?))\["'
                    + re.escape(region_filter)
                    + r'"\]\s*=\s*(\[=\[(?s:.*?)\]=\]|"[^"]*"),?'
                )
                if re.search(pat_reg, raw):
                    raw = re.sub(pat_reg, lambda m: m.group(1) + pending_entry.lstrip("\t"), raw, count=1)
                else:
                    raw = re.sub(r'(\["pendingImportByRegion"\]\s*=\s*\{)', lambda m: m.group(1) + "\n" + pending_entry, raw, count=1)
            else:
                block = f'\t["pendingImportByRegion"] = {{\n{pending_entry}\n\t}},'
                raw = re.sub(r"(AITodoDB\s*=\s*\{)", lambda m: m.group(1) + "\n" + block, raw, count=1)
        else:
            pending_entry = f'\t["pendingImport"] = [=[\n{safe_text}\n]=],'
            pat_legacy = r'\t?\["pendingImport"\]\s*=\s*(\[=\[(?s:.*?)\]=\]|"[^"]*"),?'
            if re.search(pat_legacy, raw):
                raw = re.sub(pat_legacy, lambda _: pending_entry, raw, count=1)
            else:
                raw = re.sub(r"(AITodoDB\s*=\s*\{)", lambda m: m.group(1) + "\n" + pending_entry, raw, count=1)

    path.write_text(raw, encoding="utf-8")


def check_att_version(repo_root: Path, wow_retail_path: str) -> dict[str, str]:
    tested_toc = repo_root / "AITodo" / "AITodo.toc"
    tested_ver = ""
    if tested_toc.exists():
        m = re.search(r"##\s*X-Tested-ATT-Version:\s*([^\r\n]+)", tested_toc.read_text(encoding="utf-8", errors="replace"))
        if m:
            tested_ver = m.group(1).strip()

    if not wow_retail_path.strip():
        return {"text": "", "status": "muted"}

    att_toc = Path(wow_retail_path) / "Interface" / "AddOns" / "AllTheThings" / "AllTheThings.toc"
    if not att_toc.exists():
        return {"text": "ATT nicht gefunden", "status": "muted"}

    m_att = re.search(r"##\s*Version:\s*([^\r\n]+)", att_toc.read_text(encoding="utf-8", errors="replace"))
    att_ver = m_att.group(1).strip() if m_att else ""

    if tested_ver and att_ver:
        if att_ver == tested_ver:
            return {"text": f"ATT v{att_ver} (kompatibel)", "status": "ok"}
        return {"text": f"ATT v{att_ver} (getestet: v{tested_ver}!)", "status": "warn", "attVer": att_ver, "testedVer": tested_ver}
    return {"text": "", "status": "muted"}


def sync_addon(repo_root: Path, wow_retail_path: str) -> Path:
    if not wow_retail_path.strip():
        raise ValueError("Bitte zuerst oben den WoW _retail_-Ordner wählen.")
    src_dir = repo_root / "AITodo"
    if not src_dir.exists():
        raise FileNotFoundError(f"Quellordner nicht gefunden: {src_dir}")
    dest_dir = Path(wow_retail_path) / "Interface" / "AddOns" / "AITodo"
    dest_dir.mkdir(parents=True, exist_ok=True)
    shutil.copytree(src_dir, dest_dir, dirs_exist_ok=True)
    return dest_dir
