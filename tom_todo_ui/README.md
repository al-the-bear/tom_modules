# tom_todo_ui

Todo widgets over tom_todo_model: the todo row, its badges and the details
editor, the checklist editor over a list of todos, and the editor of a
*.todo.yaml file with validation, archive and delete, and the aggregate over a
folder's todo files.

License: BSD-3-Clause (see [LICENSE](LICENSE)).

## Components

| Component | Folder | What it does |
| --- | --- | --- |
| Generic item view | `lib/src/item/` | Every field of any item (`TomItem`) as a group in the object model's order, what it has and what it could have (`TomGenericItemView`, full screen with Save and Cancel as `showTomGenericItemView`; webwork D2 §2.6): the stored types added and removed, the computed ones read-only with what they come from; each field edited by its kind (`tomItemFieldGroups`, `tomItemFieldKind`, `tomItemFieldLabel`) and read back through the model, a refused value shown at its field; the identity and the derived `blocking` never edited. Given the home store's capabilities (`TomItemHomeCapabilities`: its `TomFieldSet`, its kind, whether it is read-only), a field the store cannot hold is disabled with the reason ("Not stored in todo files"), an extension it cannot hold offers no Add, a read-only home disables everything; `concealValues` shows a password item without any value. With the host's `peopleOffers` (`TomPersonOffer`), `assignees` and `people` offer *Add person*, a picker over them with the role for `people` (`showTomPersonPicker`, `tomAddPerson`). It edits a copy and writes nothing. |
| Todo widgets | `lib/src/todo/` | One todo over `tom_todo_model`'s shared model: the row (`TomTodoRow` — checkbox, title, badges, row menu; **controlled**, it owns no state and reports every change, so one host writes a document body and another a store), the facet badges a row and a board card both wear (`TomTodoBadges`), and the details editor that edits a copy and returns it (`showTomTodoDetails`, with `TomTodoCandidate` for the dependency picker and `tomCopyTodoDetails`). The editor's *Agent* section edits a todo's `role` and `guidelines` (webwork D1 §3.5.7, D8 §4) as stored — the role, and per aspect *Replace*, *Add* (each choice written with `+`) or *Remove*, one mode per row so a row cannot mix them — offered the roles and choices a host passes as `TomTodoAgentOffers` (`tomReadTodoAgentOffers` reads them from a workspace's `_ai` and `_agent_guidelines`); without offers both are typed. Rows and cards badge a role and the number of aspects (`TomTodoAgentBadges`). |
| Checklist editor | `lib/src/checklist/` | A list of todos edited row by row (`TomTodoChecklist`), drawn with `TomTodoRow`. It keeps no model of the list: the host passes the items as they are now and stores what each act asks for, one `TomChecklistEdit` per act — `TomChecklistInsert`, `TomChecklistRetitle`, `TomChecklistStatusChange`, `TomChecklistReorder`, `TomChecklistRemove`, `TomChecklistDetails` — each with its history label and `applyTo`, so applying it and storing the result is one write and one undo entry. **Enter inserts:** Enter in a title writes it and opens an empty row below, *Add* opens one at the end; an open row is drawn and focused like any row but is not a todo yet — it is written (an insert) when it gets a title and dropped without a write when left empty, so adding one todo is one edit. An emptied stored row is removed; Backspace in an empty title, or Shift+Command/Control+Backspace, deletes the row and moves the cursor to the one above. **The done group:** completed todos hide behind *Hide done* / *Show done*, the editor's own view state per editor and device, never written into the list; a `focusItemId` naming a hidden todo shows the group, marks the row and scrolls to it. Deleting a todo something names (`referrersOf`, `TomTodoReferrer`) asks first and lists the places, which stay as they are. The host adds promotion (`onPromote`), the dependency candidates for the details editor (`candidates`), the details editor's role and guideline offers (`agentOffers`) and moving and copying (`transfer`, a `TomTodoChecklistTransfer`: clipboard, drag handle, drop zone); with a transfer the header has the select, cut, copy and paste bar (`TomTodoTransferBar`, which a todo file's host draws too). `TomTodoCopyRow` is one todo as a row whose edits come back as copies, for a todo its store must write (an annotation). |
| Todo-file editor | `lib/src/todo_file/` | A `*.todo.yaml` file as a list of todo rows (`TomTodoFileEditor`) over a host (`TomTodoFileEditorHost`, a `TomFileEditorHost` adding the schema cache, the validator, the relocator, a clock, the author, a todo to select and save): the file read into `tom_todo_model`'s model and written back as splices of the changed keys (`TomTodoFileController`), the header's file-level keys, filters, drag to reorder, add with a date-code id and the stem-reuse warning, the details editor, validation against the schema the file names with each problem at its todo (`TomTodoFileValidator`), archive and delete as one undoable move to the `-archived` / `-deleted` sibling with the decisions journal (`TomTodoRelocator`), and the file's source (`TomTodoFileSource`, the source editor over the session). The details editor's role and guideline offers come with the editor (`agentOffers`). Three views are the host's to offer: a board (`board`), every todo file under a root (`aggregate`, a `TomTodoAggregateSource` drawn by `TomTodoAggregateView`, found by `tomScanTodoFiles`), and moving and copying todos to other places (`transfer`, a `TomTodoFileTransfer`); a host that supplies none gets the list and the source. With `readOnly` (the user may only read the file) nothing in it changes the file: the fields stay selectable, the details open read-only, and the changing controls are left out or, with a `readOnlyTooltip`, greyed out under it. |
| Reminder actions | `lib/src/reminder/` | What a ringing item offers (webwork D8 §11.2), over `tom_todo_model`'s reminder rules: the snooze picker (`showTomSnoozeDialog`: 5 minutes, 1 hour, tomorrow at the default time, a chosen time; it answers the moment), the question before a parent with open subtasks completes (`showTomOpenSubtasksDialog`: complete them too, leave them, cancel) and the bar (`TomReminderActionBar`: Complete, Snooze, Dismiss). A read-only home refuses Complete and Snooze with the reason (`tomReminderReadOnlyReason`); Dismiss stays. The host writes what they answer to the item's home store. |
| Journal view | `lib/src/journal/` | A journal's entries over `tom_todo_model`'s journal rules (webwork D8 §11.4): `TomJournalView` groups them by day with their first lines, time and other journals, pages long journals, offers quick add, shows a migrated entry read-only with its status and its three actions and an entry not loaded with Open; `showTomJournalEntryEditor` edits the title, the Markdown text and the entry date. Controlled: the host lists the entries and writes what each act asks for. |
| Reminder views | `lib/src/reminder/` (`reminder_row.dart`, `reminder_editor.dart`, `smart_list_view.dart`, `smart_lists.dart`) | Apple-Reminders-like views of any item (webwork D8 §11.1–§11.3): the reminder row (`TomReminderRow`: checkbox, title, due / time chip, repeat icon, flag, priority marks), the reminder editor (`showTomReminderEditor`: due and time, the reminder entries, repeat and remind, priority, flag, subtasks one level, description, links — on a copy it answers), and the smart-list view (`TomSmartListView`) over rows its host evaluates: grouped by day, list or completion, its filters (`TomSmartListFilters`, D1 §7.11) as chips, *Duplicate as new smart list*. The built-in lists (`TomBuiltInSmartList`: Today, Scheduled, Flagged, All, Completed) say which items they hold and what condition a duplicate copies; a user's smart list (a `match:` condition with filters) is evaluated by the host over its item index. |
| Reference entries | `lib/src/todo_file/todo_references.dart` | A pointer `{id, ref: <quest>/<id>}` shown as its record of another quest, resolved through `tom_todo_model`'s `TomTodoResolver` over the todo files a host reads (`TomTodoReferenceSource`; `TomTodoQuestsFolderSource` over a workspace's `_ai/quests/`): the editor and the aggregate take it as `references`. A pointer that does not resolve shows the resolver's finding; a pointer is never edited or written as a todo of its file, a tap opens the record in its quest (`openRecord`) or says where it lives. The details show a todo's `processes` read-only (`tomTodoProcessPosition`). |

