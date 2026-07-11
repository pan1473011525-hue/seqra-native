# Android Business Mapping Audit

Phase: Android Phase 1.8.1 Task Business Mapping Alignment

Source of truth:

- Mac data schema and models are the data source of truth.
- iOS interaction is the product behavior reference.
- Android must only map existing business data and presets.

| 项目 | Mac/iOS现状 | Android现状 | 差异 | 修复 |
|---|---|---|---|---|
| Module | Mac SQLite has a `modules` table (`id`, `name`, `sort_order`, timestamps, `deleted_at`) and tasks store `module` as text. Server seeds and returns modules from `/api/v1/modules`; `/api/v1/tasks` also returns a `modules` payload. iOS has `SharedModuleStore` for server module names, although the current editor still has a local fallback array. | `SeqraTask.module` is text; `TaskEditorScreen` uses a free text field and defaults new tasks to `手机端`. Android ignores the `modules` payload returned by `/api/v1/tasks`. | Android can create Android-only modules and can drift from shared module data. | Add Android `SeqraModule`, parse modules from the existing tasks response, expose modules through `TaskRepository`/`ViewModel`, and replace the editor text field with a module picker. If no module data exists, show `暂无模块` and do not invent local module names. |
| Note Color | Mac `NoteColor` has fixed raw keys: `sage`, `sky`, `lavender`, `wheat`, `peach`, `paper`. Titles: `月雾青`, `冷湖蓝`, `薄藤紫`, `烛金琥珀`, `樱雾粉`, `雾钢蓝`. Mac and iOS map these keys to fixed background/accent colors; iOS also accepts legacy aliases (`green`, `mint`, `blue`, `mistBlue`, `purple`, `orange`, `amber`, `red`, `rose`) for display compatibility. | `SeqraTask.noteColor` stores a string, but editor exposes generic values like `red`, `orange`, `yellow`, `green`, `blue`, `purple`; task cards use a single hardcoded `SeqraColors.noteTint` and ignore the actual key. Push JSON does not send `note_color`. | Android loses the product color preset and may save unsupported/generic color keys; cards do not reflect saved colors. | Add a centralized `ColorPresetMapper`/`SeqraColorPreset` using Mac/iOS keys, names, background/accent/border colors, and alias normalization. Editor uses fixed preset picker and saves canonical keys. TaskCard and Detail use mapper for background/border/name. Push JSON includes existing `note_color`. |
| Status | Mac/iOS status raw values are `待开始`, `规划中`, `推进中`, `已完成`. iOS detail/editor uses these labels and maps status colors semantically. | Android enum raw/label values match these statuses and includes a compatibility mapping from `进行中` to `推进中`. | No business enum mismatch found. Some display colors remain Android-specific but are outside this mapping bug. | Keep enum raw values unchanged. Continue using `TaskStatus.raw` for sync and labels for UI. |
| Priority | Mac/iOS priority raw values are `高`, `中`, `低`. Mac has semantic strip colors. | Android enum raw/label values match, but order is `LOW`, `MEDIUM`, `HIGH`. Existing sort compensates with `ordinal` descending. | Business values match. Ordering is implementation-sensitive but no schema mismatch. | Keep raw values unchanged. Avoid replacing with Android-only names or labels. |

## Implementation Scope

This phase only changes Android business mapping and display wiring:

- Add module DTO/model flow on Android using existing server payloads.
- Replace module free input in `TaskEditorScreen` with picker behavior.
- Add centralized color preset mapping and route editor/card/detail through it.
- Preserve current task schema and sync protocol shape; only fill the existing `note_color` field when pushing.

Out of scope:

- Server schema/API changes.
- iOS/Mac code changes.
- Android database/schema changes.
- New Android-only module creation.
