# Changelog

## 0.13.0

- The pubspec description fits pub.dev's 60–180 characters (webwork pubscore1).
- An example, `example/main.dart`: the checklist over a host's list of todos (webwork pubscore1).
- **People offers** (webwork 07_woneb10, D41 §5): `TomGenericItemView` and
  `showTomGenericItemView` take `peopleOffers` (`TomPersonOffer`: a name, the
  address stored and the contact reference `[<contacts document>]#<UID>`);
  with any, `assignees` and `people` get *Add person*, a picker searching the
  offers that, for `people`, chooses the role (to, cc, bcc, from). The picked
  person is stored once (`tomAddPerson`), and the field's YAML shows it.
  Texts and elements in `generic.addPersonButton` and `personPicker`.

## 0.12.0

- **The journal view** (webwork 07_woneb8, D8 §11.4): `TomJournalView`
  shows a journal's entries (`TomJournalRow`) by day, each with its title,
  its first lines (`tomJournalExcerpt`), its time and the other journals it
  is in. It is paged ("Show more"). Its toolbar has quick add (a title and a
  text in one go). A migrated entry is read-only and live, with "Migrated to
  todo", its status, *Remove from journal*, *Open as todo* and *Open in Todo
  View*. An entry of a document that is not loaded offers Open. The entry
  menu has *Move to todo*, *Edit as todo* and *Remove from journal*.
  `showTomJournalEntryEditor` / `TomJournalEntryEditor` edit the title, the
  text (a plain Markdown field) and the entry date. Texts and elements in the
  `journal` and `journalEntry` sections.
- Takes `tom_todo_model` ^8.2.0 (journal entries).

## 0.11.0

- **The Reminders area's item views** (webwork 07_woneb7, D8 §11.1–§11.3):
  - `TomReminderRow`: checkbox, title, the due / time chip (red when
    overdue), a repeat icon, the flag and the priority marks.
  - `showTomReminderEditor` / `TomReminderEditor`: `due` (a time set writes
    the first `reminders` entry), the `reminders` entries, `repeat` and
    `remind` (daily, weekly, monthly, yearly, anchored on the due date; the
    next moment and the count shown), `priority`, `flag`, subtasks one level
    deep, `description` and links. It edits a copy and answers it.
  - `TomSmartListView`: a smart list's rows grouped as the list says
    (`tomGroupSmartListRows`: by day, by list, by completion), its filters as
    chips with *Add filter* and *Clear filters*, and *Duplicate as new smart
    list*. Controlled: the host evaluates and stores.
  - `TomBuiltInSmartList` (Today, Scheduled, Flagged, All, Completed: which
    items each holds, its grouping, the condition its duplicate copies),
    `TomSmartListFilters` (D1 §7.11's `filters`, read and written in its
    order, as chips), `tomRingsOrIsDue`, `tomScheduledMoment`,
    `tomBuiltInSmartListTitle`.
  - Texts and elements in the `reminderRow`, `reminderDetails` and
    `smartList` sections.

## 0.10.0

- **The reminder actions** (webwork 07_woneb6, D8 §11.2): the snooze picker
  `showTomSnoozeDialog` (5 minutes, 1 hour, tomorrow at the default time, or
  a time of the user's choice; answers the moment, through `tomSnoozeMoment`),
  the question `showTomOpenSubtasksDialog` asked before a parent with open
  subtasks completes (complete them too, leave them, cancel), and the bar
  `TomReminderActionBar` (Complete, Snooze, Dismiss). A read-only home
  refuses Complete and Snooze with its reason
  (`tomReminderReadOnlyReason`); Dismiss stays. Texts and elements in the
  `reminders` section.
- Takes `tom_todo_model` ^8.1.0 (how items ring and repeat).

## 0.9.0

- **The todo-file editor writes its todos through `TomTodoFileStore`**
  (webwork 07_woneb5, D36 §7.2): `TomTodoFileController.store` is a
  `TomTodoFileStore` over the file's session (`TomSessionTodoFileText`, each
  write one session edit under its history label, `history.storeEditMessage`
  for a write another view makes). A status, a title, the details and an
  added todo are store writes, spliced with the layout kept; the store
  reports edits made outside it (an undo, the source) through `watch`.
  `TomTodoFileEditor.onControllerChanged` hands the controller to the host,
  which gives its store to the other views of the file's items (Webwork's
  Todos area), so an edit there is an edit of the same session.
- **Breaking:** `TomTodoFileController.write`, `toggleDone`, `retitle` and
  `add` return a `Future<void>` that completes once the session holds the
  edit.
- `tomTodoStatusText` is exported.

## 0.8.0

