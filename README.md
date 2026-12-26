# AITodo – WoW Fresh-Account ATT AI Run Tracker

> **English:** A lightweight, modern **World of Warcraft (Retail)** addon + zero-dependency Windows **Companion Tool** (`AITodoCompanion.ps1`) for AI-assisted **AllTheThings (ATT)** fresh-account runs. Paste AI-generated task lists directly in-game, get automatic completion checks (Quests, Achievements, Mounts, Pets, Toys, Transmog, Items), optional **TomTom** / Map-Pin waypoints, live **ATT Zone Drops & Vendors** tracking, and **US/EU region separation**.

> **Deutsch:** Ein schlankes, modernes **World of Warcraft (Retail)** Addon inkl. **Desktop Companion** (`AITodoCompanion.ps1`), mit dem du dir von einer AI Aufgabenlisten (z. B. für einen Fresh-Account AllTheThings-Run) generieren lassen, direkt im Spiel importieren und übersichtlich abhaken kannst.

## Screenshots

| In-Game Tracker & Tooltip | Zonen-Drops & Händler (ATT) |
| :---: | :---: |
| ![In-Game Tracker mit Tooltip](docs/todo_item.png) | ![Cleanes Fenster mit ATT Zonen-Drops und Haendlern](docs/Clean.png) |

| In-Game Import | AI-Ausgabe im Web-Chat |
| :---: | :---: |
| ![In-Game Import-Fenster](docs/import.png) | ![AI-Antwort als Codeblock](docs/promt.png) |

**Desktop Companion (`AITodoCompanion.ps1`):**

![AITodo Companion Desktop-Tool](docs/Companion%20Tool.png)

## Features
- **In-Game Import**: Aufgabenlisten per Copy & Paste direkt im Spiel einfügen (`Ersetzen` oder `Anhängen`)
- **Auto-Erkennung & Manuelles Abhaken**:
  - Quests (`[Q:QuestID]`)
  - Achievements / Erfolge (`[A:AchievementID]`)
  - Mounts (`[M:MountID]` oder SpellID)
  - Pets (`[P:SpeciesID]`)
  - Toys (`[T:ItemID]`)
  - Transmog (`[TM:ItemID]`)
  - Items in Tasche/Bank (`[I:ItemID]`)
  - Manuelle Aufgaben ohne ID (Klick zum Abhaken)
- **Cleanes UI**: Dunkles, aufgeräumtes Fenster mit Fortschrittszähler (`3/10`), Filter für erledigte Aufgaben (`Offen`), Positionssperre (`L`/`U`), Einklappen (`-`) und Mausrad-Scrollen
- **TomTom & Wegpunkt-Navigation (`Nav` / Shift-Klick)**: Setzt per Klick auf `Nav` (nächstes offenes Ziel) oder `Shift+Linksklick` auf eine Zeile einen TomTom-Pfeil (mit Blizzard-Kartenpin-Fallback). Unterstützt `[WP:MapID:X:Y]` / `@MapID,X,Y` sowie aktives Quest-Tracking.
- **AI-Export (`Exp`)**: Aktuellen Fortschritt mit einem Klick zurück an die AI kopieren

## Installation
Kopiere den Ordner `AITodo` nach:
```text
<WoW-Ordner>\_retail_\Interface\AddOns\AITodo
```
*(Optional per Symlink/Junction auf dieses Repository verlinken, damit Änderungen sofort im Spiel landen.)*

## Slash-Befehle
- `/todo` oder `/aitodo` – Fenster ein-/ausblenden (auch über das Addon-Compartment an der Minimap)
- `/todo import` – Import-Fenster öffnen
- `/todo export` – Export-Fenster öffnen
- `/todo clear` – Alle Aufgaben löschen
- `/todo nav` – Wegpunkt zum nächsten offenen Ziel setzen
- `/todo run` – Aktuellen Charakter für den ATT-Run ein-/ausschließen (z. B. AH-Twinks ausschließen)
- `/todo run list` – Alle erfassten Charaktere inkl. Run-Status anzeigen
- `/todo lang auto|de|en` – Sprache umschalten
- `/todo reset` – Fensterposition zurücksetzen

## AI-Prompt-Vorlage
Kopiere diesen Prompt in deine AI (z. B. ChatGPT, Claude, Gemini), um direkt kompatible Listen zu erhalten:

```text
Gib mir die nächsten 10 Aufgaben für meinen WoW Retail Fresh-Account AllTheThings-Run.
Formatiere jede Zeile exakt so für mein AITodo-Addon (keine Erklärungen außerhalb der Liste):
- [Q:QuestID] Kurzer Titel | Optionaler Hinweis/Zone
- [A:AchievementID] Kurzer Titel | Optionaler Hinweis
- [M:MountID] Mount-Name | Quelle
- [P:SpeciesID] Pet-Name | Quelle
- [T:ItemID] Toy-Name | Quelle
- [TM:ItemID] Transmog-Name | Quelle
- [I:ItemID] Item-Name | Quelle
- Manuelle Aufgabe ohne ID | Optionaler Hinweis
Optional kannst du Wegpunkte als [WP:MapID:X:Y] (oder @MapID,X,Y) angeben und Gruppen mit "# Überschrift" trennen.
```

## Desktop-Tool (AITodo Companion)
Mit `AITodoCompanion.bat` (im Hauptordner, neben `AITodo/`) startest du eine moderne Windows-GUI (PowerShell WPF, **ohne Installation/Abhängigkeiten**):
- Wählt deinen WoW `_retail_`-Ordner und deinen gewünschten **Account** (z. B. US-Realm getrennt von EU1/EU2)
- Zeigt alle erkannten Charaktere (`AITodoDB.chars`) zum **An-/Abhaken für den Run** (z. B. AH-Twinks ausschließen)
- Sendet Run-Charaktere + aktuellen To-do-Status direkt an die **Gemini API** (oder kopiert den fertigen Prompt für Web-Chats)
- Übergibt die neue Liste per **Zwischenablage** (`/todo import`) oder schreibt sie (im ausgeloggten Zustand) direkt in `AITodo.lua` (`pendingImport`)

## Projektstruktur
```text
WOW_AI_run/
├── .gitignore
├── LICENSE
├── README.md
├── AITodoCompanion.bat
├── AITodoCompanion.ps1
├── docs/
│   ├── Clean.png
│   ├── Companion Tool.png
│   ├── import.png
│   ├── promt.png
│   └── todo_item.png
└── AITodo/
    ├── AITodo.toc
    ├── Locales.lua
    ├── Core.lua
    └── UI.lua
```
