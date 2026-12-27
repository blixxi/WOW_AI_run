"""AITodo Companion (Python + pywebview) entry point."""
from __future__ import annotations

import re
import sys
import webbrowser
from pathlib import Path
from typing import Any

import requests
import webview

from factions import FACTIONS_BY_EXPANSION, load_config, save_config
from lua_io import (
    check_att_version,
    parse_aitodo_lua,
    sync_addon,
    write_pending_import_to_lua,
)
from prompt_builder import build_full_prompt

if getattr(sys, "frozen", False):
    BUNDLE_DIR = Path(getattr(sys, "_MEIPASS", Path(sys.executable).resolve().parent))
    EXE_DIR = Path(sys.executable).resolve().parent
    REPO_ROOT = EXE_DIR if (EXE_DIR / "AITodo").exists() else EXE_DIR.parent
    UI_PATH = BUNDLE_DIR / "ui" / "index.html"
else:
    BASE_DIR = Path(__file__).resolve().parent
    REPO_ROOT = BASE_DIR.parent
    UI_PATH = BASE_DIR / "ui" / "index.html"


class CompanionApi:
    def __init__(self) -> None:
        self._window: webview.Window | None = None
        self.config = load_config()
        self.parsed_data: dict[str, Any] = {
            "chars": [],
            "tasks": [],
            "zoneDrops": None,
            "zoneVendors": None,
        }

    def set_window(self, window: webview.Window) -> None:
        self._window = window

    def get_initial_state(self) -> dict[str, Any]:
        accounts = self._scan_accounts(self.config.get("WowRetailPath", ""))
        selected_acc = self.config.get("SelectedAccount", "")
        if accounts and selected_acc not in accounts:
            selected_acc = accounts[0]
            self.config["SelectedAccount"] = selected_acc
            save_config(self.config)

        region = self.config.get("SelectedRegion", "US") or "US"
        data = self._load_account_data(self.config.get("WowRetailPath", ""), selected_acc, region)
        att_status = check_att_version(REPO_ROOT, self.config.get("WowRetailPath", ""))
        return {
            "config": self.config,
            "accounts": accounts,
            "factionsByExpansion": FACTIONS_BY_EXPANSION,
            "attStatus": att_status,
            "data": data,
        }

    def browse_wow_folder(self) -> dict[str, Any]:
        if not self._window:
            return {"cancelled": True}
        initial = self.config.get("WowRetailPath", "") or ""
        result = self._window.create_file_dialog(
            webview.FOLDER_DIALOG,
            directory=initial if Path(initial).exists() else "",
        )
        if not result:
            return {"cancelled": True}
        chosen = result[0]
        self.config["WowRetailPath"] = chosen
        save_config(self.config)
        accounts = self._scan_accounts(chosen)
        selected_acc = accounts[0] if accounts else ""
        self.config["SelectedAccount"] = selected_acc
        save_config(self.config)
        region = self.config.get("SelectedRegion", "US") or "US"
        data = self._load_account_data(chosen, selected_acc, region)
        att_status = check_att_version(REPO_ROOT, chosen)
        return {
            "cancelled": False,
            "wowPath": chosen,
            "accounts": accounts,
            "selectedAccount": selected_acc,
            "attStatus": att_status,
            "data": data,
        }

    def reload_data(self, wow_path: str, account: str, region: str) -> dict[str, Any]:
        self.config["WowRetailPath"] = wow_path
        self.config["SelectedAccount"] = account
        self.config["SelectedRegion"] = region
        save_config(self.config)
        accounts = self._scan_accounts(wow_path)
        if accounts and account not in accounts:
            account = accounts[0]
            self.config["SelectedAccount"] = account
            save_config(self.config)
        data = self._load_account_data(wow_path, account, region)
        att_status = check_att_version(REPO_ROOT, wow_path)
        return {
            "accounts": accounts,
            "selectedAccount": account,
            "attStatus": att_status,
            "data": data,
        }

    def save_settings(self, api_key: str, model: str, wow_path: str, account: str, region: str) -> bool:
        self.config["ApiKey"] = api_key
        self.config["Model"] = model
        self.config["WowRetailPath"] = wow_path
        self.config["SelectedAccount"] = account
        self.config["SelectedRegion"] = region
        save_config(self.config)
        return True

    def open_api_key_page(self) -> bool:
        webbrowser.open("https://aistudio.google.com/apikey")
        return True

    def sync_addon_files(self, wow_path: str) -> dict[str, Any]:
        try:
            dest = sync_addon(REPO_ROOT, wow_path)
            att_status = check_att_version(REPO_ROOT, wow_path)
            return {"ok": True, "message": f"AITodo nach {dest} synchronisiert! Im Spiel /reload ausführen.", "attStatus": att_status}
        except Exception as exc:
            return {"ok": False, "message": f"Sync-Fehler: {exc}"}

    def build_prompt(
        self,
        selected_char_keys: list[str],
        user_request: str,
        target_tab: str,
        faction_focus: str,
        rep_standing: str,
    ) -> str:
        selected = [c for c in self.parsed_data.get("chars", []) if c["key"] in selected_char_keys]
        return build_full_prompt(
            self.parsed_data,
            selected,
            user_request,
            target_tab,
            faction_focus,
            rep_standing,
        )

    def ask_gemini(
        self,
        api_key: str,
        model: str,
        selected_char_keys: list[str],
        user_request: str,
        target_tab: str,
        faction_focus: str,
        rep_standing: str,
    ) -> dict[str, Any]:
        key = api_key.strip()
        if not key:
            return {"ok": False, "message": "Bitte zuerst deinen Gemini API-Key eintragen (oder 'Prompt kopieren' für Web-Chat nutzen)."}

        self.config["ApiKey"] = key
        self.config["Model"] = model
        save_config(self.config)

        prompt = self.build_prompt(selected_char_keys, user_request, target_tab, faction_focus, rep_standing)
        url = f"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"
        try:
            resp = requests.post(
                url,
                headers={"x-goog-api-key": key, "Content-Type": "application/json"},
                json={"contents": [{"parts": [{"text": prompt}]}]},
                timeout=90,
            )
            if not resp.ok:
                return {"ok": False, "message": f"Gemini API Fehler ({resp.status_code}): {resp.text[:300]}"}
            data = resp.json()
            text = data["candidates"][0]["content"]["parts"][0]["text"]
            clean = re.sub(r"^```[a-zA-Z]*\r?\n", "", text)
            clean = re.sub(r"\r?\n```$", "", clean).strip()
            return {"ok": True, "text": clean}
        except Exception as exc:
            return {"ok": False, "message": f"Fehler bei Gemini-Anfrage: {exc}"}

    def write_lua(
        self,
        wow_path: str,
        account: str,
        region: str,
        target_tab: str,
        todo_text: str,
        selected_char_keys: list[str],
    ) -> dict[str, Any]:
        try:
            if not account:
                raise ValueError("Kein Account ausgewählt.")
            lua_path = Path(wow_path) / "WTF" / "Account" / account / "SavedVariables" / "AITodo.lua"
            chars_state = []
            for c in self.parsed_data.get("chars", []):
                copy_c = dict(c)
                if region == "Alle" or copy_c.get("region") == region:
                    copy_c["inRun"] = copy_c["key"] in selected_char_keys
                chars_state.append(copy_c)
            write_pending_import_to_lua(lua_path, todo_text, chars_state, region, target_tab)
            return {"ok": True, "message": f"Erfolgreich in AITodo.lua ({target_tab}) geschrieben! Beim nächsten Einloggen aktiv."}
        except Exception as exc:
            return {"ok": False, "message": f"Fehler beim Schreiben: {exc}"}

    def _scan_accounts(self, wow_path: str) -> list[str]:
        if not wow_path.strip():
            return []
        wtf_acc = Path(wow_path) / "WTF" / "Account"
        if not wtf_acc.exists():
            return []
        return sorted(d.name for d in wtf_acc.iterdir() if d.is_dir() and d.name != "SavedVariables")

    def _load_account_data(self, wow_path: str, account: str, region: str) -> dict[str, Any]:
        if not wow_path.strip() or not account:
            self.parsed_data = {"chars": [], "tasks": [], "zoneDrops": None, "zoneVendors": None}
            return {**self.parsed_data, "luaExists": False, "luaPath": ""}
        lua_path = Path(wow_path) / "WTF" / "Account" / account / "SavedVariables" / "AITodo.lua"
        if not lua_path.exists():
            self.parsed_data = {"chars": [], "tasks": [], "zoneDrops": None, "zoneVendors": None}
            return {**self.parsed_data, "luaExists": False, "luaPath": str(lua_path)}
        self.parsed_data = parse_aitodo_lua(lua_path, region)
        filtered_chars = [
            c for c in self.parsed_data["chars"]
            if region == "Alle" or c.get("region") == region
        ]
        return {
            "chars": filtered_chars,
            "tasks": self.parsed_data["tasks"],
            "zoneDrops": self.parsed_data["zoneDrops"],
            "zoneVendors": self.parsed_data["zoneVendors"],
            "luaExists": True,
            "luaPath": str(lua_path),
        }


def main() -> None:
    if not UI_PATH.exists():
        print(f"UI not found: {UI_PATH}", file=sys.stderr)
        sys.exit(1)
    api = CompanionApi()
    window = webview.create_window(
        title="AITodo Companion (Python Alpha) — WoW ATT Run Assistant",
        url=UI_PATH.as_uri(),
        js_api=api,
        width=1100,
        height=740,
        min_size=(880, 620),
        background_color="#0F1218",
    )
    api.set_window(window)
    webview.start(debug=False)


if __name__ == "__main__":
    main()
