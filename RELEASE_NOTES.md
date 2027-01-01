## v0.3.0

### In-Game Addon
- **Settings Window (`/todo config` & Gear Button)**: Moved `Lock Position`, `Hide Completed`, `Auto-Nav`, ATT scope/sections, language switcher, and reset/clear actions into a clean settings dialog (`Settings.lua`)
- **Quest Phase Icons**: Live quest status icons next to `Q` using `C_QuestLog.GetQuestObjectives` (`!` available, crossed swords for kills, loot bag for item/object quests, swords + bag for mob drops, `?` ready for turn-in)
- **ATT Subzone vs. Whole Zone & New Sections**:
  - Switch between **Current Subzone** (e.g. *Coldridge Valley*) and **Whole Zone** (e.g. *Dun Morogh*) in Settings, with debounced subzone updates (`ZONE_CHANGED` / `ZONE_CHANGED_INDOORS`)
  - Added **Rares** (`RARES`) and active-only **Seasonal Events** (both items and quests, filtered via `AllTheThings.Modules.Events.GetEventActive`) as collapsible live sections
- **ATT Prerequisite Graying**: Automatically reads quest prerequisites (`sourceQuest` / `sourceQuests`) from AllTheThings (plus `[PREQ:ID]`) and grays out locked follow-up quests with a red tooltip warning
- **1-Click NPC Target & Raid-Mark Button**: Optional `[NPC:Name]` / `[NPCO:Boss]` / `[NPCT:TurnIn]` tags add a secure macro target button that marks friendly targets with **Star** (`1`) and hostile targets with **Cross** (`7`)
- **Database Versioning**: Added `AITodoDB.dbVersion` migration foundation in `EnsureDB()`

### Companion App (`AITodoCompanion.exe`)
- **Externalized AI Rules (`AITODO_RULES.md`) & Auto-Compact Prompts**:
  - Added a **`Regeln`** viewer/copy button and a **`Regeln im Gem/Projekt`** toggle for Gemini Gems, ChatGPT Custom GPTs, and Claude Projects
  - Automatically detects whether `[AITODO_RULES]` is already in the active WebView chat and sends compact follow-up prompts
- **Streamlined UI**: Removed the legacy Gemini API mode and excluded ATT zone drops/vendors/rares from AI task generation so all 10 task slots focus on quests, achievements, and professions
