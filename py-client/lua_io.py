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


def _find_key_table_span(text: str, key_name: str) -> tuple[int, int, str] | None:
    """Return (open_brace_idx, close_brace_idx, inner_body) for `["key_name"] = { ... }`."""
    pattern = r'\["' + re.escape(key_name) + r'"\]\s*=\s*\{'
    m = re.search(pattern, text)
    if not m:
        return None
    open_idx = m.end() - 1
    body, close_idx = get_lua_braced_block(text, open_idx)
    return open_idx, close_idx, body


def get_lua_key_table_body(text: str, key_name: str) -> str:
    span = _find_key_table_span(text, key_name)
    return span[2] if span else ""


def _unescape_lua_str(val: str) -> str:
    return val.replace('\\"', '"').replace("\\n", "\n").replace("\\\\", "\\")


def _match_str(body: str, key: str, default: str = "") -> str:
    m = re.search(r'\["' + re.escape(key) + r'"\]\s*=\s*"((?:[^"\\]|\\.)*)"', body)
    return _unescape_lua_str(m.group(1)) if m else default


def _match_int(body: str, key: str, default: int = 0) -> int:
    m = re.search(r'\["' + re.escape(key) + r'"\]\s*=\s*(\d+)', body)
    return int(m.group(1)) if m else default


def _match_bool(body: str, key: str) -> bool:
    return bool(re.search(r'\["' + re.escape(key) + r'"\]\s*=\s*true', body))


def _parse_task_list(tasks_block: str) -> list[dict[str, Any]]:
    tasks: list[dict[str, Any]] = []
    if not tasks_block:
        return tasks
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
            tasks.append(
                {
                    "type": _match_str(body, "type", "MANUAL"),
                    "refId": str(ref_id) if ref_id else "",
                    "title": title,
                    "note": _match_str(body, "note"),
                    "done": _match_bool(body, "autoDone") or _match_bool(body, "manualDone"),
                }
            )
    return tasks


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


def _parse_char_buckets(raw: str, bucket_key: str) -> dict[str, list[dict[str, Any]]]:
    buckets: dict[str, list[dict[str, Any]]] = {}
    block = get_lua_key_table_body(raw, bucket_key)
    if not block:
        return buckets
    pos = 0
    while pos < len(block):
        m = re.search(r'\["((?:[^"\\]|\\.)+)"\]\s*=\s*\{', block[pos:])
        if not m:
            break
        ckey = _unescape_lua_str(m.group(1))
        open_idx = pos + m.end() - 1
        cbody, end_idx = get_lua_braced_block(block, open_idx)
        pos = end_idx + 1
        t_body = get_lua_key_table_body(cbody, "tasks")
        buckets[ckey] = _parse_task_list(t_body)
    return buckets