- **The generic item view** (webwork 07_woneb1, D2 §2.6): `TomGenericItemView`
  and `showTomGenericItemView` show every field of an item as a group in the
  object model's order (`tomItemFieldGroups`), each edited by its kind
  (`tomItemFieldKind`, labels `tomItemFieldLabel`) and read back through
  `TomItem.fromMap`, a refused value shown at its field. The stored types are
  added and removed, the computed ones shown with what they come from; the
  identity and the derived `blocking` are not edited. The home store's
  capabilities (`TomItemHomeCapabilities`, `TomItemHomeKind`) disable a field
  it cannot hold with the reason and an extension it cannot hold; a
  read-only home disables everything; `concealValues` shows a password item
  without values. Graded as `generic.itemEditor`; its texts `generic.*`.

## 0.7.0

- Flutter 3.50 and Dart 3.14: the widgets are built on `package:material_ui` instead of the Material library inside the Flutter SDK; the floors are `sdk: ^3.14.0` and `flutter: ">=3.50.0"`.
- The notice that a pointer's record is in another quest is shown through `tomShowNotice`.
- **Reference entries:** a pointer `{id, ref: <quest>/<id>}` in a todo file is
  shown as its record (title, status, description, its quest named),
  resolved through `tom_todo_model`'s `TomTodoResolver` over the todo files
  a host gives (`TomTodoReferenceSource`; `TomTodoQuestsFolderSource` over a
  workspace's `_ai/quests/`, `TomTodoReferences.resolve` / `resolveAll`).
  A pointer that does not resolve (missing, deleted, a pointer to a
  pointer) is shown as the pointer with the resolver's finding. A pointer is
  never edited here: `TomTodoFileController.write` refuses it
  (`isPointer`), and a tap on it opens the record in its quest where the
  host can (`openRecord`), else says where it lives. `TomTodoFileEditor`
  and `TomTodoAggregateView` take the source as `references`.
- **Processes:** the details show each `processes` entry of a todo
  read-only: the process, its owner and run, its position (each level's
  phase, step and substep with their iterations, `tomTodoProcessPosition`)
  or its status, and its history.

## 0.6.0

- A part constructed outside a `tom_todo_ui` scope (at the root, or inside another package's widget such as the board's card) reads its words under the package's own scope at the root (`tomTodoUiScopeFor`). The row's title and the details' tag field draw their hint without a label (`row.titleHintText`, `details.tagHintText`; graded as `row.titleField`, `details.tagField`), so they keep their line. The todo-file editor's source view and the details' Markdown answer are `tom_file_editors`' (`TomFileEditorTexts.atRoot`).

### Texts and grades of the whole package

- The row, its menu and badges, the details editor, the todo-file editor
  with its dialogs, the aggregate view and the controller's history labels
  read their words from `lib/resources/tom_todo_ui_en.json` under the scope
  they are constructed in (sections `row`, `badges`, `status`, `priority`,
  `details`, `todoFile`, `aggregate`, `history`, `common`), through
  `tom_flutter_ui` components with a `tomId` and a `TomTexts` captured at
  construction. The status and priority words of the badges, the filters and
  the details editor are texts.
- Their interactive elements are declared in
  `lib/resources/tom_todo_ui_auth.json` and graded: `none` leaves an element
  out (a menu entry is not listed), below `full` it takes no input (a menu
  entry and the row's checkbox are greyed out with the new
  `common.notPermittedText`). Changing elements are tagged `edit`, deleting
  a todo also `destructive`, copying `export`.
- A part constructed outside any scope reads under the package's own scope,
  `tom_todo_ui` (`tomTodoUiScopeFor`); the details editor's *Agent* section
  and the agent badges follow the scope of the editor and the row.
- `showTomTodoDetails` takes `scope`, the scope its words and grades are read
  under (default the current one).
- `TomTodoRow`, `TomTodoRowMenu`, `TomTodoBadges`, `TomTodoCopyRow`,
  `TomTodoFileEditor`, `TomTodoFileSource`, `TomTodoAggregateView` and
  `TomTodoStatusIcon` capture their scope when constructed: their
  constructors are no longer `const`. The keys of the row's checkbox and of
  the editors' buttons are on the Tom components, which build the Flutter
  `Checkbox` and buttons below them.
- `TomTodoFileIssue` names a duplicate id (`duplicateId`, `duplicateOf`), and
  `TomTodoRelocationRefused` an unwritable sibling (`unwritableFile`), so the
  editor words them itself.
- The coverage tests check the whole package.

## 0.5.0

### Changed — on tom_todo_model 8

The constraint is `tom_todo_model: ^8.0.0`. tom_todo_model 8.0.0 removed
`TomTodoScope.project`: a todo's scope names its projects in
`scope.projects` only (the `_ai` corpus was migrated with it, format
version 16). The details editor and the todo file's header scope edit only `projects`.

## 0.4.0

- The details editor's *Agent* section (webwork D8 §4, 05a_woneb20): a todo's
  `role` and `guidelines` as stored, each aspect in *Replace*, *Add* or
  *Remove* mode with its choices, offered the roles and choices of the host's
  `TomTodoAgentOffers` (`agentOffers` on `showTomTodoDetails`,
  `TomTodoChecklist`, `TomTodoCopyRow` and `TomTodoFileEditor`).
  `tomCopyTodoDetails` carries both fields.
- `tomReadTodoAgentOffers` reads the offers from a workspace's `_ai` (and its
  `_agent_guidelines`); `package:tom_todo_ui/io.dart` adds
  `tomFindTodoAgentOffers`, the nearest workspace above a local path.
