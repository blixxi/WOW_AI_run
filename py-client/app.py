"""AITodo Companion (Alpha) — Single-window WinForms SplitContainer + dual Edge WebView2."""
from __future__ import annotations

import ctypes
import json
import re
import sys
import threading
import traceback
import webbrowser
from pathlib import Path
from typing import Any

import clr
import requests
import webview

WEBVIEW_LIB = Path(webview.__file__).parent / "lib"
clr.AddReference("System.Windows.Forms")
clr.AddReference("System.Drawing")
clr.AddReference(str(WEBVIEW_LIB / "Microsoft.Web.WebView2.Core.dll"))
clr.AddReference(str(WEBVIEW_LIB / "Microsoft.Web.WebView2.WinForms.dll"))

import System  # noqa: E402
from Microsoft.Web.WebView2.Core import CoreWebView2Environment  # noqa: E402
from Microsoft.Web.WebView2.WinForms import WebView2  # noqa: E402
from System.Drawing import Color, Icon, Size  # noqa: E402
from System.Threading import ApartmentState, Thread as NetThread, ThreadStart  # noqa: E402
from System.Windows.Forms import (  # noqa: E402
    Application,
    DialogResult,
    DockStyle,
    FolderBrowserDialog,
    Form,
    FormStartPosition,
    MessageBox,
    MessageBoxButtons,
    MessageBoxIcon,
    Orientation,
    Screen,
    SplitContainer,
)

from factions import CONFIG_DIR, FACTIONS_BY_EXPANSION, load_config, save_config  # noqa: E402
from lua_io import (  # noqa: E402
    check_att_version,
    has_local_addon_source,
    parse_aitodo_lua,
    sync_addon,
    write_pending_import_to_lua,
)
from prompt_builder import build_full_prompt  # noqa: E402

if getattr(sys, "frozen", False):
    BUNDLE_DIR = Path(getattr(sys, "_MEIPASS", Path(sys.executable).resolve().parent))
    EXE_DIR = Path(sys.executable).resolve().parent
    REPO_ROOT = EXE_DIR if (EXE_DIR / "AITodo").exists() else EXE_DIR.parent
    UI_PATH = BUNDLE_DIR / "ui" / "index.html"
    ICON_PATH = BUNDLE_DIR / "icon.ico"
else:
    BASE_DIR = Path(__file__).resolve().parent
    REPO_ROOT = BASE_DIR.parent
    UI_PATH = BASE_DIR / "ui" / "index.html"
    ICON_PATH = BASE_DIR / "icon.ico"

WEBVIEW_PROFILE = CONFIG_DIR / "webview_profile"


def enable_dark_titlebar(hwnd: int) -> None:
    try:
        dwmapi = ctypes.windll.dwmapi
        val = ctypes.c_int(1)
        dwmapi.DwmSetWindowAttribute(hwnd, 20, ctypes.byref(val), ctypes.sizeof(val))
    except Exception:
        pass


