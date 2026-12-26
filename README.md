# AITodo – WoW Fresh-Account ATT AI Run Tracker

A lightweight, modern **World of Warcraft (Retail)** addon + zero-dependency Windows **Companion Tool** (`AITodoCompanion.ps1`) for AI-assisted **AllTheThings (ATT)** completionist runs. Paste AI-generated task lists directly in-game, get automatic completion checks, optional **TomTom** / Map-Pin waypoints, live **ATT Zone Drops & Vendors** tracking, and **US/EU region separation**.

> **Languages:** Supports **English (`enUS`)** and **German (`deDE`)** automatically via `GetLocale()`, or manually via `/todo lang auto|en|de`.

## Screenshots

| In-Game Tracker & Tooltip | ATT Zone Drops & Vendors |
| :---: | :---: |
| ![In-Game Tracker with Tooltip](docs/todo_item.png) | ![Clean Window with ATT Zone Drops and Vendors](docs/Clean.png) |

| In-Game Import | AI Output Codeblock |
| :---: | :---: |
| ![In-Game Import Modal](docs/import.png) | ![AI Output as Codeblock](docs/promt.png) |

**Desktop Companion (`AITodoCompanion.ps1`):**

![AITodo Companion Desktop Tool](docs/Companion%20Tool.png)

## Features
- **In-Game Import (`+`)**: Paste AI-generated task lists directly inside WoW (`Replace` or `Append`).
- **Auto-Completion & Manual Check-Off**:
  - Quests (`[Q:QuestID]`)
  - Achievements (`[A:AchievementID]`)
  - Mounts (`[M:MountID]` or SpellID)
  - Pets (`[P:SpeciesID]`)
  - Toys (`[T:ItemID]`)
  - Transmog (`[TM:ItemID]`)
  - Bag/Bank Items (`[I:ItemID]`)
  - Manual tasks without an ID (click to toggle)
- **TomTom & Waypoint Navigation (`Nav` / Shift-Click)**: Sets a TomTom arrow (with Blizzard Map-Pin fallback) for the next open task or any clicked row. Supports `[WP:MapID:X:Y]` / `@MapID,X,Y` and active quest tracking.
- **ATT Integration (Zone Drops & Vendors)**: Reads missing Zone Drops (`ZONE_DROPS`) and Vendors (`VENDORS`) for your current zone directly from **AllTheThings**, displays collapsible standing rows, and includes missing items in AI exports.
- **US / EU Region Separation**: Automatically separates characters, tasks, and ATT zone data by region (`GetCurrentRegionName()`), even if Battle.net shares a `WTF\Account` folder across regions.
- **Clean Dark UI**: Compact, draggable, collapsible, with completed-task filter (`Open`), position lock (`L`/`U`), and smooth mousewheel scrolling.
- **AI Status Export (`Exp`)**: Copy your current progress back to your AI in one click.

## Installation
Copy the `AITodo` folder into your WoW Retail AddOns directory:
```text
<WoW-Folder>\_retail_\Interface\AddOns\AITodo
```

## Slash Commands
- `/todo` or `/aitodo` – Toggle tracker window (also available in the Addon Compartment)
- `/todo help` – Show all commands and mouse shortcuts in chat
- `/todo import` – Open import modal
- `/todo export` – Open export modal
- `/todo nav` – Set waypoint to next open task
- `/todo run` – Include / exclude current character in the Run (e.g. skip AH bank alts)
- `/todo run list` – List all tracked characters and their Run status
- `/todo lang auto|en|de` – Switch addon language
- `/todo clear` – Clear current task list
- `/todo reset` – Reset window position

## Desktop Companion (`AITodoCompanion.bat` / `.ps1`)
Run `AITodoCompanion.bat` (located next to `AITodo/`) for a modern Windows PowerShell WPF GUI with **zero external dependencies**:
- **Account & Region Selector:** Pick your `_retail_` folder, `WTF\Account` folder, and Region (`US` / `EU` / `All`).
- **Run Characters (`AITodoDB.chars`):** Check/uncheck which characters belong to your Run so AH alts stay excluded.
- **Gemini API & Web-Chat Support:** Connect your own Gemini API key (stored locally in `%APPDATA%\AITodoCompanion\config.json`) or use **Copy Prompt (Web-Chat)** for any AI chat.
- **1-Click Addon Sync (`Sync`):** Copies `AITodo/` to your configured `_retail_\Interface\AddOns\AITodo` folder and checks your installed ATT version against `X-Tested-ATT-Version`.
- **In-Game Handoff:** Copy the generated list to clipboard (`/todo import`) or write directly to `AITodo.lua` (`pendingImportByRegion`) while logged out.

## AI Prompt Template
If you want to prompt any AI manually without the Companion, use this template:

```text
Give me the next 10 tasks for my WoW Retail fresh-account AllTheThings run.
Format every line inside a ```text codeblock in exact AITodo format (no extra text outside the codeblock):
- [Q:QuestID] [WP:MapID:X:Y] Short Title | Step-by-step hint (Accept -> Complete -> Turn in)
- [A:AchievementID] Short Title | Hint
- [M:MountID] Mount Name | Source
- [P:SpeciesID] Pet Name | Source
- [T:ItemID] Toy Name | Source
- [TM:ItemID] Transmog Name | Source
- [I:ItemID] Item Name | Source
- Manual task without ID | Optional hint
You can separate sections with "# Header". [WP:MapID:X:Y] is optional.
```

## Project Structure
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