- `TomTodoAgentBadges`: the role and the number of aspects on a row or card,
  drawn by `TomTodoBadges`.
- Texts and declarations of these parts under `agent` in `lib/resources/`.
- Takes `yaml`.

## 0.3.0

- **The checklist editor** (`TomTodoChecklist`), taken out of Webwork
  (`tom_webwork_todos`) and made a list of `TomItem`s with one typed edit per
  act (`TomChecklistEdit`: insert, retitle, status change, reorder, remove,
  details), the host storing each as one write: rows drawn with `TomTodoRow`,
  Enter inserts the next row, an open row written only with a title, the done
  group, delete asking first when something names the todo
  (`TomTodoReferrer`), the focused todo, and a host's moving and copying
  through `TomTodoChecklistTransfer`.
- `TomTodoTransferBar`: the select, cut, copy and paste bar, drawn by the
  checklist and by a todo file's host.
- `TomTodoCopyRow`: a todo row whose edits come back as copies.
- Texts and authorization of these components in `lib/resources/`
  (`tom_todo_ui_en.json`, `tom_todo_ui_auth.json`), with coverage tests for
  them and graded widget tests.
- Takes `tom_flutter_ui`, `tom_core_kernel_base` and `uuid`.

- `tom_todo_model` ^7.0.0: the status `failed` has its badge and icon
  (`Icons.error_outline`), the `issues` file family its filter label.
- `TomTodoFileEditor.readOnly` and `readOnlyTooltip`: the host lets the user
  only read the file (his authorization, say). A todo's title, the file's
  keys and the source take no input but stay selectable; changing a status,
  adding, removing, moving, archiving and cutting todos and editing the scope
  and references are refused; the details open read-only. With a tooltip
  the changing controls stay greyed out under it, without one they are left
  out. Filtering, the details, All files, selecting and copying keep
  working. A file the session makes read-only now keeps the file's keys
  selectable too (read-only fields instead of disabled ones).
- `TomTodoFileController.readOnly`: while set, `editable` is false and every
  edit of the controller is refused, whichever view asks for it.
- `TomTodoRow.readOnlyTooltip` and `TomTodoRowMenu.readOnlyTooltip`: a read-only
  row that is the editing surface locked rather than a merge view's line.
  Its title is a read-only field, its checkbox and reorder handle stay
  greyed out under the tooltip, and its menu keeps Details and Copy while
  Promote, Cut, Archive and Delete are disabled under it.
- `showTomTodoDetails(readOnly:)`: the todo shown to read and copy from, with
  no input, nothing added or removed, no Save, and null returned.
- `TomTodoFileSource.readOnly`: the source takes no edit and its undo keys do
  nothing.

## 0.2.0

- Takes `tom_todo_model` ^4.1.0, the item model: the widgets take a `TomItem`
  (`TomTodo` is its 3.x name), read the headline, `links.external` and the
  workflow fields under `item.workflow`, and a todo file with the 4.x fields
  is read instead of refused. An item with `status: none` (not treated as a
  todo now) wears its status badge and its own icon.
- A todo group (`status: group`, its members in `comprised_of`) is read
  instead of refused. It wears the `group` badge and its own status icon
  (`TomTodoStatusIcon`), and its checkbox is disabled: a group is no work
  itself and completes when its members do.

## 0.1.0

First version, from the Webwork application's `tom_reusable_ui` package, which is split into nine Tom UI modules in `tom_modules` (`tom_ui_support`, `tom_ui_testing`, `tom_host_ui`, `tom_credentials_ui`, `tom_sync_ui`, `tom_calendar_ui`, `tom_file_editors`, `tom_todo_ui`, `tom_ai_trail_ui`). Type and function names are unchanged.