def parse_aitodo_lua(file_path: str | Path, region_filter: str = "Alle") -> dict[str, Any]:
    path = Path(file_path)
    result: dict[str, Any] = {
        "chars": [],
        "tasks": [],
        "dailyByChar": {},
        "weeklyByChar": {},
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
            m = re.search(r'\["((?:[^"\\]|\\.)+)"\]\s*=\s*\{', chars_block[pos:])
            if not m:
                break
            key = _unescape_lua_str(m.group(1))
            open_idx = pos + m.end() - 1
            body, end_idx = get_lua_braced_block(chars_block, open_idx)
            pos = end_idx + 1

            region = _match_str(body, "region")
            if not region:
                rm = re.match(r"^([A-Z]{2}):", key)
                region = rm.group(1) if rm else ""

            profs_body = get_lua_key_table_body(body, "professions")
            profs = [_unescape_lua_str(x) for x in re.findall(r'"((?:[^"\\]|\\.)*)"', profs_body)] if profs_body else []
            reps_body = get_lua_key_table_body(body, "reps")
            reps = [_unescape_lua_str(x) for x in re.findall(r'"((?:[^"\\]|\\.)*)"', reps_body)] if reps_body else []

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

    result["tasks"] = _parse_task_list(tasks_block)
    result["dailyByChar"] = _parse_char_buckets(raw, "dailyByChar")
    result["weeklyByChar"] = _parse_char_buckets(raw, "weeklyByChar")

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


def _upsert_string_value_in_table(table_text: str, key: str, value_expr: str, indent: str) -> str:
    """Insert or replace `["key"] = value_expr,` strictly inside `table_text` (inside `{...}`)."""
    pat = re.compile(
        r'(\["' + re.escape(key) + r'"\]\s*=\s*)(?:\[=\[(?s:.*?)\]=\]|"(?:[^"\\]|\\.)*"|true|false|\d+)(,?)'
    )
    if pat.search(table_text):
        return pat.sub(lambda m: f"{m.group(1)}{value_expr}{m.group(2) or ','}", table_text, count=1)
    entry = f'\n{indent}["{key}"] = {value_expr},'
    return entry + table_text


def _update_subtable_in_raw(raw: str, parent_key: str, updater) -> str:
    """Locate `["parent_key"] = { ... }` safely via brace counting and transform its body."""
    span = _find_key_table_span(raw, parent_key)
    if span:
        open_idx, close_idx, body = span
        new_body = updater(body)
        return raw[: open_idx + 1] + new_body + raw[close_idx:]
    new_body = updater("\n\t")
    block = f'\n\t["{parent_key}"] = {{{new_body}}},'
    return re.sub(r"(AITodoDB\s*=\s*\{)", lambda m: m.group(1) + block, raw, count=1)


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

    # 1. Update inRun flags strictly inside each character's own subtable
    chars_span = _find_key_table_span(raw, "chars")
    if chars_span and chars_state:
        c_open, c_close, c_body = chars_span
        for c in chars_state:
            c_span = _find_key_table_span(c_body, c["key"])
            if c_span:
                sub_o, sub_c, sub_b = c_span
                val = "true" if c.get("inRun") else "false"
                new_sub = _upsert_string_value_in_table(sub_b, "inRun", val, "\t\t\t")
                c_body = c_body[: sub_o + 1] + new_sub + c_body[sub_c:]
        raw = raw[: c_open + 1] + c_body + raw[c_close:]

    # 2. Write pending import cleanly scoped by target_tab / region
    if todo_text and todo_text.strip():
        safe_text = todo_text.replace("]=]", "] =]")
        lua_multiline = f"[=[\n{safe_text}\n]=]"

        if target_tab in ("DAILY", "WEEKLY"):
            selected = [c for c in chars_state if c.get("inRun")]
            if not selected:
                raise ValueError(f"Bitte mindestens einen Run-Charakter für {target_tab} anhaken.")

            def _update_pending_by_char(body: str) -> str:
                for sc in selected:
                    ck = sc["key"]
                    c_span = _find_key_table_span(body, ck)
                    if c_span:
                        so, sc_idx, sb = c_span
                        new_sb = _upsert_string_value_in_table(sb, target_tab, lua_multiline, "\t\t\t")
                        body = body[: so + 1] + new_sb + body[sc_idx:]
                    else:
                        char_block = f'\n\t\t["{ck}"] = {{\n\t\t\t["{target_tab}"] = {lua_multiline},\n\t\t}},'
                        body = char_block + body
                return body

            raw = _update_subtable_in_raw(raw, "pendingImportByChar", _update_pending_by_char)

        elif region_filter and region_filter != "Alle":
            def _update_pending_by_region(body: str) -> str:
                return _upsert_string_value_in_table(body, region_filter, lua_multiline, "\t\t")

            raw = _update_subtable_in_raw(raw, "pendingImportByRegion", _update_pending_by_region)

        else:
            db_span = re.search(r"AITodoDB\s*=\s*\{", raw)
            if db_span:
                open_idx = db_span.end() - 1
                db_body, close_idx = get_lua_braced_block(raw, open_idx)
                new_db_body = _upsert_string_value_in_table(db_body, "pendingImport", lua_multiline, "\t")
                raw = raw[: open_idx + 1] + new_db_body + raw[close_idx:]

    path.write_text(raw, encoding="utf-8")


def has_local_addon_source(repo_root: Path) -> bool:
    return (repo_root / "AITodo" / "AITodo.toc").exists()


def check_att_version(repo_root: Path, wow_retail_path: str) -> dict[str, str]:
    tested_toc = repo_root / "AITodo" / "AITodo.toc"
    if not tested_toc.exists() and wow_retail_path.strip():
        tested_toc = Path(wow_retail_path) / "Interface" / "AddOns" / "AITodo" / "AITodo.toc"

    tested_ver = ""
    if tested_toc.exists():
        m = re.search(
            r"##\s*X-Tested-ATT-Version:\s*([^\r\n]+)",
            tested_toc.read_text(encoding="utf-8", errors="replace"),
        )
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
        return {
            "text": f"ATT v{att_ver} (getestet: v{tested_ver}!)",
            "status": "warn",
            "attVer": att_ver,
            "testedVer": tested_ver,
        }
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
