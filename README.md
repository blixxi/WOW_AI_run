# AITodo – WoW Fresh-Account ATT AI Run Tracker

A lightweight, modern **World of Warcraft (Retail)** addon + standalone Windows **Companion App** (`AITodoCompanion.exe`) for AI-assisted **AllTheThings (ATT)** completionist runs. Paste AI-generated task lists directly in-game, get automatic completion checks, smart **TomTom** / Map-Pin waypoints, live **ATT Zone Drops & Vendors** tracking, and **US/EU region separation**.

> **Languages:** Supports **English (`enUS`)** and **German (`deDE`)** automatically via `GetLocale()`, or manually via `/todo lang auto|en|de`.

## Screenshots

| In-Game Tracker & Tooltip | ATT Zone Drops & Vendors |
| :---: | :---: |
| ![In-Game Tracker with Tooltip](docs/todo_item.png) | ![Clean Window with ATT Zone Drops and Vendors](docs/Clean.png) |

| In-Game Import | AI Output Codeblock |
| :---: | :---: |
| ![In-Game Import Modal](docs/import.png) | ![AI Output as Codeblock](docs/promt.png) |

**Desktop Companion (`AITodoCompanion.exe`):**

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
- **TomTom & Waypoint Navigation (`Nav` / Left-Click)**: Left-click any quest or task with coordinates to set a TomTom arrow (with Blizzard Map-Pin fallback), and `Shift+Left-click` to toggle completion manually. Supports `[WP:MapID:X:Y]` / `@MapID,X,Y`, `IsOnQuest` + `GetQuestsOnMap` live quest POIs, and `Auto-Nav`.
- **Clean Dark UI & Settings Window**: Compact, draggable, collapsible tracker with mousewheel scrolling, quest phase icons (`!`, swords, loot bag, `?`), ATT prerequisite graying, and a dedicated **Settings** window (gear button / `/todo config`) for position lock, completed-task filter, `Auto-Nav`, ATT Subzone/Whole Zone scope, and language.
- **ATT Integration (Zone Drops, Vendors, Rares & Seasonal Events)**: Reads missing collectibles (and active-only seasonal event items/quests) directly from **AllTheThings** for your current subzone or whole parent zone.
- **US / EU Region Separation**: Automatically separates characters, tasks, and ATT zone data by region (`GetCurrentRegionName()`), even if Battle.net shares a `WTF\Account` folder across regions.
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

## Desktop Companion (`AITodoCompanion.exe` / `py-client`)
Download **[AITodoCompanion.exe](https://github.com/blixxi/WOW_AI_run/releases/latest/download/AITodoCompanion.exe)** from the [latest GitHub Release](https://github.com/blixxi/WOW_AI_run/releases/latest) (or run `py-client\run.bat` from source) for a unified Windows WebView2 Companion:
- **Embedded AI Web Chat & Auto-Compact Prompts:** Chat directly with **Gemini**, **ChatGPT**, or **Claude** side-by-side with your WoW data (`Prompt -> WebView` / `<- Pull Response`). Rules live in `AITODO_RULES.md` (viewable/copyable via **`Regeln`**) and are sent automatically only on the first turn of a new chat (or skipped via **`Regeln im Gem/Projekt`**).
- **Account, Region & Tab Support:** Pick your `_retail_` folder, `WTF\Account`, Region (`US` / `EU` / `All`), and target tab (`RUN` / `DAILY` / `WEEKLY`) with cascading Expansion/Faction focus and `DE` / `EN` WoW name language selection.
- **Run Characters (`AITodoDB.chars`):** Check/uncheck which characters belong to your Run so AH alts stay excluded.
- **In-Game Handoff:** Copy the generated list to clipboard (`/todo import`) or write directly to `AITodo.lua` while logged out.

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
├── CHANGELOG.md
├── RELEASE_NOTES.md
├── README.md
├── docs/
├── py-client/
│   ├── app.py
│   ├── factions.py
│   ├── lua_io.py
│   ├── prompt_builder.py
│   ├── run.bat
│   └── ui/index.html
└── AITodo/
    ├── AITodo.toc
    ├── Locales.lua
    ├── Core.lua
    ├── Tracking.lua
    ├── Parser.lua
    ├── ATT.lua
    ├── Modal.lua
    ├── UI.lua
    └── icon.png
```
