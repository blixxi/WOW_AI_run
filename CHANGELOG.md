# Changelog

## v0.2.0-beta (Unreleased)
### In-Game Addon
- **Run | Daily | Weekly Tabs**: Separate per-region `Run` checklist and per-character `Daily` / `Weekly` checklists with automatic server reset detection and live countdown timer
- **Reputation & Prerequisite Gating**:
  - `[REP:FactionID]` displays live standing and remaining reputation to next rank (auto-completes at Exalted)
  - `[REQREP:FactionID:Standing]` hides tasks until the required reputation standing is reached (supports negative standings `1`–`8`)
  - `[PREQ:QuestID]` hides follow-up dailies until the prerequisite quest is completed
- **2-Level Collapsible Sections**: Group tasks under `# Main Header` and `## Sub-Header` with per-section progress counters
- **Auto-Nav**: Automatically sets a TomTom / map-pin waypoint when accepting a tracked quest or completing the current task
- **Safety & Polish**:
  - Added `IconTexture` (`AITodo/icon.png`) for the WoW Addon List and Addon Compartment
  - `Left-click` now sets the waypoint directly (for tasks with waypoints/quests), `Shift+Left-click` toggles completion, and `Shift+Right-click` removes tasks to prevent accidental deletion
  - Live quest waypoints now use `C_QuestLog.GetQuestsOnMap` + `C_QuestLog.IsOnQuest` (quest giver before accepting, live objective/turn-in once accepted)
  - Enforced minimum window width (`365px`) for upgraded `v0.1.0` SavedVariables and clamped scroll position when switching tabs or collapsing sections
  - Automatically requests uncached AllTheThings item names via `C_Item.RequestLoadItemDataByID`
  - Added localized `/todo help` (and `/todo ?`) command and verified **AllTheThings v5.5.12** / WoW Interface `120200`

### Companion App
- **Unified WebView2 Companion (`py-client` / `AITodoCompanion.exe`)**: Replaces the legacy PowerShell script with a single-window desktop app combining the AITodo sidebar, an embedded AI web chat (`Gemini`, `ChatGPT`, `Claude`), and an optional Gemini API mode
- **Daily/Weekly, Language & Faction Focus**: Reads per-character `Daily`/`Weekly` task lists, supports `DE`/`EN` WoW name language selection, cascading Expansion/Faction selection (plus custom faction input), and writes imports cleanly per character and tab

## v0.1.0
- Initial public preview release of **AITodo**
- Clean dark in-game To-Do tracker with `+` Import and `Exp` Export modals
- Automatic completion checks for Quests (`[Q:ID]`), Achievements (`[A:ID]`), Mounts (`[M:ID]`), Pets (`[P:ID]`), Toys (`[T:ID]`), Transmog (`[TM:ID]`), and Bag/Bank Items (`[I:ID]`)
- **TomTom** & Blizzard Map-Pin waypoint navigation (`Nav` button & `Shift+Click`)
- Live **AllTheThings (ATT)** integration for Zone Drops (`ZONE_DROPS`) and Vendors (`VENDORS`)
- **US / EU** region separation for characters, tasks, and ATT zone data
- English (`enUS`) and German (`deDE`) localization (`/todo lang auto|en|de`)
- Companion desktop tool (`AITodoCompanion.ps1`) with Gemini API & 1-click addon sync