class CompanionBackend:
    def __init__(self, form: Form, left_wv: WebView2, right_wv: WebView2) -> None:
        self.form = form
        self.left_wv = left_wv
        self.right_wv = right_wv
        self.config = load_config()
        self.parsed_data: dict[str, Any] = {
            "chars": [],
            "tasks": [],
            "dailyByChar": {},
            "weeklyByChar": {},
            "zoneDrops": None,
            "zoneVendors": None,
        }

    def run_on_ui(self, fn) -> None:
        if self.form.IsDisposed:
            return
        self.form.BeginInvoke(System.Action(fn))

    def eval_right_js(self, script: str, callback=None) -> None:
        def _do() -> None:
            if not self.right_wv.CoreWebView2:
                if callback:
                    callback(None)
                return
            task = self.right_wv.CoreWebView2.ExecuteScriptAsync(script)
            if callback:
                def _done() -> None:
                    try:
                        raw = task.GetAwaiter().GetResult()
                        callback(json.loads(raw) if raw else None)
                    except Exception:
                        callback(None)
                task.ContinueWith(System.Action[System.Threading.Tasks.Task](lambda _: self.run_on_ui(_done)))
        self.run_on_ui(_do)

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
            "hasLocalAddon": has_local_addon_source(REPO_ROOT),
            "data": data,
        }

    def save_api_settings(self, api_key: str, model: str) -> bool:
        self.config["ApiKey"] = api_key.strip()
        self.config["Model"] = model
        save_config(self.config)
        return True

    def save_prompt_language(self, prompt_lang: str) -> bool:
        self.config["PromptLanguage"] = prompt_lang if prompt_lang in ("deDE", "enUS") else "deDE"
        save_config(self.config)
        return True

    def switch_agent_url(self, url: str) -> bool:
        self.config["AgentProvider"] = url
        save_config(self.config)
        self.run_on_ui(lambda: self.right_wv.CoreWebView2 and self.right_wv.CoreWebView2.Navigate(url))
        return True

    def browse_wow_folder(self) -> dict[str, Any]:
        holder: dict[str, Any] = {"done": threading.Event(), "res": {"cancelled": True}}

        def _pick() -> None:
            dlg = FolderBrowserDialog()
            dlg.Description = "Wähle deinen World of Warcraft\\_retail_ Ordner"
            initial = self.config.get("WowRetailPath", "") or ""
            if initial and Path(initial).exists():
                dlg.SelectedPath = initial
            if dlg.ShowDialog(self.form) == DialogResult.OK:
                chosen = dlg.SelectedPath
                self.config["WowRetailPath"] = chosen
                save_config(self.config)
                accounts = self._scan_accounts(chosen)
                selected_acc = accounts[0] if accounts else ""
                self.config["SelectedAccount"] = selected_acc
                save_config(self.config)
                region = self.config.get("SelectedRegion", "US") or "US"
                data = self._load_account_data(chosen, selected_acc, region)
                att_status = check_att_version(REPO_ROOT, chosen)
                holder["res"] = {
                    "cancelled": False,
                    "wowPath": chosen,
                    "accounts": accounts,
                    "selectedAccount": selected_acc,
                    "attStatus": att_status,
                    "data": data,
                }
            holder["done"].set()

        self.run_on_ui(_pick)
        holder["done"].wait(timeout=120)
        return holder["res"]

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

    def fit_window_height(self, needed_height: int) -> bool:
        def _resize() -> None:
            try:
                wa = Screen.FromControl(self.form).WorkingArea
                target_h = max(680, min(wa.Height - 20, int(needed_height)))
                if abs(self.form.Height - target_h) > 6:
                    self.form.Height = target_h
                if self.form.Bottom > wa.Bottom:
                    self.form.Top = max(wa.Top, wa.Bottom - self.form.Height)
            except Exception:
                pass
        self.run_on_ui(_resize)
        return True

    def open_api_key_page(self) -> bool:
        webbrowser.open("https://aistudio.google.com/apikey")
        return True

    def sync_addon_files(self, wow_path: str) -> dict[str, Any]:
        try:
            dest = sync_addon(REPO_ROOT, wow_path)
            att_status = check_att_version(REPO_ROOT, wow_path)
            return {
                "ok": True,
                "message": f"AITodo nach {dest} synchronisiert! Im Spiel /reload ausführen.",
                "attStatus": att_status,
            }
        except Exception as exc:
            return {"ok": False, "message": f"Sync-Fehler: {exc}"}

    def build_prompt(
        self,
        selected_char_keys: list[str],
        user_request: str,
        target_tab: str,
        faction_focus: str,
        rep_standing: str,
        prompt_lang: str = "deDE",
    ) -> str:
        selected = [c for c in self.parsed_data.get("chars", []) if c["key"] in selected_char_keys]
        return build_full_prompt(
            self.parsed_data,
            selected,
            user_request,
            target_tab,
            faction_focus,
            rep_standing,
            prompt_lang,
        )

    def send_prompt_to_webview(
        self,
        selected_char_keys: list[str],
        user_request: str,
        target_tab: str,
        faction_focus: str,
        rep_standing: str,
        prompt_lang: str = "deDE",
    ) -> dict[str, Any]:
        prompt = self.build_prompt(selected_char_keys, user_request, target_tab, faction_focus, rep_standing, prompt_lang)
        js_prompt = json.dumps(prompt)
        js = f"""
        (function() {{
            const text = {js_prompt};
            const selectors = [
                'rich-textarea div[contenteditable="true"]',
                '#prompt-textarea',
                'div[contenteditable="true"][role="textbox"]',
                'div[contenteditable="true"]',
                'textarea'
            ];
            let el = null;
            for (const sel of selectors) {{
                const candidate = document.querySelector(sel);
                if (candidate) {{ el = candidate; break; }}
            }}
            if (!el) return false;
            el.focus();
            if (el.tagName === 'TEXTAREA') {{
                el.value = text;
                el.dispatchEvent(new Event('input', {{ bubbles: true }}));
            }} else {{
                document.execCommand('selectAll', false, null);
                document.execCommand('insertText', false, text);
            }}
            return true;
        }})();
        """
        holder: dict[str, Any] = {"done": threading.Event(), "injected": False}
        self.eval_right_js(js, lambda val: (holder.__setitem__("injected", bool(val)), holder["done"].set()))
        holder["done"].wait(timeout=5)
        if holder["injected"]:
            return {"ok": True, "injected": True, "prompt": prompt, "message": "Prompt direkt in den WebView-Chat eingefügt!"}
        return {"ok": True, "injected": False, "prompt": prompt, "message": "Prompt in Zwischenablage kopiert (Strg+V im rechten Chat)."}

    def pull_codeblock_from_webview(self) -> dict[str, Any]:
        js = """
        (function() {
            const blocks = Array.from(document.querySelectorAll('pre code, code-block pre, pre'));
            for (let i = blocks.length - 1; i >= 0; i--) {
                const txt = (blocks[i].innerText || blocks[i].textContent || '').trim();
                if (txt.length > 0 && (txt.includes('[') || txt.includes('#'))) {
                    return txt;
                }
            }
            return '';
        })();
        """
        holder: dict[str, Any] = {"done": threading.Event(), "text": ""}
        self.eval_right_js(js, lambda val: (holder.__setitem__("text", str(val or "")), holder["done"].set()))
        holder["done"].wait(timeout=5)
        clean = holder["text"].strip()
        if clean:
            return {"ok": True, "text": clean, "message": "Letzten Codeblock aus dem Agenten-WebView übernommen!"}
        return {"ok": False, "message": "Kein passender Codeblock im WebView gefunden."}

    def ask_gemini(
        self,
        api_key: str,
        model: str,
        selected_char_keys: list[str],
        user_request: str,
        target_tab: str,
        faction_focus: str,
        rep_standing: str,
        prompt_lang: str = "deDE",
    ) -> dict[str, Any]:
        key = api_key.strip()
        if not key:
            return {"ok": False, "message": "Bitte zuerst einen Gemini API-Key eintragen."}

        self.config["ApiKey"] = key
        self.config["Model"] = model
        save_config(self.config)

        prompt = self.build_prompt(selected_char_keys, user_request, target_tab, faction_focus, rep_standing, prompt_lang)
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
        empty_data = {
            "chars": [],
            "tasks": [],
            "dailyByChar": {},
            "weeklyByChar": {},
            "zoneDrops": None,
            "zoneVendors": None,
        }
        if not wow_path.strip() or not account:
            self.parsed_data = dict(empty_data)
            return {**empty_data, "luaExists": False, "luaPath": ""}
        lua_path = Path(wow_path) / "WTF" / "Account" / account / "SavedVariables" / "AITodo.lua"
        if not lua_path.exists():
            self.parsed_data = dict(empty_data)
            return {**empty_data, "luaExists": False, "luaPath": str(lua_path)}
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


