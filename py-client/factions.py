"""Config persistence and expansion-grouped faction catalog."""
from __future__ import annotations

import json
import os
from pathlib import Path
from typing import Any

CONFIG_DIR = Path(os.environ.get("APPDATA", Path.home())) / "AITodoCompanion"
CONFIG_PATH = CONFIG_DIR / "config.json"

FACTIONS_BY_EXPANSION: dict[str, list[str]] = {
    "Classic": [
        "Argentumdämmerung",
        "Zirkel des Cenarius",
        "Thoriumbruderschaft",
        "Holzschlundfeste",
        "Dampfdruckkartell (Beutebucht / Gadgetzan)",
        "Blutsegelbukaniere",
        "Wintersäblerausbilder / Gifthautravasaurus",
    ],
    "TBC": [
        "Netherschwingen",
        "Himmelswache der Sha'tari",
        "Ogri'la",
        "Zerschmetterte Sonne",
        "Expedition des Cenarius",
        "Sporeggar",
        "Konsortium",
        "Kurenai / Mag'har",
        "Die Aldor / Die Seher",
        "Ehrenfeste / Thrallmar",
        "Unteres Viertel",
        "Die Sha'tar",
        "Hüter der Zeit",
        "Das Violette Auge",
    ],
    "WotLK": [
        "Argentumturnier (Silberbund / Sonnenhäscher)",
        "Die Söhne Hodirs",
        "Die Orakel",
        "Stamm der Wildherzen",
        "Die Kalu'ak",
        "Kirin Tor",
        "Wyrmruhpakt",
        "Ritter der Schwarzen Klinge",
        "Argentumkreuzzug",
        "Vorhut der Allianz / Expedition der Horde",
    ],
}

WOW_CANDIDATES = [
    r"C:\Program Files (x86)\World of Warcraft\_retail_",
    r"C:\Program Files\World of Warcraft\_retail_",
    r"C:\World of Warcraft\_retail_",
    r"D:\World of Warcraft\_retail_",
    r"E:\World of Warcraft\_retail_",
]


def load_config() -> dict[str, Any]:
    cfg: dict[str, Any] = {
        "WowRetailPath": "",
        "SelectedAccount": "",
        "SelectedRegion": "US",
        "AgentProvider": "https://gemini.google.com/app",
        "ApiKey": "",
        "Model": "gemini-flash-latest",
    }
    if CONFIG_PATH.exists():
        try:
            data = json.loads(CONFIG_PATH.read_text(encoding="utf-8-sig"))
            for key in cfg:
                if data.get(key):
                    cfg[key] = data[key]
        except Exception:
            pass
    if not cfg["WowRetailPath"]:
        for candidate in WOW_CANDIDATES:
            if Path(candidate).exists():
                cfg["WowRetailPath"] = candidate
                break
    return cfg


def save_config(cfg: dict[str, Any]) -> None:
    CONFIG_DIR.mkdir(parents=True, exist_ok=True)
    CONFIG_PATH.write_text(json.dumps(cfg, indent=2, ensure_ascii=False), encoding="utf-8")
