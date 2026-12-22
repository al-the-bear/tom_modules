# Changelog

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