def run_app() -> None:
    if not UI_PATH.exists():
        print(f"UI not found: {UI_PATH}", file=sys.stderr)
        sys.exit(1)

    Application.EnableVisualStyles()
    Application.SetCompatibleTextRenderingDefault(False)

    WEBVIEW_PROFILE.mkdir(parents=True, exist_ok=True)
    cfg = load_config()
    agent_url = cfg.get("AgentProvider", "https://gemini.google.com/app")
    init_w = max(940, int(cfg.get("WindowWidth", 1380) or 1380))
    init_h = max(620, int(cfg.get("WindowHeight", 820) or 820))
    init_split = max(440, min(init_w - 440, int(cfg.get("SplitterDistance", 530) or 530)))

    form = Form()
    form.Text = "AITodo Companion (Alpha)"
    form.Size = Size(init_w, init_h)
    form.MinimumSize = Size(940, 620)
    form.StartPosition = FormStartPosition.CenterScreen
    form.BackColor = Color.FromArgb(15, 18, 24)
    if ICON_PATH.exists():
        form.Icon = Icon(str(ICON_PATH))
    elif getattr(sys, "frozen", False):
        form.Icon = Icon.ExtractAssociatedIcon(sys.executable)

    split = SplitContainer()
    split.Dock = DockStyle.Fill
    split.Orientation = Orientation.Vertical
    split.SplitterWidth = 4
    split.BackColor = Color.FromArgb(38, 46, 61)
    split.Size = Size(init_w, init_h)
    split.Panel1MinSize = 440
    split.Panel2MinSize = 440
    split.SplitterDistance = init_split

    left_wv = WebView2()
    left_wv.Dock = DockStyle.Fill
    left_wv.DefaultBackgroundColor = Color.FromArgb(15, 18, 24)

    right_wv = WebView2()
    right_wv.Dock = DockStyle.Fill
    right_wv.DefaultBackgroundColor = Color.FromArgb(15, 18, 24)

    split.Panel1.Controls.Add(left_wv)
    split.Panel2.Controls.Add(right_wv)
    form.Controls.Add(split)

    backend = CompanionBackend(form, left_wv, right_wv)

    def handle_left_message(sender, args) -> None:
        try:
            payload = json.loads(args.TryGetWebMessageAsString())
        except Exception:
            return
        req_id = payload.get("id")
        method = payload.get("method")
        args_list = payload.get("args", [])

        def _worker() -> None:
            try:
                fn = getattr(backend, method)
                res = fn(*args_list)
                resp = json.dumps({"id": req_id, "result": res})
            except Exception as exc:
                resp = json.dumps({"id": req_id, "error": str(exc)})
            backend.run_on_ui(
                lambda: left_wv.CoreWebView2 and left_wv.CoreWebView2.PostWebMessageAsJson(resp)
            )

        threading.Thread(target=_worker, daemon=True).start()

    def init_webviews() -> None:
        enable_dark_titlebar(form.Handle.ToInt64())
        env_task = CoreWebView2Environment.CreateAsync(None, str(WEBVIEW_PROFILE))

        def _on_env(_) -> None:
            try:
                env = env_task.GetAwaiter().GetResult()
                left_task = left_wv.EnsureCoreWebView2Async(env)
                right_task = right_wv.EnsureCoreWebView2Async(env)

                def _on_left(_) -> None:
                    left_task.GetAwaiter().GetResult()
                    left_wv.CoreWebView2.Settings.AreDefaultContextMenusEnabled = False
                    left_wv.CoreWebView2.WebMessageReceived += handle_left_message
                    left_wv.CoreWebView2.Navigate(UI_PATH.as_uri())

                def _on_right(_) -> None:
                    right_task.GetAwaiter().GetResult()
                    right_wv.ZoomFactor = 0.82
                    right_wv.CoreWebView2.Navigate(agent_url)

                left_task.ContinueWith(System.Action[System.Threading.Tasks.Task](lambda _: backend.run_on_ui(lambda: _on_left(None))))
                right_task.ContinueWith(System.Action[System.Threading.Tasks.Task](lambda _: backend.run_on_ui(lambda: _on_right(None))))
            except Exception as exc:
                print(f"WebView2 init error: {exc}", file=sys.stderr)

        env_task.ContinueWith(System.Action[System.Threading.Tasks.Task](lambda _: backend.run_on_ui(lambda: _on_env(None))))

    def on_closing(sender, args) -> None:
        try:
            backend.config["WindowWidth"] = int(form.Width)
            backend.config["WindowHeight"] = int(form.Height)
            backend.config["SplitterDistance"] = int(split.SplitterDistance)
            save_config(backend.config)
        except Exception:
            pass

    form.FormClosing += on_closing
    form.Shown += lambda s, e: init_webviews()
    Application.Run(form)


def main() -> None:
    def _entry() -> None:
        try:
            run_app()
        except Exception:
            err_text = traceback.format_exc()
            try:
                CONFIG_DIR.mkdir(parents=True, exist_ok=True)
                (CONFIG_DIR / "error.log").write_text(err_text, encoding="utf-8")
            except Exception:
                pass
            try:
                MessageBox.Show(
                    f"AITodo Companion konnte nicht gestartet werden.\n\nDetails in:\n{CONFIG_DIR / 'error.log'}\n\n{err_text[:600]}",
                    "AITodo Companion — Fehler",
                    MessageBoxButtons.OK,
                    MessageBoxIcon.Error,
                )
            except Exception:
                print(err_text, file=sys.stderr)

    t = NetThread(ThreadStart(_entry))
    t.SetApartmentState(ApartmentState.STA)
    t.Start()
    t.Join()


if __name__ == "__main__":
    main()