## Texts and authorization

Every component reads its texts by id under the scope it is constructed in,
from `lib/resources/tom_todo_ui_en.json`, and declares its interactive
elements in `lib/resources/tom_todo_ui_auth.json` (the workspace guidelines
`i18n.md` and `ui_authorization.md`): the row and its menu (`row.*`), the
badges (`badges.*`, with the status and priority words `status.*` and
`priority.*`), the generic item view (`generic.*`, its person picker `personPicker.*`), the details editor
(`details.*`), the checklist and its
transfer bar (`checklist.*`, `transfers.*`), the todo-file editor
(`todoFile.*`), the aggregate view (`aggregate.*`), the *Agent* section and
badges (`agent.*`) and the history labels (`history.*`). An application
mounts the package under the scope it constructs them in and installs the
assembled file before the first widget; a part constructed outside any scope
(a host that knows none) reads under the package's own, `tom_todo_ui`.
`showTomTodoDetails` takes the scope it reads under as `scope` (default the
current one).

The grades are honoured where they are presented: an element graded `none` is
not built (a menu entry is left out), one below `full` takes no input (a menu
entry and the row's checkbox are greyed out with `common.notPermittedText`).
`checklist.todoListView`, `agent.agentSection` and `generic.itemEditor` (read:
every field disabled) govern their whole part.
The elements that change a todo or a file are tagged `edit`, deleting a todo
to the `-deleted` sibling also `destructive`, copying `export`.

## Entry points

| Import | Holds | Platforms |
| --- | --- | --- |
| `package:tom_todo_ui/tom_todo_ui.dart` | everything above | all |
| `package:tom_todo_ui/io.dart` | the above, and `tomFindTodoAgentOffers`: the offers of the nearest workspace `_ai` at or above a local path | not the web |

## Dependencies

Flutter, `path`, `tom_basics`, `tom_core_kernel_base`, `tom_file_editors`, `tom_file_session`, `tom_file_system`, `tom_flutter_ui`, `tom_todo_model`, `tom_ui_support`, `uuid`, `yaml`.

## Tests

`flutter test` from this folder.
